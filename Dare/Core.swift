import Foundation

// Data types shared by the content files (Dare/Content) and the game engine.
// Nothing in this file touches the UI.

enum GameMode: String, Codable {
    case strikes   // do the card or take strikes; first to the limit loses
    case fingers   // Never Have I Ever; first to run out of fingers loses
    case chat      // questions only, no score
    case guess     // No Peeking: the phone on a forehead, the others give clues
}

enum CardKind: String, Codable {
    case dare, truth, rule, vote, duel, never, question
    /// Time Bomb: the phone is passed around while a hidden fuse burns.
    case bomb
    /// No Peeking: a word to guess. The text is the word.
    case word
}

enum Heat: String, Codable, CaseIterable, Identifiable {
    case chill, classic, wild, rising
    var id: String { rawValue }
}

/// Tags a group can switch off in Options. They match the "tags" lists in the deck files.
enum CardTag {
    static let all = ["phone", "send", "touch", "strip"]
}

struct Card: Codable, Identifiable, Hashable {
    let id: String
    /// May contain {p} (the player whose turn it is), {a} and {b} (other players picked at random).
    let text: String
    let kind: CardKind
    /// 1 easy, 2 medium, 3 hard. Missing for cards that have no difficulty.
    var level: Int?
    /// Length of the built-in timer, when the card has one.
    var seconds: Int?
    var tags: [String]?
    /// Group cards only: true when the card is fine for the family deck.
    var family: Bool?
}

struct DeckFile: Codable {
    let id: String
    let title: String
    let tagline: String
    let cards: [Card]
}

struct DeckInfo: Codable, Identifiable, Hashable {
    let id: String
    let mode: GameMode
    let emoji: String
    let colors: [String]
    let adult: Bool
    let premium: Bool
    /// Which group cards may be mixed in: "adult", "family", or nil for none.
    var group: String?
}

struct Manifest: Codable {
    let version: Int
    let languages: [String]
    let unlockAllProductId: String
    let groupDeck: String
    let decks: [DeckInfo]
}

struct LoadedDeck {
    let info: DeckInfo
    let file: DeckFile
}

/// A card a player wrote for the House Deck.
struct HouseCard: Codable, Identifiable, Equatable {
    let id: String
    var text: String
}

/// The cards a group has already been dealt, kept between games so a deck plays
/// all the way through before any card comes back.
final class CardMemory {
    private(set) var seen: Set<String>
    /// Called after every change, so the owner can save.
    var onChange: ((Set<String>) -> Void)?

    init(seen: Set<String> = []) {
        self.seen = seen
    }

    func mark(_ id: String) {
        if seen.insert(id).inserted {
            onChange?(seen)
        }
    }

    func forget(_ ids: [String]) {
        let before = seen.count
        seen.subtract(ids)
        if seen.count != before {
            onChange?(seen)
        }
    }

    func forgetEverything() {
        guard !seen.isEmpty else { return }
        seen = []
        onChange?(seen)
    }
}
