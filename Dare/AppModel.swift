import Foundation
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
    static let maxPlayers = 12
    static let maxNameLength = 14
    static let maxHouseCards = 60
    static let maxHouseCardLength = 140
    /// Set by the UI tests: short fuses, and no rating prompt.
    static let isUITest = ProcessInfo.processInfo.arguments.contains("-uitest")
    /// The model the app is running on, for the TV screen and the party sounds.
    static weak var current: AppModel?

    let content: ContentStore
    let store: Store
    var prefs = Preferences()
    private(set) var game: GameEngine?
    /// A game of No Peeking in progress. Never set at the same time as `game`.
    private(set) var guess: GuessGame?
    /// A party room: one phone passed around, a room on this phone, or someone else's room.
    private(set) var party: PartyRoom?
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
        prefs.names.count >= 2 && !activeSelection.isEmpty
    }

    /// True when the chosen deck is a No Peeking deck.
    var isGuessSelection: Bool {
        guard let id = activeSelection.first else { return false }
        return content.info(id)?.mode == .guess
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
        let settings = GameSettings(
            heat: prefs.heat,
            strikeLimit: prefs.strikeLimit,
            groupCards: prefs.groupCards,
            blockedTags: Set(prefs.blocked)
        )
        let engine = GameEngine(
            playerNames: prefs.names,
            decks: decks,
            groupDeck: content.deck(content.manifest.groupDeck),
            settings: settings,
            memory: memory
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
        party?.close()
        if phones {
            let room = PartyRoom(host: hostName, device: prefs.deviceID, game: partyGame, network: !AppModel.isUITest)
            room.settings = partySettings
            room.setStakes(stakes)
            party = room
            if AppModel.isUITest {
                // The walkthrough has one simulator, so pretend friends join the room.
                for (index, name) in ["Ava", "Ben", "Cleo", "Dev"].enumerated() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3 * Double(index + 1)) { [weak room] in
                        room?.addBot(BotLink(name: name, delay: 0.4))
                    }
                }
            }
        } else {
            guard let room = PartyRoom(pass: partyGame, names: prefs.names, content: content, settings: partySettings) else { return }
            room.setStakes(stakes)
            party = room
            playSound("Start")
        }
        game = nil
        guess = nil
    }

    var partySettings: PartySettings {
        PartySettings(undercover: prefs.undercover, wild: wildShare)
    }

    /// How much grown-up content the party games mix in at this heat. None until
    /// someone has confirmed they are 18 or older.
    var wildShare: Double {
        guard prefs.adultConfirmed else { return 0 }
        switch prefs.heat {
        case .chill: return 0
        case .classic: return 0.3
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

    /// Looks for a friend's room nearby.
    func joinParty() {
        party?.close()
        game = nil
        guess = nil
        party = PartyRoom(guest: prefs.myName, device: prefs.deviceID, network: !AppModel.isUITest)
    }

    func endParty() {
        party?.close()
        party = nil
    }

    func forgetPlayedCards() {
        memory.forgetEverything()
    }

    // MARK: Ratings

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    /// Called when a game is played to the end.
    func gameFinished() {
        prefs.gamesFinished += 1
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
