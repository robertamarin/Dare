import SwiftUI

// Ride the Bus: a ladder of four guesses about the next card off the deck.
// Rung one: red or black. Rung two: higher or lower than the first card. Rung three: inside or
// outside the first two. Rung four: the suit.
//
// The climbs: players take turns. Every rung you get right adds to your pot (1, then 2, 3 and 4,
// so a full ladder is worth 10). After any right guess you can get off and hand the pot out as
// strikes to the others, or keep climbing. Miss a rung and the pot is gone, you take that rung's
// strikes yourself (1 to 4), and the ladder resets for the next climber.
//
// The bus: after the last climb, whoever has the most strikes rides the bus (a tie is broken
// by a shuffle). The rider needs all four right in a row. Every miss is a stop and the ladder
// starts over. Get all four and you are off the bus, free. Use up every stop and it is the end
// of the line: the stakes (or a drawn punishment) are yours. The ride always ends.
//
// Ties: a card of the same rank as the first card misses both higher and lower, and a card that
// matches either end misses both inside and outside. It is the same for every guess, so no call
// is ever safer than the other. The house rule: a tie goes to the bus.
//
// On one passed phone the climber holds the phone for the whole climb, the hand out and the
// result, then passes it on. The rider holds it for the whole ride.

final class BusRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        /// A player is guessing their way up the ladder.
        case climb
        /// The climber hands their pot out as strikes.
        case give
        /// How the climb went, before the next climber.
        case result
        /// The climbs are over: who rides the bus.
        case busStop
        /// The rider's run.
        case bus
        case over
    }

    /// The four rungs, bottom to top.
    enum Rung: Int, Codable, CaseIterable {
        case color = 0, highLow, inOut, suit
    }

    enum Guess: String, Codable, CaseIterable {
        case red, black, higher, lower, inside, outside, spades, hearts, diamonds, clubs

        static let suits: [Guess] = [.spades, .hearts, .diamonds, .clubs]

        var rung: Rung {
            switch self {
            case .red, .black: return .color
            case .higher, .lower: return .highLow
            case .inside, .outside: return .inOut
            case .spades, .hearts, .diamonds, .clubs: return .suit
            }
        }

        var suit: PlayingCard.Suit? {
            switch self {
            case .spades: return .spades
            case .hearts: return .hearts
            case .diamonds: return .diamonds
            case .clubs: return .clubs
            default: return nil
            }
        }
    }

    /// How a climb ended.
    enum Outcome: String, Codable {
        case missed, cashed, cleared
    }

    /// One line of the standings.
    struct Standing: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        var strikes: Int
        var clears: Int
        var away: Bool
        var id: Int { seat }
    }

    /// Strikes the climber handed to one player this turn.
    struct Gift: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let count: Int
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        /// The seat this view is for, or the table.
        var seat: Int
        /// How many players, for the hand out.
        var count: Int
        var onePhone: Bool
        /// Where the game is. Actions sent for an earlier step are ignored.
        var step: Int
        /// Who is guessing: the climber, or the rider on the bus.
        var climber: String
        var climberSeat: Int
        /// This seat is the one guessing or handing out.
        var isMe: Bool
        /// The cards on the ladder right now, bottom rung first.
        var ladder: [PlayingCard]
        /// The card that just missed, if the last guess missed.
        var missed: PlayingCard?
        /// On the bus: the ladder of the try that just failed.
        var wreck: [PlayingCard]
        var lastGuess: Guess?
        /// The verdict on the last card drawn. Nil before the first guess of a climb or ride.
        var lastRight: Bool?
        /// The last miss was a tie (same rank, or on the edge).
        var lastTie: Bool
        /// Goes up with every card drawn, all game long.
        var draws: Int
        var pot: Int
        var outcome: Outcome?
        /// Strikes the climber took for a miss.
        var taken: Int
        var gifts: [Gift]
        /// Who the climber can hand strikes to.
        var targets: [PartyChoice]
        /// The climb on screen, counting from 1, and how many there are.
        var turn: Int
        var turns: Int
        /// No climbs left after this one.
        var lastClimb: Bool
        /// Most strikes first.
        var board: [Standing]
        var rider: String
        var riderSeat: Int
        /// The rider was picked out of a tie.
        var tie: Bool
        /// Misses on the bus so far, and how many end the ride.
        var stop: Int
        var stops: Int
        /// Nil until the ride is over.
        var escaped: Bool?
        /// The bus actually left. False when the host ended the game before the ride.
        var rode: Bool
        /// The host cut the climbs short.
        var cutShort: Bool
        /// The host ended the ride early.
        var stopped: Bool
    }

    enum Action: Codable, Equatable {
        case guess(Guess, step: Int)
        /// Get off the ladder and hand the pot out.
        case cashOut(step: Int)
        /// Strikes for each seat, in seat order. They must add up to the pot.
        case give([Int], step: Int)
        /// After a climb: on to the next climber, or the bus.
        case next(step: Int)
        /// Host: the bus leaves.
        case board(step: Int)
        /// Host: stop waiting on the player who is guessing.
        case skip(step: Int)
        case again
    }

    static let rungCount = 4
    /// Misses on the bus before the end of the line.
    static let busStops = 5

    /// What a rung adds to the pot when you get it right, and costs you when you miss it.
    static func worth(_ rung: Int) -> Int {
        rung + 1
    }

    /// Everyone climbs this many times before the bus.
    static func rounds(for players: Int) -> Int {
        if players <= 3 { return 3 }
        if players <= 6 { return 2 }
        return 1
    }

    var game: PartyGame { .bus }
    let players: [String]
    let onePhone: Bool
    let rounds: Int
    /// The cards still to come, next card first. Tests set it to deal what they need.
    var deck: [PlayingCard]
    private(set) var phase = Phase.climb
    /// Which climb this is, counting from 0. The climber is `turn % players.count`.
    private(set) var turn = 0
    private(set) var ladder: [PlayingCard] = []
    private(set) var missed: PlayingCard?
    private(set) var wreck: [PlayingCard] = []
    private(set) var lastGuess: Guess?
    private(set) var lastRight: Bool?
    private(set) var lastTie = false
    private(set) var draws = 0
    private(set) var pot = 0
    private(set) var outcome: Outcome?
    private(set) var taken = 0
    private(set) var gifts: [Int: Int] = [:]
    private(set) var strikes: [Int]
    private(set) var clears: [Int]
    private(set) var rider: Int?
    private(set) var tie = false
    private(set) var stopsUsed = 0
    private(set) var escaped: Bool?
    private(set) var rode = false
    private(set) var cutShort = false
    private(set) var stopped = false
    private(set) var step = 0
    private var away: Set<Int> = []

    init?(players: [String], content: ContentStore, settings: PartySettings) {
        guard players.count >= PartyGame.bus.minPlayers, players.count <= PartyGame.bus.maxPlayers else { return nil }
        self.players = players
        self.onePhone = settings.onePhone
        self.rounds = BusRules.rounds(for: players.count)
        self.strikes = Array(repeating: 0, count: players.count)
        self.clears = Array(repeating: 0, count: players.count)
        self.deck = PlayingCard.shuffled()
        start()
    }

    private var seats: Range<Int> { 0..<players.count }

    var totalTurns: Int { rounds * players.count }

    /// Whose climb it is.
    var climberSeat: Int {
        players.isEmpty ? 0 : turn % players.count
    }

    /// Who is guessing right now: the climber, or the rider on the bus.
    private var actor: Int {
        switch phase {
        case .busStop, .bus, .over: return rider ?? -1
        case .climb, .give, .result: return climberSeat
        }
    }

    /// The seats the climber can hand strikes to.
    var giveTargets: [Int] {
        seats.filter { $0 != climberSeat && !away.contains($0) }
    }

    private func start() {
        strikes = Array(repeating: 0, count: players.count)
        clears = Array(repeating: 0, count: players.count)
        rider = nil
        tie = false
        stopsUsed = 0
        escaped = nil
        rode = false
        cutShort = false
        stopped = false
        deck = PlayingCard.shuffled()
        nextClimb(from: 0)
    }

    private func resetLadder() {
        ladder = []
        missed = nil
        wreck = []
        lastGuess = nil
        lastRight = nil
        lastTie = false
        pot = 0
        outcome = nil
        taken = 0
        gifts = [:]
    }

    /// The next card. An empty deck is shuffled again from every card not on the table.
    private func draw() -> PlayingCard {
        if deck.isEmpty {
            let showing = ladder + wreck
            deck = PlayingCard.fullDeck.filter { !showing.contains($0) }.shuffled()
        }
        if deck.isEmpty {
            deck = PlayingCard.shuffled()
        }
        return deck.removeFirst()
    }

    /// Whether a guess is right about `card`, given the cards already on the ladder.
    /// Aces are high. A tie (same rank for higher or lower, either end for inside or outside) is a miss.
    static func judge(_ guess: Guess, card: PlayingCard, ladder: [PlayingCard]) -> Bool {
        switch guess {
        case .red:
            return card.isRed
        case .black:
            return !card.isRed
        case .higher, .lower:
            guard let first = ladder.first else { return false }
            if card.highValue == first.highValue { return false }
            return (card.highValue > first.highValue) == (guess == .higher)
        case .inside, .outside:
            guard ladder.count >= 2 else { return false }
            let low = min(ladder[0].highValue, ladder[1].highValue)
            let high = max(ladder[0].highValue, ladder[1].highValue)
            let value = card.highValue
            if value == low || value == high { return false }
            let inside = value > low && value < high
            return inside == (guess == .inside)
        case .spades, .hearts, .diamonds, .clubs:
            return guess.suit == card.suit
        }
    }

    /// The card tied the guess: the same rank as the first card, or on either end.
    static func isTie(_ guess: Guess, card: PlayingCard, ladder: [PlayingCard]) -> Bool {
        switch guess.rung {
        case .highLow:
            guard let first = ladder.first else { return false }
            return card.highValue == first.highValue
        case .inOut:
            guard ladder.count >= 2 else { return false }
            return card.highValue == ladder[0].highValue || card.highValue == ladder[1].highValue
        case .color, .suit:
            return false
        }
    }

    /// The better call for the next rung: the side with more ranks left. Color and suit are a coin toss.
    static func smartGuess(_ ladder: [PlayingCard]) -> Guess {
        switch ladder.count {
        case 0:
            return Bool.random() ? .red : .black
        case 1:
            return ladder[0].highValue >= 8 ? .lower : .higher
        case 2:
            let low = min(ladder[0].highValue, ladder[1].highValue)
            let high = max(ladder[0].highValue, ladder[1].highValue)
            let insideRanks = max(0, high - low - 1)
            let outsideRanks = (low - 2) + (14 - high)
            return insideRanks > outsideRanks ? .inside : .outside
        default:
            return Guess.suits.randomElement() ?? .hearts
        }
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .climb, .give, .result: return seat == climberSeat
        case .bus: return seat == rider
        case .busStop, .over: return false
        }
    }

    func stepTitle(for seat: Int) -> String {
        switch phase {
        case .climb, .give, .result: return seat == climberSeat ? L("bus.step.climb") : ""
        case .bus: return seat == rider ? L("bus.step.ride") : ""
        case .busStop, .over: return ""
        }
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        guard seats.contains(seat) else { return }
        guard isAway else {
            away.remove(seat)
            return
        }
        away.insert(seat)
        switch phase {
        case .climb, .give, .result:
            // Their climb ends with nothing won or lost.
            if seat == climberSeat {
                nextClimb(from: turn + 1)
            }
        case .busStop:
            // Whoever rides has to be here: pick again from the people still in.
            if seat == rider && seats.contains(where: { !away.contains($0) }) {
                callTheBus()
                step += 1
            }
        case .bus:
            // On one phone nobody else can ride for them, so the ride stops where it is.
            // On everyone's phones a dropped connection often comes back: the game waits,
            // and the host has "Don't wait" if it doesn't.
            if seat == rider && onePhone {
                stopped = true
                endRide(escaped: false)
            }
        case .over:
            break
        }
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        switch action {
        case let .guess(guess, at):
            guard at == step, phase == .climb || phase == .bus, seat == actor else { return }
            play(guess)
        case let .cashOut(at):
            guard at == step, phase == .climb, seat == actor, pot > 0,
                  !ladder.isEmpty, ladder.count < BusRules.rungCount else { return }
            outcome = .cashed
            handOut()
            step += 1
        case let .give(counts, at):
            guard at == step, phase == .give, seat == actor else { return }
            give(counts)
        case let .next(at):
            guard at == step, phase == .result, PartySeat.isHost(seat) || seat == climberSeat else { return }
            nextClimb(from: turn + 1)
        case let .board(at):
            guard at == step, phase == .busStop, PartySeat.isHost(seat) else { return }
            boardTheBus()
        case let .skip(at):
            guard at == step, PartySeat.isHost(seat) else { return }
            switch phase {
            case .climb, .give:
                nextClimb(from: turn + 1)
            case .bus:
                stopped = true
                endRide(escaped: false)
            case .result, .busStop, .over:
                break
            }
        case .again:
            guard phase == .over, PartySeat.isHost(seat) else { return }
            start()
        }
    }

    /// The host can end the game any time before the final screen.
    var canFinish: Bool {
        phase != .over
    }

    /// During the climbs: straight to the bus, with the standings as they are.
    /// At the bus stop or on the bus: the ride ends where it is, and the rider has not got off.
    func finishNow() {
        switch phase {
        case .climb, .give, .result:
            cutShort = true
            callTheBus()
            step += 1
        case .busStop, .bus:
            stopped = true
            endRide(escaped: false)
        case .over:
            break
        }
    }

    private func play(_ guess: Guess) {
        guard guess.rung.rawValue == ladder.count, ladder.count < BusRules.rungCount else { return }
        let card = draw()
        let right = BusRules.judge(guess, card: card, ladder: ladder)
        lastTie = !right && BusRules.isTie(guess, card: card, ladder: ladder)
        lastGuess = guess
        lastRight = right
        draws += 1
        step += 1
        if right {
            if ladder.isEmpty {
                // A new try is under way: the last one's wreck goes.
                wreck = []
            }
            missed = nil
            ladder.append(card)
            if phase == .climb {
                pot += BusRules.worth(ladder.count - 1)
                if ladder.count == BusRules.rungCount {
                    clears[climberSeat] += 1
                    outcome = .cleared
                    handOut()
                }
            } else if ladder.count == BusRules.rungCount {
                endRide(escaped: true)
            }
        } else {
            missed = card
            if phase == .climb {
                let cost = BusRules.worth(ladder.count)
                strikes[climberSeat] += cost
                taken = cost
                pot = 0
                outcome = .missed
                phase = .result
            } else {
                stopsUsed += 1
                wreck = ladder
                ladder = []
                if stopsUsed >= BusRules.busStops {
                    endRide(escaped: false)
                }
            }
        }
    }

    /// The climber got off or cleared the ladder: the pot goes out as strikes.
    private func handOut() {
        gifts = [:]
        let targets = giveTargets
        guard pot > 0, !targets.isEmpty else {
            phase = .result
            return
        }
        if targets.count == 1 {
            // Only one person to give them to.
            gifts[targets[0]] = pot
            strikes[targets[0]] += pot
            phase = .result
        } else {
            phase = .give
        }
    }

    private func give(_ counts: [Int]) {
        guard counts.count == players.count, counts.allSatisfy({ $0 >= 0 }), counts.reduce(0, +) == pot else { return }
        let targets = Set(giveTargets)
        for (seat, count) in counts.enumerated() where count > 0 && !targets.contains(seat) {
            return
        }
        gifts = [:]
        for (seat, count) in counts.enumerated() where count > 0 {
            strikes[seat] += count
            gifts[seat] = count
        }
        phase = .result
        step += 1
    }

    /// Starts the climb at `index`, skipping anyone who left. After the last climb, the bus.
    private func nextClimb(from index: Int) {
        var next = max(0, index)
        while next < totalTurns && away.contains(next % max(1, players.count)) {
            next += 1
        }
        resetLadder()
        turn = next
        if next >= totalTurns {
            callTheBus()
        } else {
            phase = .climb
        }
        step += 1
    }

    /// Whoever has the most strikes rides. A tie is broken by a shuffle.
    private func callTheBus() {
        resetLadder()
        var pool = seats.filter { !away.contains($0) }
        if pool.isEmpty {
            pool = Array(seats)
        }
        let most = pool.map { strikes[$0] }.max() ?? 0
        let worst = pool.filter { strikes[$0] == most }
        tie = worst.count > 1
        rider = worst.randomElement() ?? 0
        stopsUsed = 0
        escaped = nil
        phase = .busStop
    }

    private func boardTheBus() {
        resetLadder()
        stopsUsed = 0
        rode = true
        if let rider = rider, away.contains(rider), onePhone {
            stopped = true
            endRide(escaped: false)
            return
        }
        phase = .bus
        step += 1
    }

    private func endRide(escaped: Bool) {
        self.escaped = escaped
        phase = .over
        step += 1
    }

    // MARK: Views

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let onBus = phase == .busStop || phase == .bus || phase == .over
        let who = onBus ? (rider ?? 0) : climberSeat
        let name = players.indices.contains(who) ? players[who] : ""
        let riderName = rider.flatMap { players.indices.contains($0) ? players[$0] : nil } ?? ""
        let board = seats.map {
            Standing(seat: $0, name: players[$0], strikes: strikes[$0], clears: clears[$0], away: away.contains($0))
        }.sorted { $0.strikes != $1.strikes ? $0.strikes > $1.strikes : $0.seat < $1.seat }
        let giftList = gifts.keys.sorted().map { Gift(seat: $0, name: players[$0], count: gifts[$0] ?? 0) }
        let targets = phase == .give ? giveTargets.map { PartyChoice(seat: $0, name: players[$0]) } : []
        let later = (turn + 1)..<max(turn + 1, totalTurns)
        let lastClimb = !later.contains { !away.contains($0 % max(1, players.count)) }
        let acting = (phase == .climb || phase == .give || phase == .result || phase == .bus) && seat == actor && seats.contains(seat)
        return View(
            phase: phase,
            seat: seat,
            count: players.count,
            onePhone: onePhone,
            step: step,
            climber: name,
            climberSeat: who,
            isMe: acting,
            ladder: ladder,
            missed: missed,
            wreck: wreck,
            lastGuess: lastGuess,
            lastRight: lastRight,
            lastTie: lastTie,
            draws: draws,
            pot: pot,
            outcome: outcome,
            taken: taken,
            gifts: giftList,
            targets: targets,
            turn: min(turn + 1, totalTurns),
            turns: totalTurns,
            lastClimb: lastClimb,
            board: board,
            rider: riderName,
            riderSeat: rider ?? -1,
            tie: tie,
            stop: stopsUsed,
            stops: BusRules.busStops,
            escaped: escaped,
            rode: rode,
            cutShort: cutShort,
            stopped: stopped
        )
    }

    /// A pretend player. It plays the better side, gets off before the suit, and hands out
    /// the whole pot to one person.
    static func bot(_ view: View) -> Action? {
        guard view.seat >= 0, view.isMe else { return nil }
        switch view.phase {
        case .climb:
            if view.pot > 0 && view.ladder.count >= 3 {
                return .cashOut(step: view.step)
            }
            return .guess(smartGuess(view.ladder), step: view.step)
        case .bus:
            return .guess(smartGuess(view.ladder), step: view.step)
        case .give:
            guard let target = view.targets.randomElement(), target.seat >= 0, target.seat < view.count else { return nil }
            var counts = Array(repeating: 0, count: view.count)
            counts[target.seat] = view.pot
            return .give(counts, step: view.step)
        case .result:
            return .next(step: view.step)
        case .busStop, .over:
            return nil
        }
    }
}

extension NightResult {
    /// Ride the Bus: the rider loses if they never got off; the fewest strikes win.
    static func bus(_ view: BusRules.View) -> NightResult {
        let bySeat = view.board.sorted { $0.seat < $1.seat }
        var result = NightResult(game: "party.bus", players: bySeat.map { $0.name })
        if view.phase == .over && view.escaped != true && !view.rider.isEmpty {
            result.losers = [view.rider]
        }
        let counts = bySeat.map { $0.strikes }
        if let fewest = counts.min(), let most = counts.max(), most > fewest {
            result.winners = bySeat.filter { $0.strikes == fewest && $0.name != view.rider }.map { $0.name }
        }
        return result
    }
}

// MARK: Words

private enum BusText {
    /// A card's rank for a sentence, like "7" or "K". The suit never matters to these calls.
    static func short(_ card: PlayingCard) -> String {
        card.rankLabel
    }

    static func strikes(_ count: Int) -> String {
        count == 1 ? L("bus.strikes.one") : L("bus.strikes", ["n": String(count)])
    }

    static func rung(_ index: Int) -> String {
        switch index {
        case 0: return L("bus.rung.color")
        case 1: return L("bus.rung.highLow")
        case 2: return L("bus.rung.inOut")
        default: return L("bus.rung.suit")
        }
    }

    /// The sticker for each rung, so the route reads at a glance.
    static func rungIcon(_ index: Int) -> String {
        switch index {
        case 0: return "Icon-bus-rung-color"
        case 1: return "Icon-bus-rung-highlow"
        case 2: return "Icon-bus-rung-inout"
        default: return "Icon-bus-rung-suit"
        }
    }

    static func guess(_ guess: BusRules.Guess) -> String {
        switch guess {
        case .red: return L("bus.guess.red")
        case .black: return L("bus.guess.black")
        case .higher: return L("bus.guess.higher")
        case .lower: return L("bus.guess.lower")
        case .inside: return L("bus.guess.inside")
        case .outside: return L("bus.guess.outside")
        case .spades, .hearts, .diamonds, .clubs:
            return guess.suit?.title ?? ""
        }
    }

    /// What the next rung asks.
    static func ask(_ ladder: [PlayingCard]) -> String {
        switch ladder.count {
        case 0: return L("bus.ask.color")
        case 1: return L("bus.ask.highLow", ["card": short(ladder[0])])
        case 2: return L("bus.ask.inOut", ["a": short(ladder[0]), "b": short(ladder[1])])
        default: return L("bus.ask.suit")
        }
    }
}

// MARK: Screen

struct BusScreen: View {
    let view: BusRules.View
    let ctx: PartyContext
    /// The step this phone last sent an action for. Buttons stay locked until the game moves on.
    @State private var sentStep: Int?
    /// The hand out being put together: strikes per seat.
    @State private var counts: [Int: Int] = [:]
    @Environment(\.partyOnTV) private var onTV
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var accent: Color { PartyGame.bus.accent }
    private var accent2: Color { PartyGame.bus.accent2 }

    /// The shared screen: a TV, an iPad, or the passed phone between turns.
    private var onTable: Bool {
        ctx.seat < 0
    }

    /// This phone is the one guessing or handing out.
    private var mine: Bool {
        view.isMe && ctx.seat >= 0 && !onTV
    }

    private var locked: Bool {
        sentStep == view.step
    }

    private func send(_ action: BusRules.Action) {
        let at = view.step
        sentStep = at
        ctx.send(PartyCoder.encode(action))
        // If the action was turned down, unlock again after a moment.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if sentStep == at {
                sentStep = nil
            }
        }
    }

    /// The host's way past someone who stopped answering, on everyone's phones only.
    private var skip: (() -> Void)? {
        guard ctx.isHost && !ctx.pass else { return nil }
        let at = view.step
        return { send(.skip(step: at)) }
    }

    private var kicker: String {
        switch view.phase {
        case .climb, .give, .result:
            return L("bus.kicker.climb", ["n": String(view.turn), "of": String(view.turns)])
        case .busStop, .bus:
            return L("bus.kicker.bus")
        case .over:
            return L("bus.kicker.over")
        }
    }

    /// A drumroll before the suit card, and before the rider is named.
    private var suspenseKey: String? {
        if view.phase == .busStop {
            return "rider-" + String(view.riderSeat) + "-" + String(view.draws) + "-" + String(view.step)
        }
        guard let guess = view.lastGuess, guess.rung == .suit, view.lastRight != nil else { return nil }
        return "suit-" + String(view.draws)
    }

    private var suspenseTitle: String {
        view.phase == .busStop ? L("bus.suspense.rider") : L("bus.suspense.suit")
    }

    // MARK: The route

    /// Where the bus stands: 0 is the depot, 1 to 4 the stops. A miss sends it back to the depot.
    private var busPosition: Int {
        switch view.phase {
        case .climb, .give, .bus:
            return view.ladder.count
        case .result:
            return view.missed == nil ? view.ladder.count : 0
        case .over:
            return view.escaped == true ? view.ladder.count : 0
        case .busStop:
            return 0
        }
    }

    /// After the drumroll on the suit the route is built again, so the bus starts at the last stop
    /// and drives (or rolls back) from there.
    private var busFrom: Int? {
        guard view.lastGuess?.rung == .suit, view.lastRight != nil else { return nil }
        return BusRules.rungCount - 1
    }

    private var showsRoute: Bool {
        switch view.phase {
        case .climb, .give, .result, .bus: return true
        case .over: return view.rode
        case .busStop: return false
        }
    }

    private var routeCards: [PlayingCard] {
        if view.phase == .over && view.escaped != true {
            return view.wreck
        }
        return view.ladder
    }

    private var routeMissed: PlayingCard? {
        switch view.phase {
        case .result: return view.missed
        case .over: return view.escaped == true ? nil : view.missed
        default: return nil
        }
    }

    /// The rider's name rides on the bus at the end.
    private var plate: String? {
        view.phase == .bus || view.phase == .over ? view.rider : nil
    }

    var body: some View {
        PartyPage(game: .bus, kicker: kicker) {
            content
        }
        .partySuspense(suspenseKey, game: .bus, title: suspenseTitle, bad: view.phase != .busStop && view.lastRight == false)
        .onChange(of: view.step) { _, _ in
            sentStep = nil
        }
        .onChange(of: view.phase) { _, now in
            counts = [:]
            if now == .over && !onTV {
                if view.escaped == true {
                    PartyFX.play(.win)
                } else {
                    PartyFX.play(.lose)
                }
            }
        }
        .onChange(of: view.draws) { _, _ in
            // The suit card gets the drumroll instead.
            guard !onTV, view.lastGuess?.rung != .suit else { return }
            if view.lastRight == true {
                PartyFX.sound("flip")
            } else {
                PartyFX.play(.strike)
            }
        }
    }

    /// The route sits in the same place from one step to the next, so the bus can drive along it
    /// as the game moves on: the header above it and the rest below change with the phase.
    @ViewBuilder
    private var content: some View {
        header
        if showsRoute {
            BusRoute(
                cards: routeCards,
                missed: routeMissed,
                position: busPosition,
                from: busFrom,
                big: onTable,
                active: view.phase == .climb || view.phase == .bus,
                plate: plate
            )
        }
        details
    }

    @ViewBuilder
    private var header: some View {
        switch view.phase {
        case .climb: climbHeader
        case .give: giveHeader
        case .result: resultHeader
        case .busStop: busStopStage
        case .bus: rideHeader
        case .over: overHeader
        }
    }

    @ViewBuilder
    private var details: some View {
        switch view.phase {
        case .climb: climbDetails
        case .give: giveDetails
        case .result: resultDetails
        case .busStop: EmptyView()
        case .bus: rideDetails
        case .over: overDetails
        }
    }

    // MARK: Climbing

    private var climbLine: String? {
        let values = ["name": view.climber, "n": String(view.pot)]
        let salt = view.climber + String(view.draws)
        guard view.lastRight == true else {
            return HostSays("bus.climb", values, salt: salt)
        }
        return HostSays(view.ladder.count >= 3 ? "bus.suitNext" : "bus.right", values, salt: salt)
    }

    @ViewBuilder
    private var climbHeader: some View {
        PartyHeadline(mine ? L("bus.climb.you") : L("bus.climb.title", ["name": view.climber]))
    }

    @ViewBuilder
    private var climbDetails: some View {
        askCard
        potStrip
        HostLine(text: climbLine, delay: 0.3)
        if mine {
            guessButtons
            if view.pot > 0 {
                Button {
                    PartyFX.play(.send)
                    send(.cashOut(step: view.step))
                } label: {
                    HStack(spacing: 8) {
                        StickerIcon(name: "Icon-bus-ticket", size: 32)
                        Text(L("bus.cashOut", ["strikes": BusText.strikes(view.pot)]))
                    }
                }
                .buttonStyle(locked ? BigButtonStyle.off : BigButtonStyle.white)
                .disabled(locked)
                .accessibilityIdentifier("bus-cash-out")
            }
        } else {
            PartyWaiting(names: [view.climber], ctx: ctx, skip: skip)
        }
        if onTable {
            PartySection(L("bus.standings"))
            BusStandings(lines: view.board)
        }
    }

    /// The question for the next stop, with its sticker.
    private var askCard: some View {
        HStack(spacing: 12) {
            StickerIcon(name: BusText.rungIcon(view.ladder.count), size: onTable ? 66 : 50)
            Text(BusText.ask(view.ladder))
                .font(Theme.rounded(onTable ? 25 : 19, .black))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .sticker(Theme.paper, radius: 18, depth: 4)
        .padding(.bottom, 4)
        .id("ask-" + String(view.ladder.count) + "-" + String(view.stop))
        .partyPop()
    }

    /// The pot is a stack of tickets: what a right call has earned so far, and what a miss costs.
    private var potStrip: some View {
        let risk = BusRules.worth(view.ladder.count)
        return HStack(spacing: 12) {
            BusTicketStack(count: view.pot, big: onTable)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("bus.pot", ["strikes": BusText.strikes(view.pot)]))
                    .font(Theme.rounded(onTable ? 21 : 16, .black))
                    .foregroundStyle(view.pot > 0 ? Theme.gold : Color.white)
                    .contentTransition(.numericText())
                Text(L("bus.risk", ["strikes": BusText.strikes(risk)]))
                    .font(Theme.rounded(onTable ? 16 : 13, .heavy))
                    .foregroundStyle(Theme.pink)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .sticker(Theme.surface2, radius: 18, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: view.pot)
    }

    @ViewBuilder
    private var guessButtons: some View {
        switch view.ladder.count {
        case 0:
            HStack(spacing: 10) {
                guessButton(.red, color: Color(hex: "#E11D48"))
                guessButton(.black, color: Color(hex: "#1F2937"))
            }
        case 1:
            HStack(spacing: 10) {
                guessButton(.higher, color: accent2)
                guessButton(.lower, color: accent2)
            }
        case 2:
            HStack(spacing: 10) {
                guessButton(.inside, color: accent2)
                guessButton(.outside, color: accent2)
            }
        default:
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 6) {
                ForEach(BusRules.Guess.suits, id: \.self) { guess in
                    guessButton(guess, color: guess.suit?.isRed == true ? Color(hex: "#E11D48") : Color(hex: "#1F2937"))
                }
            }
        }
        if view.ladder.count == 1 || view.ladder.count == 2 {
            PartyNote(L("bus.tieRule"))
        }
    }

    private func guessButton(_ guess: BusRules.Guess, color: Color) -> some View {
        Button {
            PartyFX.play(.send)
            send(.guess(guess, step: view.step))
        } label: {
            HStack(spacing: 8) {
                guessMark(guess)
                Text(BusText.guess(guess))
            }
        }
        .buttonStyle(locked ? BigButtonStyle.off : BigButtonStyle.color(color))
        .disabled(locked)
        .accessibilityIdentifier("bus-guess-" + guess.rawValue)
    }

    @ViewBuilder
    private func guessMark(_ guess: BusRules.Guess) -> some View {
        switch guess {
        case .red:
            SuitMark(suit: .hearts, size: 26, chip: true)
        case .black:
            SuitMark(suit: .spades, size: 26, chip: true)
        case .higher:
            Glyph("up", size: 20)
        case .lower:
            Glyph("down", size: 20)
        case .inside, .outside:
            EmptyView()
        case .spades, .hearts, .diamonds, .clubs:
            if let suit = guess.suit {
                SuitMark(suit: suit, size: 26, chip: true)
            }
        }
    }

    // MARK: Handing out

    /// Only strikes for people who can still take them: someone who left mid hand out drops off
    /// the list, and their strikes come back to give to someone else.
    private var handedSoFar: Int {
        let open = Set(view.targets.map { $0.seat })
        return counts.filter { open.contains($0.key) }.values.reduce(0, +)
    }

    @ViewBuilder
    private var giveHeader: some View {
        if mine {
            PartyHeadline(L("bus.give.title", ["strikes": BusText.strikes(view.pot)]), detail: L("bus.give.detail"))
        } else {
            PartyHeadline(L("bus.give.watch", ["name": view.climber, "strikes": BusText.strikes(view.pot)]))
        }
    }

    @ViewBuilder
    private var giveDetails: some View {
        let left = view.pot - handedSoFar
        HStack {
            Spacer(minLength: 0)
            BusTicketStack(count: mine ? left : view.pot, big: onTable)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        if mine {
            ForEach(view.targets) { target in
                giveRow(target)
            }
            Button(left == 0 ? L("bus.give.send") : L("bus.give.left", ["n": String(left)])) {
                var all = Array(repeating: 0, count: view.count)
                let open = Set(view.targets.map { $0.seat })
                for (seat, count) in counts where all.indices.contains(seat) && open.contains(seat) {
                    all[seat] = count
                }
                PartyFX.play(.send)
                send(.give(all, step: view.step))
            }
            .buttonStyle(left == 0 && !locked ? BigButtonStyle.color(accent2) : BigButtonStyle.off)
            .disabled(left != 0 || locked)
            .accessibilityIdentifier("bus-give-send")
        } else {
            HostLine(text: HostSays(view.outcome == .cleared ? "bus.cleared" : "bus.cashout", ["name": view.climber, "n": String(view.pot)], salt: view.climber + String(view.draws)), delay: 0.3)
            PartyWaiting(names: [view.climber], ctx: ctx, skip: skip)
            if onTable {
                PartySection(L("bus.standings"))
                BusStandings(lines: view.board)
            }
        }
    }

    private func giveRow(_ target: PartyChoice) -> some View {
        let count = counts[target.seat] ?? 0
        let left = view.pot - handedSoFar
        return HStack(spacing: 10) {
            Text(target.name)
                .font(Theme.rounded(18, .heavy))
                .lineLimit(1)
            Spacer(minLength: 0)
            stepButton("\u{2212}", enabled: count > 0) {
                counts[target.seat] = max(0, count - 1)
            }
            Text(String(count))
                .font(Theme.rounded(24, .black))
                .monospacedDigit()
                .frame(minWidth: 34)
            stepButton("+", enabled: left > 0) {
                counts[target.seat] = count + 1
            }
            .accessibilityIdentifier("bus-give-plus-\(target.seat)")
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .sticker(count > 0 ? Theme.gold : Theme.paper, radius: 18, depth: 4)
        .padding(.bottom, 4)
    }

    private func stepButton(_ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            guard enabled else { return }
            PartyFX.tap()
            action()
        } label: {
            Text(label)
                .font(Theme.rounded(24, .black))
                .foregroundStyle(enabled ? Theme.ink : Theme.ink.opacity(0.3))
                .frame(width: 44, height: 44)
                .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(enabled ? accent : Theme.paper), depth: enabled ? 3 : 0, line: 2.5))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    // MARK: After a climb

    private var resultTitle: String {
        switch view.outcome {
        case .missed?: return L("bus.missed.title")
        case .cashed?: return L("bus.cashed.title", ["name": view.climber])
        case .cleared?: return L("bus.cleared.title")
        case nil: return L("bus.done.title", ["name": view.climber])
        }
    }

    private var resultDetail: String {
        let handed = view.gifts.reduce(0) { $0 + $1.count }
        switch view.outcome {
        case .missed?:
            return L("bus.missed.detail", ["name": view.climber, "strikes": BusText.strikes(view.taken)])
        case .cashed?:
            return L("bus.cashed.detail", ["strikes": BusText.strikes(handed)])
        case .cleared?:
            return L("bus.cleared.detail", ["name": view.climber, "strikes": BusText.strikes(handed)])
        case nil:
            return ""
        }
    }

    private var resultIcon: String {
        switch view.outcome {
        case .missed?: return "Icon-bus-endline"
        case .cashed?: return "Icon-bus-ticket"
        case .cleared?: return "Icon-bus-bus"
        case nil: return PartyGame.bus.icon
        }
    }

    private var resultLine: String? {
        let moment: String
        switch view.outcome {
        case .missed?: moment = view.lastTie ? "bus.post" : "bus.miss"
        case .cashed?: moment = "bus.cashout"
        case .cleared?: moment = "bus.cleared"
        case nil: return nil
        }
        let n = view.outcome == .missed ? view.taken : view.gifts.reduce(0) { $0 + $1.count }
        return HostSays(moment, ["name": view.climber, "n": String(n)], salt: view.climber + String(view.draws))
    }

    @ViewBuilder
    private var resultHeader: some View {
        PartyBanner(
            title: resultTitle,
            detail: resultDetail,
            color: view.outcome == .missed ? Theme.danger : (view.outcome == .cleared ? Theme.success : accent2),
            icon: resultIcon
        )
    }

    @ViewBuilder
    private var resultDetails: some View {
        if view.lastTie {
            PartyNote(L("bus.tieRule"))
        }
        HostLine(text: resultLine, delay: 0.6)
        if !view.gifts.isEmpty {
            PartySection(L("bus.handedOut"))
            ForEach(view.gifts) { gift in
                PartyRow(title: gift.name, detail: "", value: "+" + String(gift.count))
            }
        }
        PartySection(L("bus.standings"))
        BusStandings(lines: view.board)
        if !onTV && (ctx.isHost || mine) {
            Button(view.lastClimb ? L("bus.toBus") : L("bus.next")) {
                send(.next(step: view.step))
            }
            .buttonStyle(locked ? BigButtonStyle.off : BigButtonStyle.color(accent))
            .disabled(locked)
            .accessibilityIdentifier("bus-next")
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    // MARK: The bus stop

    private var riderStrikes: Int {
        view.board.first(where: { $0.seat == view.riderSeat })?.strikes ?? 0
    }

    @ViewBuilder
    private var busStopStage: some View {
        BusArrival(rider: view.rider, big: onTable)
        VStack(spacing: 8) {
            Text(L("bus.rides.kicker"))
                .font(Theme.rounded(15, .black))
                .foregroundStyle(Theme.gold)
            Text(L("bus.rides", ["name": view.rider]))
                .font(Theme.rounded(onTable ? 42 : 34, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
                .partyPop(delay: 0.9, slam: true)
                .accessibilityIdentifier("bus-rider")
            Text(L("bus.rides.detail", ["strikes": BusText.strikes(riderStrikes)]))
                .font(Theme.rounded(16, .bold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        HostLine(
            text: HostSays(view.tie ? "bus.tie" : "bus.rider", ["name": view.rider, "n": String(riderStrikes)], salt: view.rider + String(view.draws)),
            delay: 1.2
        )
        PartyNote(L("bus.rules", ["n": String(view.stops)]))
        if view.cutShort {
            PartyNote(L("bus.cutShort"))
        }
        PartySection(L("bus.standings"))
        BusStandings(lines: view.board, rider: view.riderSeat)
        if ctx.isHost && !onTV {
            Button {
                PartyFX.play(.send)
                send(.board(step: view.step))
            } label: {
                HStack(spacing: 8) {
                    StickerIcon(name: "Icon-bus-bus", size: 34)
                    Text(L("bus.board"))
                }
            }
            .buttonStyle(locked ? BigButtonStyle.off : BigButtonStyle.color(accent))
            .disabled(locked)
            .accessibilityIdentifier("bus-board")
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    // MARK: The ride

    private var rideLine: String? {
        let left = max(0, view.stops - view.stop)
        let values = ["name": view.rider, "n": String(view.stops), "left": String(left)]
        let salt = view.rider + String(view.draws)
        guard let right = view.lastRight else {
            return HostSays("bus.ride.start", values, salt: salt)
        }
        if right {
            return HostSays(view.ladder.count >= 3 ? "bus.ride.last" : "bus.ride.right", values, salt: salt)
        }
        return HostSays(view.lastGuess?.rung == .suit ? "bus.ride.close" : "bus.ride.miss", values, salt: salt)
    }

    @ViewBuilder
    private var rideHeader: some View {
        PartyHeadline(mine ? L("bus.ride.you") : L("bus.ride.title", ["name": view.rider]))
        BusLineMap(used: view.stop, total: view.stops, big: onTable)
    }

    @ViewBuilder
    private var rideDetails: some View {
        if view.ladder.count == BusRules.rungCount - 1 {
            Text(L("bus.ride.lastCard"))
                .font(Theme.rounded(onTable ? 26 : 19, .black))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .stickerCapsule(Theme.gold)
                .phaseAnimator([false, true]) { content, up in
                    content.scaleEffect(up && !reduceMotion ? 1.07 : 1)
                } animation: { _ in
                    .easeInOut(duration: 0.55)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
        }
        askCard
        if view.missed != nil {
            PartySection(L("bus.lastTry"))
            BusLadderView(cards: view.wreck, missed: view.missed)
        }
        HostLine(text: rideLine, delay: 0.3)
        if mine {
            guessButtons
        } else {
            PartyWaiting(names: [view.rider], ctx: ctx, skip: skip)
        }
    }

    // MARK: The end of the line

    private var overTitle: String {
        if view.escaped == true {
            return L("bus.escaped.title", ["name": view.rider])
        }
        return view.rode ? L("bus.end.title", ["name": view.rider]) : L("bus.noRide.title", ["name": view.rider])
    }

    private var overDetail: String {
        if view.escaped == true {
            return L("bus.escaped.detail", ["n": String(view.stop)])
        }
        if view.stopped {
            return L("bus.stopped.detail")
        }
        return L("bus.end.detail", ["n": String(view.stops)])
    }

    @ViewBuilder
    private var overHeader: some View {
        let free = view.escaped == true
        BusFinale(free: free, big: onTable)
            .overlay(alignment: .top) {
                if free {
                    ConfettiBurst(colors: [accent, accent2, Theme.gold, Color.white])
                        .frame(height: 560)
                        .offset(y: -40)
                        .allowsHitTesting(false)
                }
            }
        PartyBanner(
            title: overTitle,
            detail: overDetail,
            color: free ? Theme.success : Theme.danger,
            icon: free ? "Icon-bus-escape" : "Icon-bus-endline"
        )
    }

    @ViewBuilder
    private var overDetails: some View {
        let free = view.escaped == true
        HostLine(
            text: view.stopped ? nil : HostSays(free ? "bus.escaped" : "bus.endOfLine", ["name": view.rider, "n": String(view.stop)], salt: view.rider + String(view.draws)),
            delay: 0.7
        )
        if free {
            PartyNote(L("bus.free"))
        } else if !view.rider.isEmpty {
            PunishmentCard(
                loser: view.rider,
                stakes: ctx.stakes,
                game: PartyGame.bus.title,
                canRecord: !onTV,
                shared: ctx.forfeit,
                draw: ctx.setForfeit,
                drawer: ctx.hostName
            )
            .partyPop(delay: 1.0)
        }
        PartySection(L("bus.final.board"))
        BusStandings(lines: view.board, rider: view.riderSeat)
        if !onTV {
            NightAwardsButton(result: NightResult.bus(view))
        }
        if ctx.isHost && !onTV {
            PartyAgainButtons(ctx: ctx, accent: accent, again: PartyCoder.encode(BusRules.Action.again))
        } else if !onTV && !ctx.pass {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}

// MARK: Pieces

/// The ladder as a bus route: the depot, then a stop for each rung with its sticker, the card dealt
/// there, and what it asks. The bus drives one stop along for every right call, with a little hop
/// when it pulls in, and rolls all the way back to the depot on a miss.
private struct BusRoute: View {
    let cards: [PlayingCard]
    let missed: PlayingCard?
    let position: Int
    let from: Int?
    let big: Bool
    let active: Bool
    let plate: String?
    @State private var busAt: Int
    @State private var hop: CGFloat = 0
    @State private var tilt: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(cards: [PlayingCard], missed: PlayingCard?, position: Int, from: Int?, big: Bool, active: Bool, plate: String?) {
        self.cards = cards
        self.missed = missed
        self.position = position
        self.from = from
        self.big = big
        self.active = active
        self.plate = plate
        _busAt = State(initialValue: from ?? position)
    }

    private var cardWidth: CGFloat { big ? 104 : 58 }
    private var depotWidth: CGFloat { big ? 76 : 40 }
    private var gap: CGFloat { big ? 14 : 6 }
    private var busSize: CGFloat { big ? 108 : 70 }
    private var roadHeight: CGFloat { big ? 14 : 10 }
    private var dot: CGFloat { big ? 18 : 13 }
    private var plateHeight: CGFloat { plate == nil ? 0 : (big ? 44 : 32) }
    private var totalWidth: CGFloat { depotWidth + CGFloat(BusRules.rungCount) * (cardWidth + gap) }
    /// Room for the bus, its name plate, and the hop as it pulls in.
    private var rowHeight: CGFloat { busSize * 0.8 + plateHeight + (big ? 12 : 8) }

    /// The middle of the depot (0) or of a stop (1 to 4), from the left of the route.
    private func centerX(_ stop: Int) -> CGFloat {
        let index = min(max(stop, 0), BusRules.rungCount)
        if index == 0 { return depotWidth / 2 }
        return depotWidth + gap + CGFloat(index - 1) * (cardWidth + gap) + cardWidth / 2
    }

    var body: some View {
        VStack(spacing: big ? 10 : 6) {
            road
            stops
        }
        .frame(width: totalWidth)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .onChange(of: position) { _, now in
            drive(to: now)
        }
        .onAppear {
            guard busAt != position else { return }
            let target = position
            DispatchQueue.main.asyncAfter(deadline: .now() + (PartyFX.slow ? 0.35 : 0)) {
                drive(to: target)
            }
        }
    }

    private var road: some View {
        ZStack(alignment: .bottomLeading) {
            Capsule()
                .fill(Theme.ink.opacity(0.6))
                .frame(width: totalWidth, height: roadHeight)
            BusDash()
                .stroke(Theme.gold.opacity(0.85), style: StrokeStyle(lineWidth: big ? 3 : 2, lineCap: .round, dash: [6, 7]))
                .frame(width: totalWidth - 16, height: roadHeight)
                .offset(x: 8)
            ForEach(0...BusRules.rungCount, id: \.self) { stop in
                Circle()
                    .fill(stop <= busAt ? Theme.gold : Theme.paper)
                    .frame(width: dot, height: dot)
                    .overlay(Circle().stroke(Theme.ink, lineWidth: 2.5))
                    .offset(x: centerX(stop) - dot / 2, y: (dot - roadHeight) / 2)
            }
            VStack(spacing: 2) {
                if let plate = plate {
                    Text(plate)
                        .font(Theme.rounded(big ? 18 : 13, .black))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .stickerCapsule(Theme.gold, depth: 2, line: 2)
                        .fixedSize()
                }
                StickerIcon(name: "Icon-bus-bus", size: busSize)
                    .rotationEffect(.degrees(tilt), anchor: .bottomLeading)
            }
            .frame(width: busSize)
            .offset(x: centerX(busAt) - busSize / 2, y: busSize * 0.22 - roadHeight / 2 + hop)
        }
        .frame(width: totalWidth, height: rowHeight, alignment: .bottomLeading)
        .accessibilityHidden(true)
    }

    private var stops: some View {
        HStack(alignment: .top, spacing: gap) {
            VStack(spacing: 4) {
                StickerIcon(name: "Icon-bus-stop", size: depotWidth)
                Text(L("bus.route.depot"))
                    .font(Theme.rounded(big ? 14 : 10.5, .black))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: depotWidth)
            ForEach(0..<BusRules.rungCount, id: \.self) { index in
                stop(index)
            }
        }
    }

    private func stop(_ index: Int) -> some View {
        let current = active && index == cards.count && missed == nil
        return VStack(spacing: big ? 6 : 4) {
            StickerIcon(name: BusText.rungIcon(index), size: big ? 50 : 30)
                .scaleEffect(current && !reduceMotion ? 1.18 : 1)
                .animation(.spring(response: 0.35, dampingFraction: 0.55), value: current)
            slot(index, current: current)
            Text(BusText.rung(index))
                .font(Theme.rounded(big ? 14 : 10, .black))
                .foregroundStyle(current ? Theme.gold : Theme.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: cardWidth)
    }

    @ViewBuilder
    private func slot(_ index: Int, current: Bool) -> some View {
        if index < cards.count {
            BusDealtCard(card: cards[index], width: cardWidth, miss: false)
                .id("card-" + String(index) + "-" + cards[index].id)
        } else if index == cards.count, let missed = missed {
            BusDealtCard(card: missed, width: cardWidth, miss: true)
                .id("miss-" + String(index) + "-" + missed.id)
        } else {
            PlayingCardView(card: nil, faceUp: false, width: cardWidth, back: PartyGame.bus.accent2, back2: PartyGame.bus.accent, selected: current)
                .opacity(index > cards.count ? 0.7 : 1)
        }
    }

    /// Forward: a spring to the next stop and a hop as it pulls in. Back: a jolt, then a long roll
    /// home to the depot. Reduce Motion just puts the bus where it belongs.
    private func drive(to target: Int) {
        let start = busAt
        guard target != start else { return }
        guard PartyFX.slow && !reduceMotion else {
            busAt = target
            return
        }
        if target > start {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.72)) {
                busAt = target
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
                withAnimation(.easeOut(duration: 0.12)) {
                    hop = big ? -14 : -9
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) {
                        hop = 0
                    }
                }
            }
        } else {
            withAnimation(.easeOut(duration: 0.16)) {
                tilt = -7
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(.easeInOut(duration: 0.95)) {
                    busAt = target
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.4)) {
                        tilt = 0
                    }
                }
            }
        }
    }
}

/// The dashed line down the middle of the road.
private struct BusDash: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

/// A small row of the cards from a try that failed on the bus, the missed card crossed out.
private struct BusLadderView: View {
    let cards: [PlayingCard]
    var missed: PlayingCard? = nil

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<BusRules.rungCount, id: \.self) { index in
                if index < cards.count {
                    BusDealtCard(card: cards[index], width: 44, miss: false)
                        .id("wreck-" + String(index) + "-" + cards[index].id)
                } else if index == cards.count, let missed = missed {
                    BusDealtCard(card: missed, width: 44, miss: true)
                        .id("wreck-miss-" + missed.id)
                } else {
                    PlayingCardView(card: nil, faceUp: false, width: 44, back: PartyGame.bus.accent2, back2: PartyGame.bus.accent)
                        .opacity(0.4)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}

/// A card that has just been dealt: it turns over into place the first time it shows.
private struct BusDealtCard: View {
    let card: PlayingCard
    let width: CGFloat
    let miss: Bool
    @State private var angle: Double = PartyFX.slow ? 90 : 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PlayingCardView(card: card, faceUp: true, width: width)
            .rotation3DEffect(.degrees(reduceMotion ? 0 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .overlay {
                if miss {
                    Glyph("close", size: width * 0.42)
                        .foregroundStyle(.white)
                        .padding(width * 0.1)
                        .background(Circle().fill(Theme.danger))
                        .overlay(Circle().stroke(Theme.ink, lineWidth: 2.5))
                        .rotationEffect(.degrees(-10))
                        .partyPop(delay: 0.35, slam: true)
                }
            }
            .onAppear {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) {
                    angle = 0
                }
            }
    }
}

/// The pot: one ticket for every strike in it, fanned out. A new ticket springs onto the stack.
private struct BusTicketStack: View {
    let count: Int
    var big = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var size: CGFloat { big ? 56 : 38 }
    private var spread: CGFloat { big ? 14 : 9 }

    var body: some View {
        let shown = min(max(count, 0), 10)
        ZStack(alignment: .leading) {
            if shown == 0 {
                StickerIcon(name: "Icon-bus-ticket", size: size)
                    .saturation(0)
                    .opacity(0.35)
            }
            ForEach(0..<shown, id: \.self) { index in
                StickerIcon(name: "Icon-bus-ticket", size: size)
                    .rotationEffect(.degrees(Double(index % 3 - 1) * 7))
                    .offset(x: CGFloat(index) * spread)
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.3).combined(with: .opacity))
            }
        }
        .frame(width: size + CGFloat(max(shown - 1, 0)) * spread, height: size, alignment: .leading)
        .animation(.spring(response: 0.4, dampingFraction: 0.55), value: shown)
        .accessibilityHidden(true)
    }
}

/// The ride as a line map: a stop sign for every miss allowed, crossed out once used, and the
/// end of the line waiting at the far end.
private struct BusLineMap: View {
    let used: Int
    let total: Int
    var big = false

    private var icon: CGFloat { big ? 52 : 34 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L("bus.stops"))
                    .font(Theme.rounded(big ? 18 : 14, .black))
                Spacer(minLength: 0)
                Text(L("bus.stops.left", ["n": String(max(0, total - used))]))
                    .font(Theme.rounded(big ? 18 : 14, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            HStack(spacing: 0) {
                ForEach(0..<max(total, 0), id: \.self) { index in
                    stopMark(index)
                    Capsule()
                        .fill(index < used ? Theme.danger : Theme.paper.opacity(0.5))
                        .frame(height: big ? 6 : 4)
                        .frame(maxWidth: .infinity)
                }
                StickerIcon(name: "Icon-bus-endline", size: icon * 1.2)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .sticker(Theme.surface2, radius: 18, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: used)
        .accessibilityElement(children: .combine)
    }

    private func stopMark(_ index: Int) -> some View {
        let gone = index < used
        return StickerIcon(name: "Icon-bus-stop", size: icon)
            .opacity(gone ? 0.45 : 1)
            .overlay {
                if gone {
                    Glyph("close", size: icon * 0.32)
                        .foregroundStyle(.white)
                        .padding(4)
                        .background(Circle().fill(Theme.danger))
                        .overlay(Circle().stroke(Theme.ink, lineWidth: 2))
                        .partyPop(slam: true)
                }
            }
    }
}

/// The bus pulls in at the stop to pick up its rider.
private struct BusArrival: View {
    let rider: String
    var big = false
    @State private var arrived = !PartyFX.slow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .bottom, spacing: big ? 0 : -6) {
            VStack(spacing: 2) {
                Text(rider)
                    .font(Theme.rounded(big ? 20 : 15, .black))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .stickerCapsule(Theme.gold, depth: 2, line: 2)
                    .fixedSize()
                StickerIcon(name: "Icon-bus-bus", size: big ? 200 : 150)
            }
            .offset(x: arrived || reduceMotion ? 0 : -480)
            StickerIcon(name: "Icon-bus-stop", size: big ? 130 : 92)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .onAppear {
            guard !arrived else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.78).delay(0.15)) {
                arrived = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
                PartyFX.sound("whoosh")
            }
        }
        .accessibilityHidden(true)
    }
}

/// The finale. Off the bus: the rider leaps free. End of the line: the bus drives into the barrier
/// and judders to a stop.
private struct BusFinale: View {
    let free: Bool
    var big = false
    @State private var arrived = !PartyFX.slow
    @State private var jolt = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if free {
                StickerIcon(name: "Icon-bus-escape", size: big ? 210 : 160)
                    .phaseAnimator([false, true]) { content, up in
                        content
                            .offset(y: reduceMotion ? 0 : (up ? -14 : 0))
                            .rotationEffect(.degrees(reduceMotion ? 0 : (up ? -6 : 4)))
                    } animation: { _ in
                        .easeInOut(duration: 0.55)
                    }
                    .partyPop(slam: true)
            } else {
                HStack(alignment: .bottom, spacing: big ? -14 : -10) {
                    StickerIcon(name: "Icon-bus-bus", size: big ? 180 : 130)
                        .rotationEffect(.degrees(jolt && !reduceMotion ? -6 : 0), anchor: .bottomTrailing)
                        .offset(x: arrived || reduceMotion ? 0 : -440)
                    StickerIcon(name: "Icon-bus-endline", size: big ? 150 : 108)
                        .offset(x: jolt && !reduceMotion ? 5 : 0)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .onAppear {
            guard !free, !arrived else { return }
            withAnimation(.easeIn(duration: 0.7)) {
                arrived = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                withAnimation(.spring(response: 0.18, dampingFraction: 0.3)) {
                    jolt = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) {
                        jolt = false
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Everyone's strikes, most first. The rider is picked out in gold.
private struct BusStandings: View {
    let lines: [BusRules.Standing]
    var rider: Int? = nil

    var body: some View {
        VStack(spacing: 0) {
            ForEach(lines) { line in
                PartyRow(
                    title: line.name,
                    detail: line.clears > 0 ? L("bus.board.clears", ["n": String(line.clears)]) : "",
                    value: BusText.strikes(line.strikes),
                    highlight: line.seat == rider
                )
                .opacity(line.away ? 0.55 : 1)
            }
        }
    }
}
