import SwiftUI

/// Who lost, the awards, and what to do next.
struct GameOverView: View {
    @Environment(AppModel.self) private var model
    let game: GameEngine

    @State private var appeared = false
    @State private var verdict: String? = nil
    @State private var forfeit: String? = nil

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

    /// Adult forfeits only when every deck in the game was an adult deck.
    private var forfeitKey: String {
        let allAdult = game.deckIDs.allSatisfy { model.content.info($0)?.adult == true }
        return allAdult ? "forfeit.adult" : "forfeit.family"
    }

    private var shareText: String {
        var parts = [L("over.shareText", ["name": loser?.name ?? ""])]
        if let forfeit = forfeit {
            parts.append(L("over.forfeit.share", ["text": forfeit]))
        }
        for award in game.awards {
            parts.append(title(award) + ": " + detail(award) + ".")
        }
        return parts.joined(separator: " ")
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    StickerIcon(name: "Icon-skull", size: 150)
                        .scaleEffect(appeared ? 1 : 0.3)
                        .rotationEffect(.degrees(appeared ? 0 : -30))
                        .animation(.spring(response: 0.5, dampingFraction: 0.5), value: appeared)
                    Text(L("over.title"))
                        .font(Theme.rounded(14, .heavy))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .stickerCapsule(Theme.gold)
                        .rotationEffect(.degrees(-3))
                    Text(L("over.loser", ["name": loser?.name ?? ""]))
                        .font(Theme.rounded(46, .black))
                        .hardShadow(4)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .padding(.top, 12)
                        .padding(.bottom, 6)
                    Text(loserDetail)
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.muted)
                    if let verdict = verdict {
                        Text(verdict)
                            .font(Theme.rounded(16, .bold))
                            .multilineTextAlignment(.center)
                            .padding(.top, 8)
                    }

                    forfeitCard
                        .padding(.top, 18)

                    VStack(spacing: 10) {
                        ForEach(game.awards) { award in
                            awardRow(award)
                        }
                    }
                    .padding(.top, 16)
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
            appeared = true
            if verdict == nil {
                verdict = model.content.line("over", ["name": loser?.name ?? ""])
            }
        }
    }

    /// Losing has consequences: the loser draws a forfeit.
    @ViewBuilder
    private var forfeitCard: some View {
        if model.content.lineCount(forfeitKey) > 0 {
            VStack(spacing: 10) {
                Text(L("over.forfeit.title"))
                    .font(Theme.rounded(13, .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .stickerCapsule(Theme.danger, depth: 2, line: 2)
                    .rotationEffect(.degrees(-2))
                Text(forfeit ?? L("over.forfeit.hint", ["name": loser?.name ?? ""]))
                    .font(Theme.rounded(forfeit == nil ? 16 : 20, .heavy))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .id(forfeit ?? "")
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                Button(forfeit == nil ? L("over.forfeit.draw") : L("over.forfeit.again")) {
                    model.warn()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                        forfeit = model.content.line(forfeitKey, ["name": loser?.name ?? ""], not: forfeit)
                    }
                }
                .buttonStyle(forfeit == nil ? BigButtonStyle.danger : BigButtonStyle.plainCompact)
            }
            .padding(16)
            .sticker(Theme.paper, radius: 24, depth: 6)
            .padding(.bottom, 6)
        }
    }

    private func awardRow(_ award: Award) -> some View {
        HStack(spacing: 12) {
            StickerIcon(name: icon(award), size: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text(title(award))
                    .font(Theme.rounded(16, .heavy))
                Text(detail(award))
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .sticker(Theme.surface2, radius: 18, depth: 4)
        .padding(.bottom, 4)
    }

    private func icon(_ award: Award) -> String {
        switch award.kind {
        case .fearless: return "Icon-fearless"
        case .chicken: return "Icon-chicken"
        case .clean: return "Icon-untouchable"
        case .daredevil: return "Icon-daredevil"
        case .target: return "Icon-target"
        case .outlaw: return "Icon-outlaw"
        }
    }

    private func title(_ award: Award) -> String {
        L("award." + award.kind.rawValue)
    }

    private func detail(_ award: Award) -> String {
        L("award." + award.kind.rawValue + ".detail", ["name": award.playerName, "n": String(award.count)])
    }
}
