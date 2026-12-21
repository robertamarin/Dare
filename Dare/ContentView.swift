import SwiftUI

/// The root of the app: home, a game in progress, or the game-over screen.
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var phase
    /// The opening moment is taken off the screen once its confetti has fallen.
    @State private var splashGone = AppModel.isUITest

    private enum Screen: Equatable {
        case home, game, over, guess, party, faceoff
    }

    private var screen: Screen {
        if model.duoActive { return .faceoff }
        if model.party != nil { return .party }
        if model.guess != nil { return .guess }
        guard let game = model.game else { return .home }
        return game.isOver ? .over : .game
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            content
            // A brand new install: three pages on what the app is, over Home.
            if model.needsWelcome {
                WelcomeView {
                    model.finishWelcome()
                }
                .transition(.opacity)
                .zIndex(10)
            }
            if let versus = model.versus {
                VersusIntro(card: versus) {
                    model.versus = nil
                }
                .transition(.opacity)
                .zIndex(15)
            }
            if !splashGone {
                SplashView(onReveal: {
                    model.splashDone = true
                }, onDone: {
                    splashGone = true
                })
                .zIndex(20)
            }
        }
        .foregroundStyle(.white)
        .tint(.white)
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.25), value: screen)
        .animation(.easeInOut(duration: 0.3), value: model.needsWelcome)
        .animation(.easeOut(duration: 0.28), value: model.versus)
        .onChange(of: model.prefs) { _, _ in
            model.save()
        }
        // iOS 27 only gives the app a TV once it has asked, and asking needs the main screen up.
        .onAppear {
            TVScreen.register()
        }
        .onChange(of: phase) { _, now in
            if now == .active {
                TVScreen.register()
                // Back on Home after a while away: look for rooms again.
                if model.party == nil, model.homeIsWatching {
                    model.watchForRooms()
                }
            }
        }
    }

    /// A full screen iPad: each screen is laid out on a canvas and scaled up to fill it (see PadLayout).
    private var big: Bool {
        PadCanvas.isPad && sizeClass == .regular
    }

    @ViewBuilder
    private var content: some View {
        if let snap = model.snap {
            SnapRaceView(game: snap)
                .transition(.gameIn)
        } else if let four = model.four {
            FourRowView(game: four)
                .transition(.gameIn)
        } else if let showdown = model.showdown {
            ShowdownView(game: showdown)
                .transition(.gameIn)
        } else if let yesno = model.yesno {
            YesNoView(game: yesno)
                .transition(.gameIn)
        } else if let pairs = model.pairs {
            PairUpView(game: pairs)
                .transition(.gameIn)
        } else if let boxes = model.boxes {
            BoxOutView(game: boxes)
                .transition(.gameIn)
        } else if let vanish = model.vanish {
            VanishView(game: vanish)
                .transition(.gameIn)
        } else if let flip = model.flip {
            FlipSideView(game: flip)
                .transition(.gameIn)
        } else if let fuse = model.fuse {
            ShortFuseView(game: fuse)
                .transition(.gameIn)
        } else if let pits = model.pits {
            PebblePitsView(game: pits)
                .transition(.gameIn)
        } else if let faceoff = model.faceoff {
            // Face Off uses the whole screen: a player sits at each end of it.
            FaceOffView(game: faceoff)
                .transition(.gameIn)
        } else if let party = model.party {
            // The room scales itself on an iPad, so its backdrop still fills the display.
            PartyRootView(room: party)
                .frame(maxWidth: big ? nil : 700)
                .transition(.gameIn)
        } else if let guess = model.guess {
            // No Peeking fills the whole screen while a word is up, so it sets its own width.
            GuessView(game: guess)
                .transition(.gameIn)
        } else if let game = model.game {
            // On an iPad the game sits in a phone-width column instead of stretching edge to edge.
            // The dare game itself uses the whole iPad, with a side column when it is on its side.
            Group {
                if game.isOver {
                    GameOverView(game: game)
                        .frame(maxWidth: 700)
                } else {
                    GameView(game: game)
                        .frame(maxWidth: big ? nil : 700)
                }
            }
            .padCanvas()
            .transition(.gameIn)
        } else {
            // The home screen's shelves use the whole width on an iPad.
            HomeView()
                .padCanvas()
                .transition(.opacity)
        }
    }
}

extension AnyTransition {
    /// A game arriving: it settles in from a little bigger. Leaving is a plain fade.
    static var gameIn: AnyTransition {
        .asymmetric(insertion: .scale(scale: 1.07).combined(with: .opacity), removal: .opacity)
    }
}

#Preview {
    ContentView()
        .environment(AppModel())
}
