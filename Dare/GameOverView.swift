import SwiftUI

/// Who lost, the awards, and what to do next.
struct GameOverView: View {
    @Environment(AppModel.self) private var model
    let game: GameEngine

    private var loser: PlayerState? {
        guard let index = game.loser, game.players.indices.contains(index) else { return nil }
        return game.players[index]
    }

    private var mainDeck: DeckInfo? {
        model.content.info(game.deckIDs.first ?? "")
    }

    private var loserDetail: String {
        if game.mode == .fingers { return L("over.loser.fingers") }
        return L("over.loser.strikes", ["n": String(loser?.strikes ?? 0)])
    }

    private var shareText: String {
        var parts = [L("over.shareText", ["name": loser?.name ?? ""])]
        for award in game.awards {
            parts.append(title(award) + ": " + detail(award) + ".")
        }
        return parts.joined(separator: " ")
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Text("💀")
                        .font(.system(size: 76))
                    Text(L("over.title"))
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.muted)
                    Text(L("over.loser", ["name": loser?.name ?? ""]))
                        .font(Theme.rounded(40, .black))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .padding(.top, 6)
                        .padding(.bottom, 4)
                    Text(loserDetail)
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.muted)

                    VStack(spacing: 10) {
                        ForEach(game.awards) { award in
                            awardRow(award)
                        }
                    }
                    .padding(.top, 20)
                    .padding(.bottom, 22)

                    VStack(spacing: 10) {
                        Button(L("over.again")) {
                            model.tap()
                            model.startGame()
                        }
                        .buttonStyle(BigButtonStyle.deck(mainDeck))

                        ShareLink(item: shareText) {
                            Text(L("over.share"))
                        }
                        .buttonStyle(BigButtonStyle.plain)

                        Button(L("over.home")) {
                            model.endGame()
                        }
                        .buttonStyle(BigButtonStyle.plain)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear {
            model.playSound("loserSound")
            model.warn()
        }
    }

    private func awardRow(_ award: Award) -> some View {
        HStack(spacing: 12) {
            Text(emoji(award))
                .font(.system(size: 28))
            VStack(alignment: .leading, spacing: 2) {
                Text(title(award))
                    .font(Theme.rounded(16, .heavy))
                Text(detail(award))
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func emoji(_ award: Award) -> String {
        switch award.kind {
        case .fearless: return "🦁"
        case .chicken: return "🐔"
        case .clean: return "😇"
        }
    }

    private func title(_ award: Award) -> String {
        L("award." + award.kind.rawValue)
    }

    private func detail(_ award: Award) -> String {
        L("award." + award.kind.rawValue + ".detail", ["name": award.playerName, "n": String(award.count)])
    }
}
