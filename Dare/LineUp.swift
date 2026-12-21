import SwiftUI

// Line Up
//
// A cooperative game for a room on its feet. Every round has a scale with two ends, like worst
// to best pizza topping, and everyone gets a secret number from 1 to 100. Out loud, each person
// names something that fits where their number sits on the scale ("a shark" for an 88 on scary
// animals). Then the whole room stands up and gets in order, lowest at one end and highest at
// the other, and everyone taps the spot they ended up in. The host locks the line and the real
// order flips in, lowest first.
//
// The room plays as one team: every spot called right counts, and a line with everyone in the
// right place is a Perfect line. Each player also scores for their own spot, so there is still
// a scoreboard at the end. A big room stays in one long line, because that is the fun of it.

/// One scale: what the low end and the high end mean, and what everyone names out loud.
struct LineUpScale: Codable, Equatable {
    let low: String
    let high: String
    /// What each person says out loud, like "Name a pizza topping".
    let prompt: String
}

/// The game's file, Content/<language>/party/lineup.json.
struct LineUpFile: Codable {
    let scales: [LineUpScale]
    /// Grown-up scales, mixed in on a wild night.
    var wild: [LineUpScale]? = nil
}

final class LineUpRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        /// One phone only: the phone goes round so everyone sees their number in private.
        case peek
        /// Talk, stand up, line up, and tap your spot.
        case line
        case reveal
        case over
    }

    /// One spot in the line and the names that say they are standing there. Never a number.
    struct Slot: Codable, Equatable, Identifiable {
        let spot: Int
        let names: [String]
        var id: Int { spot }
    }

    /// One person in the real line, once it is locked.
    struct Place: Codable, Equatable, Identifiable {
        /// Where they really belong, counted from the low end.
        let spot: Int
        let seat: Int
        let name: String
        let number: Int
        /// The spot they said they were in. Nil when they never picked one.
        let said: Int?
        var id: Int { seat }

        /// How far the spot they said is from the real one.
        var off: Int? {
            said.map { abs($0 - spot) }
        }

        var right: Bool {
            said == spot
        }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        var onePhone: Bool
        /// The scale: what the low end and the high end mean, and what to name out loud.
        var low: String
        var high: String
        var prompt: String
        /// How many people stand in this round's line.
        var size: Int
        /// Who speaks first.
        var starter: String
        /// Everyone in this round's line, in seat order. The shared screen puts them in order on one phone.
        var members: [PartyChoice]
        /// Every spot with the names that claimed it. Names only, never numbers.
        var slots: [Slot]
        var waitingFor: [String]
        /// The host can lock the line: somebody has picked a spot.
        var canLock: Bool
        /// Where the game is. Locks and clocks sent for an earlier step are ignored.
        var step: Int
        /// Seconds on the clock for this step, and which clock it is (bumped when time is added).
        var timeLimit: Int
        var clock: Int
        // This seat only.
        var seat: Int
        /// This seat stands in this round's line. A latecomer joins at the next round.
        var inLine: Bool
        /// This seat's secret number. Nil on every other seat and on the shared screen.
        var myNumber: Int?
        /// The spot this seat says it is standing in.
        var mySpot: Int?
        /// One phone: this seat has seen its number.
        var peeked: Bool
        // The reveal.
        /// The real line, lowest number first.
        var places: [Place]
        /// Spots called right this round.
        var right: Int
        /// Everyone in the line called their spot.
        var perfect: Bool
        /// What this seat scored this round.
        var gain: Int
        // The whole game.
        var teamRight: Int
        var teamSpots: Int
        var perfects: Int
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        /// One phone: this seat saw its number and hands the phone on.
        case seen
        /// "I'm standing in this spot", counted from the low end. Can change until the line is locked.
        case claim(spot: Int, round: Int)
        /// Host on one phone: the seats in the order the room is standing, low end first.
        case order([Int])
        /// Host: the line is done.
        case lock(step: Int)
        case next
        case again
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
    }

    static let minPlayers = 3
    static let lowest = 1
    static let highest = 100
    /// Points for calling your exact spot, and for being one off.
    static let exact = 2
    static let close = 1
    /// Talking, standing up and shuffling around takes a while, so the clock is generous.
    static let lineSeconds = 120
    /// Added when the clock runs out before anyone has picked a spot.
    static let extraSeconds = 30
    /// Fewer than this many scales and the game does not start.
    static let leastScales = 3
    /// From this many players a round takes longer, so the game plays one fewer.
    static let bigRoom = 16

    static func rounds(players: Int) -> Int {
        players >= bigRoom ? 4 : 5
    }

    /// What the night remembers each scale by.
    static func key(_ scale: LineUpScale) -> String {
        scale.low + " | " + scale.high
    }

    let game = PartyGame.lineup
    private(set) var players: [String]
    let onePhone: Bool
    let rounds: Int
    private let scales: [LineUpScale]
    private var used: [Int] = []
    private(set) var phase = Phase.line
    private(set) var round = 0
    private(set) var scale = LineUpScale(low: "", high: "", prompt: "")
    /// The seats standing in this round's line.
    private(set) var lineup: [Int] = []
    /// Each seat's secret number this round, all different.
    private(set) var numbers: [Int: Int] = [:]
    /// The spot each seat says it is in.
    private(set) var claims: [Int: Int] = [:]
    /// One phone: the seats that have seen their number.
    private var seen: Set<Int> = []
    private var starter = 0
    private(set) var scores: [Int]
    private var gains: [Int: Int] = [:]
    /// Spots called right over the whole game, out of every spot in every line.
    private(set) var teamRight = 0
    private(set) var teamSpots = 0
    private(set) var perfects = 0
    private var lastRight = 0
    private var lastPerfect = false
    private var away: Set<Int> = []
    private var extra = false
    /// Which clock is running for this step. Bumped when time is added, so every screen restarts it.
    private(set) var clock = 0

    init?(players: [String], file: LineUpFile?, settings: PartySettings) {
        guard let file = file, players.count >= LineUpRules.minPlayers else { return nil }
        let pool = PartyMemory.fresh(WildMix.mix(file.scales, file.wild, share: settings.wild), .lineup, enough: 12) { LineUpRules.key($0) }
        let usable = pool.filter { !$0.low.isEmpty && !$0.high.isEmpty && !$0.prompt.isEmpty }
        guard usable.count >= LineUpRules.leastScales else { return nil }
        self.players = players
        self.onePhone = settings.onePhone
        self.scales = usable
        self.rounds = LineUpRules.rounds(players: players.count)
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// Where the game is: the round and the phase.
    var step: Int {
        round * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// On everyone's phones the host can lock once anyone has picked a spot.
    /// One phone locks by putting every name in order instead.
    var canLock: Bool {
        phase == .line && !onePhone && !claims.isEmpty
    }

    /// Seconds on the clock right now. One phone has no clock.
    var timeLimit: Int {
        guard phase == .line, !onePhone else { return 0 }
        return extra ? LineUpRules.extraSeconds : PartyTimer.seconds(LineUpRules.lineSeconds)
    }

    /// The real line: lowest number first.
    var trueOrder: [Int] {
        lineup.sorted { (numbers[$0] ?? 0) < (numbers[$1] ?? 0) }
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
        scale = scales[pick]
        PartyMemory.remember(.lineup, LineUpRules.key(scale))
        // Everyone here stands in the line. Somebody away now joins again next round.
        lineup = seats.filter { !away.contains($0) }
        if lineup.count < 2 {
            lineup = Array(seats)
        }
        // A fresh shuffle of 1 to 100 deals everyone a different number.
        let deal = Array(LineUpRules.lowest...LineUpRules.highest).shuffled()
        numbers = [:]
        for (index, seat) in lineup.enumerated() where index < deal.count {
            numbers[seat] = deal[index]
        }
        starter = lineup.randomElement() ?? 0
        claims = [:]
        seen = []
        gains = [:]
        lastRight = 0
        lastPerfect = false
        extra = false
        phase = onePhone ? .peek : .line
        clock += 1
        moveOnIfReady()
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat), lineup.contains(seat) else { return false }
        switch phase {
        case .peek:
            return !seen.contains(seat)
        case .line:
            // One phone stays in the middle while the room lines up, so nobody is handed it.
            return !onePhone && claims[seat] == nil
        case .reveal, .over:
            return false
        }
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        phase == .peek ? L("lineup.step") : ""
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        // On one phone, somebody who leaves before seeing their number is not in this line at all,
        // so the others are not counted around a gap.
        if isAway, phase == .peek, !seen.contains(seat), lineup.contains(seat), lineup.count > 2 {
            lineup.removeAll { $0 == seat }
            numbers[seat] = nil
            if starter == seat {
                starter = lineup.first ?? 0
            }
        }
        moveOnIfReady()
    }

    /// A phone that walks in mid game stands in the line from the next round.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        return true
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case .seen:
            guard phase == .peek, lineup.contains(seat) else { return }
            seen.insert(seat)
            moveOnIfReady()
        case let .claim(spot, at):
            guard phase == .line, !onePhone, at == round, lineup.contains(seat), spot >= 1, spot <= lineup.count else { return }
            claims[seat] = spot
        case let .order(list):
            guard host, phase == .line, onePhone else { return }
            let here = lineup.filter { !away.contains($0) }
            guard list.count == here.count, Set(list) == Set(here) else { return }
            claims = [:]
            for (index, member) in list.enumerated() {
                claims[member] = index + 1
            }
            score()
        case let .lock(at):
            guard host, at == step, canLock else { return }
            score()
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
            teamRight = 0
            teamSpots = 0
            perfects = 0
            round = 0
            // The scales already played stay used, so a second game brings new ones.
            startRound()
        case let .timeUp(at, which):
            guard host, !onePhone, at == step, which == clock, phase == .line else { return }
            if claims.isEmpty && !extra {
                // Nobody has picked a spot yet: a little more time instead of an empty reveal.
                extra = true
                clock += 1
            } else {
                score()
            }
        }
    }

    /// The host can end the game whenever it is under way and not already on the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A line still open is dropped; a round already revealed keeps its points.
    func finishNow() {
        guard canFinish else { return }
        if phase == .line || phase == .peek {
            claims = [:]
        }
        phase = .over
    }

    /// One phone: once everyone has seen their number, the phone goes in the middle for the line.
    private func moveOnIfReady() {
        guard phase == .peek else { return }
        let here = lineup.filter { !away.contains($0) }
        if here.allSatisfy({ seen.contains($0) }) {
            phase = .line
        }
    }

    private func score() {
        guard phase == .line else { return }
        let order = trueOrder
        gains = [:]
        var right = 0
        var everyone = order.count >= 2
        for (index, seat) in order.enumerated() {
            let spot = index + 1
            guard let said = claims[seat] else {
                // A phone that dropped out can't spoil a perfect line. Anyone else who never picked can.
                if !away.contains(seat) {
                    everyone = false
                }
                continue
            }
            let off = abs(said - spot)
            if off == 0 {
                right += 1
            } else {
                everyone = false
            }
            let points = off == 0 ? LineUpRules.exact : (off == 1 ? LineUpRules.close : 0)
            if points > 0, scores.indices.contains(seat) {
                gains[seat] = points
                scores[seat] += points
            }
        }
        lastRight = right
        lastPerfect = everyone && right >= 2
        teamRight += right
        teamSpots += order.count
        if lastPerfect {
            perfects += 1
        }
        phase = .reveal
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let mine = seats.contains(seat) && lineup.contains(seat)
        let open = phase == .reveal
        var places: [Place] = []
        if open {
            for (index, member) in trueOrder.enumerated() where seats.contains(member) {
                places.append(Place(spot: index + 1, seat: member, name: players[member], number: numbers[member] ?? 0, said: claims[member]))
            }
        }
        var slots: [Slot] = []
        if phase == .line && !onePhone {
            for index in 0..<lineup.count {
                let spot = index + 1
                let names = lineup.filter { claims[$0] == spot && seats.contains($0) }.map { players[$0] }
                slots.append(Slot(spot: spot, names: names))
            }
        }
        // A seat sees its own number while the round is on, and nobody else's until the reveal.
        let showNumber = mine && (phase == .peek || phase == .line || phase == .reveal)
        return View(
            phase: phase,
            round: round,
            rounds: rounds,
            onePhone: onePhone,
            low: scale.low,
            high: scale.high,
            prompt: scale.prompt,
            size: lineup.count,
            starter: seats.contains(starter) ? players[starter] : "",
            members: lineup.filter { seats.contains($0) && !away.contains($0) }.map { PartyChoice(seat: $0, name: players[$0]) },
            slots: slots,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canLock: canLock,
            step: step,
            timeLimit: timeLimit,
            clock: clock,
            seat: seat,
            inLine: mine,
            myNumber: showNumber ? numbers[seat] : nil,
            mySpot: mine ? claims[seat] : nil,
            peeked: seen.contains(seat),
            places: places,
            right: open ? lastRight : 0,
            perfect: open && lastPerfect,
            gain: open ? (gains[seat] ?? 0) : 0,
            teamRight: teamRight,
            teamSpots: teamSpots,
            perfects: perfects,
            scores: PartyScore.ranked(players, scores)
        )
    }

    /// The pretend players only know their own number, like a real player before anyone talks,
    /// so they guess their spot from where it sits between 1 and 100. Now and then they are one off.
    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .peek:
            guard view.seat >= 0, view.inLine, !view.peeked else { return nil }
            return .seen
        case .line:
            guard !view.onePhone, view.inLine, view.mySpot == nil, let number = view.myNumber, view.size > 0 else { return nil }
            return .claim(spot: guess(number: number, size: view.size), round: view.round)
        case .reveal, .over:
            return nil
        }
    }

    /// The spot a number most likely sits at in a line of `size`, nudged one way now and then.
    static func guess(number: Int, size: Int) -> Int {
        guard size > 1 else { return 1 }
        let share = (Double(number) - 0.5) / Double(highest)
        var spot = Int(share * Double(size)) + 1
        if Int.random(in: 0..<4) == 0 {
            spot += Bool.random() ? 1 : -1
        }
        return min(size, max(1, spot))
    }

    /// The room plays as one team. A night where it ever made a perfect line is a win for everyone;
    /// otherwise nobody wins and nobody loses. Each player's own points count toward reading the room.
    static func night(_ view: View) -> NightResult {
        let names = view.scores.sorted { $0.seat < $1.seat }.map(\.name)
        var result = NightResult(game: "party.lineup", players: names)
        if view.perfects > 0 {
            result.winners = names
        }
        for line in view.scores {
            result.add(.reads, line.score, to: line.name)
        }
        return result
    }
}

// MARK: Screen

struct LineUpScreen: View {
    let view: LineUpRules.View
    let ctx: PartyContext
    @State private var startedAt = PartyClock.now()
    /// One phone: the names tapped so far on the shared screen, low end first.
    @State private var order: [Int] = []
    @Environment(\.partyOnTV) private var onTV

    private var accent: Color { PartyGame.lineup.accent }
    private var accent2: Color { PartyGame.lineup.accent2 }

    private func send(_ action: LineUpRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    private var kicker: String {
        view.phase == .over ? L("party.final") : L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])
    }

    /// The shared screen: a TV, an iPad, or the passed phone between turns.
    private var onTable: Bool {
        ctx.seat < 0
    }

    /// A long line gets tighter rows, and the host's button above the list so it is never a scroll away.
    private var crowd: Bool {
        view.size >= 8
    }

    /// Which clock is running. A new step, or time added, starts it again.
    private var clockKey: String {
        String(view.step) + "-" + String(view.clock)
    }

    /// Everyone on their own phone lines up against the clock. One phone passed around does not.
    private var timed: Bool {
        !ctx.pass && view.phase == .line && view.timeLimit > 0
    }

    /// Only phones act when time runs out: the big screen just shows the clock, and the
    /// UI walkthrough never runs out of time.
    private var clockSeconds: Int {
        timed && !onTV && !AppModel.isUITest ? view.timeLimit : 0
    }

    var body: some View {
        PartyPage(game: .lineup, kicker: kicker) {
            switch view.phase {
            case .peek:
                scaleCard
                peek
            case .line:
                scaleCard
                line
            case .reveal:
                scaleCard
                reveal
            case .over:
                teamCard
                PartyFinal(scores: view.scores, game: .lineup, ctx: ctx, again: {
                    ctx.playAgain(PartyCoder.encode(LineUpRules.Action.again))
                }, night: LineUpRules.night(view))
            }
        }
        .partySuspense(
            view.phase == .reveal ? "reveal\(view.round)" : nil,
            game: .lineup,
            title: L("lineup.suspense")
        )
        .onChange(of: clockKey, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .onChange(of: view.round) { _, _ in
            order = []
        }
        .partyClock(key: clockKey, seconds: clockSeconds) {
            timeUp()
        }
    }

    /// The clock ran out: the host locks whatever spots are in.
    private func timeUp() {
        guard ctx.isHost else { return }
        let step = view.step
        let clock = view.clock
        // A moment for the last taps to arrive before the host calls time.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            send(.timeUp(step: step, clock: clock))
        }
    }

    // MARK: The scale

    private var scaleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(view.prompt)
                .font(Theme.rounded(onTable ? 28 : 23, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("lineup-prompt")
            scaleEnd(LineUpRules.lowest, view.low)
            scaleEnd(LineUpRules.highest, view.high)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    private func scaleEnd(_ number: Int, _ text: String) -> some View {
        HStack(spacing: 10) {
            Text(String(number))
                .font(Theme.rounded(15, .black))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(minWidth: 44)
                .padding(.vertical, 5)
                .stickerCapsule(accent)
            Text(text)
                .font(Theme.rounded(onTable ? 19 : 16, .heavy))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    /// This seat's secret number, big, with a marker for where it sits between 1 and 100.
    private func numberCard(_ number: Int) -> some View {
        VStack(spacing: 6) {
            Text(L("lineup.yourNumber").uppercased())
                .font(Theme.rounded(12, .black))
                .opacity(0.8)
            Text(String(number))
                .font(Theme.rounded(84, .black))
                .monospacedDigit()
                .hardShadow(4)
                .lineLimit(1)
            GeometryReader { box in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.3))
                        .frame(height: 10)
                    Circle()
                        .fill(Theme.gold)
                        .frame(width: 20, height: 20)
                        .overlay(Circle().stroke(Theme.ink, lineWidth: 2.5))
                        .offset(x: max(0, box.size.width - 20) * CGFloat(number - LineUpRules.lowest) / CGFloat(LineUpRules.highest - LineUpRules.lowest))
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 20)
            .padding(.horizontal, 6)
            Text(L("lineup.keepSecret"))
                .font(Theme.rounded(14, .bold))
                .opacity(0.9)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 14)
        .sticker(accent, radius: 26, depth: 6)
        .padding(.bottom, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("lineup.yourNumber.label", ["n": String(number)]))
        .accessibilityIdentifier("lineup-number")
    }

    // MARK: Peeking, one phone

    @ViewBuilder
    private var peek: some View {
        if ctx.seat >= 0 && view.inLine, let number = view.myNumber {
            numberCard(number)
            Button(L("lineup.seen")) {
                PartyFX.play(.send)
                send(.seen)
            }
            .buttonStyle(view.peeked ? BigButtonStyle.off : BigButtonStyle.color(accent))
            .disabled(view.peeked)
            .accessibilityIdentifier("lineup-seen")
        } else {
            PartyHeadline(L("lineup.peek.title"), detail: L("lineup.peek.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: nil)
        }
    }

    // MARK: The line

    @ViewBuilder
    private var line: some View {
        if onTable && view.onePhone {
            orderEntry
        } else {
            if ctx.seat >= 0 && view.inLine, let number = view.myNumber {
                numberCard(number)
                PartyNote(L("lineup.starter", ["name": view.starter]))
            } else if ctx.seat >= 0 {
                PartyHeadline(L("lineup.notIn"), detail: L("lineup.notIn.detail"))
            } else {
                PartyHeadline(L("lineup.table.title"), detail: L("lineup.starter", ["name": view.starter]))
            }
            if timed {
                PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: accent2)
            }
            if crowd {
                lockButton
            }
            PartySection(lineTitle)
            if ctx.seat >= 0 && view.inLine {
                PartyNote(L("lineup.pick.detail"))
            }
            slotList
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: nil)
            if !crowd {
                lockButton
            }
        }
    }

    private var lineTitle: String {
        guard ctx.seat >= 0 && view.inLine else { return L("lineup.theLine") }
        if let spot = view.mySpot {
            return L("lineup.picked", ["n": String(spot)])
        }
        return L("lineup.pick")
    }

    private var slotList: some View {
        VStack(alignment: .leading, spacing: crowd ? 5 : 8) {
            endLabel(L("lineup.lowEnd", ["low": view.low]))
            ForEach(view.slots) { slot in
                slotRow(slot)
            }
            endLabel(L("lineup.highEnd", ["high": view.high]))
        }
    }

    private func endLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(Theme.rounded(12, .black))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func slotRow(_ slot: LineUpRules.Slot) -> some View {
        let mine = view.mySpot == slot.spot
        if ctx.seat >= 0 && view.inLine {
            Button {
                PartyFX.play(.pick)
                send(.claim(spot: slot.spot, round: view.round))
            } label: {
                slotLabel(slot, mine: mine)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("lineup-spot-\(slot.spot)")
        } else {
            slotLabel(slot, mine: false)
        }
    }

    private func slotLabel(_ slot: LineUpRules.Slot, mine: Bool) -> some View {
        let empty = slot.names.isEmpty
        let clash = slot.names.count > 1
        return HStack(spacing: 12) {
            Text(String(slot.spot))
                .font(Theme.rounded(crowd ? 16 : 18, .black))
                .monospacedDigit()
                .foregroundStyle(mine ? Theme.ink : .white)
                .frame(width: crowd ? 34 : 40, height: crowd ? 34 : 40)
                .background(Circle().fill(mine ? Theme.paper : accent))
                .overlay(Circle().stroke(Theme.ink, lineWidth: 2.5))
            Text(empty ? L("lineup.open") : shortNames(slot.names))
                .font(Theme.rounded(crowd ? 15 : 16, empty ? .semibold : .heavy))
                .foregroundStyle(mine ? Theme.ink : (empty ? Theme.muted : .white))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if clash {
                Text(L("lineup.clash"))
                    .font(Theme.rounded(12, .black))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .stickerCapsule(Theme.danger, depth: 2, line: 2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, crowd ? 5 : 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(mine ? Theme.gold : Theme.surface2, radius: 16, depth: mine ? 1 : 3, line: 2.5)
        .offset(y: mine ? 2 : 0)
        .padding(.bottom, 2)
        .accessibilityElement(children: .combine)
    }

    /// A spot most people share with nobody. When several claim it, the first few names and a count.
    private func shortNames(_ names: [String]) -> String {
        guard names.count > 3 else { return names.joined(separator: ", ") }
        return names.prefix(2).joined(separator: ", ") + " " + L("lineup.more", ["n": String(names.count - 2)])
    }

    @ViewBuilder
    private var lockButton: some View {
        if ctx.isHost {
            Button(L("lineup.lock")) {
                PartyFX.play(.send)
                send(.lock(step: view.step))
            }
            .buttonStyle(view.canLock ? BigButtonStyle.color(accent) : BigButtonStyle.off)
            .disabled(!view.canLock)
            .accessibilityIdentifier("lineup-lock")
            PartyNote(L("lineup.lock.detail"))
        } else if !onTV {
            PartyNote(L("lineup.lock.wait", ["name": ctx.hostName]))
        }
    }

    // MARK: The line on one phone

    /// The names tapped so far that are still in the line.
    private var placed: [Int] {
        order.filter { seat in view.members.contains { $0.seat == seat } }
    }

    private func memberName(_ seat: Int) -> String {
        view.members.first { $0.seat == seat }?.name ?? ""
    }

    @ViewBuilder
    private var orderEntry: some View {
        let done = placed
        let left = view.members.filter { !done.contains($0.seat) }
        PartyHeadline(L("lineup.order.title"), detail: L("lineup.order.detail"))
        PartyNote(L("lineup.starter", ["name": view.starter]))
        PartySection(L("lineup.lowEnd", ["low": view.low]))
        ForEach(Array(done.enumerated()), id: \.element) { item in
            HStack(spacing: 12) {
                Text(String(item.offset + 1))
                    .font(Theme.rounded(17, .black))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(accent))
                    .overlay(Circle().stroke(Theme.ink, lineWidth: 2.5))
                Text(memberName(item.element))
                    .font(Theme.rounded(17, .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .sticker(Theme.surface2, radius: 16, depth: 3, line: 2.5)
            .padding(.bottom, 2)
        }
        if !left.isEmpty {
            PartySection(L("lineup.order.left"))
            FlowLayout(spacing: 8) {
                ForEach(left) { member in
                    Button {
                        PartyFX.play(.pick)
                        order = done + [member.seat]
                    } label: {
                        Text(member.name)
                            .font(Theme.rounded(17, .heavy))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .stickerCapsule(Theme.paper)
                            .padding(.bottom, 3)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("lineup-name-\(member.seat)")
                }
            }
        }
        PartySection(L("lineup.highEnd", ["high": view.high]))
        if !done.isEmpty {
            HStack(spacing: 10) {
                Button(L("lineup.order.undo")) {
                    PartyFX.play(.pick)
                    order = Array(done.dropLast())
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("lineup-undo")
                Button(L("lineup.order.clear")) {
                    PartyFX.play(.pick)
                    order = []
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("lineup-clear")
            }
        }
        if ctx.isHost {
            let ready = left.isEmpty && done.count >= 2
            Button(L("lineup.lock")) {
                PartyFX.play(.send)
                send(.order(done))
            }
            .buttonStyle(ready ? BigButtonStyle.color(accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("lineup-lock")
        }
    }

    // MARK: The reveal

    /// The gap between two people flipping in. A long line comes in quicker, so the end is never far off.
    private var popStep: Double {
        min(0.45, 6.0 / Double(max(view.places.count, 1)))
    }

    /// The verdict lands once the whole line is in.
    private var landDelay: Double {
        PartyFX.slow ? Double(view.places.count) * popStep + 0.3 : 0
    }

    @ViewBuilder
    private var reveal: some View {
        if ctx.seat >= 0 && view.inLine {
            PartyPill(text: myLine, color: view.gain > 0 ? accent : Theme.surface2)
        }
        if crowd {
            hostNext
        }
        PartySection(L("lineup.real"))
        ForEach(Array(view.places.enumerated()), id: \.element.id) { item in
            placeRow(item.element)
                .partyPop(delay: PartyFX.slow ? Double(item.offset) * popStep : 0)
        }
        PartyBanner(
            title: bannerTitle,
            detail: bannerDetail,
            color: view.perfect ? Theme.success : accent,
            icon: view.perfect ? "Icon-trophy" : PartyGame.lineup.icon
        )
        .overlay(alignment: .top) {
            if view.perfect {
                ConfettiBurst(colors: [accent, accent2, Theme.gold, Theme.pink, .white])
                    .frame(height: 520)
                    .offset(y: -120)
                    .allowsHitTesting(false)
            }
        }
        .partyPop(delay: landDelay, slam: true)
        .accessibilityIdentifier("lineup-result")
        .onAppear {
            guard !onTV else { return }
            let perfect = view.perfect
            DispatchQueue.main.asyncAfter(deadline: .now() + landDelay) {
                PartyFX.play(perfect ? .win : .land)
            }
        }
        HostLine(text: hostText, delay: landDelay + 0.4)
        PartyNote(teamLine)
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: accent)
        if !crowd {
            hostNext
        }
    }

    private func placeRow(_ place: LineUpRules.Place) -> some View {
        let right = place.right
        let close = place.off == 1
        return HStack(spacing: 12) {
            Text(String(place.spot))
                .font(Theme.rounded(crowd ? 15 : 17, .black))
                .monospacedDigit()
                .foregroundStyle(right ? Theme.ink : .white)
                .frame(width: crowd ? 32 : 38, height: crowd ? 32 : 38)
                .background(Circle().fill(right ? Theme.paper : Theme.surface))
                .overlay(Circle().stroke(Theme.ink, lineWidth: 2.5))
            VStack(alignment: .leading, spacing: 1) {
                Text(place.name)
                    .font(Theme.rounded(16, .heavy))
                    .lineLimit(1)
                Text(saidLine(place))
                    .font(Theme.rounded(12.5, .semibold))
                    .opacity(0.8)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if right {
                Glyph("check", size: 18)
            }
            Text(String(place.number))
                .font(Theme.rounded(crowd ? 22 : 26, .black))
                .monospacedDigit()
        }
        .foregroundStyle(right ? Theme.ink : .white)
        .padding(.horizontal, 12)
        .padding(.vertical, crowd ? 5 : 8)
        .sticker(right ? Theme.gold : (close ? accent : Theme.surface2), radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lineup-place-\(place.spot)")
    }

    private func saidLine(_ place: LineUpRules.Place) -> String {
        guard let said = place.said else { return L("lineup.said.none") }
        if place.right { return L("lineup.row.right") }
        if place.off == 1 { return L("lineup.row.close", ["n": String(said)]) }
        return L("lineup.row.miss", ["n": String(said)])
    }

    private var bannerTitle: String {
        if view.perfect { return L("lineup.perfect") }
        return L("lineup.result", ["n": String(view.right), "of": String(view.size)])
    }

    private var bannerDetail: String {
        if view.perfect { return L("lineup.perfect.detail") }
        if view.right == 0 { return L("lineup.result.none") }
        return L("lineup.result.detail", ["low": view.low, "high": view.high])
    }

    /// How this phone's spot went.
    private var myLine: String {
        guard let said = view.mySpot else { return L("lineup.you.none") }
        if view.gain >= LineUpRules.exact {
            return L("lineup.you.exact", ["n": String(view.gain)])
        }
        if view.gain > 0 {
            return L("lineup.you.close", ["n": String(view.gain)])
        }
        let spot = view.places.first { $0.seat == view.seat }?.spot ?? 0
        return L("lineup.you.miss", ["said": String(said), "spot": String(spot)])
    }

    /// The host's word on the line. The same round picks the same line on every phone.
    private var hostText: String? {
        let salt = String(view.round) + view.low + view.high
        if view.perfect {
            return pickLine("lineup.host.perfect", salt: salt)
        }
        if view.right == 0 {
            return pickLine("lineup.host.mess", salt: salt)
        }
        if view.right * 2 >= view.size {
            return pickLine("lineup.host.good", salt: salt, ["n": String(view.right)])
        }
        return pickLine("lineup.host.some", salt: salt, ["n": String(view.right)])
    }

    /// One of three lines under `base`, picked the same way on every phone.
    private func pickLine(_ base: String, salt: String, _ values: [String: String] = [:]) -> String {
        var hash = 5381
        for byte in salt.utf8 {
            hash = (hash &* 33 &+ Int(byte)) & 0x7FFF_FFFF
        }
        return L(base + "." + String(hash % 3 + 1), values)
    }

    private var teamLine: String {
        let values = ["n": String(view.teamRight), "of": String(view.teamSpots), "p": String(view.perfects)]
        switch view.perfects {
        case 0: return L("lineup.team", values)
        case 1: return L("lineup.team.perfect1", values)
        default: return L("lineup.team.perfects", values)
        }
    }

    /// The host's way on, or a word on who has it.
    @ViewBuilder
    private var hostNext: some View {
        if ctx.isHost {
            Button(L(view.round >= view.rounds ? "party.seeWinner" : "party.nextRound")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("lineup-next")
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    // MARK: The end

    /// How the room did as a team, above the scoreboard.
    private var teamCard: some View {
        let won = view.perfects > 0
        return VStack(alignment: .leading, spacing: 6) {
            Text(L("lineup.final.kicker").uppercased())
                .font(Theme.rounded(12, .black))
                .opacity(0.75)
            Text(won ? L(view.perfects == 1 ? "lineup.final.perfect1" : "lineup.final.perfects", ["n": String(view.perfects)]) : L("lineup.final.none"))
                .font(Theme.rounded(28, .black))
                .hardShadow(2)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("lineup.final.spots", ["n": String(view.teamRight), "of": String(view.teamSpots)]))
                .font(Theme.rounded(15, .heavy))
                .opacity(0.9)
            Text(L(won ? "lineup.final.win" : "lineup.final.draw"))
                .font(Theme.rounded(13, .bold))
                .opacity(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(won ? Theme.success : Theme.surface2, radius: 22, depth: 4)
        .padding(.bottom, 4)
        .partyPop()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lineup-team")
    }
}
