import SwiftUI

// Be Honest (Vibe Check in the code): a question on a scale, like "How much of a morning person are you?".
// Everyone secretly puts themselves on the scale, then guesses where the room will land
// on average. The closer the guess, the more points, and a guess right on the number is a
// Bullseye worth a bonus. The second to last round counts double. The final round is the
// Spotlight: whoever has been hardest to read all game puts only themselves on the scale,
// everyone else guesses where, and it counts triple.
// The reveal drops everyone's guesses onto the scale, slams the real number in, then lays
// the whole room out on one line for everyone to argue about.

struct VibeScale: Codable, Equatable {
    let q: String
    let low: String
    let high: String
}

struct VibeFile: Codable {
    let scales: [VibeScale]
    /// Grown-up scales, mixed in on a wild night.
    var wild: [VibeScale]? = nil
}

final class VibeRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case answer, reveal, over
    }

    struct Dot: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let me: Int
        let guess: Int
        /// How far the guess was from the number everyone was aiming at.
        let off: Int
        let points: Int
        var id: Int { seat }

        var bullseye: Bool { off <= VibeRules.bullseyeRange }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        var scale: VibeScale
        /// This round's points are multiplied by this: 2 for the second to last round, 3 for the final.
        var multiplier: Int
        /// The final round: everyone guesses where this one person put themselves.
        var spotlight: String?
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Skips sent for an earlier step are ignored.
        var step: Int
        /// Seconds on the clock for this step, and which clock it is (bumped when time is added).
        var timeLimit: Int
        var clock: Int
        // This seat only.
        var seat: Int
        /// This seat is the one in the spotlight.
        var inSpotlight: Bool
        var answered: Bool
        /// Where this seat put themselves and the room, once locked in.
        var myMe: Int?
        var myGuess: Int?
        // The reveal.
        /// The number everyone was aiming at: the room's average, or in the final the spotlight's own answer.
        /// Nil when the spotlight never answered.
        var average: Int?
        /// Everyone's guess. In the final, everyone but the spotlight.
        var dots: [Dot]
        /// Whoever read the room best, tied names joined. Nil when nobody scored.
        var closest: String?
        /// The seats that read the room best.
        var best: [Int]
        var outlier: String?
        /// Whoever hit a Bullseye, tied names joined. Nil when nobody did.
        var bullseye: String?
        /// The final: how far off the room was on average, and what the spotlight scored for it.
        var spotlightMiss: Int?
        var spotlightPoints: Int?
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case answer(me: Int, guess: Int)
        case next
        case again
        case skipWaiting(step: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
    }

    static let rounds = 5
    /// Points for a perfect guess...
    static let perfect = 100
    /// ...minus this much for each step away from the number.
    static let perStep = 4
    /// A guess this close to the number is a Bullseye...
    static let bullseyeRange = 2
    /// ...worth this much on top.
    static let bullseyeBonus = 50
    /// Someone is only out on their own this far from the average...
    static let outlierDistance = 25
    /// ...and this much further out than the next person.
    static let outlierGap = 15
    /// The spotlight scores this much for each step the room missed by on average...
    static let spotlightPerStep = 5
    /// ...up to this much, before the final round's multiplier.
    static let spotlightCap = 150
    /// The room read the spotlight well when it missed by this much or less on average.
    static let spotlightReadMiss = 15
    /// Time to place yourself and guess the room.
    static let answerSeconds = 40
    /// Added when the clock runs out before there is a room to read.
    static let extraSeconds = 20

    /// How much a round counts: the second to last doubles, the final triples.
    static func multiplier(round: Int) -> Int {
        if round >= rounds { return 3 }
        if round == rounds - 1 { return 2 }
        return 1
    }

    /// What a guess earns: closer is more, a Bullseye adds a bonus, and the round's multiplier applies to it all.
    static func points(off: Int, multiplier: Int) -> Int {
        let base = max(0, perfect - perStep * off) + (off <= bullseyeRange ? bullseyeBonus : 0)
        return base * multiplier
    }

    let game = PartyGame.vibe
    private(set) var players: [String]
    private let scales: [VibeScale]
    private var used: [Int] = []
    private(set) var phase = Phase.answer
    private(set) var round = 0
    private var scale: VibeScale
    private(set) var answers: [Int: (me: Int, guess: Int)] = [:]
    private var points: [Int: Int] = [:]
    /// The number everyone aimed at this round.
    private(set) var average = 0
    private(set) var scores: [Int]
    private var away: Set<Int> = []
    /// Which clock is running for this step. Bumped when time is added, so every screen restarts it.
    private(set) var clock = 0
    private var extra = false
    /// The final round's spotlight, chosen when it starts. Nil in other rounds.
    private(set) var spotlightSeat: Int?
    /// How far each seat has put themselves from the room so far, added up. The biggest is hardest to read.
    private var spread: [Int: Int] = [:]
    /// The final: the room's average miss, and what the spotlight scored for it.
    private var spotlightMiss: Int?
    private var spotlightPoints: Int?
    /// The final ended without the spotlight's answer, so there was nothing to aim at.
    private var missingTarget = false

    init?(players: [String], scales: [VibeScale]) {
        guard players.count >= PartyGame.vibe.minPlayers, scales.count >= VibeRules.rounds, let first = scales.first else { return nil }
        self.players = players
        self.scales = scales
        self.scale = first
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// Where the game is: the round and the phase.
    var step: Int {
        round * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The host may skip the stragglers once two people are in, so there is a room to read.
    /// In the final the spotlight has to be one of them.
    var canSkip: Bool {
        guard phase == .answer else { return false }
        if let spot = spotlightSeat, answers[spot] == nil {
            return false
        }
        return answers.count >= 2
    }

    /// Seconds on the clock right now.
    var timeLimit: Int {
        guard phase == .answer else { return 0 }
        return extra ? VibeRules.extraSeconds : PartyTimer.seconds(VibeRules.answerSeconds)
    }

    private func startRound() {
        round += 1
        var choices = Array(scales.indices).filter { !used.contains($0) }
        if choices.isEmpty {
            used = []
            choices = Array(scales.indices)
        }
        let pick = choices.randomElement() ?? 0
        used.append(pick)
        PartyMemory.remember(.vibe, scales[pick].q)
        scale = scales[pick]
        answers = [:]
        points = [:]
        phase = .answer
        clock += 1
        extra = false
        spotlightMiss = nil
        spotlightPoints = nil
        missingTarget = false
        spotlightSeat = round >= VibeRules.rounds ? pickSpotlight() : nil
    }

    /// Whoever has put themselves furthest from the room all game, the hardest to read.
    /// Nil when fewer than two people are here, so the final plays like any other round.
    private func pickSpotlight() -> Int? {
        let here = seats.filter { !away.contains($0) }
        guard here.count >= 2 else { return nil }
        let most = here.map { spread[$0] ?? 0 }.max() ?? 0
        return here.filter { (spread[$0] ?? 0) == most }.randomElement()
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        return phase == .answer && answers[seat] == nil
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        guard phase == .answer else { return "" }
        if let spot = spotlightSeat {
            return seat == spot ? L("vibe.step.spot") : L("vibe.step.guess", ["name": players[spot]])
        }
        return L("vibe.step.answer")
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
        // The spotlight left before answering: someone else takes it, and the final starts over.
        if isAway, phase == .answer, seat == spotlightSeat, answers[seat] == nil {
            spotlightSeat = pickSpotlight()
            answers = [:]
            clock += 1
            extra = false
        }
        moveOnIfReady()
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .answer(me, guess):
            guard phase == .answer, seats.contains(seat), answers[seat] == nil else { return }
            answers[seat] = (me: min(100, max(0, me)), guess: min(100, max(0, guess)))
            moveOnIfReady()
        case .next:
            guard host, phase == .reveal else { return }
            if round >= VibeRules.rounds {
                phase = .over
            } else {
                startRound()
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            spread = [:]
            round = 0
            // The scales already played stay used, so a second game asks new ones.
            startRound()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            score()
        case let .timeUp(at, which):
            guard host, at == step, which == clock, phase == .answer else { return }
            // Enough to go on, or the extra time is up too: whoever is in is the room.
            if canSkip || (extra && !answers.isEmpty) {
                score()
            } else {
                // Nothing to read yet: a little more time instead of a dead end.
                extra = true
                clock += 1
            }
        }
    }

    /// The host can end the game whenever it's under way and not already on the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A round still being answered is dropped with no points for it;
    /// a round already revealed keeps its points. Then straight to the final scores.
    func finishNow() {
        guard canFinish else { return }
        if phase == .answer {
            answers = [:]
            points = [:]
        }
        spotlightSeat = nil
        extra = false
        // Any clock still running belongs to a step that is gone.
        clock += 1
        phase = .over
    }

    private func moveOnIfReady() {
        guard phase == .answer else { return }
        if seats.filter({ !away.contains($0) }).allSatisfy({ answers[$0] != nil }) {
            score()
        }
    }

    private func score() {
        guard !answers.isEmpty else { return }
        let multiplier = VibeRules.multiplier(round: round)
        points = [:]
        if let spot = spotlightSeat {
            phase = .reveal
            guard let target = answers[spot]?.me else {
                // The spotlight never answered: nothing to aim at, so nobody scores.
                missingTarget = true
                return
            }
            average = target
            var misses: [Int] = []
            for (seat, answer) in answers where seat != spot {
                let off = abs(answer.guess - target)
                misses.append(off)
                let gained = VibeRules.points(off: off, multiplier: multiplier)
                points[seat] = gained
                scores[seat] += gained
            }
            guard !misses.isEmpty else { return }
            // The spotlight scores for keeping the room guessing.
            let miss = Int((Double(misses.reduce(0, +)) / Double(misses.count)).rounded())
            let kept = min(VibeRules.spotlightCap, VibeRules.spotlightPerStep * miss) * multiplier
            spotlightMiss = miss
            spotlightPoints = kept
            scores[spot] += kept
            return
        }
        let values = answers.values.map { $0.me }
        average = Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
        for (seat, answer) in answers {
            let gained = VibeRules.points(off: abs(answer.guess - average), multiplier: multiplier)
            points[seat] = gained
            scores[seat] += gained
            spread[seat, default: 0] += abs(answer.me - average)
        }
        phase = .reveal
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .reveal && !missingTarget
        let guessers = answers.keys.sorted().filter { $0 != spotlightSeat }
        let dots: [Dot] = open ? guessers.compactMap { index in
            guard let answer = answers[index] else { return nil }
            return Dot(
                seat: index,
                name: players[index],
                me: answer.me,
                guess: answer.guess,
                off: abs(answer.guess - average),
                points: points[index] ?? 0
            )
        } : []
        // The best guess, shared when tied, and nobody's if nobody scored.
        let top = dots.map(\.points).max() ?? 0
        let best = top > 0 ? dots.filter { $0.points == top } : []
        let bullseyes = dots.filter(\.bullseye)
        // Out on their own: well away from the average, and well beyond the next furthest.
        var odd: Dot?
        if dots.count >= 3 && spotlightSeat == nil {
            let far = dots.sorted { abs($0.me - average) > abs($1.me - average) }
            let first = abs(far[0].me - average)
            let second = abs(far[1].me - average)
            if first >= VibeRules.outlierDistance && first - second >= VibeRules.outlierGap {
                odd = far[0]
            }
        }
        let mine = seats.contains(seat) ? answers[seat] : nil
        let live = phase != .over
        return View(
            phase: phase,
            round: round,
            rounds: VibeRules.rounds,
            scale: scale,
            multiplier: live ? VibeRules.multiplier(round: round) : 1,
            spotlight: live ? spotlightSeat.map { players[$0] } : nil,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            timeLimit: timeLimit,
            clock: clock,
            seat: seat,
            inSpotlight: live && spotlightSeat == seat && seats.contains(seat),
            answered: mine != nil,
            myMe: mine?.me,
            myGuess: mine?.guess,
            average: open ? average : nil,
            dots: dots,
            closest: best.isEmpty ? nil : best.map(\.name).joined(separator: " & "),
            best: best.map(\.seat),
            outlier: odd.map(\.name),
            bullseye: bullseyes.isEmpty ? nil : bullseyes.map(\.name).joined(separator: " & "),
            spotlightMiss: open ? spotlightMiss : nil,
            spotlightPoints: open ? spotlightPoints : nil,
            scores: PartyScore.ranked(players, scores)
        )
    }

    static func bot(_ view: View) -> Action? {
        guard view.phase == .answer, !view.answered else { return nil }
        return .answer(me: Int.random(in: 0...100), guess: Int.random(in: 20...80))
    }
}

// MARK: Screen

/// A scale from one end to the other, with a marker to drag or tap into place.
struct VibeSlider: View {
    @Binding var value: Double
    let color: Color
    let label: String
    /// Decided at the start of each drag: sideways moves the marker, up and down scrolls the page.
    @State private var sliding: Bool?

    private func move(to x: CGFloat, width: CGFloat) {
        let raw = Double((x - 24) / max(1, width - 48)) * 100
        let next = min(100, max(0, raw)).rounded()
        if next != value.rounded() && Int(next) % 10 == 0 {
            PartyFX.tap()
        }
        value = next
    }

    var body: some View {
        GeometryReader { box in
            let width = box.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: [Theme.surface2, color.opacity(0.9)], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 22)
                    .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2.5))
                Text(String(Int(value.rounded())))
                    .font(Theme.rounded(17, .black))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Theme.gold))
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 3))
                    .background(Circle().fill(Theme.ink).offset(y: 3))
                    .offset(x: (width - 48) * value / 100)
            }
            .frame(height: 52)
            .contentShape(Rectangle())
            .onTapGesture { location in
                move(to: location.x, width: width)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { drag in
                        if sliding == nil {
                            sliding = abs(drag.translation.width) >= abs(drag.translation.height)
                        }
                        // A mostly up and down swipe is the page scrolling, so the marker stays put.
                        guard sliding == true else { return }
                        move(to: drag.location.x, width: width)
                    }
                    .onEnded { _ in
                        sliding = nil
                    }
            )
        }
        .frame(height: 52)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(String(Int(value.rounded())))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(100, value + 10)
            case .decrement: value = max(0, value - 10)
            @unknown default: break
            }
        }
    }
}

struct VibeScreen: View {
    let view: VibeRules.View
    let ctx: PartyContext
    @State private var me = 50.0
    @State private var guess = 50.0
    /// Moved a marker this round, so running out of time sends where the markers are.
    @State private var touched = false
    @State private var startedAt = PartyClock.now()
    @Environment(\.partyOnTV) private var onTV

    private func send(_ action: VibeRules.Action) {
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

    /// Which clock is running. A new step, or time added, starts it again.
    private var clockKey: String {
        String(view.step) + "-" + String(view.clock)
    }

    /// Everyone on their own phone plays against the clock. One phone passed around does not.
    private var timed: Bool {
        !ctx.pass && view.phase == .answer && view.timeLimit > 0
    }

    /// Only phones act when time runs out: the big screen just shows the clock, and the
    /// UI walkthrough never runs out of time.
    private var clockSeconds: Int {
        timed && !onTV && !AppModel.isUITest ? view.timeLimit : 0
    }

    /// The gap between guesses landing on the scale.
    private var landGap: Double {
        PartyFX.slow ? 0.32 : 0
    }

    /// When the real number slams in, once every guess has landed.
    private var needleAt: Double {
        PartyFX.slow ? 0.5 + Double(view.dots.count) * landGap + 0.3 : 0
    }

    private var meBinding: Binding<Double> {
        Binding<Double>(get: { me }, set: { (value: Double) in
            me = value
            touched = true
        })
    }

    private var guessBinding: Binding<Double> {
        Binding<Double>(get: { guess }, set: { (value: Double) in
            guess = value
            touched = true
        })
    }

    /// What this phone sends: both markers, or in the final just the one this seat was asked for.
    private var myAnswer: VibeRules.Action {
        let mine = Int(me.rounded())
        let theirs = Int(guess.rounded())
        if view.spotlight != nil {
            return view.inSpotlight ? .answer(me: mine, guess: mine) : .answer(me: 50, guess: theirs)
        }
        return .answer(me: mine, guess: theirs)
    }

    var body: some View {
        PartyPage(game: .vibe, kicker: kicker) {
            if view.phase != .over {
                questionCard
            }
            switch view.phase {
            case .answer: answer
            case .reveal: reveal
            case .over:
                PartyFinal(scores: view.scores, game: .vibe, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(VibeRules.Action.again))
                }
            }
        }
        .partySuspense(
            view.phase == .reveal ? "reveal\(view.round)" : nil,
            game: .vibe,
            title: L("vibe.suspense"),
            bad: view.phase == .reveal && view.best.isEmpty
        )
        .onChange(of: view.round) { _, _ in
            resetMarkers()
        }
        .onChange(of: view.phase) { old, _ in
            // A game ended in round one and played again is round one twice: start it clean.
            if old == .over {
                resetMarkers()
            }
        }
        .onChange(of: view.spotlight) { _, _ in
            // A new spotlight means the final started over.
            resetMarkers()
        }
        .onChange(of: clockKey, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .partyClock(key: clockKey, seconds: clockSeconds) {
            timeUp()
        }
    }

    private func resetMarkers() {
        me = 50
        guess = 50
        touched = false
    }

    /// The clock ran out: send where the markers are, then the host moves the game on.
    private func timeUp() {
        let step = view.step
        let clock = view.clock
        if view.phase == .answer && ctx.seat >= 0 && !view.answered && touched {
            PartyFX.play(.send)
            send(myAnswer)
        }
        guard ctx.isHost else { return }
        // A moment for the last answers to arrive before the host calls time.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            send(.timeUp(step: step, clock: clock))
        }
    }

    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(view.scale.q)
                .font(Theme.rounded(onTable ? 28 : 23, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("vibe-question")
            HStack {
                Label(view.scale.low, glyph: "back")
                Spacer(minLength: 8)
                Label(view.scale.high, glyph: "forward")
                    .labelStyle(TrailingIconLabel())
                    .multilineTextAlignment(.trailing)
            }
            .font(Theme.rounded(13, .heavy))
            .opacity(0.7)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    // MARK: Answering

    @ViewBuilder
    private var answer: some View {
        if view.multiplier > 1 {
            VibeRoundBanner(
                text: view.spotlight.map { L("vibe.final.banner", ["name": $0]) } ?? L("vibe.double"),
                times: view.multiplier
            )
            HostLine(text: announceLine, delay: 0.5)
        }
        if timed {
            PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: PartyGame.vibe.accent2)
        }
        if ctx.seat >= 0 && !view.answered {
            if let name = view.spotlight, !view.inSpotlight {
                // The final: one marker, for where the spotlight put themselves.
                PartyNote(L("vibe.spot.now", ["name": name]))
                stepLabel(1, L("vibe.spot.guess", ["name": name]))
                VibeSlider(value: guessBinding, color: PartyGame.vibe.accent, label: L("vibe.spot.guess", ["name": name]))
                    .accessibilityIdentifier("vibe-room")
                scaleEnds
                PartyNote(L("vibe.how"))
            } else if view.inSpotlight {
                // The final, in the spotlight: just yourself, honestly.
                PartyNote(L("vibe.spot.you"))
                stepLabel(1, L("vibe.me"))
                VibeSlider(value: meBinding, color: PartyGame.vibe.accent2, label: L("vibe.me"))
                    .accessibilityIdentifier("vibe-me")
                scaleEnds
            } else {
                PartyNote(L("vibe.now"))
                stepLabel(1, L("vibe.me"))
                VibeSlider(value: meBinding, color: PartyGame.vibe.accent2, label: L("vibe.me"))
                    .accessibilityIdentifier("vibe-me")
                scaleEnds
                stepLabel(2, L("vibe.room"))
                VibeSlider(value: guessBinding, color: PartyGame.vibe.accent, label: L("vibe.room"))
                    .accessibilityIdentifier("vibe-room")
                scaleEnds
                PartyNote(L("vibe.how"))
            }
            Button(L("vibe.send")) {
                PartyFX.play(.send)
                send(myAnswer)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.vibe.accent))
            .accessibilityIdentifier("vibe-send")
        } else if ctx.seat >= 0 {
            PartyHeadline(L("vibe.locked"), detail: lockedDetail)
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            if let name = view.spotlight {
                PartyHeadline(L("vibe.spot.table", ["name": name]), detail: L("vibe.spot.table.detail", ["name": name]))
            } else {
                PartyHeadline(L("vibe.waiting"), detail: L("vibe.waiting.detail"))
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    /// What this phone locked in, said back so nobody wonders whether it went through.
    private var lockedDetail: String {
        let me = String(view.myMe ?? 50)
        let guess = String(view.myGuess ?? 50)
        if let name = view.spotlight {
            return view.inSpotlight
                ? L("vibe.locked.spot", ["me": me])
                : L("vibe.locked.guess", ["name": name, "guess": guess])
        }
        return L("vibe.locked.detail", ["me": me, "guess": guess])
    }

    /// The Host announces the double round and the Spotlight.
    private var announceLine: String? {
        if let name = view.spotlight {
            return HostSays("vibe.spotlight", ["name": name], salt: view.scale.q)
        }
        return HostSays("vibe.double", [:], salt: view.scale.q)
    }

    /// A numbered step on the answer screen, so it reads as "first this, then that".
    private func stepLabel(_ number: Int, _ text: String) -> some View {
        HStack(spacing: 8) {
            Text(String(number))
                .font(Theme.rounded(13, .black))
                .foregroundStyle(Theme.ink)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.gold))
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
            Text(text.uppercased())
                .font(Theme.rounded(13, .black))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }

    private var scaleEnds: some View {
        HStack {
            Text(view.scale.low)
            Spacer(minLength: 8)
            Text(view.scale.high)
                .multilineTextAlignment(.trailing)
        }
        .font(Theme.rounded(12, .heavy))
        .foregroundStyle(Theme.muted)
    }

    // MARK: Reveal

    @ViewBuilder
    private var reveal: some View {
        if let average = view.average {
            // First the guesses land on the scale, then the real number slams in among them.
            PartySection(view.spotlight.map { L("vibe.spot.guessed", ["name": $0]) } ?? L("vibe.guessed"))
            GuessLine(dots: view.dots, average: average, best: view.best, color: PartyGame.vibe.accent, gap: landGap, needleAt: needleAt)
            scaleEnds
            PartyBanner(
                title: view.spotlight.map { L("vibe.spot.said", ["name": $0, "n": String(average)]) } ?? L("vibe.average", ["n": String(average)]),
                detail: bannerDetail,
                color: PartyGame.vibe.accent,
                icon: view.bullseye != nil ? "Icon-target" : PartyGame.vibe.icon
            )
            .partyPop(delay: needleAt + 0.2)
            if let mine = view.dots.first(where: { $0.seat == view.seat }) {
                PartyPill(text: myLine(mine, average), color: view.best.contains(mine.seat) ? PartyGame.vibe.accent : Theme.surface2)
                    .partyPop(delay: needleAt + 0.4)
            }
            if let name = view.spotlight, let miss = view.spotlightMiss {
                PartyPill(
                    text: L(miss <= VibeRules.spotlightReadMiss ? "vibe.spot.read" : "vibe.spot.kept", ["name": name, "n": String(miss), "p": String(view.spotlightPoints ?? 0)]),
                    color: miss <= VibeRules.spotlightReadMiss ? Theme.surface2 : Theme.danger
                )
                .partyPop(delay: needleAt + 0.5)
            }
            HostLine(text: hostLine(average), delay: needleAt + 0.7)
            if view.spotlight == nil {
                // Then where everyone really put themselves, spreading out from the room's number.
                PartySection(L("vibe.stand"))
                RoomLine(dots: view.dots, average: average, color: PartyGame.vibe.accent2, delay: needleAt + 0.9)
                scaleEnds
                if let outlier = view.outlier {
                    PartyPill(text: L("vibe.outlier", ["name": outlier]), color: Theme.danger)
                }
            }
            Group {
                if crowd {
                    hostNext
                }
                PartySection(L("vibe.points"))
                ForEach(view.dots.sorted { $0.points > $1.points }) { dot in
                    PartyRow(
                        title: dot.name,
                        detail: reason(dot),
                        value: "+" + String(dot.points),
                        highlight: view.best.contains(dot.seat)
                    )
                }
                if let name = view.spotlight, let miss = view.spotlightMiss {
                    PartyRow(
                        title: name,
                        detail: withMultiplier(L("vibe.reason.spot", ["n": String(miss)])),
                        value: "+" + String(view.spotlightPoints ?? 0),
                        highlight: false
                    )
                }
            }
        } else {
            // The final ended without the spotlight's answer.
            PartyHeadline(
                L("vibe.spot.missing", ["name": view.spotlight ?? ""]),
                detail: L("vibe.spot.missing.detail")
            )
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: PartyGame.vibe.accent)
        if !crowd || view.average == nil {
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
            .buttonStyle(BigButtonStyle.color(PartyGame.vibe.accent))
            .accessibilityIdentifier("vibe-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    private var bannerDetail: String {
        if let names = view.bullseye {
            return L("vibe.bullseye", ["name": names])
        }
        if let closest = view.closest {
            return L(view.spotlight == nil ? "vibe.closest" : "vibe.spot.closest", ["name": closest])
        }
        return view.spotlight.map { L("vibe.spot.nobody", ["name": $0]) } ?? L("vibe.nobody")
    }

    /// This phone's own result, in one line: what they guessed, what it was, what it scored.
    private func myLine(_ dot: VibeRules.Dot, _ average: Int) -> String {
        if dot.bullseye {
            return L("vibe.mine.bullseye", ["guess": String(dot.guess), "p": String(dot.points)])
        }
        return L("vibe.mine", ["guess": String(dot.guess), "n": String(average), "p": String(dot.points)])
    }

    /// Why a guess scored what it did.
    private func reason(_ dot: VibeRules.Dot) -> String {
        let text = dot.bullseye
            ? L("vibe.reason.bullseye", ["guess": String(dot.guess), "bonus": String(VibeRules.bullseyeBonus)])
            : L("vibe.reason.off", ["guess": String(dot.guess), "off": String(dot.off)])
        return withMultiplier(text)
    }

    private func withMultiplier(_ text: String) -> String {
        view.multiplier > 1 ? text + ", x" + String(view.multiplier) : text
    }

    /// The host's take: a Bullseye, the Spotlight read or not, someone out on their own,
    /// nobody close, one sharp reader, or the room as a whole.
    private func hostLine(_ average: Int) -> String? {
        let salt = view.scale.low + String(view.round)
        if let names = view.bullseye {
            return HostSays("vibe.bullseye", ["name": names], salt: salt)
        }
        if let name = view.spotlight, let miss = view.spotlightMiss {
            return HostSays(miss <= VibeRules.spotlightReadMiss ? "vibe.spotlight.read" : "vibe.spotlight.fooled", ["name": name], salt: salt)
        }
        if let outlier = view.outlier {
            return HostSays("vibe.outlier", ["name": outlier], salt: salt)
        }
        if view.best.isEmpty {
            return HostSays("vibe.nobody", ["n": String(average)], salt: salt)
        }
        if view.best.count == 1, let closest = view.closest {
            return HostSays("vibe.closest", ["name": closest], salt: salt)
        }
        return HostSays("vibe.room", ["n": String(average)], salt: salt)
    }
}

/// The double round and the final announce themselves: a red plate slammed in once, with the multiplier.
private struct VibeRoundBanner: View {
    let text: String
    let times: Int
    @Environment(\.partyOnTV) private var onTV

    var body: some View {
        HStack(spacing: 10) {
            StickerIcon(name: "IconSmall-flame", size: 30)
            Text(text)
                .font(Theme.rounded(17, .black))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text("x" + String(times))
                .font(Theme.rounded(26, .black))
                .foregroundStyle(Theme.gold)
                .hardShadow(2)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .sticker(Theme.danger, radius: 18, depth: 4)
        .padding(.bottom, 4)
        .partyPop(delay: 0.2, slam: true)
        .accessibilityElement(children: .combine)
        .onAppear {
            guard !onTV else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + (PartyFX.slow ? 0.35 : 0)) {
                PartyFX.play(.land)
            }
        }
    }
}

/// Stacks markers on a 0 to 100 line in rows, so names never sit on top of each other.
private enum VibeRows {
    /// How far apart two markers on the same row must be, on the 0 to 100 scale.
    static let gap = 20
    static let maxRows = 4

    /// Each seat's row, counted up from the line, and how many rows there are.
    static func layout(_ marks: [(seat: Int, value: Int)]) -> (rows: [Int: Int], count: Int) {
        var lastOnRow: [Int] = []
        var rows: [Int: Int] = [:]
        for mark in marks.sorted(by: { $0.value < $1.value }) {
            let row: Int
            if let free = lastOnRow.firstIndex(where: { mark.value - $0 >= VibeRows.gap }) {
                row = free
            } else if lastOnRow.count < VibeRows.maxRows {
                row = lastOnRow.count
                lastOnRow.append(mark.value)
            } else {
                // Every row is crowded here: take the one with the most room.
                row = lastOnRow.indices.min { lastOnRow[$0] < lastOnRow[$1] } ?? 0
            }
            lastOnRow[row] = mark.value
            rows[mark.seat] = row
        }
        return (rows, max(1, lastOnRow.count))
    }
}

/// Falls into place from above the first time it shows. Reduce Motion gets a plain fade.
private struct VibeDrop: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = !PartyFX.slow

    func body(content: Content) -> some View {
        content
            .offset(y: landed || reduceMotion ? 0 : -90)
            .opacity(landed ? 1 : 0)
            .onAppear {
                let animation: Animation = reduceMotion ? .easeOut(duration: 0.25) : .spring(response: 0.45, dampingFraction: 0.62)
                withAnimation(animation.delay(delay)) {
                    landed = true
                }
            }
    }
}

/// Everyone's guess, dropping onto the scale one at a time, then the real number slamming in
/// as a gold needle. Points show on each guess once it's in.
private struct GuessLine: View {
    let dots: [VibeRules.Dot]
    let average: Int
    let best: [Int]
    let color: Color
    /// The gap between guesses landing, and when the needle slams in.
    let gap: Double
    let needleAt: Double
    @Environment(\.partyOnTV) private var onTV

    private static let rowHeight: CGFloat = 58
    /// Room above the guesses for the number on the needle.
    private static let top: CGFloat = 40

    var body: some View {
        let plan = VibeRows.layout(dots.map { (seat: $0.seat, value: $0.guess) })
        let height = GuessLine.top + CGFloat(plan.count) * GuessLine.rowHeight + 14
        GeometryReader { box in
            let width = max(1, box.size.width - 40)
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Theme.surface2)
                    .frame(height: 10)
                    .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
                    .offset(y: height - 12)
                VibeNeedle(value: average, height: height)
                    .partyPop(delay: needleAt, slam: true)
                    .offset(x: width * CGFloat(average) / 100 - 10)
                ForEach(Array(dots.enumerated()), id: \.element.id) { item in
                    let dot = item.element
                    let row = plan.rows[dot.seat] ?? 0
                    GuessPin(dot: dot, top: best.contains(dot.seat), color: color, pointsDelay: needleAt + 0.35)
                        .modifier(VibeDrop(delay: 0.2 + Double(item.offset) * gap))
                        .offset(
                            x: width * CGFloat(dot.guess) / 100 - 10,
                            y: GuessLine.top + CGFloat(plan.count - 1 - row) * GuessLine.rowHeight
                        )
                }
            }
        }
        .frame(height: height)
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(average))
        .onAppear {
            // A tick as each guess lands and a ding for the needle, from the phone only.
            guard PartyFX.slow, !onTV else { return }
            for index in dots.indices {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45 + Double(index) * gap) {
                    PartyFX.play(.tick)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + needleAt + 0.1) {
                PartyFX.play(.land)
            }
        }
    }
}

/// One guess on the scale: the guesser's initial, their name, and what it scored.
private struct GuessPin: View {
    let dot: VibeRules.Dot
    let top: Bool
    let color: Color
    let pointsDelay: Double

    var body: some View {
        VStack(spacing: 2) {
            Text(String(dot.name.prefix(1)).uppercased())
                .font(Theme.rounded(15, .black))
                .foregroundStyle(Theme.ink)
                .frame(width: 34, height: 34)
                .background(Circle().fill(color))
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
                .background {
                    // The best readers light up once the real number is in.
                    if top {
                        Circle()
                            .fill(Theme.gold)
                            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
                            .frame(width: 46, height: 46)
                            .partyPop(delay: pointsDelay, slam: true)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    Text("+" + String(dot.points))
                        .font(Theme.rounded(10.5, .black))
                        .foregroundStyle(Theme.ink)
                        .fixedSize()
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(dot.points > 0 ? Theme.gold : Theme.paper))
                        .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 1.5))
                        .offset(x: 18, y: -9)
                        .partyPop(delay: pointsDelay)
                }
            Text(dot.name)
                .font(Theme.rounded(10, .heavy))
                .lineLimit(1)
                .frame(width: 60)
        }
        .frame(width: 60)
    }
}

/// The real number: a gold needle with the number on top.
private struct VibeNeedle: View {
    let value: Int
    let height: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Text(String(value))
                .font(Theme.rounded(19, .black))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .stickerCapsule(Theme.gold, depth: 3, line: 2.5)
            Rectangle()
                .fill(Theme.gold)
                .frame(width: 5)
                .overlay(Rectangle().strokeBorder(Theme.ink, lineWidth: 1))
        }
        .frame(width: 60, height: height, alignment: .top)
    }
}

/// Everyone in the room on one line, with the average marked in gold.
private struct RoomLine: View {
    let dots: [VibeRules.Dot]
    let average: Int
    let color: Color
    /// When the dots start spreading out from the room's number.
    var delay = 0.3
    @State private var spread = !PartyFX.slow

    private static let rowHeight: CGFloat = 58

    var body: some View {
        let plan = VibeRows.layout(dots.map { (seat: $0.seat, value: $0.me) })
        let height = CGFloat(plan.count) * RoomLine.rowHeight + 14
        GeometryReader { box in
            let width = box.size.width - 40
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Theme.surface2)
                    .frame(height: 10)
                    .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
                    .offset(y: height - 12)
                Rectangle()
                    .fill(Theme.gold)
                    .frame(width: 4, height: height)
                    .offset(x: 18 + width * CGFloat(average) / 100)
                ForEach(dots) { dot in
                    let row = plan.rows[dot.seat] ?? 0
                    VStack(spacing: 2) {
                        Text(String(dot.name.prefix(1)).uppercased())
                            .font(Theme.rounded(15, .black))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(color))
                            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
                        Text(dot.name)
                            .font(Theme.rounded(10, .heavy))
                            .lineLimit(1)
                            .frame(width: 60)
                    }
                    .offset(
                        x: 3 + width * CGFloat(spread ? dot.me : average) / 100 - 13,
                        y: CGFloat(plan.count - 1 - row) * RoomLine.rowHeight
                    )
                }
            }
        }
        .frame(height: height)
        .padding(.vertical, 6)
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.7).delay(delay)) {
                spread = true
            }
        }
    }
}

/// A label with its icon after the text.
private struct TrailingIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon
        }
    }
}
