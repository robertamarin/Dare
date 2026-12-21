import SwiftUI

// Trivia Night: quick trivia on everyone's phone. A right answer scores more the faster it
// comes in, three in a row starts a streak bonus, and once a game each player can
// Double It: twice the points if right, a penalty if wrong. The last question of the game
// counts double for everyone. Passed around on one phone, nothing is timed and every right
// answer is worth the same.
//
// The big screen (a TV, an iPad, or the phone in the middle) is the show: the question and
// four big tiles, a clock the room can see, who has locked in, then the answer with who
// picked what, and the scoreboard with the points landing.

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

/// The questions this phone has asked lately, oldest first, so a new game asks fresh ones.
enum TriviaMemory {
    static let key = "buzz.recent"
    /// More than the whole built-in list, so everything gets a turn before anything comes back.
    static let keep = 600

    static func recent() -> [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    static func remember(_ question: String) {
        var list = recent().filter { $0 != question }
        list.append(question)
        if list.count > keep {
            list.removeFirst(list.count - keep)
        }
        UserDefaults.standard.set(list, forKey: key)
    }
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
        /// A streak of three or more that this question ended, or zero.
        let broke: Int
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var number: Int
        /// Counts every question ever asked in this room, so a new game's first question is a new one.
        var asks: Int?
        var total: Int
        /// The last question of the game.
        var finale: Bool
        /// What this question is worth: 1, 2, or 3 on the final.
        var times: Int
        var question: String
        var answers: [String]
        var category: String
        /// Seconds to answer, or zero when nothing is timed.
        var timeLimit: Int
        /// Seconds since the question went up, so a phone that rejoins keeps the same clock.
        var elapsed: Double
        var waitingFor: [String]
        /// Who has answered this question, first in first. Never what they picked.
        var lockedIn: [String]
        /// Everyone still in the game, in seat order.
        var playing: [String]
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
        /// How long the fastest right answer took, in seconds.
        var fastestTime: Double?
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
    /// The last question of a game counts this many times over.
    static let finalMultiplier = 3

    /// What a question is worth: the two before the final count double in a full game,
    /// and the final counts triple, so whoever is behind always has a way back.
    static func multiplier(number: Int, total: Int) -> Int {
        guard total > 1 else { return 1 }
        if number >= total { return finalMultiplier }
        if total >= 5 && number >= total - 2 { return 2 }
        return 1
    }

    /// How many questions a game has: fewer when one phone goes around more than six people.
    static func questionCount(players: Int, onePhone: Bool) -> Int {
        onePhone && players > 6 ? shortGame : questionsPerGame
    }

    let game = PartyGame.buzz
    private(set) var players: [String]
    let timed: Bool
    /// Questions in this game.
    let total: Int
    private let questions: [TriviaQuestion]
    /// Questions already asked, by place in `questions`. Never asked twice in one game.
    private(set) var used: Set<Int> = []
    /// Questions asked this game, in order. Exposed for the tests.
    private(set) var asked: [String] = []
    /// With a real list of questions, the phone remembers what it asked on earlier nights.
    private let remembers: Bool
    /// When each question was last asked on this phone: a bigger number is more recent.
    private var lastAsked: [String: Int] = [:]
    private var askCount = 0
    private(set) var phase = Phase.question
    private(set) var number = 0
    private var question: TriviaQuestion
    private var order: [Int] = [0, 1, 2, 3]
    private var askedAt = PartyClock.now()
    /// Seconds to answer, at the host's chosen pace.
    private var limit: Int {
        PartyTimer.always(BuzzRules.timeLimit)
    }
    private var asks = 0
    private var picks: [Int: (answer: Int, time: Double, double: Bool)] = [:]
    private var usedDouble: Set<Int> = []
    private(set) var streaks: [Int]
    private var broke: [Int: Int] = [:]
    private var gained: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var away: Set<Int> = []

    init?(players: [String], questions: [TriviaQuestion], timed: Bool = true, questionsPerGame: Int = BuzzRules.questionsPerGame) {
        // Each question once, however many times the list has it.
        var seen = Set<String>()
        let usable = questions.filter {
            $0.a.count == 4 && (0..<4).contains($0.c)
                && seen.insert($0.q.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()).inserted
        }
        let total = max(1, questionsPerGame)
        guard players.count >= PartyGame.buzz.minPlayers, usable.count >= total, let first = usable.first else { return nil }
        self.players = players
        self.questions = usable
        self.timed = timed
        self.total = total
        self.question = first
        self.scores = Array(repeating: 0, count: players.count)
        self.streaks = Array(repeating: 0, count: players.count)
        // A short list (like the tests') isn't worth remembering across nights.
        self.remembers = usable.count >= total * 3
        if remembers {
            for (place, text) in TriviaMemory.recent().enumerated() {
                lastAsked[text] = place - TriviaMemory.keep
            }
        }
        ask()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// The answers in the order this question shows them.
    private var shown: [String] { order.map { question.a[$0] } }
    /// Where the right answer sits in that order.
    var correct: Int { order.firstIndex(of: question.c) ?? 0 }
    /// The last question of the game, the big one.
    var isFinal: Bool { total > 1 && number == total }
    /// What this question is worth.
    var times: Int { BuzzRules.multiplier(number: number, total: total) }

    /// The next question: never one already asked this game, and on a phone with a real list,
    /// one it hasn't asked lately.
    private func pickQuestion() -> Int {
        let open = questions.indices.filter { !used.contains($0) }
        guard !open.isEmpty else { return 0 }
        guard remembers else { return open.randomElement() ?? open[0] }
        let fresh = open.filter { lastAsked[questions[$0].q] == nil }
        if let pick = fresh.randomElement() {
            return pick
        }
        // Everything has come up before: one of the ones asked longest ago.
        let oldest = open.sorted { (lastAsked[questions[$0].q] ?? 0) < (lastAsked[questions[$1].q] ?? 0) }
        return oldest.prefix(max(1, oldest.count / 3)).randomElement() ?? open[0]
    }

    private func ask() {
        number += 1
        asks += 1
        let pick = pickQuestion()
        used.insert(pick)
        question = questions[pick]
        asked.append(question.q)
        if remembers {
            askCount += 1
            lastAsked[question.q] = askCount
            TriviaMemory.remember(question.q)
        }
        order = [0, 1, 2, 3].shuffled()
        picks = [:]
        gained = [:]
        broke = [:]
        askedAt = PartyClock.now()
        phase = .question
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        return phase == .question && picks[seat] == nil
    }

    func stepTitle(for seat: Int) -> String {
        phase == .question ? L("buzz.step") : ""
    }

    /// A phone that walks in mid game takes the next seat and plays from here on.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        streaks.append(0)
        return true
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
            let time = max(0, PartyClock.now().timeIntervalSince(askedAt))
            // A little grace for the trip across the room.
            guard !timed || time <= Double(limit) + 1.5 else { return }
            let doubling = double && !usedDouble.contains(seat)
            if doubling {
                usedDouble.insert(seat)
            }
            picks[seat] = (answer: index, time: time, double: doubling)
            moveOnIfReady()
        case .timeUp:
            guard host, timed, phase == .question, PartyClock.now().timeIntervalSince(askedAt) >= Double(limit) - 1 else { return }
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
            asked = []
            // Not enough unasked questions left for a whole game: the list starts over.
            if questions.count - used.count < total {
                used = []
            }
            ask()
        case .skipWaiting:
            guard host, phase == .question else { return }
            score()
        }
    }

    /// The host can end the game at any point before the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A question still open is dropped unscored, answers and all.
    /// A question already on its reveal has been scored and counts.
    func finishNow() {
        guard canFinish else { return }
        if phase == .question {
            picks = [:]
            gained = [:]
            broke = [:]
        }
        // No clock number here: a late time up is ignored because the question is no longer open.
        phase = .over
    }

    private func moveOnIfReady() {
        guard phase == .question else { return }
        if seats.filter({ !away.contains($0) }).allSatisfy({ picks[$0] != nil }) {
            score()
        }
    }

    /// Points for one answer. Exposed for the tests.
    static func points(right: Bool, time: Double, timed: Bool, double: Bool, streak: Int, times: Int = 1) -> Int {
        guard right else {
            return double ? -doublePenalty * times : 0
        }
        var points = fullMarks
        if timed {
            // Half the points for being right, the other half for being quick.
            let quick = min(1, max(0, 1 - time / Double(timeLimit)))
            points = fullMarks / 2 + Int((Double(fullMarks / 2) * quick).rounded())
        }
        if streak >= 3 {
            points += streakBonus * min(streak - 2, 3)
        }
        return (double ? points * 2 : points) * times
    }

    private func score() {
        let worth = times
        for seat in seats {
            let before = streaks[seat]
            guard let pick = picks[seat] else {
                // Someone who left doesn't get roasted for it.
                if before >= 3 && !away.contains(seat) {
                    broke[seat] = before
                }
                streaks[seat] = 0
                continue
            }
            let right = pick.answer == correct
            if !right && before >= 3 {
                broke[seat] = before
            }
            streaks[seat] = right ? before + 1 : 0
            let points = BuzzRules.points(right: right, time: pick.time, timed: timed, double: pick.double, streak: streaks[seat], times: worth)
            let start = scores[seat]
            // A score never goes below zero, and the reveal shows what really changed.
            scores[seat] = max(0, start + points)
            gained[seat] = scores[seat] - start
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
                streak: streaks[index],
                broke: broke[index] ?? 0
            )
        }.sorted { $0.points > $1.points } : []
        let rightPicks = picks.filter { open && $0.value.answer == correct }
        let first = open && timed ? rightPicks.min { $0.value.time < $1.value.time } : nil
        // Tenths of a second, so the view only changes when there is something new to send.
        let elapsed = phase == .question ? (max(0, PartyClock.now().timeIntervalSince(askedAt)) * 10).rounded(.down) / 10 : 0
        let lockedIn = phase == .question ? picks.sorted { $0.value.time < $1.value.time }.map { players[$0.key] } : []
        return View(
            phase: phase,
            number: number,
            asks: asks,
            total: total,
            finale: isFinal,
            times: times,
            question: question.q,
            answers: shown,
            category: question.cat,
            timeLimit: timed ? limit : 0,
            elapsed: elapsed,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            lockedIn: lockedIn,
            playing: seats.filter { !away.contains($0) }.map { players[$0] },
            seat: seat,
            myAnswer: picks[seat]?.answer,
            doubleLeft: player && !usedDouble.contains(seat),
            doubling: picks[seat]?.double ?? false,
            streak: player ? streaks[seat] : 0,
            correct: open ? correct : nil,
            results: results,
            fastest: first.map { players[$0.key] },
            fastestTime: first.map { ($0.value.time * 10).rounded() / 10 },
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
    /// The big screen shows the answer first, then swaps to the scoreboard.
    @State private var boardScores = false
    @Environment(\.partyOnTV) private var onTV

    /// The answer buttons' colors, in order.
    static let colors = ["#7C5CFF", "#FF9F1C", "#14B8A6", "#F43F7A"]
    static let letters = ["A", "B", "C", "D"]

    /// The shared screen: a TV, an iPad being the screen, or the phone in the middle of the table.
    private var isBoard: Bool { ctx.seat < 0 }
    /// A real big screen, which nobody can scroll: everything has to fit at once.
    private var bigScreen: Bool { onTV && isBoard }

    private func send(_ action: BuzzRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    private var kicker: String {
        if view.finale && view.phase != .over {
            return L("buzz.kicker.final")
        }
        return L("buzz.kicker", ["n": String(view.number), "of": String(view.total)])
    }

    var body: some View {
        PartyPage(game: .buzz, kicker: kicker) {
            switch view.phase {
            case .question: questionStage
            case .reveal: reveal
            case .over:
                PartyFinal(scores: view.scores, game: .buzz, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(BuzzRules.Action.again))
                }
            }
        }
        .partySuspense(
            view.phase == .reveal ? "reveal\(view.number)" : nil,
            game: .buzz,
            title: L(view.finale ? "buzz.suspense.final" : "buzz.suspense")
        )
        .onAppear {
            // A phone that joins or rejoins mid-question picks up the clock where it is.
            askedAt = PartyClock.now().addingTimeInterval(-view.elapsed)
        }
        .onChange(of: view.asks ?? view.number) { _, _ in
            double = false
            boardScores = false
            askedAt = PartyClock.now().addingTimeInterval(-view.elapsed)
            if view.phase == .question && ctx.seat >= 0 && view.myAnswer == nil && !onTV {
                PartyFX.sound(view.finale ? "reveal" : "whoosh")
                PartyFX.tap()
            }
        }
        .partyTask(id: "buzz-\(view.asks ?? view.number)") {
            // The host's phone calls time when the clock runs out.
            guard ctx.isHost, !onTV, view.timeLimit > 0, view.phase == .question else { return }
            let left = max(0, Double(view.timeLimit) - view.elapsed) + 0.3
            if await PartyClock.shared.wait("buzz-\(view.asks ?? view.number)", seconds: left) {
                send(.timeUp)
            }
        }
    }

    // MARK: Pieces

    /// What to do right now, in one short line.
    private func cue(_ text: String, glyph: String = "tap") -> some View {
        Label(text, glyph: glyph, size: bigScreen ? 20 : 16)
            .font(Theme.rounded(bigScreen ? 19 : 15, .heavy))
            .foregroundStyle(Theme.gold)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("buzz-cue")
    }

    private var categoryPill: some View {
        Text(view.category.uppercased())
            .font(Theme.rounded(bigScreen ? 15 : 12, .black))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(PartyGame.buzz.accent))
    }

    /// A question worth more slams in with its own banner: double points near the end,
    /// and the final question, worth triple.
    private var stakesBanner: some View {
        HStack(spacing: 12) {
            StickerIcon(name: view.finale ? "Icon-flame" : "Icon-spicy", size: bigScreen ? 54 : 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(L(view.finale ? "buzz.final.title" : "buzz.double.title"))
                    .font(Theme.rounded(bigScreen ? 28 : 22, .black))
                Text(L(view.finale ? "buzz.final.detail" : "buzz.double.round"))
                    .font(Theme.rounded(bigScreen ? 16 : 13.5, .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .sticker(view.finale ? Theme.gold : Theme.pink, radius: 20, depth: 5)
        .padding(.bottom, 5)
        .partyPop(slam: true)
        .id("stakes-\(view.number)")
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("buzz-stakes")
    }

    private func questionCard(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            categoryPill
            Text(view.question)
                .font(Theme.rounded(compact ? 18 : 23, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("buzz-question")
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? 16 : 20)
        .sticker(Theme.paper, radius: 26, depth: compact ? 4 : 6)
        .padding(.bottom, compact ? 4 : 6)
    }

    private var answerGrid: [GridItem] {
        [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    }

    private func letterBadge(_ index: Int, size: CGFloat) -> some View {
        Text(BuzzScreen.letters[index])
            .font(Theme.rounded(size * 0.5, .black))
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            .background(Circle().fill(.white))
    }

    private func answerFace(_ index: Int, big: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            letterBadge(index, size: big ? 36 : 28)
            Text(view.answers[index])
                .font(Theme.rounded(big ? 25 : 17, .heavy))
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: big ? 122 : 104, alignment: .topLeading)
        .padding(big ? 14 : 12)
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
    private func answerTile(_ index: Int, big: Bool) -> some View {
        answerFace(index, big: big)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(BuzzScreen.letters[index] + ". " + view.answers[index])
    }

    // MARK: Question

    @ViewBuilder
    private var questionStage: some View {
        if bigScreen {
            boardQuestion
        } else {
            if view.times > 1 {
                stakesBanner
            }
            questionCard(compact: false)
            if view.timeLimit > 0 {
                PartyClockBar(limit: view.timeLimit, startedAt: askedAt)
            }
            if ctx.seat >= 0 && view.myAnswer == nil {
                cue(L(view.timeLimit > 0 ? "buzz.cue.answer" : "buzz.cue.answer.untimed"))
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
                            answerTile(index, big: false)
                        }
                    }
                    lockRow
                } else if let mine = view.myAnswer, view.answers.indices.contains(mine) {
                    PartyPill(text: L(view.doubling ? "buzz.locked.double" : "buzz.locked", ["answer": view.answers[mine]]), color: Color(hex: BuzzScreen.colors[mine]))
                    cue(L("buzz.cue.locked"), glyph: "lock")
                }
                PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
            }
        }
    }

    /// The question on a TV: huge, with a clock the whole room can read and who has locked in.
    @ViewBuilder
    private var boardQuestion: some View {
        if view.times > 1 {
            stakesBanner
        }
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                if view.times <= 1 {
                    categoryPill
                }
                Text(view.question)
                    .font(Theme.rounded(31, .black))
                    .lineLimit(4)
                    .minimumScaleFactor(0.6)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("buzz-question")
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .sticker(Theme.paper, radius: 26, depth: 6)
            if view.timeLimit > 0 {
                BuzzBigClock(limit: view.timeLimit, startedAt: askedAt)
            }
        }
        .padding(.bottom, 6)
        LazyVGrid(columns: answerGrid, spacing: 12) {
            ForEach(view.answers.indices, id: \.self) { index in
                answerTile(index, big: true)
            }
        }
        lockRow
        cue(L(view.timeLimit > 0 ? "buzz.cue.board" : "buzz.cue.board.untimed"), glyph: "phone")
    }

    /// Everyone in the game as a chip that turns gold the moment they lock in. Never their answer.
    private var lockRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("buzz.lockedIn", ["n": String(view.lockedIn.count), "of": String(view.playing.count)]).uppercased())
                .font(Theme.rounded(bigScreen ? 15 : 12.5, .black))
                .foregroundStyle(Theme.muted)
            FlowLayout(spacing: 8) {
                ForEach(Array(view.playing.enumerated()), id: \.offset) { item in
                    BuzzLockChip(name: item.element, locked: view.lockedIn.contains(item.element), big: bigScreen)
                }
            }
            .animation(PartyFX.slow ? Animation.spring(response: 0.4, dampingFraction: 0.55) : nil, value: view.lockedIn)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("buzz-locked")
    }

    /// Double It, as a small switch between the clock and the answers.
    private var doubleSwitch: some View {
        Toggle(isOn: $double) {
            VStack(alignment: .leading, spacing: 1) {
                Text(L("buzz.double"))
                    .font(Theme.rounded(15, .black))
                Text(view.times > 1 ? L("buzz.double.detail.more", ["n": String(view.times * 2)]) : L("buzz.double.detail"))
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

    // MARK: Reveal

    private var rightAnswer: String {
        view.correct.flatMap { view.answers.indices.contains($0) ? view.answers[$0] : nil } ?? ""
    }

    private func pickers(_ index: Int) -> [String] {
        view.results.filter { $0.picked == index }.map(\.name)
    }

    /// The four answers again: the right one lights up, the rest fade, and everyone's name
    /// sits on the answer they picked.
    private func revealGrid(big: Bool) -> some View {
        LazyVGrid(columns: answerGrid, spacing: 12) {
            ForEach(view.answers.indices, id: \.self) { index in
                BuzzRevealTile(
                    letter: BuzzScreen.letters[index],
                    answer: view.answers[index],
                    color: Color(hex: BuzzScreen.colors[index]),
                    right: index == view.correct,
                    names: pickers(index),
                    big: big
                )
            }
        }
        .accessibilityIdentifier("buzz-reveal")
    }

    /// The headline: the answer, how many got it, and who was quickest.
    private var answerBanner: some View {
        PartyBanner(
            title: L("buzz.answer", ["answer": rightAnswer]),
            detail: summaryLine,
            color: view.rightCount > 0 ? Theme.success : Theme.danger,
            icon: PartyGame.buzz.icon
        )
    }

    private var summaryLine: String {
        var parts: [String] = [view.rightCount > 0 ? L("buzz.gotIt", ["n": String(view.rightCount)]) : L("buzz.nobody")]
        if let name = view.fastest, let time = view.fastestTime {
            parts.append(L("buzz.fastestLine", ["name": name, "s": seconds(time)]))
        }
        return parts.joined(separator: " ")
    }

    private func seconds(_ time: Double) -> String {
        String(format: "%.1f", time)
    }

    @ViewBuilder
    private var reveal: some View {
        if bigScreen {
            // Nobody can scroll a TV: the answer first, then the scoreboard in its place.
            VStack(alignment: .leading, spacing: 12) {
                if boardScores {
                    boardStandings
                } else {
                    boardAnswer
                }
            }
            .task(id: view.number) {
                try? await Task.sleep(nanoseconds: PartyFX.slow ? 6_000_000_000 : 300_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                    boardScores = true
                }
            }
        } else {
            if view.times > 1 {
                PartyPill(text: L(view.finale ? "buzz.final.title" : "buzz.double.title"), color: Theme.danger)
            }
            questionCard(compact: true)
            revealGrid(big: false)
            if ctx.seat >= 0 {
                myResult
            } else {
                answerBanner
            }
            HostLine(text: hostLine)
            HostLine(text: finalNextLine, delay: 1.4)
            // In a big room the host's button comes before the long standings.
            if view.scores.count >= 8 {
                moveOn
            }
            PartySection(L("buzz.standings", ["n": String(view.number), "of": String(view.total)]))
            BuzzStandings(scores: view.scores, results: view.results, fastest: view.fastest, big: false)
            if view.scores.count < 8 {
                moveOn
            }
        }
    }

    @ViewBuilder
    private var boardAnswer: some View {
        Text(view.question)
            .font(Theme.rounded(22, .black))
            .lineLimit(3)
            .minimumScaleFactor(0.7)
            .hardShadow(2)
            .fixedSize(horizontal: false, vertical: true)
        revealGrid(big: true)
        answerBanner
        HostLine(text: hostLine)
    }

    @ViewBuilder
    private var boardStandings: some View {
        PartyHeadline(L("buzz.standings", ["n": String(view.number), "of": String(view.total)]))
        BuzzStandings(scores: view.scores, results: view.results, fastest: view.fastest, big: true)
        if let line = finalNextLine {
            HostLine(text: line, delay: 0.8)
        } else if view.number >= view.total {
            cue(L("buzz.cue.winner"), glyph: "trophy")
        }
    }

    /// This phone's own result: right or wrong, and the points that just landed.
    @ViewBuilder
    private var myResult: some View {
        if let mine = view.results.first(where: { $0.seat == ctx.seat }) {
            let title = mine.right ? "buzz.you.right" : (mine.picked == nil ? "buzz.you.none" : "buzz.you.wrong")
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L(title))
                        .font(Theme.rounded(24, .black))
                    Text(myDetail(mine))
                        .font(Theme.rounded(14, .bold))
                        .opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Text((mine.points > 0 ? "+" : "") + String(mine.points))
                    .font(Theme.rounded(36, .black))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(mine.right ? Theme.ink : .white)
            .padding(16)
            .sticker(mine.right ? Theme.success : Theme.danger, radius: 22, depth: 5)
            .padding(.bottom, 5)
            .partyPop(delay: 0.3, slam: mine.right)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("buzz-you")
        }
    }

    private func myDetail(_ mine: BuzzRules.Result) -> String {
        var parts: [String] = []
        if !mine.right {
            parts.append(L("buzz.you.answer", ["answer": rightAnswer]))
        }
        if mine.right && view.fastest == mine.name, let time = view.fastestTime {
            parts.append(L("buzz.you.fastest", ["s": seconds(time)]))
        }
        if mine.streak >= 2 {
            parts.append(L("buzz.streak", ["n": String(mine.streak)]))
        }
        if mine.doubled {
            parts.append(L("buzz.doubled"))
        }
        if view.times > 1 {
            parts.append(L("buzz.times", ["n": String(view.times)]))
        }
        return parts.joined(separator: ". ")
    }

    @ViewBuilder
    private var moveOn: some View {
        if ctx.isHost {
            let key = view.number >= view.total ? "party.seeWinner" : (view.number == view.total - 1 ? "buzz.next.final" : "buzz.next")
            Button(L(key)) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(view.number == view.total - 1 ? Theme.danger : PartyGame.buzz.accent))
            .accessibilityIdentifier("buzz-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    // MARK: The host

    /// The most popular wrong answer, when it pulled in a crowd.
    private var trap: (answer: String, count: Int)? {
        var counts: [Int: Int] = [:]
        for result in view.results {
            if let picked = result.picked, picked != view.correct {
                counts[picked, default: 0] += 1
            }
        }
        guard let top = counts.max(by: { $0.value < $1.value }), top.value >= 2, top.value > view.rightCount,
              view.answers.indices.contains(top.key) else { return nil }
        return (view.answers[top.key], top.value)
    }

    /// The host's take, juiciest first: a Double It that blew up, a streak that died, the one
    /// person who missed what everyone knew, a crowd that fell for the same wrong answer, a hot
    /// streak, then how the room did as a whole.
    private var hostLine: String? {
        let results = view.results
        let right = results.filter(\.right)
        var moments: [(String, [String: String])] = []
        if !results.isEmpty && results.allSatisfy({ $0.picked == nil }) {
            moments.append(("buzz.silent", [:]))
        }
        if let flop = results.first(where: { $0.doubled && !$0.right && $0.picked != nil }) {
            moments.append(("buzz.doubleFlop", ["name": flop.name]))
        }
        if let ended = results.filter({ $0.broke >= 3 }).max(by: { $0.broke < $1.broke }) {
            moments.append(("buzz.streakOver", ["name": ended.name, "n": String(ended.broke)]))
        }
        if results.count >= 3 && right.count == results.count - 1, let odd = results.first(where: { !$0.right }) {
            moments.append(("buzz.lonely", ["name": odd.name]))
        }
        if let trap = trap {
            moments.append(("buzz.trap", ["answer": trap.answer, "n": String(trap.count)]))
        }
        if right.count == 1 && results.count > 1 {
            moments.append(("buzz.only", ["name": right[0].name]))
        }
        if let hot = right.filter({ $0.streak == 3 || $0.streak == 5 || $0.streak >= 7 }).max(by: { $0.streak < $1.streak }) {
            moments.append(("buzz.onFire", ["name": hot.name, "n": String(hot.streak)]))
        }
        if let win = right.first(where: { $0.doubled }) {
            moments.append(("buzz.doubleWin", ["name": win.name]))
        }
        for (moment, values) in moments {
            if let line = HostSays(moment, values, salt: view.question) {
                return line
            }
        }
        let moment: String
        var name = right.first?.name ?? ""
        if right.isEmpty {
            moment = "buzz.nobody"
        } else if right.count == results.count && results.count > 1 {
            moment = "buzz.everyone"
        } else if let fastest = view.fastest {
            moment = "buzz.fastest"
            name = fastest
        } else {
            moment = "buzz.some"
        }
        return HostSays(moment, ["name": name, "n": String(right.count)], salt: view.question)
    }

    /// Before the last question, the host announces it's the big one.
    private var finalNextLine: String? {
        guard view.total > 1, view.number == view.total - 1 else { return nil }
        let leader = view.scores.first?.name ?? ""
        return HostSays("buzz.finalNext", ["name": leader], salt: view.question)
    }
}

// MARK: Big screen pieces

/// A round clock the back of the room can read.
private struct BuzzBigClock: View {
    let limit: Int
    let startedAt: Date

    var body: some View {
        let total = Double(max(1, limit))
        TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
            let left = max(0, min(total, total - PartyClock.shared.time(timeline.date).timeIntervalSince(startedAt)))
            let share = left / total
            ZStack {
                Circle()
                    .fill(Theme.surface2)
                Circle()
                    .trim(from: 0, to: share)
                    .stroke(share < 0.3 ? Theme.danger : Theme.gold, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(9)
                Text(String(Int(left.rounded(.up))))
                    .font(Theme.rounded(40, .black))
                    .monospacedDigit()
                    .foregroundStyle(left <= 5 ? Theme.gold : Color.white)
            }
            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 3))
            .frame(width: 104, height: 104)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("party.clock.label", ["n": String(limit)]))
        .accessibilityIdentifier("party-clock")
    }
}

/// One player on the "locked in" row: dashed while thinking, gold with a lock once they answer.
private struct BuzzLockChip: View {
    let name: String
    let locked: Bool
    let big: Bool

    var body: some View {
        HStack(spacing: 5) {
            if locked {
                Glyph("lock", size: big ? 16 : 13)
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
            }
            Text(name)
                .font(Theme.rounded(big ? 17 : 14, .heavy))
                .lineLimit(1)
        }
        .foregroundStyle(locked ? Theme.ink : Color.white.opacity(0.85))
        .padding(.horizontal, big ? 14 : 12)
        .padding(.vertical, big ? 8 : 7)
        .background {
            if locked {
                StickerPlate(shape: Capsule(), fill: AnyShapeStyle(Theme.gold), depth: 3, line: 2.5)
            } else {
                Capsule()
                    .strokeBorder(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
            }
        }
        .scaleEffect(locked ? 1.05 : 1)
        .padding(.bottom, 3)
    }
}

/// An answer at the reveal. The right one grows and gets a check; the others fade.
/// Everyone who picked it is on it.
private struct BuzzRevealTile: View {
    let letter: String
    let answer: String
    let color: Color
    let right: Bool
    let names: [String]
    let big: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = !PartyFX.slow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(letter)
                    .font(Theme.rounded(big ? 17 : 14, .black))
                    .foregroundStyle(Theme.ink)
                    .frame(width: big ? 34 : 28, height: big ? 34 : 28)
                    .background(Circle().fill(.white))
                Spacer(minLength: 0)
                if right {
                    Glyph("check", size: big ? 30 : 22)
                        .foregroundStyle(Theme.ink)
                        .padding(5)
                        .background(Circle().fill(Theme.gold))
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
                        .scaleEffect(shown ? 1 : 0.2)
                }
            }
            Text(answer)
                .font(Theme.rounded(big ? 22 : 16, .heavy))
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
            if !names.isEmpty {
                FlowLayout(spacing: 4) {
                    ForEach(Array(names.enumerated()), id: \.offset) { item in
                        Text(item.element)
                            .font(Theme.rounded(big ? 13.5 : 11.5, .heavy))
                            .lineLimit(1)
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white))
                    }
                }
                .opacity(shown ? 1 : 0)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: big ? 118 : 96, alignment: .topLeading)
        .padding(big ? 13 : 11)
        .sticker(color, radius: 20, depth: right ? 6 : 2)
        .overlay {
            if right {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Theme.gold, lineWidth: 4)
            }
        }
        .opacity(right || !shown ? 1 : 0.4)
        .scaleEffect(right && shown && !reduceMotion ? 1.03 : (right || !shown ? 1 : 0.95))
        .padding(.bottom, right ? 6 : 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(letter + ". " + answer)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6).delay(0.35)) {
                shown = true
            }
        }
    }
}

/// The scoreboard between questions: places, what each player just gained or lost (landing
/// on the total), who moved up, the fastest finger and the streaks.
private struct BuzzStandings: View {
    let scores: [PartyScore]
    let results: [BuzzRules.Result]
    let fastest: String?
    let big: Bool

    private struct Row: Identifiable {
        let id: Int
        let place: Int
        let name: String
        let score: Int
        let gained: Int
        let moved: Int
        let note: String
        let right: Bool
    }

    private var rows: [Row] {
        var bySeat: [Int: BuzzRules.Result] = [:]
        for result in results {
            bySeat[result.seat] = result
        }
        let now = scores.map(\.score)
        let before = scores.map { $0.score - (bySeat[$0.seat]?.points ?? 0) }
        // Only a move once there was something to move from.
        let started = before.contains { $0 > 0 }
        return scores.enumerated().map { item -> Row in
            let entry = item.element
            let result = bySeat[entry.seat]
            let place = now.filter { $0 > entry.score }.count + 1
            let was = before.filter { $0 > before[item.offset] }.count + 1
            var notes: [String] = []
            if let fastest = fastest, fastest == entry.name, result?.right == true {
                notes.append(L("buzz.fastestShort"))
            }
            if let result = result {
                if result.streak >= 2 {
                    notes.append(L("buzz.streak", ["n": String(result.streak)]))
                }
                if result.doubled {
                    notes.append(L("buzz.doubled"))
                }
                if result.picked == nil {
                    notes.append(L("buzz.noAnswer"))
                }
            }
            return Row(
                id: entry.seat,
                place: place,
                name: entry.name,
                score: entry.score,
                gained: result?.points ?? 0,
                moved: started ? was - place : 0,
                note: notes.joined(separator: ", "),
                right: result?.right ?? false
            )
        }
    }

    var body: some View {
        let list = rows
        let columns = big && list.count > 6 ? 2 : 1
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 6) {
            ForEach(Array(list.enumerated()), id: \.element.id) { item in
                BuzzStandingRow(
                    place: item.element.place,
                    name: item.element.name,
                    score: item.element.score,
                    gained: item.element.gained,
                    moved: item.element.moved,
                    note: item.element.note,
                    big: big && columns == 1,
                    delay: 0.3 + Double(item.offset) * 0.12
                )
            }
        }
        .accessibilityIdentifier("buzz-standings")
    }
}

private struct BuzzStandingRow: View {
    let place: Int
    let name: String
    let score: Int
    let gained: Int
    let moved: Int
    let note: String
    let big: Bool
    let delay: Double
    @State private var landed = !PartyFX.slow

    var body: some View {
        let leader = place == 1 && score > 0
        HStack(spacing: 10) {
            Text(String(place))
                .font(Theme.rounded(big ? 18 : 15, .black))
                .frame(width: big ? 32 : 26, height: big ? 32 : 26)
                .background(Circle().fill(leader ? Theme.ink.opacity(0.15) : Color.white.opacity(0.12)))
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(name)
                        .font(Theme.rounded(big ? 20 : 16, .heavy))
                        .lineLimit(1)
                    if leader {
                        StickerIcon(name: "IconSmall-crown", size: big ? 26 : 22)
                    }
                    if moved > 0 {
                        Glyph("up", size: big ? 16 : 13)
                            .foregroundStyle(leader ? Theme.ink : Theme.success)
                    } else if moved < 0 {
                        Glyph("down", size: big ? 16 : 13)
                            .foregroundStyle(leader ? Theme.ink : Theme.danger)
                    }
                }
                if !note.isEmpty {
                    Text(note)
                        .font(Theme.rounded(big ? 14 : 12, .semibold))
                        .opacity(0.75)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if gained != 0 {
                Text((gained > 0 ? "+" : "") + String(gained))
                    .font(Theme.rounded(big ? 16 : 13, .black))
                    .monospacedDigit()
                    .foregroundStyle(gained > 0 ? Theme.ink : .white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(gained > 0 ? Theme.success : Theme.danger))
                    .scaleEffect(landed ? 1 : 1.3)
            }
            CountUp(value: Double(landed ? score : score - gained))
                .font(Theme.rounded(big ? 24 : 20, .black))
        }
        .foregroundStyle(leader ? Theme.ink : .white)
        .padding(.horizontal, 12)
        .padding(.vertical, big ? 11 : 9)
        .sticker(leader ? Theme.gold : Theme.surface2, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
        .onAppear {
            guard !landed else { return }
            // The points sit next to the old total for a beat, then the total counts up to take them.
            withAnimation(.easeInOut(duration: 0.9).delay(delay + 0.9)) {
                landed = true
            }
        }
    }
}
