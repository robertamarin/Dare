import SwiftUI

// Great Minds
//
// A prompt with lots of fair answers comes up, like "Name a pizza topping". Everyone writes one
// short answer at the same time, so a room of twenty four is as quick as a room of four. The goal
// is to match the crowd, not to be clever: you score a point for every other player who wrote the
// same thing as you. Whoever is the only one left on their own in a round, the lone wolf, loses a
// point.
//
// Answers are boiled down before they are compared, so "Pepperoni" and "pepperonis" are the same
// answer. Typos still happen, so during the reveal the host can merge two answers that mean the
// same thing, and the round is scored again.

/// The content file: prompts with lots of fair answers.
struct GreatMindsFile: Codable {
    struct Prompt: Codable, Equatable {
        let prompt: String
        /// What most people would write. The pretend players answer from these.
        var likely: [String]?
    }

    let prompts: [Prompt]
    /// Grown-up prompts, mixed in on a wild night.
    var wild: [Prompt]? = nil
}

final class GreatMindsRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case answer, reveal, over
    }

    /// Everyone who wrote the same answer, once the round is counted.
    struct Crowd: Codable, Equatable, Identifiable {
        /// The answer boiled down. Two answers with the same key are the same answer.
        let key: String
        /// The answer as most of them wrote it.
        let text: String
        let names: [String]
        let seats: [Int]
        var id: String { key }
        var size: Int { names.count }
        /// What each of them scored for it: one for every other player in the crowd.
        var points: Int { max(0, names.count - 1) }
    }

    /// The two players who wrote the same thing the most times over the whole game.
    struct Meld: Codable, Equatable {
        let names: [String]
        let times: Int
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        var prompt: String
        /// What most people would write, while the answers are open. Only the pretend players read it.
        var likely: [String]
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Skips, clocks and merges sent for an earlier step are ignored.
        var step: Int
        /// Seconds on the clock for this step, and which clock it is (bumped when time is added).
        var timeLimit: Int
        var clock: Int
        var playerCount: Int
        // This seat only.
        var seat: Int
        var answered: Bool
        var myAnswer: String?
        // The reveal.
        /// Every answer and who wrote it, the biggest crowd first.
        var crowds: [Crowd]
        /// The only lone wolf of the round, who loses a point. Nil when there is not exactly one.
        var wolf: String?
        var wolfSeat: Int?
        /// The lone wolf had a point to lose, and lost it.
        var wolfLost: Bool
        /// What this seat scored this round. Minus one for a lone wolf who lost a point.
        var gain: Int
        /// How many answers the host has merged into others this round.
        var merges: Int
        var answerCount: Int
        // The end.
        var meld: Meld?
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case answer(String)
        case next
        case again
        case skipWaiting(step: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
        /// Host, during the reveal: the answer `from` means the same as `into`, so they count as one.
        case merge(from: String, into: String, step: Int)
        /// Host, during the reveal: every merge of this round is taken back.
        case unmerge(step: Int)
    }

    static let minPlayers = 3
    /// The fewest prompts the game will start with.
    static let fewest = 8
    static let answerSeconds = 30
    /// Added when the clock runs out before there are two answers to compare.
    static let extraSeconds = 15
    static let maxAnswer = 32
    /// What the only lone wolf of a round loses.
    static let wolfPenalty = 1

    /// A quick game. A big room takes longer over each reveal, so it plays fewer rounds.
    static func rounds(players: Int) -> Int {
        if players <= 8 { return 8 }
        return players <= 15 ? 6 : 5
    }

    /// Answers grouped under one key, while the rules work out the round.
    private struct Bunch {
        let key: String
        let seats: [Int]
    }

    let game = PartyGame.greatminds
    private(set) var players: [String]
    /// One phone passed around: nobody plays against a clock.
    let onePhone: Bool
    private let prompts: [GreatMindsFile.Prompt]
    private var used: [Int] = []
    private(set) var phase = Phase.answer
    private(set) var round = 0
    let rounds: Int
    private var current = GreatMindsFile.Prompt(prompt: "", likely: [])
    /// What each seat wrote this round, tidied up.
    private(set) var answers: [Int: String] = [:]
    /// Answers the host merged this round: the key that joins, and the key it joins.
    private var merged: [String: String] = [:]
    private(set) var scores: [Int]
    /// The scores as they stood before this round, so a merge can score the round again.
    private var before: [Int]
    private var gains: [Int: Int] = [:]
    /// The only lone wolf of this round, if there is exactly one.
    private(set) var wolf: Int?
    private var wolfLost = false
    /// Every crowd of two or more, by round, for the pair who matched the most.
    private var history: [Int: [[Int]]] = [:]
    private var away: Set<Int> = []
    private var extra = false
    /// Which clock is running for this step. Bumped when time is added, so every screen restarts it.
    private(set) var clock = 0

    init?(players: [String], file: GreatMindsFile?, settings: PartySettings) {
        guard players.count >= GreatMindsRules.minPlayers, let file = file else { return nil }
        let normal = GreatMindsRules.usable(file.prompts)
        guard normal.count >= GreatMindsRules.fewest else { return nil }
        let wild = file.wild.map { GreatMindsRules.usable($0) }
        let pool = PartyMemory.fresh(WildMix.mix(normal, wild, share: settings.wild), .greatminds, enough: 24) { $0.prompt }
        guard !pool.isEmpty else { return nil }
        self.players = players
        self.onePhone = settings.onePhone
        self.prompts = pool
        self.rounds = GreatMindsRules.rounds(players: players.count)
        self.scores = Array(repeating: 0, count: players.count)
        self.before = Array(repeating: 0, count: players.count)
        startRound()
    }

    private static func usable(_ list: [GreatMindsFile.Prompt]) -> [GreatMindsFile.Prompt] {
        list.filter { !$0.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private var seatRange: Range<Int> { 0..<players.count }

    /// Where the game is: the round and the phase.
    var step: Int {
        round * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The host may count the answers once there are two to compare.
    var canSkip: Bool {
        phase == .answer && answers.count >= 2
    }

    /// Seconds on the clock right now. None when one phone is passed around.
    var timeLimit: Int {
        guard !onePhone, phase == .answer else { return 0 }
        return extra ? GreatMindsRules.extraSeconds : PartyTimer.seconds(GreatMindsRules.answerSeconds)
    }

    private func startRound() {
        round += 1
        var choices = prompts.indices.filter { !used.contains($0) }
        if choices.isEmpty {
            used = []
            choices = Array(prompts.indices)
        }
        let pick = choices.randomElement() ?? 0
        used.append(pick)
        current = prompts[pick]
        PartyMemory.remember(.greatminds, current.prompt)
        answers = [:]
        merged = [:]
        gains = [:]
        wolf = nil
        wolfLost = false
        before = scores
        extra = false
        phase = .answer
        clock += 1
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seatRange.contains(seat), !away.contains(seat) else { return false }
        return phase == .answer && answers[seat] == nil
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        phase == .answer ? L("greatminds.step") : ""
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        moveOnIfReady()
    }

    /// A phone that walks in mid game is dealt in on the spot. While answers are open, the room waits for theirs too.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        before.append(0)
        return true
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .answer(raw):
            let text = GreatMindsRules.cleaned(raw)
            guard phase == .answer, seatRange.contains(seat), answers[seat] == nil,
                  !GreatMindsRules.key(text).isEmpty else { return }
            answers[seat] = text
            moveOnIfReady()
        case .next:
            guard host, phase == .reveal else { return }
            if round >= rounds {
                phase = .over
                clock += 1
            } else {
                startRound()
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            before = scores
            history = [:]
            round = 0
            // The prompts already asked stay used, so a second game asks new ones.
            startRound()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            score()
        case let .timeUp(at, which):
            guard host, !onePhone, at == step, which == clock, phase == .answer else { return }
            if answers.count >= 2 || extra {
                // Enough to compare, or the extra time is up too: whatever is in is the round.
                score()
            } else {
                // Nothing to compare yet: a little more time instead of a dead end.
                extra = true
                clock += 1
            }
        case let .merge(from, into, at):
            guard host, phase == .reveal, at == step, from != into else { return }
            let keys = Set(grouped().map(\.key))
            guard keys.contains(from), keys.contains(into) else { return }
            // Anything merged into `from` earlier follows it, so every answer still has one home.
            merged = merged.mapValues { $0 == from ? into : $0 }
            merged[from] = into
            rescore()
        case let .unmerge(at):
            guard host, phase == .reveal, at == step, !merged.isEmpty else { return }
            merged = [:]
            rescore()
        }
    }

    /// The host can end the game whenever it is under way and not already on the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. Answers still open are dropped; a round already counted keeps its points.
    func finishNow() {
        guard canFinish else { return }
        if phase == .answer {
            answers = [:]
        }
        phase = .over
        // Stops every clock still running, so a late time up is ignored.
        clock += 1
        extra = false
    }

    private func moveOnIfReady() {
        guard phase == .answer else { return }
        let here = seatRange.filter { !away.contains($0) }
        guard !answers.isEmpty || here.isEmpty else { return }
        if here.allSatisfy({ answers[$0] != nil }) {
            score()
        }
    }

    private func score() {
        guard phase == .answer else { return }
        phase = .reveal
        // Stops every clock still running for the answers.
        clock += 1
        rescore()
    }

    /// Scores this round from scratch, on top of the scores from before it. Run again after a merge.
    private func rescore() {
        let bunches = grouped()
        var next = before
        while next.count < players.count {
            next.append(0)
        }
        gains = [:]
        for bunch in bunches {
            for seat in bunch.seats where next.indices.contains(seat) {
                gains[seat] = bunch.seats.count - 1
                next[seat] += bunch.seats.count - 1
            }
        }
        wolf = nil
        wolfLost = false
        let singles = bunches.filter { $0.seats.count == 1 }
        // The only one on their own while everyone else found company. With several lone wolves
        // nobody is singled out.
        if singles.count == 1, answers.count >= 3, let lone = singles.first?.seats.first, next.indices.contains(lone) {
            wolf = lone
            if next[lone] >= GreatMindsRules.wolfPenalty {
                next[lone] -= GreatMindsRules.wolfPenalty
                gains[lone] = -GreatMindsRules.wolfPenalty
                wolfLost = true
            }
        }
        scores = next
        history[round] = bunches.filter { $0.seats.count >= 2 }.map(\.seats)
    }

    /// Follows the host's merges to the answer an answer now counts as.
    private func resolved(_ key: String) -> String {
        var key = key
        var hops = 0
        while let next = merged[key], hops < 50 {
            key = next
            hops += 1
        }
        return key
    }

    /// The round's answers in crowds, the biggest first. A tie keeps seat order, the same on every phone.
    private func grouped() -> [Bunch] {
        var byKey: [String: [Int]] = [:]
        for seat in answers.keys.sorted() where seatRange.contains(seat) {
            guard let text = answers[seat] else { continue }
            byKey[resolved(GreatMindsRules.key(text)), default: []].append(seat)
        }
        return byKey
            .map { Bunch(key: $0.key, seats: $0.value) }
            .sorted { left, right in
                if left.seats.count != right.seats.count { return left.seats.count > right.seats.count }
                return (left.seats.first ?? 0) < (right.seats.first ?? 0)
            }
    }

    /// A crowd's answer as most of them wrote it. Answers the host merged in don't get a say.
    private func label(_ bunch: Bunch) -> String {
        let own = bunch.seats.filter { GreatMindsRules.key(answers[$0] ?? "") == bunch.key }
        let pool = own.isEmpty ? bunch.seats : own
        var counts: [String: Int] = [:]
        var order: [String] = []
        for seat in pool {
            let text = (answers[seat] ?? "").lowercased()
            if counts[text] == nil {
                order.append(text)
            }
            counts[text, default: 0] += 1
        }
        var best = order.first ?? ""
        for text in order where (counts[text] ?? 0) > (counts[best] ?? 0) {
            best = text
        }
        return GreatMindsRules.shown(best)
    }

    /// The pair who wrote the same thing the most times, from twice up.
    private var meld: Meld? {
        var counts: [Int: Int] = [:]
        for crowds in history.values {
            for crowd in crowds {
                let seats = crowd.sorted()
                for first in seats.indices {
                    for second in seats.indices where second > first {
                        counts[seats[first] * 1000 + seats[second], default: 0] += 1
                    }
                }
            }
        }
        guard let best = counts.max(by: { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }),
              best.value >= 2 else { return nil }
        let first = best.key / 1000
        let second = best.key % 1000
        guard players.indices.contains(first), players.indices.contains(second) else { return nil }
        return Meld(names: [players[first], players[second]], times: best.value)
    }

    // MARK: Answers

    /// One line, trimmed, and no longer than the box allows.
    static func cleaned(_ raw: String) -> String {
        let line = raw.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(line.prefix(maxAnswer)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// An answer boiled down, so the same answer written two ways matches: case, accents,
    /// punctuation and spaces go, so do a leading "a", "an" or "the", and simple plurals fold
    /// into the singular. "The Hot Dogs!" and "hotdog" are the same answer.
    static func key(_ text: String) -> String {
        let plain = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        var spaced = ""
        for character in plain {
            if character.isLetter || character.isNumber {
                spaced.append(character)
            } else if character != "'" {
                spaced.append(" ")
            }
        }
        var words = spaced.split(separator: " ").map(String.init)
        if words.count > 1, ["a", "an", "the"].contains(words[0]) {
            words.removeFirst()
        }
        return words.map(folded).joined()
    }

    /// A word without a simple plural, with the endings that differ between the two forms evened out,
    /// so "cookies" and "cookie" or "tomatoes" and "tomato" come out the same.
    static func folded(_ word: String) -> String {
        var word = word
        // A word that only looks plural, like "tennis", loses its "s" every time, so it still matches itself.
        if word.count > 3 && word.hasSuffix("s") && !word.hasSuffix("ss") {
            if word.count > 4 && word.hasSuffix("ies") {
                word = String(word.dropLast(3)) + "y"
            } else if ["ches", "shes", "sses", "xes", "zes"].contains(where: { word.hasSuffix($0) }) {
                word = String(word.dropLast(2))
            } else {
                word = String(word.dropLast())
            }
        }
        if word.count > 3 && word.hasSuffix("ie") {
            word = String(word.dropLast(2)) + "y"
        }
        if word.count > 3 && word.hasSuffix("oe") {
            word = String(word.dropLast())
        }
        return word
    }

    /// An answer for the screen: as written, with a capital first letter.
    static func shown(_ text: String) -> String {
        guard let head = text.first else { return text }
        return String(head).uppercased() + String(text.dropFirst())
    }

    // MARK: Views

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .reveal
        var crowds: [Crowd] = []
        if open {
            crowds = grouped().map { bunch in
                Crowd(key: bunch.key, text: label(bunch), names: bunch.seats.map { players[$0] }, seats: bunch.seats)
            }
        }
        let mine = seatRange.contains(seat) ? answers[seat] : nil
        var wolfName: String? = nil
        if open, let lone = wolf, players.indices.contains(lone) {
            wolfName = players[lone]
        }
        return View(
            phase: phase,
            round: round,
            rounds: rounds,
            prompt: current.prompt,
            likely: phase == .answer ? (current.likely ?? []) : [],
            waitingFor: seatRange.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            timeLimit: timeLimit,
            clock: clock,
            playerCount: players.count,
            seat: seat,
            answered: mine != nil,
            myAnswer: mine,
            crowds: crowds,
            wolf: wolfName,
            wolfSeat: wolfName == nil ? nil : wolf,
            wolfLost: open && wolfLost,
            gain: open ? (gains[seat] ?? 0) : 0,
            merges: open ? merged.count : 0,
            answerCount: answers.count,
            meld: phase == .over ? meld : nil,
            scores: PartyScore.ranked(players, scores)
        )
    }

    /// The pretend players write one of the likely answers, leaning toward the first ones so a
    /// crowd forms the way it does with real people. Some shout it, to show the matching copes.
    static func bot(_ view: View) -> Action? {
        guard view.phase == .answer, view.seat >= 0, !view.answered else { return nil }
        let options = view.likely.isEmpty ? ["pizza", "cheese", "pizza"] : view.likely
        let index = min(Int.random(in: 0..<options.count), Int.random(in: 0..<options.count))
        let pick = options[index]
        return .answer(Bool.random() ? pick : pick.capitalized)
    }
}

// MARK: Screen

struct GreatMindsScreen: View {
    let view: GreatMindsRules.View
    let ctx: PartyContext
    @State private var text = ""
    @State private var startedAt = PartyClock.now()
    /// Host: picking two answers to merge.
    @State private var merging = false
    /// Host: the answer picked first, which joins the one picked second.
    @State private var first: String?
    /// The reveal has played out on this screen: anything that shows up after a merge comes straight in.
    @State private var settled = false
    @FocusState private var typing: Bool
    @Environment(\.partyOnTV) private var onTV

    private var accent: Color { PartyGame.greatminds.accent }

    private func send(_ action: GreatMindsRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    private var kicker: String {
        view.phase == .over ? L("party.final") : L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])
    }

    /// The shared screen: a TV, an iPad, or the passed phone between turns.
    private var big: Bool {
        ctx.seat < 0
    }

    /// From this many players the host's button sits above the lists, so it is never a scroll away.
    private var crowded: Bool {
        view.playerCount >= 8
    }

    /// Which clock is running. A new step, or time added, starts it again.
    private var clockKey: String {
        "greatminds-" + String(view.step) + "-" + String(view.clock)
    }

    /// The drumroll before each reveal. Keyed by the clock, which only ever goes up, so a second
    /// game gets its drumrolls too.
    private var suspenseKey: String? {
        guard view.phase == .reveal else { return nil }
        return "greatminds-reveal-" + String(view.clock)
    }

    /// Everyone on their own phone answers against the clock. One phone passed around does not.
    private var timed: Bool {
        !ctx.pass && view.phase == .answer && view.timeLimit > 0
    }

    /// Only phones act when time runs out: the big screen just shows the clock, and the
    /// UI walkthrough never runs out of time.
    private var clockFires: Bool {
        timed && !onTV && !AppModel.isUITest
    }

    var body: some View {
        PartyPage(game: .greatminds, kicker: kicker) {
            switch view.phase {
            case .answer:
                promptCard
                answering
            case .reveal:
                promptCard
                reveal
            case .over:
                meldCard
                PartyFinal(scores: view.scores, game: .greatminds, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(GreatMindsRules.Action.again))
                }
            }
        }
        .partySuspense(
            suspenseKey,
            game: .greatminds,
            title: L("greatminds.suspense"),
            climb: climb
        )
        .onChange(of: view.step) { _, _ in
            text = ""
            merging = false
            first = nil
            settled = false
        }
        .onChange(of: clockKey, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .partyTask(id: clockKey) {
            await runClock()
        }
    }

    // MARK: Clock

    /// When the clock runs out: send whatever is typed, then the host counts the answers.
    private func runClock() async {
        guard clockFires else { return }
        let step = view.step
        let clock = view.clock
        let end = PartyClock.shared.end(clockKey, seconds: Double(view.timeLimit))
        guard await PartyClock.shared.wait(until: end) else { return }
        if ctx.seat >= 0 && !view.answered {
            let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !GreatMindsRules.key(typed).isEmpty {
                typing = false
                send(.answer(typed))
            }
        }
        // A moment for the last answers to arrive before the host calls time.
        guard await PartyClock.shared.wait(until: end.addingTimeInterval(1.5)), ctx.isHost else { return }
        send(.timeUp(step: step, clock: clock))
    }

    /// The host's "Don't wait" for this step. The rules ignore it until there are two answers.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    // MARK: Prompt

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("greatminds.lead").uppercased())
                .font(Theme.rounded(12, .black))
                .opacity(0.6)
            Text(view.prompt)
                .font(Theme.rounded(big ? 30 : 24, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("greatminds-prompt")
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    // MARK: Answering

    private var ready: Bool {
        !GreatMindsRules.key(text).isEmpty
    }

    private func submit() {
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !GreatMindsRules.key(typed).isEmpty, !view.answered else { return }
        typing = false
        PartyFX.play(.send)
        send(.answer(typed))
    }

    @ViewBuilder
    private var answering: some View {
        if ctx.seat >= 0 && !view.answered {
            PartyNote(L("greatminds.answer.detail"))
            if timed {
                PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: PartyGame.greatminds.accent2)
            }
            PartyField(
                text: $text,
                placeholder: L("greatminds.placeholder"),
                limit: GreatMindsRules.maxAnswer,
                id: "greatminds-field",
                lines: 1,
                typing: $typing,
                onReturn: { submit() }
            )
            Button(L("greatminds.send")) {
                submit()
            }
            .buttonStyle(ready ? BigButtonStyle.color(accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("greatminds-send")
            if ctx.pass {
                PartyNote(L("greatminds.secret"))
            }
        } else if ctx.seat >= 0 {
            if let mine = view.myAnswer {
                PartyPill(text: L("greatminds.yours", ["text": mine]), color: Theme.surface2)
                    .accessibilityIdentifier("greatminds-mine")
            }
            PartyHeadline(L("greatminds.locked"), detail: L("greatminds.locked.detail"))
            if timed {
                PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: PartyGame.greatminds.accent2)
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            PartyHeadline(L("greatminds.table"), detail: L("greatminds.table.detail"))
            if timed {
                PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: PartyGame.greatminds.accent2)
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    // MARK: The reveal

    /// The answers more than one person wrote, the biggest first.
    private var crowds: [GreatMindsRules.Crowd] {
        view.crowds.filter { $0.size >= 2 }
    }

    /// The answers only one person wrote.
    private var singles: [GreatMindsRules.Crowd] {
        view.crowds.filter { $0.size == 1 }
    }

    private var topSize: Int {
        view.crowds.map(\.size).max() ?? 0
    }

    /// The biggest crowds. Empty when nobody matched anybody.
    private var tops: [GreatMindsRules.Crowd] {
        topSize >= 2 ? crowds.filter { $0.size == topSize } : []
    }

    /// The gap between crowds coming in. A long list goes a little quicker.
    private var gap: Double {
        guard PartyFX.slow, !settled else { return 0 }
        return max(0.35, min(0.9, 4.0 / Double(max(crowds.count, 1))))
    }

    /// When a crowd comes in. The list reads biggest first but fills in from the bottom: the lone
    /// wolves, then the smallest crowd, and the biggest last after a held breath.
    private func delay(_ index: Int) -> Double {
        guard PartyFX.slow, !settled else { return 0 }
        let wolves = singles.isEmpty ? 0 : 0.5
        let held = index == 0 ? 0.4 : 0
        return wolves + gap * Double(max(crowds.count - 1 - index, 0)) + held
    }

    /// When the biggest crowd has landed.
    private var landed: Double {
        guard PartyFX.slow, !settled else { return 0 }
        return (crowds.isEmpty ? 0.5 : delay(0)) + 0.3
    }

    @ViewBuilder
    private var reveal: some View {
        VStack(alignment: .leading, spacing: 12) {
            if view.crowds.isEmpty {
                PartyHeadline(L("greatminds.empty"), detail: L("greatminds.empty.detail"))
            } else {
                PartyBanner(title: bannerTitle, detail: bannerDetail, color: accent, icon: PartyGame.greatminds.icon)
                    .partyPop(delay: landed, slam: true)
                    .accessibilityIdentifier("greatminds-top")
                    .onAppear {
                        guard !onTV, PartyFX.slow, !settled else { return }
                        DispatchQueue.main.asyncAfter(deadline: .now() + landed) {
                            PartyFX.play(.land)
                        }
                    }
            }
            HostLine(text: hostText, delay: landed + 0.4)
            if ctx.seat >= 0 {
                PartyPill(text: myLine, color: view.gain > 0 ? accent : Theme.surface2)
                    .accessibilityIdentifier("greatminds-you")
            }
            if crowded {
                hostNext
            }
            if ctx.isHost {
                mergeBar
            }
            if !crowds.isEmpty {
                PartySection(L("greatminds.groups"))
            }
            ForEach(Array(crowds.enumerated()), id: \.element.id) { item in
                crowdCard(item.element, index: item.offset)
                    .partyPop(delay: delay(item.offset), slam: tops.contains(item.element))
            }
            if !singles.isEmpty {
                wolvesCard
                    .partyPop(delay: 0)
            }
            PartySection(L("party.scores"))
            PartyScores(scores: view.scores, color: accent)
            if !crowded {
                hostNext
            }
        }
        .task(id: view.clock) {
            guard PartyFX.slow, !settled else {
                settled = true
                return
            }
            try? await Task.sleep(nanoseconds: UInt64((landed + 0.6) * 1_000_000_000))
            settled = true
        }
    }

    private var bannerTitle: String {
        if tops.isEmpty { return L("greatminds.nomatch") }
        if tops.count == 1 { return tops[0].text }
        if tops.count <= 3 { return L("greatminds.tie", ["names": PartyNames.list(tops.map(\.text))]) }
        return L("greatminds.tie.many", ["n": String(tops.count)])
    }

    private var bannerDetail: String {
        if tops.isEmpty { return L("greatminds.nomatch.detail") }
        return L("greatminds.banner.detail", ["n": String(topSize)])
    }

    /// One crowd: the answer, the points each of them got, and every name in it.
    private func crowdCard(_ crowd: GreatMindsRules.Crowd, index: Int) -> some View {
        let top = tops.contains(crowd)
        let picked = first == crowd.key
        let mine = crowd.seats.contains(view.seat)
        return Button {
            tapCrowd(crowd.key)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(crowd.text)
                        .font(Theme.rounded(top ? 24 : 19, .black))
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    if mine {
                        badge(L("greatminds.mine"), dark: !top)
                    }
                    Spacer(minLength: 0)
                    Text(L("greatminds.points", ["n": String(crowd.points)]))
                        .font(Theme.rounded(top ? 22 : 17, .black))
                        .monospacedDigit()
                }
                FlowLayout(spacing: 6) {
                    ForEach(crowd.names, id: \.self) { name in
                        nameChip(name, onGold: top || picked)
                    }
                }
            }
            .foregroundStyle(top || picked ? Theme.ink : Color.white)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sticker(picked ? Theme.pink : (top ? Theme.gold : Theme.surface2), radius: 18, depth: top ? 5 : 3, line: 2.5)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        // Not `disabled`, which would fade the answers for everyone who is only looking.
        .allowsHitTesting(merging)
        .accessibilityIdentifier("greatminds-group-" + String(index))
    }

    /// Everyone who was on their own, as chips on one card, so a scattered big room stays short.
    private var wolvesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Glyph("moon", size: 16)
                Text(L("greatminds.wolves").uppercased())
                    .font(Theme.rounded(13, .black))
                Spacer(minLength: 0)
                Text(L("greatminds.points", ["n": "0"]))
                    .font(Theme.rounded(15, .black))
                    .opacity(0.7)
            }
            if let wolf = view.wolf {
                Text(L(view.wolfLost ? "greatminds.wolf.lost" : "greatminds.wolf.safe", ["name": wolf]))
                    .font(Theme.rounded(14, .heavy))
                    .foregroundStyle(Theme.gold)
                    .fixedSize(horizontal: false, vertical: true)
            }
            FlowLayout(spacing: 6) {
                ForEach(Array(singles.enumerated()), id: \.element.id) { item in
                    Button {
                        tapCrowd(item.element.key)
                    } label: {
                        wolfChip(item.element)
                    }
                    .buttonStyle(.plain)
                    .allowsHitTesting(merging)
                    .accessibilityIdentifier("greatminds-single-" + String(item.offset))
                }
            }
        }
        .foregroundStyle(.white)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(Theme.surface, radius: 18, depth: 3, line: 2.5)
        .padding(.bottom, 4)
    }

    private func wolfChip(_ crowd: GreatMindsRules.Crowd) -> some View {
        let picked = first == crowd.key
        let lone = view.wolfSeat != nil && crowd.seats.first == view.wolfSeat
        return HStack(spacing: 5) {
            Text(L("greatminds.single", ["name": crowd.names.first ?? "", "text": crowd.text]))
                .font(Theme.rounded(13, .heavy))
                .lineLimit(1)
            if lone {
                Text(L("greatminds.wolf.badge").uppercased())
                    .font(Theme.rounded(10, .black))
                    .foregroundStyle(Theme.gold)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.ink, in: Capsule())
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(picked ? Theme.pink : (lone ? Theme.gold : Theme.paper)))
        .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
        .padding(.bottom, 2)
    }

    private func nameChip(_ name: String, onGold: Bool) -> some View {
        Text(name)
            .font(Theme.rounded(13, .heavy))
            .lineLimit(1)
            .foregroundStyle(onGold ? Color.white : Theme.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(onGold ? Theme.ink : Theme.paper))
    }

    private func badge(_ text: String, dark: Bool) -> some View {
        Text(text.uppercased())
            .font(Theme.rounded(10, .black))
            .foregroundStyle(dark ? Theme.ink : Theme.gold)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(dark ? Theme.gold : Theme.ink, in: Capsule())
    }

    // MARK: Merging

    /// Host: typos happen. Tap an answer, then the one it means the same as, and they count as one.
    @ViewBuilder
    private var mergeBar: some View {
        if view.crowds.count >= 2 || view.merges > 0 {
            if merging {
                PartyNote(L(first == nil ? "greatminds.merge.first" : "greatminds.merge.second"))
            }
            HStack(spacing: 10) {
                if view.crowds.count >= 2 {
                    Button(L(merging ? "greatminds.merge.cancel" : "greatminds.merge")) {
                        PartyFX.play(.pick)
                        merging.toggle()
                        first = nil
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    .accessibilityIdentifier("greatminds-merge")
                }
                if view.merges > 0 && !merging {
                    Button(L("greatminds.unmerge")) {
                        send(.unmerge(step: view.step))
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    .accessibilityIdentifier("greatminds-unmerge")
                }
            }
        }
    }

    private func tapCrowd(_ key: String) {
        guard merging, ctx.isHost else { return }
        PartyFX.play(.pick)
        guard let from = first else {
            first = key
            return
        }
        if from == key {
            first = nil
            return
        }
        // The one tapped first joins the one tapped second, which keeps its wording.
        send(.merge(from: from, into: key, step: view.step))
        first = nil
        merging = false
    }

    /// The host's way on, or a word on who has it.
    @ViewBuilder
    private var hostNext: some View {
        if ctx.isHost {
            Button(L(view.round >= view.rounds ? "party.seeWinner" : "party.nextRound")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("greatminds-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The smaller answers, fewest first, called out under the drumroll before the biggest crowd.
    private var climb: [String] {
        let shown = view.crowds
            .filter { topSize < 2 || $0.size < topSize }
            .sorted { $0.size != $1.size ? $0.size < $1.size : $0.text < $1.text }
            .suffix(4)
        return shown.map { crowd in
            crowd.size == 1
                ? L("greatminds.climb.one", ["text": crowd.text])
                : L("greatminds.climb", ["text": crowd.text, "n": String(crowd.size)])
        }
    }

    /// One of a few lines for a moment, the same one on every phone for the same round.
    private func hostSays(_ moment: String, _ values: [String: String]) -> String {
        let salt = view.prompt + String(view.round)
        let sum = salt.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % 9973 }
        return L(moment + "." + String(sum % 3 + 1), values)
    }

    private var hostText: String? {
        guard !view.crowds.isEmpty else { return nil }
        if topSize >= 3 && topSize == view.answerCount {
            return hostSays("greatminds.host.sweep", ["text": tops.first?.text ?? ""])
        }
        if topSize < 2 {
            return hostSays("greatminds.host.scatter", [:])
        }
        if let wolf = view.wolf {
            return hostSays("greatminds.host.wolf", ["name": wolf])
        }
        return hostSays("greatminds.host.crowd", ["text": tops.first?.text ?? "", "n": String(topSize)])
    }

    /// How this phone's answer did.
    private var myLine: String {
        guard view.myAnswer != nil else { return L("greatminds.you.none") }
        if view.wolfSeat == view.seat {
            return L(view.wolfLost ? "greatminds.you.wolf" : "greatminds.you.wolf.safe")
        }
        if view.gain == 1 {
            return L("greatminds.you.one")
        }
        if view.gain > 1 {
            return L("greatminds.you.many", ["n": String(view.gain)])
        }
        return L("greatminds.you.alone")
    }

    // MARK: The end

    /// The two who thought alike the most all game, above the scoreboard.
    @ViewBuilder
    private var meldCard: some View {
        if let meld = view.meld, meld.names.count == 2 {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("greatminds.meld").uppercased())
                    .font(Theme.rounded(12, .black))
                    .opacity(0.7)
                Text(L("greatminds.meld.names", ["a": meld.names[0], "b": meld.names[1]]))
                    .font(Theme.rounded(28, .black))
                    .hardShadow(2)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                Text(L("greatminds.meld.detail", ["n": String(meld.times)]))
                    .font(Theme.rounded(15, .heavy))
                    .opacity(0.9)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .sticker(Theme.surface2, radius: 22, depth: 4)
            .padding(.bottom, 4)
            .accessibilityIdentifier("greatminds-meld")
        }
    }
}
