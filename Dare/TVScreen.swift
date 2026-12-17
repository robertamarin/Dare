import SwiftUI
import UIKit

// A TV or monitor hooked up to the phone, by AirPlay or a cable. While a party room is open
// it shows the shared screen big (the board, the votes, the scores) and everyone plays on
// their own phone. Without a room it shows the logo and how to start.

enum TVScreen {
    /// True while a TV is showing the shared screen.
    static var connected = false
}

/// Lets the app give a TV its own screen instead of a copy of the phone.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        if session.role == .windowExternalDisplayNonInteractive {
            config.delegateClass = TVSceneDelegate.self
        }
        return config
    }
}

final class TVSceneDelegate: NSObject, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene, let model = AppModel.current else { return }
        let window = UIWindow(windowScene: scene)
        let screen = TVView()
            .environment(model)
            .environment(\.partyOnTV, true)
        window.rootViewController = UIHostingController(rootView: screen)
        window.isHidden = false
        self.window = window
        TVScreen.connected = true
        model.party?.refreshTV()
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        window = nil
        TVScreen.connected = false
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

struct TVView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            ScreenBackground()
            if let room = model.party {
                TVRoomView(room: room)
            } else if let game = model.game {
                TVScaled { TVDareView(game: game) }
            } else if let guess = model.guess {
                TVScaled { TVGuessView(game: guess) }
            } else {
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
    let room: PartyRoom

    private var data: Data? {
        room.mode == .pass ? room.views[PartySeat.table] : room.tableView
    }

    var body: some View {
        ZStack {
            PartyBackdrop(game: room.game)
            GeometryReader { box in
                let scale = max(1, min(box.size.height / 720, 2.2))
                Group {
                    if room.stage == .lobby || room.stage == .finding {
                        TVLobby(room: room)
                    } else if let data = data {
                        PartyGameView(
                            game: room.game,
                            data: data,
                            ctx: PartyContext(
                                seat: PartySeat.table,
                                isHost: false,
                                pass: false,
                                hostName: room.mode == .pass ? L("party.group") : room.name(0),
                                stakes: room.stakes,
                                forfeit: room.forfeit,
                                send: { _ in }
                            )
                        )
                        .allowsHitTesting(false)
                    } else {
                        TVIdle()
                    }
                }
                .frame(width: min(760, box.size.width / scale), height: box.size.height / scale)
                .scaleEffect(scale)
                .frame(width: box.size.width, height: box.size.height)
            }
        }
    }
}

/// "Put it on the TV": a card that opens a short how-to. Apps can't start screen mirroring
/// themselves, so the sheet walks people through Control Center.
struct TVButton: View {
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            HStack(spacing: 14) {
                StickerIcon(name: "Icon-tv", size: 54)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L(TVScreen.connected ? "tv.button.on" : "tv.button"))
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
        .buttonStyle(.plain)
        .accessibilityIdentifier("tv-button")
        .sheet(isPresented: $open) {
            TVGuide()
        }
    }
}

private struct TVGuide: View {
    var body: some View {
        SheetScaffold(title: L("tv.guide.title")) {
            StickerIcon(name: "Icon-tv", size: 110)
                .frame(maxWidth: .infinity)
                .partyPop()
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
        }
    }
}

/// Lays out a 1280 x 720 screen and scales it to fill whatever TV is connected.
private struct TVScaled<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { box in
            let scale = min(box.size.width / 1280, box.size.height / 720)
            content()
                .frame(width: 1280, height: 720)
                .scaleEffect(scale)
                .frame(width: box.size.width, height: box.size.height)
        }
    }
}

/// A dare game on the big screen: whose turn, the card, and how close everyone is to losing.
private struct TVDareView: View {
    @Environment(AppModel.self) private var model
    let game: GameEngine

    private var card: Card { game.current.card }

    private var deck: DeckInfo? {
        model.content.info(game.current.deckID) ?? model.content.info(game.deckIDs.first ?? "")
    }

    private var deckTitle: String {
        guard let deck = deck else { return "" }
        return model.content.deck(deck.id)?.title ?? ""
    }

    private var isEveryoneCard: Bool {
        game.mode == .strikes && (card.kind == .vote || card.kind == .bomb || game.isGroupRule)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 48) {
            VStack(alignment: .leading, spacing: 18) {
                if game.isOver {
                    Text(game.losers.count > 1
                         ? L("tv.loses", ["names": game.loserNames])
                         : L("tv.loses.one", ["name": game.loserNames]))
                        .font(Theme.rounded(56, .black))
                        .hardShadow(4)
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                        .partyPop()
                    StickerIcon(name: "Icon-skull", size: 200)
                        .partyPop(delay: 0.2)
                        .frame(maxWidth: .infinity)
                } else {
                    Text(isEveryoneCard ? L("game.everyone") : game.currentPlayer.name)
                        .font(Theme.rounded(54, .black))
                        .hardShadow(4)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    CardView(card: card, segments: game.segments, deck: deck, deckTitle: deckTitle)
                        .id(game.turnCount)
                        .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .opacity))
                }
            }
            .frame(width: 700)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: game.turnCount)
            standings
                .frame(width: 400)
        }
        .padding(48)
    }

    private var standings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("tv.standings"))
                .font(Theme.rounded(22, .black))
                .foregroundStyle(Theme.gold)
            ForEach(Array(game.players.enumerated()), id: \.offset) { index, player in
                HStack(spacing: 12) {
                    Text(player.name)
                        .font(Theme.rounded(24, .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Spacer(minLength: 8)
                    marks(player)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .sticker(index == game.turn && !game.isOver ? Theme.surface2 : Theme.surface, radius: 16, depth: 3, line: index == game.turn && !game.isOver ? 3 : 2)
            }
        }
    }

    @ViewBuilder
    private func marks(_ player: PlayerState) -> some View {
        switch game.mode {
        case .strikes:
            let limit = game.settings.strikeLimit
            HStack(spacing: 3) {
                ForEach(0..<limit, id: \.self) { index in
                    StrikeMark(filled: index < player.strikes, size: limit > 10 ? 12 : 16)
                }
            }
        case .fingers:
            Text(String(player.fingers))
                .font(Theme.rounded(26, .black))
                .foregroundStyle(player.fingers <= 1 ? Theme.danger : Theme.gold)
        case .chat, .guess:
            EmptyView()
        }
    }
}

/// 4Head on the big screen. Never the word: the guesser is facing the TV.
private struct TVGuessView: View {
    let game: GuessGame

    private var upNext: String {
        if game.phase == .summary, let next = game.nextPlayer {
            return next.name
        }
        return game.currentPlayer.name
    }

    var body: some View {
        HStack(alignment: .center, spacing: 48) {
            VStack(spacing: 22) {
                StickerIcon(name: "Icon-" + game.deck.id, size: 170)
                    .partyPop()
                Text(game.title)
                    .font(Theme.rounded(28, .black))
                    .foregroundStyle(Theme.gold)
                switch game.phase {
                case .playing:
                    Text(L("tv.guess.up", ["name": game.currentPlayer.name]))
                        .font(Theme.rounded(54, .black))
                        .hardShadow(4)
                        .multilineTextAlignment(.center)
                    Text(L("tv.guess.noPeek"))
                        .font(Theme.rounded(26, .heavy))
                        .multilineTextAlignment(.center)
                        .opacity(0.9)
                    Text(L("tv.guess.got", ["n": String(game.turnScore)]))
                        .font(Theme.rounded(40, .black))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .stickerCapsule(Theme.gold, depth: 4, line: 3)
                        .contentTransition(.numericText())
                        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: game.turnScore)
                case .over:
                    Text(L("tv.guess.final"))
                        .font(Theme.rounded(54, .black))
                        .hardShadow(4)
                case .ready, .summary:
                    Text(L("tv.guess.ready", ["name": upNext]))
                        .font(Theme.rounded(50, .black))
                        .hardShadow(4)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(width: 680)
            VStack(alignment: .leading, spacing: 12) {
                Text(L("tv.guess.lap", ["n": String(game.lap)]))
                    .font(Theme.rounded(22, .black))
                    .foregroundStyle(Theme.gold)
                ForEach(game.ranking, id: \.id) { player in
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
                    .sticker(player.id == game.currentPlayer.id && !game.isOver ? Theme.surface2 : Theme.surface, radius: 16, depth: 3, line: 2)
                }
            }
            .frame(width: 420)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: game.ranking.map(\.id))
        }
        .padding(48)
    }
}

private struct TVLobby: View {
    let room: PartyRoom

    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            StickerIcon(name: room.game.icon, size: 130)
                .partyPop()
            Text(room.game.title)
                .font(Theme.rounded(44, .black))
                .hardShadow(4)
            Text(L("tv.join", ["name": room.name(0)]))
                .font(Theme.rounded(20, .heavy))
                .multilineTextAlignment(.center)
                .opacity(0.9)
            if let code = room.roomName.components(separatedBy: " #").last, room.roomName.contains(" #") {
                Text(L("party.code", ["code": code]))
                    .font(Theme.rounded(26, .black))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .stickerCapsule(Theme.gold, depth: 4, line: 3)
            }
            FlowLayout(spacing: 10) {
                ForEach(room.players) { player in
                    Text(player.name)
                        .font(Theme.rounded(20, .heavy))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .stickerCapsule(Theme.paper)
                        .partyPop()
                }
            }
            .padding(.top, 8)
            Spacer(minLength: 0)
        }
        .padding(30)
    }
}
