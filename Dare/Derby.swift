import SwiftUI

// Horse Race (Derby in the code). The four aces are horses at the start of a track of seven
// face-down cards. Everyone backs a suit and bets one to three strikes on it (strikes, never
// money). Then cards are flipped one at a time from the rest of the deck and the ace of that
// suit moves up a step. Once every horse has passed a row of the track, that row's card turns
// over and sends the horse of its suit back a step. The first ace past the finish line wins.
// Backers of the winner hand their strikes out to anyone they like; backers of the horse in
// last place take their own. The Host calls the race like a sports announcer.

final class DerbyRules: PartyRules {
    typealias Suit = PlayingCard.Suit

    enum Phase: String, Codable, CaseIterable {
        /// Everyone picks a horse and a bet.
        case bet
        /// The bets are in and the horses wait at the start. The host starts the race.
        case gate
        /// Cards are flipping. Once a horse crosses the line the race stays here, finished.
        case race
        /// Backers of the winner hand out their strikes.
        case payout
        case over
    }

    struct Bet: Codable, Equatable {
        var suit: PlayingCard.Suit
        var strikes: Int
    }

    struct Backer: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let strikes: Int
        var id: Int { seat }
    }

    struct Horse: Codable, Equatable, Identifiable {
        let suit: PlayingCard.Suit
        /// 0 is the start. `finish` is past the finish line.
        var position: Int
        /// Steps forward so far, for the little hop each time.
        var moves: Int
        /// Times a track card sent it back.
        var knocks: Int
        /// Cheers from its backers' phones.
        var cheers: Int
        /// Who backed it. Empty while the bets are still secret.
        var backers: [Backer]
        var id: String { suit.rawValue }
    }

    /// One row of the track, with its card once it has turned over.
    struct Row: Codable, Equatable, Identifiable {
        let number: Int
        let card: PlayingCard?
        var id: Int { number }
    }

    enum CallKind: String, Codable {
        case off, lead, pass, comeback, setback, stretch, finish, photo
    }

    /// The last big moment of the race, for the Host to call.
    struct Call: Codable, Equatable {
        let kind: CallKind
        let suit: PlayingCard.Suit?
        /// The flip it happened on.
        let flip: Int
        /// The horse that lost the lead, or came second in a photo finish.
        var other: PlayingCard.Suit?
    }

    /// One player's strikes at the end.
    struct Tally: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        /// Every strike they take: their own lost bet plus what was handed to them.
        var took: Int
        /// From their own bet on the last horse.
        var lost: Int
        /// Who handed them strikes, like "Ava" or "Ava x2".
        var from: [String]
        /// Strikes they handed out.
        var gave: Int
        var id: Int { seat }
    }

    /// A backer of the winner, handing out strikes.
    struct Giver: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let total: Int
        let left: Int
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        /// Which race this is. Play again starts the next one.
        var race: Int
        /// Where the game is. Skips sent for an earlier step are ignored.
        var step: Int
        var seat: Int
        var waitingFor: [String]
        var canSkip: Bool
        var betCount: Int
        var playerCount: Int
        // The track.
        var horses: [Horse]
        var rows: [Row]
        var finish: Int
        var flips: Int
        var pileLeft: Int
        var lastCard: PlayingCard?
        /// The track card that turned on the last flip, if one did.
        var lastSetback: PlayingCard?
        /// The horse in front on its own, or the winner.
        var leader: PlayingCard.Suit?
        var winner: PlayingCard.Suit?
        /// Last place, once the race is over.
        var last: PlayingCard.Suit?
        /// First to last.
        var standings: [PlayingCard.Suit]
        var call: Call?
        // This seat only.
        var myBet: Bet?
        /// Strikes this seat still has to hand out.
        var myLeft: Int
        /// Everyone this seat can hand a strike to.
        var targets: [PartyChoice]
        // The payout.
        var givers: [Giver]
        var tally: [Tally]
    }

    enum Action: Codable, Equatable {
        case bet(suit: PlayingCard.Suit, strikes: Int)
        /// Host: they're off.
        case go(race: Int)
        /// Host: the next card. `at` is the number of flips so far, so a late repeat is ignored.
        case flip(at: Int)
        /// A backer yelling at the screen.
        case cheer
        /// Host: from the finish line to the payout.
        case settle(race: Int)
        /// A backer of the winner hands one strike to someone.
        case give(to: Int)
        case skipWaiting(step: Int)
        case again
    }

    /// Rows of the track. A horse wins one step past the last row.
    static let rowCount = 7
    static var finishLine: Int { rowCount + 1 }
    static let maxBet = 3
    /// A new leader who was alone in last place this recently is a comeback.
    static let comebackWindow = 8

    var game: PartyGame { .derby }
    let players: [String]
    private let onePhone: Bool
    /// Tests can fix the order of the 48 cards: the track first, then the pile.
    private let fixedDeck: [PlayingCard]?

    private(set) var phase = Phase.bet
    private(set) var race = 1
    private(set) var bets: [Int: Bet] = [:]
    private var positions: [Suit: Int] = [:]
    private var moves: [Suit: Int] = [:]
    private var knocks: [Suit: Int] = [:]
    private var cheers: [Suit: Int] = [:]
    /// The face-down cards beside the track, row 1 first.
    private(set) var track: [PlayingCard] = []
    /// How many rows of the track have turned over.
    private(set) var turned = 0
    private var pile: [PlayingCard] = []
    private(set) var flips = 0
    private(set) var lastCard: PlayingCard?
    private var setbackFlip = false
    private(set) var winner: Suit?
    /// The last horse to be in front on its own.
    private var leaderNow: Suit?
    /// The flip on which each horse was last alone at the back.
    private var lastSeenLast: [Suit: Int] = [:]
    /// Horses that have reached the home stretch, so it is only called once each.
    private var stretched: Set<Suit> = []
    private(set) var call: Call?
    /// Strikes each backer of the winner still has to hand out.
    private(set) var left: [Int: Int] = [:]
    /// Strikes handed out: giver, then who got them, then how many.
    private var gifts: [Int: [Int: Int]] = [:]
    private var away: Set<Int> = []

    convenience init?(players: [String], content: ContentStore, settings: PartySettings) {
        self.init(players: players, onePhone: settings.onePhone, deck: nil)
    }

    init?(players: [String], onePhone: Bool = false, deck: [PlayingCard]?) {
        guard players.count >= PartyGame.derby.minPlayers, players.count <= PartyGame.maxPlayers else { return nil }
        self.players = players
        self.onePhone = onePhone
        self.fixedDeck = deck
        deal()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// The 48 cards that are not aces, in the fixed order if a valid one was given.
    static func racingCards(_ fixed: [PlayingCard]?) -> [PlayingCard] {
        let all = PlayingCard.fullDeck.filter { $0.rank != 1 }
        if let fixed = fixed, fixed.count == all.count, Set(fixed) == Set(all) {
            return fixed
        }
        return all.shuffled()
    }

    private func deal() {
        let cards = DerbyRules.racingCards(fixedDeck)
        track = Array(cards.prefix(DerbyRules.rowCount))
        pile = Array(cards.dropFirst(DerbyRules.rowCount))
        turned = 0
        flips = 0
        lastCard = nil
        setbackFlip = false
        winner = nil
        leaderNow = nil
        call = nil
        positions = [:]
        moves = [:]
        knocks = [:]
        cheers = [:]
        lastSeenLast = [:]
        stretched = []
        for suit in Suit.allCases {
            positions[suit] = 0
            moves[suit] = 0
            knocks[suit] = 0
            cheers[suit] = 0
        }
        bets = [:]
        left = [:]
        gifts = [:]
        phase = .bet
    }

    func position(_ suit: Suit) -> Int {
        positions[suit] ?? 0
    }

    /// Where the game is: the race and the phase.
    var step: Int {
        race * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// First to last: furthest along, then the horse that ran more, then suit order.
    var standings: [Suit] {
        let order = Suit.allCases
        let sorted = order.sorted { (a: Suit, b: Suit) -> Bool in
            let pa = position(a)
            let pb = position(b)
            if pa != pb { return pa > pb }
            let ma = moves[a] ?? 0
            let mb = moves[b] ?? 0
            if ma != mb { return ma > mb }
            return (order.firstIndex(of: a) ?? 0) < (order.firstIndex(of: b) ?? 0)
        }
        guard let winner = winner else { return sorted }
        return [winner] + sorted.filter { $0 != winner }
    }

    /// The horse in front on its own. Nil when two or more share the lead.
    private func uniqueLeader() -> Suit? {
        let top = Suit.allCases.map { position($0) }.max() ?? 0
        let front = Suit.allCases.filter { position($0) == top }
        return front.count == 1 ? front.first : nil
    }

    /// The horse alone at the back. Nil when two or more share last place.
    private func uniqueLast() -> Suit? {
        let low = Suit.allCases.map { position($0) }.min() ?? 0
        let back = Suit.allCases.filter { position($0) == low }
        return back.count == 1 ? back.first : nil
    }

    /// The host can skip the stragglers once someone has bet, and at any time in the payout.
    var canSkip: Bool {
        switch phase {
        case .bet: return !bets.isEmpty
        case .payout: return true
        default: return false
        }
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .bet: return bets[seat] == nil
        case .payout: return (left[seat] ?? 0) > 0
        default: return false
        }
    }

    func stepTitle(for seat: Int) -> String {
        switch phase {
        case .bet:
            return L("derby.step.bet")
        case .payout:
            let count = left[seat] ?? 0
            return count > 0 ? L("derby.step.give", ["n": String(count)]) : ""
        default:
            return ""
        }
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        guard seats.contains(seat) else { return }
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        // A backer of the winner who left: their strikes go out at random.
        if isAway, phase == .payout, (left[seat] ?? 0) > 0 {
            handOutRest(seat)
        }
        moveOnIfReady()
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .bet(suit, strikes):
            guard phase == .bet, seats.contains(seat), bets[seat] == nil else { return }
            bets[seat] = Bet(suit: suit, strikes: min(DerbyRules.maxBet, max(1, strikes)))
            moveOnIfReady()
        case let .go(at):
            guard host, phase == .gate, at == race else { return }
            phase = .race
            call = Call(kind: .off, suit: nil, flip: 0, other: nil)
        case let .flip(at):
            guard host, phase == .race, winner == nil, at == flips else { return }
            flipCard()
        case .cheer:
            guard phase == .race, winner == nil, seats.contains(seat), let bet = bets[seat] else { return }
            cheers[bet.suit, default: 0] += 1
        case let .settle(at):
            guard host, phase == .race, winner != nil, at == race else { return }
            settle(random: false)
        case let .give(to):
            guard phase == .payout, seats.contains(seat), seats.contains(to), to != seat, (left[seat] ?? 0) > 0 else { return }
            giveOne(from: seat, to: to)
            moveOnIfReady()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            if phase == .bet {
                phase = .gate
            } else if phase == .payout {
                for giver in left.keys.sorted() where (left[giver] ?? 0) > 0 {
                    handOutRest(giver)
                }
                moveOnIfReady()
            }
        case .again:
            guard host, phase == .over else { return }
            race += 1
            deal()
        }
    }

    /// The host can end it during the race or the payout.
    var canFinish: Bool {
        phase == .race || phase == .payout
    }

    /// Ends the game now: the horse in front wins, any strikes still to hand out go at random,
    /// and everyone goes to the results.
    func finishNow() {
        guard canFinish else { return }
        if phase == .race {
            if winner == nil {
                crownLeader()
            }
            settle(random: true)
        } else {
            for giver in left.keys.sorted() where (left[giver] ?? 0) > 0 {
                handOutRest(giver)
            }
            moveOnIfReady()
        }
        phase = .over
    }

    private func moveOnIfReady() {
        switch phase {
        case .bet:
            let here = seats.filter { !away.contains($0) }
            if !bets.isEmpty && here.allSatisfy({ bets[$0] != nil }) {
                phase = .gate
            }
        case .payout:
            if left.values.allSatisfy({ $0 <= 0 }) {
                phase = .over
            }
        default:
            break
        }
    }

    /// The next card from the pile moves its horse, and a row of the track may turn.
    private func flipCard() {
        guard !pile.isEmpty else {
            // Can't happen with a full deck, but a race always ends with a winner.
            crownLeader()
            return
        }
        let card = pile.removeFirst()
        flips += 1
        lastCard = card
        setbackFlip = false
        let suit = card.suit
        let before = leaderNow
        positions[suit] = position(suit) + 1
        moves[suit, default: 0] += 1

        if position(suit) >= DerbyRules.finishLine {
            winner = suit
            leaderNow = suit
            let order = standings
            let runnerUp: Suit? = order.count > 1 ? order[1] : nil
            let close = runnerUp.map { position($0) >= DerbyRules.finishLine - 1 } ?? false
            call = Call(kind: close ? .photo : .finish, suit: suit, flip: flips, other: close ? runnerUp : nil)
            return
        }

        // Every horse has passed the next row: its card turns and sends that suit back a step.
        var knocked: Suit? = nil
        let next = turned + 1
        if next <= DerbyRules.rowCount && next <= track.count && Suit.allCases.allSatisfy({ position($0) >= next }) {
            let row = track[next - 1]
            turned = next
            setbackFlip = true
            knocked = row.suit
            positions[row.suit] = max(0, position(row.suit) - 1)
            knocks[row.suit, default: 0] += 1
        }

        let lead = uniqueLeader()
        if let back = uniqueLast() {
            lastSeenLast[back] = flips
        }
        var news: Call? = nil
        if let knocked = knocked {
            news = Call(kind: .setback, suit: knocked, flip: flips, other: nil)
        } else if let lead = lead, lead != before {
            let comeback = lastSeenLast[lead].map { flips - $0 <= DerbyRules.comebackWindow } ?? false
            if comeback {
                news = Call(kind: .comeback, suit: lead, flip: flips, other: before)
            } else {
                news = Call(kind: before == nil ? .lead : .pass, suit: lead, flip: flips, other: before)
            }
        } else if position(suit) == DerbyRules.finishLine - 1 && !stretched.contains(suit) {
            stretched.insert(suit)
            news = Call(kind: .stretch, suit: suit, flip: flips, other: nil)
        }
        if let lead = lead {
            leaderNow = lead
        }
        if let news = news {
            call = news
        }
    }

    /// No horse crossed the line: the one in front wins.
    private func crownLeader() {
        guard winner == nil else { return }
        let first = standings.first ?? .spades
        winner = first
        leaderNow = first
        call = Call(kind: .finish, suit: first, flip: flips, other: nil)
    }

    /// From the finish line to the payout. Backers of the winner get their strikes to hand out.
    private func settle(random: Bool) {
        guard winner != nil else { return }
        left = [:]
        gifts = [:]
        for (seat, bet) in bets where bet.suit == winner {
            left[seat] = bet.strikes
        }
        phase = .payout
        for giver in left.keys.sorted() where random || away.contains(giver) {
            handOutRest(giver)
        }
        moveOnIfReady()
    }

    private func giveOne(from giver: Int, to target: Int) {
        let count = left[giver] ?? 0
        guard count > 0 else { return }
        left[giver] = count - 1
        gifts[giver, default: [:]][target, default: 0] += 1
    }

    /// Hands out whatever this backer has left, at random, to anyone else still here.
    private func handOutRest(_ giver: Int) {
        let others = seats.filter { $0 != giver }
        let here = others.filter { !away.contains($0) }
        let pool = here.isEmpty ? others : here
        guard !pool.isEmpty else {
            left[giver] = 0
            return
        }
        while (left[giver] ?? 0) > 0 {
            giveOne(from: giver, to: pool.randomElement() ?? pool[0])
        }
    }

    /// Everyone's strikes so far, most first.
    private func tallies() -> [Tally] {
        var rows: [Tally] = seats.map { Tally(seat: $0, name: players[$0], took: 0, lost: 0, from: [], gave: 0) }
        if winner != nil, phase == .payout || phase == .over, let lastSuit = standings.last {
            for (seat, bet) in bets where bet.suit == lastSuit && seats.contains(seat) {
                rows[seat].lost = bet.strikes
                rows[seat].took += bet.strikes
            }
        }
        for giver in gifts.keys.sorted() where seats.contains(giver) {
            let given = gifts[giver] ?? [:]
            for target in given.keys.sorted() where seats.contains(target) {
                let count = given[target] ?? 0
                guard count > 0 else { continue }
                rows[target].took += count
                rows[target].from.append(count > 1 ? players[giver] + " x" + String(count) : players[giver])
                rows[giver].gave += count
            }
        }
        return rows.sorted { (a: Tally, b: Tally) -> Bool in
            a.took != b.took ? a.took > b.took : a.seat < b.seat
        }
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase != .bet
        let horses: [Horse] = Suit.allCases.map { (suit: Suit) -> Horse in
            let backers: [Backer] = open ? bets.keys.sorted().compactMap { (key: Int) -> Backer? in
                guard let bet = bets[key], bet.suit == suit, seats.contains(key) else { return nil }
                return Backer(seat: key, name: players[key], strikes: bet.strikes)
            } : []
            return Horse(
                suit: suit,
                position: position(suit),
                moves: moves[suit] ?? 0,
                knocks: knocks[suit] ?? 0,
                cheers: cheers[suit] ?? 0,
                backers: backers
            )
        }
        let rows: [Row] = (1...DerbyRules.rowCount).map { (number: Int) -> Row in
            let shown = number <= turned && number <= track.count
            return Row(number: number, card: shown ? track[number - 1] : nil)
        }
        let order = standings
        let mine = seats.contains(seat) ? bets[seat] : nil
        let myLeft = seats.contains(seat) ? (left[seat] ?? 0) : 0
        let targets: [PartyChoice] = seats.contains(seat) ? seats.filter { $0 != seat }.map { PartyChoice(seat: $0, name: players[$0]) } : []
        let givers: [Giver] = left.keys.sorted().compactMap { (key: Int) -> Giver? in
            guard seats.contains(key) else { return nil }
            return Giver(seat: key, name: players[key], total: bets[key]?.strikes ?? 0, left: left[key] ?? 0)
        }
        let showSetback = setbackFlip && turned > 0 && turned <= track.count
        return View(
            phase: phase,
            race: race,
            step: step,
            seat: seat,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            betCount: bets.count,
            playerCount: players.count,
            horses: horses,
            rows: rows,
            finish: DerbyRules.finishLine,
            flips: flips,
            pileLeft: pile.count,
            lastCard: lastCard,
            lastSetback: showSetback ? track[turned - 1] : nil,
            leader: winner ?? uniqueLeader(),
            winner: winner,
            last: winner == nil ? nil : order.last,
            standings: order,
            call: call,
            myBet: mine,
            myLeft: myLeft,
            targets: targets,
            givers: givers,
            tally: tallies()
        )
    }

    /// A pretend player. The host seat (or the shared screen) also starts and runs the race.
    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .bet:
            guard view.seat >= 0, view.myBet == nil else { return nil }
            let suit = PlayingCard.Suit.allCases.randomElement() ?? .spades
            return .bet(suit: suit, strikes: Int.random(in: 1...DerbyRules.maxBet))
        case .gate:
            guard view.seat <= 0 else { return nil }
            return DerbyRules.Action.go(race: view.race)
        case .race:
            guard view.seat <= 0 else { return nil }
            if view.winner == nil {
                return DerbyRules.Action.flip(at: view.flips)
            }
            return DerbyRules.Action.settle(race: view.race)
        case .payout:
            guard view.seat >= 0, view.myLeft > 0, let target = view.targets.randomElement() else { return nil }
            return .give(to: target.seat)
        case .over:
            return nil
        }
    }
}

extension NightResult {
    /// Horse Race: whoever backed the winner against whoever took the most strikes.
    static func derby(_ view: DerbyRules.View) -> NightResult {
        let everyone = view.tally.sorted { $0.seat < $1.seat }
        var result = NightResult(game: "party.derby", players: everyone.map { $0.name })
        if let winner = view.winner {
            result.winners = view.horses.first(where: { $0.suit == winner })?.backers.map { $0.name } ?? []
        }
        let top = view.tally.map { $0.took }.max() ?? 0
        if top > 0 {
            result.losers = view.tally.filter { $0.took == top }.map { $0.name }
        }
        return result
    }
}

// MARK: Screen

/// Each horse's lane color.
private enum DerbyLook {
    static func color(_ suit: PlayingCard.Suit) -> Color {
        switch suit {
        case .spades: return Color(hex: "#3B82F6")
        case .hearts: return Color(hex: "#E11D48")
        case .diamonds: return Color(hex: "#F59E0B")
        case .clubs: return Color(hex: "#16A34A")
        }
    }

    static func ace(_ suit: PlayingCard.Suit) -> PlayingCard {
        PlayingCard(rank: 1, suit: suit)
    }
}

struct DerbyScreen: View {
    let view: DerbyRules.View
    let ctx: PartyContext
    @State private var pickSuit: PlayingCard.Suit?
    @State private var pickStrikes = 1
    /// The host can hold the race for a moment, and flip by hand while it's held.
    @State private var paused = false
    @State private var cheered = 0
    @Environment(\.partyOnTV) private var onTV

    private var accent: Color { PartyGame.derby.accent }
    private var accent2: Color { PartyGame.derby.accent2 }

    /// The shared screen: a TV, an iPad, or the passed phone between turns.
    private var onTable: Bool { ctx.seat < 0 }

    /// A real big screen: the track gets big.
    private var stage: Bool { onTV && onTable }

    /// This phone keeps the race going: the host's phone or the one phone, never the TV.
    private var drives: Bool { ctx.isHost && !onTV }

    /// The phone the room is watching makes the noise. Never the TV.
    private var loud: Bool { !onTV && (ctx.isHost || ctx.pass) }

    private var laneHeight: CGFloat {
        if stage { return 118 }
        return onTable ? 72 : 60
    }

    private func send(_ action: DerbyRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The host's "Don't wait" for this step.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    private var kicker: String {
        switch view.phase {
        case .bet: return L("derby.kicker.bet")
        case .gate: return L("derby.kicker.gate")
        case .race:
            if view.winner != nil { return L("derby.kicker.finish") }
            return view.flips == 0 ? L("derby.kicker.gate") : L("derby.kicker.race", ["n": String(view.flips)])
        case .payout: return L("derby.kicker.payout")
        case .over: return L("derby.kicker.over")
        }
    }

    /// Changes whenever the next card is due, or the race is held or let go.
    private var raceKey: String {
        String(view.race) + "-" + view.phase.rawValue + "-" + String(view.flips) + "-" + (paused ? "held" : "on") + "-" + (view.winner == nil ? "running" : "done")
    }

    var body: some View {
        PartyPage(game: .derby, kicker: kicker) {
            switch view.phase {
            case .bet: betStage
            case .gate: gateStage
            case .race: raceStage
            case .payout: payoutStage
            case .over: overStage
            }
        }
        .onChange(of: view.race) { _, _ in
            pickSuit = nil
            pickStrikes = 1
            paused = false
        }
        .onChange(of: view.flips) { old, new in
            guard new > old else { return }
            flipEffects()
        }
        .onChange(of: view.call) { _, new in
            guard loud, let new = new else { return }
            switch new.kind {
            case .lead, .pass, .comeback: PartyFX.sound("pop")
            case .stretch: PartyFX.sound("ding")
            default: break
            }
        }
        .onChange(of: view.winner) { old, new in
            guard old == nil, new != nil, !onTV else { return }
            if loud {
                PartyFX.play(.win)
            } else if let bet = view.myBet, bet.suit == new {
                PartyFX.cheer()
            }
        }
        .task(id: raceKey) {
            await runRace()
        }
    }

    /// A card turns: a flip sound on the phone everyone watches, a buzz for a setback,
    /// and a tap on your own phone when your horse moves.
    private func flipEffects() {
        guard !onTV else { return }
        if loud {
            if view.lastSetback != nil {
                PartyFX.sound("whoosh")
                PartyFX.warn()
            } else {
                PartyFX.sound("flip")
            }
        } else if let bet = view.myBet, view.lastCard?.suit == bet.suit {
            PartyFX.tap()
        }
    }

    /// The host's phone flips the next card after a beat. A setback gets a longer pause.
    private func runRace() async {
        guard drives, view.phase == .race, view.winner == nil, !paused else { return }
        let at = view.flips
        let wait: Double
        if AppModel.isUITest {
            wait = 0.3
        } else if at == 0 {
            wait = 2.0
        } else if view.lastSetback != nil {
            wait = 2.3
        } else {
            wait = 1.3
        }
        try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        guard !Task.isCancelled else { return }
        send(.flip(at: at))
    }

    // MARK: Betting

    @ViewBuilder
    private var betStage: some View {
        if ctx.seat >= 0 && view.myBet == nil {
            PartyHeadline(L("derby.bet.title"), detail: L("derby.bet.detail"))
            suitGrid
            PartySection(L("derby.bet.strikes"))
            strikesPicker
            PartyNote(L("derby.bet.note"))
            Button(lockTitle) {
                guard let suit = pickSuit else { return }
                PartyFX.play(.send)
                send(.bet(suit: suit, strikes: pickStrikes))
            }
            .buttonStyle(pickSuit == nil ? BigButtonStyle.off : BigButtonStyle.color(accent))
            .disabled(pickSuit == nil)
            .accessibilityIdentifier("derby-bet")
        } else if let bet = view.myBet {
            PartyHeadline(L("derby.bet.locked"), detail: betLine(bet))
            DerbyTrack(view: view, laneHeight: laneHeight)
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            PartyHeadline(L("derby.bet.table"), detail: L("derby.bet.table.detail", ["n": String(view.betCount), "of": String(view.playerCount)]))
            DerbyTrack(view: view, laneHeight: laneHeight)
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    private var lockTitle: String {
        guard let suit = pickSuit else { return L("derby.bet.pick") }
        return L(pickStrikes == 1 ? "derby.bet.lock.one" : "derby.bet.lock", ["suit": suit.title, "n": String(pickStrikes)])
    }

    private func betLine(_ bet: DerbyRules.Bet) -> String {
        L(bet.strikes == 1 ? "derby.bet.yours.one" : "derby.bet.yours", ["suit": bet.suit.title, "n": String(bet.strikes)])
    }

    private var suitGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(PlayingCard.Suit.allCases, id: \.self) { suit in
                let picked = pickSuit == suit
                Button {
                    PartyFX.play(.pick)
                    pickSuit = suit
                } label: {
                    VStack(spacing: 8) {
                        PlayingCardView(card: DerbyLook.ace(suit), width: 56, selected: picked)
                        Text(suit.title)
                            .font(Theme.rounded(17, .black))
                    }
                    .foregroundStyle(picked ? Theme.ink : Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .sticker(picked ? Theme.gold : DerbyLook.color(suit).opacity(0.55), radius: 20, depth: picked ? 2 : 4)
                    .offset(y: picked ? 2 : 0)
                    .padding(.bottom, 4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(suit.title)
                .accessibilityIdentifier("derby-suit-" + suit.rawValue)
            }
        }
    }

    private var strikesPicker: some View {
        HStack(spacing: 10) {
            ForEach(Array(1...DerbyRules.maxBet), id: \.self) { count in
                let picked = pickStrikes == count
                Button {
                    PartyFX.play(.pick)
                    pickStrikes = count
                } label: {
                    VStack(spacing: 0) {
                        Text(String(count))
                            .font(Theme.rounded(26, .black))
                        Text(L(count == 1 ? "derby.strike" : "derby.strikes"))
                            .font(Theme.rounded(12, .heavy))
                    }
                    .foregroundStyle(picked ? Theme.ink : Color.white)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .sticker(picked ? Theme.gold : Theme.surface2, radius: 16, depth: picked ? 1 : 4)
                    .offset(y: picked ? 3 : 0)
                    .padding(.bottom, 4)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("derby-strikes-\(count)")
            }
        }
    }

    // MARK: Gate

    @ViewBuilder
    private var gateStage: some View {
        PartyHeadline(L("derby.gate.title"), detail: L("derby.gate.detail"))
        DerbyTrack(view: view, laneHeight: laneHeight)
        PartySection(L("derby.odds"))
        ForEach(view.horses) { horse in
            horseRow(horse.suit, label: nil)
        }
        HostLine(text: gateLine, delay: 0.4)
        if let bet = view.myBet, ctx.seat >= 0 {
            PartyPill(text: betLine(bet), color: DerbyLook.color(bet.suit))
        }
        if ctx.isHost {
            Button(L("derby.go")) {
                PartyFX.sound("Start")
                send(.go(race: view.race))
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("derby-go")
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The Host names the favorite, the horse with the most backers.
    private var gateLine: String? {
        let most = view.horses.map { $0.backers.count }.max() ?? 0
        let favorites = view.horses.filter { $0.backers.count == most }
        let salt = "gate" + String(view.race) + view.horses.map { String($0.backers.count) }.joined()
        if most > 0, favorites.count == 1, let favorite = favorites.first {
            return HostSays("derby.gate", ["suit": favorite.suit.title], salt: salt)
        }
        return HostSays("derby.gate.open", [:], salt: salt)
    }

    /// One horse with its backers. `label` is its place at the end, like "1st".
    private func horseRow(_ suit: PlayingCard.Suit, label: String?, highlight: Color? = nil) -> some View {
        let horse = view.horses.first { $0.suit == suit }
        let backers = horse?.backers ?? []
        let names = backers.map { L("derby.backer", ["name": $0.name, "n": String($0.strikes)]) }
        let total = backers.map { $0.strikes }.reduce(0, +)
        let fill = highlight ?? Theme.surface2
        let dark = highlight == Theme.gold
        return HStack(spacing: 12) {
            if let label = label {
                Text(label)
                    .font(Theme.rounded(17, .black))
                    .frame(width: 40)
            }
            PlayingCardView(card: DerbyLook.ace(suit), width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(suit.title)
                    .font(Theme.rounded(17, .black))
                Text(names.isEmpty ? L("derby.noBackers") : names.joined(separator: ", "))
                    .font(Theme.rounded(12.5, .semibold))
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if total > 0 {
                Text(L("derby.onIt", ["n": String(total)]))
                    .font(Theme.rounded(14, .black))
                    .multilineTextAlignment(.trailing)
            }
        }
        .foregroundStyle(dark ? Theme.ink : Color.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .sticker(fill, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
    }

    // MARK: Race

    @ViewBuilder
    private var raceStage: some View {
        if let winner = view.winner {
            winnerHero(winner)
        }
        DerbyTrack(view: view, laneHeight: laneHeight)
        if view.winner == nil {
            dealerStrip
        }
        HostLine(text: callLine, delay: 0.1)
        if let bet = view.myBet, ctx.seat >= 0 {
            PartyPill(text: myRaceLine(bet), color: myRaceColor(bet))
            if view.winner == nil && !ctx.pass {
                cheerButton(bet)
            }
        }
        if view.winner == nil {
            if drives {
                HStack(spacing: 10) {
                    Button(paused ? L("derby.resume") : L("derby.hold")) {
                        PartyFX.tap()
                        paused.toggle()
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    .accessibilityIdentifier("derby-hold")
                    if paused {
                        Button(L("derby.flipOne")) {
                            send(.flip(at: view.flips))
                        }
                        .buttonStyle(BigButtonStyle(background: AnyShapeStyle(accent), compact: true))
                        .accessibilityIdentifier("derby-flip")
                    }
                }
            }
        } else if ctx.isHost {
            Button(L("derby.settle")) {
                PartyFX.sound("pop")
                send(.settle(race: view.race))
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("derby-settle")
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The card that just turned, and the track card it set off, if any.
    private var dealerStrip: some View {
        HStack(spacing: 14) {
            ZStack {
                PlayingCardView(card: view.lastCard, faceUp: view.lastCard != nil, width: onTable ? 84 : 60, back: accent, back2: accent2)
                    .id(view.flips)
                    .transition(AnyTransition.asymmetric(
                        insertion: AnyTransition.scale(scale: 0.4).combined(with: AnyTransition.opacity),
                        removal: AnyTransition.opacity
                    ))
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.6), value: view.flips)
            VStack(alignment: .leading, spacing: 4) {
                Text(dealerTitle)
                    .font(Theme.rounded(onTable ? 22 : 18, .black))
                    .fixedSize(horizontal: false, vertical: true)
                if let setback = view.lastSetback {
                    Text(L("derby.card.setback", ["suit": setback.suit.title]))
                        .font(Theme.rounded(14, .heavy))
                        .foregroundStyle(Theme.pink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(L("derby.cardsLeft", ["n": String(view.pileLeft)]))
                    .font(Theme.rounded(12, .heavy))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            if let setback = view.lastSetback {
                PlayingCardView(card: setback, width: onTable ? 56 : 42)
                    .rotationEffect(.degrees(8))
                    .partyPop(slam: true)
                    .id("setback" + String(view.flips))
            }
        }
        .foregroundStyle(.white)
        .padding(14)
        .sticker(Theme.surface, radius: 22, depth: 4)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("derby-dealer")
    }

    private var dealerTitle: String {
        guard let card = view.lastCard else { return L("derby.card.none") }
        return L("derby.card.move", ["card": card.rankLabel + card.suit.symbol, "suit": card.suit.title])
    }

    /// The Host calls the big moments: the start, a new leader, a comeback, a setback,
    /// the home stretch and the finish.
    private var callLine: String? {
        guard let call = view.call else { return nil }
        let suit = call.suit?.title ?? ""
        let other = call.other?.title ?? ""
        let key: String
        switch call.kind {
        case .off: key = "derby.off"
        case .lead: key = "derby.lead"
        case .pass: key = other.isEmpty ? "derby.lead" : "derby.pass"
        case .comeback: key = "derby.comeback"
        case .setback: key = "derby.setback"
        case .stretch: key = "derby.stretch"
        case .finish: key = "derby.finish"
        case .photo: key = other.isEmpty ? "derby.finish" : "derby.photo"
        }
        return HostSays(key, ["suit": suit, "other": other], salt: String(view.race) + "-" + String(call.flip))
    }

    private func place(of suit: PlayingCard.Suit) -> Int {
        (view.standings.firstIndex(of: suit) ?? 0) + 1
    }

    private func placeName(_ place: Int) -> String {
        L("derby.place." + String(min(4, max(1, place))))
    }

    private func myRaceLine(_ bet: DerbyRules.Bet) -> String {
        let values = ["suit": bet.suit.title, "n": String(bet.strikes), "place": placeName(place(of: bet.suit))]
        if let winner = view.winner {
            if bet.suit == winner { return L("derby.mine.won", values) }
            if bet.suit == view.last { return L("derby.mine.last", values) }
            return L("derby.mine.safe", values)
        }
        return L("derby.mine.running", values)
    }

    private func myRaceColor(_ bet: DerbyRules.Bet) -> Color {
        if let winner = view.winner {
            if bet.suit == winner { return accent }
            if bet.suit == view.last { return Theme.danger }
            return Theme.surface2
        }
        return DerbyLook.color(bet.suit)
    }

    private func cheerButton(_ bet: DerbyRules.Bet) -> some View {
        Button {
            PartyFX.tap()
            cheered += 1
            send(.cheer)
        } label: {
            Label(L("derby.cheer", ["suit": bet.suit.title]), glyph: "flame")
        }
        .buttonStyle(BigButtonStyle.color(DerbyLook.color(bet.suit)))
        .phaseAnimator([1.0, 1.06, 1.0], trigger: cheered) { content, scale in
            content.scaleEffect(scale)
        } animation: { _ in
            .easeOut(duration: 0.1)
        }
        .accessibilityIdentifier("derby-cheer")
    }

    /// The winner at the finish line: the ace, slammed in, with confetti.
    private func winnerHero(_ suit: PlayingCard.Suit) -> some View {
        VStack(spacing: 10) {
            PlayingCardView(card: DerbyLook.ace(suit), width: stage ? 120 : 84)
                .rotationEffect(.degrees(-6))
                .partyPop(slam: true)
            Text(L("derby.won", ["suit": suit.title]))
                .font(Theme.rounded(stage ? 44 : 32, .black))
                .foregroundStyle(.white)
                .hardShadow(3)
                .multilineTextAlignment(.center)
                .partyPop(delay: 0.2, slam: true)
                .accessibilityIdentifier("derby-winner")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.vertical, 6)
        .overlay(alignment: .top) {
            ConfettiBurst(colors: [accent, accent2, Theme.gold, DerbyLook.color(suit), .white])
                .frame(height: 520)
                .offset(y: -60)
                .allowsHitTesting(false)
        }
    }

    // MARK: Payout

    @ViewBuilder
    private var payoutStage: some View {
        if let winner = view.winner {
            horseRow(winner, label: placeName(1), highlight: Theme.gold)
        }
        if ctx.seat >= 0 && view.myLeft > 0 {
            PartyHeadline(
                L(view.myLeft == 1 ? "derby.give.title.one" : "derby.give.title", ["n": String(view.myLeft)]),
                detail: L("derby.give.detail")
            )
            giveGrid
        } else {
            PartyHeadline(L("derby.payout.title"), detail: L("derby.payout.detail"))
            ForEach(view.givers) { giver in
                PartyRow(
                    title: giver.name,
                    detail: L("derby.payout.giving", ["n": String(giver.total)]),
                    value: giver.left > 0 ? L("derby.payout.left", ["n": String(giver.left)]) : "",
                    highlight: giver.left == 0
                )
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
        PartySection(L("derby.taken"))
        tallyList
    }

    private func tookBy(_ seat: Int) -> Int {
        view.tally.first { $0.seat == seat }?.took ?? 0
    }

    private var giveGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
            ForEach(view.targets) { target in
                let took = tookBy(target.seat)
                Button {
                    PartyFX.play(.strike)
                    send(.give(to: target.seat))
                } label: {
                    HStack(spacing: 6) {
                        Text(target.name)
                            .font(Theme.rounded(17, .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if took > 0 {
                            Text("x" + String(took))
                                .font(Theme.rounded(13, .black))
                                .foregroundStyle(Theme.ink)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.gold))
                                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 1.5))
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .sticker(Theme.surface2, radius: 16, depth: 4)
                    .padding(.bottom, 4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("derby.give.a11y", ["name": target.name]))
                .accessibilityIdentifier("derby-give-\(target.seat)")
            }
        }
    }

    private var topTook: Int {
        view.tally.map { $0.took }.max() ?? 0
    }

    @ViewBuilder
    private var tallyList: some View {
        let rows = view.tally.filter { $0.took > 0 || $0.gave > 0 }
        if rows.isEmpty {
            PartyNote(L("derby.taken.none"))
        }
        ForEach(rows) { row in
            PartyRow(
                title: row.name,
                detail: tallyDetail(row),
                value: row.took > 0 ? L(row.took == 1 ? "derby.took.one" : "derby.took", ["n": String(row.took)]) : "",
                highlight: row.took > 0 && row.took == topTook
            )
        }
    }

    private func tallyDetail(_ row: DerbyRules.Tally) -> String {
        var parts: [String] = []
        if row.lost > 0 {
            parts.append(L("derby.why.lost", ["n": String(row.lost)]))
        }
        if !row.from.isEmpty {
            parts.append(L("derby.why.from", ["names": row.from.joined(separator: ", ")]))
        }
        if row.gave > 0 {
            parts.append(L("derby.why.gave", ["n": String(row.gave)]))
        }
        return parts.joined(separator: ". ")
    }

    // MARK: Over

    /// Whoever took the most strikes, tied names joined. Nil when nobody took any.
    private var losers: String? {
        let top = topTook
        guard top > 0 else { return nil }
        return view.tally.filter { $0.took == top }.map { $0.name }.joined(separator: " & ")
    }

    @ViewBuilder
    private var overStage: some View {
        if let winner = view.winner {
            winnerHero(winner)
        }
        HostLine(text: resultLine, delay: 0.7)
        PartySection(L("derby.standings"))
        ForEach(Array(view.standings.enumerated()), id: \.element) { item in
            horseRow(item.element, label: placeName(item.offset + 1), highlight: rowColor(item.offset))
        }
        HostLine(text: takesLine, delay: 1.1)
        PartySection(L("derby.taken"))
        tallyList
        if let losers = losers {
            PunishmentCard(
                loser: losers,
                stakes: ctx.stakes,
                game: PartyGame.derby.title,
                canRecord: !onTV,
                shared: ctx.forfeit,
                draw: ctx.setForfeit,
                drawer: ctx.hostName
            )
            .partyPop(delay: 0.9)
        }
        if !onTV {
            NightAwardsButton(result: NightResult.derby(view))
        }
        if ctx.isHost {
            PartyAgainButtons(ctx: ctx, accent: accent, again: PartyCoder.encode(DerbyRules.Action.again))
        } else if !ctx.pass && !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    private func rowColor(_ index: Int) -> Color? {
        if index == 0 { return Theme.gold }
        if index == view.standings.count - 1 { return Theme.danger }
        return nil
    }

    private func backers(of suit: PlayingCard.Suit?) -> [String] {
        guard let suit = suit else { return [] }
        return view.horses.first { $0.suit == suit }?.backers.map { $0.name } ?? []
    }

    /// The Host on who collects.
    private var resultLine: String? {
        guard let winner = view.winner else { return nil }
        let names = backers(of: winner)
        let salt = "result" + String(view.race) + winner.rawValue
        if names.isEmpty {
            return HostSays("derby.nobody", ["suit": winner.title], salt: salt)
        }
        return HostSays("derby.payday", ["names": PartyNames.list(names), "suit": winner.title], salt: salt)
    }

    /// The Host on who pays for backing the last horse.
    private var takesLine: String? {
        guard let last = view.last else { return nil }
        let names = backers(of: last)
        guard !names.isEmpty else { return nil }
        return HostSays("derby.takes", ["names": PartyNames.list(names), "suit": last.title], salt: "takes" + String(view.race) + last.rawValue)
    }
}

// MARK: Track

/// The race: the row of track cards on top, then a lane for each ace, start on the left,
/// a checkered finish on the right. Horses gallop along with a hop each step and shake
/// when a track card sends them back.
private struct DerbyTrack: View {
    let view: DerbyRules.View
    let laneHeight: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var columns: Int { view.finish + 1 }
    private var stripHeight: CGFloat { laneHeight * 0.85 }

    var body: some View {
        VStack(spacing: 6) {
            rowStrip
            ForEach(view.horses) { horse in
                lane(horse)
            }
        }
        .padding(.bottom, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
        .accessibilityIdentifier("derby-track")
    }

    private var summary: String {
        view.standings.map { suit -> String in
            let position = view.horses.first { $0.suit == suit }?.position ?? 0
            return L("derby.a11y.horse", ["suit": suit.title, "n": String(position)])
        }.joined(separator: ", ")
    }

    private var rowStrip: some View {
        let total = columns
        let height = stripHeight
        let big = laneHeight > 90
        return GeometryReader { box in
            let col = box.size.width / CGFloat(max(1, total))
            let card = max(10, min(col * 0.8, (height - 8) / 1.4))
            HStack(spacing: 0) {
                Text(L("derby.track.start"))
                    .font(Theme.rounded(big ? 15 : 9, .black))
                    .foregroundStyle(Theme.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: col)
                ForEach(view.rows) { row in
                    ZStack {
                        if let face = row.card {
                            PlayingCardView(card: face, width: card)
                                .transition(AnyTransition.scale(scale: 0.3).combined(with: AnyTransition.opacity))
                        } else {
                            PlayingCardView(card: nil, faceUp: false, width: card, back: PartyGame.derby.accent, back2: PartyGame.derby.accent2)
                        }
                    }
                    .frame(width: col, height: height)
                }
                StickerIcon(name: "IconSmall-trophy", size: max(10, min(col * 0.8, height * 0.6)))
                    .frame(width: col)
            }
            .frame(width: box.size.width, height: height)
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: view.rows)
        }
        .frame(height: height)
    }

    private func lane(_ horse: DerbyRules.Horse) -> some View {
        let leads = view.leader == horse.suit
        let color = DerbyLook.color(horse.suit)
        let finish = view.finish
        let total = columns
        let height = laneHeight
        let big = laneHeight > 90
        let spring: Animation = reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.62)
        let names = horse.backers.map { $0.name }.joined(separator: ", ")
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return GeometryReader { box in
            let col = box.size.width / CGFloat(max(1, total))
            let card = max(10, min(col * 0.86, (height - 14) / 1.4))
            ZStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    shape.fill(color.opacity(0.3))
                    ForEach(Array(1..<max(2, total)), id: \.self) { index in
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 1.5)
                            .offset(x: col * CGFloat(index))
                    }
                    DerbyChecker()
                        .frame(width: col)
                        .offset(x: col * CGFloat(finish))
                }
                .clipShape(shape)
                if !names.isEmpty {
                    Text(names)
                        .font(Theme.rounded(big ? 16 : 10.5, .heavy))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .lineLimit(1)
                        .frame(width: max(0, col * CGFloat(finish - 2)), alignment: .trailing)
                        .offset(x: col * 1.5)
                }
                if horse.cheers > 0 {
                    HStack(spacing: 2) {
                        Glyph("flame", size: big ? 16 : 11)
                        Text(String(horse.cheers))
                            .font(Theme.rounded(big ? 15 : 10, .black))
                            .monospacedDigit()
                    }
                    .foregroundStyle(Theme.gold)
                    .phaseAnimator([1.0, 1.3, 1.0], trigger: horse.cheers) { content, scale in
                        content.scaleEffect(scale)
                    } animation: { _ in
                        .easeOut(duration: 0.12)
                    }
                    .frame(width: col * CGFloat(finish), alignment: .trailing)
                    .offset(y: -height * 0.32)
                }
                DerbyHorseCard(horse: horse, width: card, leads: leads)
                    .offset(x: col * CGFloat(min(horse.position, finish)) + (col - card) / 2, y: -2)
                    .animation(spring, value: horse.position)
            }
            .frame(width: box.size.width, height: box.size.height, alignment: .leading)
        }
        .frame(height: height)
        .overlay(shape.strokeBorder(leads ? Theme.gold : Theme.ink, lineWidth: leads ? 3 : 2))
    }
}

/// One ace on the track.
private struct DerbyHorseCard: View {
    let horse: DerbyRules.Horse
    let width: CGFloat
    let leads: Bool

    var body: some View {
        PlayingCardView(card: DerbyLook.ace(horse.suit), width: width)
            .overlay(alignment: .topTrailing) {
                if leads {
                    StickerIcon(name: "IconSmall-crown", size: max(14, width * 0.55))
                        .offset(x: width * 0.25, y: -width * 0.3)
                        .transition(AnyTransition.scale.combined(with: AnyTransition.opacity))
                }
            }
            .phaseAnimator([0.0, 1.0, 0.0], trigger: horse.moves) { content, hop in
                content
                    .offset(y: CGFloat(-hop) * width * 0.3)
                    .rotationEffect(.degrees(hop * 10))
            } animation: { _ in
                .easeOut(duration: 0.16)
            }
            .phaseAnimator([0.0, -1.0, 1.0, 0.0], trigger: horse.knocks) { content, shake in
                content.rotationEffect(.degrees(shake * 16))
            } animation: { _ in
                .easeInOut(duration: 0.09)
            }
    }
}

/// The checkered finish line.
private struct DerbyChecker: View {
    var body: some View {
        Canvas { context, size in
            let cell = max(4, size.width / 4)
            var y: CGFloat = 0
            var row = 0
            while y < size.height {
                var x: CGFloat = row % 2 == 0 ? 0 : cell
                while x < size.width {
                    context.fill(Path(CGRect(x: x, y: y, width: cell, height: cell)), with: .color(Color.white.opacity(0.85)))
                    x += cell * 2
                }
                y += cell
                row += 1
            }
        }
        .background(Theme.ink.opacity(0.7))
        .allowsHitTesting(false)
    }
}
