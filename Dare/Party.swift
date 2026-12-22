import Foundation
import Observation

// The party room: games played on everyone's phone, or on one phone passed around.
//
// The rules of a game live on one phone only (the host, or the single phone in pass mode).
// Every player's phone shows a "view" the rules make for that seat, and sends back actions.
// In pass mode the same views are shown on one phone, behind a "pass the phone" curtain
// whenever a player has something private to see or do.

/// The games played through a party room.
enum PartyGame: String, Codable, CaseIterable, Identifiable {
    /// The imposter game: everyone gets the secret word except the Imposter.
    case blend
    /// Hidden roles: Devils at a house party after midnight.
    case night
    /// Two teams, one-word clues, a board of twenty words.
    case links
    /// Everyone finishes the same line, then votes for the funniest.
    case punch
    /// Everyone answers a question about themselves, then guesses who wrote what.
    case whosaid
    /// Draw, guess, draw again: chains that travel around the group.
    case doodle
    /// Everyone rates themselves on a scale and guesses where the room lands.
    case vibe
    /// Quick trivia with everyone's phone as a buzzer.
    case buzz
    /// Two truths and a fib about yourself. The room hunts for the fib.
    case fib
    /// Everyone fills the bowl with words, then two teams describe, one-word and act them out.
    case fishbowl
    /// A deck where every card is a rule. Whoever draws the fourth King does every punishment in the pot.
    case kings
    /// Pass cards around fast to make four of a kind, then grab a spoon. The last one to grab gets a letter.
    case spoons
    /// Four aces race down a track of cards. Everyone backs a suit.
    case derby
    /// Four guesses in a row about the next card. Miss one and you start again.
    case bus
    /// Play cards face down and claim what they are. Anyone can call Cheat.
    case cheat
    /// One player answers a this-or-that about themselves, everyone else guesses what they picked.
    case sync
    /// Who is most likely to? Everyone votes for a name at once and the room's pick is called out.
    case mostly
    /// Everyone answers the same prompt and scores for every person who said the same thing.
    case greatminds
    /// Secret numbers, a scale, and the whole room standing up in order.
    case lineup
    /// Number questions: guess, then back the guess you think is closest.
    case ballpark
    /// One letter, six categories, a clock. Only answers nobody else wrote score.
    case blitz
    /// Secret missions on each other while everyone hangs out.
    case missions
    /// Everyone gives the guesser a one word clue, and matching clues cancel out.
    case oneclue

    var id: String { rawValue }
    var title: String { L("party.\(rawValue).title") }
    var tagline: String { L("party.\(rawValue).tagline") }
    var icon: String { "Icon-game-" + rawValue }

    var minPlayers: Int {
        switch self {
        case .buzz, .kings, .derby, .bus, .sync, .blitz: return 2
        case .greatminds, .lineup, .ballpark, .missions, .oneclue: return 3
        case .spoons, .cheat: return 3
        case .blend, .punch, .whosaid, .doodle, .vibe, .fib, .mostly: return 3
        case .links, .fishbowl: return 4
        case .night: return 5
        }
    }

    /// The most phones one room holds.
    static let roomSize = 24

    /// The most players this game deals in. Spoons and Cheat run out of cards, and the games
    /// where every player takes the stage in turn run too long, so those stay at twelve.
    /// In a bigger room the first twelve play and the rest watch until the next game.
    var maxPlayers: Int {
        switch self {
        case .spoons, .bus, .cheat, .doodle, .fib: return 12
        default: return PartyGame.roomSize
        }
    }

    /// Whether the room offers this game to a group of this size. Ride the Bus and In Sync are
    /// one player at a time while everyone else watches, so a bigger room is not offered them.
    /// They keep their places on Home.
    func suits(_ people: Int) -> Bool {
        switch self {
        case .bus: return people <= 6
        case .sync: return people <= 4
        default: return true
        }
    }

    /// The games to offer first to a group of this size. Small groups get the quick duels and
    /// card games, a houseful gets the ones where everybody plays at once.
    func shines(_ people: Int) -> Bool {
        switch self {
        case .sync, .bus: return people <= 4
        case .cheat, .spoons: return (3...8).contains(people)
        case .buzz, .kings, .derby: return people <= 8
        case .blend, .punch, .whosaid, .doodle, .fib: return (4...12).contains(people)
        case .vibe, .mostly: return people >= 4
        case .links, .fishbowl, .night: return people >= 6
        case .greatminds, .ballpark: return people >= 4
        case .lineup: return (4...16).contains(people)
        case .oneclue: return people >= 4
        case .blitz: return (3...12).contains(people)
        case .missions: return people >= 5
        }
    }

    /// Put away for now: Horse Race and Ride the Bus are all luck once the first pick is in.
    /// Rooms no longer offer them and Home no longer shows them. The code stays.
    static let shelved: Set<PartyGame> = [.derby, .bus]

    var isShelved: Bool { PartyGame.shelved.contains(self) }

    /// Secret Missions needs everyone on their own phone all night. The rest can be passed around.
    var canPass: Bool { self != .missions }

    /// One player at a time holds the phone in pass mode, so handing it back means "your turn is over".
    var isTurnBased: Bool {
        switch self {
        case .cheat, .bus, .kings: return true
        default: return false
        }
    }

    /// Games where everyone types, which go much faster on everyone's own phone.
    var bestOnPhones: Bool {
        switch self {
        case .punch, .whosaid, .doodle, .buzz, .fib, .spoons, .cheat, .greatminds, .ballpark, .blitz, .missions, .oneclue: return true
        default: return false
        }
    }

    func makeRules(players: [String], content: ContentStore, settings: PartySettings = PartySettings()) -> PartyRules? {
        let share = settings.wild
        // One phone passed around has no clocks anyway; on everyone's phones the host picked how long they run.
        PartyTimer.pace = settings.onePhone ? 1 : settings.timer
        switch self {
        case .blend:
            let file = content.partyFile("blend", as: BlendFile.self)
            return BlendRules(players: players, topics: PartyMemory.fresh(WildMix.mix(file?.topics ?? [], file?.wild, share: share), .blend, enough: 12) { $0.name }, undercover: settings.undercover, onePhone: settings.onePhone)
        case .night:
            return NightRules(players: players, onePhone: settings.onePhone)
        case .links:
            let file = content.partyFile("links", as: WordList.self)
            // A board needs plenty of words, so wild words join the regular ones rather than replace them.
            return LinksRules(players: players, words: PartyMemory.fresh(WildMix.mix(file?.words ?? [], file?.wild, share: min(share, 0.5)), .links, enough: 80) { $0 }, onePhone: settings.onePhone)
        case .punch:
            let file = content.partyFile("punch", as: PromptList.self)
            return PunchRules(players: players, prompts: PartyMemory.fresh(WildMix.mix(file?.prompts ?? [], file?.wild, share: share), .punch, enough: 24) { $0 }, onePhone: settings.onePhone)
        case .whosaid:
            let file = content.partyFile("whosaid", as: PromptList.self)
            return WhoSaidRules(players: players, questions: PartyMemory.fresh(WildMix.mix(file?.prompts ?? [], file?.wild, share: share), .whosaid, enough: 16) { $0 }, onePhone: settings.onePhone)
        case .doodle:
            let file = content.partyFile("doodle", as: PromptList.self)
            return DoodleRules(players: players, prompts: PartyMemory.fresh(WildMix.mix(file?.prompts ?? [], file?.wild, share: share), .doodle, enough: 48) { $0 }, onePhone: settings.onePhone)
        case .vibe:
            let file = content.partyFile("vibe", as: VibeFile.self)
            return VibeRules(players: players, scales: PartyMemory.fresh(WildMix.mix(file?.scales ?? [], file?.wild, share: share), .vibe, enough: 16) { $0.q })
        case .buzz:
            let file = content.partyFile("buzz", as: TriviaFile.self)
            return BuzzRules(
                players: players,
                questions: WildMix.mix(file?.questions ?? [], file?.wild, share: share),
                timed: !settings.onePhone && PartyTimer.pace > 0,
                questionsPerGame: BuzzRules.questionCount(players: players.count, onePhone: settings.onePhone)
            )
        case .fib:
            let file = content.partyFile("fib", as: PromptList.self)
            return FibRules(players: players, ideas: PartyMemory.fresh(WildMix.mix(file?.prompts ?? [], file?.wild, share: share), .fib, enough: 40) { $0 }, onePhone: settings.onePhone)
        case .fishbowl:
            let file = content.partyFile("fishbowl", as: WordList.self)
            // "Fill it for me" draws from these, so the heat setting decides how wild the bowl gets.
            return FishbowlRules(
                players: players,
                words: PartyMemory.fresh(WildMix.mix(file?.words ?? [], file?.wild, share: share), .fishbowl, enough: max(120, players.count * 8)) { $0 },
                seconds: settings.onePhone ? FishbowlRules.turnSeconds : PartyTimer.always(FishbowlRules.turnSeconds),
                waitsForPhones: !settings.onePhone
            )
        case .kings:
            return KingsRules(players: players, content: content, settings: settings)
        case .spoons:
            return SpoonsRules(players: players, content: content, settings: settings)
        case .derby:
            return DerbyRules(players: players, content: content, settings: settings)
        case .bus:
            return BusRules(players: players, content: content, settings: settings)
        case .cheat:
            return CheatRules(players: players, content: content, settings: settings)
        case .sync:
            let file = content.partyFile("sync", as: SyncFile.self)
            return SyncRules(players: players, questions: PartyMemory.fresh(WildMix.mix(file?.questions ?? [], file?.wild, share: share), .sync, enough: 20) { $0.q }, onePhone: settings.onePhone)
        case .mostly:
            let file = content.partyFile("mostly", as: PromptList.self)
            return MostlyRules(players: players, prompts: PartyMemory.fresh(WildMix.mix(file?.prompts ?? [], file?.wild, share: share), .mostly, enough: 24) { $0 })
        case .greatminds:
            return GreatMindsRules(players: players, file: content.partyFile("greatminds", as: GreatMindsFile.self), settings: settings)
        case .lineup:
            return LineUpRules(players: players, file: content.partyFile("lineup", as: LineUpFile.self), settings: settings)
        case .ballpark:
            return BallparkRules(players: players, file: content.partyFile("ballpark", as: BallparkFile.self), settings: settings)
        case .blitz:
            return BlitzRules(players: players, file: content.partyFile("blitz", as: BlitzFile.self), settings: settings)
        case .missions:
            return MissionsRules(players: players, file: content.partyFile("missions", as: MissionsFile.self), settings: settings)
        case .oneclue:
            return OneClueRules(players: players, file: content.partyFile("oneclue", as: OneClueFile.self), settings: settings)
        }
    }

    /// What a pretend player does with a view. Used by the tests and the screenshot walkthrough.
    func botAction(view: Data) -> Data? {
        switch self {
        case .blend:
            guard let decoded = PartyCoder.decode(BlendRules.View.self, view), let action = BlendRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .night:
            guard let decoded = PartyCoder.decode(NightRules.View.self, view), let action = NightRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .links:
            guard let decoded = PartyCoder.decode(LinksRules.View.self, view), let action = LinksRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .punch:
            guard let decoded = PartyCoder.decode(PunchRules.View.self, view), let action = PunchRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .whosaid:
            guard let decoded = PartyCoder.decode(WhoSaidRules.View.self, view), let action = WhoSaidRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .doodle:
            guard let decoded = PartyCoder.decode(DoodleRules.View.self, view), let action = DoodleRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .vibe:
            guard let decoded = PartyCoder.decode(VibeRules.View.self, view), let action = VibeRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .buzz:
            guard let decoded = PartyCoder.decode(BuzzRules.View.self, view), let action = BuzzRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .fib:
            guard let decoded = PartyCoder.decode(FibRules.View.self, view), let action = FibRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .fishbowl:
            guard let decoded = PartyCoder.decode(FishbowlRules.View.self, view), let action = FishbowlRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .kings:
            guard let decoded = PartyCoder.decode(KingsRules.View.self, view), let action = KingsRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .spoons:
            guard let decoded = PartyCoder.decode(SpoonsRules.View.self, view), let action = SpoonsRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .derby:
            guard let decoded = PartyCoder.decode(DerbyRules.View.self, view), let action = DerbyRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .bus:
            guard let decoded = PartyCoder.decode(BusRules.View.self, view), let action = BusRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .cheat:
            guard let decoded = PartyCoder.decode(CheatRules.View.self, view), let action = CheatRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .sync:
            guard let decoded = PartyCoder.decode(SyncRules.View.self, view), let action = SyncRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .mostly:
            guard let decoded = PartyCoder.decode(MostlyRules.View.self, view), let action = MostlyRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .greatminds:
            guard let decoded = PartyCoder.decode(GreatMindsRules.View.self, view), let action = GreatMindsRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .lineup:
            guard let decoded = PartyCoder.decode(LineUpRules.View.self, view), let action = LineUpRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .ballpark:
            guard let decoded = PartyCoder.decode(BallparkRules.View.self, view), let action = BallparkRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .blitz:
            guard let decoded = PartyCoder.decode(BlitzRules.View.self, view), let action = BlitzRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .missions:
            guard let decoded = PartyCoder.decode(MissionsRules.View.self, view), let action = MissionsRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        case .oneclue:
            guard let decoded = PartyCoder.decode(OneClueRules.View.self, view), let action = OneClueRules.bot(decoded) else { return nil }
            return PartyCoder.encode(action)
        }
    }
}

/// Choices the host makes before a game starts.
struct PartySettings: Codable, Equatable {
    /// Blend In: the Imposter gets a near-miss word instead of nothing.
    var undercover = false
    /// One phone passed around, so nothing is timed.
    var onePhone = false
    /// How much of the grown-up ("wild") content to mix in: 0 for none, 1 for nothing else.
    var wild = 0.0
    /// How long the clocks run, as a share of the normal time: 0 for no timer. See `PartyTimer`.
    var timer = 1.0

    init(undercover: Bool = false, onePhone: Bool = false, wild: Double = 0, timer: Double = 1) {
        self.undercover = undercover
        self.onePhone = onePhone
        self.wild = wild
        self.timer = timer
    }

    // Field by field, so a phone on an older version can still read the room.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        undercover = (try? values.decodeIfPresent(Bool.self, forKey: .undercover)) ?? false
        onePhone = (try? values.decodeIfPresent(Bool.self, forKey: .onePhone)) ?? false
        wild = (try? values.decodeIfPresent(Double.self, forKey: .wild)) ?? 0
        timer = (try? values.decodeIfPresent(Double.self, forKey: .timer)) ?? 1
    }
}

/// Mixes a game's grown-up content in with the regular content, so that about
/// `share` of what comes up is wild. Rules pick at random from the list they get.
enum WildMix {
    static func mix<T>(_ normal: [T], _ wild: [T]?, share: Double) -> [T] {
        guard let wild = wild, !wild.isEmpty, share > 0 else { return normal }
        if normal.isEmpty || share >= 1 { return wild.shuffled() }
        let regular = Double(normal.count)
        let grown = Double(wild.count)
        if grown / (grown + regular) >= share {
            // More wild content than needed: keep all of the regular, take part of the wild.
            let take = max(1, Int((regular * share / (1 - share)).rounded()))
            return (normal + wild.shuffled().prefix(take)).shuffled()
        }
        // Not enough wild content: keep all of it, take part of the regular.
        let take = max(1, Int((grown * (1 - share) / share).rounded()))
        return (wild + normal.shuffled().prefix(take)).shuffled()
    }
}

/// What each game has shown on this phone lately, oldest first, so tonight's next game brings
/// out lines nobody has seen yet. Trivia keeps a list of its own.
enum PartyMemory {
    /// More than any one game's whole file, so everything gets a turn before anything comes back.
    static let keep = 700

    private static func key(_ game: PartyGame) -> String { "party.seen." + game.rawValue }

    static func recent(_ game: PartyGame) -> [String] {
        UserDefaults.standard.stringArray(forKey: key(game)) ?? []
    }

    static func remember(_ game: PartyGame, _ items: [String]) {
        guard !items.isEmpty else { return }
        let new = Set(items)
        var list = recent(game).filter { !new.contains($0) }
        list.append(contentsOf: items)
        if list.count > keep {
            list.removeFirst(list.count - keep)
        }
        UserDefaults.standard.set(list, forKey: key(game))
    }

    static func remember(_ game: PartyGame, _ item: String) {
        remember(game, [item])
    }

    static func forget(_ game: PartyGame) {
        UserDefaults.standard.removeObject(forKey: key(game))
    }

    /// What to deal from: everything not shown lately. When fewer than `enough` of those are left,
    /// the ones shown longest ago make up the number.
    static func fresh<T>(_ pool: [T], _ game: PartyGame, enough: Int, name: (T) -> String) -> [T] {
        var seen: [String: Int] = [:]
        for (place, text) in recent(game).enumerated() {
            seen[text] = place
        }
        guard !seen.isEmpty else { return pool }
        let unseen = pool.filter { seen[name($0)] == nil }
        guard unseen.count < enough else { return unseen }
        let old = pool.filter { seen[name($0)] != nil }
            .sorted { (seen[name($0)] ?? 0) < (seen[name($1)] ?? 0) }
        return unseen + old.prefix(enough - unseen.count)
    }
}

/// A list of words, for the files in Content/<language>/party.
struct WordList: Codable {
    let words: [String]
    /// Grown-up words, mixed in on a wild night.
    var wild: [String]? = nil
}

/// A list of prompts or questions.
struct PromptList: Codable {
    let prompts: [String]
    /// Grown-up prompts, mixed in on a wild night.
    var wild: [String]? = nil
}

/// Seat numbers. Players are 0, 1, 2 and so on. The host is always seat 0.
enum PartySeat {
    /// The shared screen in pass mode: what everyone may see.
    static let table = -1

    /// The host's own phone, or the shared screen in pass mode, runs the game.
    static func isHost(_ seat: Int) -> Bool {
        seat <= 0
    }
}

/// The rules of one game. They live on the host phone only.
protocol PartyRules: AnyObject {
    var game: PartyGame { get }
    var players: [String] { get }
    /// What one seat may see right now, encoded. `PartySeat.table` gets the shared view.
    func viewData(for seat: Int) -> Data
    /// An action from one seat, encoded. Anything not allowed right now is ignored.
    func perform(_ action: Data, from seat: Int)
    /// True while this seat has something private to see or do.
    func isWaiting(for seat: Int) -> Bool
    /// A phone dropped out (true) or came back (false). The game does not wait for absent players.
    func setAway(_ seat: Int, _ away: Bool)
    /// On one phone: what this seat is being handed the phone for, like "to guess who wrote it".
    func stepTitle(for seat: Int) -> String
    /// True when the host can end the game right now and go straight to the final scores
    /// (or the final reveal) with whatever has been played so far.
    var canFinish: Bool { get }
    /// Ends the game now: jump to the game's own final screen, scored as it stands.
    /// Called only by the host (or on one phone), only when `canFinish` is true.
    func finishNow()
    /// A phone walked in while the game was on. True when the game takes them: from then on
    /// they are its next seat, the one after the last. False and they watch until the next game.
    func admit(_ name: String) -> Bool
}

extension PartyRules {
    func stepTitle(for seat: Int) -> String { "" }
    var canFinish: Bool { false }
    func finishNow() {}
    func admit(_ name: String) -> Bool { false }
}

enum PartyCoder {
    static func encode<T: Encodable>(_ value: T) -> Data {
        (try? JSONEncoder().encode(value)) ?? Data()
    }

    static func decode<T: Decodable>(_ type: T.Type, _ data: Data) -> T? {
        try? JSONDecoder().decode(type, from: data)
    }
}

/// A reaction somebody threw into the room. It floats up every screen for a moment.
struct PartyReaction: Identifiable, Equatable {
    let id: Int
    let name: String
    let kind: String

    /// The words a phone can throw. Each has a line in the strings file under "react.".
    static let kinds = ["haha", "noway", "sus", "liar", "boo", "yes", "wow", "oof", "legend"]
    /// The ones that make a noise, each with a sound file of the same name. They play on the
    /// host's phone (or its TV) and on the phone that threw them, not on every phone at once.
    static let sounds = ["airhorn", "applause", "womp", "rimshot", "crickets"]
    static func known(_ kind: String) -> Bool { kinds.contains(kind) || sounds.contains(kind) }
    /// A noise waits longer, or one phone would run the whole room.
    static let soundGap: TimeInterval = 3
    static func gap(for kind: String) -> TimeInterval { sounds.contains(kind) ? soundGap : gap }
    /// How long one stays on screen.
    static let life: TimeInterval = 2.6
    /// One phone can throw this often, so nobody floods the room.
    static let gap: TimeInterval = 0.7
    /// More than this at once and the oldest goes.
    static let most = 10
}

/// One person in a room.
struct PartyPlayer: Codable, Identifiable, Equatable {
    var id: Int
    var name: String
    var connected = true
}

/// Everything phones say to each other.
enum PartyMessage: Codable, Equatable {
    /// Guest to host, first thing after connecting. The device id lets a phone get its seat back.
    case hello(name: String, device: String, version: Int)
    case welcome(seat: Int, room: String)
    case refused(reason: String)
    case roster([PartyPlayer])
    /// Back in the room, with the game the host has picked.
    case lobby(game: String)
    /// A game is on that this phone is not in. It joins the next one.
    case watching(game: String)
    /// Your view of the game.
    case play(game: String, view: Data)
    /// What the loser has to do, set by the host before the game. Empty for none.
    case stakes(String)
    /// The punishment the host drew at the end of a game with no stakes set. Empty for none yet.
    case forfeit(String)
    /// Guest to host.
    case action(Data)
    /// Guest to host: a numbered action. The host answers with `ack`, and a phone that got back
    /// in after a drop sends again whatever was never answered, so a tap is not lost on a bad line.
    case act(id: Int, data: Data)
    /// Host to guest: every action up to this number has arrived.
    case ack(Int)
    /// Host to guest: which game the room is on, counted up with every start. A phone that
    /// was away when a new game began forgets the taps it still had waiting for the old one.
    case game(Int)
    /// Guest to host: this phone threw a reaction into the room.
    case react(String)
    /// Host to guests: somebody's reaction, to show on every screen.
    case reaction(seat: Int, kind: String)
    /// Host to guests: the game is paused (true) or back on (false). Every clock stands still
    /// while it is paused. A phone too old to know this message skips it.
    case hold(Bool)
    /// Guest to host: the game this phone would like next. Empty takes the vote back.
    case vote(String)
    /// Host to guests: how many phones want each game, by the game's raw name.
    case votes([String: Int])
    /// Host to one guest: everybody is waiting for you.
    case nudge
    /// Guest to host: this many taps on the Hype button since the last message.
    case cheer(Int)
    /// Host to guests: how loud the room is, 0 to 100. At 100 every phone goes off.
    case hype(Int)
    /// Host to guests: tonight's points so far, best first.
    case tonight([NightLine])
    /// Host to guests: the night is over. Every phone plays the same ending.
    case finale(NightFinale)
    /// Host to one guest: the room is yours now. Open it on your phone, with tonight's points.
    case promote(game: String, tonight: [NightLine])
    /// Host to the other guests: the room is moving to this person's phone. Follow it there.
    case moving(host: String)
    case bye
    /// The host closed the room.
    case closed

    /// Goes up whenever a message, or any game's view or action, changes shape.
    static let version = 8
}

/// A connection to another phone. On the host there is one per guest; on a guest, one to the host.
protocol PartyLink: AnyObject {
    var onMessage: ((PartyMessage) -> Void)? { get set }
    var onClose: (() -> Void)? { get set }
    func send(_ message: PartyMessage)
    func close()
    /// Sends one last message, then closes once it has gone out.
    func sendAndClose(_ message: PartyMessage)
    /// Checks right now that the other phone still answers, and closes if it does not.
    func probe()
}

extension PartyLink {
    func probe() {}

    func sendAndClose(_ message: PartyMessage) {
        send(message)
        close()
    }
}

/// The host's room, a guest's place in someone else's room, or one phone passed around.
@Observable
final class PartyRoom {
    enum Mode: Equatable {
        /// One phone, passed around.
        case pass
        /// This phone runs the room; friends join from theirs.
        case host
        /// This phone joined someone else's room.
        case guest
    }

    enum Stage: Equatable {
        /// Guest: looking for rooms nearby.
        case finding
        case connecting
        case lobby
        case playing
        /// Guest: a game is on that this phone joins next time.
        case watching
        /// Guest: the connection dropped.
        case lost
        /// Guest: the host closed the room.
        case closed
        /// Guest: the host said no (room full, or a different app version).
        case refused
    }

    let mode: Mode
    private(set) var stage: Stage
    private(set) var players: [PartyPlayer] = []
    /// Guest: a tap went out and the host has not answered yet. The room says so, so nobody
    /// has to wonder whether a button worked.
    private(set) var lagging = false
    /// The reactions floating up the screen right now.
    private(set) var reactions: [PartyReaction] = []
    /// The host paused the game: every phone shows it, and every clock stands still.
    private(set) var held = false
    /// How many phones want each game next, by the game's raw name.
    private(set) var gameVotes: [String: Int] = [:]
    /// Guest: the game this phone voted for.
    private(set) var myVote: PartyGame?
    /// Goes up every time the host buzzes this phone because the room is waiting for it.
    private(set) var nudges = 0
    /// How loud the room is, 0 to 100. Falls back to 0 when the tapping stops.
    private(set) var hype = 0
    /// Goes up every time the room fills the Hype meter.
    private(set) var hypeBursts = 0
    /// Tonight's points so far, best first. Empty until a game has been finished in this room.
    private(set) var tonight: [NightLine] = []
    /// The end of the night, while it is on screen.
    private(set) var finale: NightFinale?
    /// Guest: the host handed this phone the room. The app opens it here, on this game.
    private(set) var promoted: PartyGame?
    /// Guest: tonight's points that come along with the room.
    private(set) var handedTonight: [NightLine] = []
    /// Host: the room was handed to this person. The app follows them as a guest.
    private(set) var handedTo: String?
    /// Guest: the room is moving to this person's phone. It is joined the moment it shows up.
    private(set) var following: String?
    /// Host: what each phone voted for, by device id, so a vote follows its phone when seats move.
    @ObservationIgnored private var wanted: [String: PartyGame] = [:]
    /// Host: when each seat was last buzzed.
    @ObservationIgnored private var lastNudge: [Int: Date] = [:]
    /// Host: the taps of the last few seconds.
    @ObservationIgnored private var cheers: [(at: Date, taps: Int)] = []
    @ObservationIgnored private var hypeRest = Date.distantPast
    @ObservationIgnored private var hypeSentAt = Date.distantPast
    /// Taps on this phone that have not been sent yet.
    @ObservationIgnored private var unsentCheers = 0
    @ObservationIgnored private var hypeStamp = 0
    @ObservationIgnored private var reactionCount = 0
    /// When each seat last threw one: the host's guard against a flood.
    @ObservationIgnored private var lastReaction: [Int: Date] = [:]
    private(set) var mySeat: Int
    private(set) var myName: String
    private(set) var roomName = ""
    /// The game being played, or the one picked in the lobby.
    private(set) var game: PartyGame
    /// What each seat on this phone sees: the host's or guest's own seat, or every seat in pass mode.
    private(set) var views: [Int: Data] = [:]
    /// Seats with something private to do, in seat order.
    private(set) var waiting: [Int] = []
    /// Rooms found nearby, for a guest picking one.
    private(set) var found: [FoundRoom] = []
    /// Host: the room is not visible to other phones (the network would not start).
    private(set) var hidden = false
    private(set) var refusal = ""
    /// The host's choices for the next game, such as Undercover mode.
    var settings = PartySettings()
    /// What the loser has to do. Every phone in the room sees it.
    private(set) var stakes = ""
    /// Host: what the shared screen shows, for a TV hooked up to this phone.
    private(set) var tableView: Data?
    /// The punishment drawn at the end of a game when no stakes were set. The host (or the passed phone)
    /// draws it once and every phone shows the same one. Empty until it is drawn.
    private(set) var forfeit = ""
    /// Guest: this phone can't look for rooms (Wi-Fi is off, or Local Network access is turned off).
    private(set) var blocked = false

    @ObservationIgnored private let content: ContentStore
    @ObservationIgnored private let device: String
    @ObservationIgnored private var rules: PartyRules?

    /// On one phone: what the next person is being handed the phone for.
    func stepTitle(for seat: Int) -> String {
        rules?.stepTitle(for: seat) ?? ""
    }

    /// On one phone: someone left the table, so the game goes on without them.
    func sitOut(_ seat: Int) {
        guard mode == .pass, let rules = rules else { return }
        rules.setAway(seat, true)
        refresh()
    }
    @ObservationIgnored private var links: [Int: PartyLink] = [:]
    @ObservationIgnored private var newcomers: [PartyLink] = []
    @ObservationIgnored private var devices: [Int: String] = [:]
    @ObservationIgnored private var lastSent: [Int: Data] = [:]
    @ObservationIgnored private var server: PartyServer?
    @ObservationIgnored private var finder: PartyFinder?
    @ObservationIgnored private var hostLink: PartyLink?
    @ObservationIgnored private var joined: FoundRoom?
    /// False in the tests and the simulator walkthrough: nothing touches the network.
    @ObservationIgnored private var network = false
    /// Host: tries at opening the room again since it last worked.
    @ObservationIgnored private var restarts = 0
    @ObservationIgnored private var restartWork: DispatchWorkItem?
    /// Guest: tries at getting back in since the connection dropped.
    @ObservationIgnored private var retries = 0
    @ObservationIgnored private var retryWork: DispatchWorkItem?

    /// Guest: actions the host has not answered yet, oldest first.
    @ObservationIgnored private var pending: [(id: Int, data: Data, at: Date)] = []
    @ObservationIgnored private var lastActionID = 0
    /// Host: the last numbered action taken from each phone, by device id.
    @ObservationIgnored private var lastAct: [String: Int] = [:]
    /// Host: phones that just dropped. The game hears about it only if they stay away.
    @ObservationIgnored private var awayWork: [Int: DispatchWorkItem] = [:]
    /// Host: when the app left the screen.
    @ObservationIgnored private var pausedAt: Date?
    /// Host: when each phone that is gone dropped out, by device id.
    @ObservationIgnored private var goneSince: [String: Date] = [:]
    /// Host: seats the host took out during this game. They are not handed back by name.
    @ObservationIgnored private var removedSeats: Set<Int> = []
    /// The phones the host took out of this game, and the new seats they came back to. Those
    /// seats watch until the next game: a latecomer is dealt in, somebody sent out is not.
    @ObservationIgnored private var benchedDevices: Set<String> = []
    @ObservationIgnored private var benchedSeats: Set<Int> = []
    /// Counts the games started in this room. Guests hear it and keep the last one they heard.
    @ObservationIgnored private var gameNumber = 0
    /// Host: seats in the room being held for phones that dropped out, by device id.
    @ObservationIgnored private var seatWork: [String: DispatchWorkItem] = [:]

    /// How many times in a row the host tries to open the room again, a second apart.
    static let maxRestarts = 5
    /// A guest that lost the room keeps trying to get back in for as long as the app is open:
    /// quickly at first, then every few seconds.
    static let retryDelays: [TimeInterval] = [0.4, 1, 2]
    static let retryEvery: TimeInterval = 3
    /// Host: how long a phone may be gone before the game stops waiting for it. Most drops are
    /// over in a second or two, and the game should not notice those.
    static var awayGrace: TimeInterval = 6
    /// Host: how long a seat in the room is held for a phone that dropped out. A phone that
    /// blinks out for a moment keeps its place, and is not left out of the next game.
    static var seatHold: TimeInterval = 25
    /// Guest: an unanswered action older than this is not sent again after getting back in.
    static let replayWindow: TimeInterval = 20
    /// Guest: the host answers a tap at once. After this long with no answer the line is
    /// checked right away, and a dead one is dropped so the phone can get back in.
    static let ackWait: TimeInterval = 1.2
    /// Host: after this long off screen the room is opened again for certain on the way back.
    static let staleAfter: TimeInterval = 20

    var isHost: Bool { mode != .guest }
    var isPlaying: Bool { stage == .playing }

    // MARK: Starting

    /// One phone, passed around. The game starts straight away.
    init?(pass game: PartyGame, names: [String], content: ContentStore = .shared, settings: PartySettings = PartySettings()) {
        var settings = settings
        settings.onePhone = true
        guard names.count >= game.minPlayers, let rules = game.makeRules(players: names, content: content, settings: settings) else {
            return nil
        }
        self.mode = .pass
        self.stage = .playing
        self.mySeat = PartySeat.table
        self.myName = ""
        self.game = game
        self.content = content
        self.device = ""
        self.players = names.enumerated().map { PartyPlayer(id: $0.offset, name: $0.element) }
        self.rules = rules
        PartyClock.shared.reset()
        refresh()
    }

    /// Opens a room on this phone. `network` false keeps it off the network (tests, simulator walkthrough).
    init(host name: String, device: String, game: PartyGame, content: ContentStore = .shared, network: Bool = true) {
        self.mode = .host
        self.stage = .lobby
        self.mySeat = 0
        self.myName = name
        self.game = game
        self.content = content
        self.device = device
        self.players = [PartyPlayer(id: 0, name: name)]
        let code = String(Int.random(in: 1000...9999))
        self.roomName = name + " #" + code
        self.network = network
        PartyClock.shared.reset()
        if network {
            openServer()
        }
    }

    /// Starts looking for rooms nearby. `network` false never finds any.
    init(guest name: String, device: String, content: ContentStore = .shared, network: Bool = true) {
        self.mode = .guest
        self.stage = .finding
        self.mySeat = PartySeat.table
        self.myName = name
        self.game = .blend
        self.content = content
        self.device = device
        self.network = network
        PartyClock.shared.reset()
        if network {
            let finder = PartyFinder()
            finder.onRooms = { [weak self] rooms in
                self?.found = rooms
                self?.followIfFound()
            }
            finder.onBlocked = { [weak self] blocked in
                guard let self = self, self.blocked != blocked else { return }
                self.blocked = blocked
            }
            finder.start()
            self.finder = finder
        }
    }

    func name(_ seat: Int) -> String {
        players.indices.contains(seat) ? players[seat].name : ""
    }

    // MARK: Host

    /// Lets a pretend player into the room, for the tests and the screenshot walkthrough.
    func addBot(_ bot: BotLink) {
        accept(bot)
        bot.connect()
    }

    /// For the tests, guest: the line to the host goes dead without either phone being told.
    func muteLineForTests() {
        (hostLink as? NetLink)?.muted = true
    }

    /// For the tests, guest: the connection to the host breaks right now.
    func cutLineForTests() {
        (hostLink as? NetLink)?.drop()
    }

    /// For the tests and the screenshot walkthrough, guest: takes a message as if the host sent it.
    func hearForTests(_ message: PartyMessage) {
        heard(message)
    }

    /// Lets a connection into the room directly, for the tests.
    func addLink(_ link: PartyLink) {
        accept(link)
    }

    /// Host or pass mode: sets what the loser has to do, and tells every phone.
    func setStakes(_ text: String) {
        guard mode != .guest else { return }
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Stakes.maxLength))
        guard trimmed != stakes else { return }
        stakes = trimmed
        broadcast(.stakes(trimmed))
    }

    /// Host or pass mode: the punishment drawn at the end of a game with no stakes set, shown on every phone.
    /// An empty text takes it away again.
    func setForfeit(_ text: String) {
        guard mode != .guest else { return }
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Stakes.maxLength))
        guard trimmed != forfeit else { return }
        forfeit = trimmed
        broadcast(.forfeit(trimmed))
    }

    /// Host or pass mode: the same game again. If anyone joined, left or dropped out since it started,
    /// the game is dealt again for everyone in the room now. Otherwise `again`, the game's own
    /// Play again action, goes to the rules.
    func playAgain(_ again: Data) {
        switch mode {
        case .guest:
            return
        case .pass:
            setForfeit("")
            // Sitting out lasts one game. Everyone on the list is asked again in the next one.
            if let rules = rules {
                for seat in players.indices {
                    rules.setAway(seat, false)
                }
            }
            send(again, seat: PartySeat.table)
        case .host:
            guard let rules = rules else { return }
            setForfeit("")
            let changed = rules.players != players.map(\.name) || players.contains { !$0.connected }
            if changed {
                backToLobby()
                start()
            } else {
                send(again, seat: 0)
            }
        }
    }

    /// Host: takes a player out. In the room their seat goes at once. During a game the game stops
    /// waiting for them, and the seat goes when everyone is back in the room.
    func remove(seat: Int) {
        guard mode == .host, seat > 0, players.indices.contains(seat) else { return }
        if let link = links[seat] {
            link.onClose = nil
            link.onMessage = nil
            if stage != .lobby {
                // Coming back would give them this seat again; they start fresh instead.
                if let device = devices[seat] {
                    benchedDevices.insert(device)
                }
                devices[seat] = nil
                removedSeats.insert(seat)
            }
            dropped(link, now: true)
            link.sendAndClose(.refused(reason: "removed"))
        } else if stage == .lobby {
            removeSeat(seat)
            sendRoster()
        } else {
            if let device = devices[seat] {
                benchedDevices.insert(device)
            }
            devices[seat] = nil
            removedSeats.insert(seat)
            stopWaiting(for: seat)
        }
    }

    /// Host: a phone that dropped is gone for good, so the game hears about it now.
    private func stopWaiting(for seat: Int) {
        guard let work = awayWork[seat] else { return }
        work.cancel()
        awayWork[seat] = nil
        rules?.setAway(seat, true)
        refresh()
    }

    private func forgetDrops() {
        for work in awayWork.values {
            work.cancel()
        }
        for work in seatWork.values {
            work.cancel()
        }
        seatWork = [:]
        awayWork = [:]
    }

    /// The app went to the background. A host keeps the room open for as long as the phone allows.
    func pause() {
        guard mode == .host, server != nil else { return }
        pausedAt = Date()
        PartyBackground.begin()
    }

    /// The app is back on screen. A host opens the room again if the network dropped it;
    /// a guest who lost the room tries to get back in.
    func resume() {
        switch mode {
        case .host:
            PartyBackground.end()
            guard let server = server else { return }
            restarts = 0
            // After a long time off screen the room may have stopped being listed without
            // saying so. Opening it again costs nothing and lets every phone back in.
            let stale = pausedAt.map { Date().timeIntervalSince($0) > PartyRoom.staleAfter } ?? false
            pausedAt = nil
            if !server.ready || hidden || stale {
                restartWork?.cancel()
                openServer()
            }
            for link in Array(links.values) {
                link.probe()
            }
        case .guest:
            finder?.wake()
            switch stage {
            case .lost:
                rejoin()
            case .lobby, .playing, .watching:
                // The line may have died while this phone was asleep. Ask now, not in ten seconds.
                hostLink?.probe()
            default:
                break
            }
        case .pass:
            break
        }
    }

    /// Host: makes the room visible to other phones, or does it again after the network dropped it.
    private func openServer() {
        server?.stop()
        let server = PartyServer()
        server.onLink = { [weak self] link in
            self?.accept(link)
        }
        server.onReady = { [weak self] in
            guard let self = self else { return }
            self.restarts = 0
            if self.hidden {
                self.hidden = false
            }
        }
        server.onWaiting = { [weak self] in
            guard let self = self, !self.hidden else { return }
            self.hidden = true
        }
        server.onFailed = { [weak self] in
            self?.serverFailed()
        }
        self.server = server
        server.start(name: roomName)
    }

    /// The room stopped being visible: try again in a second, a few times.
    private func serverFailed() {
        hidden = true
        guard mode == .host, server != nil, restarts < PartyRoom.maxRestarts else { return }
        restarts += 1
        restartWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.server != nil else { return }
            self.openServer()
        }
        restartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    func pick(_ game: PartyGame) {
        guard mode == .host, stage == .lobby else { return }
        self.game = game
        broadcast(.lobby(game: game.rawValue))
    }

    var canStart: Bool {
        mode == .host && stage == .lobby && players.filter(\.connected).count >= game.minPlayers
    }

    /// More people are in the room than the picked game deals in. The first ones in play it, and
    /// the rest watch this one.
    var tooManyForGame: Bool { sittingOut > 0 }

    /// How many people would only watch the picked game.
    var sittingOut: Int {
        max(0, players.count - game.maxPlayers)
    }

    /// Host: pauses the game on every phone, or picks it back up. Every clock stands still
    /// while it is paused and carries on with the time it had left.
    func hold(_ on: Bool) {
        guard mode == .host, stage == .playing, on != held else { return }
        held = on
        PartyClock.shared.hold(on)
        broadcast(.hold(on))
    }

    func start() {
        let dealt = players.prefix(game.maxPlayers).map(\.name)
        guard canStart, let rules = game.makeRules(players: dealt, content: content, settings: settings) else { return }
        self.rules = rules
        stage = .playing
        finale = nil
        lastSent = [:]
        // The next game is picked. Everyone votes afresh for the one after it.
        wanted = [:]
        gameVotes = [:]
        forgetDrops()
        removedSeats = []
        benchedDevices = []
        benchedSeats = []
        gameNumber += 1
        broadcast(.game(gameNumber))
        held = false
        PartyClock.shared.reset()
        setForfeit("")
        // A phone that blinked out just as the game started is dealt in. The game stops
        // waiting for it only if it stays gone.
        for seat in players.indices where seat > 0 && seat < rules.players.count && !players[seat].connected {
            if network {
                waitThenAway(seat)
            } else {
                rules.setAway(seat, true)
            }
        }
        refresh()
        // Past the game's last seat, a phone is told it is watching this one.
        for (seat, link) in links where seat >= rules.players.count {
            link.send(.watching(game: game.rawValue))
        }
    }

    /// Host or one phone: this game can end now and show its final scores.
    var canFinish: Bool {
        mode != .guest && isPlaying && (rules?.canFinish ?? false)
    }

    /// Host or one phone: ends the game now and shows everyone the final scores.
    func finishNow() {
        guard mode != .guest, let rules = rules, rules.canFinish else { return }
        rules.finishNow()
        refresh()
    }

    /// Host: ends the game and brings everyone back to the room.
    func backToLobby() {
        guard mode == .host else { return }
        rules = nil
        stage = .lobby
        held = false
        PartyClock.shared.hold(false)
        forgetDrops()
        removedSeats = []
        benchedDevices = []
        benchedSeats = []
        setForfeit("")
        views = [:]
        tableView = nil
        waiting = []
        // Phones that left during the game give up their seats now. One that only just
        // dropped out keeps its seat a little longer, so a blink does not cost it the next game.
        for seat in players.indices.reversed() where !players[seat].connected {
            if network {
                holdSeat(seat)
            } else {
                removeSeat(seat)
            }
        }
        broadcast(.lobby(game: game.rawValue))
        sendRoster()
    }

    /// Host: closes the room. Guest: leaves it.
    func close() {
        switch mode {
        case .host:
            // Every phone hears the room closed before its connection goes.
            for link in Array(links.values) + newcomers {
                link.onClose = nil
                link.onMessage = nil
                link.sendAndClose(.closed)
            }
            links = [:]
            newcomers = []
            forgetDrops()
            restartWork?.cancel()
            restartWork = nil
            server?.stop()
            server = nil
            PartyBackground.end()
        case .guest:
            retryWork?.cancel()
            retryWork = nil
            hostLink?.onClose = nil
            hostLink?.onMessage = nil
            hostLink?.sendAndClose(.bye)
            hostLink = nil
            finder?.stop()
            finder = nil
        case .pass:
            break
        }
    }

    private func accept(_ link: PartyLink) {
        newcomers.append(link)
        link.onMessage = { [weak self, weak link] message in
            guard let self = self, let link = link else { return }
            self.received(message, from: link)
        }
        link.onClose = { [weak self, weak link] in
            guard let self = self, let link = link else { return }
            self.dropped(link)
        }
    }

    private func seat(of link: PartyLink) -> Int? {
        links.first { $0.value === link }?.key
    }

    private func received(_ message: PartyMessage, from link: PartyLink) {
        switch message {
        case let .hello(name, device, version):
            newcomers.removeAll { $0 === link }
            guard version == PartyMessage.version else {
                link.send(.refused(reason: "version"))
                return
            }
            let seat: Int
            if let known = devices.first(where: { $0.value == device })?.key, players.indices.contains(known) {
                seat = known
                links[known]?.onClose = nil
                links[known]?.close()
                players[known].connected = true
                awayWork[known]?.cancel()
                awayWork[known] = nil
                goneSince[device] = nil
                seatWork[device]?.cancel()
                seatWork[device] = nil
                rules?.setAway(known, false)
            } else if let empty = emptySeat(named: name) {
                // Same name as someone whose phone dropped out of this game: a restarted app or
                // a borrowed phone. They get their seat back instead of sitting the game out.
                seat = empty
                players[empty].connected = true
                awayWork[empty]?.cancel()
                awayWork[empty] = nil
                devices[empty] = device
                rules?.setAway(empty, false)
            } else {
                guard players.count < PartyGame.roomSize else {
                    link.send(.refused(reason: "full"))
                    return
                }
                seat = players.count
                players.append(PartyPlayer(id: seat, name: uniqueName(name)))
                devices[seat] = device
                if benchedDevices.contains(device) {
                    benchedSeats.insert(seat)
                }
            }
            links[seat] = link
            lastSent[seat] = nil
            // Which game is on comes first, so the phone knows which of its waiting taps still count.
            link.send(.game(gameNumber))
            link.send(.welcome(seat: seat, room: roomName))
            link.send(.stakes(stakes))
            if !forfeit.isEmpty {
                link.send(.forfeit(forfeit))
            }
            if held {
                link.send(.hold(true))
            }
            sendRoster()
            if let rules = rules {
                // Some games deal a latecomer straight in. The rest let them watch this one.
                admitLatecomers()
                if seat < rules.players.count {
                    refresh()
                } else {
                    link.send(.watching(game: game.rawValue))
                }
            } else {
                link.send(.lobby(game: game.rawValue))
            }
            if !tonight.isEmpty {
                link.send(.tonight(tonight))
            }
            if !gameVotes.isEmpty {
                link.send(.votes(gameVotes))
            }
            if stage == .lobby, var ending = finale {
                // Too late for the drumrolls: this phone goes straight to who won.
                ending.ready = true
                link.send(.finale(ending))
            }
        case let .action(data):
            guard let seat = seat(of: link), let rules = rules, seat < rules.players.count else { return }
            rules.perform(data, from: seat)
            refresh()
        case let .act(id, data):
            guard let seat = seat(of: link) else { return }
            let device = devices[seat] ?? ""
            // Answered first, ahead of the new screens, so a big screen on a slow line never makes
            // a tap look lost.
            link.send(.ack(id))
            // Sent again after a drop, but it did arrive the first time: answer, don't repeat it.
            if id > (lastAct[device] ?? 0) {
                lastAct[device] = id
                if let rules = rules, seat < rules.players.count {
                    rules.perform(data, from: seat)
                    refresh()
                }
            }
        case let .vote(raw):
            guard let seat = seat(of: link), let device = devices[seat] else { return }
            wanted[device] = PartyGame(rawValue: raw)
            countVotes()
        case let .cheer(taps):
            guard seat(of: link) != nil else { return }
            addCheers(taps)
        case let .react(kind):
            guard let seat = seat(of: link), PartyReaction.known(kind) else { return }
            let now = Date()
            if let last = lastReaction[seat], now.timeIntervalSince(last) < PartyReaction.gap(for: kind) { return }
            lastReaction[seat] = now
            show(reaction: kind, from: seat)
            // The phone that threw it is already showing it.
            for (other, line) in links where other != seat {
                line.send(.reaction(seat: seat, kind: kind))
            }
        case .bye:
            link.onClose = nil
            dropped(link, now: true)
            link.close()
        default:
            break
        }
    }

    // MARK: Reactions

    /// Throws a reaction into the room from this phone. Everyone sees it float up their screen.
    func react(_ kind: String) {
        guard mode != .pass, PartyReaction.known(kind) else { return }
        let seat = mode == .host ? 0 : mySeat
        guard players.indices.contains(seat) else { return }
        let now = Date()
        if let last = lastReaction[seat], now.timeIntervalSince(last) < PartyReaction.gap(for: kind) { return }
        lastReaction[seat] = now
        show(reaction: kind, from: seat)
        if mode == .guest && PartyReaction.sounds.contains(kind) {
            PartyFX.sound(kind)
        }
        if mode == .host {
            broadcast(.reaction(seat: 0, kind: kind))
        } else {
            hostLink?.send(.react(kind))
        }
    }

    private func show(reaction kind: String, from seat: Int) {
        reactionCount += 1
        if mode == .host && PartyReaction.sounds.contains(kind) {
            PartyFX.sound(kind)
        }
        let shown = PartyReaction(id: reactionCount, name: name(seat), kind: kind)
        reactions.append(shown)
        if reactions.count > PartyReaction.most {
            reactions.removeFirst(reactions.count - PartyReaction.most)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + PartyReaction.life) { [weak self] in
            self?.reactions.removeAll { $0.id == shown.id }
        }
    }

    // MARK: Votes, buzzes and hype

    /// Guest: asks for a game. Tapping the same one again takes the vote back.
    func vote(for game: PartyGame) {
        guard mode == .guest, stage == .lobby else { return }
        myVote = myVote == game ? nil : game
        hostLink?.send(.vote(myVote?.rawValue ?? ""))
    }

    /// The games the room asked for, most wanted first.
    var mostWanted: [PartyGame] {
        PartyGame.allCases
            .filter { !$0.isShelved && (gameVotes[$0.rawValue] ?? 0) > 0 }
            .sorted { (gameVotes[$0.rawValue] ?? 0) > (gameVotes[$1.rawValue] ?? 0) }
    }

    /// Host: counts the votes of the phones still in the room and tells everyone.
    private func countVotes() {
        let here = Set(devices.values)
        var counts: [String: Int] = [:]
        for (device, game) in wanted where here.contains(device) {
            counts[game.rawValue, default: 0] += 1
        }
        guard counts != gameVotes else { return }
        gameVotes = counts
        broadcast(.votes(counts))
    }

    /// Host: how long before the same phone can be buzzed again.
    static let nudgeGap: TimeInterval = 4

    /// Host: buzzes the phone of somebody the room is waiting for.
    @discardableResult
    func nudge(_ name: String) -> Bool {
        guard mode == .host, let seat = players.firstIndex(where: { $0.name == name }), let link = links[seat] else { return false }
        let now = Date()
        if let last = lastNudge[seat], now.timeIntervalSince(last) < PartyRoom.nudgeGap { return false }
        lastNudge[seat] = now
        link.send(.nudge)
        return true
    }

    /// Taps count toward the meter for this long.
    static let hypeWindow: TimeInterval = 4
    /// After the meter fills, it stays quiet for a moment.
    static let hypeBreak: TimeInterval = 6

    /// How many taps fill the meter: a few from everybody.
    var hypeNeeded: Int {
        max(12, players.filter(\.connected).count * 5)
    }

    /// Somebody hit the Hype button on this phone.
    func cheer() {
        guard mode != .pass else { return }
        guard mode == .guest else {
            addCheers(1)
            return
        }
        unsentCheers += 1
        guard unsentCheers == 1 else { return }
        // Taps go out in bundles, so a room full of thumbs does not flood the line.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self = self else { return }
            self.hostLink?.send(.cheer(self.unsentCheers))
            self.unsentCheers = 0
        }
    }

    /// Host: adds taps to the meter, and sets every phone off when it is full.
    private func addCheers(_ taps: Int) {
        let now = Date()
        guard taps > 0, now >= hypeRest else { return }
        cheers.removeAll { now.timeIntervalSince($0.at) > PartyRoom.hypeWindow }
        // Nobody taps faster than this, so nobody fills it alone with one message.
        cheers.append((at: now, taps: min(taps, 8)))
        let sum = cheers.reduce(0) { $0 + $1.taps }
        let level = min(100, sum * 100 / hypeNeeded)
        if level >= 100 {
            cheers = []
            hypeRest = now.addingTimeInterval(PartyRoom.hypeBreak)
        } else if now.timeIntervalSince(hypeSentAt) < 0.25 {
            return
        }
        hypeSentAt = now
        setHype(level)
        broadcast(.hype(level))
    }

    private func setHype(_ level: Int) {
        hype = max(0, min(100, level))
        if hype == 100 {
            hypeBursts += 1
        }
        hypeStamp += 1
        let stamp = hypeStamp
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self = self, self.hypeStamp == stamp else { return }
            self.hype = 0
        }
    }

    // MARK: The night

    /// Host: tonight's points, for every lobby in the room.
    func share(tonight lines: [NightLine]) {
        guard mode == .host, lines != tonight else { return }
        tonight = lines
        broadcast(.tonight(lines))
    }

    /// Host: ends the night. Every phone plays the same ending at the same moment.
    func endNight(_ ending: NightFinale) {
        guard mode == .host, stage == .lobby else { return }
        finale = ending
        broadcast(.finale(ending))
    }

    // MARK: Handing the room over

    /// Host, in the room: hands the room to another phone. That phone opens it, everyone
    /// else's phone follows by itself, and this phone joins it as a guest. Tonight's points go too.
    func handOff(to seat: Int) {
        guard mode == .host, stage == .lobby, seat > 0, players.indices.contains(seat), let link = links[seat] else { return }
        let name = players[seat].name
        link.send(.promote(game: game.rawValue, tonight: tonight))
        for (other, line) in links where other != seat {
            line.send(.moving(host: name))
        }
        handedTo = name
    }

    /// Guest: looks for the room that moved, and goes in as soon as it is listed.
    func follow(_ host: String) {
        guard mode == .guest else { return }
        following = host
        followIfFound()
    }

    /// The room that moved is the one named after its new host.
    private func followIfFound() {
        guard mode == .guest, let host = following, stage == .finding,
              let room = found.first(where: { $0.name.hasPrefix(host + " #") }) else { return }
        following = nil
        join(room, as: myName)
    }

    /// Leaves the ending. On the host it brings every phone back to the room.
    func closeFinale() {
        guard finale != nil else { return }
        finale = nil
        if mode == .host {
            broadcast(.lobby(game: game.rawValue))
        }
    }

    /// A phone's connection closed. `now` when it left on purpose or was taken out: otherwise
    /// the game only hears about it if the phone is still gone after a few seconds.
    private func dropped(_ link: PartyLink, now: Bool = false) {
        newcomers.removeAll { $0 === link }
        guard let seat = seat(of: link) else { return }
        links[seat] = nil
        lastSent[seat] = nil
        if stage == .lobby {
            if now || !network {
                removeSeat(seat)
            } else {
                holdSeat(seat)
            }
        } else if players.indices.contains(seat) {
            players[seat].connected = false
            if let device = devices[seat] {
                // Leaving on purpose gives the seat up as soon as everyone is back in the room.
                goneSince[device] = now ? .distantPast : (goneSince[device] ?? Date())
            }
            awayWork[seat]?.cancel()
            awayWork[seat] = nil
            if now || !network {
                rules?.setAway(seat, true)
            } else {
                waitThenAway(seat)
            }
            refresh()
        }
        sendRoster()
    }

    /// Host, in a game: the game hears that this phone is gone only if it stays gone.
    private func waitThenAway(_ seat: Int) {
        awayWork[seat]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.awayWork[seat] != nil else { return }
            self.awayWork[seat] = nil
            guard self.players.indices.contains(seat), !self.players[seat].connected else { return }
            self.rules?.setAway(seat, true)
            self.refresh()
            self.sendRoster()
        }
        awayWork[seat] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + PartyRoom.awayGrace, execute: work)
    }

    /// Host, in the room: a phone dropped out. Its seat is held for a while, shown as away,
    /// and only given up if the phone stays gone.
    private func holdSeat(_ seat: Int) {
        guard seat > 0, players.indices.contains(seat) else { return }
        guard let device = devices[seat] else {
            removeSeat(seat)
            return
        }
        players[seat].connected = false
        let since = goneSince[device] ?? Date()
        goneSince[device] = since
        let left = PartyRoom.seatHold - Date().timeIntervalSince(since)
        guard left > 0 else {
            removeSeat(seat)
            return
        }
        seatWork[device]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.seatWork[device] != nil else { return }
            self.seatWork[device] = nil
            guard self.stage == .lobby, let seat = self.devices.first(where: { $0.value == device })?.key,
                  self.players.indices.contains(seat), !self.players[seat].connected else { return }
            self.removeSeat(seat)
            self.sendRoster()
        }
        seatWork[device] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + left, execute: work)
    }

    /// During a game: the seat of a dropped player with this name, if there is exactly one.
    private func emptySeat(named raw: String) -> Int? {
        guard stage != .lobby, let rules = rules else { return nil }
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let matches = players.indices.filter {
            // Not a seat the host emptied, and not one whose own phone may be back any second.
            $0 > 0 && $0 < rules.players.count && !players[$0].connected && links[$0] == nil
                && !removedSeats.contains($0) && awayWork[$0] == nil
                && players[$0].name.caseInsensitiveCompare(name) == .orderedSame
        }
        return matches.count == 1 ? matches[0] : nil
    }

    /// Takes a seat away in the lobby and moves everyone after it up one place.
    private func removeSeat(_ seat: Int) {
        guard seat > 0, players.indices.contains(seat) else { return }
        if let device = devices[seat] {
            goneSince[device] = nil
            seatWork[device]?.cancel()
            seatWork[device] = nil
        }
        players.remove(at: seat)
        var moved: [Int: PartyLink] = [:]
        var movedDevices: [Int: String] = [:]
        for (old, link) in links where old != seat {
            moved[old > seat ? old - 1 : old] = link
        }
        for (old, id) in devices where old != seat {
            movedDevices[old > seat ? old - 1 : old] = id
        }
        links = moved
        devices = movedDevices
        for index in players.indices {
            players[index].id = index
        }
        for (index, link) in links where index >= seat {
            link.send(.welcome(seat: index, room: roomName))
        }
        lastSent = [:]
        // Seats moved up, so the notes kept by seat number start over.
        lastNudge = [:]
        countVotes()
    }

    private func uniqueName(_ raw: String) -> String {
        let trimmed = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(AppModel.maxNameLength))
        let base = trimmed.isEmpty ? L("party.someone") : trimmed
        var name = base
        var number = 2
        while players.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            name = base + " " + String(number)
            number += 1
        }
        return name
    }

    private func broadcast(_ message: PartyMessage) {
        for link in links.values {
            link.send(message)
        }
    }

    private func sendRoster() {
        broadcast(.roster(players))
    }

    // MARK: Playing

    /// An action from a seat on this phone.
    func send(_ action: Data, seat: Int) {
        switch mode {
        case .pass, .host:
            rules?.perform(action, from: seat)
            refresh()
        case .guest:
            // Numbered by the clock, so the numbers keep going up even if the app starts again.
            lastActionID = max(lastActionID + 1, Int(Date().timeIntervalSince1970 * 1000))
            pending.append((id: lastActionID, data: action, at: Date()))
            if pending.count > 24 {
                pending.removeFirst(pending.count - 24)
            }
            // While this phone is getting back in, the tap waits its turn: everything goes out in
            // order once the host says welcome.
            guard stage != .connecting, stage != .lost else { return }
            hostLink?.send(.act(id: lastActionID, data: action))
            let sent = lastActionID
            DispatchQueue.main.asyncAfter(deadline: .now() + PartyRoom.ackWait) { [weak self] in
                guard let self = self, self.network, self.pending.contains(where: { $0.id == sent }) else { return }
                self.lagging = true
                self.hostLink?.probe()
            }
        }
    }

    /// Works out every view again and sends the ones that changed.
    /// A TV was hooked up, or an iPad became the screen: fill in the shared screen for it.
    func refreshTV() {
        refresh()
    }

    /// Host: phones that arrived mid-game take the game's next seats, in the order they sit in
    /// the room, for as long as the game will have them.
    private func admitLatecomers() {
        guard mode == .host, let rules = rules else { return }
        while rules.players.count < players.count {
            let seat = rules.players.count
            // Seats are dealt in order, so a seat sent out of this game holds the ones after it too.
            guard !benchedSeats.contains(seat) else { return }
            guard rules.admit(players[seat].name), rules.players.count == seat + 1 else { return }
            if !players[seat].connected {
                rules.setAway(seat, true)
            }
        }
    }

    private func refresh() {
        guard let rules = rules else { return }
        // Anyone still watching gets another chance whenever the game moves, like a new game
        // starting from the final scores.
        admitLatecomers()
        let seats = Array(0..<rules.players.count)
        switch mode {
        case .pass:
            var all: [Int: Data] = [PartySeat.table: rules.viewData(for: PartySeat.table)]
            for seat in seats {
                all[seat] = rules.viewData(for: seat)
            }
            views = all
            waiting = seats.filter { rules.isWaiting(for: $0) }
        case .host:
            let mine = rules.viewData(for: 0)
            if views[0] != mine {
                views = [0: mine]
            }
            if TVScreen.connected || ScreenNet.casting {
                let table = rules.viewData(for: PartySeat.table)
                if tableView != table {
                    tableView = table
                }
            }
            let now = seats.filter { rules.isWaiting(for: $0) && players.indices.contains($0) && players[$0].connected }
            if waiting != now {
                waiting = now
            }
            for (seat, link) in links where seat < rules.players.count {
                let data = rules.viewData(for: seat)
                if lastSent[seat] != data {
                    lastSent[seat] = data
                    link.send(.play(game: rules.game.rawValue, view: data))
                }
            }
        case .guest:
            break
        }
    }

    // MARK: Guest

    func join(_ room: FoundRoom, as name: String) {
        guard mode == .guest else { return }
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(AppModel.maxNameLength))
        guard !trimmed.isEmpty else { return }
        myName = trimmed
        joined = room
        roomName = room.name
        connect(to: room)
    }

    /// Tries the same room again after the connection dropped.
    func rejoin() {
        guard mode == .guest, let room = joined else { return }
        retryWork?.cancel()
        retryWork = nil
        retries = 0
        connect(to: room)
    }

    /// Guest: forget the room and look for another one.
    func findAgain() {
        guard mode == .guest else { return }
        retryWork?.cancel()
        retryWork = nil
        retries = 0
        hostLink?.onClose = nil
        hostLink?.onMessage = nil
        hostLink?.close()
        hostLink = nil
        joined = nil
        views = [:]
        pending = []
        lagging = false
        forfeit = ""
        finale = nil
        tonight = []
        gameVotes = [:]
        myVote = nil
        following = nil
        stage = .finding
        finder?.wake()
    }

    private func connect(to room: FoundRoom) {
        hostLink?.onClose = nil
        hostLink?.onMessage = nil
        hostLink?.close()
        stage = .connecting
        // The way to the room as it is listed right now, in case it moved since this phone joined.
        let fresh = found.first { $0.name == room.name } ?? room
        let link = NetLink(endpoint: fresh.endpoint)
        link.onReady = { [weak self, weak link] in
            guard let self = self else { return }
            link?.send(.hello(name: self.myName, device: self.device, version: PartyMessage.version))
        }
        link.onMessage = { [weak self] message in
            self?.heard(message)
        }
        link.onClose = { [weak self] in
            guard let self = self, self.stage != .closed, self.stage != .refused else { return }
            self.stage = .lost
            self.retryLater()
        }
        hostLink = link
        link.start()
    }

    /// Guest: after a drop, tries the room again by itself: almost at once, then after one and
    /// two seconds, then every few seconds for as long as the app is open.
    private func retryLater() {
        retryWork?.cancel()
        retryWork = nil
        guard network, joined != nil else { return }
        let delay = retries < PartyRoom.retryDelays.count ? PartyRoom.retryDelays[retries] : PartyRoom.retryEvery
        retries += 1
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.stage == .lost, let room = self.joined else { return }
            self.connect(to: room)
        }
        retryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func heard(_ message: PartyMessage) {
        switch message {
        case let .welcome(seat, room):
            mySeat = seat
            roomName = room
            retries = 0
            retryWork?.cancel()
            retryWork = nil
            if stage == .connecting || stage == .lost {
                // Back in after a drop in the middle of a game: keep the game on screen
                // until the host sends it again a moment later.
                stage = views.isEmpty ? .lobby : .playing
            }
            // Anything tapped just before or during the drop goes again. The host answers each
            // one and never does the same one twice.
            let now = Date()
            pending.removeAll { now.timeIntervalSince($0.at) > PartyRoom.replayWindow }
            for item in pending {
                hostLink?.send(.act(id: item.id, data: item.data))
            }
            if pending.isEmpty {
                lagging = false
            }
        case let .game(number):
            if number != gameNumber {
                gameNumber = number
                pending = []
                lagging = false
                held = false
                myVote = nil
                gameVotes = [:]
                PartyClock.shared.reset()
            }
        case let .hold(on):
            held = on
            PartyClock.shared.hold(on)
        case let .ack(id):
            pending.removeAll { $0.id <= id }
            if pending.isEmpty {
                lagging = false
            }
        case let .reaction(seat, kind):
            guard PartyReaction.known(kind) else { return }
            show(reaction: kind, from: seat)
        case let .votes(counts):
            gameVotes = counts
        case .nudge:
            nudges += 1
        case let .hype(level):
            setHype(level)
        case let .tonight(lines):
            tonight = lines
        case let .finale(ending):
            finale = ending
        case let .promote(raw, lines):
            // The old room closes in a moment. This phone opens the new one.
            retryWork?.cancel()
            retryWork = nil
            hostLink?.onClose = nil
            hostLink?.onMessage = nil
            hostLink?.close()
            hostLink = nil
            joined = nil
            handedTonight = lines
            promoted = PartyGame(rawValue: raw) ?? game
        case let .moving(host):
            findAgain()
            follow(host)
        case let .refused(reason):
            refusal = reason
            stage = .refused
        case let .roster(list):
            players = list
            if players.indices.contains(mySeat) {
                myName = players[mySeat].name
            }
        case let .lobby(raw):
            game = PartyGame(rawValue: raw) ?? game
            views = [:]
            pending = []
            lagging = false
            stage = .lobby
            finale = nil
            held = false
            PartyClock.shared.hold(false)
        case let .watching(raw):
            game = PartyGame(rawValue: raw) ?? game
            stage = .watching
        case let .play(raw, view):
            game = PartyGame(rawValue: raw) ?? game
            views = [mySeat: view]
            finale = nil
            stage = .playing
        case let .stakes(text):
            stakes = text
        case let .forfeit(text):
            forfeit = text
        case .closed:
            stage = .closed
            retryWork?.cancel()
            retryWork = nil
            hostLink?.onClose = nil
            hostLink?.close()
            hostLink = nil
        default:
            break
        }
    }
}

/// A pretend player that lives on the host phone. It plays the bot moves each game defines.
final class BotLink: PartyLink {
    let name: String
    let device = UUID().uuidString
    /// Seconds before a bot answers. Zero answers at once, which the tests use.
    var delay: TimeInterval
    /// The game this one asks for as soon as it is in the room. Nil for a bot with no opinion.
    var wants: PartyGame?
    var onMessage: ((PartyMessage) -> Void)?
    var onClose: (() -> Void)?

    init(name: String, delay: TimeInterval = 0.5) {
        self.name = name
        self.delay = delay
    }

    func connect() {
        reply(.hello(name: name, device: device, version: PartyMessage.version))
    }

    func send(_ message: PartyMessage) {
        if case .lobby = message, let wants = wants {
            self.wants = nil
            reply(.vote(wants.rawValue))
            return
        }
        guard case let .play(raw, view) = message, let game = PartyGame(rawValue: raw),
              let action = game.botAction(view: view) else { return }
        reply(.action(action))
    }

    func close() {}

    private func reply(_ message: PartyMessage) {
        if delay <= 0 {
            onMessage?(message)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.onMessage?(message)
            }
        }
    }
}

/// Small helpers the game rules share.
enum PartyTally {
    /// The seats with the most votes. Empty when nobody voted.
    static func leaders(_ votes: [Int: Int]) -> [Int] {
        var counts: [Int: Int] = [:]
        for target in votes.values {
            counts[target, default: 0] += 1
        }
        guard let top = counts.values.max() else { return [] }
        return counts.filter { $0.value == top }.map(\.key).sorted()
    }

    static func count(_ votes: [Int: Int], for seat: Int) -> Int {
        votes.values.filter { $0 == seat }.count
    }
}

/// One line of a scoreboard.
struct PartyScore: Codable, Equatable, Identifiable {
    let seat: Int
    let name: String
    var score: Int
    var id: Int { seat }

    /// Highest first; ties keep seat order.
    static func ranked(_ players: [String], _ scores: [Int]) -> [PartyScore] {
        players.indices
            .map { PartyScore(seat: $0, name: $0 < players.count ? players[$0] : "", score: $0 < scores.count ? scores[$0] : 0) }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.seat < $1.seat }
    }
}
