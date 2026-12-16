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
                            ctx: PartyContext(seat: PartySeat.table, isHost: false, pass: false, hostName: room.name(0), stakes: room.stakes) { _ in }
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
