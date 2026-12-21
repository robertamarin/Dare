import SwiftUI

// Who Said That: everyone answers the same question about themselves in secret.
// Then the answers come up one at a time and everyone guesses who wrote each one.
// A right guess scores a point. Every wrong guess scores a point for the writer.
// On one passed phone, everyone guesses every answer in a single turn instead.

final class WhoSaidRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case write, guess, guessAll, reveal, over
    }

    struct Guess: Codable, Equatable, Identifiable {
        let name: String
        let guessed: String
        let right: Bool
        var id: String { name }
    }

    /// One answer to guess, on a passed phone where everyone guesses them all at once.
    struct Card: Codable, Equatable, Identifiable {
        /// Where the answer sits in the order they are revealed.
        let id: Int
        let text: String
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        var question: String
        var number: Int
        var total: Int
        var answer: String?
        var author: String?
        var guesses: [Guess]
        var scores: [PartyScore]
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Guesses and skips sent for an earlier step are ignored.
        var step: Int
        // This seat only.
        var seat: Int
        var answered: Bool
        var isMine: Bool
        /// The author made their pretend pick, so nobody can tell whose answer it is.
        var decoyDone: Bool
        var choices: [PartyChoice]
        var myGuess: String?
        /// One phone: every answer but this seat's own, to guess in one go.
        var cards: [Card]
        var lockedIn: Bool
        /// Seconds on the clock for this step, and which clock it is (bumped when time is added). No clock on one phone.
        var timeLimit: Int
        var clock: Int
    }

    enum Action: Codable, Equatable {
        case answer(String)
        case guess(Int, step: Int)
        /// One phone: a seat for every answer, in reveal order. The guesser's own answer is ignored.
        case guessAll([Int], step: Int)
        case next
        case again
        case skipWaiting(step: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
    }

    /// The fewest questions the game needs. Past the end of the list they come round again.
    static let minQuestions = 2
    static let maxAnswer = 80
    static let writeSeconds = 60
    static let guessSeconds = 25
    /// Added when the clock runs out before there are two answers to guess between.
    static let extraSeconds = 20
    /// From this many players, two rounds instead of three.
    static let midGroup = 8
    /// From this many players, one round is plenty: it already has an answer from everyone.
    static let bigGroup = 14

    /// How many rounds a room plays. Every answer written gets guessed, so a round grows with the
    /// room, and the bigger the room the fewer rounds it takes to fill about ten to twelve minutes.
    /// One passed phone goes round everybody twice a round, so it plays fewer.
    static func roundCount(players: Int, onePhone: Bool) -> Int {
        if onePhone { return players >= midGroup ? 1 : 2 }
        if players >= bigGroup { return 1 }
        if players >= midGroup { return 2 }
        return 3
    }

    let game = PartyGame.whosaid
    private(set) var players: [String]
    /// One phone passed around: everyone guesses all the answers in one turn.
    let onePhone: Bool
    private(set) var rounds: Int
    private let questions: [String]
    private var used: [Int] = []
    private(set) var phase = Phase.write
    private(set) var round = 0
    private var question = ""
    private(set) var answers: [Int: String] = [:]
    private(set) var order: [Int] = []
    private(set) var current = 0
    private(set) var guesses: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var away: Set<Int> = []
    /// Authors who made their pretend pick for the answer on screen.
    private var decoys: Set<Int> = []
    /// One phone: each guesser's picks, one per answer in reveal order.
    private var allGuesses: [Int: [Int]] = [:]
    /// Which clock is running for this step. Bumped whenever a step starts or time is added,
    /// so every screen restarts it and a late "time's up" for an old clock is ignored.
    private(set) var clock = 0
    private var extra = false

    init?(players: [String], questions: [String], onePhone: Bool = false) {
        guard players.count >= PartyGame.whosaid.minPlayers, questions.count >= WhoSaidRules.minQuestions else { return nil }
        self.players = players
        self.questions = questions
        self.onePhone = onePhone
        self.rounds = WhoSaidRules.roundCount(players: players.count, onePhone: onePhone)
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }
    private var author: Int? { order.indices.contains(current) ? order[current] : nil }

    /// Where the game is: the round, the answer on screen and the phase.
    var step: Int {
        round * 1000 + current * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The host may skip the stragglers: while writing only once there are two answers to guess between.
    var canSkip: Bool {
        switch phase {
        case .write: return answers.count >= 2
        case .guess, .guessAll: return true
        default: return false
        }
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
        PartyMemory.remember(.whosaid, questions[pick])
        question = questions[pick]
        answers = [:]
        order = []
        current = 0
        guesses = [:]
        decoys = []
        allGuesses = [:]
        phase = .write
        extra = false
        clock += 1
    }

    /// Seconds on the clock right now. None when one phone is passed around.
    var timeLimit: Int {
        guard !onePhone else { return 0 }
        switch phase {
        case .write: return extra ? WhoSaidRules.extraSeconds : PartyTimer.seconds(WhoSaidRules.writeSeconds)
        // It ends sooner still once everyone in the room has picked.
        case .guess: return PartyTimer.seconds(WhoSaidRules.guessSeconds)
        default: return 0
        }
    }

    /// Who a seat may guess: everyone who answered, except themselves.
    private func choices(for seat: Int) -> [Int] {
        order.filter { $0 != seat }.sorted()
    }

    /// A guess needs at least two names to pick from. With one, it would be a free point.
    private func canGuess(_ seat: Int) -> Bool {
        choices(for: seat).count >= 2
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .write:
            return answers[seat] == nil
        case .guess:
            // The author takes a pretend turn too, so the pass order and the waiting list give nothing away.
            if seat == author {
                return !decoys.contains(seat) && canGuess(seat)
            }
            return guesses[seat] == nil && canGuess(seat)
        case .guessAll:
            return allGuesses[seat] == nil && canGuess(seat)
        default:
            return false
        }
    }

    /// What a passed phone is for right now, said on the curtain. The author hears the same as everyone.
    func stepTitle(for seat: Int) -> String {
        switch phase {
        case .write: return L("whosaid.step.write")
        case .guess, .guessAll: return L("whosaid.step.guess")
        default: return ""
        }
    }

    /// A phone that walks in mid game takes the next seat and plays from here on.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        // A room that fills up as it plays drops the rounds it no longer has time for, never the one it is in.
        rounds = max(round, WhoSaidRules.roundCount(players: players.count, onePhone: onePhone))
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
        case let .answer(raw):
            let text = raw.split(whereSeparator: \.isNewline).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard phase == .write, seats.contains(seat), !text.isEmpty else { return }
            answers[seat] = String(text.prefix(WhoSaidRules.maxAnswer))
            moveOnIfReady()
        case let .guess(target, at):
            guard phase == .guess, at == step, isWaiting(for: seat), choices(for: seat).contains(target) else { return }
            if seat == author {
                // The author's pick never counts. It only keeps the secret.
                decoys.insert(seat)
            } else {
                guesses[seat] = target
            }
            moveOnIfReady()
        case let .guessAll(targets, at):
            guard phase == .guessAll, at == step, isWaiting(for: seat), targets.count == order.count else { return }
            let allowed = choices(for: seat)
            for (index, target) in targets.enumerated() where order[index] != seat {
                guard allowed.contains(target) else { return }
            }
            allGuesses[seat] = targets
            moveOnIfReady()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            switch phase {
            case .write: startGuessing()
            case .guess: reveal()
            case .guessAll: startReveals()
            default: break
            }
        case let .timeUp(at, which):
            guard host, !onePhone, at == step, which == clock else { return }
            switch phase {
            case .write:
                if answers.count >= 2 || extra {
                    // With fewer than two answers even after the extra time, this moves on to the next question.
                    startGuessing()
                } else {
                    // Not enough to guess between yet: a little more time instead of a dead end.
                    extra = true
                    clock += 1
                }
            case .guess:
                reveal()
            default:
                break
            }
        case .next:
            guard host, phase == .reveal else { return }
            if current + 1 < order.count {
                current += 1
                if onePhone {
                    // Everyone already guessed: the table walks through the reveals.
                    loadGuesses()
                    reveal()
                } else {
                    guesses = [:]
                    decoys = []
                    phase = .guess
                    clock += 1
                    moveOnIfReady()
                }
            } else if round < rounds {
                startRound()
            } else {
                phase = .over
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            rounds = WhoSaidRules.roundCount(players: players.count, onePhone: onePhone)
            round = 0
            startRound()
        }
    }

    /// The host can end the game at any point before the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. Answers already revealed have been scored and count. Guesses on the answer
    /// being guessed, and one phone's guesses for answers not yet revealed, are dropped unscored.
    func finishNow() {
        guard canFinish else { return }
        if phase != .reveal {
            guesses = [:]
        }
        decoys = []
        allGuesses = [:]
        phase = .over
        // Stops every clock still running, so a late time up is ignored.
        clock += 1
        extra = false
    }

    private func moveOnIfReady() {
        let here = seats.filter { !away.contains($0) }
        if phase == .write, here.allSatisfy({ answers[$0] != nil }) {
            startGuessing()
        } else if phase == .guess, here.allSatisfy({ !isWaiting(for: $0) }) {
            reveal()
        } else if phase == .guessAll, here.allSatisfy({ !isWaiting(for: $0) }) {
            startReveals()
        }
    }

    private func startGuessing() {
        // Every answer written gets its moment, once, in a random order. Nobody typed for nothing.
        order = answers.keys.shuffled()
        current = 0
        guesses = [:]
        decoys = []
        allGuesses = [:]
        if order.count < 2 {
            // Not enough answers to guess between.
            phase = round < rounds ? .write : .over
            if phase == .write {
                startRound()
            }
            return
        }
        phase = onePhone ? .guessAll : .guess
        clock += 1
        moveOnIfReady()
    }

    /// One phone: everyone is in, so start revealing from the first answer.
    private func startReveals() {
        current = 0
        loadGuesses()
        reveal()
    }

    /// One phone: the guesses for the answer on screen, out of everyone's picks.
    private func loadGuesses() {
        guesses = [:]
        guard let author = author else { return }
        for (guesser, targets) in allGuesses where guesser != author && targets.indices.contains(current) {
            guesses[guesser] = targets[current]
        }
    }

    private func reveal() {
        guard let author = author else { return }
        for (guesser, target) in guesses {
            if target == author {
                scores[guesser] += 1
            } else {
                scores[author] += 1
            }
        }
        phase = .reveal
        // Stops every clock still running for the guess.
        clock += 1
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .reveal
        let writer = author
        let lines: [Guess] = open ? guesses.keys.sorted().map { guesser in
            Guess(name: players[guesser], guessed: players[guesses[guesser] ?? 0], right: guesses[guesser] == writer)
        } : []
        let showAnswer = phase == .guess || phase == .reveal
        let picking = phase == .guess || phase == .guessAll
        var cards: [Card] = []
        if phase == .guessAll && seats.contains(seat) {
            for index in order.indices where order[index] != seat {
                cards.append(Card(id: index, text: answers[order[index]] ?? ""))
            }
        }
        return View(
            phase: phase,
            round: round,
            rounds: rounds,
            question: question,
            number: current + 1,
            total: order.count,
            answer: showAnswer ? writer.flatMap { answers[$0] } : nil,
            author: open ? writer.map { players[$0] } : nil,
            guesses: lines,
            scores: PartyScore.ranked(players, scores),
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            seat: seat,
            answered: answers[seat] != nil,
            isMine: writer == seat && showAnswer,
            decoyDone: decoys.contains(seat),
            choices: picking ? choices(for: seat).map { PartyChoice(seat: $0, name: players[$0]) } : [],
            myGuess: guesses[seat].map { players[$0] },
            cards: cards,
            lockedIn: allGuesses[seat] != nil,
            timeLimit: timeLimit,
            clock: clock
        )
    }

    static let botLines = [
        "I once ate a whole cake by myself", "Karaoke, every time", "My cat runs my life",
        "I still sleep with the hallway light on", "I can name every state in order", "Pancakes for dinner",
    ]

    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .write:
            return view.answered ? nil : .answer(botLines.randomElement() ?? "Something")
        case .guess:
            guard view.choices.count >= 2 else { return nil }
            if view.isMine {
                // The pretend pick, so the author looks like everyone else.
                guard !view.decoyDone else { return nil }
            } else {
                guard view.myGuess == nil else { return nil }
            }
            return view.choices.randomElement().map { .guess($0.seat, step: view.step) }
        case .guessAll:
            guard !view.lockedIn, !view.cards.isEmpty, view.choices.count >= 2 else { return nil }
            var targets = Array(repeating: -1, count: view.total)
            for card in view.cards where targets.indices.contains(card.id) {
                targets[card.id] = view.choices.randomElement()?.seat ?? -1
            }
            return .guessAll(targets, step: view.step)
        default:
            return nil
        }
    }
}

// MARK: Screen

struct WhoSaidScreen: View {
    let view: WhoSaidRules.View
    let ctx: PartyContext
    @State private var text = ""
    /// One phone: the name picked for each answer, by its place in the reveal order.
    @State private var picks: [Int: Int] = [:]
    @State private var startedAt = PartyClock.now()
    @FocusState private var typing: Bool
    @Environment(\.partyOnTV) private var onTV

    private func send(_ action: WhoSaidRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The screen the whole room watches: a TV, or the phone lying on the table when it's passed around.
    private var big: Bool {
        ctx.seat == PartySeat.table
    }

    /// The host's "Don't wait" for this step. The rules ignore it until there is enough to go on.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    private var kicker: String {
        view.phase == .over ? L("party.final") : L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])
    }

    var body: some View {
        PartyPage(game: .whosaid, kicker: kicker) {
            switch view.phase {
            case .write: write
            case .guess: guess
            case .guessAll: guessAll
            case .reveal:
                WhoSaidReveal(view: view, ctx: ctx, big: big, quiet: onTV)
                    .id(view.number)
            case .over: PartyFinal(scores: view.scores, game: .whosaid, ctx: ctx) { ctx.playAgain(PartyCoder.encode(WhoSaidRules.Action.again)) }
            }
        }
        .partySuspense(view.phase == .reveal ? "reveal\(view.round)-\(view.number)" : nil, game: .whosaid, title: L("whosaid.suspense"))
        .onChange(of: view.phase) { _, _ in
            text = ""
            picks = [:]
        }
        .onChange(of: view.round) { _, _ in
            // A round skipped for too few answers goes from writing to writing: the box still clears.
            text = ""
            picks = [:]
        }
        .onChange(of: view.clock, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .partyTask(id: "whosaid-\(view.clock)") {
            await runClock()
        }
    }

    // MARK: Clock

    /// A game on everyone's own phone plays against the clock, and every screen shows it, the TV too.
    /// One phone passed around has no clock (the rules give it none).
    private var clockShown: Bool {
        !ctx.pass && (view.phase == .write || view.phase == .guess) && view.timeLimit > 0
    }

    /// Only the phones act when time runs out. Never the TV, and never in the UI walkthrough.
    private var clockFires: Bool {
        clockShown && !onTV && !AppModel.isUITest
    }

    @ViewBuilder
    private var clockBar: some View {
        if clockShown {
            PartyClockBar(limit: view.timeLimit, startedAt: startedAt)
        }
    }

    /// When the clock runs out: send whatever is typed, then the host moves the game on.
    private func runClock() async {
        guard clockFires else { return }
        let step = view.step
        let clock = view.clock
        let limit = view.timeLimit
        let phase = view.phase
        let end = PartyClock.shared.end("whosaid-\(clock)", seconds: Double(limit))
        guard await PartyClock.shared.wait(until: end) else { return }
        if phase == .write && ctx.seat >= 0 && !view.answered {
            let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !typed.isEmpty {
                typing = false
                send(.answer(typed))
            }
        }
        // A moment for the last answers to arrive before the host calls time.
        guard await PartyClock.shared.wait(until: end.addingTimeInterval(1.5)), ctx.isHost else { return }
        send(.timeUp(step: step, clock: clock))
    }

    // MARK: Write

    private var questionCard: some View {
        Text(view.question)
            .font(Theme.rounded(big ? 34 : 23, .black))
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(big ? 24 : 20)
            .sticker(Theme.paper, radius: 26, depth: 6)
            .padding(.bottom, 6)
            .accessibilityIdentifier("whosaid-question")
    }

    /// What to do right now, in one short line.
    private func nowLine(_ text: String) -> some View {
        Text(text)
            .font(Theme.rounded(17, .heavy))
            .foregroundStyle(Theme.gold)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var write: some View {
        questionCard
        clockBar
        if ctx.seat >= 0 && !view.answered {
            nowLine(L("whosaid.now.write"))
            TextField("", text: $text, prompt: Text(L("whosaid.placeholder")).foregroundColor(Color.white.opacity(0.45)), axis: .vertical)
                .lineLimit(2...4)
                .font(Theme.rounded(20, .heavy))
                .focused($typing)
                .submitLabel(.done)
                .padding(16)
                .sticker(Theme.surface2, radius: 18, depth: 4)
                .padding(.bottom, 4)
                .accessibilityIdentifier("whosaid-field")
                .onChange(of: text) { _, value in
                    // Return puts the keyboard away instead of starting a new line, so Send is never hidden.
                    if value.contains(where: \.isNewline) {
                        text = String(value.filter { !$0.isNewline }.prefix(WhoSaidRules.maxAnswer))
                        typing = false
                    } else if value.count > WhoSaidRules.maxAnswer {
                        text = String(value.prefix(WhoSaidRules.maxAnswer))
                    }
                }
            let ready = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            Button(L("whosaid.send")) {
                typing = false
                send(.answer(text))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.whosaid.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("whosaid-send")
            PartyNote(L("whosaid.trick"))
        } else if big {
            PartyHeadline(L("whosaid.table.write"), detail: L("whosaid.table.write.detail"))
            HostLine(text: HostSays("whosaid.write", salt: view.question), delay: 0.5)
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            PartyHeadline(L("whosaid.writing"), detail: L("whosaid.writing.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    // MARK: Guess

    @ViewBuilder
    private var guess: some View {
        WhoSaidAnswerCard(view: view, big: big)
        clockBar
        if view.isMine && ctx.seat >= 0 && !view.decoyDone && view.choices.count >= 2 {
            // A pretend pick, so whoever is watching can't tell this one is yours.
            PartyHeadline(L("whosaid.yours"), detail: L("whosaid.decoy"))
            PartyPicker(choices: view.choices, accent: PartyGame.whosaid.accent, confirmKey: "whosaid.confirm") { seat in
                send(.guess(seat, step: view.step))
            }
        } else if view.isMine {
            PartyHeadline(L("whosaid.yours"), detail: L("whosaid.yours.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else if ctx.seat >= 0 && view.myGuess == nil && view.choices.count >= 2 {
            PartyHeadline(L("whosaid.guess.title"), detail: L("whosaid.rule"))
            PartyPicker(choices: view.choices, accent: PartyGame.whosaid.accent, confirmKey: "whosaid.confirm") { seat in
                send(.guess(seat, step: view.step))
            }
        } else if big {
            PartyHeadline(L("whosaid.table.guess"), detail: L("whosaid.rule"))
            HostLine(text: HostSays("whosaid.guess", salt: (view.answer ?? "") + String(view.number)), delay: 0.5)
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            PartyHeadline(L("whosaid.guessing"), detail: view.myGuess.map { L("whosaid.mine", ["name": $0]) } ?? "")
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    // MARK: One phone: every answer in one turn

    @ViewBuilder
    private var guessAll: some View {
        questionCard
        if ctx.seat >= 0 && !view.lockedIn && !view.cards.isEmpty && view.choices.count >= 2 {
            PartyHeadline(L("whosaid.all.title"), detail: L("whosaid.all.detail"))
            ForEach(view.cards) { card in
                guessCard(card)
            }
            let ready = view.cards.allSatisfy { picks[$0.id] != nil }
            Button(ready ? L("whosaid.all.send") : L("whosaid.all.pick")) {
                PartyFX.play(.send)
                let targets = (0..<view.total).map { picks[$0] ?? -1 }
                send(.guessAll(targets, step: view.step))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.whosaid.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("whosaid-send-all")
            PartyNote(L("whosaid.rule"))
        } else {
            PartyHeadline(L("whosaid.guessing"), detail: L("whosaid.all.waiting"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    private func guessCard(_ card: WhoSaidRules.Card) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\u{201C}" + card.text + "\u{201D}")
                .font(Theme.rounded(20, .black))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 6) {
                ForEach(view.choices) { choice in
                    let on = picks[card.id] == choice.seat
                    Button {
                        PartyFX.play(.pick)
                        picks[card.id] = choice.seat
                    } label: {
                        Text(choice.name)
                            .font(Theme.rounded(14, .heavy))
                            .lineLimit(1)
                            .foregroundStyle(on ? Theme.ink : .white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .stickerCapsule(on ? Theme.gold : Theme.surface2, depth: 2, line: 2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("whosaid-pick-\(card.id)-\(choice.seat)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(Theme.paper, radius: 22, depth: 5)
        .padding(.bottom, 4)
    }
}

/// The answer everyone is guessing about, on a gold card. Huge on the big screen.
private struct WhoSaidAnswerCard: View {
    let view: WhoSaidRules.View
    let big: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("whosaid.count", ["n": String(view.number), "of": String(view.total)]))
                .font(Theme.rounded(big ? 15 : 12, .black))
                .opacity(0.7)
            Text("\u{201C}" + (view.answer ?? "") + "\u{201D}")
                .font(Theme.rounded(big ? 38 : 26, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("whosaid-answer")
            Text(view.question)
                .font(Theme.rounded(big ? 17 : 13, .bold))
                .opacity(0.7)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(big ? 24 : 20)
        .sticker(Theme.gold, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }
}

// MARK: Reveal

/// One answer's reveal, played as a show. The guesses come in one by one with no verdict,
/// a mystery card holds the room for a beat, then the writer's name slams down, every guess turns
/// right or wrong, the points land and the Host reacts. Then the scores and the host's button.
private struct WhoSaidReveal: View {
    let view: WhoSaidRules.View
    let ctx: PartyContext
    let big: Bool
    /// The TV stays quiet: sounds come from the phones.
    let quiet: Bool
    @State private var unmasked = !PartyFX.slow
    @State private var finished = !PartyFX.slow

    private func send(_ action: WhoSaidRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The gap between guesses coming in.
    private var gap: Double {
        // A full house of guesses comes in quicker, so the name is never long in coming.
        PartyFX.slow ? min(0.35, 3.0 / Double(max(view.guesses.count, 1))) : 0
    }

    /// When the writer is named: after the last guess is in and a held breath.
    private var unmaskAt: Double {
        PartyFX.slow ? 0.5 + gap * Double(view.guesses.count) + 0.7 : 0
    }

    private var author: String {
        view.author ?? ""
    }

    /// Wrong guesses: each one is a point for the writer.
    private var fooled: Int {
        view.guesses.filter { !$0.right }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            WhoSaidAnswerCard(view: view, big: big)
            if !view.guesses.isEmpty {
                PartySection(L("whosaid.guesses"))
                ForEach(Array(view.guesses.enumerated()), id: \.element.id) { item in
                    guessRow(item.element)
                        .partyPop(delay: gap * Double(item.offset))
                }
            }
            authorCard
            // The line only exists once the writer is named, so its delay counts from then.
            HostLine(text: hostLine, delay: 0.7)
            if finished {
                // In a big room the host's button comes before the long scoreboard.
                if view.scores.count >= 8 {
                    nextButton
                }
                PartySection(L("party.scores"))
                PartyScores(scores: view.scores, color: PartyGame.whosaid.accent)
                if view.scores.count < 8 {
                    nextButton
                }
            }
        }
        .task {
            guard !unmasked else { return }
            try? await Task.sleep(for: .seconds(unmaskAt))
            withAnimation(.spring(response: 0.45, dampingFraction: 0.62)) {
                unmasked = true
            }
            if !quiet {
                PartyFX.play(.land)
            }
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation(.easeOut(duration: 0.3)) {
                finished = true
            }
        }
    }

    /// One guess. No verdict until the writer is named, then gold and +1 if right.
    private func guessRow(_ line: WhoSaidRules.Guess) -> some View {
        let right = unmasked && line.right
        let wrong = unmasked && !line.right
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(line.name)
                    .font(Theme.rounded(big ? 21 : 16, .heavy))
                    .lineLimit(1)
                Text(L("whosaid.guessed", ["name": line.guessed]))
                    .font(Theme.rounded(big ? 16 : 12.5, .semibold))
                    .opacity(0.75)
            }
            Spacer(minLength: 0)
            if right {
                Text(L("whosaid.plusOne"))
                    .font(Theme.rounded(big ? 26 : 20, .black))
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            } else if wrong {
                Text(L("whosaid.fooledBy", ["name": author]))
                    .font(Theme.rounded(big ? 15 : 12, .black))
                    .opacity(0.8)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(right ? Theme.ink : .white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .sticker(right ? Theme.gold : (wrong ? Theme.surface : Theme.surface2), radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 3)
    }

    /// What the writer scored: a point for every wrong guess.
    private var fooledLine: String {
        if view.guesses.isEmpty { return L("whosaid.noGuesses") }
        return fooled == 0 ? L("whosaid.fooled.none") : L("whosaid.fooled", ["n": String(fooled)])
    }

    @ViewBuilder
    private var authorCard: some View {
        if unmasked {
            HStack(spacing: 14) {
                StickerIcon(name: PartyGame.whosaid.icon, size: big ? 84 : 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("whosaid.reveal", ["name": author]))
                        .font(Theme.rounded(big ? 36 : 27, .black))
                        .hardShadow(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(fooledLine)
                        .font(Theme.rounded(big ? 19 : 15, .bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(16)
            .sticker(PartyGame.whosaid.accent, radius: 24, depth: 5)
            .padding(.bottom, 5)
            .transition(.scale(scale: 1.6).combined(with: .opacity))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("party-banner")
        } else {
            HStack(spacing: 14) {
                StickerIcon(name: "Icon-question", size: big ? 84 : 64)
                    .phaseAnimator([false, true]) { content, up in
                        content.rotationEffect(.degrees(up ? 8 : -8))
                    } animation: { _ in
                        .easeInOut(duration: 0.35)
                    }
                Text(L("whosaid.mystery"))
                    .font(Theme.rounded(big ? 30 : 23, .black))
                    .hardShadow(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(16)
            .sticker(Theme.surface2, radius: 24, depth: 5)
            .padding(.bottom, 5)
            .transition(.opacity)
        }
    }

    /// The host's take: the writer fooled everyone, nobody, or some of the room.
    private var hostLine: String? {
        guard unmasked, !view.guesses.isEmpty else { return nil }
        let moment = fooled == view.guesses.count ? "whosaid.fooledAll" : fooled == 0 ? "whosaid.obvious" : "whosaid.some"
        return HostSays(moment, ["name": author], salt: author + String(view.round) + String(view.number))
    }

    private var nextKey: String {
        if view.number >= view.total {
            return view.round >= view.rounds ? "party.seeWinner" : "party.nextRound"
        }
        return "whosaid.next"
    }

    @ViewBuilder
    private var nextButton: some View {
        if ctx.isHost {
            Button(L(nextKey)) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.whosaid.accent))
            .accessibilityIdentifier("whosaid-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}
