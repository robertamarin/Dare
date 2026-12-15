import SwiftUI

/// The root of the app: home, a game in progress, or the game-over screen.
struct ContentView: View {
    @Environment(AppModel.self) private var model

    private enum Screen: Equatable {
        case home, game, over
    }

    private var screen: Screen {
        guard let game = model.game else { return .home }
        return game.isOver ? .over : .game
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            // On an iPad the game sits in a phone-width column instead of stretching edge to edge.
            content
                .frame(maxWidth: 700)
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
        if let game = model.game {
            if game.isOver {
                GameOverView(game: game)
                    .transition(.opacity)
            } else {
                GameView(game: game)
                    .transition(.opacity)
            }
        } else {
            HomeView()
                .transition(.opacity)
        }
    }
}

#Preview {
    ContentView()
        .environment(AppModel())
}
