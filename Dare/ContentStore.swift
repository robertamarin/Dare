import Foundation

/// Loads the decks and the interface text from the Content folder in the app bundle.
/// Adding a language means adding a folder next to "en" and listing it in manifest.json.
final class ContentStore {
    static let shared = ContentStore()

    let manifest: Manifest
    let language: String
    private let strings: [String: String]
    private let fallbackStrings: [String: String]
    private let deckFiles: [String: DeckFile]
    private let lines: [String: [String]]
    private let root: URL?

    /// The deck of cards the players wrote themselves. It is not in the manifest.
    static let houseID = "house"
    static let houseInfo = DeckInfo(
        id: houseID, mode: .strikes, emoji: "", colors: ["#C026D3", "#FDE047"],
        adult: false, premium: false, group: nil
    )
    private var houseCards: [Card] = []

    init(
        root: URL? = Bundle.main.url(forResource: "Content", withExtension: nil),
        preferredLanguages: [String] = Locale.preferredLanguages
    ) {
        let decoder = JSONDecoder()

        func load<T: Decodable>(_ type: T.Type, _ path: String) -> T? {
            guard let url = root?.appendingPathComponent(path), let data = try? Data(contentsOf: url) else {
                return nil
            }
            do {
                return try decoder.decode(type, from: data)
            } catch {
                assertionFailure("Could not read content file \(path): \(error)")
                return nil
            }
        }

        let loadedManifest = load(Manifest.self, "manifest.json")
            ?? Manifest(version: 0, languages: ["en"], unlockAllProductId: "", groupDeck: "group", decks: [])

        var chosen = loadedManifest.languages.first ?? "en"
        for preferred in preferredLanguages {
            let code = String(preferred.prefix(2)).lowercased()
            if loadedManifest.languages.contains(code) {
                chosen = code
                break
            }
        }

        var files: [String: DeckFile] = [:]
        var ids = loadedManifest.decks.map { $0.id }
        ids.append(loadedManifest.groupDeck)
        for id in ids {
            if let file = load(DeckFile.self, "\(chosen)/decks/\(id).json") {
                files[id] = file
            } else if chosen != "en", let file = load(DeckFile.self, "en/decks/\(id).json") {
                files[id] = file
            }
        }

        self.root = root
        self.manifest = loadedManifest
        self.language = chosen
        self.strings = load([String: String].self, "\(chosen)/strings.json") ?? [:]
        self.fallbackStrings = chosen == "en" ? [:] : (load([String: String].self, "en/strings.json") ?? [:])
        self.deckFiles = files
        self.lines = load([String: [String]].self, "\(chosen)/lines.json")
            ?? (chosen == "en" ? nil : load([String: [String]].self, "en/lines.json"))
            ?? [:]
    }

    /// A file from the party folder, Content/<language>/party/<name>.json, in English if it is missing.
    func partyFile<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        for code in [language, "en"] {
            guard let url = root?.appendingPathComponent("\(code)/party/\(name).json"),
                  let data = try? Data(contentsOf: url) else { continue }
            if let value = try? JSONDecoder().decode(type, from: data) {
                return value
            }
        }
        return nil
    }

    func info(_ id: String) -> DeckInfo? {
        if id == ContentStore.houseID { return ContentStore.houseInfo }
        return manifest.decks.first { $0.id == id }
    }

    func deck(_ id: String) -> DeckFile? {
        if id == ContentStore.houseID {
            return DeckFile(id: id, title: string("house.title"), tagline: string("house.tagline"), cards: houseCards)
        }
        return deckFiles[id]
    }

    /// Replaces the House Deck. "@" in a card stands for a random other player.
    func setHouse(_ cards: [HouseCard]) {
        houseCards = cards.map { card in
            Card(
                id: "house-" + card.id,
                text: card.text.replacingOccurrences(of: "@", with: "{a}"),
                kind: .dare, level: nil, seconds: nil, tags: nil, family: nil
            )
        }
    }

    func loaded(_ id: String) -> LoadedDeck? {
        guard let info = info(id), let file = deck(id) else { return nil }
        return LoadedDeck(info: info, file: file)
    }

    /// A random one-liner from lines.json (roasts, forfeits), with {placeholders} filled in.
    /// Returns nil when the list is missing or empty.
    func line(_ key: String, _ values: [String: String] = [:], not previous: String? = nil) -> String? {
        var options = lines[key] ?? []
        if options.count > 1, let previous = previous {
            options.removeAll { filled($0, values) == previous }
        }
        guard let chosen = options.randomElement() else { return nil }
        return filled(chosen, values)
    }

    func lineCount(_ key: String) -> Int {
        lines[key]?.count ?? 0
    }

    private func filled(_ text: String, _ values: [String: String]) -> String {
        var result = text
        for (name, value) in values {
            result = result.replacingOccurrences(of: "{\(name)}", with: value)
        }
        return result
    }

    /// Interface text for a key, with {placeholders} filled in.
    func string(_ key: String, _ values: [String: String] = [:]) -> String {
        var text = strings[key] ?? fallbackStrings[key] ?? key
        for (name, value) in values {
            text = text.replacingOccurrences(of: "{\(name)}", with: value)
        }
        return text
    }
}

/// Shorthand for interface text: L("game.round", ["n": "3"]).
func L(_ key: String, _ values: [String: String] = [:]) -> String {
    ContentStore.shared.string(key, values)
}
