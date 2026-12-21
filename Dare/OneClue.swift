import SwiftUI

// One Clue
//
// Cooperative with a twist. Each round one player is the Guesser. Everyone else sees the secret
// word and writes one single word clue for them, all at the same time. Then the twist: any clue
// written by two or more people cancels out and is wiped before the Guesser sees it. The Guesser
// gets only the clues that survived, and has one guess (or a free pass).
//
// A right guess scores a point for the whole room, and a personal point for the Guesser and for
// everyone whose clue made it through. A big room writes more clues, so more of them collide:
// that is the fun of it, and the reason to think a little sideways.
//
// The Guesser never sees the word or the wiped clues before guessing. On one phone passed around
// the clues are written behind the curtain, and the Guesser only gets the phone to guess.

/// A secret word, and a few clues for it that the pretend players write.
struct OneClueWord: Codable, Equatable {
    let word: String
    var hints: [String]? = nil
}

/// Content/<language>/party/oneclue.json.
struct OneClueFile: Codable {
    let words: [OneClueWord]
    /// Grown-up words, mixed in on a wild night.
    var wild: [OneClueWord]? = nil
}

final class OneClueRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case clue, guess, result, over
    }

    enum Outcome: String, Codable {
        case right, wrong, pass
    }

    /// Why a clue can't be sent as it is.
    enum Problem: String, Codable {
        case empty, spaces, theWord, tooLong

        var key: String { "oneclue.problem." + rawValue }
    }

    /// One clue that made it through.
    struct Clue: Codable, Equatable, Identifiable {
        /// The writer's seat.
        let id: Int
        let text: String
        /// Who wrote it. Only once the round is over.
        var name: String?
        /// This seat wrote it.
        var mine: Bool
    }

    /// A clue that two or more people wrote, and who wrote it.
    struct Wipe: Codable, Equatable, Identifiable {
        /// The clue boiled down, the same for every way of writing it.
        let key: String
        /// As the first of them typed it.
        let text: String
        let names: [String]
        var id: String { key }
    }

    /// A round already played, for the end of the game.
    struct Past: Codable, Equatable, Identifiable {
        let round: Int
        let word: String
        let guesser: String
        var outcome: Outcome
        var id: Int { round }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        /// Who is guessing this round.
        var guesser: String
        var guesserSeat: Int
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Skips and clocks sent for an earlier step are ignored.
        var step: Int
        /// Seconds on the clock for this step, and which clock it is (bumped when time is added).
        var timeLimit: Int
        var clock: Int
        /// How many clues are in, and how many people are writing one.
        var cluesIn: Int
        var writers: Int
        // This seat only.
        var seat: Int
        var isGuesser: Bool
        /// The secret word. Only for the clue writers, until the round is over.
        var word: String?
        /// Clues the pretend players pick from. Only for the clue writers while they write.
        var hints: [String]
        var myClue: String?
        /// This seat's clue matched somebody else's.
        var myClueWiped: Bool
        // The guess and the result.
        /// The clues the Guesser gets to see.
        var survivors: [Clue]
        /// The clues that cancelled out. Never on the Guesser's phone or the shared screen before the guess.
        var wiped: [Wipe]
        /// How many clues were wiped. Everyone may know how many.
        var wipedCount: Int
        var guess: String?
        var outcome: Outcome?
        /// The host counted a near miss as right.
        var counted: Bool
        /// What this seat scored this round.
        var gain: Int
        /// Words the room got, and rounds played so far.
        var roomScore: Int
        var played: Int
        /// Every round played, for the end.
        var history: [Past]
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case clue(String)
        case guess(String)
        case pass
        /// Host: the guess was basically right, a typo or a near miss. Count it.
        case countIt
        case next
        case again
        case skipWaiting(step: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
    }

    static let minPlayers = 3
    /// The fewest words a game can be dealt from.
    static let fewestWords = 8
    static let clueSeconds = 40
    static let guessSeconds = 30
    /// Added when the clock runs out before a single clue is in.
    static let extraSeconds = 20
    static let maxClue = 24
    static let maxGuess = 40

    /// Everyone guesses once in a small room. A big room plays eight rounds, so the game ends in time.
    static func rounds(players: Int) -> Int {
        min(max(players, 1), 8)
    }

    let game = PartyGame.oneclue
    private(set) var players: [String]
    let onePhone: Bool
    private let words: [OneClueWord]
    private var used: [Int] = []
    private(set) var phase = Phase.clue
    private(set) var round = 0
    private(set) var rounds: Int
    private var word = OneClueWord(word: "", hints: nil)
    /// The seats in the order they take a turn at guessing, shuffled once per game.
    private var order: [Int]
    /// How many times each seat has guessed, so the turns go around fairly.
    private var turns: [Int: Int] = [:]
    private(set) var guesser = 0
    /// Each writer's clue this round, as they typed it.
    private(set) var clues: [Int: String] = [:]
    private var guessText: String?
    private var outcome: Outcome?
    private var counted = false
    private(set) var scores: [Int]
    private(set) var roomScore = 0
    private var gains: [Int: Int] = [:]
    private(set) var history: [Past] = []
    private var away: Set<Int> = []
    private var extra = false
    /// Which clock is running for this step. Bumped when time is added, so every screen restarts it.
    private(set) var clock = 0

    init?(players: [String], file: OneClueFile?, settings: PartySettings) {
        guard players.count >= OneClueRules.minPlayers, let file = file else { return nil }
        let mixed = WildMix.mix(file.words, file.wild, share: settings.wild)
        let pool = PartyMemory.fresh(mixed, .oneclue, enough: 24) { $0.word }
            .filter { !OneClueRules.plain($0.word).isEmpty }
        guard pool.count >= OneClueRules.fewestWords else { return nil }
        self.players = players
        self.onePhone = settings.onePhone
        self.words = pool
        self.rounds = OneClueRules.rounds(players: players.count)
        self.scores = Array(repeating: 0, count: players.count)
        self.order = Array(0..<players.count).shuffled()
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// Where the game is: the round and the phase.
    var step: Int {
        round * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// While the clues are written, the host may go on once there is one. The Guesser can always
    /// be moved on, which counts as a pass.
    var canSkip: Bool {
        switch phase {
        case .clue: return !clues.isEmpty
        case .guess: return true
        default: return false
        }
    }

    /// Seconds on the clock right now. None when one phone is passed around.
    var timeLimit: Int {
        guard !onePhone else { return 0 }
        switch phase {
        case .clue: return extra ? PartyTimer.seconds(OneClueRules.extraSeconds) : PartyTimer.seconds(OneClueRules.clueSeconds)
        case .guess: return PartyTimer.seconds(OneClueRules.guessSeconds)
        default: return 0
        }
    }

    // MARK: Words and clues

    /// Text boiled down for comparing: lowercase, no accents, letters and numbers only.
    static func plain(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US")).lowercased()
        return String(folded.filter { $0.isLetter || $0.isNumber })
    }

    /// The same word, give or take a simple plural: "cheese" and "cheeses", "berry" and "berries".
    static func twins(_ a: String, _ b: String) -> Bool {
        if a == b || a + "s" == b || b + "s" == a || a + "es" == b || b + "es" == a {
            return true
        }
        if a.hasSuffix("y") && String(a.dropLast()) + "ies" == b { return true }
        if b.hasSuffix("y") && String(b.dropLast()) + "ies" == a { return true }
        return false
    }

    /// One line, trimmed.
    static func tidy(_ raw: String) -> String {
        raw.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// What is wrong with a clue for this word, or nil when it is good to go. One word, and not
    /// the secret word or anything with it inside.
    static func problem(_ raw: String, word: String) -> Problem? {
        let text = tidy(raw)
        if text.isEmpty { return .empty }
        if text.contains(where: { $0.isWhitespace }) { return .spaces }
        if text.count > maxClue { return .tooLong }
        let clue = plain(text)
        let secret = plain(word)
        if clue.isEmpty { return .empty }
        // A word of one or two letters hides inside too many others to rule them all out.
        if twins(clue, secret) || (secret.count >= 3 && clue.contains(secret)) { return .theWord }
        return nil
    }

    /// The guess says the word, near enough: case, little words, plurals and a slip of the thumb
    /// in a long word don't matter. Anything closer to a miss is the host's call.
    static func right(_ guess: String, _ word: String) -> Bool {
        let said = plain(guess)
        guard !said.isEmpty else { return false }
        return twins(said, plain(word)) || DoodleMatch.matches(guess, word)
    }

    /// The clues in groups of the same word. A group of one survives, the rest cancel out.
    private func clueGroups() -> [[Int]] {
        var groups: [[Int]] = []
        for seat in clues.keys.sorted() {
            let mine = OneClueRules.plain(clues[seat] ?? "")
            var merged = [seat]
            var kept: [[Int]] = []
            for group in groups {
                let same = group.contains { OneClueRules.twins(OneClueRules.plain(clues[$0] ?? ""), mine) }
                if same {
                    merged += group
                } else {
                    kept.append(group)
                }
            }
            kept.append(merged.sorted())
            groups = kept
        }
        return groups
    }

    /// The writers whose clue made it through.
    private var survivorSeats: [Int] {
        clueGroups().filter { $0.count == 1 }.flatMap { $0 }.sorted()
    }

    // MARK: Rounds

    /// The next Guesser: whoever here has guessed the fewest times, in the game's shuffled order.
    private func pickGuesser() -> Int {
        let here = order.filter { seats.contains($0) && !away.contains($0) }
        let pool = here.isEmpty ? order.filter { seats.contains($0) } : here
        let fewest = pool.map { turns[$0] ?? 0 }.min() ?? 0
        let pick = pool.first { (turns[$0] ?? 0) == fewest } ?? 0
        turns[pick, default: 0] += 1
        return pick
    }

    private func startRound() {
        round += 1
        var choices = Array(words.indices).filter { !used.contains($0) }
        if choices.isEmpty {
            used = []
            choices = Array(words.indices)
        }
        let pick = choices.randomElement() ?? 0
        used.append(pick)
        word = words[pick]
        PartyMemory.remember(.oneclue, word.word)
        guesser = pickGuesser()
        clues = [:]
        guessText = nil
        outcome = nil
        counted = false
        gains = [:]
        extra = false
        phase = .clue
        clock += 1
        moveOnIfReady()
    }

    private func startGuess() {
        guard phase == .clue else { return }
        phase = .guess
        extra = false
        clock += 1
        moveOnIfReady()
    }

    /// The guess is in, or passed, or the Guesser ran out of time or left.
    private func finishGuess(_ result: Outcome) {
        guard phase == .guess else { return }
        outcome = result
        if result == .right {
            award()
        }
        history.append(Past(round: round, word: word.word, guesser: name(guesser), outcome: result))
        phase = .result
        clock += 1
    }

    /// A word for the room: a point to the Guesser and to everyone whose clue survived.
    private func award() {
        roomScore += 1
        for seat in [guesser] + survivorSeats where scores.indices.contains(seat) {
            scores[seat] += 1
            gains[seat, default: 0] += 1
        }
    }

    private func name(_ seat: Int) -> String {
        players.indices.contains(seat) ? players[seat] : ""
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .clue: return seat != guesser && clues[seat] == nil
        case .guess: return seat == guesser
        default: return false
        }
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        switch phase {
        case .clue: return L("oneclue.step.clue")
        case .guess: return L("oneclue.step.guess")
        default: return ""
        }
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        moveOnIfReady()
    }

    /// A phone that walks in mid game is dealt in at once: it writes clues from the next one on,
    /// and joins the queue for a turn at guessing.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        order.append(players.count - 1)
        return true
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .clue(raw):
            guard phase == .clue, seats.contains(seat), seat != guesser, clues[seat] == nil else { return }
            let text = OneClueRules.tidy(raw)
            guard OneClueRules.problem(text, word: word.word) == nil else { return }
            clues[seat] = text
            moveOnIfReady()
        case let .guess(raw):
            guard phase == .guess, seat == guesser else { return }
            let text = String(OneClueRules.tidy(raw).prefix(OneClueRules.maxGuess))
            guard !text.isEmpty else { return }
            guessText = text
            finishGuess(OneClueRules.right(text, word.word) ? .right : .wrong)
        case .pass:
            guard phase == .guess, seat == guesser else { return }
            finishGuess(.pass)
        case .countIt:
            guard host, phase == .result, outcome == .wrong, !counted else { return }
            counted = true
            outcome = .right
            award()
            if let last = history.indices.last, history[last].round == round {
                history[last].outcome = .right
            }
        case .next:
            guard host, phase == .result else { return }
            if round >= rounds {
                phase = .over
                clock += 1
            } else {
                startRound()
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            roomScore = 0
            history = []
            rounds = OneClueRules.rounds(players: players.count)
            round = 0
            // The turns carry over, so whoever didn't get to guess last game goes first this time.
            order.shuffle()
            startRound()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            if phase == .clue {
                startGuess()
            } else if phase == .guess {
                finishGuess(.pass)
            }
        case let .timeUp(at, which):
            guard host, !onePhone, at == step, which == clock else { return }
            if phase == .clue {
                if !clues.isEmpty || extra {
                    startGuess()
                } else {
                    // Not a single clue yet: a little more time instead of a dead end.
                    extra = true
                    clock += 1
                }
            } else if phase == .guess {
                finishGuess(.pass)
            }
        }
    }

    /// The host can end the game whenever it is under way and not already on the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A round still being played is dropped; a round on its result counts.
    func finishNow() {
        guard canFinish else { return }
        if phase == .clue || phase == .guess {
            clues = [:]
        }
        phase = .over
        // Stops every clock still running, so a late time up is ignored.
        clock += 1
    }

    private func moveOnIfReady() {
        switch phase {
        case .clue:
            let writers = seats.filter { $0 != guesser && !away.contains($0) }
            if writers.allSatisfy({ clues[$0] != nil }) {
                startGuess()
            }
        case .guess:
            // The Guesser's phone is gone: the round is a pass, and nobody waits.
            if away.contains(guesser) {
                finishGuess(.pass)
            }
        default:
            break
        }
    }

    // MARK: Views

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let writer = seats.contains(seat) && seat != guesser
        let open = phase == .result
        let playing = phase == .clue || phase == .guess
        let counting = phase == .guess || open
        let groups = counting ? clueGroups() : []
        var survivors: [Clue] = []
        for group in groups where group.count == 1 {
            let writerSeat = group[0]
            survivors.append(Clue(id: writerSeat, text: clues[writerSeat] ?? "", name: open ? name(writerSeat) : nil, mine: writerSeat == seat))
        }
        // In alphabetical order, so the list says nothing about who wrote what or when.
        survivors.sort { first, second in
            let a = first.text.lowercased()
            let b = second.text.lowercased()
            return a != b ? a < b : first.id < second.id
        }
        let wipeGroups = groups.filter { $0.count >= 2 }
        // The wiped clues are for the writers' phones and the result. Never the Guesser's phone or
        // the shared screen, which the Guesser can see, before the guess.
        let showWiped = open || (phase == .guess && writer)
        var wiped: [Wipe] = []
        if showWiped {
            for group in wipeGroups {
                guard let first = group.first else { continue }
                let text = clues[first] ?? ""
                wiped.append(Wipe(key: OneClueRules.plain(text), text: text, names: group.map { name($0) }))
            }
            wiped.sort { $0.names.count != $1.names.count ? $0.names.count > $1.names.count : $0.text.lowercased() < $1.text.lowercased() }
        }
        let myClue = seats.contains(seat) ? clues[seat] : nil
        let mineWiped = myClue != nil && wipeGroups.contains { $0.contains(seat) }
        let writing = seats.filter { $0 != guesser && !away.contains($0) }.count
        return View(
            phase: phase,
            round: round,
            rounds: rounds,
            guesser: name(guesser),
            guesserSeat: guesser,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            timeLimit: timeLimit,
            clock: clock,
            cluesIn: clues.count,
            writers: writing,
            seat: seat,
            isGuesser: seat == guesser,
            word: (writer && playing) || open ? word.word : nil,
            hints: writer && phase == .clue ? (word.hints ?? []) : [],
            myClue: myClue,
            myClueWiped: counting && mineWiped,
            survivors: survivors,
            wiped: wiped,
            wipedCount: wipeGroups.reduce(0) { $0 + $1.count },
            guess: open ? guessText : nil,
            outcome: open ? outcome : nil,
            counted: open && counted,
            gain: open ? (gains[seat] ?? 0) : 0,
            roomScore: roomScore,
            played: history.count,
            history: phase == .over ? history : [],
            scores: PartyScore.ranked(players, scores)
        )
    }

    // MARK: Pretend players

    /// Clues a pretend player falls back on when a word came with none.
    static let spareClues = ["thing", "fun", "big", "small", "round", "everyday", "famous", "outside", "home", "old"]

    /// Every bot clue in the content, and the words it was written for, so a pretend Guesser can
    /// work back from the clues it is shown. It never sees the word itself.
    private static let index: [String: [String]] = {
        let file = ContentStore.shared.partyFile("oneclue", as: OneClueFile.self)
        var map: [String: [String]] = [:]
        for entry in (file?.words ?? []) + (file?.wild ?? []) {
            for hint in entry.hints ?? [] {
                map[OneClueRules.plain(hint), default: []].append(entry.word)
            }
        }
        return map
    }()

    /// The word that fits the most of these clues, if any of them is a clue the content knows.
    static func bestGuess(_ clues: [String]) -> String? {
        var votes: [String: Int] = [:]
        for clue in clues {
            for word in index[plain(clue)] ?? [] {
                votes[word, default: 0] += 1
            }
        }
        guard let top = votes.values.max() else { return nil }
        return votes.filter { $0.value == top }.map { $0.key }.sorted().randomElement()
    }

    /// Writers pick one of the word's clues at random, so two of them sometimes collide. A
    /// Guesser usually works the word out from what survived, and now and then misses or passes.
    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .clue:
            guard view.seat >= 0, !view.isGuesser, view.myClue == nil, let word = view.word else { return nil }
            let options = view.hints.filter { problem($0, word: word) == nil }
            if let pick = options.randomElement() {
                return .clue(pick)
            }
            guard let spare = spareClues.filter({ problem($0, word: word) == nil }).randomElement() else { return nil }
            return .clue(spare)
        case .guess:
            guard view.seat >= 0, view.isGuesser else { return nil }
            let roll = Int.random(in: 0..<10)
            if roll < 8, let best = bestGuess(view.survivors.map(\.text)) {
                return .guess(best)
            }
            if roll < 9, let any = view.survivors.randomElement() {
                return .guess(any.text)
            }
            return .pass
        default:
            return nil
        }
    }
}

// MARK: Screen

struct OneClueScreen: View {
    let view: OneClueRules.View
    let ctx: PartyContext
    @State private var text = ""
    @State private var startedAt = PartyClock.now()
    @FocusState private var typing: Bool
    @Environment(\.partyOnTV) private var onTV

    private var accent: Color { PartyGame.oneclue.accent }

    private func send(_ action: OneClueRules.Action) {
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

    /// The shared screen: a TV, an iPad, or the passed phone between turns. The Guesser can see it.
    private var onTable: Bool {
        ctx.seat < 0
    }

    /// A clue writer on their own phone, or behind the curtain.
    private var writer: Bool {
        ctx.seat >= 0 && !view.isGuesser
    }

    /// From this many players the host's button sits above the long lists, so it is never a scroll away.
    private var crowd: Bool {
        view.scores.count >= 8
    }

    var body: some View {
        PartyPage(game: .oneclue, kicker: kicker) {
            switch view.phase {
            case .clue:
                cluePhase
            case .guess:
                guessPhase
            case .result:
                result
            case .over:
                over
            }
        }
        .partySuspense(suspenseKey, game: .oneclue, title: suspenseTitle, bad: suspenseBad, climb: climb)
        .onChange(of: view.step) { _, _ in
            text = ""
        }
        .onChange(of: view.clock, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .partyTask(id: "oneclue-\(view.clock)") {
            await runClock()
        }
    }

    // MARK: Drumrolls

    /// A drumroll as the matching clues are wiped, and another before the answer.
    private var suspenseKey: String? {
        switch view.phase {
        case .guess: return "wipe\(view.round)"
        case .result: return "result\(view.round)"
        default: return nil
        }
    }

    private var suspenseTitle: String {
        view.phase == .result ? L("oneclue.suspense.result", ["name": view.guesser]) : L("oneclue.suspense.wipe")
    }

    private var suspenseBad: Bool {
        if view.phase == .result { return view.outcome != .right }
        return writer && view.wipedCount > 0
    }

    /// While the drums roll: the writers see the clues that collided, smallest pile up first.
    /// Before the answer, everyone sees what the Guesser said.
    private var climb: [String] {
        switch view.phase {
        case .guess:
            guard writer else { return [] }
            return view.wiped
                .sorted { $0.names.count < $1.names.count }
                .suffix(4)
                .map { L("oneclue.climb.wipe", ["clue": $0.text, "n": String($0.names.count)]) }
        case .result:
            if let guess = view.guess {
                return [L("oneclue.climb.guess", ["name": view.guesser, "guess": guess])]
            }
            return [L("oneclue.climb.pass", ["name": view.guesser])]
        default:
            return []
        }
    }

    // MARK: Clock

    /// Everyone on their own phone plays against the clock. One phone passed around does not.
    private var timed: Bool {
        !ctx.pass && (view.phase == .clue || view.phase == .guess) && view.timeLimit > 0
    }

    /// Only phones act when time runs out: never the TV, and never in the UI walkthrough.
    private var clockFires: Bool {
        timed && !onTV && !AppModel.isUITest
    }

    @ViewBuilder
    private var clockBar: some View {
        if timed {
            PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: PartyGame.oneclue.accent2)
        }
    }

    /// When the clock runs out: send whatever is typed, then the host moves the game on.
    private func runClock() async {
        guard clockFires else { return }
        let step = view.step
        let clock = view.clock
        let limit = view.timeLimit
        let phase = view.phase
        let end = PartyClock.shared.end("oneclue-\(clock)", seconds: Double(limit))
        guard await PartyClock.shared.wait(until: end) else { return }
        let typed = OneClueRules.tidy(text)
        if phase == .clue && writer && view.myClue == nil {
            if OneClueRules.problem(typed, word: view.word ?? "") == nil {
                typing = false
                send(.clue(typed))
            }
        } else if phase == .guess && view.isGuesser && ctx.seat >= 0 && !typed.isEmpty {
            typing = false
            send(.guess(typed))
        }
        // A moment for the last clues to arrive before the host calls time.
        guard await PartyClock.shared.wait(until: end.addingTimeInterval(1.5)), ctx.isHost else { return }
        send(.timeUp(step: step, clock: clock))
    }

    // MARK: Writing clues

    @ViewBuilder
    private var cluePhase: some View {
        if writer {
            wordCard
            if view.myClue == nil {
                clockBar
                clueEntry
            } else {
                PartyPill(text: L("oneclue.yours", ["clue": view.myClue ?? ""]), color: accent)
                PartyHeadline(L("oneclue.sent"), detail: L("oneclue.sent.detail"))
                clockBar
                PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
            }
        } else if ctx.seat >= 0 {
            guesserCard
            clockBar
            PartyNote(L("oneclue.clues.in", ["n": String(view.cluesIn), "of": String(view.writers)]))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            PartyHeadline(
                L("oneclue.table.clue", ["name": view.guesser]),
                detail: L(ctx.pass ? "oneclue.table.clue.pass" : "oneclue.table.clue.detail", ["name": view.guesser])
            )
            clockBar
            PartyNote(L("oneclue.clues.in", ["n": String(view.cluesIn), "of": String(view.writers)]))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    /// The secret word, for the clue writers only.
    private var wordCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("oneclue.word.lead", ["name": view.guesser]).uppercased())
                .font(Theme.rounded(12, .black))
                .opacity(0.6)
            Text((view.word ?? "").uppercased())
                .font(Theme.rounded(view.phase == .clue ? 38 : 26, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("oneclue-word")
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    /// What is wrong with the clue typed so far. Nothing to say while the box is empty.
    private var problem: OneClueRules.Problem? {
        OneClueRules.problem(text, word: view.word ?? "")
    }

    @ViewBuilder
    private var clueEntry: some View {
        PartyNote(L("oneclue.clue.detail", ["name": view.guesser]))
        PartyField(
            text: $text,
            placeholder: L("oneclue.clue.placeholder"),
            limit: OneClueRules.maxClue,
            id: "oneclue-clue-field",
            lines: 1,
            typing: $typing,
            onReturn: { sendClue() }
        )
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        if let problem = problem, problem != .empty {
            warning(L(problem.key))
        }
        let ready = problem == nil
        Button(L("oneclue.clue.send")) {
            sendClue()
        }
        .buttonStyle(ready ? BigButtonStyle.color(accent) : BigButtonStyle.off)
        .disabled(!ready)
        .accessibilityIdentifier("oneclue-clue-send")
        PartyNote(L("oneclue.clue.rule"))
    }

    private func sendClue() {
        let typed = OneClueRules.tidy(text)
        guard view.myClue == nil, OneClueRules.problem(typed, word: view.word ?? "") == nil else { return }
        typing = false
        PartyFX.play(.send)
        send(.clue(typed))
    }

    private func warning(_ text: String) -> some View {
        Text(text)
            .font(Theme.rounded(14, .heavy))
            .foregroundStyle(Theme.pink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("oneclue-problem")
    }

    /// The Guesser's phone while the others write: no word, just a warning not to peek.
    private var guesserCard: some View {
        HStack(spacing: 14) {
            StickerIcon(name: "Icon-eye-closed", size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("oneclue.you.guess"))
                    .font(Theme.rounded(24, .black))
                    .hardShadow(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("oneclue.you.guess.detail"))
                    .font(Theme.rounded(15, .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(16)
        .sticker(accent, radius: 24, depth: 5)
        .padding(.bottom, 5)
        .partyPop()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("oneclue-guesser")
    }

    // MARK: Guessing

    @ViewBuilder
    private var guessPhase: some View {
        if view.isGuesser && ctx.seat >= 0 {
            guessing
        } else if writer {
            wordCard
            mineLine
            wipedSection
            PartySection(L("oneclue.survivors.title"))
            survivorChips
            PartyHeadline(L("oneclue.writer.title", ["name": view.guesser]), detail: L("oneclue.writer.quiet", ["name": view.guesser]))
            clockBar
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            // The shared screen: the Guesser may be looking, so only what the Guesser sees.
            PartyHeadline(
                L("oneclue.table.guess", ["name": view.guesser]),
                detail: view.wipedCount > 0 ? L("oneclue.table.guess.wiped", ["n": String(view.wipedCount)]) : L("oneclue.table.guess.clean")
            )
            survivorChips
            clockBar
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    @ViewBuilder
    private var guessing: some View {
        PartyHeadline(L("oneclue.guess.title"), detail: guessDetail)
        clockBar
        survivorChips
        if view.wipedCount > 0 {
            PartyNote(L("oneclue.guess.wiped", ["n": String(view.wipedCount)]))
        }
        PartyField(
            text: $text,
            placeholder: L("oneclue.guess.placeholder"),
            limit: OneClueRules.maxGuess,
            id: "oneclue-guess-field",
            lines: 1,
            typing: $typing,
            onReturn: { sendGuess() }
        )
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        let ready = !OneClueRules.tidy(text).isEmpty
        Button(L("oneclue.guess.send")) {
            sendGuess()
        }
        .buttonStyle(ready ? BigButtonStyle.color(accent) : BigButtonStyle.off)
        .disabled(!ready)
        .accessibilityIdentifier("oneclue-guess-send")
        Button(L("oneclue.guess.pass")) {
            typing = false
            PartyFX.play(.pick)
            send(.pass)
        }
        .buttonStyle(BigButtonStyle.plainCompact)
        .accessibilityIdentifier("oneclue-pass")
        PartyNote(L("oneclue.guess.passNote"))
    }

    private var guessDetail: String {
        switch view.survivors.count {
        case 0: return L("oneclue.guess.none")
        case 1: return L("oneclue.guess.detail.one")
        default: return L("oneclue.guess.detail", ["n": String(view.survivors.count)])
        }
    }

    private func sendGuess() {
        let typed = OneClueRules.tidy(text)
        guard !typed.isEmpty, view.phase == .guess, view.isGuesser else { return }
        typing = false
        PartyFX.play(.send)
        send(.guess(typed))
    }

    /// How this writer's clue did.
    @ViewBuilder
    private var mineLine: some View {
        if let mine = view.myClue {
            PartyPill(
                text: L(view.myClueWiped ? "oneclue.mine.wiped" : "oneclue.mine.survived", ["clue": mine]),
                color: view.myClueWiped ? Theme.danger : accent
            )
        } else if ctx.seat >= 0 && !view.isGuesser {
            PartyPill(text: L("oneclue.mine.none"), color: Theme.surface2)
        }
    }

    /// The clues that made it through, as chips that stay readable with twenty three of them.
    @ViewBuilder
    private var survivorChips: some View {
        if view.survivors.isEmpty {
            PartyNote(L("oneclue.survivors.none"))
        } else {
            FlowLayout(spacing: 8) {
                ForEach(Array(view.survivors.enumerated()), id: \.element.id) { item in
                    chip(item.element)
                        .partyPop(delay: PartyFX.slow ? min(1.2, Double(item.offset) * 0.08) : 0)
                }
            }
            .padding(.bottom, 4)
            .accessibilityIdentifier("oneclue-survivors")
        }
    }

    private func chip(_ clue: OneClueRules.Clue) -> some View {
        VStack(spacing: 1) {
            Text(clue.text)
                .font(Theme.rounded(onTable ? 24 : 18, .black))
                .lineLimit(1)
            if let name = clue.name {
                Text(name)
                    .font(Theme.rounded(11, .bold))
                    .opacity(0.7)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .stickerCapsule(clue.mine || cluesScored ? Theme.gold : Theme.paper)
        .padding(.bottom, 3)
    }

    /// The word was got, so every clue that made it through earned its writer a point.
    private var cluesScored: Bool {
        view.phase == .result && view.outcome == .right
    }

    /// The clues that cancelled out, biggest pile first. A long list keeps its top few as rows
    /// and folds the rest into one line.
    @ViewBuilder
    private var wipedSection: some View {
        PartySection(L("oneclue.wiped.title"))
        if view.wiped.isEmpty {
            PartyNote(L("oneclue.wiped.none"))
        } else {
            ForEach(Array(view.wiped.prefix(OneClueScreen.wipeRows).enumerated()), id: \.element.id) { item in
                wipeRow(item.element)
                    .partyPop(delay: PartyFX.slow ? 0.12 * Double(item.offset) : 0)
            }
            if view.wiped.count > OneClueScreen.wipeRows {
                let rest = view.wiped.dropFirst(OneClueScreen.wipeRows).map { $0.text }
                PartyNote(L("oneclue.wiped.more", ["clues": rest.joined(separator: ", ")]))
            }
        }
    }

    /// The most wiped clues that get a row of their own.
    static let wipeRows = 6

    private func wipeRow(_ wipe: OneClueRules.Wipe) -> some View {
        HStack(spacing: 10) {
            StickerIcon(name: "Icon-stamp-strike", size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("oneclue.wiped.row", ["n": String(wipe.names.count), "clue": wipe.text]))
                    .font(Theme.rounded(16, .heavy))
                    .fixedSize(horizontal: false, vertical: true)
                Text(PartyNames.list(wipe.names))
                    .font(Theme.rounded(12.5, .semibold))
                    .opacity(0.75)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(wipe.text)
                .font(Theme.rounded(18, .black))
                .strikethrough(true, color: Theme.danger)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .sticker(Theme.surface2, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("oneclue-wiped")
    }

    // MARK: The result

    @ViewBuilder
    private var result: some View {
        PartyBanner(
            title: (view.word ?? "").uppercased(),
            detail: outcomeLine,
            color: bannerColor,
            icon: bannerIcon
        )
        .partyPop(delay: 0.1, slam: true)
        .accessibilityIdentifier("oneclue-result")
        HostLine(text: hostText, delay: 0.5)
        if view.outcome == .wrong && !view.counted {
            if ctx.isHost {
                Button(L("oneclue.countIt")) {
                    PartyFX.play(.done)
                    send(.countIt)
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("oneclue-countit")
                PartyNote(L("oneclue.countIt.detail"))
            }
        } else if view.counted {
            PartyNote(L("oneclue.counted"))
        }
        PartyPill(text: L("oneclue.room", ["n": String(view.roomScore), "of": String(view.played)]), color: accent)
        if ctx.seat >= 0 {
            PartyPill(text: myLine, color: view.gain > 0 ? accent : Theme.surface2)
        }
        if crowd {
            hostNext
        }
        PartySection(L("oneclue.survivors.title"))
        survivorChips
        wipedSection
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: accent)
        if !crowd {
            hostNext
        }
    }

    private var bannerColor: Color {
        switch view.outcome {
        case .right: return accent
        case .wrong: return Theme.danger
        default: return Theme.surface2
        }
    }

    private var bannerIcon: String {
        switch view.outcome {
        case .right: return "Icon-target"
        case .wrong: return "Icon-stamp-strike"
        default: return "Icon-question"
        }
    }

    private var outcomeLine: String {
        let guess = view.guess ?? ""
        switch view.outcome {
        case .right:
            return view.counted
                ? L("oneclue.result.counted", ["name": view.guesser, "guess": guess])
                : L("oneclue.result.right", ["name": view.guesser, "guess": guess])
        case .wrong:
            return L("oneclue.result.wrong", ["name": view.guesser, "guess": guess])
        default:
            return L("oneclue.result.pass", ["name": view.guesser])
        }
    }

    /// How this phone did this round.
    private var myLine: String {
        if view.gain > 0 {
            return L(view.isGuesser ? "oneclue.you.gain.guesser" : "oneclue.you.gain", ["n": String(view.gain)])
        }
        if view.myClueWiped {
            return L("oneclue.you.wiped")
        }
        return L("oneclue.you.miss")
    }

    /// The host's take, from a few lines per moment. The same line on every phone for the same round.
    private var hostText: String? {
        var moment = "pass"
        var count = 2
        if view.outcome == .right {
            moment = "right"
            count = 3
        } else if view.survivors.isEmpty && view.wipedCount > 0 {
            moment = "wipeout"
        } else if view.outcome == .wrong {
            moment = "wrong"
            count = 3
        }
        var sum = 0
        for byte in (moment + (view.word ?? "") + String(view.round)).utf8 {
            sum = (sum &* 31 &+ Int(byte)) & 0xFFFF
        }
        let pick = sum % count + 1
        return L("oneclue.host." + moment + String(pick), ["name": view.guesser, "word": (view.word ?? "").uppercased()])
    }

    /// The host's way on, or a word on who has it.
    @ViewBuilder
    private var hostNext: some View {
        if ctx.isHost {
            Button(L(view.round >= view.rounds ? "party.seeWinner" : "party.nextRound")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("oneclue-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    // MARK: The end

    @ViewBuilder
    private var over: some View {
        roomCard
        if !view.history.isEmpty {
            PartySection(L("oneclue.history"))
            ForEach(view.history) { past in
                PartyRow(
                    title: past.word.uppercased(),
                    detail: L("oneclue.history.by", ["name": past.guesser]),
                    value: L("oneclue.history." + past.outcome.rawValue),
                    highlight: past.outcome == .right
                )
            }
        }
        PartyFinal(scores: view.scores, game: .oneclue, ctx: ctx) {
            ctx.playAgain(PartyCoder.encode(OneClueRules.Action.again))
        }
    }

    /// The room's score: the words it got together, out of the rounds it played.
    private var roomCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("oneclue.final.room").uppercased())
                .font(Theme.rounded(12, .black))
                .opacity(0.7)
            Text(L("oneclue.final.score", ["n": String(view.roomScore), "of": String(view.played)]))
                .font(Theme.rounded(30, .black))
                .hardShadow(2)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(L(roomVerdict))
                .font(Theme.rounded(15, .heavy))
                .opacity(0.9)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(accent, radius: 22, depth: 4)
        .padding(.bottom, 4)
        .partyPop()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("oneclue-room")
    }

    private var roomVerdict: String {
        guard view.played > 0 else { return "oneclue.final.none" }
        if view.roomScore == view.played { return "oneclue.final.perfect" }
        if view.roomScore * 2 >= view.played { return "oneclue.final.good" }
        return "oneclue.final.rough"
    }
}
