import Foundation
import Network
import Observation

/// Everything the app remembers between launches.
struct Preferences: Codable, Equatable {
    var names: [String] = []
    var selected: [String] = []
    var heat: Heat = .rising
    var strikeLimit = 10
    var groupCards = true
    var blocked: [String] = []
    var sound = true
    var haptics = true
    var adultConfirmed = false
    /// Cards the players wrote themselves.
    var house: [HouseCard] = []
    /// Games played to the end, and the app version that last asked for a rating.
    var gamesFinished = 0
    var reviewAskedVersion = ""
    /// The name this phone uses in party rooms, and an id that lets it rejoin the same seat.
    var myName = ""
    var deviceID = UUID().uuidString
    /// Blend In's Undercover mode, remembered for next time.
    var undercover = false
    /// How long the party game clocks run, as a share of the normal time: 0 for no timer.
    var timer = 1.0
    /// The game modes ("strikes", "fingers", "chat") whose how to play sheet has already opened by itself.
    var seenHowTo: [String] = []
    /// The games played lately, newest first, for the Play again shelf on Home.
    var recent: [String] = []
    /// False until the welcome pages have been seen once.
    var seenWelcome = false
    /// Games for two won on this phone, filed under the winner's name then the loser's.
    var rivalry: [String: Int] = [:]
    /// The games somebody gave a heart, the newest heart first, for the Favorites shelf on Home.
    var favorites: [String] = []
    /// How many times each game has been started on this phone, for the Scoreboard.
    var plays: [String: Int] = [:]
    /// The badges earned on this phone. Once earned, a badge stays.
    var badges: [String] = []
    /// The last What's new page this phone saw. A new install starts up to date.
    var seenNews = Preferences.news
    /// True once this phone has opened or looked for a room. From then on Home can watch for
    /// rooms nearby, without asking about the local network out of the blue.
    var usedRooms = false

    /// The name of the newest batch of games. Change it when the next batch arrives.
    static let news = "most-likely"

    init() {}

    // Read field by field so that adding a setting later never wipes saved names.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        names = (try? values.decodeIfPresent([String].self, forKey: .names)) ?? []
        selected = (try? values.decodeIfPresent([String].self, forKey: .selected)) ?? []
        heat = (try? values.decodeIfPresent(Heat.self, forKey: .heat)) ?? .rising
        strikeLimit = (try? values.decodeIfPresent(Int.self, forKey: .strikeLimit)) ?? 10
        groupCards = (try? values.decodeIfPresent(Bool.self, forKey: .groupCards)) ?? true
        blocked = (try? values.decodeIfPresent([String].self, forKey: .blocked)) ?? []
        sound = (try? values.decodeIfPresent(Bool.self, forKey: .sound)) ?? true
        haptics = (try? values.decodeIfPresent(Bool.self, forKey: .haptics)) ?? true
        adultConfirmed = (try? values.decodeIfPresent(Bool.self, forKey: .adultConfirmed)) ?? false
        house = (try? values.decodeIfPresent([HouseCard].self, forKey: .house)) ?? []
        gamesFinished = (try? values.decodeIfPresent(Int.self, forKey: .gamesFinished)) ?? 0
        reviewAskedVersion = (try? values.decodeIfPresent(String.self, forKey: .reviewAskedVersion)) ?? ""
        myName = (try? values.decodeIfPresent(String.self, forKey: .myName)) ?? ""
        deviceID = (try? values.decodeIfPresent(String.self, forKey: .deviceID)) ?? UUID().uuidString
        undercover = (try? values.decodeIfPresent(Bool.self, forKey: .undercover)) ?? false
        timer = (try? values.decodeIfPresent(Double.self, forKey: .timer)) ?? 1
        seenHowTo = (try? values.decodeIfPresent([String].self, forKey: .seenHowTo)) ?? []
        recent = (try? values.decodeIfPresent([String].self, forKey: .recent)) ?? []
        // Settings saved before the welcome pages existed: a phone with names or finished games
        // on it has been here before.
        let beenHere = !names.isEmpty || gamesFinished > 0
        seenWelcome = (try? values.decodeIfPresent(Bool.self, forKey: .seenWelcome)) ?? beenHere
        rivalry = (try? values.decodeIfPresent([String: Int].self, forKey: .rivalry)) ?? [:]
        favorites = (try? values.decodeIfPresent([String].self, forKey: .favorites)) ?? []
        plays = (try? values.decodeIfPresent([String: Int].self, forKey: .plays)) ?? [:]
        badges = (try? values.decodeIfPresent([String].self, forKey: .badges)) ?? []
        usedRooms = (try? values.decodeIfPresent(Bool.self, forKey: .usedRooms)) ?? false
        // Settings saved before What's new existed: only a phone that has been here before has news.
        seenNews = (try? values.decodeIfPresent(String.self, forKey: .seenNews)) ?? (beenHere ? "" : Preferences.news)
    }
}

/// What happened when a deck tile was tapped.
enum DeckTapResult {
    case changed
    case needsPurchase
    case needsAgeCheck
}

/// The app's state: players, chosen decks, options and the game in progress.
@Observable
final class AppModel {
    /// Names on the card for games on this one phone. Big groups are the point.
    static let maxPlayers = 24
    static let maxNameLength = 14
    static let maxHouseCards = 60
    static let maxHouseCardLength = 140
    /// Set by the UI tests: short fuses, and no rating prompt.
    static let isUITest = ProcessInfo.processInfo.arguments.contains("-uitest")
    /// The screenshot walkthrough can ask for a full house, to photograph a crowded room.
    static let crowdSize: Int = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "-crowd"), at + 1 < arguments.count else { return 0 }
        return max(0, min(PartyGame.roomSize - 1, Int(arguments[at + 1]) ?? 0))
    }()
    static let crowdNames = [
        "Ava", "Ben", "Cleo", "Dev", "Elle", "Finn", "Gia", "Hugo", "Ivy", "Jude", "Kai", "Lena",
        "Milo", "Nora", "Owen", "Pia", "Quinn", "Remy", "Skye", "Theo", "Uma", "Vince", "Wren"
    ]
    /// The model the app is running on, for the TV screen and the party sounds.
    static weak var current: AppModel?

    let content: ContentStore
    let store: Store
    var prefs = Preferences()
    @ObservationIgnored private var lastPick: HomeGame?
    /// False while the opening moment plays. Home's pieces arrive when it turns true.
    var splashDone = AppModel.isUITest

    /// The two names on the card that opens a game for two, while that card is up.
    struct Versus: Equatable {
        let game: HomeGame
        let names: [String]
    }

    var versus: Versus?

    /// The turn based games for two open with a versus card. The quick ones start at once:
    /// a card over the board would hide the first second of the race.
    static let versusGames: Set<HomeGame> = [.four, .yesno, .pairs, .boxes, .vanish, .flip, .fuse, .pits]

    /// Whether a game for two opens with the versus card: never in the screenshot tests.
    static func opensWithVersus(_ game: HomeGame, names: [String]) -> Bool {
        versusGames.contains(game) && names.count == 2 && !isUITest
    }
    private(set) var game: GameEngine?
    /// A game of No Peeking in progress. Never set at the same time as `game`.
    private(set) var guess: GuessGame?
    /// A party room: one phone passed around, a room on this phone, or someone else's room.
    private(set) var party: PartyRoom?
    /// Rooms open nearby, seen from Home, so getting in takes one tap.
    private(set) var nearby: [FoundRoom] = []
    @ObservationIgnored private var homeFinder: PartyFinder?
    /// A match of Face Off in progress: two players on this one phone.
    private(set) var faceoff: FaceOffGame?
    private(set) var snap: SnapGame?
    private(set) var four: FourGame?
    private(set) var showdown: ShowdownGame?
    private(set) var yesno: YesNoGame?
    private(set) var pairs: PairGame?
    private(set) var boxes: BoxGame?
    private(set) var vanish: VanishGame?
    private(set) var flip: FlipGame?
    private(set) var fuse: FuseGame?
    private(set) var pits: PitGame?
    /// Sends this phone's big screen to iPads and spare phones nearby that tapped Be the screen.
    /// Nil until someone taps Connect a screen.
    private(set) var caster: ScreenCaster?
    /// True while a TV is showing the big screen (TVScreen.swift keeps it up to date).
    var tvOn = false
    /// The id this phone gives a room so it gets its seat back after a drop. The phone's own vendor id,
    /// which a backup never copies to another phone; the saved id only if there is none.
    private var partyDeviceID: String {
        PartyNet.deviceID(fallback: prefs.deviceID)
    }
    /// Tonight's stakes: what the loser of the next game has to do. Empty for none. Not saved.
    var stakes: String {
        get { stakesText }
        set {
            stakesText = String(newValue.prefix(Stakes.maxLength))
            party?.setStakes(stakesText)
        }
    }
    private var stakesText = ""
    /// The videos of losers doing their punishment, kept on this phone.
    let shame = ShameStore()
    /// Tonight's finished games, for the Night Awards. Never saved: a fresh launch is a fresh night.
    private(set) var night = NightStats()
    @ObservationIgnored private var lastNightResult: NightResult?
    @ObservationIgnored private weak var countedDare: GameEngine?
    /// No Peeking keeps its scores from lap to lap, so the awards remember what was already counted.
    @ObservationIgnored private weak var countedGuess: GuessGame?
    @ObservationIgnored private var countedScores: [Int] = []
    /// The cards this group has already been dealt. Saved between launches.
    let memory: CardMemory
    /// How many cards are in the memory, for the Options screen.
    private(set) var rememberedCount = 0

    @ObservationIgnored private let defaults: UserDefaults
    private static let prefsKey = "dare.preferences"
    private static let seenKey = "dare.seenCards"

    init(content: ContentStore = .shared, defaults: UserDefaults = .standard) {
        self.content = content
        self.defaults = defaults
        self.store = Store(productID: content.manifest.unlockAllProductId)
        let seen = Set(defaults.stringArray(forKey: AppModel.seenKey) ?? [])
        self.memory = CardMemory(seen: seen)
        self.rememberedCount = seen.count
        if let data = defaults.data(forKey: AppModel.prefsKey),
           let saved = try? JSONDecoder().decode(Preferences.self, from: data) {
            self.prefs = saved
        }
        content.setHouse(prefs.house)
        AppModel.current = self
        memory.onChange = { [weak self] seen in
            defaults.set(Array(seen), forKey: AppModel.seenKey)
            self?.rememberedCount = seen.count
        }
    }

    /// Called by the root view whenever prefs change.
    func save() {
        if let data = try? JSONEncoder().encode(prefs) {
            defaults.set(data, forKey: AppModel.prefsKey)
        }
    }

    // MARK: Players

    var canAddPlayer: Bool { prefs.names.count < AppModel.maxPlayers }

    /// Adds a player. Returns false when the name is empty, already taken, or the table is full.
    @discardableResult
    func addPlayer(_ rawName: String) -> Bool {
        let name = String(rawName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(AppModel.maxNameLength))
        guard !name.isEmpty, canAddPlayer else { return false }
        let taken = prefs.names.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
        guard !taken else { return false }
        prefs.names.append(name)
        return true
    }

    func removePlayer(at index: Int) {
        guard prefs.names.indices.contains(index) else { return }
        prefs.names.remove(at: index)
    }

    // MARK: House Deck

    var canAddHouseCard: Bool { prefs.house.count < AppModel.maxHouseCards }

    /// Adds a card the players wrote. The first one puts the House Deck into the game.
    @discardableResult
    func addHouseCard(_ rawText: String) -> Bool {
        let oneLine = rawText.split(whereSeparator: { $0.isNewline }).joined(separator: " ")
        let text = String(
            oneLine.trimmingCharacters(in: .whitespacesAndNewlines).prefix(AppModel.maxHouseCardLength)
        )
        guard !text.isEmpty, canAddHouseCard else { return false }
        let wasEmpty = prefs.house.isEmpty
        prefs.house.append(HouseCard(id: UUID().uuidString, text: text))
        content.setHouse(prefs.house)
        if wasEmpty, !prefs.selected.contains(ContentStore.houseID) {
            // It mixes with strikes decks. A Never Have I Ever or question pick stays as it is.
            let onlyStrikes = activeSelection.allSatisfy { content.info($0)?.mode == .strikes }
            if onlyStrikes {
                prefs.selected = activeSelection + [ContentStore.houseID]
            }
        }
        return true
    }

    func removeHouseCard(_ id: String) {
        prefs.house.removeAll { $0.id == id }
        content.setHouse(prefs.house)
        memory.forget(["house-" + id])
    }

    // MARK: Decks

    func isLocked(_ deck: DeckInfo) -> Bool {
        deck.premium && !store.isUnlocked
    }

    /// The chosen decks that exist and are open to this player, in the order they were picked.
    var activeSelection: [String] {
        var result: [String] = []
        for id in prefs.selected {
            guard let deck = content.info(id), !isLocked(deck), !result.contains(id) else { continue }
            if id == ContentStore.houseID && prefs.house.isEmpty { continue }
            result.append(id)
        }
        return result
    }

    func isSelected(_ deck: DeckInfo) -> Bool {
        activeSelection.contains(deck.id)
    }

    /// Strikes decks can be mixed. Never Have I Ever and the question deck play on their own.
    func toggle(_ deck: DeckInfo) -> DeckTapResult {
        if isLocked(deck) { return .needsPurchase }
        if deck.adult && !prefs.adultConfirmed { return .needsAgeCheck }

        var selection = activeSelection
        if let index = selection.firstIndex(of: deck.id) {
            selection.remove(at: index)
        } else if deck.mode != .strikes {
            selection = [deck.id]
        } else {
            selection = selection.filter { content.info($0)?.mode == .strikes }
            selection.append(deck.id)
        }
        prefs.selected = selection
        return .changed
    }

    func confirmAdult() {
        prefs.adultConfirmed = true
        party?.settings.wild = wildShare
    }

    func isBlocked(_ tag: String) -> Bool {
        prefs.blocked.contains(tag)
    }

    func setBlocked(_ tag: String, _ blocked: Bool) {
        prefs.blocked.removeAll { $0 == tag }
        if blocked {
            prefs.blocked.append(tag)
        }
    }

    // MARK: Game

    var canPlay: Bool {
        prefs.names.count >= 2 && !activeSelection.isEmpty && startProblem == nil
    }

    /// Why the chosen decks cannot start with these players and comfort filters, or nil when
    /// they can. Shown on the home screen in place of the Play button.
    var startProblem: String? {
        guard prefs.names.count >= 2, !activeSelection.isEmpty, !isGuessSelection else { return nil }
        let decks = chosenDecks
        guard !decks.isEmpty else { return nil }
        let settings = gameSettings
        let players = prefs.names.count
        if GameEngine.playableCount(decks: decks, settings: settings, playerCount: players) > 0 {
            return nil
        }
        let titles = decks.compactMap { content.deck($0.info.id)?.title }
        let deckName = titles.count == 1 ? titles[0] : L("home.problem.decks")
        // Enough cards for a bigger table: it is the players, not the filters.
        if players < 3, GameEngine.playableCount(decks: decks, settings: settings, playerCount: 3) > 0 {
            return L("home.problem.players", ["deck": deckName])
        }
        return L("home.problem.filters", ["deck": deckName])
    }

    /// The forfeit lists a loser draws from. Adult forfeits that need a phone (texting, posting,
    /// calling) only join in when the comfort filters allow phone and sending cards.
    /// Draw with `content.line(keys:)`.
    func forfeitKeys(adult: Bool) -> [String] {
        guard adult else { return ["forfeit.family"] }
        if isBlocked("phone") || isBlocked("send") {
            return ["forfeit.adult"]
        }
        return ["forfeit.adult", "forfeit.adult.phone"]
    }

    /// True when the chosen deck is a No Peeking deck.
    var isGuessSelection: Bool {
        guard let id = activeSelection.first else { return false }
        return content.info(id)?.mode == .guess
    }

    /// The chosen decks, ready for a dare game.
    private var chosenDecks: [LoadedDeck] {
        var decks: [LoadedDeck] = []
        for id in activeSelection {
            if let deck = content.loaded(id) {
                decks.append(deck)
            }
        }
        // The House Deck borrows the group cards of the decks it is mixed with.
        // Played alone it gets the ones that suit any table.
        if decks.count == 1, decks[0].info.id == ContentStore.houseID {
            var info = decks[0].info
            info.group = "family"
            decks[0] = LoadedDeck(info: info, file: decks[0].file)
        }
        return decks
    }

    private var gameSettings: GameSettings {
        GameSettings(
            heat: prefs.heat,
            strikeLimit: prefs.strikeLimit,
            groupCards: prefs.groupCards,
            blockedTags: Set(prefs.blocked)
        )
    }

    func startGame() {
        if isGuessSelection {
            guard let id = activeSelection.first, let deck = content.loaded(id),
                  let started = GuessGame(playerNames: prefs.names, deck: deck, memory: memory) else { return }
            game = nil
            party = nil
            guess = started
            playSound("Start")
            return
        }
        // A rematch: whoever lost the last game goes first.
        var startingTurn = 0
        if let last = game, last.isOver, last.players.map({ $0.name }) == prefs.names, let loser = last.loser {
            startingTurn = loser
        }
        let engine = GameEngine(
            playerNames: prefs.names,
            decks: chosenDecks,
            groupDeck: content.deck(content.manifest.groupDeck),
            settings: gameSettings,
            memory: memory,
            startingTurn: startingTurn
        )
        guard let engine = engine else { return }
        guess = nil
        party = nil
        game = engine
        playSound("Start")
    }

    func endGame() {
        game = nil
        guess = nil
    }

    // MARK: Face Off

    /// Starts a match between two players on this phone.
    func startFaceOff(names: [String]) {
        party?.close()
        party = nil
        game = nil
        guess = nil
        faceoff?.stop()
        lastNightResult = nil
        faceoff = FaceOffGame(names: names)
        playSound("Start")
    }

    func endFaceOff() {
        faceoff?.stop()
        faceoff = nil
    }

    // MARK: The other one-phone games for two

    /// A game for two on this phone is on screen.
    var duoActive: Bool {
        faceoff != nil || snap != nil || four != nil || showdown != nil || yesno != nil || pairs != nil || boxes != nil || vanish != nil || flip != nil || fuse != nil || pits != nil
    }

    // MARK: Welcome and Play again

    static let maxRecent = 8

    /// A brand new install opens on the welcome pages. Never during the screenshot walkthrough.
    var needsWelcome: Bool {
        !prefs.seenWelcome && !AppModel.isUITest
    }

    func finishWelcome() {
        prefs.seenWelcome = true
    }

    /// What's new opens once, for people who had the app before the newest games arrived.
    var needsNews: Bool {
        !needsWelcome && prefs.seenNews != Preferences.news && !AppModel.isUITest
    }

    func finishNews() {
        prefs.seenNews = Preferences.news
    }

    /// The games played lately, newest first.
    var recentGames: [HomeGame] {
        prefs.recent.compactMap { HomeGame(rawValue: $0) }.filter { !$0.isShelved }
    }

    /// "Pick for us": a game that suits the number of names on the card, and not the one it
    /// picked last time, so asking again gives another.
    func pickGame() -> HomeGame? {
        let pool = HomeGame.picks(players: prefs.names.count)
        let others = pool.filter { $0 != lastPick }
        let game = (others.isEmpty ? pool : others).randomElement()
        lastPick = game
        return game
    }

    /// The games with a heart, the newest heart first.
    var favoriteGames: [HomeGame] {
        prefs.favorites.compactMap { HomeGame(rawValue: $0) }.filter { !$0.isShelved }
    }

    func isFavorite(_ game: HomeGame) -> Bool {
        prefs.favorites.contains(game.rawValue)
    }

    /// Gives a game a heart, or takes it back.
    func toggleFavorite(_ game: HomeGame) {
        if let at = prefs.favorites.firstIndex(of: game.rawValue) {
            prefs.favorites.remove(at: at)
        } else {
            prefs.favorites.insert(game.rawValue, at: 0)
        }
    }

    /// Remembers that a game was started, for the Play again shelf.
    func notePlayed(_ game: HomeGame) {
        var list = prefs.recent.filter { $0 != game.rawValue }
        list.insert(game.rawValue, at: 0)
        prefs.recent = Array(list.prefix(AppModel.maxRecent))
        prefs.plays[game.rawValue, default: 0] += 1
    }

    // MARK: Scoreboard

    /// A game and how often it has been started.
    struct PlayCount: Identifiable, Equatable {
        let game: HomeGame
        let count: Int
        var id: String { game.rawValue }
    }

    /// Two players and their all time score against each other, the one in front first.
    struct Rivalry: Identifiable, Equatable {
        let first: String
        let second: String
        let firstWins: Int
        let secondWins: Int
        var id: String { first + "|" + second }
        var total: Int { firstWins + secondWins }
    }

    /// The games started on this phone, the most played first.
    var mostPlayed: [PlayCount] {
        prefs.plays
            .compactMap { key, count -> PlayCount? in
                guard let game = HomeGame(rawValue: key), count > 0 else { return nil }
                return PlayCount(game: game, count: count)
            }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.game.rawValue < $1.game.rawValue }
    }

    var totalPlays: Int {
        prefs.plays.values.reduce(0, +)
    }

    // MARK: Badges

    /// Something to earn by playing. Each one has a number to reach.
    enum Badge: String, CaseIterable, Identifiable {
        case first, regular, legend, explorer, pairs, duelist, nemesis, collector

        var id: String { rawValue }

        var goal: Int {
            switch self {
            case .first: return 1
            case .regular: return 10
            case .legend: return 50
            case .explorer: return 5
            case .pairs: return HomeGame.allCases.filter { $0.isDuo }.count
            case .duelist: return 5
            case .nemesis: return 10
            case .collector: return 3
            }
        }

        /// The one-color picture on its medal.
        var glyph: String {
            switch self {
            case .first: return "play"
            case .regular: return "flame"
            case .legend: return "crown"
            case .explorer: return "dice"
            case .pairs: return "people"
            case .duelist: return "thumbsup"
            case .nemesis: return "trophy"
            case .collector: return "heart-fill"
            }
        }

        var title: String { L("badge." + rawValue) }
        var how: String { L("badge." + rawValue + ".how", ["n": String(goal)]) }
    }

    /// How far along a badge is, never past its goal.
    func progress(_ badge: Badge) -> Int {
        let value: Int
        switch badge {
        case .first, .regular, .legend: value = totalPlays
        case .explorer: value = mostPlayed.count
        case .pairs: value = mostPlayed.filter { $0.game.isDuo }.count
        case .duelist: value = prefs.rivalry.values.reduce(0, +)
        case .nemesis: value = rivalries.first?.total ?? 0
        case .collector: value = favoriteGames.count
        }
        return min(max(0, value), badge.goal)
    }

    func hasEarned(_ badge: Badge) -> Bool {
        prefs.badges.contains(badge.rawValue)
    }

    /// Hands out every badge whose goal has been reached since the last look, and says which.
    @discardableResult
    func claimBadges() -> [Badge] {
        let fresh = Badge.allCases.filter { !hasEarned($0) && progress($0) >= $0.goal }
        if !fresh.isEmpty {
            prefs.badges.append(contentsOf: fresh.map(\.rawValue))
        }
        return fresh
    }

    /// A saved name as it is written on Home, or with a capital when that player has gone.
    private func shownName(_ plain: String) -> String {
        prefs.names.first { AppModel.plainName($0) == plain } ?? plain.capitalized
    }

    /// Every pair with a head to head score: the pair that has played most comes first, and
    /// in each pair the player in front is named first.
    var rivalries: [Rivalry] {
        var pairs: Set<[String]> = []
        for key in prefs.rivalry.keys {
            let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                pairs.insert(parts.sorted())
            }
        }
        return pairs
            .map { pair -> Rivalry in
                let a = prefs.rivalry[pair[0] + "|" + pair[1]] ?? 0
                let b = prefs.rivalry[pair[1] + "|" + pair[0]] ?? 0
                let lead = a >= b ? 0 : 1
                return Rivalry(
                    first: shownName(pair[lead]),
                    second: shownName(pair[1 - lead]),
                    firstWins: max(a, b),
                    secondWins: min(a, b)
                )
            }
            .filter { $0.total > 0 }
            .sorted { $0.total != $1.total ? $0.total > $1.total : $0.id < $1.id }
    }

    /// Starts one of the one-phone games for two.
    func startDuo(_ which: HomeGame, names: [String]) {
        if which.isDuo {
            notePlayed(which)
        }
        guard which != .faceoff else {
            endDuo()
            startFaceOff(names: names)
            return
        }
        party?.close()
        party = nil
        game = nil
        guess = nil
        endDuo()
        lastNightResult = nil
        switch which {
        case .snap: snap = SnapGame(names: names)
        case .four: four = FourGame(names: names)
        case .showdown: showdown = ShowdownGame(names: names)
        case .yesno: yesno = YesNoGame(names: names)
        case .pairs: pairs = PairGame(names: names)
        case .boxes: boxes = BoxGame(names: names)
        case .vanish: vanish = VanishGame(names: names)
        case .flip: flip = FlipGame(names: names)
        case .fuse: fuse = FuseGame(names: names)
        case .pits: pits = PitGame(names: names)
        default: return
        }
        if AppModel.opensWithVersus(which, names: names) {
            versus = Versus(game: which, names: names)
        }
        playSound("Start")
    }

    func endDuo() {
        versus = nil
        endFaceOff()
        snap?.stop()
        snap = nil
        four?.stop()
        four = nil
        showdown?.stop()
        showdown = nil
        yesno?.stop()
        yesno = nil
        pairs?.stop()
        pairs = nil
        boxes?.stop()
        boxes = nil
        vanish?.stop()
        vanish = nil
        flip?.stop()
        flip = nil
        fuse?.stop()
        fuse = nil
        pits?.stop()
        pits = nil
    }

    // MARK: Party games

    /// The name this phone hosts under.
    var hostName: String {
        if !prefs.myName.isEmpty { return prefs.myName }
        return prefs.names.first ?? L("party.host")
    }

    func canPass(_ game: PartyGame) -> Bool {
        prefs.names.count >= game.minPlayers
    }

    /// Starts a party game: on everyone's phone (this phone opens a room) or on this phone alone.
    func startParty(_ partyGame: PartyGame, phones: Bool) {
        if let played = HomeGame(rawValue: partyGame.rawValue) {
            notePlayed(played)
        }
        party?.close()
        if phones {
            openRoom(with: partyGame)
        } else {
            // A game that deals fewer seats takes the first names on the card.
            let names = Array(prefs.names.prefix(partyGame.maxPlayers))
            guard partyGame.canPass, let room = PartyRoom(pass: partyGame, names: names, content: content, settings: partySettings) else { return }
            room.setStakes(stakes)
            party = room
            playSound("Start")
        }
        game = nil
        guess = nil
    }

    var partySettings: PartySettings {
        PartySettings(undercover: prefs.undercover, wild: wildShare, timer: prefs.timer)
    }

    /// How much grown-up content the party games mix in at this heat. None until
    /// someone has confirmed they are 18 or older.
    var wildShare: Double {
        guard prefs.adultConfirmed else { return 0 }
        switch prefs.heat {
        case .chill: return 0
        case .classic: return 0
        case .rising: return 0.45
        case .wild: return 0.8
        }
    }

    /// Wild heat is for adults: it asks for the 18+ check first.
    func setHeat(_ heat: Heat) -> DeckTapResult {
        if heat == .wild && !prefs.adultConfirmed { return .needsAgeCheck }
        prefs.heat = heat
        party?.settings.wild = wildShare
        return .changed
    }

    /// The game a room opens on when the group gets together before picking one: the last party
    /// game played on this phone, or Imposter the first time.
    var openingGame: PartyGame {
        prefs.recent.compactMap { PartyGame(rawValue: $0) }.first { !$0.isShelved } ?? .blend
    }

    /// Opens a room on this phone. With no game named, the group gets together first and the
    /// host picks the game in the room: it starts on the last party game played here.
    func openRoom(with picked: PartyGame? = nil) {
        let partyGame = picked ?? openingGame
        party?.close()
        stopWatchingForRooms()
        prefs.usedRooms = true
        let room = PartyRoom(host: hostName, device: partyDeviceID, game: partyGame, network: !AppModel.isUITest)
        room.settings = partySettings
        room.setStakes(stakes)
        if !roomNight.isEmpty && Date().timeIntervalSince(roomNightAt) <= AppModel.nightLength {
            // The room was closed and opened again: the night carries on.
            room.share(tonight: roomNight.standings)
        }
        party = room
        if AppModel.isUITest {
            // The walkthrough has one simulator, so pretend friends join the room.
            let friends = AppModel.crowdSize > 0 ? Array(AppModel.crowdNames.prefix(AppModel.crowdSize)) : ["Ava", "Ben", "Cleo", "Dev"]
            for (index, name) in friends.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + (AppModel.crowdSize > 0 ? 0.15 : 0.3) * Double(index + 1)) { [weak room] in
                    let bot = BotLink(name: name, delay: 0.4)
                    let likes: [PartyGame] = [.fishbowl, .mostly, .fishbowl, .punch, .fishbowl, .mostly]
                    bot.wants = likes[index % likes.count]
                    room?.addBot(bot)
                }
            }
        }
        game = nil
        guess = nil
    }

    /// Looks for a friend's room nearby.
    func joinParty() {
        party?.close()
        stopWatchingForRooms()
        prefs.usedRooms = true
        game = nil
        guess = nil
        let room = PartyRoom(guest: prefs.myName, device: partyDeviceID, network: !AppModel.isUITest)
        party = room
        if AppModel.isUITest && ProcessInfo.processInfo.arguments.contains("-guest") {
            // The walkthrough can sit in somebody else's room, to photograph what a guest sees.
            let names = ["Ava", "Ben", "Cleo", prefs.myName.isEmpty ? "Sam" : prefs.myName, "Dev", "Elle", "Finn"]
            room.hearForTests(.roster(names.enumerated().map { PartyPlayer(id: $0.offset, name: $0.element) }))
            room.hearForTests(.welcome(seat: 3, room: "Ava #4821"))
            room.hearForTests(.lobby(game: PartyGame.blend.rawValue))
            room.hearForTests(.votes([PartyGame.fishbowl.rawValue: 3, PartyGame.mostly.rawValue: 1]))
            room.hearForTests(.tonight(names.enumerated().map {
                NightLine(name: $0.element, points: max(0, 11 - $0.offset * 2), won: max(0, 3 - $0.offset), played: 5)
            }))
            DispatchQueue.main.asyncAfter(deadline: .now() + 14) { [weak room] in
                room?.hearForTests(.nudge)
            }
        }
    }

    // MARK: Rooms nearby, from Home

    /// Home looks for rooms while it is on screen, once this phone has used rooms before.
    func watchForRooms() {
        guard party == nil, homeFinder == nil else {
            homeFinder?.wake()
            return
        }
        if AppModel.isUITest {
            // The walkthrough can ask for a pretend room, to photograph the card on Home.
            if ProcessInfo.processInfo.arguments.contains("-nearby") {
                let endpoint = NWEndpoint.service(name: "Sam #4821", type: PartyNet.service, domain: "local.", interface: nil)
                nearby = [FoundRoom(name: "Sam #4821", endpoint: endpoint)]
            }
            return
        }
        guard prefs.usedRooms else { return }
        let finder = PartyFinder()
        finder.onRooms = { [weak self] rooms in
            self?.nearby = rooms
        }
        finder.start()
        homeFinder = finder
    }

    /// True while Home is looking for rooms.
    var homeIsWatching: Bool { homeFinder != nil }

    func stopWatchingForRooms() {
        homeFinder?.stop()
        homeFinder = nil
        if !nearby.isEmpty {
            nearby = []
        }
    }

    /// One tap on Home: straight into the room when this phone already has a name and there
    /// is one room to pick, otherwise to the page that asks.
    func join(nearby room: FoundRoom) {
        let only = nearby.count == 1
        joinParty()
        guard only, !prefs.myName.isEmpty, !AppModel.isUITest else { return }
        party?.join(room, as: prefs.myName)
    }

    func endParty() {
        party?.close()
        party = nil
    }

    // MARK: Screens nearby

    /// Starts showing this phone's game on iPads and phones nearby that tap Be the screen.
    func startScreens() {
        guard caster == nil else { return }
        let started = ScreenCaster(model: self, network: !AppModel.isUITest)
        caster = started
        started.start()
    }

    /// Stops sending the game to screens nearby. They show it went away and wait for it to come back.
    func stopScreens() {
        caster?.stop()
        caster = nil
    }

    func forgetPlayedCards() {
        memory.forgetEverything()
    }

    // MARK: Ratings

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    /// Called when a game is played to the end, with what happened in it for the Night Awards.
    func gameFinished(_ result: NightResult? = nil) {
        prefs.gamesFinished += 1
        if let result = result {
            lastNightResult = result
            night.record(result)
        }
    }

    /// A dare game reached its last screen. Taking the ending back and ending it again is still
    /// one game, so it only counts the first time.
    func dareFinished(_ game: GameEngine) {
        guard countedDare !== game else { return }
        countedDare = game
        gameFinished(NightResult.dare(game))
    }

    /// A new match is starting: its result counts even when it matches the last one exactly,
    /// like the same player winning the rematch.
    func nightMovesOn() {
        lastNightResult = nil
    }

    // MARK: Night Awards

    /// A party game reached its last screen. The same result twice in a row counts once, so a
    /// screen that shows up again (a phone that reconnects) does not count the game twice.
    func recordNight(_ result: NightResult) {
        guard result != lastNightResult else { return }
        lastNightResult = result
        night.record(result)
        noteHeadToHead(result)
        if let room = party, room.mode == .host {
            // A phone can sit in a pocket for days with the app open. Points from another
            // night don't count toward this one.
            if Date().timeIntervalSince(roomNightAt) > AppModel.nightLength {
                roomNight = NightStats()
            }
            roomNightAt = Date()
            roomNight.record(result)
            room.share(tonight: roomNight.standings)
        }
    }

    /// The games finished in rooms on this phone tonight: the points on the lobby's board.
    private(set) var roomNight = NightStats()
    @ObservationIgnored private var roomNightAt = Date.distantPast
    /// This long without a finished game and it is a new night.
    static let nightLength: TimeInterval = 6 * 3600

    /// The host handed this phone the room: it opens the room here, with tonight's points.
    func takeOverRoom(from old: PartyRoom) {
        guard let picked = old.promoted else { return }
        // Everyone else looks for the room under this phone's name in that room.
        if !old.myName.isEmpty {
            prefs.myName = old.myName
        }
        if roomNight.isEmpty || Date().timeIntervalSince(roomNightAt) > AppModel.nightLength {
            roomNight = NightStats(carrying: old.handedTonight)
            roomNightAt = Date()
        }
        openRoom(with: picked)
    }

    /// This phone handed its room to someone else: it follows the room to their phone as a guest.
    func followRoom(to host: String) {
        if prefs.myName.isEmpty {
            prefs.myName = hostName
        }
        // A moment for the goodbyes to reach every phone before this room closes.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self = self else { return }
            self.joinParty()
            self.party?.follow(host)
        }
    }

    /// Host: hands out the bonus awards and plays the ending on every phone in the room.
    func endNight() {
        guard let room = party, let ending = NightFinale.make(roomNight, filmed: filmedTonight) else { return }
        room.endNight(ending)
    }

    // MARK: Head to head

    private static func plainName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// What a win is filed under: the winner, then the loser.
    private static func rivalryKey(_ winner: String, _ loser: String) -> String {
        plainName(winner) + "|" + plainName(loser)
    }

    /// A finished game between two of the names on Home adds to their all time score. Games
    /// played without names (Pink against Blue) are not kept: those could be anybody.
    private func noteHeadToHead(_ result: NightResult) {
        guard result.players.count == 2, result.winners.count == 1, result.losers.count == 1 else { return }
        let known = Set(prefs.names.map { AppModel.plainName($0) })
        let winner = result.winners[0]
        let loser = result.losers[0]
        guard AppModel.plainName(winner) != AppModel.plainName(loser),
              known.contains(AppModel.plainName(winner)), known.contains(AppModel.plainName(loser)) else { return }
        prefs.rivalry[AppModel.rivalryKey(winner, loser), default: 0] += 1
    }

    /// Every game for two these players have finished on this phone: how many each of them won.
    func headToHead(_ first: String, _ second: String) -> (first: Int, second: Int) {
        (prefs.rivalry[AppModel.rivalryKey(first, second)] ?? 0, prefs.rivalry[AppModel.rivalryKey(second, first)] ?? 0)
    }

    func resetHeadToHead() {
        prefs.rivalry = [:]
    }

    /// What a lap of No Peeking adds to the night: only the words guessed since the last lap.
    func nightResult(for guess: GuessGame) -> NightResult {
        let before = countedGuess === guess ? countedScores : []
        countedGuess = guess
        countedScores = guess.players.map { $0.score }
        return NightResult.guess(guess, before: before)
    }

    /// Punishments filmed for the Hall of Shame tonight, by name.
    var filmedTonight: [String: Int] {
        var counts: [String: Int] = [:]
        for clip in shame.clips where clip.date >= night.started {
            for name in clip.loser.components(separatedBy: " & ") where !name.isEmpty {
                counts[name, default: 0] += 1
            }
        }
        return counts
    }

    /// Tonight's awards. The jokes are picked again every time.
    func nightAwards() -> [NightAward] {
        NightAwards.make(night, filmed: filmedTonight)
    }

    /// True once per app version, after the second finished game. Asking marks it as asked.
    func shouldAskForRating() -> Bool {
        guard !AppModel.isUITest, prefs.gamesFinished >= 2, prefs.reviewAskedVersion != appVersion else {
            return false
        }
        prefs.reviewAskedVersion = appVersion
        return true
    }

    // MARK: Sound and vibration

    func playSound(_ name: String) {
        if prefs.sound {
            Feedback.play(name)
        }
    }

    func tap() {
        if prefs.haptics {
            Feedback.tap()
        }
    }

    func warn() {
        if prefs.haptics {
            Feedback.warning()
        }
    }

    func cheer() {
        if prefs.haptics {
            Feedback.success()
        }
    }
}

// MARK: Night Awards

/// The numbers the Night Awards are made from. Each game adds the ones it knows.
enum NightStat: String, CaseIterable {
    /// Dare cards done, and how many of them were hard.
    case dares, hard
    case skips
    /// Votes lost on a group card in the dare game.
    case roasted
    /// Rules broken, and Time Bombs that went off in their hands.
    case chaos
    /// 4Head words guessed.
    case words
    /// Fill in the Blank points.
    case laughs
    /// Two Truths and a Lie, and Imposter, points.
    case lies
    /// Trivia Night points.
    case brains
    /// Be Honest and Who Said That? points.
    case reads
    /// Sketchy points.
    case art
    /// Mafia: dealt a Devil, and sent home.
    case devil, wentHome

    /// The stat a scored party game's points count toward. Nil for a game that only counts wins.
    static func forParty(_ game: PartyGame) -> NightStat? {
        switch game.rawValue {
        case "punch": return .laughs
        case "fib", "blend": return .lies
        case "buzz": return .brains
        case "vibe", "whosaid", "sync", "mostly", "greatminds", "lineup": return .reads
        case "ballpark": return .brains
        case "blitz", "oneclue": return .words
        case "missions": return .chaos
        case "doodle": return .art
        default: return nil
        }
    }
}

/// One finished game, as the Night Awards remember it.
struct NightResult: Equatable {
    var game: String
    var players: [String]
    var winners: [String] = []
    var losers: [String] = []
    /// By player name.
    var stats: [String: [NightStat: Int]] = [:]

    mutating func add(_ stat: NightStat, _ value: Int, to name: String) {
        guard value > 0 else { return }
        stats[name, default: [:]][stat, default: 0] += value
    }

    /// A dare game: the loser, whoever finished furthest from losing, and what everyone did.
    static func dare(_ game: GameEngine) -> NightResult {
        let players = game.players
        // Never Have I Ever can have two losers.
        let losers = game.losers.filter { players.indices.contains($0) }.map { players[$0].name }
        let others = players.filter { !losers.contains($0.name) }
        var winners: [String] = []
        if game.mode == .fingers {
            if let best = others.map({ $0.fingers }).max() {
                winners = others.filter { $0.fingers == best }.map { $0.name }
            }
        } else if let best = others.map({ $0.strikes }).min() {
            winners = others.filter { $0.strikes == best }.map { $0.name }
        }
        var result = NightResult(game: "dare", players: players.map { $0.name }, winners: winners, losers: losers)
        for player in players {
            result.add(.dares, player.done, to: player.name)
            result.add(.hard, player.hardDone, to: player.name)
            result.add(.skips, player.skipped, to: player.name)
            result.add(.roasted, player.votesLost, to: player.name)
            result.add(.chaos, player.rulesBroken + player.blownUp, to: player.name)
        }
        return result
    }

    /// A lap of 4Head. `before` is everyone's score when the last lap was counted.
    static func guess(_ game: GuessGame, before: [Int]) -> NightResult {
        let losers = game.losers.map { $0.name }
        var result = NightResult(
            game: "guess",
            players: game.players.map { $0.name },
            winners: losers.isEmpty ? [] : game.winners.map { $0.name },
            losers: losers
        )
        for player in game.players {
            let earlier = player.id < before.count ? before[player.id] : 0
            result.add(.words, player.score - earlier, to: player.name)
        }
        return result
    }

    /// A scored party game: the top score wins, last place loses, and the points count toward its award.
    static func party(_ game: PartyGame, scores: [PartyScore]) -> NightResult {
        let points = scores.map { $0.score }
        let top = points.max() ?? 0
        let low = points.min() ?? 0
        var result = NightResult(game: "party." + game.rawValue, players: scores.sorted { $0.seat < $1.seat }.map { $0.name })
        if scores.count > 1 && top > low {
            result.winners = scores.filter { $0.score == top }.map { $0.name }
            result.losers = scores.filter { $0.score == low }.map { $0.name }
        }
        if let stat = NightStat.forParty(game) {
            for score in scores {
                result.add(stat, score.score, to: score.name)
            }
        }
        return result
    }

    /// Mafia: the winning side, who was a Devil, and who got sent home.
    static func mafia(_ view: NightRules.View) -> NightResult {
        var result = NightResult(game: "party.night", players: view.seats.map { $0.name })
        if let winner = view.winner {
            for seat in view.seats {
                let won: Bool
                switch winner {
                case .devils: won = seat.role == .devil
                case .crasher: won = seat.role == .crasher
                case .guests: won = seat.role != .devil && seat.role != .crasher
                }
                if won {
                    result.winners.append(seat.name)
                } else {
                    result.losers.append(seat.name)
                }
            }
        }
        for seat in view.seats {
            if seat.role == .devil {
                result.add(.devil, 1, to: seat.name)
            }
            if !seat.alive {
                result.add(.wentHome, 1, to: seat.name)
            }
        }
        return result
    }

    /// Fishbowl: the winning team's players against the other team's.
    static func fishbowl(_ view: FishbowlRules.View) -> NightResult {
        var result = NightResult(game: "party.fishbowl", players: view.members.map { $0.name })
        if let winner = view.winner {
            result.winners = view.members.filter { $0.team == winner }.map { $0.name }
            result.losers = view.members.filter { $0.team != winner }.map { $0.name }
        }
        return result
    }

    /// Code Words: the winning team against the other one.
    static func links(_ view: LinksRules.View) -> NightResult {
        var result = NightResult(game: "party.links", players: view.members.map { $0.name })
        if let winner = view.winner {
            result.winners = view.members.filter { $0.team == winner }.map { $0.name }
            result.losers = view.members.filter { $0.team != winner }.map { $0.name }
        }
        return result
    }
}

/// One player's night so far.
struct NightPlayer: Equatable, Identifiable {
    let name: String
    var played = 0
    var won = 0
    var lost = 0
    var stats: [NightStat: Int] = [:]
    var id: String { name }

    func value(_ stat: NightStat) -> Int {
        stats[stat] ?? 0
    }
}

/// Every game finished since the app was opened, by player. Kept in memory only.
struct NightStats: Equatable {
    let started: Date
    private(set) var games = 0
    /// In the order they first showed up.
    private(set) var players: [NightPlayer] = []

    init(started: Date = Date()) {
        self.started = started
    }

    /// A night picked up from the points another phone sent along when it handed over the room.
    /// Points are wins times three plus one for each game finished without coming last.
    init(carrying lines: [NightLine], started: Date = Date()) {
        self.started = started
        players = lines.map { line in
            let stayed = max(0, line.points - line.won * NightStats.winPoints)
            return NightPlayer(name: line.name, played: line.played, won: line.won, lost: max(0, line.played - line.won - stayed))
        }
        games = lines.map(\.played).max() ?? 0
    }

    var isEmpty: Bool { players.isEmpty }

    func player(_ name: String) -> NightPlayer? {
        players.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    mutating func record(_ result: NightResult) {
        games += 1
        var seen = Set<String>()
        for name in result.players {
            guard !name.isEmpty, seen.insert(name.lowercased()).inserted else { continue }
            let index: Int
            if let found = players.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                index = found
            } else {
                players.append(NightPlayer(name: name))
                index = players.count - 1
            }
            players[index].played += 1
            if result.winners.contains(name) {
                players[index].won += 1
            }
            if result.losers.contains(name) {
                players[index].lost += 1
            }
            for (stat, value) in result.stats[name] ?? [:] {
                players[index].stats[stat, default: 0] += value
            }
        }
    }
}

/// One award on the Night Awards card.
struct NightAward: Identifiable, Equatable {
    enum Kind: String, CaseIterable {
        case mvp, shame, fearless, chicken, comedy, brain, poker, suspicious, mind, picasso, words, target, chaos
        /// For players who won nothing else, so everyone gets a line on the card.
        case happy, extra, snacks

        static let fallbacks: [Kind] = [.happy, .extra, .snacks]

        var isFallback: Bool { Kind.fallbacks.contains(self) }

        var icon: String {
            switch self {
            case .mvp: return "Icon-fearless"
            case .shame: return "Icon-skull"
            case .fearless: return "Icon-daredevil"
            case .chicken: return "Icon-chicken"
            case .comedy: return "Icon-game-punch"
            case .brain: return "Icon-game-buzz"
            case .poker: return "Icon-game-fib"
            case .suspicious: return "Icon-game-night"
            case .mind: return "Icon-game-whosaid"
            case .picasso: return "Icon-game-doodle"
            case .words: return "Icon-peek-mix"
            case .target: return "Icon-target"
            case .chaos: return "Icon-chaos"
            case .happy: return "Icon-night-guest"
            case .extra: return "Icon-untouchable"
            case .snacks: return "Icon-party"
            }
        }
    }

    let kind: Kind
    let name: String
    let count: Int
    let title: String
    /// The number behind it, like "3 wins". Empty for awards without one.
    let unit: String
    let line: String
    var id: String { kind.rawValue + "|" + name }
}

/// An award's name, the number under it and its jokes, from Content/<language>/party/awards.json.
struct NightAwardText: Decodable {
    let title: String
    var one: String?
    var other: String?
    let lines: [String]
}

/// Turns the night into awards with real names on them.
enum NightAwards {
    /// The most rows the card has room for.
    static let maxRows = 8
    /// Awards to hand out when everyone already has one and there is more to say.
    static let target = 6

    static let text: [String: NightAwardText] =
        ContentStore.shared.partyFile("awards", as: [String: NightAwardText].self) ?? [:]

    /// How a player ranks for an award (0 is not in the running), and the number shown with it.
    static func score(_ kind: NightAward.Kind, _ player: NightPlayer, filmed: Int) -> (rank: Int, shown: Int) {
        switch kind {
        case .mvp: return (player.won, player.won)
        case .shame: return (player.lost + filmed, player.lost + filmed)
        case .fearless: return (player.value(.dares) + player.value(.hard), player.value(.dares))
        case .chicken: return (player.value(.skips), player.value(.skips))
        case .comedy: return (player.value(.laughs), player.value(.laughs))
        case .brain: return (player.value(.brains), player.value(.brains))
        case .poker: return (player.value(.lies), player.value(.lies))
        case .suspicious: return (player.value(.devil) * 2 + player.value(.wentHome), 0)
        case .mind: return (player.value(.reads), player.value(.reads))
        case .picasso: return (player.value(.art), player.value(.art))
        case .words: return (player.value(.words), player.value(.words))
        case .target: return (player.value(.roasted), player.value(.roasted))
        case .chaos: return (player.value(.chaos), player.value(.chaos))
        case .happy, .extra, .snacks: return (0, 0)
        }
    }

    /// Every award goes to whoever leads it. When the lead is shared, someone without an award
    /// yet gets it. Anyone still empty handed gets a consolation award, then the card is topped
    /// up to `target` rows with the awards that were left over.
    static func make(_ night: NightStats, filmed: [String: Int] = [:]) -> [NightAward] {
        let players = night.players
        guard !players.isEmpty else { return [] }
        var given: [NightAward] = []
        var awarded = Set<String>()
        var usedLines = Set<String>()
        var leftovers: [(kind: NightAward.Kind, leaders: [NightPlayer])] = []

        func give(_ kind: NightAward.Kind, _ player: NightPlayer) {
            let shown = score(kind, player, filmed: filmed[player.name] ?? 0).shown
            let made = award(kind, name: player.name, count: shown, avoiding: usedLines)
            usedLines.insert(made.line)
            given.append(made)
            awarded.insert(player.name)
        }

        for kind in NightAward.Kind.allCases where !kind.isFallback {
            let ranks = players.map { score(kind, $0, filmed: filmed[$0.name] ?? 0).rank }
            guard let top = ranks.max(), top > 0 else { continue }
            let leaders = players.indices.filter { ranks[$0] == top }.map { players[$0] }
            if given.count < maxRows, let pick = leaders.first(where: { !awarded.contains($0.name) }) {
                give(kind, pick)
            } else {
                leftovers.append((kind: kind, leaders: leaders))
            }
        }

        var consolation = 0
        for player in players where !awarded.contains(player.name) && given.count < maxRows {
            let kinds = NightAward.Kind.fallbacks
            give(kinds[consolation % kinds.count], player)
            consolation += 1
        }

        for item in leftovers where given.count < target {
            if let pick = item.leaders.first {
                give(item.kind, pick)
            }
        }

        let order = NightAward.Kind.allCases
        return given.enumerated().sorted { first, second in
            let a = order.firstIndex(of: first.element.kind) ?? 0
            let b = order.firstIndex(of: second.element.kind) ?? 0
            return a != b ? a < b : first.offset < second.offset
        }.map { $0.element }
    }

    static func award(_ kind: NightAward.Kind, name: String, count: Int, avoiding used: Set<String> = []) -> NightAward {
        let entry = text[kind.rawValue]
        var unit = ""
        if count > 0, let one = entry?.one, let other = entry?.other {
            unit = (count == 1 ? one : other).replacingOccurrences(of: "{n}", with: String(count))
        }
        let lines = entry?.lines ?? []
        let fresh = lines.filter { !used.contains($0.replacingOccurrences(of: "{name}", with: name)) }
        let line = (fresh.randomElement() ?? lines.randomElement() ?? "").replacingOccurrences(of: "{name}", with: name)
        return NightAward(kind: kind, name: name, count: count, title: entry?.title ?? kind.rawValue, unit: unit, line: line)
    }
}
