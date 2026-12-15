import AVFoundation
import SwiftUI
import UIKit

// Colors, shared controls, sounds and vibration.

enum Theme {
    static let background = Color(hex: "#0B0B12")
    static let surface = Color(hex: "#171722")
    static let surface2 = Color(hex: "#232331")
    static let danger = Color(hex: "#FF4D5E")
    static let success = Color(hex: "#2DD4A7")
    static let paper = Color(hex: "#FFFDF8")
    static let ink = Color(hex: "#16161F")
    static let gold = Color(hex: "#FFD166")
    static let muted = Color.white.opacity(0.62)

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension Color {
    /// Reads a color written as "#RRGGBB".
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        let value = UInt64(cleaned, radix: 16) ?? 0
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }
}

extension DeckInfo {
    var accent: Color {
        Color(hex: colors.first ?? "#FF2D6F")
    }

    var gradient: LinearGradient {
        let first = Color(hex: colors.first ?? "#FF2D6F")
        let last = Color(hex: colors.last ?? "#FF8A3D")
        return LinearGradient(colors: [first, last], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The large rounded button used on every screen.
struct BigButtonStyle: ButtonStyle {
    var background: AnyShapeStyle
    var foreground: Color = .white
    var compact = false

    static var plain: BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(Theme.surface2))
    }

    static var plainCompact: BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(Theme.surface2), compact: true)
    }

    static var white: BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(Color.white), foreground: .black)
    }

    static var danger: BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(Theme.danger))
    }

    static var off: BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(Theme.surface2), foreground: Theme.muted)
    }

    /// Filled with the deck's own gradient.
    static func deck(_ deck: DeckInfo?) -> BigButtonStyle {
        if let deck = deck {
            return BigButtonStyle(background: AnyShapeStyle(deck.gradient))
        }
        return BigButtonStyle(background: AnyShapeStyle(Theme.danger))
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.rounded(compact ? 17 : 19, .heavy))
            .foregroundStyle(foreground)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: compact ? 52 : 58)
            .background(background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Lays children out left to right and wraps to a new line when the row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let available = proposal.width ?? .infinity
        let result = arrange(subviews, width: available)
        let width = available.isFinite ? available : result.size.width
        return CGSize(width: width, height: result.size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(subviews, width: bounds.width)
        for (index, frame) in result.frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (frames, CGSize(width: widest, height: y + rowHeight))
    }
}

/// The shared look of the bottom sheets.
struct SheetScaffold<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(Theme.rounded(22, .black))
                    .padding(.bottom, 4)
                content
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.surface)
        .preferredColorScheme(.dark)
    }
}

/// Sounds, vibration and keeping the screen on. AppModel decides whether they are switched on.
enum Feedback {
    private static var player: AVAudioPlayer?

    static func play(_ name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return }
        // "Ambient" keeps the party's music playing underneath the sound effect.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [])
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }

    static func tap() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func keepAwake(_ on: Bool) {
        UIApplication.shared.isIdleTimerDisabled = on
    }
}
