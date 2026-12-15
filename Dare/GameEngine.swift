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
    private(set) var loser: Int?

    @ObservationIgnored private let allCards: [GameCard]
    @ObservationIgnored private var pool: [GameCard]
    @ObservationIgnored private var groupPool: [GameCard]
    @ObservationIgnored private var sinceGroup = 0
    @ObservationIgnored private var ruleCounter = 0
    @ObservationIgnored private let memory: CardMemory?

    /// Strikes for holding the phone when a Time Bomb goes off.
    static let bombStrikes = 2
    /// With fewer unseen cards than this left, a deck starts over.
    static let freshMinimum = 12

    /// Returns nil when there are fewer than two players or no cards to play.
    /// With a memory, cards the group has already seen are held back until the rest are played.
    init?(
        playerNames: [String],
        decks: [LoadedDeck],
        groupDeck: DeckFile?,
        settings: GameSettings,
        memory: CardMemory? = nil
    ) {
        guard playerNames.count >= 2, let first = decks.first else { return nil }
        let playerCount = playerNames.count

        func allowed(_ card: Card, blocked: Set<String>) -> Bool {
            if let tags = card.tags, !blocked.isDisjoint(with: tags) { return false }
            if card.text.contains("{b}") && playerCount < 3 { return false }
            return true
        }
        func cards(blocked: Set<String>) -> [GameCard] {
            var result: [GameCard] = []
            for deck in decks {
                for card in deck.file.cards where allowed(card, blocked: blocked) {
                    result.append(GameCard(card: card, deckID: deck.info.id))
                }
            }
            return result
        }

        var everything = cards(blocked: settings.blockedTags)
        if everything.isEmpty {
            // The comfort filters removed every card. Ignore them rather than start an empty game.
            everything = cards(blocked: [])
        }
        guard let firstCard = everything.first else { return nil }

        var group: [GameCard] = []
        let audiences = Set(decks.compactMap { $0.info.group })
        if settings.groupCards, first.info.mode == .strikes, !audiences.isEmpty, let groupDeck = groupDeck {
            let familyOnly = audiences.contains("family")
            for card in groupDeck.cards where allowed(card, blocked: settings.blockedTags) {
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
        draw()
    }

    // MARK: Reading the state

    var currentPlayer: PlayerState { players[turn] }
    var round: Int { turnCount / max(players.count, 1) + 1 }
    var isOver: Bool { loser != nil }

    /// How many different cards this game can deal, group cards not counted.
    var cardCount: Int { allCards.count }

    /// True for the rule cards that apply to the whole group (they come from the group deck).
    var isGroupRule: Bool {
        current.card.kind == .rule && current.deckID == groupDeckID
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
        let cost = skipCost
        players[turn].skipped += 1
        addStrikes(cost, to: turn)
        advance()
        return cost
    }

    /// Ends a vote or duel card. The loser, if there is one, takes a strike.
    func resolveGroup(loser index: Int?) {
        guard !isOver else { return }
        if let index = index, players.indices.contains(index) {
            players[index].votesLost += 1
            addStrikes(1, to: index)
        }
        advance()
    }

    /// Ends a Time Bomb card. Whoever was holding the phone takes the strikes.
    func explode(on index: Int?) {
        guard !isOver else { return }
        if let index = index, players.indices.contains(index) {
            players[index].blownUp += 1
            addStrikes(GameEngine.bombStrikes, to: index)
        }
        advance()
    }

    /// Starts a rule that applies to everyone until the current player's next turn.
    func acceptGroupRule() {
        guard !isOver else { return }
        addRule()
        advance()
    }

    /// Someone broke an active rule and takes a strike.
    func breakRule(by index: Int) {
        guard !isOver, players.indices.contains(index) else { return }
        players[index].rulesBroken += 1
        addStrikes(1, to: index)
    }

    /// Never Have I Ever: everyone who has done it loses a finger.
    func resolveNever(haveDone: Set<Int>) {
        guard !isOver else { return }
        for index in players.indices where haveDone.contains(index) {
            players[index].fingers -= 1
            if players[index].fingers <= 0 && loser == nil {
                loser = index
            }
        }
        advance()
    }

    /// Curious Questions: move to the next question.
    func nextQuestion() {
        advance()
    }

    // MARK: Internals

    private func addRule() {
        ruleCounter += 1
        rules.append(ActiveRule(id: ruleCounter, text: currentText, owner: turn))
    }

    private func addStrikes(_ amount: Int, to index: Int) {
        guard players.indices.contains(index) else { return }
        players[index].strikes = max(0, players[index].strikes + amount)
        if mode == .strikes && players[index].strikes >= settings.strikeLimit && loser == nil {
            loser = index
        }
    }

    private func advance() {
        guard loser == nil else { return }
        turn = (turn + 1) % players.count
        turnCount += 1
        draw()
    }

    private func levelWeights() -> [Int: Double]? {
        switch settings.heat {
        case .classic:
            return nil
        case .chill:
            return [1: 0.7, 2: 0.3, 3: 0.0]
        case .wild:
            return [1: 0.1, 2: 0.4, 3: 0.5]
        case .rising:
            if round <= 2 { return [1: 0.7, 2: 0.3, 3: 0.0] }
            if round <= 4 { return [1: 0.4, 2: 0.45, 3: 0.15] }
            if round <= 6 { return [1: 0.2, 2: 0.45, 3: 0.35] }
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
