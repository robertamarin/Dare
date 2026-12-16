import StoreKit
import SwiftUI
import UIKit

/// A finished results picture, ready to show and share.
struct PosterItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// Who lost, the awards, and what to do next.
struct GameOverView: View {
    @Environment(AppModel.self) private var model
    let game: GameEngine

    @State private var appeared = false
    @State private var verdict: String? = nil
    @State private var forfeit: String? = nil
    @State private var poster: PosterItem? = nil
    @Environment(\.requestReview) private var requestReview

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
        // The House Deck takes after the decks it is mixed with.
        let decks = game.deckIDs.filter { $0 != ContentStore.houseID }
        let allAdult = !decks.isEmpty && decks.allSatisfy { model.content.info($0)?.adult == true }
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

                        Button(L("over.share")) {
                            model.tap()
                            if let image = PosterView.render(posterView) {
                                poster = PosterItem(image: image)
                            }
                        }
                        .buttonStyle(BigButtonStyle.plain)

                        Button(L("over.home")) {
                            // A finished game is the one good moment to ask for a rating.
                            if model.shouldAskForRating() {
                                requestReview()
                            }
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
                model.gameFinished()
            }
        }
        .sheet(item: $poster) { item in
            PosterSheet(image: item.image, text: shareText)
        }
    }

    private var posterView: PosterView {
        PosterView(
            loserLine: L("over.loser", ["name": loser?.name ?? ""]),
            detail: loserDetail,
            verdict: verdict,
            forfeit: forfeit,
            awards: game.awards.map { PosterView.AwardLine(icon: icon($0), title: title($0), detail: detail($0)) }
        )
    }

    /// Losing has consequences: the loser does the stakes the group set, or draws a forfeit.
    @ViewBuilder
    private var forfeitCard: some View {
        if model.content.lineCount(forfeitKey) > 0 || !model.stakes.isEmpty {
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
                if model.stakes.isEmpty {
                    Button(forfeit == nil ? L("over.forfeit.draw") : L("over.forfeit.again")) {
                        model.warn()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                            forfeit = model.content.line(forfeitKey, ["name": loser?.name ?? ""], not: forfeit)
                        }
                    }
                    .buttonStyle(forfeit == nil ? BigButtonStyle.danger : BigButtonStyle.plainCompact)
                }
                if let forfeit = forfeit {
                    RecordShameButton(
                        loser: loser?.name ?? "",
                        punishment: forfeit,
                        game: model.content.deck(game.deckIDs.first ?? "")?.title ?? L("shame.game.dare")
                    )
                }
            }
            .padding(16)
            .sticker(Theme.paper, radius: 24, depth: 6)
            .padding(.bottom, 6)
            .onAppear {
                // The group agreed the stakes before the game: no drawing your way out of it.
                if forfeit == nil && !model.stakes.isEmpty {
                    forfeit = model.stakes
                }
            }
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
        case .bomb: return "Icon-chaos"
        }
    }

    private func title(_ award: Award) -> String {
        L("award." + award.kind.rawValue)
    }

    private func detail(_ award: Award) -> String {
        L("award." + award.kind.rawValue + ".detail", ["name": award.playerName, "n": String(award.count)])
    }
}

/// The results as a picture made for a story or a group chat: who lost, the forfeit, the awards.
struct PosterView: View {
    struct AwardLine: Identifiable {
        let icon: String
        let title: String
        let detail: String
        var id: String { icon }
    }

    let loserLine: String
    let detail: String
    let verdict: String?
    let forfeit: String?
    let awards: [AwardLine]

    static let size = CGSize(width: 360, height: 640)

    @MainActor
    static func render(_ view: PosterView) -> UIImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        return renderer.uiImage
    }

    /// The forfeit takes the room of two awards.
    private var shownAwards: [AwardLine] {
        Array(awards.prefix(forfeit == nil ? 4 : 2))
    }

    var body: some View {
        VStack(spacing: 0) {
            Image("DareDaddy")
                .resizable()
                .scaledToFit()
                .frame(height: 54)
            Text(L("poster.tag"))
                .font(Theme.rounded(12, .heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .stickerCapsule(Theme.gold, depth: 2, line: 2)
                .rotationEffect(.degrees(-3))
                .padding(.top, 6)
            Spacer(minLength: 4)
            StickerIcon(name: "Icon-skull", size: 88)
            Text(loserLine)
                .font(Theme.rounded(40, .black))
                .hardShadow(4)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
            Text(detail)
                .font(Theme.rounded(13, .bold))
                .foregroundStyle(Theme.muted)
                .padding(.top, 2)
            if let verdict = verdict {
                Text(verdict)
                    .font(Theme.rounded(15, .bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 8)
            }
            Spacer(minLength: 8)
            if let forfeit = forfeit {
                VStack(spacing: 8) {
                    Text(L("over.forfeit.title"))
                        .font(Theme.rounded(11, .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .stickerCapsule(Theme.danger, depth: 2, line: 2)
                        .rotationEffect(.degrees(-2))
                    Text(forfeit)
                        .font(Theme.rounded(17, .heavy))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(4)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
                .padding(14)
                .sticker(Theme.paper, radius: 20, depth: 5)
                .padding(.bottom, 14)
            }
            VStack(spacing: 9) {
                ForEach(shownAwards) { award in
                    HStack(spacing: 10) {
                        StickerIcon(name: award.icon, size: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(award.title)
                                .font(Theme.rounded(14, .heavy))
                            Text(award.detail)
                                .font(Theme.rounded(11.5, .semibold))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .sticker(Theme.surface2, radius: 15, depth: 3, line: 2.5)
                }
            }
            Spacer(minLength: 10)
            Text(L("poster.footer"))
                .font(Theme.rounded(12, .heavy))
                .foregroundStyle(Theme.gold)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(width: PosterView.size.width, height: PosterView.size.height)
        .background(backdrop)
        .clipped()
    }

    /// The app's violet with its dot pattern, drawn without the full-screen parts of ScreenBackground.
    private var backdrop: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.background, Theme.backgroundDeep],
                startPoint: .top,
                endPoint: .bottom
            )
            Canvas { context, size in
                let step: CGFloat = 26
                var row = 0
                var y: CGFloat = 0
                while y < size.height {
                    var x: CGFloat = row % 2 == 0 ? 0 : step / 2
                    while x < size.width {
                        let dot = Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3))
                        context.fill(dot, with: .color(Color.white.opacity(0.07)))
                        x += step
                    }
                    y += step / 2
                    row += 1
                }
            }
        }
    }
}

/// Shows the results picture and offers to share it.
struct PosterSheet: View {
    let image: UIImage
    let text: String
    @Environment(\.dismiss) private var dismiss

    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    var body: some View {
        let picture = Image(uiImage: image)
        SheetScaffold(title: L("over.poster.title"), tall: true) {
            picture
                .resizable()
                .scaledToFit()
                .clipShape(shape)
                .overlay(shape.strokeBorder(Theme.ink, lineWidth: 3))
                .frame(maxWidth: .infinity, maxHeight: 440)
                .padding(.bottom, 6)
                .accessibilityLabel(text)
            ShareLink(item: picture, preview: SharePreview(L("poster.tag"), image: picture)) {
                Text(L("over.poster.share"))
            }
            .buttonStyle(BigButtonStyle.white)
            ShareLink(item: text) {
                Text(L("over.poster.text"))
            }
            .buttonStyle(BigButtonStyle.plain)
            Button(L("over.poster.close")) {
                dismiss()
            }
            .buttonStyle(BigButtonStyle.plain)
        }
    }
}
