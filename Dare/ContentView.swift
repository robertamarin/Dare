import SwiftUI

/// The root of the app: home, a game in progress, or the game-over screen.
struct ContentView: View {
    @Environment(AppModel.self) private var model

    private enum Screen: Equatable {
        case home, game, over, guess, party
    }

    private var screen: Screen {
        if model.party != nil { return .party }
        if model.guess != nil { return .guess }
        guard let game = model.game else { return .home }
        return game.isOver ? .over : .game
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            content
        }
        .foregroundStyle(.white)
        .tint(.white)
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.25), value: screen)
        .onChange(of: model.prefs) { _, _ in
            model.save()
        }
    }

    @ViewBuilder
    private var content: some View {
        if let party = model.party {
            PartyRootView(room: party)
                .frame(maxWidth: 700)
                .transition(.opacity)
        } else if let guess = model.guess {
            // No Peeking fills the whole screen while a word is up, so it sets its own width.
            GuessView(game: guess)
                .transition(.opacity)
        } else if let game = model.game {
            // On an iPad the game sits in a phone-width column instead of stretching edge to edge.
            Group {
                if game.isOver {
                    GameOverView(game: game)
                } else {
                    GameView(game: game)
                }
            }
            .frame(maxWidth: 700)
            .transition(.opacity)
        } else {
            // The home screen's shelves use the whole width on an iPad.
            HomeView()
                .transition(.opacity)
        }
    }
}

#Preview {
    ContentView()
        .environment(AppModel())
}
