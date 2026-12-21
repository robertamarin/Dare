import SwiftUI

// In Sync: how well do you know each other?
//
// Each round puts one player in the hot seat with a this-or-that about themselves, like
// "Would Sam rather be an hour early or ten minutes late?". They answer honestly and in secret.
// Everyone else guesses what they picked. A right guess is worth points, and the hot seat moves
// round the room so everyone gets the same number of turns in it.
//
// It is built for two (a couple, best friends) and works with a whole room too. At the end the
// game says how in sync the room is: the share of all guesses that were right.

struct SyncQuestion: Codable, Equatable {
    /// The question, with {name} where the hot seat's name goes.
    let q: String
    let a: String
    let b: String
}

struct SyncFile: Codable {
    let questions: [SyncQuestion]
    /// Grown-up questions, mixed in on a wild night.
    var wild: [SyncQuestion]? = nil
}

final class SyncRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case pick, reveal, over
    }

    /// One player's guess, once the answer is out.
    struct Guess: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let pick: Int
        let right: Bool
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        /// The question with the hot seat's name in it.
        var question: String
        /// The two things to choose between.
        var options: [String]
        /// Who is in the hot seat.
        var star: String
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Skips sent for an earlier step are ignored.
        var step: Int
        // This seat only.
        var seat: Int
        var isStar: Bool
        /// What this seat picked, once locked in.
        var myPick: Int?
        // The reveal.
        /// What the hot seat really picked.
        var answer: Int?
        var guesses: [Guess]
        /// Every guess this round was right.
        var allRight: Bool
        /// How in sync the room is so far: the share of all guesses that were right, out of 100.
        var sync: Int
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case pick(Int)
        case next
        case again
        case skipWaiting(step: Int)
    }

    /// Points for a right guess.
    static let right = 100

    /// The most rounds in a game, however big the room.
    static let mostRounds = 12

    /// How many times each player sits in the hot seat: more turns each in a small room.
    static func turnsEach(players: Int) -> Int {
        max(1, min(5, 10 / max(1, players)))
    }

    let game = PartyGame.sync
    private(set) var players: [String]
    private let questions: [SyncQuestion]
    private var used: [Int] = []
    private(set) var phase = Phase.pick
    private(set) var round = 0
    let rounds: Int
    /// The seat the hot seat starts from.
    private let firstStar: Int
    private var question: SyncQuestion
    /// The hot seat this round.
    private(set) var starSeat = 0
    /// What everyone picked this round, the hot seat's own answer included.
    private(set) var picks: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var away: Set<Int> = []
    /// One phone passed around, where nobody who sat out can come back mid game.
    private let onePhone: Bool
    /// Guesses made and guesses right, over the whole game.
    private(set) var guessesMade = 0
    private(set) var guessesRight = 0

    init?(players: [String], questions: [SyncQuestion], onePhone: Bool = false) {
        guard players.count >= PartyGame.sync.minPlayers, let first = questions.first else { return nil }
        self.players = players
        self.onePhone = onePhone
        self.questions = questions
        self.question = first
        self.rounds = min(players.count * SyncRules.turnsEach(players: players.count), SyncRules.mostRounds)
        // A room too big for everyone to get the hot seat starts at a random chair.
        self.firstStar = players.count > SyncRules.mostRounds ? Int.random(in: 0..<players.count) : 0
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// Where the game is: the round and the phase.
    var step: Int {
        round * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The share of all guesses that were right, out of 100.
    var sync: Int {
        guard guessesMade > 0 else { return 0 }
        return Int((Double(guessesRight) * 100 / Double(guessesMade)).rounded())
    }

    /// The host may skip the stragglers once the hot seat has answered and someone has guessed,
    /// or pass the hot seat on when it is the only one everybody is waiting for.
    var canSkip: Bool {
        phase == .pick && (picks[starSeat] != nil ? (picks.count >= 2 || alone) : starHoldsUp)
    }

    /// Everyone else who is here has guessed, and the hot seat still has not answered.
    private var starHoldsUp: Bool {
        guard phase == .pick, picks[starSeat] == nil else { return false }
        let others = seats.filter { $0 != starSeat && !away.contains($0) }
        return !others.isEmpty && others.allSatisfy { picks[$0] != nil }
    }

    /// The hot seat has answered and there is nobody at the table left to guess.
    private var alone: Bool {
        phase == .pick && picks[starSeat] != nil && picks.count < 2
            && !seats.contains { $0 != starSeat && !away.contains($0) }
    }

    private func startRound() {
        round += 1
        var choices = Array(questions.indices).filter { !used.contains($0) }
        if choices.isEmpty {
            used = []
            choices = Array(questions.indices)
        }
        let pick = choices.randomElement() ?? 0
        used.append(pick)
        PartyMemory.remember(.sync, questions[pick].q)
        question = questions[pick]
        picks = [:]
        phase = .pick
        starSeat = nextStar(from: (firstStar + round - 1) % players.count)
    }

    /// The seat whose turn it is, or the next one along who is still here.
    private func nextStar(from seat: Int) -> Int {
        for offset in 0..<players.count {
            let candidate = (seat + offset) % players.count
            if !away.contains(candidate) { return candidate }
        }
        return seat
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        return phase == .pick && picks[seat] == nil
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        guard phase == .pick else { return "" }
        return seat == starSeat ? L("sync.step.star") : L("sync.step.guess", ["name": players[starSeat]])
    }

    /// A phone that walks in mid game takes the next seat and plays from here on.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        return true
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        // The hot seat left before answering: the next one along takes it and the round starts over.
        if isAway, phase == .pick, seat == starSeat, picks[seat] == nil {
            starSeat = nextStar(from: (seat + 1) % players.count)
            picks = [:]
        }
        moveOnIfReady()
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .pick(choice):
            guard phase == .pick, seats.contains(seat), picks[seat] == nil, choice == 0 || choice == 1 else { return }
            picks[seat] = choice
            moveOnIfReady()
        case .next:
            guard host, phase == .reveal else { return }
            if round >= rounds {
                phase = .over
            } else {
                startRound()
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            guessesMade = 0
            guessesRight = 0
            round = 0
            // The questions already asked stay used, so a second game asks new ones.
            startRound()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            if picks[starSeat] == nil {
                // The hot seat went quiet: the next one along takes it, on the same question.
                starSeat = nextStar(from: (starSeat + 1) % players.count)
                picks = [:]
            } else if picks.count >= 2 {
                score()
            } else {
                // Nobody guessed and nobody is left to: the round is dropped and the game ends.
                finishNow()
            }
        }
    }

    /// The host can end the game whenever it is under way and not already on the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A round still being answered is dropped; a round already revealed keeps its points.
    func finishNow() {
        guard canFinish else { return }
        if phase == .pick {
            picks = [:]
        }
        phase = .over
    }

    private func moveOnIfReady() {
        guard phase == .pick, picks[starSeat] != nil else { return }
        let here = seats.filter { !away.contains($0) }
        if here.allSatisfy({ picks[$0] != nil }) && picks.count >= 2 {
            score()
        } else if alone && onePhone {
            // One phone and everyone else sat out: there is nobody to hand it to, so the game ends.
            // On everyone's phones a dropped guesser may come back, and the host can stop waiting.
            finishNow()
        }
    }

    private func score() {
        guard phase == .pick, let answer = picks[starSeat] else { return }
        for (seat, pick) in picks where seat != starSeat {
            guessesMade += 1
            if pick == answer {
                guessesRight += 1
                scores[seat] += SyncRules.right
            }
        }
        phase = .reveal
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let star = players[starSeat]
        let open = phase == .reveal
        let answer = open ? picks[starSeat] : nil
        let guesses: [Guess] = open ? picks.keys.sorted().filter { $0 != starSeat }.compactMap { index in
            guard let pick = picks[index] else { return nil }
            return Guess(seat: index, name: players[index], pick: pick, right: pick == answer)
        } : []
        return View(
            phase: phase,
            round: round,
            rounds: rounds,
            question: question.q.replacingOccurrences(of: "{name}", with: star),
            options: [question.a, question.b],
            star: star,
            // With only the hot seat left, the wait is for whoever dropped out.
            waitingFor: alone
                ? seats.filter { $0 != starSeat }.map { players[$0] }
                : seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            seat: seat,
            isStar: seat == starSeat,
            myPick: seats.contains(seat) ? picks[seat] : nil,
            answer: answer,
            guesses: guesses,
            allRight: !guesses.isEmpty && guesses.allSatisfy(\.right),
            sync: sync,
            scores: PartyScore.ranked(players, scores)
        )
    }

    static func bot(_ view: View) -> Action? {
        guard view.phase == .pick, view.myPick == nil else { return nil }
        return .pick(Int.random(in: 0...1))
    }
}

// MARK: Screen

struct SyncScreen: View {
    let view: SyncRules.View
    let ctx: PartyContext

    private var accent: Color { PartyGame.sync.accent }

    private func send(_ action: SyncRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The host's "Don't wait" for this step. The rules ignore it until there is enough to go on.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    private var kicker: String {
        view.phase == .over ? L("party.final") : L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])
    }

    /// The shared screen: a TV, an iPad, or the passed phone between turns.
    private var onTable: Bool {
        ctx.seat < 0
    }

    var body: some View {
        PartyPage(game: .sync, kicker: kicker) {
            switch view.phase {
            case .pick:
                questionCard
                picking
            case .reveal:
                questionCard
                reveal
            case .over:
                syncMeter(final: true)
                PartyFinal(scores: view.scores, game: .sync, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(SyncRules.Action.again))
                }
            }
        }
        .partySuspense(
            view.phase == .reveal ? "reveal\(view.round)" : nil,
            game: .sync,
            title: L("sync.suspense", ["name": view.star]),
            bad: view.phase == .reveal && !view.guesses.contains(where: \.right)
        )
    }

    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("sync.hotseat", ["name": view.star]).uppercased())
                .font(Theme.rounded(12, .black))
                .opacity(0.6)
            Text(view.question)
                .font(Theme.rounded(onTable ? 28 : 24, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("sync-question")
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    // MARK: Picking

    @ViewBuilder
    private var picking: some View {
        if ctx.seat >= 0 && view.myPick == nil {
            PartyNote(view.isStar ? L("sync.you.star") : L("sync.you.guess", ["name": view.star]))
            ForEach(0..<2, id: \.self) { index in
                Button {
                    PartyFX.play(.send)
                    send(.pick(index))
                } label: {
                    optionLabel(index, mark: nil)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sync-pick-\(index)")
            }
        } else if ctx.seat >= 0 {
            PartyHeadline(L("sync.locked"), detail: lockedDetail)
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            optionLabel(0, mark: nil)
            optionLabel(1, mark: nil)
            PartyHeadline(L("sync.waiting", ["name": view.star]), detail: L("sync.waiting.detail", ["name": view.star]))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    /// What this phone locked in, said back so nobody wonders whether it went through.
    private var lockedDetail: String {
        let choice = view.myPick.flatMap { view.options.indices.contains($0) ? view.options[$0] : nil } ?? ""
        return view.isStar
            ? L("sync.locked.star", ["pick": choice])
            : L("sync.locked.guess", ["name": view.star, "pick": choice])
    }

    /// One of the two choices. `mark` is how it did in the reveal: true for the real answer.
    private func optionLabel(_ index: Int, mark: Bool?) -> some View {
        let text = view.options.indices.contains(index) ? view.options[index] : ""
        let fill: Color = mark == true ? Theme.gold : (index == 0 ? accent : PartyGame.sync.accent2)
        let ink = mark == true
        return HStack(spacing: 12) {
            Text(index == 0 ? "A" : "B")
                .font(Theme.rounded(16, .black))
                .foregroundStyle(Theme.ink)
                .frame(width: 34, height: 34)
                .background(Theme.paper, in: Circle())
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
            Text(text)
                .font(Theme.rounded(onTable ? 22 : 19, .black))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if mark == true {
                Glyph("check", size: 22)
            }
        }
        .foregroundStyle(ink ? Theme.ink : .white)
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .sticker(fill, radius: 22, depth: 5)
        .padding(.bottom, 5)
        .opacity(mark == false ? 0.45 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: The reveal

    @ViewBuilder
    private var reveal: some View {
        if let answer = view.answer {
            optionLabel(0, mark: answer == 0)
                .partyPop(delay: 0.1, slam: answer == 0)
            optionLabel(1, mark: answer == 1)
                .partyPop(delay: 0.1, slam: answer == 1)
            PartyBanner(
                title: bannerTitle,
                detail: bannerDetail,
                color: view.guesses.contains(where: \.right) ? accent : Theme.danger,
                icon: PartyGame.sync.icon
            )
            if crowd {
                hostNext
            }
            if view.guesses.count > 1 {
                PartySection(L("sync.guessed"))
                ForEach(view.guesses) { guess in
                    PartyRow(
                        title: guess.name,
                        detail: view.options.indices.contains(guess.pick) ? view.options[guess.pick] : "",
                        value: guess.right ? "+" + String(SyncRules.right) : "0",
                        highlight: guess.right
                    )
                }
            }
            syncMeter(final: false)
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: accent)
        if !crowd || view.answer == nil {
            hostNext
        }
    }

    /// In a big room the host's button sits above the lists, so it is never a long scroll away.
    private var crowd: Bool {
        view.scores.count >= 8
    }

    /// The host's way on, or a word on who has it.
    @ViewBuilder
    private var hostNext: some View {
        if ctx.isHost {
            Button(L(view.round >= view.rounds ? "party.seeWinner" : "party.nextRound")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("sync-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    private var bannerTitle: String {
        let right = view.guesses.filter(\.right)
        if view.guesses.count == 1, let only = view.guesses.first {
            return L(only.right ? "sync.reveal.right" : "sync.reveal.wrong", ["name": only.name, "star": view.star])
        }
        if view.allRight { return L("sync.reveal.all", ["star": view.star]) }
        if right.isEmpty { return L("sync.reveal.none", ["star": view.star]) }
        return L("sync.reveal.some", ["n": String(right.count), "of": String(view.guesses.count)])
    }

    private var bannerDetail: String {
        let choice = view.answer.flatMap { view.options.indices.contains($0) ? view.options[$0] : nil } ?? ""
        return L("sync.reveal.detail", ["star": view.star, "pick": choice])
    }

    /// How in sync the room is: a bar that fills with the share of guesses that were right.
    private func syncMeter(final: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L(final ? "sync.meter.final" : "sync.meter"))
                    .font(Theme.rounded(final ? 20 : 15, .black))
                Spacer(minLength: 8)
                Text(String(view.sync) + "%")
                    .font(Theme.rounded(final ? 34 : 22, .black))
                    .hardShadow(2)
                    .accessibilityIdentifier("sync-percent")
            }
            GeometryReader { box in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.ink.opacity(0.5))
                    Capsule()
                        .fill(Theme.gold)
                        .frame(width: max(14, box.size.width * CGFloat(view.sync) / 100))
                }
            }
            .frame(height: 14)
            .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2.5))
            if final {
                Text(L(verdictKey))
                    .font(Theme.rounded(15, .heavy))
                    .opacity(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .sticker(Theme.surface2, radius: 22, depth: 4)
        .padding(.bottom, 4)
    }

    /// What the host makes of the final number.
    private var verdictKey: String {
        if view.sync >= 90 { return "sync.verdict.top" }
        if view.sync >= 70 { return "sync.verdict.high" }
        if view.sync >= 45 { return "sync.verdict.mid" }
        // "You two" only fits a game for two.
        return view.scores.count > 2 ? "sync.verdict.low.group" : "sync.verdict.low"
    }
}
