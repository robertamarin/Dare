import SwiftUI

// Cheat: the whole deck is dealt out, and every hand stays private on its own phone.
// On your turn you put one to four cards face down and say they are the next rank in line:
// Aces, then Twos, then Threes, all the way to Kings and round again. Anyone can call Cheat.
// A caught liar picks up the whole pile and takes a dare. A wrong call hands the pile to the
// caller instead. Empty your hand first to win; whoever holds the most cards at the end takes
// the stakes. Seven or more players play with two decks shuffled together.
// On one phone passed around, each player sees their hand behind the curtain, and the phone
// in the middle asks the table whether anyone calls Cheat.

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

    init?(players: [String], content: ContentStore, settings: PartySettings) {
        guard players.count >= PartyGame.cheat.minPlayers, players.count <= PartyGame.maxPlayers else { return nil }
        self.players = players
        self.onePhone = settings.onePhone
        let file = content.partyFile("cheat", as: CheatFile.self)
        let mixed = WildMix.mix(file?.dares ?? [], file?.wild, share: settings.wild)
        self.dares = (mixed.isEmpty ? CheatRules.fallbackDares : mixed).shuffled()
        self.hands = Array(repeating: [], count: players.count)
        self.caught = Array(repeating: 0, count: players.count)
        self.bluffs = Array(repeating: 0, count: players.count)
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
        caught = Array(repeating: 0, count: players.count)
        bluffs = Array(repeating: 0, count: players.count)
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
        }
    }

    /// The cards go face down on the pile, and the window to call Cheat opens.
    private func play(_ ids: [Int], from seat: Int) {
        hands[seat].removeAll { ids.contains($0) }
        pile.append(contentsOf: ids)
        lastCards = ids
        lastPlay = Play(seat: seat, name: players[seat], count: ids.count, rank: rank, turn: turn)
        reveal = nil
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
        if turn > CheatRules.maxTurns {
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
        if turn > CheatRules.maxTurns {
            finishOnCounts()
            return
        }
        current = nextSeat(after: current)
    }

    private func finish(winner seat: Int) {
        winner = seat
        endedEarly = false
        passes = []
        phase = .over
    }

    /// Ends on card counts: fewest cards wins, the most cards takes the stakes.
    private func finishOnCounts() {
        winner = seats.first { hands[$0].isEmpty }
        endedEarly = true
        passes = []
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
        let low = counts.min() ?? 0
        let high = counts.max() ?? 0
        return seats.map { (seat: Int) -> Standing in
            let won: Bool
            if let winner = winner {
                won = winner == seat
            } else {
                won = counts[seat] == low
            }
            return Standing(
                seat: seat,
                name: players[seat],
                cards: counts[seat],
                won: won,
                lost: high > low && counts[seat] == high,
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
        return View(
            phase: phase,
            seats: seats.map { Seat(seat: $0, name: players[$0], cards: hands[$0].count, away: away.contains($0)) },
            current: shownSeat,
            currentName: players.indices.contains(shownSeat) ? players[shownSeat] : "",
            rank: rank,
            pile: pile.count,
            turn: turn,
            maxTurns: CheatRules.maxTurns,
            decks: decks,
            lastPlay: lastPlay,
            reveal: reveal,
            timeLimit: phase == .call && !onePhone ? CheatRules.callSeconds : 0,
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
            passed: passes.contains(seat)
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
    @State private var startedAt = Date()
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
            startedAt = Date()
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
            return L("cheat.kicker", ["n": String(view.turn), "pile": String(view.pile)])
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

    /// The pile in the middle, face down, with how many cards it holds.
    private var pileView: some View {
        let width: CGFloat = stage ? 110 : 72
        let shown = min(view.pile, 5)
        return ZStack {
            if shown == 0 {
                RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 2.5, dash: [7, 5]))
                    .frame(width: width, height: width * 1.4)
            } else {
                ForEach(0..<shown, id: \.self) { index in
                    PlayingCardView(card: nil, faceUp: false, width: width, back: accent, back2: accent2)
                        .rotationEffect(.degrees(Double((index * 7 + view.pile * 3) % 17) - 8))
                        .offset(x: CGFloat(index) * 2, y: CGFloat(-index) * 2)
                }
            }
        }
        .frame(width: width + 20, height: width * 1.4 + 20)
        .overlay(alignment: .bottomTrailing) {
            Text(String(view.pile))
                .font(Theme.rounded(stage ? 22 : 16, .black))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .stickerCapsule(Theme.gold, depth: 2, line: 2)
                .contentTransition(.numericText())
                .animation(.spring(response: 0.4, dampingFraction: 0.7), value: view.pile)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: view.pile)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("cheat.pile.a11y", ["n": String(view.pile)]))
        .accessibilityIdentifier("cheat-pile")
    }

    /// The pile, whose turn it is and the rank they have to claim.
    private var boardCard: some View {
        HStack(spacing: 14) {
            pileView
            VStack(alignment: .leading, spacing: 6) {
                Text(L("cheat.pile", ["n": String(view.pile)]).uppercased())
                    .font(Theme.rounded(stage ? 14 : 12, .black))
                    .opacity(0.75)
                Text(boardTitle)
                    .font(Theme.rounded(stage ? 30 : 22, .black))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                Text(boardDetail)
                    .font(Theme.rounded(stage ? 18 : 14, .bold))
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(accent, radius: 24, depth: 5)
        .padding(.bottom, 5)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cheat-board")
    }

    private var boardTitle: String {
        switch view.phase {
        case .turn:
            return L("cheat.board.turn", ["name": view.currentName])
        case .call, .reveal:
            if let play = view.lastPlay {
                return L("cheat.board.says", ["name": play.name, "claim": CheatRules.claim(count: play.count, rank: play.rank)])
            }
            return ""
        case .over:
            return ""
        }
    }

    private var boardDetail: String {
        switch view.phase {
        case .turn:
            return L("cheat.board.needs", ["rank": CheatRules.rankName(view.rank)])
        case .call:
            return L("cheat.board.call")
        case .reveal, .over:
            return ""
        }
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
        PartyHeadline(
            L("cheat.mine.title", ["rank": CheatRules.rankName(view.rank)]),
            detail: L("cheat.mine.detail", ["n": String(CheatRules.maxPlay)])
        )
        lastCallRecap
        if let play = view.lastPlay, view.reveal == nil {
            PartyNote(L("cheat.mine.last", ["name": play.name, "claim": CheatRules.claim(count: play.count, rank: play.rank)]))
        }
        HStack(spacing: 8) {
            PartyPill(text: L("cheat.pile", ["n": String(view.pile)]), color: accent)
            PartyPill(text: L("cheat.picked", ["n": String(picked.count), "of": String(CheatRules.maxPlay)]), color: Theme.surface2)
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

    /// The cards in this phone's hand, grouped by rank. Picked cards lift.
    private func handView(pickable: Bool) -> some View {
        let groups = handGroups
        let width: CGFloat = pickable ? 58 : 44
        return FlowLayout(spacing: pickable ? 10 : 6) {
            ForEach(groups, id: \.rank) { group in
                HStack(spacing: -width * 0.55) {
                    ForEach(group.cards) { item in
                        cardButton(item, width: width, pickable: pickable)
                    }
                }
                .padding(.top, pickable ? width * 0.14 : 0)
            }
        }
        .accessibilityIdentifier("cheat-hand")
    }

    private struct CheatRankGroup {
        let rank: Int
        let cards: [CheatRules.Card]
    }

    private var handGroups: [CheatRankGroup] {
        var groups: [CheatRankGroup] = []
        for card in view.hand {
            if let last = groups.last, last.rank == card.card.rank {
                groups[groups.count - 1] = CheatRankGroup(rank: last.rank, cards: last.cards + [card])
            } else {
                groups.append(CheatRankGroup(rank: card.card.rank, cards: [card]))
            }
        }
        return groups
    }

    private func cardButton(_ item: CheatRules.Card, width: CGFloat, pickable: Bool) -> some View {
        let chosen = picked.contains(item.id)
        return Button {
            guard pickable else { return }
            toggle(item.id)
        } label: {
            PlayingCardView(card: item.card, width: width, back: accent, back2: accent2, selected: chosen)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(pickable)
        .accessibilityIdentifier("cheat-card-\(item.id)")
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
                Glyph(reveal.lied ? "masks" : "check", size: 18)
                Text(recapText(reveal))
                    .font(Theme.rounded(14, .heavy))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .sticker(reveal.lied ? Theme.danger : Theme.success, radius: 16, depth: 3, line: 2.5)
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
        boardCard
        clockBar
        if onTable {
            HostLine(text: callLine, delay: 0.3)
        }
        if ctx.pass && onTable {
            passCall
        } else if view.canCall && !view.passed {
            callButtons
        } else {
            if view.lastPlay?.seat == view.seat {
                PartyPill(text: L("cheat.call.straightFace"), color: Theme.surface2)
            } else if view.passed {
                PartyPill(text: L("cheat.call.passed"), color: Theme.surface2)
            }
            seatsStrip
            if stage {
                cue(L("cheat.cue.call"), glyph: "hand-raised")
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    private var callLine: String? {
        guard let play = view.lastPlay else { return nil }
        return HostSays("cheat.calling", ["name": play.name, "claim": CheatRules.claim(count: play.count, rank: play.rank)], salt: play.name + String(play.turn))
    }

    @ViewBuilder
    private var callButtons: some View {
        Button {
            PartyFX.play(.strike)
            send(.call(turn: view.turn))
        } label: {
            Label(L("cheat.call"), glyph: "hand-raised", size: 24)
        }
        .buttonStyle(BigButtonStyle.danger)
        .accessibilityIdentifier("cheat-call")
        Button(L("cheat.call.pass")) {
            PartyFX.tap()
            send(.pass(turn: view.turn))
        }
        .buttonStyle(BigButtonStyle.plain)
        .accessibilityIdentifier("cheat-pass")
        seatsStrip
    }

    /// One phone: the phone in the middle asks the table, and whoever calls taps their name.
    @ViewBuilder
    private var passCall: some View {
        PartyHeadline(L("cheat.ask.title"), detail: L("cheat.ask.detail"))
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

    @ViewBuilder
    private var revealStage: some View {
        if let reveal = view.reveal {
            CheatCallBanner(caller: reveal.caller, player: reveal.player)
            revealCards(reveal)
            verdict(reveal)
            if reveal.lied && !reveal.dare.isEmpty {
                dareCard(reveal)
            }
            HostLine(text: revealLine(reveal), delay: 0.9)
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

    /// The played cards, face up. Every card that isn't the claimed rank gets stamped.
    private func revealCards(_ reveal: CheatRules.Reveal) -> some View {
        let width: CGFloat = stage ? 120 : 74
        return HStack(spacing: stage ? 16 : 10) {
            ForEach(Array(reveal.cards.enumerated()), id: \.element.id) { item in
                let wrong = item.element.card.rank != reveal.rank
                PlayingCardView(card: item.element.card, width: width, back: accent, back2: accent2)
                    .overlay(alignment: .top) {
                        Text(L(wrong ? "cheat.stamp.lie" : "cheat.stamp.true"))
                            .font(Theme.rounded(stage ? 16 : 12, .black))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .stickerCapsule(wrong ? Theme.danger : Theme.success, depth: 2, line: 2)
                            .rotationEffect(.degrees(wrong ? -10 : 0))
                            .offset(y: -10)
                    }
                    .partyPop(delay: PartyFX.slow ? 0.2 + Double(item.offset) * 0.25 : 0, slam: wrong)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cheat-revealed")
    }

    private func verdict(_ reveal: CheatRules.Reveal) -> some View {
        PartyBanner(
            title: L(reveal.lied ? "cheat.busted" : "cheat.honest", ["name": reveal.player]),
            detail: L("cheat.takes", ["name": reveal.taker, "n": String(reveal.pile)]),
            color: reveal.lied ? Theme.danger : Theme.success,
            icon: PartyGame.cheat.icon
        )
        .partyPop(delay: PartyFX.slow ? 0.8 : 0, slam: true)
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
        .partyPop(delay: PartyFX.slow ? 1.1 : 0)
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
        if !losers.isEmpty {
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

/// "CHEAT!" slammed onto the screen when someone calls it.
private struct CheatCallBanner: View {
    let caller: String
    let player: String
    @Environment(\.partyOnTV) private var onTV

    var body: some View {
        VStack(spacing: 4) {
            Text(L("cheat.called"))
                .font(Theme.rounded(onTV ? 76 : 52, .black))
                .foregroundStyle(Theme.danger)
                .hardShadow(4)
                .rotationEffect(.degrees(-4))
            Text(L("cheat.called.by", ["caller": caller, "name": player]))
                .font(Theme.rounded(onTV ? 22 : 16, .heavy))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .partyPop(slam: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cheat-called")
    }
}
