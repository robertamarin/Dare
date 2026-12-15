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

    let content: ContentStore
    let store: Store
    var prefs = Preferences()
    private(set) var game: GameEngine?

    @ObservationIgnored private let defaults: UserDefaults
    private static let prefsKey = "dare.preferences"

    init(content: ContentStore = .shared, defaults: UserDefaults = .standard) {
        self.content = content
        self.defaults = defaults
        self.store = Store(productID: content.manifest.unlockAllProductId)
        if let data = defaults.data(forKey: AppModel.prefsKey),
           let saved = try? JSONDecoder().decode(Preferences.self, from: data) {
            self.prefs = saved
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

    // MARK: Decks

    func isLocked(_ deck: DeckInfo) -> Bool {
        deck.premium && !store.isUnlocked
    }

    /// The chosen decks that exist and are open to this player, in the order they were picked.
    var activeSelection: [String] {
        var result: [String] = []
        for id in prefs.selected {
            guard let deck = content.info(id), !isLocked(deck), !result.contains(id) else { continue }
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

    func startGame() {
        var decks: [LoadedDeck] = []
        for id in activeSelection {
            if let deck = content.loaded(id) {
                decks.append(deck)
            }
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
            settings: settings
        )
        guard let engine = engine else { return }
        game = engine
        playSound("Start")
    }

    func endGame() {
        game = nil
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
}
