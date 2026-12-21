import Foundation
import SwiftUI

// Ballpark
//
// Every round asks a question with a number for an answer. Everyone types a guess at the same
// time, then every guess goes up on a number line, low to high, with the names of who said it.
// Nobody has to know the answer: everyone backs the one guess they trust the most, their own or
// anyone else's. The closest guess scores for whoever said it, and for everyone who backed it.
// You don't have to know the answer, you have to know who does.
//
// There are no turns, so a room of twenty four moves as fast as a room of four.

/// One question: a number for an answer, the word that goes after it, and a fun fact for the reveal.
struct BallparkQuestion: Codable, Equatable {
    let q: String
    let answer: Int
    /// The word after the number, like "bones". None for a year.
    var unit: String? = nil
    var fact: String? = nil
}

/// The questions file, Content/<language>/party/ballpark.json.
struct BallparkFile: Codable {
    let questions: [BallparkQuestion]
}

final class BallparkRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case guess, back, reveal, over
    }

    /// One number on the line, and everyone who said it. Two people with the same guess share a spot.
    struct Spot: Codable, Equatable, Identifiable {
        let value: Int
        /// Who said this number, in seat order.
        let names: [String]
        /// This seat said it.
        var mine: Bool
        /// This seat backs it.
        var backed: Bool
        // Filled in once the answer is out.
        /// Who backed this guess.
        var backers: [String]? = nil
        /// How far it was from the answer.
        var off: Int? = nil
        /// One of the guesses nearest the answer.
        var closest: Bool? = nil
        var id: Int { value }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        var question: String
        /// The word after the number. Empty for a year.
        var unit: String
        /// Every guess, low to high. Empty while the guesses are still secret.
        var spots: [Spot]
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Guesses, backs and skips sent for an earlier step are ignored.
        var step: Int
        /// Seconds on the clock for this step, and which clock it is (bumped when time is added).
        var timeLimit: Int
        var clock: Int
        // This seat only.
        var seat: Int
        var myGuess: Int?
        var myBack: Int?
        /// A pretend player's rough idea of the answer. Never shown on screen.
        var hunch: Int?
        // The reveal.
        var answer: Int?
        var fact: String?
        /// What this seat scored this round.
        var gain: Int
        /// Who said the answer exactly.
        var exact: [String]
        /// How many backed a closest guess, out of how many backed anything.
        var backedRight: Int
        var backs: Int
        // The end.
        /// Who had the closest guess the most rounds, most first. At most three.
        var sharpest: [PartyScore]
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case guess(Int, step: Int)
        case back(Int, step: Int)
        case next
        case again
        case skipWaiting(step: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
    }

    /// Points for saying the closest guess.
    static let closestPoints = 3
    /// Points for backing the closest guess, whoever said it.
    static let backPoints = 2
    /// On top, for saying the answer on the nose.
    static let exactBonus = 3
    static let guessSeconds = 35
    static let backSeconds = 25
    /// Added when the clock runs out before anyone has guessed.
    static let extraSeconds = 15
    static let minPlayers = 3
    /// The longest number the pad takes, and the biggest guess the rules accept.
    static let maxDigits = 12
    static let biggest = 999_999_999_999

    /// A short game. A big room takes longer over each board, so it plays one fewer.
    static func rounds(players: Int) -> Int {
        players >= 13 ? 6 : 7
    }

    /// A long board takes longer to read.
    static func backSeconds(spots: Int) -> Int {
        backSeconds + max(0, spots - 10)
    }

    /// How far a guess is from the answer.
    static func distance(_ guess: Int, _ answer: Int) -> Int {
        abs(guess - answer)
    }

    /// A number the way the game writes it: plain up to four digits, so a year reads like a year,
    /// and with separators from ten thousand up.
    static func number(_ value: Int) -> String {
        value >= 10_000 ? value.formatted() : String(value)
    }

    /// A guess a person might make: from a good bit under the answer to half again over it.
    static func hunch(for answer: Int) -> Int {
        roughly(Double(answer) * Double.random(in: 0.6...1.5))
    }

    /// Rounded the way people round when they guess: small numbers whole, big ones to two figures.
    static func roughly(_ value: Double) -> Int {
        guard value.isFinite, value > 0 else { return 0 }
        if value < 20 { return Int(value.rounded()) }
        let step = pow(10.0, floor(log10(value)) - 1)
        return min(biggest, Int((value / step).rounded() * step))
    }

    let game = PartyGame.ballpark
    private(set) var players: [String]
    /// One phone passed around: nobody plays against a clock.
    let onePhone: Bool
    private let questions: [BallparkQuestion]
    private var used: [Int] = []
    private(set) var phase = Phase.guess
    private(set) var round = 0
    private(set) var rounds: Int
    private(set) var question: BallparkQuestion
    /// Each seat's guess this round.
    private(set) var guesses: [Int: Int] = [:]
    /// The guess each seat backs this round, as the number.
    private(set) var backs: [Int: Int] = [:]
    private(set) var scores: [Int]
    /// How many rounds each seat said a closest guess.
    private(set) var nearest: [Int]
    private var gains: [Int: Int] = [:]
    /// The guesses nearest the answer this round. More than one when they tie.
    private(set) var closest: Set<Int> = []
    /// What a pretend player in each seat would guess this round.
    private var hunches: [Int: Int] = [:]
    private var away: Set<Int> = []
    private var extra = false
    /// Which clock is running for this step. Bumped when time is added, so every screen restarts it.
    private(set) var clock = 0

    init?(players: [String], file: BallparkFile?, settings: PartySettings) {
        let all = (file?.questions ?? []).filter { !$0.q.isEmpty && $0.answer >= 0 && $0.answer <= BallparkRules.biggest }
        let count = BallparkRules.rounds(players: players.count)
        let pool = PartyMemory.fresh(all, .ballpark, enough: max(30, count * 3)) { $0.q }
        guard players.count >= BallparkRules.minPlayers, pool.count >= count, let first = pool.first else { return nil }
        self.players = players
        self.onePhone = settings.onePhone
        self.questions = pool
        self.rounds = count
        self.question = first
        self.scores = Array(repeating: 0, count: players.count)
        self.nearest = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }

    private var here: [Int] {
        seats.filter { !away.contains($0) }
    }

    /// Where the game is: the round and the phase.
    var step: Int {
        round * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The host may close the guesses once there are two of them (or everyone here is in),
    /// and may close the backing at any time: the closest guess scores either way.
    var canSkip: Bool {
        switch phase {
        case .guess: return guesses.count >= min(2, max(1, here.count))
        case .back: return true
        default: return false
        }
    }

    /// Seconds on the clock right now. None when one phone is passed around.
    var timeLimit: Int {
        guard !onePhone else { return 0 }
        switch phase {
        case .guess:
            return extra ? BallparkRules.extraSeconds : PartyTimer.seconds(BallparkRules.guessSeconds)
        case .back:
            return PartyTimer.seconds(BallparkRules.backSeconds(spots: Set(guesses.values).count))
        default:
            return 0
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
        question = questions[pick]
        PartyMemory.remember(.ballpark, question.q)
        guesses = [:]
        backs = [:]
        gains = [:]
        closest = []
        hunches = [:]
        for seat in seats {
            hunches[seat] = BallparkRules.hunch(for: question.answer)
        }
        extra = false
        phase = .guess
        clock += 1
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .guess: return guesses[seat] == nil
        case .back: return backs[seat] == nil && !guesses.isEmpty
        default: return false
        }
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        switch phase {
        case .guess: return L("ballpark.step.guess")
        case .back: return L("ballpark.step.back")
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

    /// A phone that walks in mid game is dealt in on the spot: it guesses and backs from here on.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        nearest.append(0)
        hunches[players.count - 1] = BallparkRules.hunch(for: question.answer)
        // A room that fills up as it plays drops a round it no longer has time for, never the one it is in.
        if round < rounds {
            rounds = min(rounds, max(round + 1, BallparkRules.rounds(players: players.count)))
        }
        return true
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .guess(value, at):
            guard phase == .guess, at == step, seats.contains(seat), guesses[seat] == nil,
                  value >= 0, value <= BallparkRules.biggest else { return }
            guesses[seat] = value
            moveOnIfReady()
        case let .back(value, at):
            guard phase == .back, at == step, seats.contains(seat), backs[seat] == nil,
                  guesses.values.contains(value) else { return }
            backs[seat] = value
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
            nearest = Array(repeating: 0, count: players.count)
            rounds = BallparkRules.rounds(players: players.count)
            round = 0
            // The questions already asked stay used, so a second game asks new ones.
            startRound()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            if phase == .guess {
                startBack()
            } else if phase == .back {
                score()
            }
        case let .timeUp(at, which):
            guard host, !onePhone, at == step, which == clock else { return }
            if phase == .guess {
                if canSkip || (extra && !guesses.isEmpty) {
                    startBack()
                } else if !extra {
                    // Nothing on the board yet: a little more time instead of a dead end.
                    extra = true
                    clock += 1
                } else {
                    // Still nobody after the extra time: show the answer and move on.
                    score()
                }
            } else if phase == .back {
                score()
            }
        }
    }

    /// The host can end the game whenever it is under way and not already on the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A round still being guessed or backed is dropped; a round already
    /// revealed keeps its points.
    func finishNow() {
        guard canFinish else { return }
        if phase != .reveal {
            guesses = [:]
            backs = [:]
            gains = [:]
        }
        phase = .over
        extra = false
        // Stops every clock still running, so a late time up is ignored.
        clock += 1
    }

    private func moveOnIfReady() {
        let present = here
        switch phase {
        case .guess:
            if !guesses.isEmpty, present.allSatisfy({ guesses[$0] != nil }) {
                startBack()
            }
        case .back:
            if !present.isEmpty, present.allSatisfy({ backs[$0] != nil }) {
                score()
            }
        default:
            break
        }
    }

    /// The guesses go up on the board. With none at all there is nothing to back, so the answer comes out.
    private func startBack() {
        guard phase == .guess else { return }
        guard !guesses.isEmpty else {
            score()
            return
        }
        phase = .back
        clock += 1
        moveOnIfReady()
    }

    private func score() {
        guard phase == .guess || phase == .back else { return }
        let answer = question.answer
        gains = [:]
        closest = []
        if let best = guesses.values.map({ BallparkRules.distance($0, answer) }).min() {
            closest = Set(guesses.values.filter { BallparkRules.distance($0, answer) == best })
        }
        for (seat, value) in guesses where closest.contains(value) && scores.indices.contains(seat) {
            gains[seat, default: 0] += BallparkRules.closestPoints + (value == answer ? BallparkRules.exactBonus : 0)
            nearest[seat] += 1
        }
        for (seat, value) in backs where closest.contains(value) && scores.indices.contains(seat) {
            gains[seat, default: 0] += BallparkRules.backPoints
        }
        for (seat, gain) in gains where scores.indices.contains(seat) {
            scores[seat] += gain
        }
        phase = .reveal
        // Stops every clock still running for the guesses or the backing.
        clock += 1
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .reveal
        var spots: [Spot] = []
        if phase == .back || open {
            for value in Set(guesses.values).sorted() {
                let authors = guesses.keys.sorted().filter { guesses[$0] == value && seats.contains($0) }
                var spot = Spot(
                    value: value,
                    names: authors.map { players[$0] },
                    mine: guesses[seat] == value,
                    backed: backs[seat] == value
                )
                if open {
                    let backers = backs.keys.sorted().filter { backs[$0] == value && seats.contains($0) }
                    spot.backers = backers.map { players[$0] }
                    spot.off = BallparkRules.distance(value, question.answer)
                    spot.closest = closest.contains(value)
                }
                spots.append(spot)
            }
        }
        let exact = open ? guesses.keys.sorted().filter { guesses[$0] == question.answer && seats.contains($0) }.map { players[$0] } : []
        let sharp = PartyScore.ranked(players, nearest).filter { $0.score > 0 }
        return View(
            phase: phase,
            round: round,
            rounds: rounds,
            question: question.q,
            unit: question.unit ?? "",
            spots: spots,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            timeLimit: timeLimit,
            clock: clock,
            seat: seat,
            myGuess: seats.contains(seat) ? guesses[seat] : nil,
            myBack: seats.contains(seat) ? backs[seat] : nil,
            hunch: phase == .guess && seats.contains(seat) ? hunches[seat] : nil,
            answer: open ? question.answer : nil,
            fact: open ? question.fact : nil,
            gain: open ? (gains[seat] ?? 0) : 0,
            exact: exact,
            backedRight: open ? backs.values.filter { closest.contains($0) }.count : 0,
            backs: open ? backs.count : 0,
            sharpest: phase == .over ? Array(sharp.prefix(3)) : [],
            scores: PartyScore.ranked(players, scores)
        )
    }

    /// The pretend players guess the answer give or take a lot, then back a guess from the middle
    /// of the board, the way a cautious room does.
    static func bot(_ view: View) -> Action? {
        guard view.seat >= 0 else { return nil }
        switch view.phase {
        case .guess:
            guard view.myGuess == nil else { return nil }
            return .guess(view.hunch ?? Int.random(in: 1...100), step: view.step)
        case .back:
            guard view.myBack == nil, !view.spots.isEmpty else { return nil }
            let count = view.spots.count
            let low = count / 3
            let high = max(low, count - 1 - count / 3)
            let pick = view.spots[Int.random(in: low...high)]
            return .back(pick.value, step: view.step)
        default:
            return nil
        }
    }
}

// MARK: Screen

struct BallparkScreen: View {
    let view: BallparkRules.View
    let ctx: PartyContext
    @State private var startedAt = PartyClock.now()
    /// The digits typed on the pad so far.
    @State private var typed = ""
    /// The guess this phone has tapped on the board, before backing it.
    @State private var picked: Int?
    @Environment(\.partyOnTV) private var onTV

    private var accent: Color { PartyGame.ballpark.accent }

    private func send(_ action: BallparkRules.Action) {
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

    /// From this many players the host's button and the waiting list sit above the long lists.
    private var crowd: Bool {
        view.scores.count >= 8
    }

    /// Which clock is running. A new step, or time added, starts it again.
    private var clockKey: String {
        "ballpark-" + String(view.step) + "-" + String(view.clock)
    }

    /// Everyone on their own phone plays against the clock. One phone passed around does not.
    private var timed: Bool {
        !ctx.pass && (view.phase == .guess || view.phase == .back) && view.timeLimit > 0
    }

    /// Only phones act when time runs out: the big screen just shows the clock, and the
    /// UI walkthrough never runs out of time.
    private var clockFires: Bool {
        timed && !onTV && !AppModel.isUITest
    }

    private var typedValue: Int? {
        typed.isEmpty ? nil : Int(typed)
    }

    var body: some View {
        PartyPage(game: .ballpark, kicker: kicker) {
            switch view.phase {
            case .guess:
                questionCard
                guessing
            case .back:
                questionCard
                backing
            case .reveal:
                questionCard
                BallparkReveal(view: view, ctx: ctx, quiet: onTV)
            case .over:
                sharpCard
                PartyFinal(scores: view.scores, game: .ballpark, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(BallparkRules.Action.again))
                }
            }
        }
        .partySuspense(
            view.phase == .reveal ? "ballpark-reveal\(view.round)" : nil,
            game: .ballpark,
            title: L("ballpark.suspense"),
            climb: climb
        )
        .onChange(of: view.step) { _, _ in
            typed = ""
            picked = nil
        }
        .onChange(of: clockKey, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .partyTask(id: clockKey) {
            await runClock()
        }
    }

    /// When the clock runs out: send whatever is typed or picked, then the host moves the game on.
    private func runClock() async {
        guard clockFires else { return }
        let step = view.step
        let clock = view.clock
        let phase = view.phase
        let end = PartyClock.shared.end(clockKey, seconds: Double(view.timeLimit))
        guard await PartyClock.shared.wait(until: end) else { return }
        if phase == .guess && ctx.seat >= 0 && view.myGuess == nil, let value = typedValue {
            send(.guess(value, step: step))
        } else if phase == .back && ctx.seat >= 0 && view.myBack == nil, let picked = picked {
            send(.back(picked, step: step))
        }
        // A moment for the last guesses to arrive before the host calls time.
        guard await PartyClock.shared.wait(until: end.addingTimeInterval(1.5)), ctx.isHost else { return }
        send(.timeUp(step: step, clock: clock))
    }

    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("ballpark.lead").uppercased())
                .font(Theme.rounded(12, .black))
                .opacity(0.6)
            Text(view.question)
                .font(Theme.rounded(onTable ? 28 : 24, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("ballpark-question")
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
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
    private var clockBar: some View {
        if timed {
            PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: PartyGame.ballpark.accent2)
        }
    }

    // MARK: Guessing

    @ViewBuilder
    private var guessing: some View {
        if ctx.seat >= 0 && view.myGuess == nil {
            nowLine(L("ballpark.guess.now"))
            clockBar
            display
            keypad
            let value = typedValue
            Button(value == nil ? L("ballpark.send.empty") : L("ballpark.send", ["n": BallparkRules.number(value ?? 0)])) {
                guard let number = typedValue else { return }
                PartyFX.play(.send)
                send(.guess(number, step: view.step))
            }
            .buttonStyle(value == nil ? BigButtonStyle.off : BigButtonStyle.color(accent))
            .disabled(value == nil)
            .accessibilityIdentifier("ballpark-send")
            PartyNote(L("ballpark.guess.secret"))
        } else if ctx.seat >= 0 {
            PartyPill(text: L("ballpark.yours", ["n": BallparkRules.number(view.myGuess ?? 0)]), color: Theme.surface2)
            PartyHeadline(L("ballpark.locked"), detail: L("ballpark.locked.detail"))
            clockBar
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            PartyHeadline(L("ballpark.table.guess"), detail: L("ballpark.table.guess.detail"))
            clockBar
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    /// The number as it is typed, with its unit.
    private var display: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(typedValue.map { BallparkRules.number($0) } ?? "0")
                .font(Theme.rounded(44, .black))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .opacity(typed.isEmpty ? 0.35 : 1)
            if !view.unit.isEmpty {
                Text(view.unit)
                    .font(Theme.rounded(18, .heavy))
                    .opacity(0.7)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(Theme.surface2, radius: 18, depth: 4)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ballpark-display")
    }

    private static let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "clear", "0", "del"]

    /// Big keys of our own instead of the system keyboard, so nothing covers the Send button.
    private var keypad: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 8) {
            ForEach(BallparkScreen.keys, id: \.self) { key in
                Button {
                    press(key)
                } label: {
                    keyFace(key)
                }
                .buttonStyle(.press)
                .accessibilityLabel(keyName(key))
                .accessibilityIdentifier("ballpark-key-" + key)
            }
        }
        .padding(.bottom, 4)
    }

    private func keyName(_ key: String) -> String {
        switch key {
        case "del": return L("ballpark.key.delete")
        case "clear": return L("ballpark.key.clear")
        default: return key
        }
    }

    @ViewBuilder
    private func keyFace(_ key: String) -> some View {
        let digit = key.count == 1
        Group {
            if key == "del" {
                Glyph("back", size: 22)
            } else if key == "clear" {
                Text(L("ballpark.key.clear"))
                    .font(Theme.rounded(16, .heavy))
            } else {
                Text(key)
                    .font(Theme.rounded(26, .black))
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 52)
        .sticker(digit ? Theme.surface2 : Theme.surface, radius: 16, depth: 4)
        .padding(.bottom, 4)
    }

    private func press(_ key: String) {
        PartyFX.play(.pick)
        switch key {
        case "del":
            if !typed.isEmpty {
                typed.removeLast()
            }
        case "clear":
            typed = ""
        default:
            guard typed.count < BallparkRules.maxDigits else { return }
            typed = typed == "0" ? key : typed + key
        }
    }

    // MARK: Backing

    @ViewBuilder
    private var backing: some View {
        let open = ctx.seat >= 0 && view.myBack == nil
        if open {
            nowLine(L("ballpark.back.now"))
            PartyNote(L("ballpark.back.detail", ["n": String(BallparkRules.backPoints)]))
        } else if ctx.seat >= 0 {
            PartyHeadline(L("ballpark.backed"), detail: L("ballpark.backed.detail", ["n": BallparkRules.number(view.myBack ?? 0)]))
        } else {
            PartyHeadline(L("ballpark.table.back"), detail: L("ballpark.table.back.detail"))
        }
        clockBar
        BallparkLine(spots: view.spots, answer: nil, accent: accent)
        if !open && crowd {
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
        ForEach(view.spots) { spot in
            if open {
                Button {
                    PartyFX.play(.pick)
                    picked = spot.value
                } label: {
                    spotRow(spot, chosen: picked == spot.value)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("ballpark-spot-" + String(spot.value))
                if picked == spot.value {
                    Button(L("ballpark.back.send", ["n": BallparkRules.number(spot.value)])) {
                        PartyFX.play(.send)
                        send(.back(spot.value, step: view.step))
                    }
                    .buttonStyle(BigButtonStyle.color(accent))
                    .accessibilityIdentifier("ballpark-back")
                    .padding(.bottom, 6)
                }
            } else {
                spotRow(spot, chosen: spot.backed)
            }
        }
        if !open && !crowd {
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    /// One number on the board and everyone who said it.
    private func spotRow(_ spot: BallparkRules.Spot, chosen: Bool) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(BallparkRules.number(spot.value))
                .font(Theme.rounded(onTable ? 28 : 23, .black))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(BallparkScreen.names(spot.names))
                .font(Theme.rounded(onTable ? 16 : 13.5, .bold))
                .opacity(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if spot.mine {
                Text(L("ballpark.mine"))
                    .font(Theme.rounded(11, .black))
                    .opacity(0.7)
            }
        }
        .foregroundStyle(chosen ? Theme.ink : .white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(chosen ? Theme.gold : Theme.surface2, radius: 16, depth: chosen ? 1 : 3, line: 2.5)
        .padding(.bottom, 3)
    }

    /// Names for a spot or its backers. A long list keeps the first few and counts the rest.
    static func names(_ list: [String], cap: Int = 5) -> String {
        guard list.count > cap else { return PartyNames.list(list) }
        return list.prefix(cap).joined(separator: ", ") + " " + L("ballpark.more", ["n": String(list.count - cap)])
    }

    // MARK: The reveal

    /// Under the drumroll: the guesses that missed by the most, farthest first. Never the closest.
    private var climb: [String] {
        guard view.phase == .reveal else { return [] }
        return view.spots
            .filter { $0.closest != true }
            .sorted { ($0.off ?? 0) > ($1.off ?? 0) }
            .prefix(4)
            .map { L("ballpark.climb", ["n": BallparkRules.number($0.value)]) }
    }

    // MARK: The end

    /// Who had the closest guess the most rounds: the night's sharpest mind, above the scoreboard.
    @ViewBuilder
    private var sharpCard: some View {
        if let first = view.sharpest.first {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("ballpark.sharp").uppercased())
                    .font(Theme.rounded(12, .black))
                    .opacity(0.7)
                Text(first.name)
                    .font(Theme.rounded(30, .black))
                    .hardShadow(2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(first.score == 1 ? L("ballpark.sharp.one") : L("ballpark.sharp.detail", ["n": String(first.score)]))
                    .font(Theme.rounded(15, .heavy))
                    .opacity(0.9)
                if view.sharpest.count > 1 {
                    Text(L("ballpark.sharp.next", ["names": view.sharpest.dropFirst().map(\.name).joined(separator: ", ")]))
                        .font(Theme.rounded(13, .bold))
                        .opacity(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .sticker(Theme.surface2, radius: 22, depth: 4)
            .padding(.bottom, 4)
            .accessibilityIdentifier("ballpark-sharp")
        }
    }
}

// MARK: Number line

/// Every guess as a dot on one line, low to high. The dots are spaced evenly, not to scale, so one
/// wild guess never squashes the rest into a corner. Once the answer is out it slides in from the
/// side to its place among them.
private struct BallparkLine: View {
    let spots: [BallparkRules.Spot]
    let answer: Int?
    let accent: Color
    var delay: Double = 0
    @State private var landed = !PartyFX.slow

    /// Every number on the line, in order: the guesses, and the answer once it is out.
    private var marks: [Int] {
        var all = Set(spots.map(\.value))
        if let answer = answer {
            all.insert(answer)
        }
        return all.sorted()
    }

    private func place(_ value: Int, in width: CGFloat) -> CGFloat {
        let marks = self.marks
        guard marks.count > 1, let index = marks.firstIndex(of: value) else { return width / 2 }
        return width * CGFloat(index) / CGFloat(marks.count - 1)
    }

    private func dotColor(_ spot: BallparkRules.Spot) -> Color {
        if spot.closest == true { return Theme.gold }
        if spot.mine { return accent }
        if spot.backed { return Theme.pink }
        return Color.white
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { box in
                let inset: CGFloat = 34
                let width = max(1, box.size.width - inset * 2)
                ZStack(alignment: .topLeading) {
                    Capsule()
                        .fill(Theme.surface2)
                        .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
                        .frame(height: 10)
                        .offset(y: 37)
                    ForEach(spots) { spot in
                        let size: CGFloat = spot.closest == true ? 22 : 15
                        Circle()
                            .fill(dotColor(spot))
                            .overlay(Circle().stroke(Theme.ink, lineWidth: 2))
                            .frame(width: size, height: size)
                            .offset(x: inset + place(spot.value, in: width) - size / 2, y: 42 - size / 2)
                    }
                    if let answer = answer {
                        marker(answer)
                            .offset(x: landed ? inset + place(answer, in: width) - 34 : -80, y: 0)
                            .opacity(landed ? 1 : 0)
                    }
                }
            }
            .frame(height: 58)
            if let low = marks.first, let high = marks.last, low != high {
                HStack {
                    Text(BallparkRules.number(low))
                    Spacer(minLength: 8)
                    Text(BallparkRules.number(high))
                }
                .font(Theme.rounded(12.5, .black))
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
            }
        }
        .padding(.bottom, 6)
        .accessibilityHidden(true)
        .onAppear {
            guard !landed else { return }
            withAnimation(.spring(response: 0.8, dampingFraction: 0.72).delay(delay)) {
                landed = true
            }
        }
    }

    /// The answer's flag: its number on top of a post that stands on the line.
    private func marker(_ value: Int) -> some View {
        VStack(spacing: 0) {
            Text(BallparkRules.number(value))
                .font(Theme.rounded(13, .black))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .stickerCapsule(Theme.gold, depth: 0, line: 2)
            Rectangle()
                .fill(Theme.gold)
                .overlay(Rectangle().stroke(Theme.ink, lineWidth: 1))
                .frame(width: 4, height: 22)
        }
        .frame(width: 68)
    }
}

// MARK: Reveal

/// A round's reveal, played as a show: the answer slams down and slides onto the line, then the
/// guesses land from the farthest miss to the closest, each with who backed it. The host has his
/// say, and the scores come in.
private struct BallparkReveal: View {
    let view: BallparkRules.View
    let ctx: PartyContext
    /// The TV stays quiet: sounds come from the phones.
    let quiet: Bool
    /// Everything has landed: the scores and the host's button show.
    @State private var finished = !PartyFX.slow

    private var accent: Color { PartyGame.ballpark.accent }

    private var crowd: Bool {
        view.scores.count >= 8
    }

    /// The guesses worth a row of their own. On a long board the far misses nobody backed share a line.
    private var rows: [BallparkRules.Spot] {
        guard view.spots.count > 10 else { return view.spots }
        return view.spots.filter { $0.closest == true || $0.mine || $0.backed || !($0.backers ?? []).isEmpty }
    }

    private var others: [BallparkRules.Spot] {
        guard view.spots.count > 10 else { return [] }
        let shown = Set(rows.map(\.value))
        return view.spots.filter { !shown.contains($0.value) }
    }

    /// The order the rows land in: the farthest miss first, the closest last.
    private var landing: [Int] {
        rows.sorted { ($0.off ?? 0) > ($1.off ?? 0) }.map(\.value)
    }

    /// When the first row lands, after the answer has found its place on the line.
    private var start: Double {
        PartyFX.slow ? 1.5 : 0
    }

    /// The gap between rows. A long board goes a little quicker.
    private var gap: Double {
        guard PartyFX.slow else { return 0 }
        return max(0.25, min(0.8, 4.0 / Double(max(rows.count, 1))))
    }

    private func delay(_ spot: BallparkRules.Spot) -> Double {
        let index = landing.firstIndex(of: spot.value) ?? 0
        let base = start + gap * Double(index)
        // A held breath before the closest guess.
        return spot.closest == true && PartyFX.slow ? base + 0.5 : base
    }

    /// When the last row has landed.
    private var landed: Double {
        start + gap * Double(rows.count) + (PartyFX.slow ? 0.8 : 0)
    }

    /// Everyone who said a closest guess.
    private var winners: [String] {
        view.spots.filter { $0.closest == true }.flatMap(\.names)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            answerCard
            BallparkLine(spots: view.spots, answer: view.answer, accent: accent, delay: PartyFX.slow ? 0.6 : 0)
            if let fact = view.fact, !fact.isEmpty {
                PartyNote(fact)
                    .partyPop(delay: PartyFX.slow ? 1.0 : 0)
            }
            if view.spots.isEmpty {
                PartyHeadline(L("ballpark.empty"), detail: L("ballpark.empty.detail"))
            }
            HostLine(text: hostLine, delay: landed)
            if ctx.seat >= 0 {
                PartyPill(text: myLine, color: view.gain > 0 ? accent : Theme.surface2)
                    .partyPop(delay: landed)
            }
            if finished && crowd {
                nextButton
            }
            if !view.spots.isEmpty {
                PartySection(L("ballpark.board"))
            }
            ForEach(rows) { spot in
                BallparkSpotCard(spot: spot, delay: delay(spot), big: ctx.seat < 0, quiet: quiet)
            }
            if !others.isEmpty {
                PartyNote(L("ballpark.others", ["list": othersText]))
                    .partyPop(delay: start)
            }
            if finished {
                PartySection(L("party.scores"))
                PartyScores(scores: view.scores, color: accent)
                if !crowd {
                    nextButton
                }
            }
        }
        .task {
            guard !finished else { return }
            try? await Task.sleep(for: .seconds(landed + 1.0))
            withAnimation(.easeOut(duration: 0.3)) {
                finished = true
            }
        }
    }

    private var othersText: String {
        others
            .map { BallparkRules.number($0.value) + " (" + BallparkScreen.names($0.names, cap: 2) + ")" }
            .joined(separator: ", ")
    }

    private var answerCard: some View {
        VStack(spacing: 2) {
            Text(L("ballpark.answer.kicker").uppercased())
                .font(Theme.rounded(13, .black))
                .opacity(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(BallparkRules.number(view.answer ?? 0))
                    .font(Theme.rounded(ctx.seat < 0 ? 64 : 52, .black))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                if !view.unit.isEmpty {
                    Text(view.unit)
                        .font(Theme.rounded(20, .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 18)
        .sticker(Theme.gold, radius: 24, depth: 6)
        .partyPop(delay: 0.1, slam: true)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ballpark-answer")
    }

    /// The host's take: somebody nailed it, the room backed the right brain, or nobody saw it coming.
    private var hostLine: String? {
        guard !view.spots.isEmpty else { return nil }
        let names = PartyNames.list(winners)
        if !view.exact.isEmpty {
            return L("ballpark.host.exact", ["names": PartyNames.list(view.exact)])
        }
        if view.backs > 0 && view.backedRight == 0 {
            return L("ballpark.host.nobody", ["names": names])
        }
        if view.backs >= 3 && view.backedRight * 2 > view.backs {
            return L("ballpark.host.crowd", ["names": names])
        }
        let off = view.spots.first { $0.closest == true }?.off ?? 0
        return L("ballpark.host.win", ["names": names, "n": BallparkRules.number(off)])
    }

    /// How this phone did this round.
    private var myLine: String {
        guard view.myGuess != nil || view.myBack != nil else { return L("ballpark.you.none") }
        guard view.gain > 0 else { return L("ballpark.you.zero") }
        let said = view.spots.contains { $0.mine && $0.closest == true }
        let backed = view.spots.contains { $0.backed && $0.closest == true }
        let points = ["n": String(view.gain)]
        if said && backed { return L("ballpark.you.both", points) }
        if said { return L("ballpark.you.closest", points) }
        return L("ballpark.you.backed", points)
    }

    @ViewBuilder
    private var nextButton: some View {
        if ctx.isHost {
            Button(L(view.round >= view.rounds ? "party.seeWinner" : "party.nextRound")) {
                ctx.send(PartyCoder.encode(BallparkRules.Action.next))
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("ballpark-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}

/// One guess on the revealed board: the number, who said it, how far off it was and who backed it.
private struct BallparkSpotCard: View {
    let spot: BallparkRules.Spot
    let delay: Double
    let big: Bool
    let quiet: Bool

    private var won: Bool {
        spot.closest == true
    }

    private var offText: String {
        let off = spot.off ?? 0
        return off == 0 ? L("ballpark.spotOn") : L("ballpark.off", ["n": BallparkRules.number(off)])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(BallparkRules.number(spot.value))
                    .font(Theme.rounded(won ? (big ? 32 : 26) : (big ? 26 : 21), .black))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(BallparkScreen.names(spot.names))
                    .font(Theme.rounded(big ? 17 : 14, .heavy))
                    .lineLimit(2)
                Spacer(minLength: 0)
                Text(offText)
                    .font(Theme.rounded(big ? 15 : 12.5, .black))
                    .lineLimit(1)
                    .opacity(0.8)
            }
            if let backers = spot.backers, !backers.isEmpty {
                Text(L("ballpark.backedBy", ["names": BallparkScreen.names(backers, cap: 8)]))
                    .font(Theme.rounded(big ? 15 : 12.5, .bold))
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(won ? Theme.ink : .white)
        .padding(.horizontal, 14)
        .padding(.vertical, won ? 14 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(won ? Theme.gold : Theme.surface2, radius: 16, depth: won ? 5 : 3, line: 2.5)
        // After the sticker, so the whole plate pops and not just the words on it.
        .partyPop(delay: delay, slam: won)
        .padding(.bottom, 3)
        .onAppear {
            // A tick as each miss lands, and the big sound for the closest.
            guard !quiet, won || PartyFX.slow else { return }
            let moment: PartyFX.Moment = won ? .land : .tick
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                PartyFX.play(moment)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(won ? "ballpark-closest" : "ballpark-row")
    }
}
