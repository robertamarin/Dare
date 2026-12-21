import SwiftUI

// The show around the party games: cards that flip, a drumroll before every result,
// scores that race up, confetti for the winner and a moving backdrop for each game.

/// Sound and vibration for the party screens. Both follow the switches in Options.
enum PartyFX {
    static func sound(_ name: String) {
        AppModel.current?.playSound(name)
    }

    static func tap() {
        AppModel.current?.tap()
    }

    static func cheer() {
        AppModel.current?.cheer()
    }

    static func warn() {
        AppModel.current?.warn()
    }

    /// Animations are quick in the UI walkthrough so it does not wait on them.
    static var slow: Bool { !AppModel.isUITest }

    /// Every outcome in one place: what it sounds like and how it buzzes.
    enum Moment {
        /// A game is won.
        case win
        /// Someone loses the night.
        case lose
        /// A result comes in, good news.
        case reveal
        /// A result comes in, bad news: the imposter got away, nobody found the lie.
        case twist
        /// A clock ticking down.
        case tick
        /// A name or answer is picked, before it is sent.
        case pick
        /// A vote or answer is sent.
        case send
        /// A strike lands in the dare game.
        case strike
        /// A dare card is done and flicked away.
        case done
        /// The top answer lands at the end of a results list.
        case land

        var sound: String? {
            switch self {
            case .win: return "fanfare"
            case .lose: return "boom"
            case .reveal: return "reveal"
            case .twist: return "buzzer"
            case .tick: return "tick"
            case .pick: return nil
            case .send: return "pop"
            case .strike: return "pop"
            case .done: return "whoosh"
            case .land: return "ding"
            }
        }

        var buzz: Feedback.Buzz {
            switch self {
            case .win, .reveal: return .success
            case .lose, .twist: return .error
            case .tick, .send: return .light
            case .pick: return .selection
            case .strike: return .heavy
            case .done, .land: return .medium
            }
        }
    }

    /// A buzz that gets harder and closer together for this long, for the wait before a result.
    /// Every phone runs the same one from the same message, so the whole room shakes together.
    @MainActor
    static func rumble(_ seconds: Double) async {
        guard slow else {
            try? await Task.sleep(nanoseconds: 200_000_000)
            return
        }
        let haptics = AppModel.current?.prefs.haptics ?? false
        let began = Date()
        while !Task.isCancelled {
            let part = Date().timeIntervalSince(began) / max(seconds, 0.1)
            if part >= 1 { return }
            if haptics {
                Feedback.buzz(part < 0.45 ? .light : (part < 0.8 ? .medium : .heavy))
            }
            try? await Task.sleep(nanoseconds: UInt64((0.17 - 0.09 * part) * 1_000_000_000))
        }
    }

    /// Plays a moment's sound and buzz, each only when its switch in Options is on.
    static func play(_ moment: Moment) {
        guard let model = AppModel.current else { return }
        if let sound = moment.sound {
            model.playSound(sound)
        }
        if model.prefs.haptics {
            Feedback.buzz(moment.buzz)
        }
    }
}

// MARK: Flip card

/// Shows which face of a flip card is up as the card turns, so each face only shows on its own side.
private struct FlipFace: ViewModifier, Animatable {
    var angle: Double
    let front: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity((angle < 90) == front ? 1 : 0)
    }
}

/// A secret card that starts face down. One tap flips it over with a sound and a buzz.
struct PartyFlipCard<Back: View>: View {
    let game: PartyGame
    var title = L("blend.flip")
    var detail = L("blend.flip.detail")
    var onFlip: () -> Void = {}
    let back: Back
    @State private var flipped = false

    init(game: PartyGame, title: String = L("blend.flip"), detail: String = L("blend.flip.detail"),
         onFlip: @escaping () -> Void = {}, @ViewBuilder back: () -> Back) {
        self.game = game
        self.title = title
        self.detail = detail
        self.onFlip = onFlip
        self.back = back()
    }

    var body: some View {
        let angle: Double = flipped ? 180 : 0
        Button {
            guard !flipped else { return }
            PartyFX.sound("flip")
            PartyFX.tap()
            withAnimation(.spring(response: PartyFX.slow ? 0.6 : 0.2, dampingFraction: 0.78)) {
                flipped = true
            }
            onFlip()
        } label: {
            ZStack {
                cover
                    .modifier(FlipFace(angle: angle, front: true))
                back
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                    .modifier(FlipFace(angle: angle, front: false))
            }
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(flipped ? "flipped-card" : "flip-card")
    }

    private var cover: some View {
        VStack(spacing: 14) {
            StickerIcon(name: game.icon, size: 104)
                .phaseAnimator([false, true]) { content, up in
                    content
                        .scaleEffect(up ? 1.06 : 0.97)
                        .rotationEffect(.degrees(up ? 4 : -4))
                } animation: { _ in
                    .easeInOut(duration: 1.1)
                }
            Text(title)
                .font(Theme.rounded(26, .black))
                .hardShadow(2)
                .multilineTextAlignment(.center)
            Text(detail)
                .font(Theme.rounded(15, .bold))
                .opacity(0.85)
                .multilineTextAlignment(.center)
            Glyph("tap", size: 33)
                .padding(.top, 4)
                .phaseAnimator([false, true]) { content, down in
                    content.offset(y: down ? 5 : -3)
                } animation: { _ in
                    .easeInOut(duration: 0.6)
                }
        }
        .foregroundStyle(.white)
        .padding(26)
        .frame(maxWidth: .infinity, minHeight: 300)
        .background {
            ZStack {
                LinearGradient(colors: [game.accent, game.accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
                CardPattern()
                    .opacity(0.18)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.ink, lineWidth: 3))
        .sticker(Theme.ink, radius: 28, depth: 6)
        .padding(.bottom, 6)
    }
}

/// Diagonal rows of small diamonds on the back of a card.
private struct CardPattern: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 28
            var y: CGFloat = -step
            var row = 0
            while y < size.height + step {
                var x: CGFloat = row % 2 == 0 ? 0 : step / 2
                while x < size.width + step {
                    var diamond = Path()
                    diamond.move(to: CGPoint(x: x, y: y - 6))
                    diamond.addLine(to: CGPoint(x: x + 6, y: y))
                    diamond.addLine(to: CGPoint(x: x, y: y + 6))
                    diamond.addLine(to: CGPoint(x: x - 6, y: y))
                    diamond.closeSubpath()
                    context.fill(diamond, with: .color(.white))
                    x += step
                }
                y += step / 2
                row += 1
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: Drumroll

/// Holds a result back behind a short drumroll, then springs it in.
private struct PartySuspense: ViewModifier {
    let key: String?
    let game: PartyGame
    let title: String
    /// Bad news under the drumroll gets its own sting.
    let bad: Bool
    /// Who did not make it, lowest first, called out one by one under the drumroll.
    let climb: [String]
    @Environment(\.partyOnTV) private var onTV
    @State private var shown: String?
    @State private var waiting: Bool

    init(key: String?, game: PartyGame, title: String, bad: Bool = false, climb: [String] = []) {
        self.key = key
        self.game = game
        self.title = title
        self.bad = bad
        self.climb = climb
        _waiting = State(initialValue: key != nil)
    }

    func body(content: Content) -> some View {
        // The result isn't built until the drumroll ends, so its own entrance animations
        // (pops, growing score bars, host lines) play when everyone is looking.
        Group {
            if waiting {
                SuspenseCard(game: game, title: title, climb: climb)
                    .padding(.top, 60)
                    .frame(maxWidth: .infinity, minHeight: 420, alignment: .top)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            } else {
                content
                    .transition(.scale(scale: 0.92, anchor: .top).combined(with: .opacity))
            }
        }
            .onAppear {
                start(key)
            }
            .onChange(of: key) { _, now in
                start(now)
            }
    }

    private func start(_ key: String?) {
        guard let key = key, key != shown else { return }
        shown = key
        waiting = true
        let quiet = onTV
        let moment: PartyFX.Moment = bad ? .twist : .reveal
        if !quiet {
            PartyFX.sound("drumroll")
            Task { @MainActor in
                await PartyFX.rumble(1.7)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (PartyFX.slow ? 1.9 : 0.2)) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.68)) {
                waiting = false
            }
            if !quiet {
                PartyFX.play(moment)
            }
        }
    }
}

private struct SuspenseCard: View {
    let game: PartyGame
    let title: String
    var climb: [String] = []
    @State private var at = 0

    var body: some View {
        VStack(spacing: 18) {
            StickerIcon(name: game.icon, size: 120)
                .phaseAnimator([0, 1, 2, 3]) { content, step in
                    content
                        .scaleEffect(step % 2 == 0 ? 1.0 : 1.12)
                        .rotationEffect(.degrees(step == 1 ? -8 : step == 3 ? 8 : 0))
                } animation: { _ in
                    .easeInOut(duration: 0.18)
                }
            Text(title)
                .font(Theme.rounded(28, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                ForEach(0..<3) { index in
                    Circle()
                        .fill(index == 1 ? game.accent2 : game.accent)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().stroke(Theme.ink, lineWidth: 2.5))
                        .phaseAnimator([false, true]) { content, up in
                            content.offset(y: up ? -10 : 0)
                        } animation: { _ in
                            .easeInOut(duration: 0.3).delay(Double(index) * 0.1)
                        }
                }
            }
            if climb.indices.contains(at) {
                Text(climb[at])
                    .font(Theme.rounded(22, .black))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .stickerCapsule(Theme.paper)
                    .id(at)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .task {
            guard climb.count > 1, PartyFX.slow else { return }
            // The last one stands alone for a beat before the winner drops.
            let step = 1.7 / Double(climb.count)
            for next in 1..<climb.count {
                try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
                if Task.isCancelled { return }
                withAnimation(.spring(response: 0.22, dampingFraction: 0.7)) {
                    at = next
                }
            }
        }
    }
}

extension View {
    /// Plays a drumroll the first time `key` turns up, before showing the result underneath.
    /// `bad` swaps the reveal for a sting and an error buzz, for news the room won't like.
    /// `climb` calls out who did not make it, lowest first, while the drums roll.
    func partySuspense(_ key: String?, game: PartyGame, title: String = L("party.counting"), bad: Bool = false, climb: [String] = []) -> some View {
        modifier(PartySuspense(key: key, game: game, title: title, bad: bad, climb: climb))
    }

    /// A slow swell and tilt that never stops, for the small things that want a glance: a New
    /// tag, the discs of a winning line. Off for Reduce Motion and in the screenshot tests.
    func pulse(_ on: Bool = true) -> some View {
        modifier(Pulse(on: on))
    }

    /// A band of light that crosses the view every few seconds, for the one button a page wants
    /// pressed. It is switched off for Reduce Motion and in the screenshot tests.
    func shine(radius: CGFloat = 20) -> some View {
        modifier(Shine(radius: radius))
    }

    /// One of Home's pieces arriving when the app opens: it rises into place and fades in, each
    /// piece a beat after the one before. Reduce Motion gets the fade alone.
    func entrance(_ shown: Bool, _ order: Int) -> some View {
        modifier(Entrance(shown: shown, order: order))
    }

    /// Springs in from a little smaller the first time it shows. A slam comes down from bigger
    /// instead, for the one result everyone is waiting for. Reduce Motion gets a plain fade.
    func partyPop(delay: Double = 0, slam: Bool = false) -> some View {
        modifier(PartyPop(delay: delay, slam: slam))
    }
}

private struct Pulse: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if on && !reduceMotion && !AppModel.isUITest {
            content.phaseAnimator([false, true]) { view, big in
                view
                    .scaleEffect(big ? 1.1 : 1)
                    .rotationEffect(.degrees(big ? -4 : 3))
            } animation: { _ in
                .easeInOut(duration: 0.85)
            }
        } else {
            content
        }
    }
}

private struct Shine: ViewModifier {
    let radius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How long between sweeps, and the part of that the sweep itself takes.
    private static let cycle = 3.8
    private static let sweep = 0.24

    func body(content: Content) -> some View {
        if reduceMotion || AppModel.isUITest {
            content
        } else {
            content.overlay {
                GeometryReader { geo in
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                        let now = timeline.date.timeIntervalSinceReferenceDate
                        let part = now.truncatingRemainder(dividingBy: Shine.cycle) / Shine.cycle
                        let progress = min(1, part / Shine.sweep)
                        LinearGradient(
                            colors: [.white.opacity(0), .white.opacity(0.4), .white.opacity(0)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: geo.size.width * 0.4, height: geo.size.height * 2.4)
                        .rotationEffect(.degrees(20))
                        .position(
                            x: geo.size.width * (-0.3 + 1.6 * progress),
                            y: geo.size.height / 2
                        )
                        .opacity(part < Shine.sweep ? 1 : 0)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .allowsHitTesting(false)
            }
        }
    }
}

private struct Entrance: ViewModifier {
    let shown: Bool
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 46)
            .scaleEffect(shown || reduceMotion ? 1 : 0.94)
            .animation(.spring(response: 0.55, dampingFraction: 0.72).delay(0.09 * Double(order)), value: shown)
    }
}

private struct PartyPop: ViewModifier {
    let delay: Double
    let slam: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = !PartyFX.slow

    private var startScale: CGFloat {
        if reduceMotion { return 1 }
        return slam ? 1.7 : 0.6
    }

    private var startAngle: Double {
        if reduceMotion { return 0 }
        return slam ? -8 : -6
    }

    private var popAnimation: Animation {
        if reduceMotion { return .easeOut(duration: 0.25) }
        return slam ? .spring(response: 0.38, dampingFraction: 0.55) : .spring(response: 0.5, dampingFraction: 0.6)
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown ? 1 : startScale)
            .rotationEffect(.degrees(shown ? 0 : startAngle))
            .opacity(shown ? 1 : 0)
            .onAppear {
                withAnimation(popAnimation.delay(delay)) {
                    shown = true
                }
            }
    }
}

// MARK: Host

/// The Host's faces. The Host is the app's mascot: a cocky retro microphone with a mustache.
enum HostMood: String {
    case smug, cackle, gasp, sideeye, sleepy

    /// A face for a line: smug most of the time, the others for variety. Always the same for one line.
    static func face(for text: String) -> HostMood {
        let faces: [HostMood] = [.smug, .smug, .cackle, .gasp, .sideeye, .smug, .cackle]
        let sum = text.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return faces[sum % faces.count]
    }
}

/// The Host walks on when a pass-the-phone game starts (Dares, Never Have I Ever, questions, 4Head):
/// the game's sticker, its name and his opening line. Once per game per launch, tap to close,
/// and he leaves by himself after a few seconds.
struct HostEntrance: View {
    /// The host.json moment, like "intro.dares".
    let moment: String
    let title: String
    let icon: String
    let accent: Color
    var values: [String: String] = [:]
    private static var introduced: Set<String> = []
    @State private var showing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if showing {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .transition(.opacity)
                VStack(spacing: 14) {
                    StickerIcon(name: icon, size: 88)
                        .bob()
                    Text(L("party.intro.kicker"))
                        .font(Theme.rounded(13, .black))
                        .tracking(1.2)
                        .foregroundStyle(Theme.gold)
                    Text(title)
                        .font(Theme.rounded(36, .black))
                        .foregroundStyle(.white)
                        .hardShadow(3)
                        .multilineTextAlignment(.center)
                    HostLine(text: HostSays(moment, values, salt: moment + String(Int.random(in: 0...9))), delay: 0.25)
                    Button(L("party.intro.go")) {
                        close()
                    }
                    .buttonStyle(BigButtonStyle.color(accent))
                    .accessibilityIdentifier("host-entrance-go")
                }
                .padding(22)
                .frame(maxWidth: 460)
                .background(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(LinearGradient(colors: [Theme.surface, Theme.ink], startPoint: .top, endPoint: .bottom))
                )
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(accent, lineWidth: 3))
                .padding(24)
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .contentShape(Rectangle())
        .allowsHitTesting(showing)
        .onTapGesture {
            close()
        }
        .onAppear {
            guard !AppModel.isUITest, !HostEntrance.introduced.contains(moment) else { return }
            HostEntrance.introduced.insert(moment)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                showing = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 9) {
                close()
            }
        }
    }

    private func close() {
        guard showing else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            showing = false
        }
    }
}

/// The Host, pulling a face. Talks (a little squash and stretch) when it appears.
struct HostFace: View {
    var mood = HostMood.smug
    var size: CGFloat = 40

    var body: some View {
        StickerIcon(name: (size < 60 ? "IconSmall-host-" : "Icon-host-") + mood.rawValue, size: size)
            .phaseAnimator([1.0, 1.06, 1.0, 1.04, 1.0], trigger: mood) { content, scale in
                content.scaleEffect(x: 1, y: scale, anchor: .bottom)
            } animation: { _ in
                .easeInOut(duration: 0.16)
            }
            .accessibilityHidden(true)
    }
}

/// The host's comment on what just happened, under a result. Shows nothing when there is no line.
/// He is a character, not an icon: big, with his name on a speech bubble, and he bounces as he talks.
struct HostLine: View {
    let text: String?
    var delay = 0.6
    /// Nil lets the line pick a face, the same face every time for the same line.
    var mood: HostMood? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var talking = false

    var body: some View {
        if let text = text {
            let face = mood ?? HostMood.face(for: text)
            HStack(alignment: .bottom, spacing: 2) {
                HostFace(mood: face, size: 78)
                    // A few quick bounces while he delivers the line, then he settles.
                    .phaseAnimator([0.0, -7.0, 0.0, -4.0, 0.0], trigger: talking) { content, lift in
                        content.offset(y: reduceMotion ? 0 : lift)
                    } animation: { _ in
                        .easeOut(duration: 0.13)
                    }
                    .offset(y: 6)
                ZStack(alignment: .bottomLeading) {
                    HostBubbleTail()
                        .fill(Theme.surface)
                        .overlay(HostBubbleTail().stroke(Theme.ink, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round)))
                        .frame(width: 16, height: 18)
                        .offset(x: -11, y: -10)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("host.name"))
                            .font(Theme.rounded(11, .black))
                            .tracking(1.2)
                            .foregroundStyle(Theme.gold)
                        Text(text)
                            .font(Theme.rounded(16.5, .heavy))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .sticker(Theme.surface, radius: 18, depth: 3, line: 2.5)
                }
            }
            .padding(.bottom, 3)
            .partyPop(delay: PartyFX.slow ? delay : 0)
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + (PartyFX.slow ? delay : 0) + 0.15) {
                    talking.toggle()
                }
            }
            .onChange(of: text) { _, _ in
                talking.toggle()
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("host-line")
        }
    }
}

/// The little point on the host's speech bubble, aimed at his face.
struct HostBubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.55))
        return path
    }
}

// MARK: Clock

/// How long the clocks run, picked by the host in the lobby.
enum PartyTimer {
    /// The choices, as a share of the normal time. Zero is no timer at all.
    static let choices: [Double] = [0, 1, 1.5, 2]
    /// The host's choice for the game being dealt. Only the host's rules read it.
    static var pace: Double = 1

    /// `seconds` at the chosen pace, or zero when the host picked no timer.
    static func seconds(_ seconds: Int) -> Int {
        guard pace > 0 else { return 0 }
        return max(5, Int((Double(seconds) * pace).rounded()))
    }

    /// For a clock the game can't do without: longer when the host asked for more time,
    /// the normal length when they asked for none.
    static func always(_ seconds: Int) -> Int {
        Int((Double(seconds) * max(1, pace)).rounded())
    }

    /// Games with a clock on everyone's phone.
    static func hasClock(_ game: PartyGame) -> Bool {
        switch game {
        case .blend, .night, .links, .punch, .whosaid, .doodle, .vibe, .buzz, .fib, .fishbowl, .cheat, .mostly: return true
        case .greatminds, .lineup, .ballpark, .blitz, .oneclue: return true
        case .kings, .spoons, .derby, .bus, .sync, .missions: return false
        }
    }

    /// Games where the clock is the game, so they keep one even when the host picked no timer.
    static func needsClock(_ game: PartyGame) -> Bool {
        game == .fishbowl || game == .cheat || game == .blitz
    }

    /// "No timer", "Normal", "Longer", "Extra long".
    static func title(_ pace: Double) -> String {
        if pace <= 0 { return L("party.timer.off") }
        if pace < 1.25 { return L("party.timer.normal") }
        if pace < 1.75 { return L("party.timer.longer") }
        return L("party.timer.longest")
    }
}

/// The room's clock. It keeps time like any clock, except that it stands still while the
/// host has the game paused, so every countdown picks up where it stopped. Timed screens
/// and the games' rules read the time from here instead of from `Date()`.
@Observable
final class PartyClock {
    static let shared = PartyClock()

    /// True while the host has the game paused.
    private(set) var held = false
    /// Goes up each time the game is paused or picked back up, so a countdown that was
    /// waiting starts again with the time it had left.
    private(set) var generation = 0
    @ObservationIgnored private var heldTotal: TimeInterval = 0
    @ObservationIgnored private var heldSince: Date?
    /// When each running countdown runs out, on this clock.
    @ObservationIgnored private var ends: [String: Date] = [:]

    /// The time on the room's clock.
    static func now() -> Date {
        shared.time()
    }

    /// The room's time at the given moment: the real time less every second spent paused.
    func time(_ wall: Date = Date()) -> Date {
        let frozen = heldSince.map { max(0, wall.timeIntervalSince($0)) } ?? 0
        return wall.addingTimeInterval(-(heldTotal + frozen))
    }

    /// Pauses the game, or picks it back up.
    func hold(_ on: Bool) {
        guard on != held else { return }
        if on {
            heldSince = Date()
        } else if let since = heldSince {
            heldTotal += max(0, Date().timeIntervalSince(since))
            heldSince = nil
        }
        held = on
        generation += 1
    }

    /// A new game: nothing paused, and no countdown carries over.
    func reset() {
        ends = [:]
        hold(false)
    }

    /// When the countdown named `key` runs out, on the room's clock. The first ask sets it,
    /// `seconds` from now; later asks get the same answer, so a countdown picked up after a pause
    /// carries on from where it stopped. A key whose countdown ran out a while ago starts afresh.
    func end(_ key: String, seconds: Double) -> Date {
        let now = time()
        if let end = ends[key], now.timeIntervalSince(end) < PartyClock.forgetAfter {
            return end
        }
        let end = now.addingTimeInterval(max(0, seconds))
        ends[key] = end
        return end
    }

    /// Sleeps until `end` on the room's clock. True when it comes. False straight away while the
    /// game is paused, or when the wait is cancelled (the step moved on, or the game was paused).
    @MainActor
    func wait(until end: Date) async -> Bool {
        guard !held else { return false }
        let left = end.timeIntervalSince(time())
        if left > 0 {
            try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000))
        }
        return !Task.isCancelled && !held
    }

    /// Waits out the countdown named `key`. See `end(_:seconds:)`.
    @MainActor
    func wait(_ key: String, seconds: Double) async -> Bool {
        await wait(until: end(key, seconds: seconds))
    }

    /// Seconds after a countdown runs out before its name can start a new one.
    static let forgetAfter: TimeInterval = 20
}

/// The shared countdown bar for any timed step: a number and a bar that turns red near the end.
/// Each screen keeps its own start time on the room's clock (reset when the step changes) so
/// phones with slightly different clocks still agree. Pair it with `.partyClock` to act when
/// time runs out. It stands still while the game is paused.
struct PartyClockBar: View {
    let limit: Int
    let startedAt: Date
    var color: Color = Theme.gold

    var body: some View {
        let total = Double(max(1, limit))
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let left = max(0, total - PartyClock.shared.time(timeline.date).timeIntervalSince(startedAt))
            let share = left / total
            HStack(spacing: 10) {
                Glyph("timer", size: 19)
                // Three digits fit on one line: a longer timer runs past 99 seconds.
                Text(String(Int(left.rounded(.up))))
                    .font(Theme.rounded(18, .black))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 34)
                GeometryReader { box in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.surface2)
                        Capsule()
                            .fill(share < 0.25 ? Theme.danger : color)
                            .frame(width: box.size.width * share)
                    }
                }
                .frame(height: 14)
                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
            }
        }
        .foregroundStyle(.white)
        .padding(.bottom, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("party.clock.label", ["n": String(limit)]))
        .accessibilityIdentifier("party-clock")
    }
}

extension View {
    /// Runs `expired` once when `seconds` have passed since the step identified by `key` began,
    /// not counting time paused. A new key (the next step, or time added) restarts it.
    /// Does nothing when `seconds` is zero.
    func partyClock(key: String, seconds: Int, expired: @escaping () -> Void) -> some View {
        modifier(PartyClockTask(key: key, seconds: seconds, expired: expired))
    }

    /// Like `task(id:)`, but it starts over when the game is paused or picked back up. Pair it
    /// with `PartyClock.wait` so a countdown carries on from where it stopped.
    func partyTask(id: String, _ work: @escaping @MainActor () async -> Void) -> some View {
        modifier(PartyTaskRunner(id: id, work: work))
    }
}

private struct PartyClockTask: ViewModifier {
    let key: String
    let seconds: Int
    let expired: () -> Void

    func body(content: Content) -> some View {
        content.partyTask(id: key) {
            guard seconds > 0, await PartyClock.shared.wait(key, seconds: Double(seconds)) else { return }
            expired()
        }
    }
}

private struct PartyTaskRunner: ViewModifier {
    let id: String
    let work: @MainActor () async -> Void

    func body(content: Content) -> some View {
        content.task(id: id + "#" + String(PartyClock.shared.generation)) {
            await work()
        }
    }
}

// MARK: Scores

/// A number that counts up to its value when it changes.
struct CountUp: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(String(Int(value.rounded())))
            .monospacedDigit()
    }
}

/// One line of a scoreboard, with a bar that grows to the score.
struct PartyScoreBar: View {
    let rank: Int
    let name: String
    let score: Int
    let top: Int
    let color: Color
    let grown: Bool

    var body: some View {
        let leader = rank == 1 && score > 0
        let share = top > 0 ? Double(max(score, 0)) / Double(top) : 0
        HStack(spacing: 10) {
            Text(String(rank))
                .font(Theme.rounded(15, .black))
                .frame(width: 26, height: 26)
                .background(Circle().fill(leader ? Theme.ink.opacity(0.15) : Color.white.opacity(0.12)))
            Text(name)
                .font(Theme.rounded(16, .heavy))
                .lineLimit(1)
            if leader {
                StickerIcon(name: "IconSmall-crown", size: 24)
                    .partyPop(delay: 0.9)
            }
            Spacer(minLength: 0)
            CountUp(value: grown ? Double(score) : 0)
                .font(Theme.rounded(20, .black))
        }
        .foregroundStyle(leader ? Theme.ink : .white)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(alignment: .leading) {
            GeometryReader { box in
                Rectangle()
                    .fill(leader ? Color.white.opacity(0.35) : color.opacity(0.55))
                    .frame(width: box.size.width * (grown ? share : 0))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .sticker(leader ? Theme.gold : Theme.surface2, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 3)
    }
}

// MARK: Confetti

/// A burst of sticker-colored confetti that falls once and then stops drawing.
struct ConfettiBurst: View {
    private struct Piece {
        let x: Double
        let speed: Double
        let drift: Double
        let spin: Double
        let size: Double
        let color: Color
        let delay: Double
    }

    private let pieces: [Piece]
    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(colors: [Color], count: Int = 90) {
        pieces = (0..<count).map { _ in
            Piece(
                x: Double.random(in: 0...1),
                speed: Double.random(in: 0.25...0.55),
                drift: Double.random(in: -0.12...0.12),
                spin: Double.random(in: -6...6),
                size: Double.random(in: 7...13),
                color: colors.randomElement() ?? Theme.gold,
                delay: Double.random(in: 0...0.8)
            )
        }
    }

    /// Reduce Motion gets a few pieces falling straight down, without the spin and drift.
    private var shownPieces: [Piece] {
        reduceMotion ? Array(pieces.prefix(20)) : pieces
    }

    var body: some View {
        let calm = reduceMotion
        let falling = shownPieces
        TimelineView(.animation(paused: !PartyFX.slow)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(start)
            Canvas { context, size in
                for piece in falling {
                    let t = elapsed - piece.delay
                    guard t > 0 else { continue }
                    let y = -0.05 + t * piece.speed
                    guard y < 1.1 else { continue }
                    let x = calm ? piece.x : piece.x + sin(t * 2 + piece.spin) * piece.drift
                    var copy = context
                    copy.translateBy(x: x * size.width, y: y * size.height)
                    copy.rotate(by: .radians(calm ? 0 : t * piece.spin))
                    let rect = CGRect(x: -piece.size / 2, y: -piece.size / 4, width: piece.size, height: piece.size / 2)
                    copy.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(piece.color))
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            start = Date()
        }
    }
}

// MARK: Backdrop

/// Slow shapes in the game's colors behind every party screen. After Dark gets a night sky.
struct PartyBackdrop: View {
    let game: PartyGame

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !PartyFX.slow)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                if game == .night {
                    drawSky(context, size, t)
                } else {
                    drawBlobs(context, size, t)
                }
            }
        }
        .background {
            LinearGradient(
                colors: [game == .night ? Color(hex: "#0B0620") : game.accent.opacity(0.35), .clear],
                startPoint: .top,
                endPoint: .center
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func drawBlobs(_ context: GraphicsContext, _ size: CGSize, _ t: Double) {
        let colors = [game.accent, game.accent2, game.accent]
        for index in 0..<3 {
            let phase = Double(index) * 2.1
            let x = size.width * (0.2 + 0.6 * (0.5 + 0.5 * sin(t * 0.11 + phase)))
            let y = size.height * (0.15 + 0.7 * (0.5 + 0.5 * cos(t * 0.08 + phase * 1.3)))
            let radius = size.width * (0.35 + 0.08 * sin(t * 0.2 + phase))
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: .color(colors[index].opacity(0.16)))
        }
    }

    private func drawSky(_ context: GraphicsContext, _ size: CGSize, _ t: Double) {
        // The same stars every time: a fixed pattern from the star's number.
        for index in 0..<70 {
            let seed = Double(index)
            let x = (sin(seed * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1)
            let y = (sin(seed * 78.233) * 12345.678).truncatingRemainder(dividingBy: 1)
            let twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * (0.8 + seed.truncatingRemainder(dividingBy: 5) * 0.3) + seed))
            let dot = 1.2 + seed.truncatingRemainder(dividingBy: 3) * 0.7
            let rect = CGRect(x: abs(x) * size.width, y: abs(y) * size.height * 0.75, width: dot, height: dot)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.75 * twinkle)))
        }
        let moon = CGRect(x: size.width * 0.72, y: size.height * 0.06, width: 70, height: 70)
        context.fill(Path(ellipseIn: moon.insetBy(dx: -30, dy: -30)), with: .color(Theme.gold.opacity(0.06)))
        context.fill(Path(ellipseIn: moon), with: .color(Theme.gold.opacity(0.22)))
        context.fill(Path(ellipseIn: moon.offsetBy(dx: 16, dy: -10)), with: .color(Color(hex: "#0B0620").opacity(0.9)))
    }
}
