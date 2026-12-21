import SwiftUI

// Cheat: the whole deck is dealt out, and every hand stays private on its own phone.
// On your turn you put one to four cards face down and say they are the next rank in line:
// Aces, then Twos, then Threes, all the way to Kings and round again. Anyone can call Cheat.
// A caught liar picks up the whole pile and takes a dare. A wrong call hands the pile to the
// caller instead. Empty your hand first to win; whoever holds the most cards at the end takes
// the stakes. Seven or more players play with two decks shuffled together.
// On one phone passed around, each player sees their hand behind the curtain, and the phone
// in the middle asks the table whether anyone calls Cheat.
// While a play is on, the other phones can quietly bet Truth or Lie. It pays only if someone calls.

/// Dares for a busted liar, from Content/<language>/party/cheat.json.
struct CheatFile: Codable {
    let dares: [String]
    /// Grown-up dares, mixed in on a wild night.
    var wild: [String]? = nil
}

final class CheatRules: PartyRules {
    enum Phase: String, Codable {
        /// The player on turn picks their cards.
        case turn
        /// The cards are down. Anyone may call Cheat until the window closes.
        case call
        /// Someone called: the cards are turned over.
        case reveal
        case over
    }

    /// One card with its place in the deck, so two decks can hold the same card twice.
    struct Card: Codable, Equatable, Identifiable {
        let id: Int
        let card: PlayingCard
    }

    /// A player at the table, as everyone sees them.
    struct Seat: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        var cards: Int
        var away: Bool
        var id: Int { seat }
    }

    /// The last cards put down, and what their player said they were.
    struct Play: Codable, Equatable {
        let seat: Int
        let name: String
        let count: Int
        let rank: Int
        let turn: Int
    }

    /// What happened when someone called Cheat.
    struct Reveal: Codable, Equatable {
        let player: String
        let playerSeat: Int
        let caller: String
        let callerSeat: Int
        /// The cards that were played, face up now.
        let cards: [Card]
        /// The rank that was claimed.
        let rank: Int
        let lied: Bool
        /// Who picked up the pile, and how many cards were in it.
        let taker: String
        let takerSeat: Int
        let pile: Int
        /// The dare for a busted liar. Empty after a true claim.
        let dare: String
        let turn: Int
    }

    /// One line of the final table.
    struct Standing: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let cards: Int
        let won: Bool
        /// Holding the most cards: takes the stakes.
        let lost: Bool
        /// Times caught lying.
        let caught: Int
        /// Lies nobody called.
        let bluffs: Int
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var seats: [Seat]
        /// The seat on turn, or whose cards were just played.
        var current: Int
        var currentName: String
        /// The rank to claim this turn.
        var rank: Int
        var pile: Int
        /// Counts every turn. Actions sent for an earlier turn are ignored.
        var turn: Int
        /// The turn of this game, from one. Play again starts it over.
        var number: Int?
        var maxTurns: Int
        var decks: Int
        var lastPlay: Play?
        /// The most recent call, kept until the next cards go down.
        var reveal: Reveal?
        /// Seconds to call Cheat. Zero on one phone.
        var timeLimit: Int
        var onePhone: Bool
        var waitingFor: [String]
        /// One phone: who may call Cheat on the cards just played.
        var callers: [PartyChoice]
        /// At the end: everyone, fewest cards first.
        var standings: [Standing]
        /// Someone emptied their hand. Nil when the game ended on card counts.
        var winner: String?
        var endedEarly: Bool
        var games: Int
        // This seat only.
        var seat: Int
        var hand: [Card]
        var myTurn: Bool
        var canCall: Bool
        var passed: Bool
        // Side bets. All optional, so a phone on an older version still reads the view.
        /// This seat may bet on whether this turn's play is a lie.
        var canBet: Bool?
        /// This seat's bet: true for a lie. Nil for no bet.
        var myBet: Bool?
        /// How many phones have a bet in. Never which way.
        var betCount: Int?
        /// How this seat's bet on the turned-over cards went. Nil for no bet.
        var betRight: Bool?
        /// Everyone who read the turned-over cards right.
        var readRight: [String]?
        /// Whoever has the most right reads this game, and how many.
        var bestReaders: [String]?
        var bestReads: Int?
    }

    enum Action: Codable, Equatable {
        /// The player on turn puts these cards down, by deck place.
        case play([Int], turn: Int)
        /// From a player's own phone.
        case call(turn: Int)
        /// One phone: the table says who called.
        case callFor(Int, turn: Int)
        /// A phone lets the cards go.
        case pass(turn: Int)
        /// One phone: nobody calls.
        case noCall(turn: Int)
        /// Host: the window to call ran out.
        case timeUp(turn: Int)
        /// Host: on from a reveal.
        case next(turn: Int)
        case skipWaiting
        case again
        /// Anyone but the player on turn bets on this turn's play.
        case bet(lie: Bool, turn: Int)
    }

    /// The most cards in one play.
    static let maxPlay = 4
    /// Seconds to call Cheat when everyone has their own phone.
    static let callSeconds = 10
    /// The game ends on card counts after this many turns, so it always finishes.
    static let maxTurns = 150
    /// From this many players, two decks are shuffled together.
    static let twoDecksFrom = 7

    /// Dares for when the content file is missing.
    static let fallbackDares = [
        "{name} does their best runway walk across the room.",
        "{name} talks in a robot voice until their next turn.",
        "{name} lets the group pick a new nickname for them for the rest of the game.",
        "{name} does ten jumping jacks while everyone counts.",
        "{name} sings the next thing they say.",
        "{name} gives a dramatic apology speech to the pile.",
    ]

    var game: PartyGame { .cheat }
    let players: [String]
    let onePhone: Bool
    private let dares: [String]
    private var dareIndex = 0
    /// Every card in play. Hands and the pile hold places in this list.
    private(set) var deck: [PlayingCard] = []
    private(set) var hands: [[Int]]
    private(set) var pile: [Int] = []
    private(set) var phase = Phase.turn
    private(set) var current = 0
    private(set) var rank = 1
    private(set) var turn = 1
    /// The turn this game was dealt on. `turn` never goes back, so a new game counts from here.
    private var firstTurn = 1
    private(set) var lastPlay: Play?
    /// The cards in the last play, by deck place.
    private(set) var lastCards: [Int] = []
    private(set) var reveal: Reveal?
    private var passes: Set<Int> = []
    private var away: Set<Int> = []
    private(set) var winner: Int?
    private var endedEarly = false
    private var caught: [Int]
    private var bluffs: [Int]
    private var gamesPlayed = 0
    /// Side bets on this turn's play, by seat: true for a lie. The game never waits on these.
    private(set) var bets: [Int: Bool] = [:]
    /// How each bet on the last turned-over cards went, by seat.
    private var betResults: [Int: Bool] = [:]
    /// Plays read right this game, by seat.
    private(set) var reads: [Int]

    init?(players: [String], content: ContentStore, settings: PartySettings) {
        guard players.count >= PartyGame.cheat.minPlayers, players.count <= PartyGame.cheat.maxPlayers else { return nil }
        self.players = players
        self.onePhone = settings.onePhone
        let file = content.partyFile("cheat", as: CheatFile.self)
        let mixed = WildMix.mix(file?.dares ?? [], file?.wild, share: settings.wild)
        self.dares = (mixed.isEmpty ? CheatRules.fallbackDares : mixed).shuffled()
        self.hands = Array(repeating: [], count: players.count)
        self.caught = Array(repeating: 0, count: players.count)
        self.bluffs = Array(repeating: 0, count: players.count)
        self.reads = Array(repeating: 0, count: players.count)
        deal()
    }

    private var seats: Range<Int> { 0..<players.count }

    var decks: Int {
        players.count >= CheatRules.twoDecksFrom ? 2 : 1
    }

    /// Shuffles the deck (or two) and deals all of it out. The first game starts with the host.
    private func deal() {
        deck = (0..<decks).flatMap { _ in PlayingCard.fullDeck }
        let order = Array(deck.indices).shuffled()
        let start = gamesPlayed % players.count
        hands = Array(repeating: [], count: players.count)
        for (position, place) in order.enumerated() {
            // The deal starts on the player after the starter, so the starter never holds the most.
            hands[(start + 1 + position) % players.count].append(place)
        }
        pile = []
        lastCards = []
        lastPlay = nil
        reveal = nil
        passes = []
        winner = nil
        endedEarly = false
        rank = 1
        turn += 1
        firstTurn = turn
        caught = Array(repeating: 0, count: players.count)
        bluffs = Array(repeating: 0, count: players.count)
        bets = [:]
        betResults = [:]
        reads = Array(repeating: 0, count: players.count)
        current = away.contains(start) ? nextSeat(after: start) : start
        phase = .turn
    }

    /// The next player round the table who is still here.
    private func nextSeat(after seat: Int) -> Int {
        let count = players.count
        for step in 1...count {
            let candidate = (seat + step) % count
            if !away.contains(candidate) {
                return candidate
            }
        }
        return (seat + 1) % count
    }

    /// A rank's name for many cards, like "Sevens".
    static func rankName(_ rank: Int) -> String {
        L("cheat.rank.\(rank)")
    }

    /// What a play claims, like "3 Sevens" or "1 Seven".
    static func claim(count: Int, rank: Int) -> String {
        if count == 1 {
            return L("cheat.claim.one", ["rank": L("cheat.rank.\(rank).one")])
        }
        return L("cheat.claim", ["n": String(count), "rank": rankName(rank)])
    }

    /// Lowest rank first, so a hand reads Ace to King.
    static func sorted(_ cards: [Card]) -> [Card] {
        cards.sorted { first, second in
            first.card.rank != second.card.rank ? first.card.rank < second.card.rank : first.id < second.id
        }
    }

    private func canCall(_ seat: Int) -> Bool {
        guard phase == .call, seats.contains(seat), !away.contains(seat), let play = lastPlay else { return false }
        return seat != play.seat
    }

    /// Everyone but the player on turn may bet, on their own phone, until the cards turn over or stand.
    private func canBet(_ seat: Int) -> Bool {
        guard !onePhone, seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .turn: return seat != current
        case .call: return seat != lastPlay?.seat
        case .reveal, .over: return false
        }
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .turn: return seat == current
        case .call: return !onePhone && canCall(seat) && !passes.contains(seat)
        case .reveal, .over: return false
        }
    }

    /// On one phone: what the phone is being handed over for.
    func stepTitle(for seat: Int) -> String {
        guard phase == .turn, seat == current else { return "" }
        return L("cheat.step.turn", ["rank": CheatRules.rankName(rank)])
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        guard seats.contains(seat) else { return }
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        guard isAway else { return }
        switch phase {
        case .turn:
            // Nobody waits on a player who left: their turn passes on.
            if seat == current {
                skipTurn()
            }
        case .call:
            closeIfEveryonePassed()
        case .reveal, .over:
            break
        }
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .play(ids, at):
            guard phase == .turn, at == turn, seats.contains(seat), seat == current else { return }
            guard !ids.isEmpty, ids.count <= CheatRules.maxPlay, Set(ids).count == ids.count,
                  ids.allSatisfy({ hands[seat].contains($0) }) else { return }
            play(ids, from: seat)
        case let .call(at):
            guard at == turn, canCall(seat) else { return }
            callCheat(by: seat)
        case let .callFor(caller, at):
            guard host, onePhone, at == turn, canCall(caller) else { return }
            callCheat(by: caller)
        case let .pass(at):
            guard at == turn, canCall(seat), !passes.contains(seat) else { return }
            passes.insert(seat)
            closeIfEveryonePassed()
        case let .noCall(at):
            guard host, at == turn, phase == .call else { return }
            letItStand()
        case let .timeUp(at):
            guard host, at == turn, phase == .call else { return }
            letItStand()
        case let .next(at):
            guard host, at == turn, phase == .reveal else { return }
            afterReveal()
        case .skipWaiting:
            guard host else { return }
            switch phase {
            case .turn: skipTurn()
            case .call: letItStand()
            case .reveal, .over: break
            }
        case .again:
            guard host, phase == .over else { return }
            gamesPlayed += 1
            deal()
        case let .bet(lie, at):
            guard at == turn, canBet(seat) else { return }
            bets[seat] = lie
        }
    }

    /// The cards go face down on the pile, and the window to call Cheat opens.
    private func play(_ ids: [Int], from seat: Int) {
        hands[seat].removeAll { ids.contains($0) }
        pile.append(contentsOf: ids)
        lastCards = ids
        lastPlay = Play(seat: seat, name: players[seat], count: ids.count, rank: rank, turn: turn)
        reveal = nil
        betResults = [:]
        passes = []
        phase = .call
        closeIfEveryonePassed()
    }

    /// True when any card in the last play is not the rank its player claimed.
    var lastWasLie: Bool {
        guard let play = lastPlay else { return false }
        return lastCards.contains { deck[$0].rank != play.rank }
    }

    /// Everyone on their own phone let the cards go: no need to wait out the clock.
    private func closeIfEveryonePassed() {
        guard phase == .call, !onePhone else { return }
        if seats.filter({ canCall($0) }).allSatisfy({ passes.contains($0) }) {
            letItStand()
        }
    }

    /// The first call counts. The cards turn over and someone picks up the pile.
    private func callCheat(by caller: Int) {
        guard phase == .call, let play = lastPlay, seats.contains(caller) else { return }
        let lied = lastWasLie
        let taker = lied ? play.seat : caller
        let size = pile.count
        hands[taker].append(contentsOf: pile)
        pile = []
        if lied {
            caught[play.seat] += 1
        }
        settleBets(lied: lied)
        reveal = Reveal(
            player: play.name,
            playerSeat: play.seat,
            caller: players[caller],
            callerSeat: caller,
            cards: lastCards.map { Card(id: $0, card: deck[$0]) },
            rank: play.rank,
            lied: lied,
            taker: players[taker],
            takerSeat: taker,
            pile: size,
            dare: lied ? nextDare(for: play.seat) : "",
            turn: turn
        )
        phase = .reveal
    }

    /// The cards are face up, so the bets close and the right ones score.
    private func settleBets(lied: Bool) {
        betResults = bets.mapValues { $0 == lied }
        for (seat, right) in betResults where right && reads.indices.contains(seat) {
            reads[seat] += 1
        }
        bets = [:]
    }

    private func nextDare(for seat: Int) -> String {
        guard !dares.isEmpty else { return "" }
        let text = dares[dareIndex % dares.count]
        dareIndex += 1
        return text.replacingOccurrences(of: "{name}", with: players[seat])
    }

    /// Nobody called: the cards stay on the pile, true or not.
    private func letItStand() {
        guard phase == .call, let play = lastPlay else { return }
        if lastWasLie {
            bluffs[play.seat] += 1
        }
        if hands[play.seat].isEmpty {
            finish(winner: play.seat)
            return
        }
        advance(from: play.seat)
    }

    private func afterReveal() {
        guard let play = lastPlay else { return }
        // A true last play that was called still wins: the caller took the pile.
        if hands[play.seat].isEmpty {
            finish(winner: play.seat)
            return
        }
        advance(from: play.seat)
    }

    /// The next player is up with the next rank.
    private func advance(from seat: Int) {
        rank = rank % 13 + 1
        turn += 1
        passes = []
        // Bets on a play nobody checked expire: paying them would give the secret away.
        bets = [:]
        if turn - firstTurn >= CheatRules.maxTurns {
            finishOnCounts()
            return
        }
        current = nextSeat(after: seat)
        phase = .turn
    }

    /// The player on turn isn't playing: the next one gets the same rank.
    private func skipTurn() {
        guard phase == .turn else { return }
        turn += 1
        bets = [:]
        if turn - firstTurn >= CheatRules.maxTurns {
            finishOnCounts()
            return
        }
        current = nextSeat(after: current)
    }

    private func finish(winner seat: Int) {
        winner = seat
        endedEarly = false
        passes = []
        bets = [:]
        phase = .over
    }

    /// Ends on card counts: fewest cards wins, the most cards takes the stakes.
    private func finishOnCounts() {
        winner = seats.first { hands[$0].isEmpty }
        endedEarly = true
        passes = []
        bets = [:]
        phase = .over
    }

    /// The host can end the game whenever it's under way.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A pile still in the middle stays there, and everyone is
    /// ranked by the cards in their hand.
    func finishNow() {
        guard canFinish else { return }
        // A new turn number, so a late call or clock for the turn that was running is ignored.
        turn += 1
        finishOnCounts()
    }

    var standings: [Standing] {
        let counts = seats.map { hands[$0].count }
        // Someone who left the table can't lose it: the forfeit goes to whoever is still here.
        let here = seats.filter { !away.contains($0) }
        let judged = here.isEmpty ? Array(seats) : here
        let low = judged.map { counts[$0] }.min() ?? 0
        let high = judged.map { counts[$0] }.max() ?? 0
        return seats.map { (seat: Int) -> Standing in
            let won: Bool
            if let winner = winner {
                won = winner == seat
            } else {
                won = judged.contains(seat) && counts[seat] == low
            }
            return Standing(
                seat: seat,
                name: players[seat],
                cards: counts[seat],
                won: won,
                lost: high > low && judged.contains(seat) && counts[seat] == high,
                caught: caught[seat],
                bluffs: bluffs[seat]
            )
        }
        .sorted { $0.cards != $1.cards ? $0.cards < $1.cards : $0.seat < $1.seat }
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let player = seats.contains(seat)
        let mine: [Card] = player ? CheatRules.sorted(hands[seat].map { Card(id: $0, card: deck[$0]) }) : []
        let shownSeat: Int
        if phase == .call || phase == .reveal, let play = lastPlay {
            shownSeat = play.seat
        } else {
            shownSeat = current
        }
        var callers: [PartyChoice] = []
        if phase == .call && onePhone {
            callers = seats.filter({ canCall($0) }).map({ PartyChoice(seat: $0, name: players[$0]) })
        }
        let bestReads = reads.max() ?? 0
        let bestReaders: [String] = bestReads > 0 ? seats.filter { reads[$0] == bestReads }.map { players[$0] } : []
        let readRight: [String] = seats.filter { betResults[$0] == true }.map { players[$0] }
        return View(
            phase: phase,
            seats: seats.map { Seat(seat: $0, name: players[$0], cards: hands[$0].count, away: away.contains($0)) },
            current: shownSeat,
            currentName: players.indices.contains(shownSeat) ? players[shownSeat] : "",
            rank: rank,
            pile: pile.count,
            turn: turn,
            number: turn - firstTurn + 1,
            maxTurns: CheatRules.maxTurns,
            decks: decks,
            lastPlay: lastPlay,
            reveal: reveal,
            timeLimit: phase == .call && !onePhone ? PartyTimer.always(CheatRules.callSeconds) : 0,
            onePhone: onePhone,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            callers: callers,
            standings: phase == .over ? standings : [],
            winner: phase == .over ? winner.map { players[$0] } : nil,
            endedEarly: endedEarly,
            games: gamesPlayed,
            seat: seat,
            hand: mine,
            myTurn: player && phase == .turn && seat == current,
            canCall: !onePhone && canCall(seat),
            passed: passes.contains(seat),
            canBet: canBet(seat),
            myBet: bets[seat],
            betCount: bets.count,
            betRight: betResults[seat],
            readRight: readRight,
            bestReaders: bestReaders,
            bestReads: bestReads
        )
    }

    /// How many turns until a player would need this rank again: bigger means a safer card to bluff with.
    private static func later(_ rank: Int, after want: Int) -> Int {
        (rank - want + 13) % 13
    }

    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .turn:
            guard view.myTurn, !view.hand.isEmpty else { return nil }
            let matching = view.hand.filter { $0.card.rank == view.rank }
            if !matching.isEmpty {
                var chosen = Array(matching.prefix(maxPlay))
                // Now and then a bot slips one extra card in with the truth.
                if chosen.count < maxPlay, Int.random(in: 0..<5) == 0,
                   let extra = view.hand.first(where: { $0.card.rank != view.rank }) {
                    chosen.append(extra)
                }
                return .play(chosen.map { $0.id }, turn: view.turn)
            }
            // Nothing true to play: bluff with the cards needed last.
            let count = min(view.hand.count, Int.random(in: 0..<3) == 0 ? 2 : 1)
            let spare = view.hand.sorted { later($0.card.rank, after: view.rank) > later($1.card.rank, after: view.rank) }
            return .play(Array(spare.prefix(count)).map { $0.id }, turn: view.turn)
        case .call:
            if view.seat < 0 {
                // The phone in the middle: now and then somebody at the table calls.
                guard view.onePhone, !view.callers.isEmpty else { return nil }
                if Int.random(in: 0..<4) == 0, let caller = view.callers.randomElement() {
                    return .callFor(caller.seat, turn: view.turn)
                }
                return .noCall(turn: view.turn)
            }
            guard view.canCall, !view.passed, let play = view.lastPlay else { return nil }
            let held = view.hand.filter { $0.card.rank == play.rank }.count
            // More of a rank than the deck holds is a sure lie.
            let impossible = held + play.count > view.decks * 4
            let left = view.seats.first(where: { $0.seat == play.seat })?.cards ?? 1
            let desperate = left == 0 && Int.random(in: 0..<2) == 0
            if impossible || desperate || Int.random(in: 0..<6) == 0 {
                return .call(turn: view.turn)
            }
            return .pass(turn: view.turn)
        case .reveal:
            return view.seat <= 0 ? .next(turn: view.turn) : nil
        case .over:
            return nil
        }
    }
}

// MARK: Night Awards

extension NightResult {
    /// Cheat: whoever emptied their hand (or held the fewest) against whoever held the most.
    /// Lies nobody called count toward the liar's award.
    static func cheat(_ view: CheatRules.View) -> NightResult {
        var result = NightResult(game: "party.cheat", players: view.seats.map { $0.name })
        let everyoneWon = view.standings.allSatisfy { $0.won }
        if !everyoneWon {
            result.winners = view.standings.filter { $0.won }.map { $0.name }
            result.losers = view.standings.filter { $0.lost }.map { $0.name }
        }
        for line in view.standings {
            result.add(.lies, line.bluffs, to: line.name)
        }
        return result
    }
}

// MARK: Screen

struct CheatScreen: View {
    let view: CheatRules.View
    let ctx: PartyContext
    /// The cards this phone has picked to play, by deck place.
    @State private var picked: [Int] = []
    /// When this phone saw the window to call open.
    @State private var startedAt = PartyClock.now()
    @Environment(\.partyOnTV) private var onTV

    /// The shared screen: a TV, an iPad, or the phone in the middle.
    private var onTable: Bool { ctx.seat < 0 }
    /// A real big screen: bigger cards and type.
    private var stage: Bool { onTV && onTable }
    private var accent: Color { PartyGame.cheat.accent }
    private var accent2: Color { PartyGame.cheat.accent2 }

    private func send(_ action: CheatRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    var body: some View {
        PartyPage(game: .cheat, kicker: kicker) {
            switch view.phase {
            case .turn: turnStage
            case .call: callStage
            case .reveal: revealStage
            case .over: overStage
            }
        }
        .partySuspense(view.phase == .reveal ? "cheat-reveal-\(view.turn)" : nil, game: .cheat, title: L("cheat.suspense"), bad: view.reveal?.lied ?? false)
        .onChange(of: view.turn) { _, _ in
            picked = []
        }
        .onChange(of: view.phase) { _, now in
            guard !onTV else { return }
            if now == .call && view.canCall {
                PartyFX.play(.tick)
            } else if now == .turn && view.myTurn && !ctx.pass {
                PartyFX.play(.land)
            }
        }
        .onChange(of: clockKey, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .partyClock(key: clockKey, seconds: clockSeconds) {
            timeUp()
        }
    }

    private var kicker: String {
        switch view.phase {
        case .over:
            return L("party.final")
        case .turn, .call, .reveal:
            return L("cheat.kicker", ["n": String(view.number ?? view.turn), "pile": String(view.pile)])
        }
    }

    // MARK: Clock

    private var clockKey: String {
        "cheat-\(view.turn)-\(view.phase.rawValue)"
    }

    /// Everyone on their own phone gets a few seconds to call. One phone passed around is never timed.
    private var timed: Bool {
        view.phase == .call && view.timeLimit > 0 && !ctx.pass
    }

    /// Only the host's phone closes the window: the big screen just shows the clock,
    /// and the UI walkthrough never runs out of time.
    private var clockSeconds: Int {
        timed && ctx.isHost && !onTV && !AppModel.isUITest ? view.timeLimit : 0
    }

    private func timeUp() {
        let turn = view.turn
        send(.timeUp(turn: turn))
    }

    @ViewBuilder
    private var clockBar: some View {
        if timed {
            PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: accent2)
        }
    }

    /// What to do right now, in one short line.
    private func cue(_ text: String, glyph: String = "tap") -> some View {
        Label(text, glyph: glyph, size: stage ? 20 : 16)
            .font(Theme.rounded(stage ? 19 : 15, .heavy))
            .foregroundStyle(Theme.gold)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("cheat-cue")
    }

    // MARK: The table

    /// The heap in the middle with a count on it. It grows card by card as plays land.
    private func pileHeap(width: CGFloat) -> some View {
        CheatPileHeap(count: view.pile, width: width)
            .overlay(alignment: .bottomTrailing) {
                Text(String(view.pile))
                    .font(Theme.rounded(stage ? 24 : 17, .black))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .stickerCapsule(Theme.gold, depth: 2, line: 2)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.4, dampingFraction: 0.7), value: view.pile)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("cheat.pile.a11y", ["n": String(view.pile)]))
            .accessibilityIdentifier("cheat-pile")
    }

    /// Between plays: the heap, who is up and the rank they have to claim.
    private var boardCard: some View {
        HStack(spacing: 12) {
            pileHeap(width: stage ? 96 : 58)
            VStack(alignment: .leading, spacing: 6) {
                Text(L("cheat.pile", ["n": String(view.pile)]).uppercased())
                    .font(Theme.rounded(stage ? 14 : 12, .black))
                    .opacity(0.75)
                HStack(spacing: 6) {
                    StickerIcon(name: "Icon-cheat-pokerface", size: stage ? 44 : 30)
                    Text(L("cheat.board.turn", ["name": view.currentName]))
                        .font(Theme.rounded(stage ? 30 : 21, .black))
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
                Text(L("cheat.board.needs", ["rank": CheatRules.rankName(view.rank)]))
                    .font(Theme.rounded(stage ? 20 : 15, .heavy))
                    .foregroundStyle(Theme.gold)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(accent, radius: 24, depth: 5)
        .padding(.bottom, 5)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cheat-board")
    }

    /// The heap on its own, under the call buttons.
    private var pileRow: some View {
        HStack(spacing: 12) {
            pileHeap(width: stage ? 80 : 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("cheat.pile", ["n": String(view.pile)]))
                    .font(Theme.rounded(stage ? 24 : 18, .black))
                Text(L("cheat.board.call"))
                    .font(Theme.rounded(stage ? 17 : 13.5, .bold))
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(Theme.surface2, radius: 22, depth: 4)
        .padding(.bottom, 4)
    }

    /// What the player just said, as big as it gets: "3 Sevens", with their poker face in the corner.
    private func claimCard(_ play: CheatRules.Play) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("cheat.says", ["name": play.name]).uppercased())
                .font(Theme.rounded(stage ? 17 : 13, .black))
                .opacity(0.8)
                .lineLimit(1)
                .padding(.trailing, stage ? 80 : 56)
            HStack(spacing: stage ? 18 : 10) {
                CheatMiniFan(count: play.count, width: stage ? 46 : 30)
                Text(CheatRules.claim(count: play.count, rank: play.rank))
                    .font(Theme.rounded(stage ? 66 : 42, .black))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .hardShadow(3)
                Spacer(minLength: 0)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(accent, radius: 26, depth: 6)
        .overlay(alignment: .topTrailing) {
            StickerIcon(name: "Icon-cheat-pokerface", size: stage ? 96 : 66)
                .rotationEffect(.degrees(10))
                .offset(x: 6, y: -18)
        }
        .padding(.top, 14)
        .padding(.bottom, 6)
        .partyPop(slam: true)
        .id("claim-\(play.turn)")
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cheat-claim")
    }

    /// Everyone's name and how many cards they hold. The player up now is gold.
    private var seatsStrip: some View {
        FlowLayout(spacing: 6) {
            ForEach(view.seats) { seat in
                let up = seat.seat == view.current && view.phase != .over
                HStack(spacing: 5) {
                    Text(seat.name)
                        .font(Theme.rounded(stage ? 17 : 14, .heavy))
                        .lineLimit(1)
                        .strikethrough(seat.away)
                    Text(String(seat.cards))
                        .font(Theme.rounded(stage ? 17 : 14, .black))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .background(Capsule().fill(up ? Theme.ink.opacity(0.15) : Color.white.opacity(0.15)))
                    if seat.seat == view.seat {
                        Text(L("cheat.you"))
                            .font(Theme.rounded(10, .black))
                    }
                }
                .foregroundStyle(up ? Theme.ink : .white)
                .opacity(seat.away ? 0.5 : 1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .stickerCapsule(up ? Theme.gold : Theme.surface2, depth: up ? 3 : 2, line: 2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cheat-seats")
    }

    // MARK: A turn

    @ViewBuilder
    private var turnStage: some View {
        if view.myTurn {
            myTurnStage
        } else {
            boardCard
            betPanel
            lastCallRecap
            HostLine(text: turnLine)
            seatsStrip
            if !view.hand.isEmpty {
                PartySection(L("cheat.hand", ["n": String(view.hand.count)]))
                handView(pickable: false)
            }
            if onTable {
                cue(L(ctx.pass ? "cheat.cue.pass" : "cheat.cue.table", ["name": view.currentName]), glyph: "phone")
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    @ViewBuilder
    private var myTurnStage: some View {
        HStack(alignment: .center, spacing: 10) {
            StickerIcon(name: "Icon-cheat-pokerface", size: 72)
                .rotationEffect(.degrees(-6))
            PartyHeadline(
                L("cheat.mine.title", ["rank": CheatRules.rankName(view.rank)]),
                detail: L("cheat.mine.detail", ["n": String(CheatRules.maxPlay)])
            )
        }
        lastCallRecap
        if let play = view.lastPlay, view.reveal == nil {
            PartyNote(L("cheat.mine.last", ["name": play.name, "claim": CheatRules.claim(count: play.count, rank: play.rank)]))
        }
        HStack(spacing: 8) {
            PartyPill(text: L("cheat.pile", ["n": String(view.pile)]), color: accent)
            PartyPill(text: L("cheat.picked", ["n": String(picked.count), "of": String(CheatRules.maxPlay)]), color: picked.isEmpty ? Theme.surface2 : Theme.danger)
        }
        handView(pickable: true)
        let ready = !picked.isEmpty
        Button(ready ? L("cheat.play", ["claim": CheatRules.claim(count: picked.count, rank: view.rank)]) : L("cheat.play.pick")) {
            guard ready else { return }
            PartyFX.play(.send)
            send(.play(picked, turn: view.turn))
        }
        .buttonStyle(ready ? BigButtonStyle.color(accent) : BigButtonStyle.off)
        .disabled(!ready)
        .accessibilityIdentifier("cheat-play")
        PartyNote(L("cheat.mine.secret"))
    }

    /// This phone's hand as fanned rows of cards, Ace to King. Picked cards lift.
    /// Rows hold at most seven cards when picking, so every card shows a thumb-wide strip.
    private func handView(pickable: Bool) -> some View {
        let width: CGFloat = pickable ? 64 : 42
        let step: CGFloat = pickable ? 44 : 27
        let rows = CheatScreen.rows(view.hand, most: pickable ? 7 : 10)
        return VStack(spacing: pickable ? 2 : -6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { row in
                CheatFanRow(cards: row.element, width: width, step: step, picked: picked, pickable: pickable) { id in
                    toggle(id)
                }
            }
        }
        .frame(maxWidth: .infinity)
        // A container of its own, so each card keeps its own identifier.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cheat-hand")
    }

    /// Splits a hand into even rows of at most `most` cards.
    static func rows(_ cards: [CheatRules.Card], most: Int) -> [[CheatRules.Card]] {
        guard !cards.isEmpty, most > 0 else { return [] }
        let count = (cards.count + most - 1) / most
        let base = cards.count / count
        let extra = cards.count % count
        var result: [[CheatRules.Card]] = []
        var start = 0
        for row in 0..<count {
            let size = base + (row < extra ? 1 : 0)
            result.append(Array(cards[start..<(start + size)]))
            start += size
        }
        return result
    }

    private func toggle(_ id: Int) {
        if let index = picked.firstIndex(of: id) {
            picked.remove(at: index)
            PartyFX.tap()
        } else if picked.count < CheatRules.maxPlay {
            picked.append(id)
            PartyFX.play(.pick)
        } else {
            PartyFX.warn()
        }
    }

    /// The last call, still on the table while the next player thinks.
    @ViewBuilder
    private var lastCallRecap: some View {
        if let reveal = view.reveal {
            HStack(spacing: 10) {
                StickerIcon(name: reveal.lied ? "Icon-cheat-lie" : "Icon-cheat-true", size: 34)
                Text(recapText(reveal))
                    .font(Theme.rounded(14, .heavy))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .sticker(Theme.surface2, radius: 16, depth: 3, line: 2.5)
            .padding(.bottom, 3)
        }
    }

    private func recapText(_ reveal: CheatRules.Reveal) -> String {
        reveal.lied
            ? L("cheat.recap.lied", ["name": reveal.player, "n": String(reveal.pile)])
            : L("cheat.recap.true", ["name": reveal.caller, "n": String(reveal.pile)])
    }

    /// The host on the play that just stood: a bold claim of four, or someone down to one card.
    private var turnLine: String? {
        if let play = view.lastPlay, view.reveal == nil, play.count == CheatRules.maxPlay {
            return HostSays("cheat.bold", ["name": play.name, "rank": CheatRules.rankName(play.rank)], salt: play.name + String(play.turn))
        }
        if let one = view.seats.first(where: { $0.cards == 1 && !$0.away }) {
            return HostSays("cheat.onecard", ["name": one.name], salt: one.name + String(view.turn))
        }
        return nil
    }

    // MARK: Calling Cheat

    @ViewBuilder
    private var callStage: some View {
        if let play = view.lastPlay {
            claimCard(play)
        }
        clockBar
        if onTable {
            HostLine(text: callLine, delay: 0.3)
        }
        if ctx.pass && onTable {
            passCall
        } else if view.canCall && !view.passed {
            CheatCallButton {
                PartyFX.play(.strike)
                send(.call(turn: view.turn))
            }
            Button(L("cheat.call.pass")) {
                PartyFX.tap()
                send(.pass(turn: view.turn))
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("cheat-pass")
        } else {
            if view.lastPlay?.seat == view.seat {
                PartyPill(text: L("cheat.call.straightFace"), color: Theme.surface2)
            } else if view.passed {
                PartyPill(text: L("cheat.call.passed"), color: Theme.surface2)
            }
            if stage {
                cue(L("cheat.cue.call"), glyph: "hand-raised")
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
        betPanel
        pileRow
        seatsStrip
    }

    // MARK: Side bets

    /// Something to tap while someone else plays: will these cards be true or not?
    /// It closes by itself when the cards turn over or stand.
    @ViewBuilder
    private var betPanel: some View {
        if view.canBet == true && !ctx.pass && !onTV {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(L("cheat.bet.title"))
                        .font(Theme.rounded(18, .black))
                    Spacer(minLength: 0)
                    if let count = view.betCount, count > 0 {
                        Text(L(count == 1 ? "cheat.bet.count.one" : "cheat.bet.count", ["n": String(count)]))
                            .font(Theme.rounded(13, .heavy))
                            .opacity(0.8)
                    }
                }
                Text(betDetail)
                    .font(Theme.rounded(13.5, .bold))
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    betButton(lie: false)
                    betButton(lie: true)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .sticker(Theme.surface2, radius: 22, depth: 4)
            .padding(.bottom, 4)
        }
    }

    private var betDetail: String {
        if view.myBet != nil {
            return L("cheat.bet.made")
        }
        return L(view.phase == .call ? "cheat.bet.detail.call" : "cheat.bet.detail.turn", ["name": view.currentName])
    }

    private func betButton(lie: Bool) -> some View {
        let chosen = view.myBet == lie
        let fill: Color = lie ? Theme.danger : Theme.success
        return Button {
            guard !chosen else { return }
            PartyFX.play(.pick)
            send(.bet(lie: lie, turn: view.turn))
        } label: {
            HStack(spacing: 8) {
                StickerIcon(name: lie ? "Icon-cheat-lie" : "Icon-cheat-true", size: 38)
                    .accessibilityHidden(true)
                Text(L(lie ? "cheat.bet.lie" : "cheat.bet.truth"))
                    .font(Theme.rounded(21, .black))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(chosen ? Theme.ink : Color.white)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 60)
            .sticker(chosen ? Theme.gold : fill, radius: 18, depth: 4)
            .padding(.bottom, 4)
            .opacity(view.myBet == nil || chosen ? 1 : 0.65)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier(lie ? "cheat-bet-lie" : "cheat-bet-truth")
    }

    /// How the bets went, once the verdict has landed.
    @ViewBuilder
    private func betResult(_ reveal: CheatRules.Reveal) -> some View {
        let shownAt = verdictAt(reveal) + (PartyFX.slow ? 0.5 : 0)
        if !onTV, let right = view.betRight {
            CheatBetFlash(right: right, delay: shownAt)
                .id("bet-\(reveal.turn)")
        }
        if let names = view.readRight, !names.isEmpty {
            Text(names.count > 4 ? L("cheat.bet.many", ["n": String(names.count)]) : L("cheat.bet.who", ["names": PartyNames.list(names)]))
                .font(Theme.rounded(stage ? 20 : 14, .heavy))
                .foregroundStyle(Theme.gold)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .partyPop(delay: shownAt)
                .id("bet-who-\(reveal.turn)")
        }
    }

    private var callLine: String? {
        guard let play = view.lastPlay else { return nil }
        return HostSays("cheat.calling", ["name": play.name, "claim": CheatRules.claim(count: play.count, rank: play.rank)], salt: play.name + String(play.turn))
    }

    /// One phone: the phone in the middle asks the table, and whoever calls taps their name.
    @ViewBuilder
    private var passCall: some View {
        HStack(spacing: 10) {
            StickerIcon(name: "Icon-cheat-call", size: 70)
                .rotationEffect(.degrees(-8))
            PartyHeadline(L("cheat.ask.title"), detail: L("cheat.ask.detail"))
        }
        PartyPicker(
            choices: view.callers,
            accent: Theme.danger,
            confirmKey: "cheat.ask.confirm"
        ) { seat in
            PartyFX.play(.strike)
            send(.callFor(seat, turn: view.turn))
        }
        Button(L("cheat.ask.nobody")) {
            PartyFX.tap()
            send(.noCall(turn: view.turn))
        }
        .buttonStyle(BigButtonStyle.plain)
        .accessibilityIdentifier("cheat-nobody")
    }

    // MARK: The reveal

    /// When the first card turns over, and the gap to each next one.
    private var flipStart: Double { PartyFX.slow ? 0.7 : 0 }
    private var flipGap: Double { PartyFX.slow ? 0.45 : 0 }

    /// When the verdict stamp comes down: once every card is face up.
    private func verdictAt(_ reveal: CheatRules.Reveal) -> Double {
        PartyFX.slow ? flipStart + Double(reveal.cards.count) * flipGap + 0.35 : 0
    }

    @ViewBuilder
    private var revealStage: some View {
        if let reveal = view.reveal {
            CheatCallBanner(caller: reveal.caller, player: reveal.player)
            Text(L("cheat.says", ["name": reveal.player]) + " " + CheatRules.claim(count: reveal.cards.count, rank: reveal.rank))
                .font(Theme.rounded(stage ? 26 : 19, .black))
                .foregroundStyle(Theme.gold)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            revealCards(reveal)
            betResult(reveal)
            pickupCard(reveal)
            if reveal.lied && !reveal.dare.isEmpty {
                dareCard(reveal)
            }
            HostLine(text: revealLine(reveal), delay: verdictAt(reveal) + 0.9)
            seatsStrip
            if ctx.isHost {
                let wins = view.seats.first(where: { $0.seat == reveal.playerSeat })?.cards == 0
                Button(L(wins ? "party.seeWinner" : "cheat.next")) {
                    PartyFX.tap()
                    send(.next(turn: view.turn))
                }
                .buttonStyle(BigButtonStyle.color(accent))
                .accessibilityIdentifier("cheat-next")
            } else if !onTV {
                PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
            }
        }
    }

    /// The played cards turn over one at a time, then the verdict stamp slams down on top of them.
    private func revealCards(_ reveal: CheatRules.Reveal) -> some View {
        let width: CGFloat = stage ? 120 : (reveal.cards.count > 3 ? 66 : 76)
        let stampAt = verdictAt(reveal)
        return HStack(spacing: stage ? 16 : 10) {
            ForEach(Array(reveal.cards.enumerated()), id: \.element.id) { item in
                CheatFlipCard(
                    card: item.element,
                    width: width,
                    delay: flipStart + Double(item.offset) * flipGap,
                    wrong: item.element.card.rank != reveal.rank,
                    markAt: stampAt
                )
            }
        }
        .padding(.top, 16)
        .padding(.bottom, stage ? 116 : 80)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            CheatVerdictStamp(lied: reveal.lied, size: stage ? 150 : 104, delay: stampAt)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cheat-revealed")
    }

    /// Who got buried: the pickup sticker, the verdict and how many cards they took.
    private func pickupCard(_ reveal: CheatRules.Reveal) -> some View {
        HStack(spacing: 12) {
            StickerIcon(name: "Icon-cheat-pickup", size: stage ? 110 : 76)
                .rotationEffect(.degrees(-4))
            VStack(alignment: .leading, spacing: 4) {
                Text(L(reveal.lied ? "cheat.busted" : "cheat.honest", ["name": reveal.player]))
                    .font(Theme.rounded(stage ? 28 : 21, .black))
                    .hardShadow(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("cheat.takes", ["name": reveal.taker, "n": String(reveal.pile)]))
                    .font(Theme.rounded(stage ? 19 : 14.5, .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(14)
        .padding(.trailing, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(reveal.lied ? Theme.danger : Theme.success, radius: 24, depth: 5)
        .overlay(alignment: .topTrailing) {
            Text("+" + String(reveal.pile))
                .font(Theme.rounded(stage ? 24 : 18, .black))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .stickerCapsule(Theme.gold, depth: 2, line: 2)
                .rotationEffect(.degrees(8))
                .offset(x: 6, y: -12)
        }
        .padding(.bottom, 5)
        .partyPop(delay: verdictAt(reveal) + (PartyFX.slow ? 0.45 : 0))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cheat-pickup")
    }

    private func dareCard(_ reveal: CheatRules.Reveal) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("cheat.dare.kicker", ["name": reveal.player]))
                .font(Theme.rounded(12, .black))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .stickerCapsule(Theme.danger, depth: 2, line: 2)
                .rotationEffect(.degrees(-2))
            Text(reveal.dare)
                .font(Theme.rounded(stage ? 26 : 20, .heavy))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("cheat-dare")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(Theme.paper, radius: 22, depth: 5)
        .padding(.bottom, 5)
        .partyPop(delay: verdictAt(reveal) + (PartyFX.slow ? 0.7 : 0))
    }

    /// The host's take on the call: a busted liar, a bold truth, or a huge pile changing hands.
    private func revealLine(_ reveal: CheatRules.Reveal) -> String? {
        let moment: String
        if reveal.pile >= 15 {
            moment = "cheat.bigpile"
        } else {
            moment = reveal.lied ? "cheat.busted" : "cheat.truth"
        }
        return HostSays(moment, [
            "name": reveal.player, "caller": reveal.caller, "taker": reveal.taker, "n": String(reveal.pile),
        ], salt: reveal.player + reveal.caller + String(reveal.turn))
    }

    // MARK: The end

    private var winners: [String] {
        view.standings.filter { $0.won }.map { $0.name }
    }

    private var losers: [String] {
        view.standings.filter { $0.lost }.map { $0.name }
    }

    private var headline: String {
        if let winner = view.winner {
            return L("cheat.over.out", ["name": winner])
        }
        if winners.count == view.standings.count {
            return L("party.tie.everyone")
        }
        return L("cheat.over.fewest", ["names": PartyNames.list(winners)])
    }

    private var overLine: String? {
        let names = PartyNames.list(winners)
        let salt = names + String(view.turn)
        if view.winner != nil {
            return HostSays("cheat.win", ["name": names], salt: salt)
        }
        return HostSays("cheat.early", ["name": names], salt: salt)
    }

    @ViewBuilder
    private var overStage: some View {
        VStack(spacing: 10) {
            StickerIcon(name: "Icon-trophy", size: 110)
                .partyPop()
            Text(L("party.final.kicker"))
                .font(Theme.rounded(15, .black))
                .foregroundStyle(Theme.gold)
            Text(headline)
                .font(Theme.rounded(32, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
                .partyPop(delay: PartyFX.slow ? 0.3 : 0, slam: true)
                .accessibilityIdentifier("party-winner")
            if view.endedEarly {
                Text(L("cheat.over.counts"))
                    .font(Theme.rounded(14, .bold))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
        .padding(.vertical, 8)
        .overlay(alignment: .top) {
            ConfettiBurst(colors: [accent, accent2, Theme.gold, Theme.pink, .white])
                .frame(height: 560)
                .offset(y: -80)
                .allowsHitTesting(false)
        }
        .onAppear {
            guard !onTV else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + (PartyFX.slow ? 0.4 : 0)) {
                PartyFX.play(.win)
            }
        }
        HostLine(text: overLine)
        PartySection(L("cheat.over.table"))
        ForEach(Array(view.standings.enumerated()), id: \.element.id) { item in
            PartyRow(
                title: item.element.name,
                detail: standingDetail(item.element),
                value: item.element.cards == 1 ? L("cheat.cards.one") : L("cheat.cards", ["n": String(item.element.cards)]),
                highlight: item.element.won
            )
            .partyPop(delay: PartyFX.slow ? Double(min(item.offset, 10)) * 0.12 : 0)
        }
        if let best = view.bestReaders, !best.isEmpty {
            PartySection(L("cheat.bet.best"))
            PartyRow(title: PartyNames.list(best), detail: "", value: L("cheat.bet.points", ["n": String(view.bestReads ?? 0)]))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("cheat-best-reader")
        }
        if !losers.isEmpty {
            HStack(spacing: 12) {
                StickerIcon(name: "Icon-cheat-pickup", size: 70)
                Text(L("cheat.over.buried", ["names": PartyNames.list(losers)]))
                    .font(Theme.rounded(18, .black))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .sticker(Theme.surface2, radius: 22, depth: 4)
            .padding(.bottom, 4)
            .partyPop(delay: PartyFX.slow ? 0.8 : 0)
            PunishmentCard(
                loser: losers.joined(separator: " & "),
                stakes: ctx.stakes,
                game: PartyGame.cheat.title,
                canRecord: !onTV,
                shared: ctx.forfeit,
                draw: ctx.setForfeit,
                drawer: ctx.hostName
            )
        }
        if !onTV {
            NightAwardsButton(result: NightResult.cheat(view))
        }
        if ctx.isHost {
            PartyAgainButtons(ctx: ctx, accent: accent, again: PartyCoder.encode(CheatRules.Action.again))
        } else if !ctx.pass && !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    private func standingDetail(_ line: CheatRules.Standing) -> String {
        var parts: [String] = []
        if line.lost {
            parts.append(L("cheat.over.most"))
        }
        if line.caught > 0 {
            parts.append(line.caught == 1 ? L("cheat.over.caught.one") : L("cheat.over.caught", ["n": String(line.caught)]))
        }
        if line.bluffs > 0 {
            parts.append(line.bluffs == 1 ? L("cheat.over.bluffs.one") : L("cheat.over.bluffs", ["n": String(line.bluffs)]))
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: Pieces

/// "Called it!" on the phone of whoever read the play right, once the verdict is in.
private struct CheatBetFlash: View {
    let right: Bool
    let delay: Double

    var body: some View {
        Text(L(right ? "cheat.bet.right" : "cheat.bet.wrong"))
            .font(Theme.rounded(right ? 24 : 15, .black))
            .foregroundStyle(right ? Theme.ink : Color.white)
            .padding(.horizontal, right ? 20 : 14)
            .padding(.vertical, 8)
            .stickerCapsule(right ? Theme.gold : Theme.surface2, depth: 3, line: 2.5)
            .padding(.bottom, 3)
            .frame(maxWidth: .infinity)
            .partyPop(delay: delay, slam: right)
            .accessibilityIdentifier("cheat-bet-result")
            .onAppear {
                guard right else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    PartyFX.play(.land)
                }
            }
    }
}

/// The pile in the middle: card backs dropped at odd angles, one per card up to a handful.
/// A bigger pile sits on the heap sticker, so it keeps looking bigger as it grows.
private struct CheatPileHeap: View {
    let count: Int
    let width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The most card backs drawn one by one.
    static let shownMax = 8

    private static let angles: [Double] = [-8, 14, -22, 6, 26, -14, 18, -4, 30, -28, 10]
    private static let xs: [CGFloat] = [0, 0.24, -0.26, 0.1, 0.34, -0.36, -0.08, 0.3, -0.18, 0.18, -0.02]
    private static let ys: [CGFloat] = [0.04, -0.02, 0.08, -0.08, 0.1, 0.0, -0.12, 0.12, -0.04, 0.06, -0.1]

    var body: some View {
        let height = width * 1.4
        let shown = min(count, CheatPileHeap.shownMax)
        let first = count - shown
        ZStack {
            if count == 0 {
                RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 2.5, dash: [7, 5]))
                    .frame(width: width, height: height)
            }
            if count > CheatPileHeap.shownMax {
                StickerIcon(name: "Icon-cheat-pile", size: width * 2.2)
                    .offset(y: height * 0.12)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            // Each card keeps its own angle as newer ones land on top.
            ForEach(Array(first..<count), id: \.self) { number in
                PlayingCardView(card: nil, faceUp: false, width: width, back: PartyGame.cheat.accent, back2: PartyGame.cheat.accent2)
                    .rotationEffect(.degrees(CheatPileHeap.angles[number % CheatPileHeap.angles.count]))
                    .offset(
                        x: CheatPileHeap.xs[number % CheatPileHeap.xs.count] * width,
                        y: CheatPileHeap.ys[number % CheatPileHeap.ys.count] * width
                    )
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.offset(y: -height).combined(with: .opacity))
            }
        }
        .frame(width: width * 2.2, height: height * 1.5)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.62), value: count)
    }
}

/// A small fan of face-down cards, one per card claimed.
private struct CheatMiniFan: View {
    let count: Int
    let width: CGFloat

    var body: some View {
        let shown = max(1, min(count, CheatRules.maxPlay))
        ZStack {
            ForEach(0..<shown, id: \.self) { index in
                let spread = shown > 1 ? Double(index) / Double(shown - 1) - 0.5 : 0
                PlayingCardView(card: nil, faceUp: false, width: width, back: PartyGame.cheat.accent, back2: PartyGame.cheat.accent2)
                    .rotationEffect(.degrees(spread * 40), anchor: .bottom)
                    .offset(x: CGFloat(spread) * width * 0.9)
            }
        }
        .frame(width: width * 2.1, height: width * 1.6)
        .accessibilityHidden(true)
    }
}

/// One row of the hand, fanned on a gentle arc. Every card is its own button.
private struct CheatFanRow: View {
    let cards: [CheatRules.Card]
    let width: CGFloat
    let step: CGFloat
    let picked: [Int]
    let pickable: Bool
    let onTap: (Int) -> Void

    static func spread(_ index: Int, _ count: Int) -> Double {
        count > 1 ? Double(index) / Double(count - 1) - 0.5 : 0
    }

    var body: some View {
        let count = cards.count
        let height = width * 1.4
        let lift = width * 0.16
        ZStack(alignment: .topLeading) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { item in
                let spread = CheatFanRow.spread(item.offset, count)
                let chosen = picked.contains(item.element.id)
                Button {
                    onTap(item.element.id)
                } label: {
                    PlayingCardView(card: item.element.card, width: width, back: PartyGame.cheat.accent, back2: PartyGame.cheat.accent2, selected: chosen)
                }
                .buttonStyle(.plain)
                .allowsHitTesting(pickable)
                .rotationEffect(.degrees(spread * 14), anchor: .bottom)
                .offset(x: CGFloat(item.offset) * step, y: lift + CGFloat(abs(spread)) * width * 0.18)
                .accessibilityIdentifier("cheat-card-\(item.element.id)")
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .frame(width: width + CGFloat(max(0, count - 1)) * step, height: height + lift + width * 0.16, alignment: .topLeading)
    }
}

/// The big red button for calling Cheat, with the accusing hand wagging on it.
private struct CheatCallButton: View {
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                StickerIcon(name: "Icon-cheat-call", size: 76)
                    .phaseAnimator([false, true]) { content, up in
                        content
                            .rotationEffect(.degrees(reduceMotion ? 0 : (up ? 8 : -6)))
                            .scaleEffect(reduceMotion ? 1 : (up ? 1.08 : 0.96))
                    } animation: { _ in
                        .easeInOut(duration: 0.45)
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("cheat.call"))
                        .font(Theme.rounded(40, .black))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(L("cheat.call.detail"))
                        .font(Theme.rounded(14, .heavy))
                        .opacity(0.9)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 100)
        }
        .buttonStyle(BigButtonStyle.danger)
        .padding(.bottom, 2)
        .accessibilityIdentifier("cheat-call")
    }
}

/// One played card: face down, then it turns over. A card that isn't the claimed rank gets the liar sticker.
private struct CheatFlipCard: View {
    let card: CheatRules.Card
    let width: CGFloat
    /// When it turns over, and when its mark lands.
    let delay: Double
    let wrong: Bool
    let markAt: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.partyOnTV) private var onTV
    @State private var faceUp = !PartyFX.slow
    @State private var squash = false
    @State private var marked = !PartyFX.slow

    var body: some View {
        PlayingCardView(card: card.card, faceUp: faceUp, width: width, back: PartyGame.cheat.accent, back2: PartyGame.cheat.accent2)
            .scaleEffect(x: squash ? 0.05 : 1, y: 1)
            .overlay(alignment: .topTrailing) {
                if marked && wrong {
                    StickerIcon(name: "Icon-cheat-lie", size: width * 0.55)
                        .rotationEffect(.degrees(12))
                        .offset(x: width * 0.2, y: -width * 0.22)
                        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 1.8).combined(with: .opacity))
                }
            }
            .onAppear {
                turnOver()
            }
    }

    private func turnOver() {
        guard PartyFX.slow else { return }
        let calm = reduceMotion
        let quiet = onTV
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            if calm {
                withAnimation(.easeOut(duration: 0.2)) {
                    faceUp = true
                }
            } else {
                withAnimation(.easeIn(duration: 0.14)) {
                    squash = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                    faceUp = true
                    withAnimation(.easeOut(duration: 0.16)) {
                        squash = false
                    }
                }
            }
            if !quiet {
                PartyFX.sound("flip")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + markAt) {
            withAnimation(calm ? .easeOut(duration: 0.2) : .spring(response: 0.3, dampingFraction: 0.5)) {
                marked = true
            }
        }
    }
}

/// The verdict, slammed down on the turned-over cards: the liar stamp or the truth seal, with the word under it.
private struct CheatVerdictStamp: View {
    let lied: Bool
    let size: CGFloat
    let delay: Double
    @Environment(\.partyOnTV) private var onTV

    var body: some View {
        VStack(spacing: -size * 0.12) {
            StickerIcon(name: lied ? "Icon-cheat-lie" : "Icon-cheat-true", size: size)
            Text(L(lied ? "cheat.stamp.lie" : "cheat.stamp.true"))
                .font(Theme.rounded(size * 0.2, .black))
                .tracking(2)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 3)
                .stickerCapsule(lied ? Theme.danger : Theme.success, depth: 3, line: 2.5)
        }
        .rotationEffect(.degrees(lied ? -10 : 6))
        .partyPop(delay: delay, slam: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cheat-verdict")
        .onAppear {
            guard !onTV else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + (PartyFX.slow ? 0.1 : 0)) {
                PartyFX.play(lied ? .strike : .reveal)
            }
        }
    }
}

/// "CHEAT!" slammed onto the screen when someone calls it, with the accusing hand.
private struct CheatCallBanner: View {
    let caller: String
    let player: String
    @Environment(\.partyOnTV) private var onTV

    var body: some View {
        HStack(spacing: 10) {
            StickerIcon(name: "Icon-cheat-call", size: onTV ? 130 : 92)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("cheat.called"))
                    .font(Theme.rounded(onTV ? 72 : 46, .black))
                    .foregroundStyle(Theme.danger)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .hardShadow(4)
                Text(L("cheat.called.by", ["caller": caller, "name": player]))
                    .font(Theme.rounded(onTV ? 22 : 15, .heavy))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .rotationEffect(.degrees(-3))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .partyPop(slam: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cheat-called")
    }
}
