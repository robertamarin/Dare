import SwiftUI
import UIKit
import os

// A TV or monitor hooked up to the phone, by AirPlay or a cable. While a party room is open
// it shows the shared screen big (the board, the votes, the scores) and everyone plays on
// their own phone. Without a room it shows the logo and how to start.
//
// There are two ways the phone hands a TV to the app, and the app uses both:
//   Before iOS 27 the phone offers the TV by itself and AppDelegate below answers.
//   From iOS 27 the app has to ask first (TVScreen.register), or the TV only gets a copy of the phone.

enum TVScreen {
    /// The app's window on each TV that is showing the shared screen.
    private static var windows: [ObjectIdentifier: UIWindow] = [:]
    /// True while a TV is showing the shared screen.
    static var connected: Bool { !windows.isEmpty }
    /// What happened when the app asked for the TV, for the line at the bottom of the guide.
    private(set) static var asked = Asked.notYet
    /// Keeps the request alive. Dropping it would give the TV back.
    private static var registration: AnyObject?
    static let log = Logger(subsystem: "dare.tv", category: "tv")

    enum Asked: String {
        /// The app has not tried yet.
        case notYet
        /// An older iPhone: it hands the TV over without being asked.
        case notNeeded
        case yes
        /// The phone has the new way but would not take the request.
        case failed
    }

    /// Watches for a TV from the moment the app starts. However the phone hands the TV over
    /// (by itself, or because the app asked), the TV shows up here as a new scene.
    @MainActor
    static func watch() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIScene.willConnectNotification, object: nil, queue: .main) { note in
            MainActor.assumeIsolated {
                sceneCame(note.object as? UIScene)
            }
        }
        center.addObserver(forName: UIScene.didDisconnectNotification, object: nil, queue: .main) { note in
            MainActor.assumeIsolated {
                if let scene = note.object as? UIScene {
                    hide(scene)
                }
            }
        }
        if AppModel.isUITest {
            // The simulator check reads this line to see what the phone gave the app.
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                MainActor.assumeIsolated {
                    report()
                }
            }
            if ProcessInfo.processInfo.arguments.contains("-tv-request") {
                // The simulator check only: does asking for a TV scene outright get one?
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    MainActor.assumeIsolated {
                        requestOutright()
                    }
                }
            }
        }
    }

    @MainActor
    private static func requestOutright() {
        guard !connected else {
            log.notice("TV: no need to request outright, the big screen is up")
            return
        }
        log.notice("TV: requesting a TV scene outright")
        let request = UISceneSessionActivationRequest(role: .windowExternalDisplayNonInteractive)
        UIApplication.shared.activateSceneSession(for: request) { error in
            let why = error.localizedDescription
            log.error("TV: the outright request failed, \(why, privacy: .public)")
        }
    }

    @MainActor
    private static func sceneCame(_ scene: UIScene?) {
        guard let scene else { return }
        let role = scene.session.role.rawValue
        let owner = scene.delegate.map { String(describing: type(of: $0)) } ?? "nobody"
        log.notice("TV: a screen connected, role \(role, privacy: .public), run by \(owner, privacy: .public)")
        if scene.session.role == .windowExternalDisplayNonInteractive, let tv = scene as? UIWindowScene {
            show(on: tv)
        }
    }

    /// Puts the big screen on a TV. Safe to call twice for the same TV.
    @MainActor
    static func show(on scene: UIWindowScene) {
        let key = ObjectIdentifier(scene)
        guard windows[key] == nil else { return }
        guard let model = AppModel.current else {
            log.error("TV: a TV connected but the app was not ready for it")
            return
        }
        let window = UIWindow(windowScene: scene)
        let screen = TVView()
            .environment(model)
            .environment(\.partyOnTV, true)
        window.rootViewController = UIHostingController(rootView: screen)
        window.isHidden = false
        windows[key] = window
        model.tvOn = true
        model.party?.refreshTV()
        let wide = Int(scene.screen.bounds.width)
        let tall = Int(scene.screen.bounds.height)
        log.notice("TV: the big screen is up, \(wide, privacy: .public) x \(tall, privacy: .public)")
    }

    @MainActor
    static func hide(_ scene: UIScene) {
        guard windows.removeValue(forKey: ObjectIdentifier(scene)) != nil else { return }
        AppModel.current?.tvOn = connected
        log.notice("TV: the big screen is gone")
    }

    /// One line on what the phone has given the app, for the simulator check.
    @MainActor
    private static func report() {
        let open = UIApplication.shared.openSessions.map { $0.role.rawValue }.joined(separator: ", ")
        let live = UIApplication.shared.connectedScenes.map { $0.session.role.rawValue }.joined(separator: ", ")
        let answer = asked.rawValue
        let version = UIDevice.current.systemVersion
        let count = windows.count
        let plugged = UIScreen.screens.count
        log.notice("TV: report, iOS \(version, privacy: .public), asked \(answer, privacy: .public), sessions [\(open, privacy: .public)], scenes [\(live, privacy: .public)], big screens \(count, privacy: .public), displays \(plugged, privacy: .public)")
    }

    /// Asks the phone for the TV. iOS 27 stopped offering one by itself: the app registers a
    /// "scene accessory" on its main screen and the phone then gives it any TV that is mirrored to.
    /// The app is still built with the iOS 26 tools, which do not know these names, so they are
    /// looked up while the app runs. On an older iPhone they are not there and nothing happens.
    @MainActor
    static func register() {
        guard registration == nil, asked != .failed else { return }
        // The simulator check uses this to see what a TV gets without the request.
        if ProcessInfo.processInfo.arguments.contains("-tv-old-way") { return }
        guard let accessoryType = NSClassFromString("UISceneAccessory") else {
            asked = .notNeeded
            return
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let main = scenes.first(where: { $0.session.role == .windowApplication }),
              let root = (main.keyWindow ?? main.windows.first)?.rootViewController else {
            // No main screen yet. ContentView asks again when the app becomes active.
            return
        }
        let make = NSSelectorFromString("externalNonInteractiveSceneAccessoryWithConfiguration:")
        let add = NSSelectorFromString("registerSceneAccessory:")
        let maker = accessoryType as AnyObject
        guard maker.responds(to: make), root.responds(to: add) else {
            asked = .failed
            log.error("TV: this iOS has scene accessories but not under the names the app knows")
            return
        }
        let config = UISceneConfiguration(name: nil, sessionRole: .windowExternalDisplayNonInteractive)
        config.delegateClass = TVSceneDelegate.self
        let made: Unmanaged<AnyObject>? = maker.perform(make, with: config)
        guard let accessory = made?.takeUnretainedValue() else {
            asked = .failed
            log.error("TV: the phone did not make a scene accessory")
            return
        }
        let kept: Unmanaged<AnyObject>? = root.perform(add, with: accessory)
        registration = kept?.takeUnretainedValue()
        asked = registration == nil ? .failed : .yes
        let answer = asked.rawValue
        log.notice("TV: asked the phone for the TV, answer \(answer, privacy: .public)")
    }
}

/// Lets the app give a TV its own screen instead of a copy of the phone.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        TVScreen.watch()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let role = session.role.rawValue
        TVScreen.log.notice("TV: the phone offers a screen, role \(role, privacy: .public)")
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        if session.role == .windowExternalDisplayNonInteractive {
            config.delegateClass = TVSceneDelegate.self
        }
        return config
    }
}

/// The TV's own scene. TVScreen keeps the window, so a TV that arrives some other way works too.
final class TVSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let tv = scene as? UIWindowScene {
            TVScreen.show(on: tv)
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        TVScreen.hide(scene)
    }
}

private struct PartyOnTVKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True on the TV screen, which stays quiet so sounds only come from the phone.
    var partyOnTV: Bool {
        get { self[PartyOnTVKey.self] }
        set { self[PartyOnTVKey.self] = newValue }
    }
}

/// The big screen on a TV. It draws the same frame an iPad or a spare phone gets over Wi-Fi
/// (ScreenLink.swift), so the two always look the same.
struct TVView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScreenFrameView(frame: ScreenFrame.current(model: model))
    }
}

// MARK: What the big screen shows

/// Everything the big screen shows at one moment, as plain values. A TV draws it straight
/// from the game on this phone; a screen over Wi-Fi gets it sent as JSON.
enum ScreenFrame: Codable, Equatable {
    /// No game yet: the logo and how to start.
    case idle
    case dare(DareScreen)
    case guess(GuessScreen)
    case room(RoomScreen)

    /// What this phone's big screen shows right now. A party room comes first, then a dare game, then 4Head.
    static func current(model: AppModel) -> ScreenFrame {
        if let room = model.party {
            return .room(RoomScreen(room: room))
        } else if let game = model.game {
            return .dare(DareScreen(game: game, content: model.content))
        } else if let guess = model.guess {
            return .guess(GuessScreen(game: guess))
        }
        return .idle
    }
}

/// A dare game on the big screen: whose turn, the card, and how close everyone is to losing.
struct DareScreen: Codable, Equatable {
    struct Seat: Codable, Equatable {
        var name: String
        var strikes: Int
        var fingers: Int
    }

    /// A piece of the card text. Names are drawn in the deck's color.
    struct Piece: Codable, Equatable {
        var text: String
        var isName: Bool
    }

    var mode: GameMode
    /// The player whose turn it is.
    var player: String
    /// Votes, Time Bombs and group rules are for the whole table.
    var everyone: Bool
    var card: Card
    var pieces: [Piece]
    var deck: DeckInfo?
    var deckTitle: String
    var turnCount: Int
    var turn: Int
    var strikeLimit: Int
    var seats: [Seat]
    var isOver: Bool
    var loserCount: Int
    var loserNames: String
    /// The Host's Challenge: double or nothing on this card.
    var challenge: Bool
    /// Everyone is close to losing.
    var suddenDeath: Bool

    init(game: GameEngine, content: ContentStore) {
        let deck = content.info(game.current.deckID) ?? content.info(game.deckIDs.first ?? "")
        self.mode = game.mode
        self.player = game.currentPlayer.name
        self.everyone = game.isEveryoneCard
        self.card = game.current.card
        self.pieces = game.segments.map { Piece(text: $0.text, isName: $0.isName) }
        self.deck = deck
        if let deck = deck {
            self.deckTitle = content.deck(deck.id)?.title ?? ""
        } else {
            self.deckTitle = ""
        }
        self.turnCount = game.turnCount
        self.turn = game.turn
        self.strikeLimit = game.settings.strikeLimit
        self.seats = game.players.map { Seat(name: $0.name, strikes: $0.strikes, fingers: $0.fingers) }
        self.isOver = game.isOver
        self.loserCount = game.losers.count
        self.loserNames = game.loserNames
        self.challenge = game.isChallenge
        self.suddenDeath = game.isSuddenDeath
    }

    /// The card text the way CardView takes it.
    var segments: [TextSegment] {
        pieces.enumerated().map { TextSegment(id: $0.offset, text: $0.element.text, isName: $0.element.isName) }
    }
}

/// 4Head on the big screen. Never the word: the guesser is facing the screen.
struct GuessScreen: Codable, Equatable {
    enum Phase: String, Codable {
        case ready, playing, summary, over
    }

    struct Row: Codable, Equatable {
        var id: Int
        var name: String
        var score: Int
    }

    var deckID: String
    var title: String
    var phase: Phase
    /// The player with the phone on their forehead.
    var player: String
    var playerID: Int
    /// Who gets the phone next, or the current player while it is being handed over.
    var upNext: String
    var turnScore: Int
    var lap: Int
    var ranking: [Row]
    var isOver: Bool

    init(game: GuessGame) {
        self.deckID = game.deck.id
        self.title = game.title
        switch game.phase {
        case .ready: self.phase = .ready
        case .playing: self.phase = .playing
        case .summary: self.phase = .summary
        case .over: self.phase = .over
        }
        self.player = game.currentPlayer.name
        self.playerID = game.currentPlayer.id
        if game.phase == .summary, let next = game.nextPlayer {
            self.upNext = next.name
        } else {
            self.upNext = game.currentPlayer.name
        }
        self.turnScore = game.turnScore
        self.lap = game.lap
        self.ranking = game.ranking.map { Row(id: $0.id, name: $0.name, score: $0.score) }
        self.isOver = game.isOver
    }
}

/// A party room on the big screen: the lobby, or the shared table view of the game.
struct RoomScreen: Codable, Equatable {
    var game: PartyGame
    /// Still in the lobby (or a guest still looking for a room).
    var lobby: Bool
    /// The shared table view of the game, encoded the way the rules made it. Nil in the lobby.
    var table: Data?
    /// The name the game screens use for whoever runs the game.
    var hostName: String
    /// The room's owner, for "pick Sam's room".
    var joinName: String
    /// The four digit room number, or empty.
    var code: String
    var players: [String]
    var stakes: String
    var forfeit: String
    /// The end of the night, while the room is watching it.
    var finale: NightFinale?
    /// How loud the room is, and how many times it has gone off.
    var hype: Int?
    var hypeBursts: Int?

    init(room: PartyRoom) {
        let lobby = room.stage == .lobby || room.stage == .finding
        self.game = room.game
        self.lobby = lobby
        if lobby {
            self.table = nil
        } else {
            self.table = room.mode == .pass ? room.views[PartySeat.table] : room.tableView
        }
        self.hostName = room.mode == .pass ? L("party.group") : room.name(0)
        self.joinName = room.name(0)
        if room.roomName.contains(" #"), let code = room.roomName.components(separatedBy: " #").last {
            self.code = code
        } else {
            self.code = ""
        }
        self.players = room.players.map { $0.name }
        self.stakes = room.stakes
        self.forfeit = room.forfeit
        self.finale = lobby ? room.finale : nil
        self.hype = room.hype
        self.hypeBursts = room.hypeBursts
    }
}

/// Draws one frame of the big screen, on a TV or on an iPad or phone acting as the screen.
struct ScreenFrameView: View {
    let frame: ScreenFrame

    var body: some View {
        ZStack {
            ScreenBackground()
            switch frame {
            case .room(let room):
                TVRoomView(room: room)
            case .dare(let dare):
                TVScaled { portrait in
                    TVDareView(screen: dare, portrait: portrait)
                }
            case .guess(let guess):
                TVScaled { portrait in
                    TVGuessView(screen: guess, portrait: portrait)
                }
            case .idle:
                TVIdle()
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }
}

private struct TVIdle: View {
    var body: some View {
        VStack(spacing: 24) {
            Image("DareDaddy")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 520)
            Text(L("tv.idle"))
                .font(Theme.rounded(34, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
        }
        .padding(60)
    }
}

private struct TVRoomView: View {
    let room: RoomScreen

    var body: some View {
        ZStack {
            PartyBackdrop(game: room.game)
            GeometryReader { box in
                let scale = max(1, min(box.size.height / 720, 2.2))
                Group {
                    if let finale = room.finale {
                        NightFinaleView(finale: finale)
                    } else if room.lobby {
                        TVLobby(room: room)
                    } else if let data = room.table {
                        PartyGameView(
                            game: room.game,
                            data: data,
                            ctx: PartyContext(
                                seat: PartySeat.table,
                                isHost: false,
                                pass: false,
                                hostName: room.hostName,
                                stakes: room.stakes,
                                forfeit: room.forfeit,
                                send: { _ in }
                            )
                        )
                        .allowsHitTesting(false)
                        .overlay {
                            PartyIntro(game: room.game, onScreen: true)
                        }
                    } else {
                        TVIdle()
                    }
                }
                .overlay {
                    HypeLayer(level: room.hype ?? 0, bursts: room.hypeBursts ?? 0, quiet: true)
                }
                .frame(width: min(760, box.size.width / scale), height: box.size.height / scale)
                .scaleEffect(scale)
                .frame(width: box.size.width, height: box.size.height)
            }
        }
    }
}

/// "Put it on a big screen": a card that opens a short how-to. An iPad or a spare phone can be
/// the screen over Wi-Fi (ScreenLink.swift). Apps can't start screen mirroring themselves,
/// so for a TV the sheet walks people through Control Center.
struct TVButton: View {
    @Environment(AppModel.self) private var model
    @State private var open = false
    /// The small pill in the home screen's Tonight card: the big screen is Off, On, or how many
    /// screens are watching. Stop lives in the guide it opens.
    var compact = false

    var body: some View {
        VStack(spacing: 8) {
            Button {
                open = true
            } label: {
                label
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tv-button")
            if !compact, let caster = model.caster {
                ScreenCastBar(caster: caster) {
                    model.tap()
                    model.stopScreens()
                }
            }
        }
        .sheet(isPresented: $open) {
            TVGuide()
                .environment(model)
        }
    }

    @ViewBuilder
    private var label: some View {
        if compact {
            HomePill(icon: "Icon-tv", title: L("home.pill.screen"), value: status)
        } else {
            HStack(spacing: 14) {
                StickerIcon(name: "Icon-tv", size: 54)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L(model.tvOn ? "tv.button.on" : "tv.button"))
                        .font(Theme.rounded(18, .black))
                    Text(L("tv.button.detail"))
                        .font(Theme.rounded(13, .bold))
                        .opacity(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sticker(Theme.surface2, radius: 20, depth: 4, line: 2.5)
        }
    }

    /// Off, On, or how many screens are showing this phone's game.
    private var status: String {
        if let caster = model.caster {
            if caster.screens == 1 { return L("home.pill.screens.one") }
            if caster.screens > 1 { return L("home.pill.screens", ["n": String(caster.screens)]) }
            return L("home.pill.on")
        }
        return L(model.tvOn ? "home.pill.on" : "home.pill.off")
    }
}

private struct TVGuide: View {
    @Environment(AppModel.self) private var model
    @State private var beScreen = false
    /// An iPad is usually the screen, so it offers that first.
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        SheetScaffold(title: L("tv.guide.title")) {
            StickerIcon(name: "Icon-tv", size: 110)
                .frame(maxWidth: .infinity)
                .partyPop()
            if isPad && model.caster == nil {
                beScreenCard
            }
            // An iPad or a spare phone on the same Wi-Fi.
            Text(L("tv.guide.device.title"))
                .font(Theme.rounded(20, .black))
                .hardShadow(2)
                .padding(.top, 4)
            Text(L("tv.guide.device.detail"))
                .font(Theme.rounded(16, .bold))
                .fixedSize(horizontal: false, vertical: true)
            if let caster = model.caster {
                ScreenCastBar(caster: caster) {
                    model.tap()
                    model.stopScreens()
                }
            } else {
                Button {
                    model.tap()
                    model.startScreens()
                } label: {
                    Label(L("tv.guide.device.go"), glyph: "antenna")
                }
                .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.gold), foreground: Theme.ink))
                .accessibilityIdentifier("screen-connect")
                .padding(.top, 2)
            }
            if !isPad && model.caster == nil {
                beScreenCard
                    .padding(.top, 10)
            }
            // A TV, by AirPlay.
            Text(L("tv.guide.tv.title"))
                .font(Theme.rounded(20, .black))
                .hardShadow(2)
                .padding(.top, 14)
            ForEach(1...4, id: \.self) { step in
                HStack(alignment: .top, spacing: 12) {
                    Text(String(step))
                        .font(Theme.rounded(18, .black))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 34, height: 34)
                        .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(Theme.gold), depth: 3, line: 2.5))
                    Text(L("tv.guide.\(step)"))
                        .font(Theme.rounded(17, .bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 5)
                }
                .padding(.vertical, 4)
            }
            Text(L("tv.guide.note"))
                .font(Theme.rounded(14, .semibold))
                .opacity(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            // Small print for when a TV only shows a copy of the phone: what this phone did about it.
            Text(tvCheck)
                .font(Theme.rounded(12, .semibold))
                .opacity(0.5)
                .padding(.top, 2)
                .accessibilityIdentifier("tv-check")
        }
    }

    /// "TV check: iOS 27.2, asked for the TV, TV is on."
    private var tvCheck: String {
        let asked: String
        switch TVScreen.asked {
        case .notYet: asked = L("tv.check.notYet")
        case .notNeeded: asked = L("tv.check.notNeeded")
        case .yes: asked = L("tv.check.yes")
        case .failed: asked = L("tv.check.failed")
        }
        return L("tv.check", [
            "ios": UIDevice.current.systemVersion,
            "asked": asked,
            "tv": L(model.tvOn ? "tv.check.on" : "tv.check.off")
        ])
    }

    /// This device shows the game instead: the other phone runs it.
    private var beScreenCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L(isPad ? "tv.guide.here.title.pad" : "tv.guide.here.title"))
                .font(Theme.rounded(20, .black))
                .hardShadow(2)
            Text(L("tv.guide.here.detail"))
                .font(Theme.rounded(16, .bold))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.tap()
                beScreen = true
            } label: {
                Label(L("screen.entry"), glyph: "antenna")
            }
            .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.gold), foreground: Theme.ink))
            .accessibilityIdentifier("guide-be-screen")
            .padding(.top, 2)
        }
        .padding(.bottom, 8)
        .fullScreenCover(isPresented: $beScreen) {
            ScreenModeView()
                .environment(model)
                .environment(\.padCanvas, nil)
        }
    }
}

/// Lays out a 1280 x 720 screen and scales it to fill whatever TV is connected. A screen that
/// stands upright (an iPad in portrait, a phone) gets an 800 x 1280 layout instead, so it fills
/// the glass rather than sitting in a thin strip.
private struct TVScaled<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content

    var body: some View {
        GeometryReader { box in
            let portrait = box.size.height > box.size.width
            let width: CGFloat = portrait ? 800 : 1280
            let height: CGFloat = portrait ? 1280 : 720
            let scale = min(box.size.width / width, box.size.height / height)
            content(portrait)
                .frame(width: width, height: height)
                .scaleEffect(scale)
                .frame(width: box.size.width, height: box.size.height)
        }
    }
}

/// A dare game on the big screen: whose turn, the card, and how close everyone is to losing.
private struct TVDareView: View {
    let screen: DareScreen
    /// An upright screen: the card on top, the standings under it.
    var portrait = false

    var body: some View {
        Group {
            if portrait {
                VStack(spacing: 36) {
                    main
                        .frame(width: 704)
                        .frame(maxHeight: .infinity)
                    standings
                        .frame(width: 704)
                }
            } else {
                HStack(alignment: .center, spacing: 48) {
                    main
                        .frame(width: 700)
                    standings
                        .frame(width: 400)
                }
            }
        }
        .padding(48)
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 18) {
            if screen.isOver {
                Text(screen.loserCount > 1
                     ? L("tv.loses", ["names": screen.loserNames])
                     : L("tv.loses.one", ["name": screen.loserNames]))
                    .font(Theme.rounded(56, .black))
                    .hardShadow(4)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .partyPop()
                StickerIcon(name: "Icon-skull", size: 200)
                    .partyPop(delay: 0.2)
                    .frame(maxWidth: .infinity)
            } else {
                Text(screen.everyone ? L("game.everyone") : screen.player)
                    .font(Theme.rounded(54, .black))
                    .hardShadow(4)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if screen.challenge || screen.suddenDeath {
                    Text(L(screen.challenge ? "game.challenge" : "game.sudden").uppercased())
                        .font(Theme.rounded(24, .black))
                        .tracking(1.5)
                        .foregroundStyle(screen.challenge ? Theme.ink : .white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(screen.challenge ? Theme.gold : Theme.danger))
                }
                CardView(card: screen.card, segments: screen.segments, deck: screen.deck, deckTitle: screen.deckTitle, challenge: screen.challenge)
                    .id(screen.turnCount)
                    .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: screen.turnCount)
    }

    /// Two columns on an upright screen with a big table, so twelve names still fit.
    private var twoColumns: Bool {
        portrait && screen.seats.count > 5
    }

    private var standings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("tv.standings"))
                .font(Theme.rounded(22, .black))
                .foregroundStyle(Theme.gold)
            if twoColumns {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    rows
                }
            } else {
                rows
            }
        }
    }

    private var rows: some View {
        ForEach(Array(screen.seats.enumerated()), id: \.offset) { index, seat in
            HStack(spacing: 12) {
                Text(seat.name)
                    .font(Theme.rounded(24, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                marks(seat)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .sticker(index == screen.turn && !screen.isOver ? Theme.surface2 : Theme.surface, radius: 16, depth: 3, line: index == screen.turn && !screen.isOver ? 3 : 2)
        }
    }

    @ViewBuilder
    private func marks(_ seat: DareScreen.Seat) -> some View {
        switch screen.mode {
        case .strikes:
            let limit = screen.strikeLimit
            HStack(spacing: 3) {
                ForEach(0..<limit, id: \.self) { index in
                    StrikeMark(filled: index < seat.strikes, size: limit > 10 || twoColumns ? 12 : 16)
                }
            }
        case .fingers:
            Text(String(seat.fingers))
                .font(Theme.rounded(26, .black))
                .foregroundStyle(seat.fingers <= 1 ? Theme.danger : Theme.gold)
        case .chat, .guess:
            EmptyView()
        }
    }
}

/// 4Head on the big screen. Never the word: the guesser is facing the TV.
private struct TVGuessView: View {
    let screen: GuessScreen
    /// An upright screen: the turn on top, the scores under it.
    var portrait = false

    var body: some View {
        Group {
            if portrait {
                VStack(spacing: 40) {
                    main
                        .frame(width: 704)
                        .frame(maxHeight: .infinity)
                    scores
                        .frame(width: 704)
                }
            } else {
                HStack(alignment: .center, spacing: 48) {
                    main
                        .frame(width: 680)
                    scores
                        .frame(width: 420)
                }
            }
        }
        .padding(48)
    }

    private var main: some View {
        VStack(spacing: 22) {
            StickerIcon(name: "Icon-" + screen.deckID, size: 170)
                .partyPop()
            Text(screen.title)
                .font(Theme.rounded(28, .black))
                .foregroundStyle(Theme.gold)
            switch screen.phase {
            case .playing:
                Text(L("tv.guess.up", ["name": screen.player]))
                    .font(Theme.rounded(54, .black))
                    .hardShadow(4)
                    .multilineTextAlignment(.center)
                Text(L("tv.guess.noPeek"))
                    .font(Theme.rounded(26, .heavy))
                    .multilineTextAlignment(.center)
                    .opacity(0.9)
                Text(L("tv.guess.got", ["n": String(screen.turnScore)]))
                    .font(Theme.rounded(40, .black))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 12)
                    .stickerCapsule(Theme.gold, depth: 4, line: 3)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: screen.turnScore)
            case .over:
                Text(L("tv.guess.final"))
                    .font(Theme.rounded(54, .black))
                    .hardShadow(4)
            case .ready, .summary:
                Text(L("tv.guess.ready", ["name": screen.upNext]))
                    .font(Theme.rounded(50, .black))
                    .hardShadow(4)
                    .multilineTextAlignment(.center)
            }
        }
    }

    /// Two columns on an upright screen with a big group.
    private var twoColumns: Bool {
        portrait && screen.ranking.count > 5
    }

    private var scores: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("tv.guess.lap", ["n": String(screen.lap)]))
                .font(Theme.rounded(22, .black))
                .foregroundStyle(Theme.gold)
            if twoColumns {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    rows
                }
            } else {
                rows
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: screen.ranking.map(\.id))
    }

    private var rows: some View {
        ForEach(screen.ranking, id: \.id) { player in
            HStack {
                Text(player.name)
                    .font(Theme.rounded(26, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                Text(String(player.score))
                    .font(Theme.rounded(30, .black))
                    .foregroundStyle(Theme.gold)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .sticker(player.id == screen.playerID && !screen.isOver ? Theme.surface2 : Theme.surface, radius: 16, depth: 3, line: 2)
        }
    }
}

private struct TVLobby: View {
    let room: RoomScreen

    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            StickerIcon(name: room.game.icon, size: 130)
                .partyPop()
            Text(room.game.title)
                .font(Theme.rounded(44, .black))
                .hardShadow(4)
            Text(L("tv.join", ["name": room.joinName]))
                .font(Theme.rounded(20, .heavy))
                .multilineTextAlignment(.center)
                .opacity(0.9)
            if !room.code.isEmpty {
                Text(L("party.code", ["code": room.code]))
                    .font(Theme.rounded(26, .black))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .stickerCapsule(Theme.gold, depth: 4, line: 3)
            }
            FlowLayout(spacing: 10) {
                ForEach(Array(room.players.enumerated()), id: \.offset) { item in
                    Text(item.element)
                        .font(Theme.rounded(20, .heavy))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .stickerCapsule(Theme.paper)
                        .partyPop()
                }
            }
            .padding(.top, 8)
            // Whoever walks in without the app points a camera at the screen.
            GetAppCode(size: 120, caption: L("tv.getApp"))
                .frame(maxWidth: 420)
                .padding(.top, 10)
            Spacer(minLength: 0)
        }
        .padding(30)
    }
}
