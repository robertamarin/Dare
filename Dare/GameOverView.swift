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
    /// The name is held back for a drumroll, then slammed in.
    @State private var revealed = false
    /// True while the forfeit slot machine is spinning.
    @State private var spinning = false
    @State private var shiver = false
    @Environment(\.requestReview) private var requestReview

    private var loser: PlayerState? {
        guard let index = game.loser, game.players.indices.contains(index) else { return nil }
        return game.players[index]
    }

    private var mainDeck: DeckInfo? {
        model.content.info(game.deckIDs.first ?? "")
    }

    /// Everyone who lost, tied ones together.
    private var loserName: String {
        game.loserNames
    }

    private var loserHeadline: String {
        game.losers.count > 1 ? L("over.losers", ["names": loserName]) : L("over.loser", ["name": loserName])
    }

    private var loserDetail: String {
        if game.mode == .fingers { return L("over.loser.fingers") }
        return L("over.loser.strikes", ["n": String(loser?.strikes ?? 0)])
    }

    /// Adult forfeits only when every deck in the game was an adult deck, and phone forfeits
    /// only when the group didn't switch phone cards off.
    private var forfeitKeys: [String] {
        // The House Deck takes after the decks it is mixed with.
        let decks = game.deckIDs.filter { $0 != ContentStore.houseID }
        let allAdult = !decks.isEmpty && decks.allSatisfy { model.content.info($0)?.adult == true }
        return model.forfeitKeys(adult: allAdult)
    }

    private var shareText: String {
        var parts = [L("over.shareText", ["name": loserName])]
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
                    // The skull shivers through the drumroll, then lands with the name.
                    StickerIcon(name: "Icon-skull", size: 150)
                        .scaleEffect(revealed ? 1 : (appeared ? 0.82 : 0.3))
                        .rotationEffect(.degrees(revealed ? 0 : (shiver ? -7 : 7)))
                        .animation(.spring(response: 0.45, dampingFraction: 0.45), value: revealed)
                        .animation(.spring(response: 0.5, dampingFraction: 0.6), value: appeared)
                    Text(L("over.title"))
                        .font(Theme.rounded(14, .heavy))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .stickerCapsule(Theme.gold)
                        .rotationEffect(.degrees(-3))
                    Text(revealed ? loserHeadline : L("over.drumroll"))
                        .font(Theme.rounded(revealed ? 46 : 30, .black))
                        .hardShadow(4)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .scaleEffect(revealed ? 1 : 0.96)
                        .id(revealed)
                        .transition(.asymmetric(insertion: .scale(scale: 2.4).combined(with: .opacity), removal: .opacity))
                        .padding(.top, 12)
                        .padding(.bottom, 6)
                        .accessibilityIdentifier("over-loser")
                    Text(loserDetail)
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.muted)
                    // The Host has the last word, once the name is out.
                    if revealed {
                        HostLine(text: verdict, delay: 0.45, mood: .cackle)
                            .padding(.top, 14)
                    }

                    forfeitCard
                        .padding(.top, 18)
                        .opacity(revealed ? 1 : 0)
                        .offset(y: revealed ? 0 : 30)
                        .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.35), value: revealed)

                    if revealed {
                        finalStandings
                            .padding(.top, 18)
                    }

                    VStack(spacing: 10) {
                        ForEach(game.awards) { award in
                            awardRow(award)
                        }
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 22)

                    VStack(spacing: 10) {
                        NightAwardsButton()

                        if game.canUndo {
                            Button(L("game.undo")) {
                                model.tap()
                                game.undo()
                            }
                            .buttonStyle(BigButtonStyle.plainCompact)
                            .accessibilityIdentifier("over-undo")
                        }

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
        // The room cheers as the name lands: somebody lost, so everyone else won.
        .overlay {
            if revealed {
                ConfettiBurst(colors: [Theme.gold, Theme.danger, Theme.pink, Theme.paper], count: 70)
                    .ignoresSafeArea()
            }
        }
        .onAppear {
            appeared = true
            if verdict == nil {
                verdict = model.content.line("over", ["name": loserName])
                model.gameFinished(NightResult.dare(game))
            }
            // A drumroll, then the name. Quick in the screenshot walkthrough.
            model.playSound("drumroll")
            withAnimation(.easeInOut(duration: 0.08).repeatCount(19, autoreverses: true)) {
                shiver = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + (AppModel.isUITest ? 0.1 : 1.6)) {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.55)) {
                    revealed = true
                }
                model.playSound("loserSound")
                model.warn()
            }
        }
        .sheet(item: $poster) { item in
            PosterSheet(image: item.image, text: shareText)
        }
    }

    private var posterView: PosterView {
        PosterView(
            loserLine: loserHeadline,
            detail: loserDetail,
            verdict: verdict,
            forfeit: forfeit,
            awards: game.awards.map { PosterView.AwardLine(icon: icon($0), title: title($0), detail: detail($0)) }
        )
    }

    /// Losing has consequences: the loser does the stakes the group set, or draws a forfeit.
    @ViewBuilder
    private var forfeitCard: some View {
        if model.content.lineCount(keys: forfeitKeys) > 0 || !model.stakes.isEmpty {
            VStack(spacing: 10) {
                Text(L("over.forfeit.title"))
                    .font(Theme.rounded(13, .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .stickerCapsule(Theme.danger, depth: 2, line: 2)
                    .rotationEffect(.degrees(-2))
                Text(forfeit ?? L("over.forfeit.hint", ["name": loserName]))
                    .font(Theme.rounded(forfeit == nil ? 16 : 20, .heavy))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .id(forfeit ?? "")
                    .transition(spinning
                        ? AnyTransition.asymmetric(insertion: AnyTransition.move(edge: .top).combined(with: .opacity), removal: AnyTransition.move(edge: .bottom).combined(with: .opacity))
                        : AnyTransition.scale(scale: 0.85).combined(with: .opacity))
                    .clipped()
                if model.stakes.isEmpty {
                    Button(forfeit == nil ? L("over.forfeit.draw") : L("over.forfeit.again")) {
                        spin()
                    }
                    .buttonStyle(forfeit == nil ? BigButtonStyle.danger : BigButtonStyle.plainCompact)
                    .disabled(spinning)
                }
                if let forfeit = forfeit {
                    RecordShameButton(
                        loser: loserName,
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

    /// Everyone, from the cleanest record down to whoever went out, so the whole table sees how it ended.
    private var ranked: [PlayerState] {
        game.players.sorted { first, second in
            if game.mode == .fingers {
                return first.fingers != second.fingers ? first.fingers > second.fingers : first.id < second.id
            }
            return first.strikes != second.strikes ? first.strikes < second.strikes : first.id < second.id
        }
    }

    @ViewBuilder
    private var finalStandings: some View {
        if game.mode == .strikes || game.mode == .fingers {
            let rows = ranked
            VStack(alignment: .leading, spacing: 6) {
                Text(L("over.standings").uppercased())
                    .font(Theme.rounded(12, .black))
                    .tracking(0.8)
                    .foregroundStyle(Theme.muted)
                    .padding(.leading, 4)
                ForEach(Array(rows.enumerated()), id: \.element.id) { item in
                    standingRow(item.element, first: item.offset == 0)
                        // The table fills in from the top, a beat after the forfeit card.
                        .partyPop(delay: 0.6 + 0.1 * Double(item.offset))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func standingRow(_ player: PlayerState, first: Bool) -> some View {
        let out = game.losers.contains(player.id)
        let limit = game.settings.strikeLimit
        return HStack(spacing: 10) {
            if out {
                StickerIcon(name: "IconSmall-stamp-strike", size: 26)
            } else if first {
                StickerIcon(name: "IconSmall-crown", size: 26)
            } else {
                Color.clear.frame(width: 26, height: 26)
            }
            Text(player.name)
                .font(Theme.rounded(16, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if out {
                Text(L("over.out").uppercased())
                    .font(Theme.rounded(11, .black))
                    .foregroundStyle(Theme.danger)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.paper))
            }
            Spacer(minLength: 6)
            if game.mode == .strikes {
                StrikeMeter(strikes: player.strikes, limit: limit, danger: game.danger(player.id), width: 64)
                Text(L("game.strikes.short", ["n": String(player.strikes), "limit": String(limit)]))
                    .font(Theme.rounded(14, .black))
                    .monospacedDigit()
                    .frame(minWidth: 40, alignment: .trailing)
            } else {
                Text(L("never.fingers", ["n": String(max(player.fingers, 0))]))
                    .font(Theme.rounded(14, .black))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .sticker(out ? Theme.danger.opacity(0.85) : Theme.surface2, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 2)
        .accessibilityElement(children: .combine)
    }

    /// The forfeit draw is a slot machine: punishments flick past, slow down, and one lands.
    private func spin() {
        guard !spinning else { return }
        spinning = true
        model.tap()
        let names = ["name": loserName]
        let gaps: [Double] = AppModel.isUITest ? [0.05] : [0.06, 0.07, 0.08, 0.1, 0.12, 0.15, 0.19, 0.24, 0.31]
        var wait = 0.0
        for (index, gap) in gaps.enumerated() {
            wait += gap
            let last = index == gaps.count - 1
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                withAnimation(last ? .spring(response: 0.35, dampingFraction: 0.5) : .easeOut(duration: gap * 0.9)) {
                    forfeit = model.content.line(keys: forfeitKeys, names, not: forfeit)
                }
                if last {
                    spinning = false
                    model.playSound("boom")
                    model.warn()
                } else {
                    model.playSound("tick")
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

// MARK: Night Awards

/// The button on every end-of-game screen that opens tonight's awards. A party game hands it
/// the game's result, which joins the night the first time the button shows.
struct NightAwardsButton: View {
    @Environment(AppModel.self) private var model
    var result: NightResult? = nil
    @State private var showing = false

    var body: some View {
        Button {
            model.tap()
            showing = true
        } label: {
            Label(L("awards.button"), glyph: "trophy")
        }
        .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.gold), foreground: Theme.ink))
        .accessibilityIdentifier("night-awards")
        .onAppear {
            if let result = result {
                model.recordNight(result)
            }
        }
        .sheet(isPresented: $showing) {
            NightAwardsSheet()
                .environment(model)
        }
    }
}

/// The awards card, ready to share to a story or a group chat.
struct NightAwardsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var saver = PhotoSaver()
    /// Nil until Save is tapped, then whether it worked.
    @State private var saved: Bool?

    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    var body: some View {
        SheetScaffold(title: L("awards.title"), tall: true) {
            if let image = image {
                let picture = Image(uiImage: image)
                picture
                    .resizable()
                    .scaledToFit()
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Theme.ink, lineWidth: 3))
                    .frame(maxWidth: .infinity, maxHeight: 420)
                    .padding(.bottom, 6)
                    .accessibilityLabel(L("awards.title"))
                    .accessibilityIdentifier("night-awards-card")
                ShareLink(
                    item: picture,
                    subject: Text(L("awards.title")),
                    message: Text(L("awards.shareText")),
                    preview: SharePreview(L("awards.title"), image: picture)
                ) {
                    Label(L("awards.share"), glyph: "share")
                }
                .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.gold), foreground: Theme.ink))
                .accessibilityIdentifier("night-awards-share")
                HStack(spacing: 10) {
                    Button {
                        model.tap()
                        saver.save(image) { worked in
                            saved = worked
                        }
                    } label: {
                        Label(L(saved == true ? "awards.saved" : "awards.save"), glyph: saved == true ? "check" : "save")
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    .disabled(saved == true)
                    .accessibilityIdentifier("night-awards-save")
                    Button {
                        model.tap()
                        roll()
                    } label: {
                        Label(L("awards.reroll"), glyph: "dice")
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    .accessibilityIdentifier("night-awards-reroll")
                }
                if saved == false {
                    Text(L("awards.saveFailed"))
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ProgressView()
                    .tint(.white)
                    .frame(maxWidth: .infinity, minHeight: 200)
            }
            Button(L("awards.done")) {
                dismiss()
            }
            .buttonStyle(BigButtonStyle.plain)
            .accessibilityIdentifier("night-awards-done")
        }
        .onAppear {
            if image == nil {
                roll()
            }
        }
    }

    /// Hands out the awards again, with new jokes, and draws the card.
    @MainActor
    private func roll() {
        let card = NightAwardsCard(awards: model.nightAwards(), date: model.night.started)
        image = NightAwardsCard.render(card)
        saved = nil
    }
}

/// Tonight's awards as a picture shaped for a story: the logo, the date, then an award per row
/// with the winner's name big and a joke about them underneath.
struct NightAwardsCard: View {
    let awards: [NightAward]
    let date: Date

    static let size = CGSize(width: 360, height: 640)

    @MainActor
    static func render(_ card: NightAwardsCard) -> UIImage? {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage
    }

    /// Seven or eight rows get smaller so they still fit.
    private var compact: Bool { awards.count > 6 }

    var body: some View {
        VStack(spacing: 0) {
            Image("DareDaddy")
                .resizable()
                .scaledToFit()
                .frame(height: compact ? 34 : 40)
            Text(L("awards.title"))
                .font(Theme.rounded(compact ? 28 : 31, .black))
                .hardShadow(3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 2)
            Text(date.formatted(date: .long, time: .omitted))
                .font(Theme.rounded(12, .heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .stickerCapsule(Theme.gold, depth: 2, line: 2)
                .rotationEffect(.degrees(-3))
                .padding(.top, 2)
            Spacer(minLength: 6)
            if awards.isEmpty {
                Text(L("awards.empty"))
                    .font(Theme.rounded(17, .heavy))
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: compact ? 5 : 6) {
                ForEach(awards) { award in
                    row(award)
                }
            }
            Spacer(minLength: 6)
            Text(L("awards.footer"))
                .font(Theme.rounded(12, .heavy))
                .foregroundStyle(Theme.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .frame(width: NightAwardsCard.size.width, height: NightAwardsCard.size.height)
        .background(NightAwardsBackdrop())
        .clipped()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("night-awards-card")
    }

    private func row(_ award: NightAward) -> some View {
        let star = award.kind == .mvp
        return HStack(spacing: 10) {
            StickerIcon(name: award.kind.icon, size: compact ? 34 : 42)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(award.title.uppercased())
                        .font(Theme.rounded(compact ? 9.5 : 10.5, .black))
                        .foregroundStyle(star ? Theme.ink : Theme.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if !award.unit.isEmpty {
                        Text(award.unit)
                            .font(Theme.rounded(compact ? 8.5 : 9.5, .heavy))
                            .foregroundStyle(star ? Theme.paper : Theme.ink)
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(star ? Theme.ink : Theme.paper))
                    }
                }
                Text(award.name)
                    .font(Theme.rounded(compact ? 16 : 19, .black))
                    .foregroundStyle(star ? Theme.ink : Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(award.line)
                    .font(Theme.rounded(compact ? 9.5 : 10, .semibold))
                    .foregroundStyle(star ? Theme.ink.opacity(0.75) : Theme.muted)
                    .multilineTextAlignment(.leading)
                    .lineLimit(awards.count > 7 ? 1 : 2)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, compact ? 4 : 5)
        .sticker(star ? Theme.gold : Theme.surface2, radius: 15, depth: 3, line: 2.5)
    }
}

/// The app's violet and dots, with a gold glow at the top like a stage light.
private struct NightAwardsBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.background, Theme.backgroundDeep],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Theme.gold.opacity(0.28), Theme.gold.opacity(0)],
                center: .top,
                startRadius: 0,
                endRadius: 280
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

/// Saves a picture to the photo library and says whether it worked.
final class PhotoSaver: NSObject {
    private var onDone: ((Bool) -> Void)?

    func save(_ picture: UIImage, onDone: @escaping (Bool) -> Void) {
        self.onDone = onDone
        UIImageWriteToSavedPhotosAlbum(picture, self, #selector(PhotoSaver.image(_:didFinishSavingWithError:contextInfo:)), nil)
    }

    @objc private func image(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        let worked = error == nil
        DispatchQueue.main.async {
            self.onDone?(worked)
            self.onDone = nil
        }
    }
}
