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

/// A suit drawn from our own artwork (the Suit-* images), not a font symbol.
/// `chip` puts it on a white sticker disc, for dark backgrounds where a black spade would vanish.
struct SuitMark: View {
    let suit: PlayingCard.Suit
    var size: CGFloat = 24
    var chip = false

    var body: some View {
        if chip {
            Image("Suit-" + suit.rawValue)
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.58, height: size * 0.58)
                .frame(width: size, height: size)
                .background(Circle().fill(.white))
                .overlay(Circle().stroke(Theme.ink, lineWidth: max(1.5, size * 0.07)))
                .background(Circle().fill(Theme.ink).offset(y: max(1.5, size * 0.08)))
                .accessibilityLabel(suit.title)
        } else {
            Image("Suit-" + suit.rawValue)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityLabel(suit.title)
        }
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
                face(card)
                    .padding(width * 0.08)
            } else {
                shape.fill(back)
                cardBack
            }
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.stroke(selected ? Theme.gold : Theme.ink, lineWidth: selected ? max(3, width * 0.05) : max(2, width * 0.03)))
        .background(shape.fill(Theme.ink).offset(y: max(2, width * 0.05)))
        .offset(y: selected ? -width * 0.12 : 0)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selected)
        .accessibilityElement()
        .accessibilityLabel(a11y)
    }

    private var a11y: String {
        if faceUp, let card {
            return L("cards.a11y", ["rank": card.rankTitle, "suit": card.suit.title])
        }
        return L("cards.a11y.back")
    }

    /// Corners with the rank and suit, and the middle: one big suit, or a court card's letter in a frame.
    private func face(_ card: PlayingCard) -> some View {
        VStack(spacing: 0) {
            HStack {
                corner(card)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            if card.rank >= 11 {
                court(card)
            } else {
                SuitMark(suit: card.suit, size: width * (card.rank == 1 ? 0.5 : 0.4))
            }
            Spacer(minLength: 0)
            HStack {
                Spacer(minLength: 0)
                corner(card).rotationEffect(.degrees(180))
            }
        }
    }

    /// Jack, Queen and King: the letter on a tinted plate, with a crown on the King and Queen.
    private func court(_ card: PlayingCard) -> some View {
        let plate = RoundedRectangle(cornerRadius: width * 0.08, style: .continuous)
        return VStack(spacing: -width * 0.03) {
            if card.rank >= 12 {
                StickerIcon(name: "IconSmall-crown", size: width * (card.rank == 13 ? 0.3 : 0.22))
                    .zIndex(1)
            }
            HStack(spacing: width * 0.02) {
                Text(card.rankLabel)
                    .font(.system(size: width * 0.3, weight: .black, design: .rounded))
                    .foregroundStyle(ink)
                SuitMark(suit: card.suit, size: width * 0.18)
            }
            .padding(.horizontal, width * 0.07)
            .padding(.vertical, width * 0.03)
            .background(plate.fill(ink.opacity(0.1)))
            .overlay(plate.stroke(ink, lineWidth: max(1.5, width * 0.022)))
        }
    }

    private func corner(_ card: PlayingCard) -> some View {
        VStack(spacing: width * 0.005) {
            Text(card.rankLabel)
                .font(.system(size: width * 0.2, weight: .black, design: .rounded))
                .foregroundStyle(ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            SuitMark(suit: card.suit, size: width * 0.14)
        }
        .frame(width: width * 0.24)
    }

    /// The back: a diamond lattice in the game's second color, a frame, and a crest in the middle.
    private var cardBack: some View {
        let inner = RoundedRectangle(cornerRadius: radius * 0.6, style: .continuous)
        return ZStack {
            Canvas { context, size in
                let step = max(6, size.width * 0.16)
                var path = Path()
                var x = -size.height
                while x < size.width + size.height {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x + size.height, y: size.height))
                    path.move(to: CGPoint(x: x + size.height, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    x += step
                }
                context.stroke(path, with: .color(back2.opacity(0.35)), lineWidth: max(1, size.width * 0.012))
            }
            .padding(width * 0.09)
            .clipShape(inner.inset(by: width * 0.09))
            inner
                .inset(by: width * 0.08)
                .stroke(back2, lineWidth: max(1.5, width * 0.025))
            Circle()
                .fill(back)
                .frame(width: width * 0.46, height: width * 0.46)
                .overlay(Circle().stroke(back2, lineWidth: max(1.5, width * 0.025)))
            Text("DD")
                .font(.system(size: width * 0.2, weight: .black, design: .rounded))
                .foregroundStyle(back2)
        }
    }
}
