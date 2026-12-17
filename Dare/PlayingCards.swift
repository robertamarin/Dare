import SwiftUI

// The standard 52 card deck shared by the card games (Four Kings, Spoons, Horse Race, Ride the Bus, Cheat).
// Cards are plain Codable values so they travel inside a party View like any other field.

/// One playing card.
struct PlayingCard: Codable, Hashable, Identifiable {
    enum Suit: String, Codable, CaseIterable {
        case spades, hearts, diamonds, clubs

        /// The suit mark, drawn as text.
        var symbol: String {
            switch self {
            case .spades: return "\u{2660}"
            case .hearts: return "\u{2665}"
            case .diamonds: return "\u{2666}"
            case .clubs: return "\u{2663}"
            }
        }

        var isRed: Bool { self == .hearts || self == .diamonds }

        /// The suit name for buttons and announcements, like "Hearts".
        var title: String { L("cards.suit.\(rawValue)") }
    }

    /// 1 is the Ace, 11 Jack, 12 Queen, 13 King.
    let rank: Int
    let suit: Suit

    var id: String { "\(rank)-\(suit.rawValue)" }
    var isRed: Bool { suit.isRed }

    /// The corner label: A, 2 to 10, J, Q, K.
    var rankLabel: String {
        switch rank {
        case 1: return "A"
        case 11: return "J"
        case 12: return "Q"
        case 13: return "K"
        default: return String(rank)
        }
    }

    /// The rank as a word, like "Queen" or "7".
    var rankTitle: String {
        switch rank {
        case 1: return L("cards.rank.ace")
        case 11: return L("cards.rank.jack")
        case 12: return L("cards.rank.queen")
        case 13: return L("cards.rank.king")
        default: return String(rank)
        }
    }

    /// Aces high: 2 is lowest, Ace is 14. Used by games that compare cards.
    var highValue: Int { rank == 1 ? 14 : rank }

    /// A fresh 52 card deck in order.
    static var fullDeck: [PlayingCard] {
        Suit.allCases.flatMap { suit in (1...13).map { PlayingCard(rank: $0, suit: suit) } }
    }

    /// A shuffled deck. Pass a generator in tests for a fixed order.
    static func shuffled<G: RandomNumberGenerator>(using generator: inout G) -> [PlayingCard] {
        fullDeck.shuffled(using: &generator)
    }

    static func shuffled() -> [PlayingCard] {
        fullDeck.shuffled()
    }
}

/// A playing card drawn the Dare Daddy way: a white sticker with a thick ink outline and a solid shadow.
/// `faceUp == false` shows the back in the game's colors.
struct PlayingCardView: View {
    let card: PlayingCard?
    var faceUp = true
    var width: CGFloat = 90
    /// The back of the card.
    var back: Color = Theme.surface
    var back2: Color = Theme.gold
    /// A picked card lifts and gets a gold outline.
    var selected = false

    private var height: CGFloat { width * 1.4 }
    private var radius: CGFloat { width * 0.14 }
    private var ink: Color { (card?.isRed ?? false) ? Color(hex: "#E11D48") : Theme.ink }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if faceUp, let card {
                shape.fill(.white)
                VStack(spacing: 0) {
                    HStack {
                        corner(card)
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                    Text(card.suit.symbol)
                        .font(.system(size: width * 0.5, weight: .black, design: .rounded))
                    Spacer(minLength: 0)
                    HStack {
                        Spacer(minLength: 0)
                        corner(card).rotationEffect(.degrees(180))
                    }
                }
                .foregroundStyle(ink)
                .padding(width * 0.08)
            } else {
                shape.fill(back)
                shape
                    .inset(by: width * 0.08)
                    .stroke(back2, style: StrokeStyle(lineWidth: max(2, width * 0.03), dash: [width * 0.06, width * 0.05]))
                Text("DD")
                    .font(.system(size: width * 0.28, weight: .black, design: .rounded))
                    .foregroundStyle(back2)
            }
        }
        .frame(width: width, height: height)
        .overlay(shape.stroke(selected ? Theme.gold : Theme.ink, lineWidth: selected ? max(3, width * 0.05) : max(2, width * 0.03)))
        .background(shape.fill(Theme.ink).offset(y: max(2, width * 0.05)))
        .offset(y: selected ? -width * 0.12 : 0)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selected)
        .accessibilityElement()
        .accessibilityLabel(faceUp && card != nil ? L("cards.a11y", ["rank": card!.rankTitle, "suit": card!.suit.title]) : L("cards.a11y.back"))
    }

    private func corner(_ card: PlayingCard) -> some View {
        VStack(spacing: -width * 0.04) {
            Text(card.rankLabel)
                .font(.system(size: width * 0.22, weight: .black, design: .rounded))
            Text(card.suit.symbol)
                .font(.system(size: width * 0.16, weight: .black, design: .rounded))
        }
    }
}
