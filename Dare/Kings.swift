import SwiftUI

// Four Kings: the phone is the deck and every card is a rule. Players take turns drawing.
// Some cards hand a power to the drawer (Thumb Master, Question Master), some pick a mate who
// shares every strike, some make a house rule that lasts all game, and some are quick rounds
// (Categories, Rhyme Time, Never Have I Ever) where the slowest player takes a strike.
// Each of the first three Kings puts a punishment in the Crown. Whoever draws the fourth King
// does every punishment in it, and that is the finale. Losing a round costs a strike, and the
// player with the most strikes at the end also does the stakes. Nothing is secret, so one phone in the
// middle of the table works without a curtain.
// While someone is about to draw, every other phone can call the color of the card for a point.

/// Content for Four Kings, from Content/<language>/party/kings.json. Every list is optional,
/// so the game still runs (with plainer cards) if the file is missing.
struct KingsFile: Codable {
    /// Grown-up versions of some cards, by kind ("floor", "heaven"). Same behavior, spicier text.
    var wildCards: [String: KingsCardText]?
    var dares: [String]?
    var wildDares: [String]?
    var nevers: [String]?
    var wildNevers: [String]?
    var categories: [String]?
    var wildCategories: [String]?
    var rhymes: [String]?
    var wildRhymes: [String]?
    /// House rule ideas, offered when someone draws a Jack.
    var rules: [String]?
    var wildRules: [String]?
    /// Punishments offered for the Crown when someone draws a King.
    var punishments: [String]?
    var wildPunishments: [String]?
}

/// A card's name and rule. `{name}` in the rule is the player who drew it.
struct KingsCardText: Codable, Equatable {
    let title: String
    let rule: String
}

final class KingsRules: PartyRules {
    enum Phase: String, Codable {
        /// Someone's turn: the deck waits face down.
        case draw
        /// A card is up and its rule is being played.
        case card
        /// The fourth King came out (or the host ended it): the finale.
        case over
    }

    /// What a rank does. The text can change with the heat; the behavior never does.
    enum Kind: String, Codable, CaseIterable {
        case drumroll, you, me, floor, thumb, never, heaven, mate, rhyme, categories, rule, question, crown

        init(rank: Int) {
            switch rank {
            case 1: self = .drumroll
            case 2: self = .you
            case 3: self = .me
            case 4: self = .floor
            case 5: self = .thumb
            case 6: self = .never
            case 7: self = .heaven
            case 8: self = .mate
            case 9: self = .rhyme
            case 10: self = .categories
            case 11: self = .rule
            case 12: self = .question
            default: self = .crown
            }
        }

        /// The drawer picks another player for this card.
        var picksPlayer: Bool { self == .you || self == .mate }
    }

    /// A house rule or a punishment in the Crown, and who wrote it.
    struct Entry: Codable, Equatable {
        let text: String
        let by: String
    }

    struct Player: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        var strikes: Int
        var away: Bool
        var id: Int { seat }
    }

    /// The card that was drawn, with everything worked out for it.
    struct Drawn: Codable, Equatable {
        let card: PlayingCard
        let kind: Kind
        let title: String
        let rule: String
        /// The dare, statement, category or word that goes with the card. Empty for none.
        let prompt: String
        /// The card or its prompt came from the grown-up set.
        let wild: Bool
        /// Suggestions for the drawer: house rules for a Jack, punishments for a King.
        let ideas: [String]
        /// Which King this is, 1 to 4. Zero for every other card.
        let kingNumber: Int
        /// The player picked by a 2 or an 8.
        var target: Int?
        var targetName: String?
        /// The house rule or punishment the drawer wrote.
        var written: String?
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var seat: Int
        var players: [Player]
        var current: Int
        var currentName: String
        /// The player whose turn it is dropped out, so the host can play their turn.
        var currentAway: Bool
        var nextName: String
        /// Counts every turn, so a late or doubled tap never acts on the wrong card.
        var turn: Int
        /// Cards left in the deck.
        var left: Int
        /// Kings drawn so far, 0 to 4.
        var kings: Int
        var drawn: Drawn?
        /// The punishments in the Crown.
        var crown: [Entry]
        var houseRules: [Entry]
        var thumbMaster: String?
        var questionMaster: String?
        /// Two names, or none.
        var mates: [String]
        /// Strikes handed out this turn, which Undo can take back.
        var turnStrikes: Int
        var myTurn: Bool
        var onePhone: Bool
        /// The last few cards drawn, oldest first.
        var history: [PlayingCard]
        /// Whoever does every punishment in the Crown.
        var crowned: [String]
        /// The host ended the game before the fourth King.
        var endedEarly: Bool
        /// At the end: whoever has the most strikes, if anyone has any.
        var mostStrikes: [String]
        var waitingFor: [String]
        /// Games finished before this one.
        var games: Int
        // Side bets. All optional, so a phone on an older version still reads the view.
        /// This seat may call the color of the next card.
        var canBet: Bool?
        /// What this seat called for the next card: true for red. Nil for no call.
        var myBet: Bool?
        /// How many phones have called the next card. Never what they called.
        var betCount: Int?
        /// How this seat's call on the card on the table went. Nil for no call.
        var calledIt: Bool?
        /// Everyone who called the card on the table right.
        var calledRight: [String]?
        /// Whoever has the most right calls this game, and how many.
        var bestCallers: [String]?
        var bestCalls: Int?
    }

    enum Action: Codable, Equatable {
        case draw(turn: Int)
        /// A 2 or an 8: the drawer picks a player.
        case pick(seat: Int, turn: Int)
        /// A Jack's house rule or a King's punishment.
        case write(text: String, turn: Int)
        case strike(seat: Int, count: Int, turn: Int)
        /// Takes back the last strike handed out this turn.
        case undo(turn: Int)
        /// Done with the card: the next player is up.
        case next(turn: Int)
        /// The host moves past a player who isn't playing their turn.
        case skip(turn: Int)
        case again
        /// Anyone but the drawer calls the color of the next card.
        case callIt(red: Bool, turn: Int)
    }

    static let kingsToEnd = 4
    static let maxText = 80
    static let ideasShown = 3
    static let historyShown = 6
    static let maxStrikesAtOnce = 3

    /// How likely a card is to come from the grown-up set. None at all without wild content.
    /// A rising night (a share under 0.6) starts clean and gets wilder as the deck thins, so the
    /// last Kings land hardest. A wild night is wild from the first card.
    static func wildChance(share: Double, progress: Double) -> Double {
        guard share > 0 else { return 0 }
        if share >= 0.6 { return min(1, share) }
        let through = max(0, min(1, progress))
        return min(0.9, share * 2 * through)
    }

    let game = PartyGame.kings
    let players: [String]
    let onePhone: Bool
    /// The share of grown-up content, from the heat.
    let share: Double
    private let content: ContentStore
    private let file: KingsFile
    /// A fixed deck order, for the tests. Nil shuffles a fresh deck every game.
    private let fixedDeck: [PlayingCard]?

    private(set) var phase = Phase.draw
    private(set) var deck: [PlayingCard] = []
    private(set) var history: [PlayingCard] = []
    private(set) var current = 0
    private(set) var turn = 0
    private(set) var drawn: Drawn?
    private(set) var kings = 0
    private(set) var crown: [Entry] = []
    private(set) var houseRules: [Entry] = []
    private(set) var thumbMaster: Int?
    private(set) var questionMaster: Int?
    /// Two seats that share every strike, or none.
    private(set) var mates: [Int] = []
    private(set) var strikes: [Int]
    /// The seats hit by each strike tap this turn, for Undo.
    private var turnLog: [[Int]] = []
    private(set) var crowned: [Int] = []
    private(set) var endedEarly = false
    private(set) var gamesPlayed = 0
    private var away: Set<Int> = []
    /// Side bets on the next card, by seat: true for red. The game never waits on these.
    private(set) var bets: [Int: Bool] = [:]
    /// How each bet on the card on the table went, by seat.
    private var betResults: [Int: Bool] = [:]
    /// Cards called right this game, by seat.
    private(set) var calls: [Int]
    /// Content already used, by list, so the same dare doesn't come up twice in a night.
    private var used: [String: Set<String>] = [:]

    init?(players: [String], content: ContentStore, settings: PartySettings, deck: [PlayingCard]? = nil) {
        guard players.count >= PartyGame.kings.minPlayers, players.count <= PartyGame.kings.maxPlayers else { return nil }
        self.players = players
        self.content = content
        self.onePhone = settings.onePhone
        self.share = max(0, min(1, settings.wild))
        self.file = content.partyFile("kings", as: KingsFile.self) ?? KingsFile()
        self.fixedDeck = deck
        self.strikes = Array(repeating: 0, count: players.count)
        self.calls = Array(repeating: 0, count: players.count)
        reset(starting: 0)
    }

    private var seats: Range<Int> { 0..<players.count }

    private func name(_ seat: Int) -> String {
        players.indices.contains(seat) ? players[seat] : ""
    }

    /// A fresh deck and a clean table. Strikes, rules, powers and the Crown all start over.
    private func reset(starting seat: Int) {
        deck = fixedDeck ?? PlayingCard.shuffled()
        history = []
        drawn = nil
        kings = 0
        crown = []
        houseRules = []
        thumbMaster = nil
        questionMaster = nil
        mates = []
        strikes = Array(repeating: 0, count: players.count)
        turnLog = []
        bets = [:]
        betResults = [:]
        calls = Array(repeating: 0, count: players.count)
        crowned = []
        endedEarly = false
        phase = .draw
        let start = seats.contains(seat) ? seat : 0
        current = away.contains(start) ? nextSeat(after: start) : start
    }

    /// The next player round the table who is still here.
    private func nextSeat(after seat: Int) -> Int {
        let count = players.count
        guard count > 0 else { return 0 }
        for step in 1...count {
            let next = (seat + step) % count
            if !away.contains(next) {
                return next
            }
        }
        return (seat + 1) % count
    }

    /// The player whose turn it is, or the host (the passed phone counts as the host), may act.
    private func canAct(_ seat: Int) -> Bool {
        seat == current || PartySeat.isHost(seat)
    }

    /// Everyone but the drawer may call the next card, on their own phone, until it is drawn.
    private func canBet(_ seat: Int) -> Bool {
        phase == .draw && !onePhone && seats.contains(seat) && seat != current && !away.contains(seat)
    }

    // MARK: Party rules

    func isWaiting(for seat: Int) -> Bool {
        // On one phone nothing is secret, so the phone never needs handing to anyone.
        guard !onePhone, seats.contains(seat), !away.contains(seat) else { return false }
        return (phase == .draw || phase == .card) && seat == current
    }

    func stepTitle(for seat: Int) -> String {
        guard seat == current, phase == .draw || phase == .card else { return "" }
        return content.string("kings.step")
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        guard seats.contains(seat) else { return }
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        // A player who left before drawing is passed over, so the table never waits on an empty chair.
        if isAway && seat == current && phase == .draw && away.count < players.count {
            advance()
        }
    }

    var canFinish: Bool {
        phase == .draw || phase == .card
    }

    /// Ends the game now. The card on the table is settled as it stands, and with no fourth King,
    /// whoever has the most strikes takes the Crown. Nobody with a strike means nobody takes it.
    func finishNow() {
        guard canFinish else { return }
        if phase == .card {
            settle()
        }
        let top = strikes.max() ?? 0
        crowned = top > 0 ? seats.filter { strikes[$0] == top } : []
        endedEarly = true
        turnLog = []
        bets = [:]
        turn += 1
        phase = .over
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        switch action {
        case let .draw(number):
            guard phase == .draw, number == turn, canAct(seat) else { return }
            drawCard()
        case let .pick(target, number):
            guard phase == .card, number == turn, canAct(seat), var card = drawn, card.kind.picksPlayer,
                  seats.contains(target), target != current else { return }
            card.target = target
            card.targetName = name(target)
            drawn = card
            if card.kind == .mate {
                mates = [current, target]
            }
        case let .write(raw, number):
            let text = KingsRules.clean(raw)
            guard phase == .card, number == turn, canAct(seat), var card = drawn, card.written == nil, !text.isEmpty else { return }
            switch card.kind {
            case .rule:
                houseRules.append(Entry(text: text, by: name(current)))
            case .crown:
                guard card.kingNumber < KingsRules.kingsToEnd else { return }
                crown.append(Entry(text: text, by: name(current)))
            default:
                return
            }
            card.written = text
            drawn = card
        case let .strike(target, count, number):
            guard phase == .draw || phase == .card, number == turn, canAct(seat), seats.contains(target),
                  count >= 1, count <= KingsRules.maxStrikesAtOnce else { return }
            var hit: [Int] = []
            for _ in 0..<count {
                hit.append(target)
                if mates.count == 2, mates.contains(target), let partner = mates.first(where: { $0 != target }) {
                    hit.append(partner)
                }
            }
            for struck in hit where strikes.indices.contains(struck) {
                strikes[struck] += 1
            }
            turnLog.append(hit)
        case let .undo(number):
            guard phase == .draw || phase == .card, number == turn, canAct(seat), let last = turnLog.popLast() else { return }
            for struck in last where strikes.indices.contains(struck) {
                strikes[struck] = max(0, strikes[struck] - 1)
            }
        case let .next(number):
            guard phase == .card, number == turn, canAct(seat) else { return }
            settle()
            advance()
        case let .skip(number):
            guard PartySeat.isHost(seat), phase == .draw || phase == .card, number == turn else { return }
            if phase == .card {
                settle()
            }
            advance()
        case .again:
            guard PartySeat.isHost(seat), phase == .over else { return }
            // Whoever took the Crown starts the next game. Otherwise the next player along does.
            let starter = crowned.first ?? nextSeat(after: current)
            gamesPlayed += 1
            turn += 1
            reset(starting: starter)
        case let .callIt(red, number):
            guard number == turn, canBet(seat) else { return }
            bets[seat] = red
        }
    }

    static func clean(_ raw: String) -> String {
        let text = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(text.prefix(maxText))
    }

    // MARK: Playing

    private func drawCard() {
        guard !deck.isEmpty else {
            // The deck can't run out before the fourth King, but if it ever did, the game still ends.
            finishNow()
            return
        }
        let card = deck.removeFirst()
        history.append(card)
        turnLog = []
        settleBets(on: card)
        let kind = Kind(rank: card.rank)
        if kind == .crown {
            kings += 1
        }
        drawn = makeDrawn(card, kind: kind)
        switch kind {
        case .thumb:
            thumbMaster = current
        case .question:
            questionMaster = current
        case .mate:
            // A new 8 ends the old pair.
            mates = []
        default:
            break
        }
        if kind == .crown && kings >= KingsRules.kingsToEnd {
            crowned = [current]
            endedEarly = false
            phase = .over
        } else {
            phase = .card
        }
    }

    /// The card is out, so the calls close and the right ones score.
    private func settleBets(on card: PlayingCard) {
        betResults = bets.mapValues { $0 == card.isRed }
        for (seat, right) in betResults where right && calls.indices.contains(seat) {
            calls[seat] += 1
        }
        bets = [:]
    }

    private func makeDrawn(_ card: PlayingCard, kind: Kind) -> Drawn {
        let drawer = name(current)
        let progress = Double(history.count) / 52.0
        let roll = Double.random(in: 0..<1) < KingsRules.wildChance(share: share, progress: progress)
        var wild = false
        var title = content.string("kings.card.\(kind.rawValue).title")
        var rule = content.string("kings.card.\(kind.rawValue).rule", ["name": drawer])
        if roll, let variant = file.wildCards?[kind.rawValue] {
            title = variant.title
            rule = variant.rule.replacingOccurrences(of: "{name}", with: drawer)
            wild = true
        }
        var prompt = ""
        var ideas: [String] = []
        switch kind {
        case .you, .me:
            let pickedOut = pull(file.dares, file.wildDares, wild: roll, list: "dares")
            prompt = pickedOut.text
            wild = wild || pickedOut.wild
        case .never:
            let pickedOut = pull(file.nevers, file.wildNevers, wild: roll, list: "nevers")
            prompt = pickedOut.text
            wild = wild || pickedOut.wild
        case .categories:
            let pickedOut = pull(file.categories, file.wildCategories, wild: roll, list: "categories")
            prompt = pickedOut.text
            wild = wild || pickedOut.wild
        case .rhyme:
            let pickedOut = pull(file.rhymes, file.wildRhymes, wild: roll, list: "rhymes")
            prompt = pickedOut.text
            wild = wild || pickedOut.wild
        case .rule:
            for _ in 0..<KingsRules.ideasShown {
                let idea = pull(file.rules, file.wildRules, wild: roll, list: "rules")
                if !idea.text.isEmpty && !ideas.contains(idea.text) {
                    ideas.append(idea.text)
                    wild = wild || idea.wild
                }
            }
        case .crown:
            if kings < KingsRules.kingsToEnd {
                for _ in 0..<KingsRules.ideasShown {
                    let idea = pull(file.punishments, file.wildPunishments, wild: roll, list: "punishments")
                    if !idea.text.isEmpty && !ideas.contains(idea.text) {
                        ideas.append(idea.text)
                        wild = wild || idea.wild
                    }
                }
            } else {
                rule = content.string("kings.card.crown4.rule", ["name": drawer])
            }
        default:
            break
        }
        return Drawn(
            card: card,
            kind: kind,
            title: title,
            rule: rule,
            prompt: prompt,
            wild: wild,
            ideas: ideas,
            kingNumber: kind == .crown ? kings : 0,
            target: nil,
            targetName: nil,
            written: nil
        )
    }

    /// One line from a list, never the same one twice until the list runs out.
    /// The grown-up list is used only when the roll says so and it has something in it.
    private func pull(_ normal: [String]?, _ grown: [String]?, wild: Bool, list: String) -> (text: String, wild: Bool) {
        let grownList = grown ?? []
        let useWild = wild && !grownList.isEmpty
        let pool = useWild ? grownList : (normal ?? [])
        guard !pool.isEmpty else { return ("", false) }
        let key = list + (useWild ? ".wild" : "")
        var seen = used[key] ?? []
        var fresh = pool.filter { !seen.contains($0) }
        if fresh.isEmpty {
            seen = []
            fresh = pool
        }
        let chosen = fresh.randomElement() ?? pool[0]
        seen.insert(chosen)
        used[key] = seen
        return (chosen, useWild)
    }

    /// The card is done with: a Jack or a King nobody wrote for gets the first suggestion, so the
    /// house rules and the Crown never skip a beat.
    private func settle() {
        guard var card = drawn, card.written == nil else { return }
        switch card.kind {
        case .rule:
            let text = card.ideas.first ?? content.string("kings.rule.default")
            houseRules.append(Entry(text: text, by: name(current)))
            card.written = text
        case .crown:
            guard card.kingNumber < KingsRules.kingsToEnd else { return }
            let text = card.ideas.first ?? content.string("kings.crown.default")
            crown.append(Entry(text: text, by: name(current)))
            card.written = text
        default:
            return
        }
        drawn = card
    }

    private func advance() {
        current = nextSeat(after: current)
        turn += 1
        drawn = nil
        turnLog = []
        // Calls on a turn that was passed over simply expire.
        bets = [:]
        betResults = [:]
        phase = .draw
    }

    // MARK: Views

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let isPlayer = seats.contains(seat)
        let top = strikes.max() ?? 0
        let most: [String] = phase == .over && top > 0 ? seats.filter { strikes[$0] == top }.map { players[$0] } : []
        let bestCalls = calls.max() ?? 0
        let bestCallers: [String] = bestCalls > 0 ? seats.filter { calls[$0] == bestCalls }.map { players[$0] } : []
        let calledRight: [String] = seats.filter { betResults[$0] == true }.map { players[$0] }
        return View(
            phase: phase,
            seat: seat,
            players: seats.map { Player(seat: $0, name: players[$0], strikes: strikes[$0], away: away.contains($0)) },
            current: current,
            currentName: name(current),
            currentAway: away.contains(current),
            nextName: name(nextSeat(after: current)),
            turn: turn,
            left: deck.count,
            kings: kings,
            drawn: drawn,
            crown: crown,
            houseRules: houseRules,
            thumbMaster: thumbMaster.map { name($0) },
            questionMaster: questionMaster.map { name($0) },
            mates: mates.map { name($0) },
            turnStrikes: turnLog.count,
            myTurn: isPlayer && seat == current && phase != .over,
            onePhone: onePhone,
            history: Array(history.suffix(KingsRules.historyShown)),
            crowned: crowned.map { name($0) },
            endedEarly: endedEarly,
            mostStrikes: most,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            games: gamesPlayed,
            canBet: canBet(seat),
            myBet: bets[seat],
            betCount: bets.count,
            calledIt: betResults[seat],
            calledRight: calledRight,
            bestCallers: bestCallers,
            bestCalls: bestCalls
        )
    }

    /// A pretend player: draws, picks someone, writes the first suggestion, now and then hands out
    /// a strike, and passes on. On one phone it plays every turn from the table.
    static func bot(_ view: View) -> Action? {
        let forTable = view.seat == PartySeat.table && view.onePhone
        guard view.phase != .over, view.myTurn || forTable else { return nil }
        switch view.phase {
        case .draw:
            return .draw(turn: view.turn)
        case .card:
            guard let card = view.drawn else { return .next(turn: view.turn) }
            let others = view.players.filter { $0.seat != view.current && !$0.away }
            if card.kind.picksPlayer && card.target == nil, let pick = others.randomElement() {
                return .pick(seat: pick.seat, turn: view.turn)
            }
            if (card.kind == .rule || (card.kind == .crown && card.kingNumber < kingsToEnd)) && card.written == nil {
                return .write(text: card.ideas.first ?? "No pointing", turn: view.turn)
            }
            if view.turnStrikes == 0 && view.turn % 3 == 1, let victim = others.randomElement() {
                return .strike(seat: victim.seat, count: 1, turn: view.turn)
            }
            return .next(turn: view.turn)
        case .over:
            return nil
        }
    }
}

// MARK: Night Awards

extension NightResult {
    /// Four Kings: fewest strikes wins. Whoever took the Crown loses, and so does the most strikes.
    static func kings(_ view: KingsRules.View) -> NightResult {
        var result = NightResult(game: "party.kings", players: view.players.map { $0.name })
        let counts = view.players.map { $0.strikes }
        let low = counts.min() ?? 0
        let high = counts.max() ?? 0
        var losers = view.crowned
        if high > low {
            result.winners = view.players.filter { $0.strikes == low && !view.crowned.contains($0.name) }.map { $0.name }
            for player in view.players where player.strikes == high && !losers.contains(player.name) {
                losers.append(player.name)
            }
        }
        result.losers = losers
        for player in view.players {
            result.add(.chaos, player.strikes, to: player.name)
        }
        for name in view.crowned {
            result.add(.dares, view.crown.count, to: name)
        }
        return result
    }
}

// MARK: Screen

extension KingsRules.Kind {
    /// The card type's own sticker, in the asset catalog.
    var sticker: String { "Icon-kings-" + rawValue }

    /// The card type's own color, behind its name when it is drawn.
    var color: Color {
        switch self {
        case .drumroll: return Color(hex: "#E11D48")
        case .you: return Color(hex: "#2563EB")
        case .me: return Color(hex: "#DB2777")
        case .floor: return Color(hex: "#EA580C")
        case .thumb: return Color(hex: "#16A34A")
        case .never: return Color(hex: "#0F766E")
        case .heaven: return Color(hex: "#0891B2")
        case .mate: return Color(hex: "#C026D3")
        case .rhyme: return Color(hex: "#9333EA")
        case .categories: return Color(hex: "#FACC15")
        case .rule: return Color(hex: "#78350F")
        case .question: return Color(hex: "#4338CA")
        case .crown: return Color(hex: "#FACC15")
        }
    }

    /// Dark lettering on the light colors.
    var darkText: Bool { self == .crown || self == .categories }
}

/// The Four Kings stickers that aren't a card type.
enum KingsArt {
    static let crown = "Icon-kings-crown"
    static let crownEmpty = "Icon-kings-crown-empty"

    /// The pot of punishments: empty, then fuller with each punishment in it, up to three.
    static func pot(_ count: Int) -> String {
        "Icon-kings-pot" + String(max(0, min(3, count)))
    }
}

/// Shows only the face of the card that is turned toward the room while it flips.
private struct KingsFlipFace: ViewModifier, Animatable {
    var angle: Double
    let front: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity((angle < 90) == front ? 1 : 0)
    }
}

/// A playing card that arrives face down, lifted, flips over by itself and slaps down.
/// Reduce Motion shows it face up straight away.
private struct KingsFlipCard: View {
    let card: PlayingCard
    let width: CGFloat
    var delay: Double = 0.15
    @State private var angle: Double = 0
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            PlayingCardView(card: card, faceUp: false, width: width, back: PartyGame.kings.accent, back2: PartyGame.kings.accent2)
                .modifier(KingsFlipFace(angle: angle, front: true))
            PlayingCardView(card: card, faceUp: true, width: width)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .modifier(KingsFlipFace(angle: angle, front: false))
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .scaleEffect(landed ? 1 : 1.12)
        .rotationEffect(.degrees(landed ? -4 : 3))
        .onAppear {
            guard angle == 0 else { return }
            if PartyFX.slow && !reduceMotion {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.7).delay(delay)) {
                    angle = 180
                }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.45).delay(delay + 0.4)) {
                    landed = true
                }
            } else {
                angle = 180
                landed = true
            }
        }
    }
}

/// The deck sinks a little under your finger.
private struct KingsPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .offset(y: configuration.isPressed ? 4 : 0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// A gentle bob that says "tap me". Still under Reduce Motion.
private struct KingsBob: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if on && !reduceMotion && PartyFX.slow {
            content
                .phaseAnimator([CGFloat(0), -6, 0]) { shown, lift in
                    shown.offset(y: lift)
                } animation: { _ in
                    .easeInOut(duration: 0.7)
                }
        } else {
            content
        }
    }
}

/// A sticker that jumps when `trigger` changes, like a crown lighting up. Still under Reduce Motion.
private struct KingsJump: ViewModifier {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion || !PartyFX.slow {
            content
        } else {
            content
                .phaseAnimator([CGFloat(1), 1.3, 0.92, 1], trigger: trigger) { shown, scale in
                    shown
                        .scaleEffect(scale)
                        .rotationEffect(.degrees(scale > 1.1 ? -10 : 0))
                } animation: { _ in
                    .spring(response: 0.22, dampingFraction: 0.5)
                }
        }
    }
}

/// Drops in from above and lands with a bounce, like a crown put on a head. Under Reduce Motion it fades in.
private struct KingsDrop: ViewModifier {
    let delay: Double
    @State private var landed = !PartyFX.slow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .offset(y: landed || reduceMotion ? 0 : -260)
            .scaleEffect(landed || reduceMotion ? 1 : 1.5)
            .opacity(landed ? 1 : 0)
            .onAppear {
                guard !landed else { return }
                if reduceMotion {
                    withAnimation(.easeIn(duration: 0.3).delay(delay)) { landed = true }
                } else {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.55).delay(delay)) { landed = true }
                }
            }
    }
}

/// "Called it!" on the phone of whoever got the color right, once the card has turned over.
private struct KingsCallFlash: View {
    let right: Bool
    @Environment(\.partyOnTV) private var onTV

    private var delay: Double { PartyFX.slow ? 0.9 : 0 }

    var body: some View {
        Text(L(right ? "kings.call.right" : "kings.call.wrong"))
            .font(Theme.rounded(right ? 24 : 15, .black))
            .foregroundStyle(right ? Theme.ink : Color.white)
            .padding(.horizontal, right ? 20 : 14)
            .padding(.vertical, 8)
            .stickerCapsule(right ? Theme.gold : Theme.surface2, depth: 3, line: 2.5)
            .padding(.bottom, 3)
            .frame(maxWidth: .infinity)
            .partyPop(delay: delay, slam: right)
            .accessibilityIdentifier("kings-called")
            .onAppear {
                guard right, !onTV else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    PartyFX.play(.land)
                }
            }
    }
}

struct KingsScreen: View {
    let view: KingsRules.View
    let ctx: PartyContext
    @State private var text = ""
    @FocusState private var typing: Bool
    @Environment(\.partyOnTV) private var onTV

    /// A real big screen, which nobody can scroll or tap.
    private var stage: Bool { onTV && ctx.seat < 0 }
    private var accent: Color { PartyGame.kings.accent }
    private var accent2: Color { PartyGame.kings.accent2 }

    /// This screen plays the turn: the drawer's own phone, the phone in the middle,
    /// or the host's when the drawer dropped out.
    private var drives: Bool {
        guard !onTV, view.phase != .over else { return false }
        return view.myTurn || (ctx.isHost && (ctx.pass || view.onePhone || view.currentAway))
    }

    /// This screen hands out strikes: the drawer, the host, or the phone in the middle.
    private var judges: Bool {
        !onTV && (view.phase == .draw || view.phase == .card) && (view.myTurn || ctx.isHost || ctx.pass)
    }

    private func send(_ action: KingsRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    var body: some View {
        PartyPage(game: .kings, kicker: kicker) {
            if view.phase != .over {
                tableBar
            }
            switch view.phase {
            case .draw: drawStage
            case .card: cardStage
            case .over: overStage
            }
        }
        .partySuspense(view.phase == .over ? "kings-over-\(view.games)" : nil, game: .kings, title: L("kings.suspense"), bad: !view.endedEarly)
        .onChange(of: view.turn) { _, _ in
            text = ""
            typing = false
        }
        .onChange(of: view.phase) { _, now in
            guard now == .card, !onTV else { return }
            PartyFX.sound("flip")
            PartyFX.tap()
        }
        .onChange(of: view.kings) { before, now in
            guard now > before, now < KingsRules.kingsToEnd, !onTV else { return }
            PartyFX.play(.strike)
        }
    }

    private var kicker: String {
        switch view.phase {
        case .draw, .card:
            return L("kings.kicker", ["n": String(view.left), "k": String(view.kings)])
        case .over:
            return L("kings.kicker.over")
        }
    }

    /// What to do right now, in one short line.
    private func cue(_ text: String, glyph: String = "tap") -> some View {
        Label(text, glyph: glyph, size: stage ? 20 : 16)
            .font(Theme.rounded(stage ? 19 : 15, .heavy))
            .foregroundStyle(Theme.gold)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("kings-cue")
    }

    // MARK: Drawing

    @ViewBuilder
    private var drawStage: some View {
        deckPile
        if drives {
            Button {
                PartyFX.sound("whoosh")
                PartyFX.tap()
                send(.draw(turn: view.turn))
            } label: {
                Label(view.myTurn || view.onePhone || ctx.pass ? L("kings.draw") : L("kings.draw.for", ["name": view.currentName]), glyph: "tap")
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("kings-draw")
        } else if stage {
            cue(L("kings.cue.stage", ["name": view.currentName]), glyph: "phone")
        } else {
            cue(L("kings.cue.wait", ["name": view.currentName]), glyph: "hourglass")
            callPanel
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skip(turn: view.turn)) })
        }
        HostLine(text: drawLine)
        potCard
        powersPanel
        strikeBoard
    }

    // MARK: Calling the card

    /// Something to tap while someone else draws: the color of the next card. It closes by itself
    /// when the card comes out.
    @ViewBuilder
    private var callPanel: some View {
        if view.canBet == true && !ctx.pass && !onTV {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(L("kings.call.title"))
                        .font(Theme.rounded(20, .black))
                    Spacer(minLength: 0)
                    if let count = view.betCount, count > 0 {
                        Text(L(count == 1 ? "kings.call.count.one" : "kings.call.count", ["n": String(count)]))
                            .font(Theme.rounded(13, .heavy))
                            .opacity(0.8)
                    }
                }
                Text(view.myBet == nil ? L("kings.call.detail", ["name": view.currentName]) : L("kings.call.made"))
                    .font(Theme.rounded(14, .bold))
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    callButton(red: true)
                    callButton(red: false)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .sticker(Theme.surface2, radius: 22, depth: 4)
            .padding(.bottom, 4)
        }
    }

    private func callButton(red: Bool) -> some View {
        let chosen = view.myBet == red
        let suit: PlayingCard.Suit = red ? .hearts : .spades
        let fill: Color = red ? Color(hex: "#E11D48") : Theme.ink
        return Button {
            guard !chosen else { return }
            PartyFX.play(.pick)
            send(.callIt(red: red, turn: view.turn))
        } label: {
            HStack(spacing: 8) {
                SuitMark(suit: suit, size: 32, chip: true)
                    .accessibilityHidden(true)
                Text(L(red ? "kings.call.red" : "kings.call.black"))
                    .font(Theme.rounded(22, .black))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(chosen ? Theme.ink : Color.white)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 62)
            .sticker(chosen ? Theme.gold : fill, radius: 18, depth: 4)
            .padding(.bottom, 4)
            .opacity(view.myBet == nil || chosen ? 1 : 0.65)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier(red ? "kings-call-red" : "kings-call-black")
    }

    /// How the calls went, right under the card. The names wait for the flip, so they never spoil it.
    @ViewBuilder
    private var callResult: some View {
        if !onTV, let right = view.calledIt {
            KingsCallFlash(right: right)
                .id("called-\(view.turn)")
        }
        if let names = view.calledRight, !names.isEmpty {
            Text(names.count > 4 ? L("kings.call.many", ["n": String(names.count)]) : L("kings.call.who", ["names": PartyNames.list(names)]))
                .font(Theme.rounded(stage ? 20 : 14, .heavy))
                .foregroundStyle(Theme.gold)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .partyPop(delay: PartyFX.slow ? 1.1 : 0)
                .id("called-who-\(view.turn)")
        }
    }

    /// The Host opens the game, and calls out how close the fourth King is after that.
    private var drawLine: String? {
        if view.history.isEmpty {
            return HostSays("kings.first", ["name": view.currentName], salt: String(view.games) + view.currentName)
        }
        if view.kings == KingsRules.kingsToEnd - 1 {
            return HostSays("kings.edge", ["name": view.currentName], salt: String(view.turn) + view.currentName)
        }
        return nil
    }

    /// The face-down deck: a real stack that gets thinner as the game goes, with whose turn it is.
    /// On the drawer's phone it bobs, and a tap draws the top card.
    private var deckPile: some View {
        let width: CGFloat = stage ? 170 : 132
        let layers = max(1, min(6, (view.left + 9) / 10))
        return VStack(spacing: 12) {
            Text(view.myTurn ? L("kings.yourTurn") : L("kings.turn", ["name": view.currentName]))
                .font(Theme.rounded(stage ? 34 : 28, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Button {
                drawTapped()
            } label: {
                deckStack(width: width, layers: layers)
                    .modifier(KingsBob(on: drives))
            }
            .buttonStyle(KingsPressStyle())
            .disabled(!drives)
            .accessibilityLabel(L("kings.deck.a11y", ["n": String(view.left)]))
            .accessibilityIdentifier("kings-deck")
            if !view.history.isEmpty {
                recentCards
            }
        }
        .frame(maxWidth: .infinity)
        .id("deck-\(view.turn)")
        .partyPop()
    }

    private func drawTapped() {
        guard drives else { return }
        PartyFX.sound("whoosh")
        PartyFX.tap()
        send(.draw(turn: view.turn))
    }

    /// Face-down cards piled up: the lower ones peek out underneath, a little crooked.
    private func deckStack(width: CGFloat, layers: Int) -> some View {
        ZStack {
            ForEach(0..<layers, id: \.self) { layer in
                let depth = layers - 1 - layer
                PlayingCardView(card: nil, faceUp: false, width: width, back: accent, back2: accent2)
                    .rotationEffect(.degrees(depth == 0 ? 0 : Double(depth % 3 - 1) * 2.5))
                    .offset(x: CGFloat(depth) * -1.5, y: CGFloat(depth) * 4)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, CGFloat(layers) * 4 + 8)
    }

    /// The last few cards, small, so the room remembers what just happened.
    private var recentCards: some View {
        VStack(spacing: 6) {
            Text(L("kings.recent").uppercased())
                .font(Theme.rounded(11, .black))
                .foregroundStyle(Theme.muted)
            HStack(spacing: -8) {
                ForEach(Array(view.history.enumerated()), id: \.offset) { item in
                    PlayingCardView(card: item.element, faceUp: true, width: 34)
                        .rotationEffect(.degrees(Double(item.offset % 3 - 1) * 4))
                }
            }
        }
    }

    // MARK: A card

    @ViewBuilder
    private var cardStage: some View {
        if let drawn = view.drawn {
            cardHero(drawn)
            callResult
            ruleCard(drawn)
            HostLine(text: cardLine(drawn))
            choice(drawn)
            if drives {
                Button {
                    PartyFX.sound("pop")
                    PartyFX.tap()
                    send(.next(turn: view.turn))
                } label: {
                    Label(L("kings.next", ["name": view.nextName]), glyph: "forward")
                }
                .buttonStyle(BigButtonStyle.color(accent))
                .accessibilityIdentifier("kings-next")
            } else if stage {
                cue(L("kings.cue.stage.card", ["name": view.currentName]), glyph: "phone")
            } else {
                PartyNote(L("kings.watch", ["name": view.currentName]))
                PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skip(turn: view.turn)) })
            }
            potCard
            powersPanel
            strikeBoard
        }
    }

    /// The card flips over next to the big sticker for what it does, with its name in the card's own color.
    private func cardHero(_ drawn: KingsRules.Drawn) -> some View {
        let cardWidth: CGFloat = stage ? 150 : 104
        let art: CGFloat = stage ? 170 : 118
        let kind = drawn.kind
        return VStack(spacing: 10) {
            Text(L("kings.drew", ["name": view.currentName]).uppercased())
                .font(Theme.rounded(stage ? 16 : 13, .black))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(alignment: .center, spacing: stage ? 28 : 14) {
                KingsFlipCard(card: drawn.card, width: cardWidth)
                    .id("flip-\(view.turn)")
                StickerIcon(name: kind.sticker, size: art)
                    .modifier(KingsBob(on: kind == .crown))
                    .partyPop(delay: PartyFX.slow ? 0.55 : 0, slam: true)
                    .id("art-\(view.turn)")
            }
            .frame(maxWidth: .infinity)
            Text(drawn.title)
                .font(Theme.rounded(stage ? 40 : 30, .black))
                .foregroundStyle(kind.darkText ? Theme.ink : Color.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .stickerCapsule(kind.color, depth: 4, line: 3)
                .partyPop(delay: PartyFX.slow ? 0.7 : 0)
                .id("title-\(view.turn)")
                .accessibilityIdentifier("kings-title")
            if kind == .crown {
                Text(L("kings.kingOf", ["n": String(drawn.kingNumber), "of": String(KingsRules.kingsToEnd)]))
                    .font(Theme.rounded(stage ? 18 : 14, .black))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .stickerCapsule(accent2, depth: 2, line: 2)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func cardLine(_ drawn: KingsRules.Drawn) -> String? {
        let moment = drawn.kind == .crown ? "kings.king\(drawn.kingNumber)" : "kings.drew." + drawn.kind.rawValue
        return HostSays(moment, ["name": view.currentName], salt: String(view.turn) + view.currentName)
    }

    private func promptLabel(_ kind: KingsRules.Kind) -> String {
        switch kind {
        case .you, .me: return L("kings.prompt.dare")
        case .never: return L("kings.prompt.never")
        case .categories: return L("kings.prompt.category")
        case .rhyme: return L("kings.prompt.rhyme")
        default: return ""
        }
    }

    private func ruleCard(_ drawn: KingsRules.Drawn) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    StickerIcon(name: drawn.kind.sticker, size: stage ? 28 : 24)
                    Text(L("kings.rule.kicker").uppercased())
                }
                .font(Theme.rounded(stage ? 14 : 12, .black))
                .foregroundStyle(drawn.kind.darkText ? Theme.ink : Color.white)
                .padding(.leading, 6)
                .padding(.trailing, 11)
                .padding(.vertical, 4)
                .stickerCapsule(drawn.kind.color, depth: 2, line: 2)
                Spacer(minLength: 0)
                if drawn.wild {
                    Label(L("kings.wild"), glyph: "flame", size: 13)
                        .font(Theme.rounded(12, .black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .stickerCapsule(Theme.danger, depth: 2, line: 2)
                }
            }
            Text(drawn.rule)
                .font(Theme.rounded(stage ? 22 : 18, .heavy))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("kings-rule")
            if !drawn.prompt.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(promptLabel(drawn.kind).uppercased())
                        .font(Theme.rounded(11, .black))
                        .foregroundStyle(drawn.kind.darkText ? accent : drawn.kind.color)
                    Text(drawn.prompt)
                        .font(Theme.rounded(stage ? 28 : 22, .black))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("kings-prompt")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .sticker(Color.white, radius: 18, depth: 3, line: 2.5)
                .padding(.bottom, 3)
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .sticker(Theme.paper, radius: 24, depth: 6)
        .padding(.bottom, 6)
        .partyPop(delay: PartyFX.slow ? 0.35 : 0)
        .id("rule-\(view.turn)")
        .accessibilityElement(children: .combine)
    }

    // MARK: Choices

    private var otherChoices: [PartyChoice] {
        view.players
            .filter { $0.seat != view.current && !$0.away }
            .map { PartyChoice(seat: $0.seat, name: $0.name) }
    }

    @ViewBuilder
    private func choice(_ drawn: KingsRules.Drawn) -> some View {
        switch drawn.kind {
        case .you:
            pickChoice(drawn, prompt: L("kings.pick.you"), confirmKey: "kings.pick.you.confirm")
            if let target = drawn.target, let targetName = drawn.targetName {
                PartyPill(text: L("kings.you.picked", ["name": targetName]), color: accent)
                dareOutcome(doer: target, doerName: targetName)
            }
        case .me:
            dareOutcome(doer: view.current, doerName: view.currentName)
        case .mate:
            pickChoice(drawn, prompt: L("kings.pick.mate"), confirmKey: "kings.pick.mate.confirm")
            if let targetName = drawn.targetName {
                PartyPill(text: L("kings.mate.picked", ["name": view.currentName, "mate": targetName]), color: accent)
            }
        case .rule:
            writeChoice(drawn, prompt: L("kings.rule.prompt"), placeholder: L("kings.rule.placeholder"), sendKey: "kings.rule.send", doneKey: "kings.rule.done")
        case .crown:
            writeChoice(drawn, prompt: L("kings.crown.prompt"), placeholder: L("kings.crown.placeholder"), sendKey: "kings.crown.send", doneKey: "kings.crown.done")
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func pickChoice(_ drawn: KingsRules.Drawn, prompt: String, confirmKey: String) -> some View {
        if drawn.target == nil {
            if drives && !otherChoices.isEmpty {
                PartySection(prompt)
                PartyPicker(choices: otherChoices, accent: accent, confirmKey: confirmKey) { seat in
                    send(.pick(seat: seat, turn: view.turn))
                }
                .id("picker-\(view.turn)")
            } else if !onTV {
                PartyNote(L("kings.pick.wait", ["name": view.currentName]))
            }
        }
    }

    /// The dare is done, or skipped for two strikes.
    @ViewBuilder
    private func dareOutcome(doer: Int, doerName: String) -> some View {
        if judges && view.turnStrikes == 0 {
            Button {
                PartyFX.play(.strike)
                send(.strike(seat: doer, count: 2, turn: view.turn))
            } label: {
                Label(L("kings.dare.skip", ["name": doerName]), glyph: "close")
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("kings-dare-skip")
        }
    }

    @ViewBuilder
    private func writeChoice(_ drawn: KingsRules.Drawn, prompt: String, placeholder: String, sendKey: String, doneKey: String) -> some View {
        if let written = drawn.written {
            VStack(alignment: .leading, spacing: 4) {
                Text(L(doneKey, ["name": view.currentName]).uppercased())
                    .font(Theme.rounded(11, .black))
                    .opacity(0.8)
                Text(written)
                    .font(Theme.rounded(18, .heavy))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .sticker(accent, radius: 18, depth: 4)
            .padding(.bottom, 4)
            .partyPop()
        } else if drives {
            PartySection(prompt)
            PartyField(text: $text, placeholder: placeholder, limit: KingsRules.maxText, id: "kings-field", lines: 2, typing: $typing)
            if !drawn.ideas.isEmpty {
                ideaChips(drawn.ideas)
            }
            let ready = !KingsRules.clean(text).isEmpty
            Button(L(sendKey)) {
                typing = false
                PartyFX.play(.send)
                send(.write(text: text, turn: view.turn))
            }
            .buttonStyle(ready ? BigButtonStyle.color(accent2) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("kings-write")
        } else if !onTV {
            PartyNote(L("kings.write.wait", ["name": view.currentName]))
        }
    }

    private func ideaChips(_ ideas: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(L("kings.ideas"), glyph: "dice", size: 14)
                .font(Theme.rounded(12, .black))
                .foregroundStyle(Theme.muted)
            ForEach(Array(ideas.enumerated()), id: \.offset) { item in
                Button {
                    PartyFX.play(.pick)
                    typing = false
                    text = item.element
                } label: {
                    Text(item.element)
                        .font(Theme.rounded(14, .heavy))
                        .foregroundStyle(text == item.element ? Theme.ink : Color.white)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .sticker(text == item.element ? Theme.gold : Theme.surface2, radius: 14, depth: 3, line: 2.5)
                        .padding(.bottom, 3)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("kings-idea-\(item.offset)")
            }
        }
    }

    // MARK: The table

    /// Always on top while playing: the King counter made of crowns, and the pot of punishments.
    /// A crown jumps as it lights up, and the pot jumps when a King lands or a punishment goes in.
    private var tableBar: some View {
        let crownSize: CGFloat = stage ? 54 : 40
        let potSize: CGFloat = stage ? 104 : 76
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: stage ? 6 : 2) {
                    ForEach(0..<KingsRules.kingsToEnd, id: \.self) { index in
                        StickerIcon(name: index < view.kings ? KingsArt.crown : KingsArt.crownEmpty, size: crownSize)
                            .modifier(KingsJump(trigger: index < view.kings ? 1 : 0))
                    }
                }
                Text(L("kings.count", ["n": String(view.kings), "of": String(KingsRules.kingsToEnd)]))
                    .font(Theme.rounded(stage ? 20 : 16, .black))
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(L("kings.left", ["n": String(view.left)]))
                    .font(Theme.rounded(stage ? 15 : 12.5, .bold))
                    .opacity(0.8)
                    .contentTransition(.numericText())
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("kings-counter")
            Spacer(minLength: 0)
            ZStack(alignment: .topTrailing) {
                StickerIcon(name: KingsArt.pot(view.crown.count), size: potSize)
                    .modifier(KingsJump(trigger: view.kings * 100 + view.crown.count))
                Text(String(view.crown.count))
                    .font(Theme.rounded(stage ? 20 : 16, .black))
                    .foregroundStyle(Theme.ink)
                    .frame(width: stage ? 34 : 27, height: stage ? 34 : 27)
                    .background(Circle().fill(accent2))
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
                    .contentTransition(.numericText())
                    .offset(x: 4, y: -2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("kings.pot.title") + ", " + String(view.crown.count))
        }
        .foregroundStyle(.white)
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .sticker(Theme.surface2, radius: 20, depth: 4)
        .padding(.bottom, 4)
    }

    /// The Crown: every punishment waiting for whoever draws the fourth King.
    private var potCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                StickerIcon(name: KingsArt.pot(view.crown.count), size: stage ? 46 : 38)
                Text(L("kings.pot.title"))
                    .font(Theme.rounded(stage ? 21 : 18, .black))
                Spacer(minLength: 0)
                Text(String(view.crown.count))
                    .font(Theme.rounded(18, .black))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(accent2))
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
            }
            if view.crown.isEmpty {
                Text(L("kings.pot.empty"))
                    .font(Theme.rounded(14, .semibold))
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(view.crown.enumerated()), id: \.offset) { item in
                    entryRow(number: item.offset + 1, entry: item.element)
                }
                Text(L("kings.pot.detail"))
                    .font(Theme.rounded(12.5, .bold))
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(accent, radius: 22, depth: 5)
        .padding(.bottom, 5)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("kings-pot")
    }

    private func entryRow(number: Int, entry: KingsRules.Entry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(String(number))
                .font(Theme.rounded(13, .black))
                .foregroundStyle(Theme.ink)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.gold))
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.text)
                    .font(Theme.rounded(15, .heavy))
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("kings.by", ["name": entry.by]))
                    .font(Theme.rounded(11.5, .bold))
                    .opacity(0.7)
            }
        }
    }

    /// Who holds a power right now, and every house rule. The reminder the group always argues about.
    @ViewBuilder
    private var powersPanel: some View {
        let anyPower = view.thumbMaster != nil || view.questionMaster != nil || view.mates.count == 2
        if anyPower || !view.houseRules.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(L("kings.powers.title").uppercased())
                    .font(Theme.rounded(12, .black))
                    .opacity(0.7)
                if let thumb = view.thumbMaster {
                    powerRow(sticker: KingsRules.Kind.thumb.sticker, text: L("kings.power.thumb", ["name": thumb]))
                }
                if let master = view.questionMaster {
                    powerRow(sticker: KingsRules.Kind.question.sticker, text: L("kings.power.question", ["name": master]))
                }
                if view.mates.count == 2 {
                    powerRow(sticker: KingsRules.Kind.mate.sticker, text: L("kings.power.mates", ["a": view.mates[0], "b": view.mates[1]]))
                }
                if !view.houseRules.isEmpty {
                    HStack(spacing: 6) {
                        StickerIcon(name: KingsRules.Kind.rule.sticker, size: 26)
                        Text(L("kings.rules.title").uppercased())
                            .font(Theme.rounded(12, .black))
                            .opacity(0.7)
                    }
                    .padding(.top, 4)
                    ForEach(Array(view.houseRules.enumerated()), id: \.offset) { item in
                        entryRow(number: item.offset + 1, entry: item.element)
                    }
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .sticker(Theme.surface, radius: 22, depth: 4)
            .padding(.bottom, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("kings-powers")
        }
    }

    private func powerRow(sticker: String, text: String) -> some View {
        HStack(spacing: 10) {
            StickerIcon(name: sticker, size: stage ? 44 : 34)
            Text(text)
                .font(Theme.rounded(15, .heavy))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    /// Everyone's strikes. The drawer or the host taps a name to give them one.
    private var strikeBoard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(L("kings.strikes").uppercased())
                    .font(Theme.rounded(13, .black))
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                if judges && view.turnStrikes > 0 {
                    Button {
                        PartyFX.tap()
                        send(.undo(turn: view.turn))
                    } label: {
                        Label(L("kings.undo"), glyph: "undo", size: 14)
                            .font(Theme.rounded(13, .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .stickerCapsule(Theme.surface2, depth: 2, line: 2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("kings-undo")
                }
            }
            if judges {
                PartyNote(L(view.mates.count == 2 ? "kings.strikes.hint.mates" : "kings.strikes.hint"))
            }
            FlowLayout(spacing: 8) {
                ForEach(view.players) { player in
                    strikeChip(player)
                }
            }
            // A crowded tie isn't worth a line yet, and the last card's names wait for the next turn.
            if view.phase == .draw, let best = view.bestCallers, !best.isEmpty, best.count <= 3 {
                PartyNote(L("kings.call.leader", ["names": PartyNames.list(best), "n": String(view.bestCalls ?? 0)]))
            }
        }
        .padding(.top, 4)
    }

    private func strikeChip(_ player: KingsRules.Player) -> some View {
        let up = player.seat == view.current
        let mated = view.mates.contains(player.name)
        return Button {
            PartyFX.play(.strike)
            send(.strike(seat: player.seat, count: 1, turn: view.turn))
        } label: {
            HStack(spacing: 6) {
                if mated {
                    Glyph("heart-fill", size: 12)
                }
                Text(player.name)
                    .font(Theme.rounded(14, .heavy))
                    .lineLimit(1)
                    .strikethrough(player.away)
                Text(String(player.strikes))
                    .font(Theme.rounded(13, .black))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(minWidth: 22, minHeight: 22)
                    .background(Circle().fill(player.strikes > 0 ? Theme.danger : Theme.ink.opacity(0.35)))
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: player.strikes)
            }
            .foregroundStyle(up ? Theme.ink : Color.white)
            .padding(.leading, 12)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .stickerCapsule(up ? accent2 : Theme.surface2, depth: 3, line: 2.5)
            .opacity(player.away ? 0.45 : 1)
            .padding(.bottom, 3)
        }
        .buttonStyle(.plain)
        .disabled(!judges || player.away)
        .accessibilityLabel(L("kings.strike.a11y", ["name": player.name, "n": String(player.strikes)]))
        .accessibilityIdentifier("kings-strike-\(player.seat)")
    }

    // MARK: Finale

    private var crownedNames: String {
        PartyNames.list(view.crowned)
    }

    private var finaleTitle: String {
        if view.crowned.isEmpty {
            return L("kings.final.nobody")
        }
        if view.endedEarly {
            return L("kings.final.early", ["name": crownedNames])
        }
        return L("kings.final.fourth", ["name": crownedNames])
    }

    private var finaleLine: String? {
        if view.crowned.isEmpty {
            return HostSays("kings.clean", [:], salt: String(view.games))
        }
        let moment = view.endedEarly ? "kings.early" : "kings.fourth"
        return HostSays(moment, ["name": crownedNames, "n": String(view.crown.count)], salt: String(view.games) + crownedNames)
    }

    /// Whoever pays the stakes: the most strikes, or the Crown's owner when nobody took a strike.
    private var stakesLosers: [String] {
        view.mostStrikes.isEmpty ? view.crowned : view.mostStrikes
    }

    @ViewBuilder
    private var overStage: some View {
        finaleHeader
        HostLine(text: finaleLine, delay: 0.9)
        finalePot
        standings
        if let best = view.bestCallers, !best.isEmpty {
            PartySection(L("kings.call.best"))
            PartyRow(title: PartyNames.list(best), detail: "", value: L("kings.call.points", ["n": String(view.bestCalls ?? 0)]))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("kings-best-caller")
        }
        if !stakesLosers.isEmpty {
            PartySection(L("kings.final.stakes"))
            PunishmentCard(
                loser: stakesLosers.joined(separator: " & "),
                stakes: ctx.stakes,
                game: PartyGame.kings.title,
                canRecord: !onTV,
                shared: ctx.forfeit,
                draw: ctx.setForfeit,
                drawer: ctx.hostName
            )
            .partyPop(delay: PartyFX.slow ? 1.4 : 0)
        }
        if !onTV {
            NightAwardsButton(result: NightResult.kings(view))
        }
        if ctx.isHost && !onTV {
            PartyAgainButtons(ctx: ctx, accent: accent, again: PartyCoder.encode(KingsRules.Action.again))
        } else if !ctx.pass && !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The big moment: the fourth King flips, the crown drops onto it, all four crowns light, confetti.
    private var finaleHeader: some View {
        let cardWidth: CGFloat = stage ? 170 : 132
        let crownSize: CGFloat = stage ? 150 : 112
        return VStack(spacing: 12) {
            ZStack(alignment: .top) {
                if !view.endedEarly, let drawn = view.drawn, drawn.kind == .crown {
                    KingsFlipCard(card: drawn.card, width: cardWidth, delay: 0.3)
                        .id("final-\(view.games)")
                        .padding(.top, crownSize * 0.55)
                    StickerIcon(name: KingsArt.crown, size: crownSize)
                        .rotationEffect(.degrees(-8))
                        .modifier(KingsDrop(delay: 1.0))
                        .id("final-crown-\(view.games)")
                } else {
                    StickerIcon(name: view.crowned.isEmpty ? KingsArt.crownEmpty : KingsArt.crown, size: crownSize)
                        .partyPop(slam: true)
                }
            }
            .frame(maxWidth: .infinity)
            .background {
                RadialGradient(colors: [Theme.gold.opacity(0.4), Theme.gold.opacity(0)], center: .center, startRadius: 10, endRadius: stage ? 260 : 190)
                    .allowsHitTesting(false)
            }
            HStack(spacing: stage ? 8 : 4) {
                ForEach(0..<KingsRules.kingsToEnd, id: \.self) { index in
                    StickerIcon(name: index < view.kings ? KingsArt.crown : KingsArt.crownEmpty, size: stage ? 50 : 38)
                        .partyPop(delay: PartyFX.slow ? 1.3 + Double(index) * 0.12 : 0)
                }
            }
            .accessibilityHidden(true)
            Text(L("kings.final.kicker"))
                .font(Theme.rounded(stage ? 18 : 15, .black))
                .foregroundStyle(Theme.gold)
            Text(finaleTitle)
                .font(Theme.rounded(stage ? 44 : 34, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .partyPop(delay: PartyFX.slow ? 1.5 : 0, slam: true)
                .accessibilityIdentifier("kings-crowned")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
        .padding(.vertical, 8)
        .overlay(alignment: .top) {
            if !view.crowned.isEmpty && PartyFX.slow {
                ConfettiBurst(colors: [accent, accent2, Theme.gold, Theme.pink, Color.white], count: stage ? 140 : 90)
                    .frame(height: 620)
                    .offset(y: -80)
                    .allowsHitTesting(false)
            }
        }
    }

    /// The pot, now with a name on it, and a camera to film it for the Hall of Shame.
    @ViewBuilder
    private var finalePot: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                StickerIcon(name: KingsArt.pot(view.crown.count), size: stage ? 64 : 52)
                Text(view.crowned.isEmpty ? L("kings.pot.title") : L("kings.final.pot", ["name": crownedNames]))
                    .font(Theme.rounded(19, .black))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if view.crown.isEmpty {
                Text(L("kings.final.potEmpty"))
                    .font(Theme.rounded(15, .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(view.crown.enumerated()), id: \.offset) { item in
                    entryRow(number: item.offset + 1, entry: item.element)
                }
            }
            if !onTV && !view.crowned.isEmpty && !view.crown.isEmpty {
                RecordShameButton(
                    loser: crownedNames,
                    punishment: view.crown.map { $0.text }.joined(separator: " / "),
                    game: PartyGame.kings.title
                )
                .padding(.top, 4)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(accent, radius: 24, depth: 6)
        .padding(.bottom, 6)
        .partyPop(delay: PartyFX.slow ? 0.9 : 0)
        .accessibilityIdentifier("kings-final-pot")
    }

    /// Strikes from fewest to most. Clean hands at the top.
    private var standings: some View {
        let ranked = view.players.sorted { $0.strikes != $1.strikes ? $0.strikes < $1.strikes : $0.seat < $1.seat }
        let fewest = ranked.first?.strikes ?? 0
        let most = ranked.last?.strikes ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            PartySection(L("kings.final.strikes"))
            ForEach(ranked) { player in
                PartyRow(
                    title: player.name,
                    detail: standingDetail(player, fewest: fewest, most: most),
                    value: L(player.strikes == 1 ? "kings.strike.one" : "kings.strike.many", ["n": String(player.strikes)]),
                    highlight: most > fewest && player.strikes == fewest
                )
            }
        }
    }

    private func standingDetail(_ player: KingsRules.Player, fewest: Int, most: Int) -> String {
        if view.crowned.contains(player.name) {
            return L("kings.final.wearsCrown")
        }
        if most > fewest && player.strikes == most {
            return L("kings.final.most")
        }
        if most > fewest && player.strikes == fewest {
            return L("kings.final.cleanest")
        }
        return ""
    }
}
