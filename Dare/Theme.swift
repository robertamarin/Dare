import AVFoundation
import SwiftUI
import UIKit

// Colors, shared controls, sounds and vibration.

enum Theme {
    static let background = Color(hex: "#2A1269")
    static let backgroundDeep = Color(hex: "#14072F")
    static let surface = Color(hex: "#24105A")
    static let surface2 = Color(hex: "#3B1F8F")
    static let danger = Color(hex: "#FF4B4B")
    static let success = Color(hex: "#2DD4A7")
    static let paper = Color(hex: "#FFF8EA")
    /// The dark outline and hard shadow color that every sticker shape shares.
    static let ink = Color(hex: "#150833")
    static let gold = Color(hex: "#FFD23F")
    static let pink = Color(hex: "#FF9ED2")
    static let muted = Color.white.opacity(0.7)

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// The backdrop behind every screen: deep violet, three soft lights that wander slowly, and a
/// faint dot pattern on top. The lights hold still for Reduce Motion and in the screenshot tests.
struct ScreenBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A light: its color, where in its loop it starts, how fast it goes and how far it reaches.
    private struct Light {
        let color: Color
        let phase: Double
        let speed: Double
        let reach: Double
    }

    private static let lights = [
        Light(color: Color(hex: "#FF4FA3"), phase: 0.4, speed: 0.070, reach: 0.62),
        Light(color: Color(hex: "#3B82F6"), phase: 2.6, speed: 0.050, reach: 0.70),
        Light(color: Color(hex: "#FFD23F"), phase: 4.4, speed: 0.060, reach: 0.42)
    ]

    private static func drawLights(_ context: GraphicsContext, _ size: CGSize, _ t: Double) {
        for light in lights {
            let x = size.width * (0.5 + 0.45 * sin(t * light.speed + light.phase))
            let y = size.height * (0.45 + 0.4 * cos(t * light.speed * 0.8 + light.phase * 1.7))
            let radius = max(size.width, size.height) * light.reach * 0.6
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(
                Path(ellipseIn: rect),
                with: .radialGradient(
                    Gradient(colors: [light.color.opacity(0.2), light.color.opacity(0)]),
                    center: CGPoint(x: x, y: y),
                    startRadius: 0,
                    endRadius: radius
                )
            )
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.background, Theme.backgroundDeep],
                startPoint: .top,
                endPoint: .bottom
            )
            if reduceMotion || AppModel.isUITest {
                Canvas { context, size in
                    ScreenBackground.drawLights(context, size, 0)
                }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, size in
                        ScreenBackground.drawLights(context, size, t)
                    }
                }
            }
            Canvas { context, size in
                let step: CGFloat = 26
                var row = 0
                var y: CGFloat = 0
                while y < size.height {
                    var x: CGFloat = row % 2 == 0 ? 0 : step / 2
                    while x < size.width {
                        let dot = Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3))
                        context.fill(dot, with: .color(Color.white.opacity(0.055)))
                        x += step
                    }
                    y += step / 2
                    row += 1
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// The app's signature shape: a flat fill, a dark outline and a hard shadow underneath,
/// like a die-cut sticker. Buttons, tiles, cards and chips are all built from it.
struct StickerPlate<S: InsettableShape>: View {
    let shape: S
    var fill: AnyShapeStyle
    var depth: CGFloat = 5
    var line: CGFloat = 3
    var outline: Color = Theme.ink

    var body: some View {
        ZStack {
            if depth > 0 {
                shape.fill(Theme.ink).offset(y: depth)
            }
            shape.fill(fill)
            shape.strokeBorder(outline, lineWidth: line)
        }
    }
}

extension View {
    /// Puts a rounded sticker plate behind the view.
    func sticker<F: ShapeStyle>(_ fill: F, radius: CGFloat = 20, depth: CGFloat = 5, line: CGFloat = 3) -> some View {
        background(
            StickerPlate(
                shape: RoundedRectangle(cornerRadius: radius, style: .continuous),
                fill: AnyShapeStyle(fill),
                depth: depth,
                line: line
            )
        )
    }

    /// Puts a pill-shaped sticker plate behind the view.
    func stickerCapsule<F: ShapeStyle>(_ fill: F, depth: CGFloat = 3, line: CGFloat = 2.5) -> some View {
        background(StickerPlate(shape: Capsule(), fill: AnyShapeStyle(fill), depth: depth, line: line))
    }

    /// A solid drop shadow with no blur, for big white lettering.
    func hardShadow(_ y: CGFloat = 3) -> some View {
        shadow(color: Theme.ink, radius: 0, x: 0, y: y)
    }
}

/// The app's name as live lettering: sharp at any size, readable on any background.
/// "Dare" in white, "Daddy!" in gold, a solid ink shadow and a little tilt, like a sticker.
struct DareWordmark: View {
    var size: CGFloat = 30

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.22) {
            Text("Dare")
                .foregroundStyle(.white)
            Text("Daddy!")
                .foregroundStyle(Theme.gold)
        }
        .font(Theme.rounded(size, .black))
        .lineLimit(1)
        .fixedSize()
        .shadow(color: Theme.ink, radius: 0, x: 0, y: max(2, size * 0.09))
        .rotationEffect(.degrees(-3))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dare Daddy")
        .accessibilityAddTraits(.isHeader)
    }
}

/// One of the custom icons from the asset catalog.
struct StickerIcon: View {
    let name: String
    var size: CGFloat

    var body: some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A deck's icon. A deck that ships without its own artwork gets the confetti sticker, never an emoji.
struct DeckIcon: View {
    let deck: DeckInfo
    var size: CGFloat
    /// The small version has a thinner border and no shadow, for labels.
    var small = false

    var body: some View {
        let name = (small ? "IconSmall-" : "Icon-") + deck.id
        if UIImage(named: name) != nil {
            StickerIcon(name: name, size: size)
        } else {
            StickerIcon(name: (small ? "IconSmall-" : "Icon-") + "confetti", size: size)
        }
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

    /// The deck's second color, used for decoration on its tile.
    var accent2: Color {
        Color(hex: colors.last ?? "#FF8A3D")
    }

    var gradient: LinearGradient {
        let first = Color(hex: colors.first ?? "#FF2D6F")
        let last = Color(hex: colors.last ?? "#FF8A3D")
        return LinearGradient(colors: [first, last], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// For posters, tiles and rows: the whole thing sinks and shrinks a touch while a finger is on it,
/// and springs back when the finger lifts.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.955 : 1)
            .offset(y: configuration.isPressed ? 3 : 0)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(.spring(response: 0.24, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressStyle {
    /// Sinks and springs back. See `PressStyle`.
    static var press: PressStyle { PressStyle() }
}

/// The large button used on every screen. It sits on a hard shadow and drops onto it when pressed.
struct BigButtonStyle: ButtonStyle {
    var background: AnyShapeStyle
    var foreground: Color = .white
    var compact = false
    var depth: CGFloat = 5

    static var plain: BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(Theme.surface2))
    }

    static var plainCompact: BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(Theme.surface2), compact: true)
    }

    static var white: BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(Theme.paper), foreground: Theme.ink)
    }

    static var danger: BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(Theme.danger))
    }

    static var off: BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(Theme.surface), foreground: Theme.muted, depth: 0)
    }

    /// Filled with any color.
    static func color(_ color: Color) -> BigButtonStyle {
        BigButtonStyle(background: AnyShapeStyle(color))
    }

    /// Filled with the deck's own color.
    static func deck(_ deck: DeckInfo?) -> BigButtonStyle {
        if let deck = deck {
            return BigButtonStyle(background: AnyShapeStyle(deck.accent))
        }
        return BigButtonStyle(background: AnyShapeStyle(Theme.danger))
    }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shownDepth = pressed ? min(depth, 1) : depth
        let lettering = foreground == .white && depth > 0 ? Theme.ink.opacity(0.5) : Color.clear
        return configuration.label
            .font(Theme.rounded(compact ? 17 : 19, .heavy))
            .foregroundStyle(foreground)
            .shadow(color: lettering, radius: 0, x: 0, y: 2)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: compact ? 52 : 58)
            .background(
                StickerPlate(
                    shape: RoundedRectangle(cornerRadius: 20, style: .continuous),
                    fill: background,
                    depth: shownDepth
                )
            )
            .offset(y: depth - shownDepth)
            .animation(.easeOut(duration: 0.08), value: pressed)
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
    /// A tall sheet always opens full height, for sheets with a keyboard or a picture.
    let tall: Bool
    let content: Content

    init(title: String, tall: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.tall = tall
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(Theme.rounded(24, .black))
                    .hardShadow(2)
                    .padding(.bottom, 4)
                content
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        // On an iPad: a page-sized sheet with the type scaled like the screen behind it.
        .padSheet()
        // On an iPad a half-height sheet is a small floating box that hides the lower buttons.
        .presentationDetents(tall || UIDevice.current.userInterfaceIdiom == .pad ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.surface)
        .preferredColorScheme(.dark)
    }
}

/// Sounds, vibration and keeping the screen on. AppModel decides whether they are switched on.
enum Feedback {
    private static var players: [String: AVAudioPlayer] = [:]

    /// Plays a sound from the app bundle, or from the Content/sounds folder.
    static func play(_ name: String) {
        if players[name] == nil {
            let url = Bundle.main.url(forResource: name, withExtension: "wav")
                ?? Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Content/sounds")
            guard let url = url, let loaded = try? AVAudioPlayer(contentsOf: url) else { return }
            loaded.prepareToPlay()
            players[name] = loaded
        }
        guard let player = players[name] else { return }
        // "Playback" still sounds with the silent switch on, so the Time Bomb goes BOOM in a loud
        // room. Mixing keeps the party's music playing underneath. Set before every sound, because
        // the camera in the Hall of Shame swaps the category for its own.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        player.currentTime = 0
        player.play()
    }

    static func tap() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// The kinds of buzz the app uses, from a soft tick to an error.
    enum Buzz {
        case selection, light, medium, heavy, success, warning, error
    }

    static func buzz(_ kind: Buzz) {
        switch kind {
        case .selection:
            UISelectionFeedbackGenerator().selectionChanged()
        case .light:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .medium:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .heavy:
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case .success:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error:
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    static func keepAwake(_ on: Bool) {
        UIApplication.shared.isIdleTimerDisabled = on
    }
}
