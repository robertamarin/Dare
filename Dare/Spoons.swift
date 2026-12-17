import SwiftUI

// Spoons: everyone holds four cards on their own phone. Cards travel around the circle: the
// dealer draws from the deck, every player picks up the card passed to them and passes one on,
// and the last player in the circle drops theirs on the discard pile. Whoever makes four of a
// kind quietly takes a spoon. There is one spoon fewer than players, the count drops on every
// screen without a sound, and everyone else has to grab one. The slowest hands get a letter of
// S P O O N S. Spell it and you lose, and the stakes are yours.
//
// Fair over Wi-Fi: each phone times its own reaction, from the moment its screen showed the
// spoon gone to the tap, and the host ranks by those times. Lag delays the result a little but
// never decides who loses.
//
// One phone: a companion for a real deck and real spoons. The phone sits in the middle, rotates
// the dealer, tracks the letters, and after each grab the group taps who was left without a spoon.

final class SpoonsRules: PartyRules {
    enum Phase: String, Codable {
        /// Cards are moving. Anyone with four of a kind can take the first spoon.
        case play
        /// A spoon is gone. Everyone else is grabbing (or still sorting their cards).
        case grab
        /// The Spoon Cam: who grabbed in what time, and who got a letter.
        case result
        /// Someone spelled SPOONS, or the host ended the game.
        case over
    }

    /// One player, as every screen sees them.
    struct Person: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        var letters: Int
        /// Cards stacked up waiting for them to pick up.
        var waiting: Int
        var dealer: Bool
        var away: Bool
        /// Dealt in this round.
        var playing: Bool
        var id: Int { seat }
    }

    /// One line of the Spoon Cam.
    struct Grab: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        /// Reaction time on their own phone, in thousandths of a second. Nil when they never grabbed.
        let ms: Int?
        /// Took the first spoon with four of a kind.
        let claimed: Bool
        /// Came away with a spoon.
        let spoon: Bool
        var id: Int { seat }
    }

    /// How the last grab went.
    struct Recap: Codable, Equatable {
        let round: Int
        /// Fastest first, then anyone who never grabbed.
        let grabs: [Grab]
        let losers: [Int]
        let loserNames: [String]
        /// The letter each loser got, in the same order.
        let letters: [String]
        let claimer: String
        /// The four of a kind that started it.
        let set: [PlayingCard]
        /// The loser missed out by a whisker.
        let photo: Bool
        /// Whoever had the most cards stacked up when the grab ended, or empty.
        let bottleneck: String
        let backlog: Int
        /// A real deck round on one phone: no times, just who lost.
        let companion: Bool
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        /// One phone with a real deck.
        var companion: Bool
        var word: [String]
        var people: [Person]
        /// Spoons on the table at the start of this round.
        var spoons: Int
        /// Spoons still there. Drops quietly during the grab.
        var spoonsLeft: Int
        var dealer: String
        /// Cards in the deck the dealer draws from.
        var pile: Int
        var recap: Recap?
        /// At the end: who lost.
        var losers: [String]
        /// The host ended the game before anyone spelled the word.
        var early: Bool
        var grabSeconds: Int
        var games: Int
        /// During the grab: who has not grabbed yet.
        var waitingFor: [String]
        // This seat only.
        var seat: Int
        /// This seat holds cards this round.
        var inPlay: Bool
        var hand: [PlayingCard]
        /// The card to pick up: passed by the player before, or the top of the deck for the dealer.
        var incoming: PlayingCard?
        /// More cards stacked up behind the incoming one.
        var backlog: Int
        /// Who passes to this seat. Empty for the dealer, who draws from the deck.
        var from: String
        /// Who this seat passes to. Empty when their cards go to the discard pile.
        var to: String
        /// This seat draws from the deck.
        var dealing: Bool
        /// Four of a kind in hand.
        var canGrab: Bool
        var grabbed: Bool
        var myMs: Int?
        /// Cards this seat has passed this round.
        var passes: Int
    }

    enum Action: Codable, Equatable {
        /// Pick up the incoming card and pass this one on (it can be the incoming card itself).
        case pass(PlayingCard)
        /// Take a spoon. `ms` is the reaction time this phone measured since the spoon count dropped.
        case grab(round: Int, ms: Int)
        case timeUp(Int)
        case skipWaiting
        /// Host: on from the Spoon Cam to the next deal, or to the finale.
        case next(Int)
        /// One phone with a real deck: this seat was left without a spoon.
        case lost(Int)
        case again
    }

    /// The letters you collect. Spell it all and you lose.
    static let word = ["S", "P", "O", "O", "N", "S"]
    static let handSize = 4
    /// Seconds the grab stays open after the first spoon goes, before stragglers count as asleep.
    static let grabSeconds = 12
    /// A loser this close (in thousandths of a second) to a spoon gets a photo finish.
    static let photoGap = 60
    /// A reported reaction time is never more than this.
    static let maxMs = 60_000

    var game: PartyGame { .spoons }
    let players: [String]
    let companion: Bool
    private(set) var phase = Phase.play
    private(set) var round = 0
    private(set) var letters: [Int]
    private(set) var hands: [[PlayingCard]]
    /// Cards passed to each seat, waiting to be picked up, oldest first.
    private(set) var queues: [[PlayingCard]]
    /// The deck the dealer draws from. The top card is the last one.
    private(set) var pile: [PlayingCard] = []
    private(set) var discard: [PlayingCard] = []
    private(set) var dealer = 0
    /// Seats dealt in this round.
    private(set) var inRound: [Int] = []
    private(set) var spoons = 0
    /// Reaction times by seat, for everyone who grabbed this round.
    private(set) var grabs: [Int: Int] = [:]
    /// Seats in the order their grabs arrived.
    private var grabOrder: [Int] = []
    private(set) var claimer: Int?
    private var grabStarted = Date()
    private var passCounts: [Int]
    private(set) var recap: Recap?
    private(set) var losers: [Int] = []
    private(set) var early = false
    private var gamesPlayed = 0
    private var dealt = 0
    private var away: Set<Int> = []

    init?(players: [String], content: ContentStore, settings: PartySettings) {
        guard players.count >= PartyGame.spoons.minPlayers, players.count <= PartyGame.maxPlayers else { return nil }
        self.players = players
        self.companion = settings.onePhone
        self.letters = Array(repeating: 0, count: players.count)
        self.hands = Array(repeating: [], count: players.count)
        self.queues = Array(repeating: [], count: players.count)
        self.passCounts = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// Everyone dealt in this round who is still here.
    private var active: [Int] {
        inRound.filter { !away.contains($0) }
    }

    /// Every card in the game: in hands, stacked up between players, in the deck and on the discard pile.
    var totalCards: Int {
        pile.count + discard.count + hands.reduce(0) { $0 + $1.count } + queues.reduce(0) { $0 + $1.count }
    }

    static func isSet(_ hand: [PlayingCard]) -> Bool {
        guard hand.count == handSize, let first = hand.first else { return false }
        return hand.allSatisfy { $0.rank == first.rank }
    }

    // MARK: The circle

    /// The seat drawing from the deck: the dealer, or the next player still here.
    private var head: Int? {
        let list = active
        guard let first = list.first else { return nil }
        if list.contains(dealer) { return dealer }
        return list.first(where: { $0 > dealer }) ?? first
    }

    /// Who this seat passes to, or nil when their cards go to the discard pile.
    private func next(after seat: Int) -> Int? {
        let list = active
        guard list.count > 1, let start = head else { return nil }
        let following = list.first(where: { $0 > seat }) ?? list[0]
        return following == start ? nil : following
    }

    /// Who passes to this seat, or nil for the dealer.
    private func previous(before seat: Int) -> Int? {
        let list = active
        guard list.count > 1, let start = head, seat != start, let last = list.last else { return nil }
        return list.last(where: { $0 < seat }) ?? last
    }

    private func incoming(for seat: Int) -> PlayingCard? {
        guard !companion, phase == .play || phase == .grab, active.contains(seat) else { return nil }
        if seat == head {
            return pile.last
        }
        return queues[seat].first
    }

    /// The deck ran out: the discard pile is shuffled into a new one.
    private func refill() {
        if pile.isEmpty && !discard.isEmpty {
            pile = discard.shuffled()
            discard = []
        }
    }

    /// After someone leaves or comes back: cards stacked up for players no longer in the circle,
    /// or for the one now drawing from the deck, go to the discard pile so nothing gets stuck.
    private func tidyQueues() {
        let here = active
        let start = head
        for seat in seats where !here.contains(seat) || seat == start {
            if !queues[seat].isEmpty {
                discard += queues[seat]
                queues[seat] = []
            }
        }
        refill()
    }

    // MARK: Rounds

    private func startRound() {
        let here = seats.filter { !away.contains($0) }
        guard here.count >= 2 else {
            endGame(early: true)
            return
        }
        round += 1
        inRound = here
        dealer = here[dealt % here.count]
        dealt += 1
        spoons = here.count - 1
        grabs = [:]
        grabOrder = []
        claimer = nil
        recap = nil
        passCounts = Array(repeating: 0, count: players.count)
        hands = Array(repeating: [], count: players.count)
        queues = Array(repeating: [], count: players.count)
        discard = []
        pile = []
        if !companion {
            var deck = PlayingCard.shuffled()
            for seat in here {
                hands[seat] = Array(deck.prefix(SpoonsRules.handSize))
                deck.removeFirst(SpoonsRules.handSize)
            }
            pile = deck
        }
        phase = .play
    }

    private func passCard(_ card: PlayingCard, from seat: Int) {
        guard !companion, phase == .play || phase == .grab, active.contains(seat),
              let picked = incoming(for: seat) else { return }
        var hand = hands[seat]
        if card != picked {
            guard let index = hand.firstIndex(of: card) else { return }
            hand[index] = picked
        }
        if seat == head {
            pile.removeLast()
        } else {
            queues[seat].removeFirst()
        }
        hands[seat] = hand
        if let to = next(after: seat) {
            queues[to].append(card)
        } else {
            discard.append(card)
        }
        passCounts[seat] += 1
        refill()
    }

    private func grab(seat: Int, number: Int, ms: Int) {
        guard !companion, number == round, active.contains(seat) else { return }
        switch phase {
        case .play:
            // The first spoon is a claim, not a race: it needs four of a kind.
            guard SpoonsRules.isSet(hands[seat]) else { return }
            phase = .grab
            grabStarted = Date()
            claimer = seat
            grabs[seat] = 0
            grabOrder = [seat]
        case .grab:
            guard grabs[seat] == nil else { return }
            // Someone who made four of a kind too was never reacting to anything.
            grabs[seat] = SpoonsRules.isSet(hands[seat]) ? 0 : min(max(0, ms), SpoonsRules.maxMs)
            grabOrder.append(seat)
        case .result, .over:
            return
        }
        if active.allSatisfy({ grabs[$0] != nil }) {
            finishRound()
        }
    }

    /// Everyone grabbed, or time ran out: rank by the times each phone measured.
    private func finishRound() {
        let here = active
        let arrived: [Int] = grabOrder.filter { here.contains($0) && grabs[$0] != nil }
        var ranked = arrived
        ranked.sort { a, b in
            let x = grabs[a] ?? Int.max
            let y = grabs[b] ?? Int.max
            if x != y { return x < y }
            return (arrived.firstIndex(of: a) ?? 0) < (arrived.firstIndex(of: b) ?? 0)
        }
        let missing: [Int] = here.filter { grabs[$0] == nil }
        let keep = min(spoons, ranked.count)
        let lost: [Int] = Array(ranked.dropFirst(keep)) + missing

        var given: [String] = []
        for seat in lost {
            given.append(SpoonsRules.word[min(letters[seat], SpoonsRules.word.count - 1)])
            letters[seat] = min(letters[seat] + 1, SpoonsRules.word.count)
        }

        var photo = false
        if lost.count == 1, let loser = lost.first, let slow = grabs[loser], keep > 0, keep <= ranked.count,
           let fast = grabs[ranked[keep - 1]], slow - fast <= SpoonsRules.photoGap {
            photo = true
        }

        var bottleneck = ""
        var backlog = 0
        for seat in here where queues[seat].count > backlog {
            backlog = queues[seat].count
            bottleneck = players[seat]
        }
        if backlog < 3 {
            bottleneck = ""
            backlog = 0
        }

        let rows: [Grab] = (ranked + missing).map { seat in
            Grab(seat: seat, name: players[seat], ms: grabs[seat], claimed: seat == claimer, spoon: !lost.contains(seat))
        }
        var set: [PlayingCard] = []
        if let first = claimer, hands.indices.contains(first) {
            set = hands[first]
        }
        recap = Recap(
            round: round,
            grabs: rows,
            losers: lost,
            loserNames: lost.map { players[$0] },
            letters: given,
            claimer: claimer.map { players[$0] } ?? "",
            set: set,
            photo: photo,
            bottleneck: bottleneck,
            backlog: backlog,
            companion: false
        )
        phase = .result
    }

    /// One phone: the group says who was left without a spoon.
    private func loseCompanion(_ seat: Int) {
        let letter = SpoonsRules.word[min(letters[seat], SpoonsRules.word.count - 1)]
        letters[seat] = min(letters[seat] + 1, SpoonsRules.word.count)
        recap = Recap(
            round: round,
            grabs: [],
            losers: [seat],
            loserNames: [players[seat]],
            letters: [letter],
            claimer: "",
            set: [],
            photo: false,
            bottleneck: "",
            backlog: 0,
            companion: true
        )
        phase = .result
    }

    private var anySpelled: Bool {
        letters.contains { $0 >= SpoonsRules.word.count }
    }

    /// The finale. Whoever spelled the word loses; ended early, whoever has the most letters.
    private func endGame(early: Bool) {
        let spelled = seats.filter { letters[$0] >= SpoonsRules.word.count }
        if !spelled.isEmpty {
            losers = spelled
            self.early = false
        } else {
            let top = letters.max() ?? 0
            losers = top > 0 ? seats.filter { letters[$0] == top } : []
            self.early = early
        }
        phase = .over
    }

    // MARK: PartyRules

    func isWaiting(for seat: Int) -> Bool {
        guard !companion, seats.contains(seat), active.contains(seat) else { return false }
        switch phase {
        case .play: return true
        case .grab: return grabs[seat] == nil
        case .result, .over: return false
        }
    }

    func stepTitle(for seat: Int) -> String {
        companion ? "" : L("spoons.step.hand")
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        guard seats.contains(seat) else { return }
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        guard !companion, phase == .play || phase == .grab else { return }
        if active.count < 2 {
            endGame(early: true)
            return
        }
        tidyQueues()
        if phase == .grab && active.allSatisfy({ grabs[$0] != nil }) {
            finishRound()
        }
    }

    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A grab in progress is called off with no letter; the letters already
    /// given stand, and the most letters takes the punishment.
    func finishNow() {
        guard canFinish else { return }
        endGame(early: true)
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .pass(card):
            passCard(card, from: seat)
        case let .grab(number, ms):
            grab(seat: seat, number: number, ms: ms)
        case let .timeUp(number):
            guard host, !companion, phase == .grab, number == round,
                  Date().timeIntervalSince(grabStarted) >= Double(SpoonsRules.grabSeconds) - 1 else { return }
            finishRound()
        case .skipWaiting:
            guard host, !companion, phase == .grab else { return }
            finishRound()
        case let .next(number):
            guard host, phase == .result, number == round else { return }
            if anySpelled {
                endGame(early: false)
            } else {
                startRound()
            }
        case let .lost(target):
            guard host, companion, phase == .play, active.contains(target) else { return }
            loseCompanion(target)
        case .again:
            guard host, phase == .over else { return }
            gamesPlayed += 1
            letters = Array(repeating: 0, count: players.count)
            losers = []
            early = false
            recap = nil
            round = 0
            startRound()
        }
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let player = seats.contains(seat)
        let live = phase == .play || phase == .grab
        let here = active
        let start = head
        let inPlay = player && !companion && live && here.contains(seat)
        let card: PlayingCard? = inPlay ? incoming(for: seat) : nil
        let dealing = inPlay && seat == start
        let queued = player ? queues[seat].count : 0
        let backlog = dealing ? 0 : max(0, queued - (card == nil ? 0 : 1))
        var from = ""
        var to = ""
        if inPlay {
            if let before = previous(before: seat) {
                from = players[before]
            }
            if let after = next(after: seat) {
                to = players[after]
            }
        }
        let left: Int
        switch phase {
        case .play: left = spoons
        case .grab: left = max(0, spoons - grabs.count)
        case .result, .over: left = 0
        }
        let people: [Person] = seats.map { index in
            Person(
                seat: index,
                name: players[index],
                letters: letters[index],
                waiting: live && !companion && index != start ? queues[index].count : 0,
                dealer: index == dealer,
                away: away.contains(index),
                playing: inRound.contains(index)
            )
        }
        return View(
            phase: phase,
            round: round,
            companion: companion,
            word: SpoonsRules.word,
            people: people,
            spoons: spoons,
            spoonsLeft: left,
            dealer: players.indices.contains(dealer) ? players[dealer] : "",
            pile: pile.count,
            recap: recap,
            losers: losers.map { players[$0] },
            early: early,
            grabSeconds: SpoonsRules.grabSeconds,
            games: gamesPlayed,
            waitingFor: phase == .grab ? here.filter { grabs[$0] == nil }.map { players[$0] } : [],
            seat: seat,
            inPlay: inPlay,
            hand: inPlay ? hands[seat] : [],
            incoming: card,
            backlog: backlog,
            from: from,
            to: to,
            dealing: dealing,
            canGrab: inPlay && SpoonsRules.isSet(hands[seat]),
            grabbed: player && grabs[seat] != nil,
            myMs: player ? grabs[seat] : nil,
            passes: player ? passCounts[seat] : 0
        )
    }

    /// A pretend player: grabs the moment it can, otherwise keeps its most common rank and passes the rest.
    static func bot(_ view: View) -> Action? {
        guard view.seat >= 0, !view.companion else { return nil }
        switch view.phase {
        case .play:
            guard view.inPlay else { return nil }
            if view.canGrab {
                return .grab(round: view.round, ms: 0)
            }
            guard let card = botPass(view) else { return nil }
            return .pass(card)
        case .grab:
            guard view.inPlay, !view.grabbed else { return nil }
            if view.canGrab {
                return .grab(round: view.round, ms: 0)
            }
            // A made-up reaction time, different for every seat and round.
            let ms = 220 + (view.seat * 7919 + view.round * 4241) % 1400
            return .grab(round: view.round, ms: ms)
        case .result:
            return view.seat == 0 ? .next(view.round) : nil
        case .over:
            return nil
        }
    }

    private static func botPass(_ view: View) -> PlayingCard? {
        guard let picked = view.incoming else { return nil }
        let cards = view.hand + [picked]
        var counts: [Int: Int] = [:]
        for card in cards {
            counts[card.rank, default: 0] += 1
        }
        let top = counts.values.max() ?? 0
        let tied: [Int] = counts.filter { $0.value == top }.map { $0.key }.sorted()
        // Two pairs: which one to chase changes now and then, so two bots never hoard forever.
        let keep = tied.isEmpty ? picked.rank : tied[(view.passes / 6) % tied.count]
        // The card we hold fewest of goes, the new card first when it doesn't help.
        let options: [PlayingCard] = cards.reversed().filter { $0.rank != keep }
        let best = options.min { (counts[$0.rank] ?? 0) < (counts[$1.rank] ?? 0) }
        return best ?? picked
    }
}

// MARK: Night Awards

extension NightResult {
    /// Spoons: whoever spelled the word (or had the most letters) loses; the fewest letters win.
    static func spoons(_ view: SpoonsRules.View) -> NightResult {
        var result = NightResult(game: "party.spoons", players: view.people.map { $0.name })
        guard !view.losers.isEmpty else { return result }
        result.losers = view.losers
        let others = view.people.filter { !view.losers.contains($0.name) }
        if let low = others.map({ $0.letters }).min() {
            result.winners = others.filter { $0.letters == low }.map { $0.name }
        }
        return result
    }
}

// MARK: Screen

struct SpoonsScreen: View {
    let view: SpoonsRules.View
    let ctx: PartyContext
    /// When this phone first showed the spoon count drop, and for which round.
    @State private var grabSeenAt = Date()
    @State private var grabSeenRound = 0
    /// "Not yet": a tap on the spoons without four of a kind.
    @State private var nudge = false
    @State private var shake: CGFloat = 0
    @Environment(\.partyOnTV) private var onTV

    /// A real big screen, which nobody can scroll.
    private var stage: Bool { onTV && ctx.seat < 0 }
    private var accent: Color { PartyGame.spoons.accent }
    private var accent2: Color { PartyGame.spoons.accent2 }
    private var cardWidth: CGFloat { 56 }

    private func send(_ action: SpoonsRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    var body: some View {
        PartyPage(game: .spoons, kicker: kicker) {
            switch view.phase {
            case .play, .grab:
                if view.companion {
                    companionStage
                } else if view.inPlay {
                    handStage
                } else {
                    tableStage
                }
            case .result:
                resultStage
            case .over:
                overStage
            }
        }
        .partySuspense(view.phase == .over ? "spoons-over-\(view.games)" : nil, game: .spoons, title: L("spoons.suspense"), bad: !view.losers.isEmpty)
        .onAppear {
            noteGrab()
        }
        .onChange(of: grabKey) { _, _ in
            noteGrab()
        }
        .onChange(of: view.phase) { before, now in
            react(before, now)
        }
        .partyClock(key: "spoons-clock-" + grabKey, seconds: clockSeconds) {
            send(.timeUp(view.round))
        }
    }

    private var kicker: String {
        switch view.phase {
        case .over: return L("spoons.kicker.over")
        default: return L("spoons.kicker.round", ["n": String(view.round)])
        }
    }

    private var grabKey: String {
        view.phase.rawValue + "-" + String(view.round)
    }

    /// Only the host's own phone runs the grab clock: never on one phone, a TV, or in the UI walkthrough.
    private var clockSeconds: Int {
        guard view.phase == .grab, !view.companion, ctx.isHost, !ctx.pass, !onTV, !AppModel.isUITest else { return 0 }
        return view.grabSeconds
    }

    /// The moment this screen lost a spoon. Every reaction is timed from here, on this phone.
    private func noteGrab() {
        guard view.phase == .grab, grabSeenRound != view.round else { return }
        grabSeenRound = view.round
        grabSeenAt = Date()
    }

    private func react(_ before: SpoonsRules.Phase, _ now: SpoonsRules.Phase) {
        guard !onTV else { return }
        switch now {
        case .grab:
            // The quiet moment: no sound, no flash. The room has to notice by itself.
            break
        case .result:
            if let recap = view.recap, recap.losers.contains(view.seat) {
                PartyFX.play(.lose)
            } else {
                PartyFX.play(.land)
            }
        case .play:
            if before == .result || before == .over {
                PartyFX.sound("whoosh")
            }
        case .over:
            break
        }
    }

    private func grab() {
        switch view.phase {
        case .play:
            guard view.canGrab else {
                PartyFX.warn()
                withAnimation(.linear(duration: 0.35)) {
                    shake += 1
                }
                nudge = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                    nudge = false
                }
                return
            }
            PartyFX.tap()
            send(.grab(round: view.round, ms: 0))
        case .grab:
            guard !view.grabbed else { return }
            var ms = 0
            if !view.canGrab && grabSeenRound == view.round {
                ms = Int((Date().timeIntervalSince(grabSeenAt) * 1000).rounded())
            }
            PartyFX.tap()
            send(.grab(round: view.round, ms: ms))
        case .result, .over:
            break
        }
    }

    private func pass(_ card: PlayingCard) {
        guard view.incoming != nil else { return }
        PartyFX.sound("flip")
        PartyFX.tap()
        send(.pass(card))
    }

    private func seconds(_ ms: Int) -> String {
        L("spoons.seconds", ["n": String(format: "%.2f", Double(ms) / 1000)])
    }

    private func spelled(_ count: Int) -> String {
        view.word.prefix(max(0, count)).joined()
    }

    private func letters(of seat: Int) -> Int {
        view.people.first(where: { $0.seat == seat })?.letters ?? 0
    }

    // MARK: Pieces

    private func spoonTray(size: CGFloat) -> some View {
        let total = max(0, view.spoons)
        let scaled = total > 7 ? size * 0.72 : size
        return HStack(spacing: scaled * 0.22) {
            ForEach(0..<total, id: \.self) { index in
                SpoonsSpoon(gone: index >= view.spoonsLeft, color: accent2, size: scaled)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.easeOut(duration: 0.35), value: view.spoonsLeft)
        .accessibilityHidden(true)
    }

    private func letterTiles(_ count: Int, size: CGFloat) -> some View {
        HStack(spacing: size * 0.14) {
            ForEach(Array(view.word.enumerated()), id: \.offset) { item in
                let on = item.offset < count
                let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                Text(item.element)
                    .font(Theme.rounded(size * 0.58, .black))
                    .foregroundStyle(on ? Color.white : Color.white.opacity(0.28))
                    .frame(width: size, height: size)
                    .background(shape.fill(on ? Theme.danger : Color.white.opacity(0.06)))
                    .overlay(shape.strokeBorder(on ? Theme.ink : Color.white.opacity(0.22), lineWidth: on ? 2.5 : 1.5))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("spoons.letters.a11y", ["word": spelled(count), "n": String(count)]))
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(Theme.rounded(10.5, .black))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(color))
            .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 1.5))
            .lineLimit(1)
            .fixedSize()
    }

    private var board: some View {
        let live = view.phase == .play || view.phase == .grab
        return VStack(spacing: 6) {
            ForEach(view.people) { person in
                boardRow(person, live: live)
            }
        }
        .accessibilityIdentifier("spoons-board")
    }

    private func boardRow(_ person: SpoonsRules.Person, live: Bool) -> some View {
        let me = person.seat == view.seat
        return HStack(spacing: 8) {
            Text(person.name)
                .font(Theme.rounded(stage ? 18 : 15, .heavy))
                .strikethrough(person.away)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .opacity(person.away ? 0.5 : 1)
            if me {
                tag(L("spoons.you"), Color.white)
            }
            if live && person.dealer {
                tag(L("spoons.dealer"), Theme.gold)
            }
            Spacer(minLength: 0)
            if live && !view.companion && person.waiting >= 2 {
                Text(L("spoons.waiting", ["n": String(person.waiting)]))
                    .font(Theme.rounded(12, .black))
                    .foregroundStyle(person.waiting >= 4 ? Theme.danger : Theme.gold)
                    .lineLimit(1)
                    .fixedSize()
            }
            letterTiles(person.letters, size: stage ? 28 : 21)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .sticker(me ? accent : Theme.surface2, radius: 14, depth: 3, line: 2.5)
        .padding(.bottom, 3)
    }

    // MARK: Your hand

    @ViewBuilder
    private var handStage: some View {
        grabButton
        HStack(spacing: 10) {
            Text(L("spoons.yourLetters"))
                .font(Theme.rounded(13, .black))
                .foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            letterTiles(letters(of: view.seat), size: 28)
        }
        statusLine
        handRow
        passHint
        if view.phase == .grab && view.grabbed {
            grabClock
            if ctx.isHost && !ctx.pass {
                PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
            }
        }
        PartySection(L("spoons.table"))
        board
    }

    /// The spoons are the button. Tapping them without four of a kind (before anyone else) does nothing.
    private var grabButton: some View {
        Button {
            grab()
        } label: {
            VStack(spacing: 10) {
                spoonTray(size: 46)
                Text(grabLabel)
                    .font(Theme.rounded(15, .black))
                    .foregroundStyle(view.grabbed ? Theme.gold : Color.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 10)
            .sticker(Theme.surface2, radius: 24, depth: 5)
            .padding(.bottom, 5)
        }
        .buttonStyle(.plain)
        .modifier(SpoonsShake(travel: shake))
        .disabled(view.grabbed)
        .accessibilityLabel(L("spoons.grab.a11y", ["n": String(view.spoonsLeft)]))
        .accessibilityIdentifier("spoons-grab")
    }

    private var grabLabel: String {
        if view.grabbed { return L("spoons.grab.got") }
        if nudge { return L("spoons.grab.notYet") }
        return L("spoons.grab")
    }

    @ViewBuilder
    private var statusLine: some View {
        if view.canGrab && !view.grabbed {
            Label(L("spoons.set"), glyph: "hand-raised", size: 18)
                .font(Theme.rounded(16, .black))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .sticker(Theme.gold, radius: 16, depth: 3, line: 2.5)
                .padding(.bottom, 3)
                .accessibilityIdentifier("spoons-set")
        }
    }

    private var handRow: some View {
        HStack(alignment: .bottom, spacing: 7) {
            ForEach(view.hand) { card in
                Button {
                    pass(card)
                } label: {
                    PlayingCardView(card: card, width: cardWidth, back: accent, back2: accent2)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("spoons-card-" + card.id)
            }
            Rectangle()
                .fill(Color.white.opacity(0.25))
                .frame(width: 2, height: cardWidth * 1.2)
            incomingSlot
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .animation(.spring(response: 0.3, dampingFraction: 0.78), value: view.hand)
        .animation(.spring(response: 0.3, dampingFraction: 0.78), value: view.incoming)
    }

    private var incomingSlot: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: cardWidth * 0.14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    .frame(width: cardWidth, height: cardWidth * 1.4)
                if let card = view.incoming {
                    Button {
                        pass(card)
                    } label: {
                        PlayingCardView(card: card, width: cardWidth, back: accent, back2: accent2, selected: true)
                    }
                    .buttonStyle(.plain)
                    .id(card.id)
                    .transition(AnyTransition.asymmetric(
                        insertion: AnyTransition.move(edge: .trailing).combined(with: AnyTransition.opacity),
                        removal: AnyTransition.opacity
                    ))
                    .accessibilityIdentifier("spoons-incoming")
                }
            }
            Text(slotLabel)
                .font(Theme.rounded(11, .black))
                .foregroundStyle(view.backlog >= 3 ? Theme.danger : Theme.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: cardWidth + 12)
        }
    }

    private var slotLabel: String {
        if view.backlog > 0 { return L("spoons.backlog", ["n": String(view.backlog)]) }
        if view.dealing { return L("spoons.pile", ["n": String(view.pile)]) }
        return L("spoons.new")
    }

    private var passHint: some View {
        let text: String
        if view.incoming == nil {
            text = view.dealing ? L("spoons.hint.empty") : L("spoons.hint.wait", ["name": view.from])
        } else if view.to.isEmpty {
            text = L("spoons.hint.discard")
        } else {
            text = L("spoons.hint.pass", ["name": view.to])
        }
        return Label(text, glyph: "tap", size: 16)
            .font(Theme.rounded(15, .heavy))
            .foregroundStyle(Theme.gold)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("spoons-hint")
    }

    @ViewBuilder
    private var grabClock: some View {
        if !AppModel.isUITest && !ctx.pass {
            PartyClockBar(limit: view.grabSeconds, startedAt: grabSeenAt, color: accent2)
        }
    }

    // MARK: The table (a TV, or a phone that sits this round out)

    /// The same line for the deal and the grab, so the shared screen never gives the grab away.
    private var tableLine: String? {
        HostSays("spoons.deal", ["name": view.dealer], salt: String(view.round) + "-" + String(view.games))
    }

    @ViewBuilder
    private var tableStage: some View {
        VStack(spacing: 12) {
            spoonTray(size: stage ? 74 : 56)
            Text(L("spoons.table.count", ["n": String(view.spoonsLeft)]))
                .font(Theme.rounded(stage ? 22 : 17, .black))
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .sticker(Theme.surface2, radius: 26, depth: 6)
        .padding(.bottom, 6)
        HostLine(text: tableLine)
        if view.phase == .grab && ctx.isHost && !ctx.pass && !onTV {
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
        board
        if ctx.seat >= 0 {
            PartyNote(L("spoons.sittingOut"))
        } else {
            Label(L("spoons.cue.table"), glyph: "phone", size: stage ? 20 : 16)
                .font(Theme.rounded(stage ? 19 : 15, .heavy))
                .foregroundStyle(Theme.gold)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: The Spoon Cam

    @ViewBuilder
    private var resultStage: some View {
        if let recap = view.recap {
            resultBanner(recap)
            HostLine(text: resultLine(recap))
            if !recap.companion {
                if !recap.set.isEmpty {
                    setRow(recap)
                }
                spoonCam(recap)
            }
        }
        if !stage {
            PartySection(L("spoons.table"))
            board
        }
        nextButton
    }

    private func resultBanner(_ recap: SpoonsRules.Recap) -> some View {
        let title: String
        let detail: String
        if recap.losers.isEmpty {
            title = L("spoons.result.nobody")
            detail = L("spoons.result.nobody.detail")
        } else {
            title = L("spoons.result.title", ["name": PartyNames.list(recap.loserNames)])
            detail = L("spoons.result.detail", ["letter": recap.letters.joined(separator: ", ")])
        }
        return PartyBanner(title: title, detail: detail, color: recap.losers.isEmpty ? accent : Theme.danger, icon: PartyGame.spoons.icon)
            .id("spoons-result-" + String(recap.round) + "-" + String(view.games))
    }

    /// The Host on the grab: the loser, a photo finish, someone asleep, or the bottleneck.
    private func resultLine(_ recap: SpoonsRules.Recap) -> String? {
        let salt = String(view.round) + "-" + String(view.games)
        guard let loser = recap.losers.first, let name = recap.loserNames.first else {
            return HostSays("spoons.nobody", [:], salt: salt)
        }
        let count = letters(of: loser)
        let values: [String: String] = [
            "name": name,
            "letter": recap.letters.first ?? "",
            "word": spelled(count),
        ]
        if count >= view.word.count {
            return HostSays("spoons.out", values, salt: salt)
        }
        if recap.photo, let edge = recap.grabs.last(where: { $0.spoon }) {
            return HostSays("spoons.photo", ["name": name, "other": edge.name], salt: salt)
        }
        if count == view.word.count - 1 {
            return HostSays("spoons.danger", values, salt: salt)
        }
        if !recap.companion {
            let mine = recap.grabs.first(where: { $0.seat == loser })
            if let ms = mine?.ms {
                if ms >= 3000 {
                    var slow = values
                    slow["time"] = seconds(ms)
                    return HostSays("spoons.slow", slow, salt: salt)
                }
            } else {
                return HostSays("spoons.asleep", values, salt: salt)
            }
            if !recap.bottleneck.isEmpty {
                return HostSays("spoons.bottleneck", ["name": recap.bottleneck, "n": String(recap.backlog)], salt: salt)
            }
        }
        return HostSays("spoons.letter", values, salt: salt)
    }

    private func setRow(_ recap: SpoonsRules.Recap) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("spoons.cam.set", ["name": recap.claimer, "rank": recap.set.first?.rankTitle ?? ""]))
                .font(Theme.rounded(stage ? 17 : 14, .heavy))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(recap.set) { card in
                    PlayingCardView(card: card, width: stage ? 54 : 42, back: accent, back2: accent2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }

    private func spoonCam(_ recap: SpoonsRules.Recap) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(L("spoons.cam"), glyph: "video", size: 16)
                .font(Theme.rounded(13, .black))
                .foregroundStyle(Theme.muted)
            ForEach(Array(recap.grabs.enumerated()), id: \.element.id) { item in
                camRow(item.element, place: item.offset + 1, photo: recap.photo)
                    .partyPop(delay: 0.15 * Double(item.offset))
            }
        }
        .accessibilityIdentifier("spoons-cam")
    }

    private func camRow(_ grab: SpoonsRules.Grab, place: Int, photo: Bool) -> some View {
        let lost = !grab.spoon
        let time: String
        if grab.claimed {
            time = L("spoons.cam.claimed")
        } else if let ms = grab.ms {
            time = seconds(ms)
        } else {
            time = L("spoons.cam.none")
        }
        return HStack(spacing: 10) {
            Text(String(place))
                .font(Theme.rounded(14, .black))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(0.15)))
            Text(grab.name)
                .font(Theme.rounded(stage ? 19 : 16, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if grab.claimed {
                tag(L("spoons.cam.first"), Theme.gold)
            }
            if lost && photo {
                tag(L("spoons.cam.photo"), Theme.paper)
            }
            Spacer(minLength: 0)
            Text(time)
                .font(Theme.rounded(stage ? 22 : 18, .black))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .sticker(lost ? Theme.danger : Theme.surface2, radius: 14, depth: 3, line: 2.5)
        .padding(.bottom, 3)
    }

    @ViewBuilder
    private var nextButton: some View {
        if ctx.isHost && !onTV {
            let finale = view.people.contains { $0.letters >= view.word.count }
            Button(L(finale ? "spoons.finale" : "spoons.next")) {
                PartyFX.sound("whoosh")
                PartyFX.tap()
                send(.next(view.round))
            }
            .buttonStyle(BigButtonStyle.color(finale ? Theme.danger : accent))
            .accessibilityIdentifier("spoons-next")
        } else if !onTV && !ctx.pass {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    // MARK: One phone, a real deck

    private var companionChoices: [PartyChoice] {
        view.people.filter { $0.playing && !$0.away }.map { PartyChoice(seat: $0.seat, name: $0.name) }
    }

    @ViewBuilder
    private var companionStage: some View {
        PartyHeadline(L("spoons.real.title"), detail: L("spoons.real.detail", ["n": String(view.spoons), "name": view.dealer]))
        spoonTray(size: 56)
            .padding(.vertical, 16)
            .sticker(Theme.surface2, radius: 24, depth: 5)
            .padding(.bottom, 5)
        HostLine(text: HostSays("spoons.real", ["name": view.dealer], salt: String(view.round) + "-" + String(view.games)))
        VStack(alignment: .leading, spacing: 8) {
            ForEach(["spoons.real.tip1", "spoons.real.tip2", "spoons.real.tip3"], id: \.self) { key in
                Label(L(key), glyph: "check", size: 16)
                    .font(Theme.rounded(14, .semibold))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if ctx.isHost {
            PartySection(L("spoons.real.who"))
            PartyPicker(choices: companionChoices, accent: accent, confirmKey: "spoons.real.confirm") { seat in
                PartyFX.play(.strike)
                send(.lost(seat))
            }
            .id("spoons-pick-" + String(view.round) + "-" + String(view.games))
        }
        PartySection(L("spoons.table"))
        board
    }

    // MARK: The finale

    private var overTitle: String {
        let names = PartyNames.list(view.losers)
        if view.losers.isEmpty { return L("spoons.over.clean") }
        if view.early { return L("spoons.over.early", ["name": names]) }
        return L("spoons.over.title", ["name": names])
    }

    private var overDetail: String {
        if view.losers.isEmpty { return L("spoons.over.clean.detail") }
        if view.early { return L("spoons.over.early.detail") }
        return L("spoons.over.detail")
    }

    private var overLine: String? {
        let names = PartyNames.list(view.losers)
        let moment = view.losers.isEmpty ? "spoons.end.clean" : (view.early ? "spoons.end.early" : "spoons.end")
        return HostSays(moment, ["name": names], salt: names + String(view.games))
    }

    private var overBanner: some View {
        VStack(spacing: 12) {
            StickerIcon(name: PartyGame.spoons.icon, size: stage ? 120 : 100)
                .partyPop()
            letterTiles(view.losers.isEmpty ? 0 : view.word.count, size: stage ? 54 : 42)
                .partyPop(delay: 0.3, slam: true)
            Text(overTitle)
                .font(Theme.rounded(stage ? 36 : 30, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("spoons-loser")
            Text(overDetail)
                .font(Theme.rounded(15, .bold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var overStage: some View {
        overBanner
        HostLine(text: overLine, delay: 0.5)
        PartySection(L("spoons.final.letters"))
        board
        if !view.losers.isEmpty {
            PunishmentCard(
                loser: PartyNames.list(view.losers),
                stakes: ctx.stakes,
                game: PartyGame.spoons.title,
                canRecord: !onTV,
                shared: ctx.forfeit,
                draw: ctx.setForfeit,
                drawer: ctx.hostName
            )
        }
        if !onTV {
            NightAwardsButton(result: NightResult.spoons(view))
        }
        if ctx.isHost && !onTV {
            PartyAgainButtons(ctx: ctx, accent: accent, again: PartyCoder.encode(SpoonsRules.Action.again))
        } else if !onTV && !ctx.pass {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}

/// One spoon on the table, drawn as a sticker. A taken spoon leaves a dashed outline.
private struct SpoonsSpoon: View {
    let gone: Bool
    let color: Color
    let size: CGFloat

    var body: some View {
        let width = size * 0.45
        let dash = StrokeStyle(lineWidth: 2, dash: [4, 3])
        VStack(spacing: -size * 0.05) {
            if gone {
                Ellipse()
                    .strokeBorder(Color.white.opacity(0.35), style: dash)
                    .frame(width: width, height: size * 0.42)
                Capsule()
                    .strokeBorder(Color.white.opacity(0.35), style: dash)
                    .frame(width: width * 0.36, height: size * 0.62)
            } else {
                StickerPlate(shape: Ellipse(), fill: AnyShapeStyle(color), depth: 3, line: 2.5)
                    .frame(width: width, height: size * 0.42)
                    .overlay(alignment: .topLeading) {
                        Ellipse()
                            .fill(Color.white.opacity(0.7))
                            .frame(width: width * 0.22, height: size * 0.12)
                            .offset(x: width * 0.2, y: size * 0.07)
                    }
                    .zIndex(1)
                StickerPlate(shape: Capsule(), fill: AnyShapeStyle(color), depth: 3, line: 2.5)
                    .frame(width: width * 0.36, height: size * 0.62)
            }
        }
        .frame(width: width, height: size)
        .scaleEffect(gone ? 0.92 : 1)
    }
}

/// A quick side to side shake, for a grab that isn't allowed yet.
private struct SpoonsShake: GeometryEffect {
    var travel: CGFloat

    var animatableData: CGFloat {
        get { travel }
        set { travel = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(travel * .pi * 4), y: 0))
    }
}
