import Foundation
import Observation

// The rules of the game. No UI code in here, so it can be unit tested.
// preview/index.html contains the same logic in JavaScript; keep the two in step.

struct PlayerState: Identifiable, Equatable {
    let id: Int
    let name: String
    var strikes = 0
    var fingers = 5
    var done = 0
    var skipped = 0
    var hardDone = 0
    var votesLost = 0
    var rulesBroken = 0
    var blownUp = 0
}

struct GameCard: Equatable {
    let card: Card
    let deckID: String
}

struct TextSegment: Identifiable, Equatable {
    let id: Int
    let text: String
    let isName: Bool
}

struct ActiveRule: Identifiable, Equatable {
    let id: Int
    let text: String
    let owner: Int
}

struct GameSettings: Equatable {
    var heat: Heat = .rising
    var strikeLimit = 10
    var groupCards = true
    var blockedTags: Set<String> = []
}

struct Award: Identifiable, Equatable {
    enum Kind: String {
        case fearless, chicken, clean, daredevil, target, outlaw, bomb
    }
    let kind: Kind
    let playerName: String
    let count: Int
    var id: String { kind.rawValue }
}

@Observable
final class GameEngine {
    let mode: GameMode
    let deckIDs: [String]
    let settings: GameSettings
    let groupDeckID: String?

    private(set) var players: [PlayerState]
    private(set) var turn = 0
    private(set) var turnCount = 0
    private(set) var current: GameCard
    private(set) var otherA = 0
    private(set) var otherB = 0
    private(set) var rules: [ActiveRule] = []
    /// Everyone who lost. Usually one player; Never Have I Ever can knock out two on the same card.
    private(set) var losers: [Int] = []

    @ObservationIgnored private let allCards: [GameCard]
    @ObservationIgnored private var pool: [GameCard]
    @ObservationIgnored private var groupPool: [GameCard]
    @ObservationIgnored private var sinceGroup = 0
    @ObservationIgnored private var ruleCounter = 0
    @ObservationIgnored private let memory: CardMemory?
    /// The last few moves, newest last, so a wrong tap can be taken back.
    private var history: [Snapshot] = []

    /// Everything a move can change, saved just before the move.
    private struct Snapshot {
        let players: [PlayerState]
        let turn: Int
        let turnCount: Int
        let current: GameCard
        let otherA: Int
        let otherB: Int
        let rules: [ActiveRule]
        let losers: [Int]
        let pool: [GameCard]
        let groupPool: [GameCard]
        let sinceGroup: Int
        let ruleCounter: Int
    }

    /// Strikes for holding the phone when a Time Bomb goes off.
    static let bombStrikes = 2
    /// With fewer unseen cards than this left, a deck starts over.
    static let freshMinimum = 12
    /// How many moves can be taken back.
    static let undoLimit = 5

    /// Whether a card can be dealt to this table with these comfort filters.
    static func allowed(_ card: Card, blocked: Set<String>, playerCount: Int) -> Bool {
        if let tags = card.tags, !blocked.isDisjoint(with: tags) { return false }
        if card.text.contains("{b}") && playerCount < 3 { return false }
        // With two players a vote is just pointing at each other.
        if card.kind == .vote && playerCount < 3 { return false }
        return true
    }

    /// How many cards of these decks a game could deal, group cards not counted.
    /// Zero means the comfort filters (or the number of players) leave nothing to play.
    static func playableCount(decks: [LoadedDeck], settings: GameSettings, playerCount: Int) -> Int {
        var count = 0
        for deck in decks {
            for card in deck.file.cards where allowed(card, blocked: settings.blockedTags, playerCount: playerCount) {
                count += 1
            }
        }
        return count
    }

    /// Returns nil when there are fewer than two players or no cards to play, including when
    /// the comfort filters remove every card. With a memory, cards the group has already seen
    /// are held back until the rest are played. `startingTurn` is the player who goes first.
    init?(
        playerNames: [String],
        decks: [LoadedDeck],
        groupDeck: DeckFile?,
        settings: GameSettings,
        memory: CardMemory? = nil,
        startingTurn: Int = 0
    ) {
        guard playerNames.count >= 2, let first = decks.first else { return nil }
        let playerCount = playerNames.count
        let blocked = settings.blockedTags

        var everything: [GameCard] = []
        for deck in decks {
            for card in deck.file.cards where GameEngine.allowed(card, blocked: blocked, playerCount: playerCount) {
                everything.append(GameCard(card: card, deckID: deck.info.id))
            }
        }
        guard let firstCard = everything.first else { return nil }

        var group: [GameCard] = []
        let audiences = Set(decks.compactMap { $0.info.group })
        if settings.groupCards, first.info.mode == .strikes, !audiences.isEmpty, let groupDeck = groupDeck {
            let familyOnly = audiences.contains("family")
            for card in groupDeck.cards where GameEngine.allowed(card, blocked: blocked, playerCount: playerCount) {
                if familyOnly && card.family != true { continue }
                group.append(GameCard(card: card, deckID: groupDeck.id))
            }
        }

        // Deal unseen cards first. When a deck is nearly played through, it starts over.
        let seen = memory?.seen ?? []
        var fresh = everything.filter { !seen.contains($0.card.id) }
        if fresh.count < min(everything.count, GameEngine.freshMinimum) {
            memory?.forget(everything.map { $0.card.id })
            fresh = everything
        }
        var freshGroup = group.filter { !seen.contains($0.card.id) }
        if freshGroup.count < min(group.count, GameEngine.freshMinimum) {
            memory?.forget(group.map { $0.card.id })
            freshGroup = group
        }

        var startingPlayers: [PlayerState] = []
        for (index, name) in playerNames.enumerated() {
            startingPlayers.append(PlayerState(id: index, name: name))
        }

        self.mode = first.info.mode
        self.deckIDs = decks.map { $0.info.id }
        self.settings = settings
        self.groupDeckID = groupDeck?.id
        self.players = startingPlayers
        self.allCards = everything
        self.pool = fresh
        self.groupPool = freshGroup
        self.memory = memory
        self.current = firstCard
        self.turn = startingPlayers.indices.contains(startingTurn) ? startingTurn : 0
        draw()
    }

    // MARK: Reading the state

    var currentPlayer: PlayerState { players[turn] }
    var round: Int { turnCount / max(players.count, 1) + 1 }
    var isOver: Bool { !losers.isEmpty }

    /// The player who lost, or the first of them when two went out on the same card.
    var loser: Int? { losers.first }

    /// The losers' names joined with " & ", the way the Hall of Shame writes them.
    var loserNames: String {
        losers.filter { players.indices.contains($0) }.map { players[$0].name }.joined(separator: " & ")
    }

    /// True when there is a move to take back.
    var canUndo: Bool { !history.isEmpty }

    /// How many different cards this game can deal, group cards not counted.
    var cardCount: Int { allCards.count }

    /// True for the rule cards that apply to the whole group (they come from the group deck).
    var isGroupRule: Bool {
        current.card.kind == .rule && current.deckID == groupDeckID
    }

    /// Votes, Time Bombs and group rules are for the whole table, not the player whose turn it is.
    var isEveryoneCard: Bool {
        mode == .strikes && (current.card.kind == .vote || current.card.kind == .bomb || isGroupRule)
    }

    /// Strikes taken for skipping the current card. Easy cards cost the most to skip.
    var skipCost: Int {
        switch current.card.level {
        case 1: return 3
        case 2: return 2
        default: return 1
        }
    }

    /// Doing a hard card earns a strike back.
    var completingRemovesStrike: Bool {
        current.card.level == 3 && current.card.kind != .rule && players[turn].strikes > 0
    }

    /// The card text with player names filled in, split so names can be highlighted.
    var segments: [TextSegment] {
        GameEngine.segments(
            in: current.card.text,
            p: players[turn].name,
            a: players[otherA].name,
            b: players[otherB].name
        )
    }

    var currentText: String {
        segments.map { $0.text }.joined()
    }

    static func segments(in text: String, p: String, a: String, b: String) -> [TextSegment] {
        var result: [TextSegment] = []
        var buffer = ""
        var rest = Substring(text)
        while !rest.isEmpty {
            var name: String?
            if rest.hasPrefix("{p}") {
                name = p
            } else if rest.hasPrefix("{a}") {
                name = a
            } else if rest.hasPrefix("{b}") {
                name = b
            }
            if let name = name {
                if !buffer.isEmpty {
                    result.append(TextSegment(id: result.count, text: buffer, isName: false))
                    buffer = ""
                }
                result.append(TextSegment(id: result.count, text: name, isName: true))
                rest = rest.dropFirst(3)
            } else {
                buffer.append(rest.removeFirst())
            }
        }
        if !buffer.isEmpty {
            result.append(TextSegment(id: result.count, text: buffer, isName: false))
        }
        return result
    }

    var awards: [Award] {
        var result: [Award] = []
        if let best = players.max(by: { $0.done < $1.done }), best.done > 0 {
            result.append(Award(kind: .fearless, playerName: best.name, count: best.done))
        }
        if let worst = players.max(by: { $0.skipped < $1.skipped }), worst.skipped > 0 {
            result.append(Award(kind: .chicken, playerName: worst.name, count: worst.skipped))
        }
        if mode == .strikes, let cleanest = players.min(by: { $0.strikes < $1.strikes }) {
            result.append(Award(kind: .clean, playerName: cleanest.name, count: cleanest.strikes))
        }
        if let boldest = players.max(by: { $0.hardDone < $1.hardDone }), boldest.hardDone > 0 {
            result.append(Award(kind: .daredevil, playerName: boldest.name, count: boldest.hardDone))
        }
        if let target = players.max(by: { $0.votesLost < $1.votesLost }), target.votesLost > 0 {
            result.append(Award(kind: .target, playerName: target.name, count: target.votesLost))
        }
        if let outlaw = players.max(by: { $0.rulesBroken < $1.rulesBroken }), outlaw.rulesBroken > 0 {
            result.append(Award(kind: .outlaw, playerName: outlaw.name, count: outlaw.rulesBroken))
        }
        if let fuse = players.max(by: { $0.blownUp < $1.blownUp }), fuse.blownUp > 0 {
            result.append(Award(kind: .bomb, playerName: fuse.name, count: fuse.blownUp))
        }
        return result
    }

    // MARK: Moves

    /// The current player did the card. Returns how many strikes were removed (0 or 1).
    @discardableResult
    func complete() -> Int {
        guard !isOver else { return 0 }
        remember()
        let removes = completingRemovesStrike
        players[turn].done += 1
        if current.card.level == 3 {
            players[turn].hardDone += 1
        }
        if removes {
            players[turn].strikes -= 1
        }
        if current.card.kind == .rule {
            addRule()
        }
        advance()
        return removes ? 1 : 0
    }

    /// The current player skipped the card. Returns the strikes they took.
    @discardableResult
    func skip() -> Int {
        guard !isOver else { return 0 }
        remember()
        let cost = skipCost
        players[turn].skipped += 1
        addStrikes(cost, to: turn)
        advance()
        return cost
    }

    /// Ends a vote or duel card. The loser, if there is one, takes a strike.
    func resolveGroup(loser index: Int?) {
        guard !isOver else { return }
        remember()
        if let index = index, players.indices.contains(index) {
            players[index].votesLost += 1
            addStrikes(1, to: index)
        }
        advance()
    }

    /// Ends a Time Bomb card. Whoever was holding the phone takes the strikes.
    func explode(on index: Int?) {
        guard !isOver else { return }
        remember()
        if let index = index, players.indices.contains(index) {
            players[index].blownUp += 1
            addStrikes(GameEngine.bombStrikes, to: index)
        }
        advance()
    }

    /// Starts a rule that applies to everyone until the current player's next turn.
    func acceptGroupRule() {
        guard !isOver else { return }
        remember()
        addRule()
        advance()
    }

    /// Someone broke an active rule and takes a strike.
    func breakRule(by index: Int) {
        guard !isOver, players.indices.contains(index) else { return }
        remember()
        players[index].rulesBroken += 1
        addStrikes(1, to: index)
    }

    /// Never Have I Ever: everyone who has done it loses a finger.
    /// Everyone who runs out on the same card loses together.
    func resolveNever(haveDone: Set<Int>) {
        guard !isOver else { return }
        remember()
        for index in players.indices where haveDone.contains(index) {
            players[index].fingers -= 1
        }
        losers = players.indices.filter { players[$0].fingers <= 0 }
        advance()
    }

    /// Curious Questions: move to the next question.
    func nextQuestion() {
        guard !isOver else { return }
        remember()
        advance()
    }

    /// Takes back the last move: strikes, fingers, rules, whose turn it is and the card on screen.
    /// Also takes back the move that ended the game.
    func undo() {
        guard let last = history.popLast() else { return }
        players = last.players
        turn = last.turn
        turnCount = last.turnCount
        current = last.current
        otherA = last.otherA
        otherB = last.otherB
        rules = last.rules
        losers = last.losers
        pool = last.pool
        groupPool = last.groupPool
        sinceGroup = last.sinceGroup
        ruleCounter = last.ruleCounter
    }

    // MARK: Internals

    /// Saves the state before a move, for undo.
    private func remember() {
        history.append(Snapshot(
            players: players,
            turn: turn,
            turnCount: turnCount,
            current: current,
            otherA: otherA,
            otherB: otherB,
            rules: rules,
            losers: losers,
            pool: pool,
            groupPool: groupPool,
            sinceGroup: sinceGroup,
            ruleCounter: ruleCounter
        ))
        if history.count > GameEngine.undoLimit {
            history.removeFirst(history.count - GameEngine.undoLimit)
        }
    }

    private func addRule() {
        ruleCounter += 1
        rules.append(ActiveRule(id: ruleCounter, text: currentText, owner: turn))
    }

    private func addStrikes(_ amount: Int, to index: Int) {
        guard players.indices.contains(index) else { return }
        players[index].strikes = max(0, players[index].strikes + amount)
        if mode == .strikes && players[index].strikes >= settings.strikeLimit && losers.isEmpty {
            losers = [index]
        }
    }

    private func advance() {
        guard losers.isEmpty else { return }
        turn = (turn + 1) % players.count
        turnCount += 1
        draw()
    }

    /// How far Heat Up has climbed. A step is a round at a small table, but never more than
    /// six turns, so a table of twelve does not wait 24 turns for its first hard card.
    private var heatStep: Int {
        turnCount / max(min(players.count, 6), 2) + 1
    }

    private func levelWeights() -> [Int: Double]? {
        switch settings.heat {
        case .classic:
            return nil
        case .chill:
            return [1: 0.85, 2: 0.15, 3: 0.0]
        case .wild:
            return [1: 0.1, 2: 0.4, 3: 0.5]
        case .rising:
            let step = heatStep
            if step <= 2 { return [1: 0.7, 2: 0.3, 3: 0.0] }
            if step <= 4 { return [1: 0.4, 2: 0.45, 3: 0.15] }
            if step <= 6 { return [1: 0.2, 2: 0.45, 3: 0.35] }
            return [1: 0.1, 2: 0.4, 3: 0.5]
        }
    }

    private func takeRandom(from cards: inout [GameCard], level: Int? = nil) -> GameCard? {
        var candidates: [Int] = []
        for index in cards.indices where level == nil || cards[index].card.level == level {
            candidates.append(index)
        }
        guard let chosen = candidates.randomElement() else { return nil }
        return cards.remove(at: chosen)
    }

    private func takeRandomUnleveled(from cards: inout [GameCard]) -> GameCard? {
        var candidates: [Int] = []
        for index in cards.indices where cards[index].card.level == nil {
            candidates.append(index)
        }
        guard let chosen = candidates.randomElement() else { return nil }
        return cards.remove(at: chosen)
    }

    private func pickLevel(_ weights: [Int: Double]) -> Int? {
        var levels: [Int] = []
        var total = 0.0
        for level in 1...3 {
            let weight = weights[level] ?? 0
            let available = pool.contains { $0.card.level == level }
            if weight > 0 && available {
                levels.append(level)
                total += weight
            }
        }
        guard let last = levels.last, total > 0 else { return nil }
        var roll = Double.random(in: 0..<total)
        for level in levels {
            roll -= weights[level] ?? 0
            if roll <= 0 { return level }
        }
        return last
    }

    /// Every card has been dealt: start the decks over, and let them all count as unseen again.
    private func reshuffle() {
        pool = allCards
        memory?.forget(allCards.map { $0.card.id })
    }

    private func draw() {
        // A rule lasts until its owner's next turn.
        rules.removeAll { $0.owner == turn }

        var next: GameCard?
        if !groupPool.isEmpty && sinceGroup >= 2 && Double.random(in: 0..<1) < 0.3 {
            next = takeRandom(from: &groupPool)
            sinceGroup = 0
        }
        if next == nil {
            if pool.isEmpty {
                reshuffle()
            }
            // Votes and duels have no level. Give them their fair share of turns, or a deck
            // of them mixed with a leveled deck would never come up.
            let unleveled = pool.filter { $0.card.level == nil }.count
            if mode == .strikes, unleveled > 0,
               unleveled == pool.count || Double.random(in: 0..<1) < Double(unleveled) / Double(pool.count) {
                next = takeRandomUnleveled(from: &pool)
            }
            if next == nil, mode == .strikes, let weights = levelWeights() {
                var level = pickLevel(weights)
                if level == nil && allCards.contains(where: { (weights[$0.card.level ?? 0] ?? 0) > 0 }) {
                    // Every card of the wanted levels has been played. Reshuffle rather than
                    // hand out levels this heat setting is meant to leave out.
                    reshuffle()
                    level = pickLevel(weights)
                }
                if let level = level {
                    next = takeRandom(from: &pool, level: level)
                }
            }
            if next == nil {
                next = takeRandom(from: &pool)
            }
            // Right after a reshuffle the card just played can come straight back, which a small
            // House Deck makes likely. Put it back and deal another, of the same level if there is one.
            if turnCount > 0, let taken = next, taken.card.id == current.card.id, !pool.isEmpty {
                var other = takeRandom(from: &pool, level: taken.card.level)
                if other == nil {
                    other = takeRandom(from: &pool)
                }
                if let other = other {
                    pool.append(taken)
                    next = other
                }
            }
            sinceGroup += 1
        }
        if let next = next {
            current = next
            memory?.mark(next.card.id)
        }

        var others: [Int] = []
        for index in players.indices where index != turn {
            others.append(index)
        }
        others.shuffle()
        otherA = others.first ?? turn
        otherB = others.count > 1 ? others[1] : otherA
    }
}
