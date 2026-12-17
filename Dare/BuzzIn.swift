import SwiftUI

// Buzz In: quick trivia on everyone's phone. A right answer scores more the faster it
// comes in, three in a row starts a streak bonus, and once a game each player can
// Double It: twice the points if right, a penalty if wrong. Passed around on one phone,
// nothing is timed and every right answer is worth the same.

struct TriviaQuestion: Codable, Equatable {
    let q: String
    let a: [String]
    /// Which answer is right, counted from zero.
    let c: Int
    let cat: String
}

struct TriviaFile: Codable {
    let questions: [TriviaQuestion]
    /// Grown-up questions, mixed in on a wild night.
    var wild: [TriviaQuestion]? = nil
}

final class BuzzRules: PartyRules {
    enum Phase: String, Codable {
        case question, reveal, over
    }

    struct Result: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let picked: Int?
        let right: Bool
        let points: Int
        let doubled: Bool
        let streak: Int
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var number: Int
        var total: Int
        var question: String
        var answers: [String]
        var category: String
        /// Seconds to answer, or zero when nothing is timed.
        var timeLimit: Int
        /// Seconds since the question went up, so a phone that rejoins keeps the same clock.
        var elapsed: Double
        var waitingFor: [String]
        // This seat only.
        var seat: Int
        var myAnswer: Int?
        var doubleLeft: Bool
        var doubling: Bool
        var streak: Int
        // The reveal.
        var correct: Int?
        var results: [Result]
        /// Who got it right first. Only on a timed game: on one phone, speed means nothing.
        var fastest: String?
        /// How many got it right.
        var rightCount: Int
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case answer(Int, double: Bool)
        case timeUp
        case next
        case again
        case skipWaiting
    }

    static let questionsPerGame = 10
    /// On one phone passed around a big group, ten questions take forever.
    static let shortGame = 5
    static let timeLimit = 15
    static let fullMarks = 1000
    static let doublePenalty = 250
    static let streakBonus = 100

    /// How many questions a game has: fewer when one phone goes around more than six people.
    static func questionCount(players: Int, onePhone: Bool) -> Int {
        onePhone && players > 6 ? shortGame : questionsPerGame
    }

    let game = PartyGame.buzz
    let players: [String]
    let timed: Bool
    /// Questions in this game.
    let total: Int
    private let questions: [TriviaQuestion]
    private var used: [Int] = []
    private(set) var phase = Phase.question
    private(set) var number = 0
    private var question: TriviaQuestion
    private var order: [Int] = [0, 1, 2, 3]
    private var askedAt = Date()
    private var picks: [Int: (answer: Int, time: Double, double: Bool)] = [:]
    private var usedDouble: Set<Int> = []
    private(set) var streaks: [Int]
    private var gained: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var away: Set<Int> = []

    init?(players: [String], questions: [TriviaQuestion], timed: Bool = true, questionsPerGame: Int = BuzzRules.questionsPerGame) {
        let usable = questions.filter { $0.a.count == 4 && (0..<4).contains($0.c) }
        let total = max(1, questionsPerGame)
        guard players.count >= PartyGame.buzz.minPlayers, usable.count >= total, let first = usable.first else { return nil }
        self.players = players
        self.questions = usable
        self.timed = timed
        self.total = total
        self.question = first
        self.scores = Array(repeating: 0, count: players.count)
        self.streaks = Array(repeating: 0, count: players.count)
        ask()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// The answers in the order this question shows them.
    private var shown: [String] { order.map { question.a[$0] } }
    /// Where the right answer sits in that order.
    var correct: Int { order.firstIndex(of: question.c) ?? 0 }

    private func ask() {
        number += 1
        var choices = Array(questions.indices).filter { !used.contains($0) }
        if choices.isEmpty {
            used = []
            choices = Array(questions.indices)
        }
        let pick = choices.randomElement() ?? 0
        used.append(pick)
        question = questions[pick]
        order = [0, 1, 2, 3].shuffled()
        picks = [:]
        gained = [:]
        askedAt = Date()
        phase = .question
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        return phase == .question && picks[seat] == nil
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        moveOnIfReady()
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .answer(index, double):
            guard phase == .question, seats.contains(seat), picks[seat] == nil, (0..<4).contains(index) else { return }
            let time = Date().timeIntervalSince(askedAt)
            // A little grace for the trip across the room.
            guard !timed || time <= Double(BuzzRules.timeLimit) + 1.5 else { return }
            let doubling = double && !usedDouble.contains(seat)
            if doubling {
                usedDouble.insert(seat)
            }
            picks[seat] = (answer: index, time: time, double: doubling)
            moveOnIfReady()
        case .timeUp:
            guard host, timed, phase == .question, Date().timeIntervalSince(askedAt) >= Double(BuzzRules.timeLimit) - 1 else { return }
            score()
        case .next:
            guard host, phase == .reveal else { return }
            if number >= total {
                phase = .over
            } else {
                ask()
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            streaks = Array(repeating: 0, count: players.count)
            usedDouble = []
            number = 0
            ask()
        case .skipWaiting:
            guard host, phase == .question else { return }
            score()
        }
    }

    private func moveOnIfReady() {
        guard phase == .question else { return }
        if seats.filter({ !away.contains($0) }).allSatisfy({ picks[$0] != nil }) {
            score()
        }
    }

    /// Points for one answer. Exposed for the tests.
    static func points(right: Bool, time: Double, timed: Bool, double: Bool, streak: Int) -> Int {
        guard right else {
            return double ? -doublePenalty : 0
        }
        var points = fullMarks
        if timed {
            // Half the points for being right, the other half for being quick.
            let quick = max(0, 1 - time / Double(timeLimit))
            points = fullMarks / 2 + Int((Double(fullMarks / 2) * quick).rounded())
        }
        if streak >= 3 {
            points += streakBonus * min(streak - 2, 3)
        }
        return double ? points * 2 : points
    }

    private func score() {
        for seat in seats {
            guard let pick = picks[seat] else {
                streaks[seat] = 0
                continue
            }
            let right = pick.answer == correct
            streaks[seat] = right ? streaks[seat] + 1 : 0
            let points = BuzzRules.points(right: right, time: pick.time, timed: timed, double: pick.double, streak: streaks[seat])
            let before = scores[seat]
            // A score never goes below zero, and the reveal shows what really changed.
            scores[seat] = max(0, before + points)
            gained[seat] = scores[seat] - before
        }
        phase = .reveal
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .reveal
        let player = seats.contains(seat)
        let results: [Result] = open ? seats.map { index in
            let pick = picks[index]
            return Result(
                seat: index,
                name: players[index],
                picked: pick?.answer,
                right: pick?.answer == correct,
                points: gained[index] ?? 0,
                doubled: pick?.double ?? false,
                streak: streaks[index]
            )
        }.sorted { $0.points > $1.points } : []
        let rightPicks = picks.filter { open && $0.value.answer == correct }
        let fastest = open && timed ? rightPicks.min { $0.value.time < $1.value.time }.map { players[$0.key] } : nil
        // Tenths of a second, so the view only changes when there is something new to send.
        let elapsed = phase == .question ? (Date().timeIntervalSince(askedAt) * 10).rounded(.down) / 10 : 0
        return View(
            phase: phase,
            number: number,
            total: total,
            question: question.q,
            answers: shown,
            category: question.cat,
            timeLimit: timed ? BuzzRules.timeLimit : 0,
            elapsed: elapsed,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            seat: seat,
            myAnswer: picks[seat]?.answer,
            doubleLeft: player && !usedDouble.contains(seat),
            doubling: picks[seat]?.double ?? false,
            streak: player ? streaks[seat] : 0,
            correct: open ? correct : nil,
            results: results,
            fastest: fastest,
            rightCount: rightPicks.count,
            scores: PartyScore.ranked(players, scores)
        )
    }

    static func bot(_ view: View) -> Action? {
        guard view.phase == .question, view.myAnswer == nil, view.seat >= 0 else { return nil }
        return .answer(Int.random(in: 0..<4), double: view.doubleLeft && Int.random(in: 0..<8) == 0)
    }
}

// MARK: Screen

struct BuzzScreen: View {
    let view: BuzzRules.View
    let ctx: PartyContext
    @State private var double = false
    @State private var askedAt = Date()

    /// The answer buttons' colors, in order.
    static let colors = ["#7C5CFF", "#FF9F1C", "#14B8A6", "#F43F7A"]
    static let letters = ["A", "B", "C", "D"]

    private func send(_ action: BuzzRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    var body: some View {
        PartyPage(game: .buzz, kicker: L("buzz.kicker", ["n": String(view.number), "of": String(view.total)])) {
            switch view.phase {
            case .question: questionStage
            case .reveal: reveal
            case .over:
                PartyFinal(scores: view.scores, game: .buzz, ctx: ctx) {
                    send(.again)
                }
            }
        }
        .partySuspense(view.phase == .reveal ? "reveal\(view.number)" : nil, game: .buzz, title: L("buzz.suspense"))
        .onAppear {
            // A phone that joins or rejoins mid-question picks up the clock where it is.
            askedAt = Date().addingTimeInterval(-view.elapsed)
        }
        .onChange(of: view.number) { _, _ in
            double = false
            askedAt = Date().addingTimeInterval(-view.elapsed)
            if view.phase == .question && ctx.seat >= 0 && view.myAnswer == nil {
                PartyFX.sound("whoosh")
                PartyFX.tap()
            }
        }
        .task(id: view.number) {
            // The host's phone calls time when the clock runs out.
            guard ctx.isHost, view.timeLimit > 0, view.phase == .question else { return }
            let left = max(0, Double(view.timeLimit) - view.elapsed) + 0.3
            try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000))
            if !Task.isCancelled {
                send(.timeUp)
            }
        }
    }

    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(view.category.uppercased())
                .font(Theme.rounded(12, .black))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(PartyGame.buzz.accent))
            Text(view.question)
                .font(Theme.rounded(23, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("buzz-question")
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    private var answerGrid: [GridItem] {
        [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    }

    @ViewBuilder
    private var questionStage: some View {
        questionCard
        if view.timeLimit > 0 {
            clock
        }
        if ctx.seat >= 0 && view.myAnswer == nil {
            // Right where the thumb is on the way to an answer, so nobody misses it.
            if view.doubleLeft {
                doubleSwitch
            }
            LazyVGrid(columns: answerGrid, spacing: 12) {
                ForEach(view.answers.indices, id: \.self) { index in
                    answerButton(index)
                }
            }
            if view.streak >= 2 {
                PartyPill(text: L("buzz.streak", ["n": String(view.streak)]), color: Theme.danger)
            }
        } else {
            if ctx.seat < 0 {
                // The shared screen shows the answers too, so the room can play along.
                LazyVGrid(columns: answerGrid, spacing: 12) {
                    ForEach(view.answers.indices, id: \.self) { index in
                        answerTile(index)
                    }
                }
            }
            if let mine = view.myAnswer, view.answers.indices.contains(mine) {
                PartyPill(text: L(view.doubling ? "buzz.locked.double" : "buzz.locked", ["answer": view.answers[mine]]), color: Color(hex: BuzzScreen.colors[mine]))
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    /// Double It, as a small switch between the clock and the answers.
    private var doubleSwitch: some View {
        Toggle(isOn: $double) {
            VStack(alignment: .leading, spacing: 1) {
                Text(L("buzz.double"))
                    .font(Theme.rounded(15, .black))
                Text(L("buzz.double.detail"))
                    .font(Theme.rounded(11.5, .semibold))
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Theme.gold)
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .sticker(double ? Color(hex: "#7A3E00") : Theme.surface, radius: 22, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .accessibilityIdentifier("buzz-double")
    }

    private func answerFace(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(BuzzScreen.letters[index])
                .font(Theme.rounded(14, .black))
                .foregroundStyle(Theme.ink)
                .frame(width: 28, height: 28)
                .background(Circle().fill(.white))
            Text(view.answers[index])
                .font(Theme.rounded(17, .heavy))
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .padding(12)
        .sticker(Color(hex: BuzzScreen.colors[index]), radius: 20, depth: 5)
        .padding(.bottom, 5)
    }

    private func answerButton(_ index: Int) -> some View {
        Button {
            PartyFX.sound("pop")
            PartyFX.tap()
            send(.answer(index, double: double))
        } label: {
            answerFace(index)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(view.answers[index])
        .accessibilityIdentifier("buzz-answer-\(index)")
    }

    /// An answer on the shared screen: there to read, not to tap.
    private func answerTile(_ index: Int) -> some View {
        answerFace(index)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(BuzzScreen.letters[index] + ". " + view.answers[index])
    }

    /// A bar that runs down while the question is up.
    private var clock: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
            let left = max(0, Double(view.timeLimit) - timeline.date.timeIntervalSince(askedAt))
            let share = left / Double(max(1, view.timeLimit))
            HStack(spacing: 10) {
                Image(systemName: "timer")
                    .font(.system(size: 16, weight: .heavy))
                Text(String(Int(left.rounded(.up))))
                    .font(Theme.rounded(18, .black))
                    .monospacedDigit()
                    .frame(width: 28)
                GeometryReader { box in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.surface2)
                        Capsule()
                            .fill(share < 0.3 ? Theme.danger : Theme.gold)
                            .frame(width: box.size.width * share)
                    }
                }
                .frame(height: 14)
                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
            }
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var reveal: some View {
        let right = view.correct.flatMap { view.answers.indices.contains($0) ? view.answers[$0] : nil } ?? ""
        questionCard
        PartyBanner(
            title: L("buzz.answer", ["answer": right]),
            // The count here; the host line underneath has the names.
            detail: view.rightCount > 0 ? L("buzz.gotIt", ["n": String(view.rightCount)]) : L("buzz.nobody"),
            color: Theme.success,
            icon: PartyGame.buzz.icon
        )
        if let mine = view.myAnswer {
            PartyPill(
                text: L(mine == view.correct ? "buzz.you.right" : "buzz.you.wrong"),
                color: mine == view.correct ? Theme.success : Theme.danger
            )
        }
        HostLine(text: hostLine)
        ForEach(view.results) { result in
            PartyRow(
                title: result.name,
                detail: resultLine(result),
                value: (result.points > 0 ? "+" : "") + String(result.points),
                highlight: result.right
            )
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: PartyGame.buzz.accent)
        if ctx.isHost {
            Button(L(view.number >= view.total ? "party.seeWinner" : "buzz.next")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.buzz.accent))
            .accessibilityIdentifier("buzz-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The host's take: nobody got it, everybody did, only one did, someone was fastest,
    /// or (with no clock) how many knew it.
    private var hostLine: String? {
        let right = view.results.filter(\.right)
        let moment: String
        var name = right.first?.name ?? ""
        if right.isEmpty {
            moment = "buzz.nobody"
        } else if right.count == view.results.count && view.results.count > 1 {
            moment = "buzz.everyone"
        } else if right.count == 1 {
            moment = "buzz.only"
        } else if let fastest = view.fastest {
            moment = "buzz.fastest"
            name = fastest
        } else {
            moment = "buzz.some"
        }
        return HostSays(moment, ["name": name, "n": String(right.count)], salt: String(view.number))
    }

    private func resultLine(_ result: BuzzRules.Result) -> String {
        var parts: [String] = []
        if let picked = result.picked, view.answers.indices.contains(picked) {
            parts.append(view.answers[picked])
        } else {
            parts.append(L("buzz.noAnswer"))
        }
        if result.doubled {
            parts.append(L("buzz.doubled"))
        }
        if result.streak >= 3 {
            parts.append(L("buzz.streak", ["n": String(result.streak)]))
        }
        return parts.joined(separator: ", ")
    }
}
