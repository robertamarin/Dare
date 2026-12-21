import SwiftUI

// Every game in one place: a page with a search field, the groups from Home as filters, and a
// grid of posters. Home's shelves open it with "See all".

/// A group of games, on Home and on the page that lists them all.
enum GameShelf: String, CaseIterable, Identifiable {
    case all, party, cards, two

    var id: String { rawValue }
    var title: String { L("browse.shelf." + rawValue) }

    var games: [HomeGame] {
        switch self {
        case .all:
            return HomeGame.allCases.sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .party:
            return HomeGame.allCases.filter { $0.party != nil && !$0.isCardGame && $0 != .sync }
        case .cards:
            return HomeGame.allCases.filter { $0.isCardGame }
        case .two:
            return HomeGame.forTwo
        }
    }

    /// The games a search finds: every game whose name or one line pitch has the words in it,
    /// whatever group is picked. An empty search is the group itself.
    func search(_ query: String) -> [HomeGame] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return games }
        return GameShelf.all.games.filter {
            $0.title.localizedCaseInsensitiveContains(text) || $0.tagline.localizedCaseInsensitiveContains(text)
        }
    }
}

struct AllGamesView: View {
    let onOpen: (HomeGame) -> Void
    @State private var shelf: GameShelf
    @State private var query = ""
    @FocusState private var searching: Bool

    init(shelf: GameShelf, onOpen: @escaping (HomeGame) -> Void) {
        self.onOpen = onOpen
        _shelf = State(initialValue: shelf)
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        let games = shelf.search(query)
        return SheetScaffold(title: L("browse.title"), tall: true) {
            searchField
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(GameShelf.allCases) { option in
                        chip(option)
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
            Text(games.count == 1 ? L("browse.count.one") : L("browse.count", ["n": String(games.count)]))
                .font(Theme.rounded(13, .heavy))
                .foregroundStyle(Theme.muted)
                .accessibilityIdentifier("browse-count")
            if games.isEmpty {
                VStack(spacing: 10) {
                    StickerIcon(name: "Icon-host-sideeye", size: 90)
                    Text(L("browse.none"))
                        .font(Theme.rounded(17, .heavy))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(L("browse.clear")) {
                        query = ""
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    .accessibilityIdentifier("browse-clear")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 150), spacing: 14, alignment: .top)],
                    alignment: .leading,
                    spacing: 14
                ) {
                    ForEach(games) { game in
                        PosterCard(game: game, fill: true, tag: "browse") {
                            searching = false
                            onOpen(game)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Glyph("search", size: 17)
                .foregroundStyle(Theme.ink.opacity(0.6))
            TextField(L("browse.search"), text: $query)
                .font(Theme.rounded(17, .semibold))
                .foregroundStyle(Theme.ink)
                .tint(Theme.ink)
                .focused($searching)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit {
                    searching = false
                }
                .accessibilityIdentifier("browse-search")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Glyph("close", size: 13)
                        .foregroundStyle(Theme.ink)
                        .frame(width: 28, height: 28)
                        .background(Theme.ink.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("browse.clear"))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(height: 46)
        .stickerCapsule(Theme.paper)
        .padding(.bottom, 3)
        .environment(\.colorScheme, .light)
    }

    /// One of the groups. While a search is typed in, the search looks everywhere, so none is lit.
    private func chip(_ option: GameShelf) -> some View {
        let on = option == shelf && !isSearching
        return Button {
            query = ""
            searching = false
            shelf = option
        } label: {
            Text(option.title)
                .font(Theme.rounded(14, .black))
                .foregroundStyle(on ? Theme.ink : .white)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .stickerCapsule(on ? Theme.gold : Theme.surface2, depth: on ? 3 : 2)
                .padding(.bottom, 3)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("browse-shelf-" + option.rawValue)
    }
}

/// What's new: the newest batch of games. It opens by itself once after an update, and any time
/// from About in Options, where the games are only listed.
struct WhatsNewView: View {
    var onOpen: ((HomeGame) -> Void)? = nil
    let onDone: () -> Void

    static var games: [HomeGame] {
        HomeGame.allCases.filter(\.isNew)
    }

    var body: some View {
        SheetScaffold(title: L("news.title"), tall: true) {
            Text(L("news.detail", ["n": String(WhatsNewView.games.count)]) + (onOpen == nil ? "" : " " + L("news.tap")))
                .font(Theme.rounded(15, .semibold))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                ForEach(WhatsNewView.games) { game in
                    if let onOpen {
                        Button {
                            onOpen(game)
                        } label: {
                            row(game, tappable: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("news-" + game.rawValue)
                    } else {
                        row(game, tappable: false)
                            .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(.top, 4)
            Button(L("news.done")) {
                onDone()
            }
            .buttonStyle(BigButtonStyle.white)
            .padding(.top, 10)
            .accessibilityIdentifier("news-done")
        }
    }

    private func row(_ game: HomeGame, tappable: Bool) -> some View {
        HStack(spacing: 12) {
            StickerIcon(name: game.icon, size: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text(game.title)
                    .font(Theme.rounded(18, .black))
                Text(game.tagline)
                    .font(Theme.rounded(13, .semibold))
                    .opacity(0.85)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            if tappable {
                Glyph("chevron", size: 14)
                    .opacity(0.7)
            }
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(Theme.surface2, radius: 20, depth: 4)
    }
}

/// A badge's medal: gold with its picture once earned, dark with a lock until then.
struct BadgeMedal: View {
    let badge: AppModel.Badge
    let earned: Bool
    var size: CGFloat = 58

    var body: some View {
        Glyph(earned ? badge.glyph : "lock", size: size * 0.46)
            .foregroundStyle(earned ? Theme.ink : Color.white.opacity(0.5))
            .frame(width: size, height: size)
            .background(earned ? Theme.gold : Theme.ink.opacity(0.55), in: Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(earned ? 0.55 : 0), lineWidth: 2).padding(size * 0.09))
            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: max(2, size * 0.055)))
            .background(Circle().fill(Theme.ink).offset(y: size * 0.07))
            .padding(.bottom, size * 0.07)
            .accessibilityHidden(true)
    }
}

extension AppModel {
    /// The color a player wears on Home: pink and blue for the first two, as in the games for two.
    static func playerColor(_ index: Int) -> Color {
        let colors = FaceOffLook.colors + FaceOffLook.cards
        return colors[((index % colors.count) + colors.count) % colors.count]
    }
}

/// The Scoreboard: how much this phone has played, which games most, and the all time score
/// between every pair that has finished a game for two.
struct ScoreboardView: View {
    @Environment(AppModel.self) private var model
    let onDone: () -> Void

    var body: some View {
        let played = Array(model.mostPlayed.prefix(5))
        let rivalries = Array(model.rivalries.prefix(8))
        let top = max(1, played.first?.count ?? 1)
        return scaffold(played: played, rivalries: rivalries, top: top)
            .onAppear {
                model.claimBadges()
            }
    }

    private func scaffold(played: [AppModel.PlayCount], rivalries: [AppModel.Rivalry], top: Int) -> some View {
        SheetScaffold(title: L("scores.title"), tall: true) {
            if played.isEmpty && rivalries.isEmpty {
                VStack(spacing: 12) {
                    Glyph("trophy", size: 64)
                        .foregroundStyle(Theme.gold)
                    Text(L("scores.none"))
                        .font(Theme.rounded(17, .heavy))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
                .accessibilityIdentifier("scores-none")
            } else {
                HStack(spacing: 10) {
                    tile(String(model.totalPlays), L("scores.games"))
                    tile(String(model.rivalries.reduce(0) { $0 + $1.total }), L("scores.duels"))
                    tile(String(model.favoriteGames.count), L("scores.hearts"))
                }
                .padding(.bottom, 6)
                if !played.isEmpty {
                    header(L("scores.played"))
                    VStack(spacing: 10) {
                        ForEach(played) { item in
                            playedRow(item, top: top)
                        }
                    }
                }
                if !rivalries.isEmpty {
                    header(L("scores.rivals"))
                    VStack(spacing: 10) {
                        ForEach(rivalries) { rivalry in
                            rivalRow(rivalry)
                        }
                    }
                }
            }
            header(L("scores.badges", [
                "n": String(AppModel.Badge.allCases.filter { model.hasEarned($0) }.count),
                "of": String(AppModel.Badge.allCases.count)
            ]))
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 10, alignment: .top),
                    GridItem(.flexible(), spacing: 10, alignment: .top)
                ],
                spacing: 10
            ) {
                ForEach(AppModel.Badge.allCases) { badge in
                    badgeCard(badge)
                }
            }
            Button(L("scores.done")) {
                onDone()
            }
            .buttonStyle(BigButtonStyle.white)
            .padding(.top, 12)
            .accessibilityIdentifier("scores-done")
        }
    }

    /// A badge: its medal, its name, how to earn it and how far along it is.
    private func badgeCard(_ badge: AppModel.Badge) -> some View {
        let earned = model.hasEarned(badge)
        return VStack(spacing: 5) {
            BadgeMedal(badge: badge, earned: earned)
            Text(badge.title)
                .font(Theme.rounded(14, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(badge.how)
                .font(Theme.rounded(11.5, .semibold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(minHeight: 30, alignment: .top)
            Text(earned ? L("badge.done") : String(model.progress(badge)) + " / " + String(badge.goal))
                .font(Theme.rounded(11.5, .black))
                .monospacedDigit()
                .foregroundStyle(earned ? Theme.ink : .white)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(earned ? Theme.gold : Theme.ink.opacity(0.55), in: Capsule())
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .sticker(Theme.surface2, radius: 20, depth: 4)
        .padding(.bottom, 4)
        .opacity(earned ? 1 : 0.82)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(badge.title + ". " + badge.how + (earned ? " " + L("badge.done") : ""))
        .accessibilityIdentifier("badge-" + badge.rawValue)
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(Theme.rounded(18, .black))
            .hardShadow(2)
            .padding(.top, 8)
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(Theme.rounded(28, .black))
                .monospacedDigit()
                .foregroundStyle(Theme.gold)
                .hardShadow(2)
            Text(label)
                .font(Theme.rounded(11.5, .heavy))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .sticker(Theme.surface2, radius: 18, depth: 4)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
    }

    private func playedRow(_ item: AppModel.PlayCount, top: Int) -> some View {
        HStack(spacing: 12) {
            StickerIcon(name: item.game.icon, size: 46)
            VStack(alignment: .leading, spacing: 6) {
                Text(item.game.title)
                    .font(Theme.rounded(16, .black))
                    .lineLimit(1)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Theme.ink.opacity(0.55))
                        Capsule()
                            .fill(item.game.accent2)
                            .frame(width: max(10, geo.size.width * CGFloat(item.count) / CGFloat(top)))
                    }
                }
                .frame(height: 10)
            }
            Text(String(item.count))
                .font(Theme.rounded(18, .black))
                .monospacedDigit()
                .frame(minWidth: 30, alignment: .trailing)
        }
        .foregroundStyle(.white)
        .padding(12)
        .sticker(Theme.surface2, radius: 20, depth: 4)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.game.title + ", " + String(item.count))
    }

    private func rivalRow(_ rivalry: AppModel.Rivalry) -> some View {
        let level = rivalry.firstWins == rivalry.secondWins
        let share = min(0.9, max(0.1, CGFloat(rivalry.firstWins) / CGFloat(max(1, rivalry.total))))
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                if !level {
                    Glyph("crown", size: 15)
                        .foregroundStyle(Theme.gold)
                }
                Text(rivalry.first)
                    .font(Theme.rounded(16, .black))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(String(rivalry.firstWins) + " : " + String(rivalry.secondWins))
                    .font(Theme.rounded(18, .black))
                    .monospacedDigit()
                    .foregroundStyle(Theme.gold)
                Spacer(minLength: 4)
                Text(rivalry.second)
                    .font(Theme.rounded(16, .black))
                    .lineLimit(1)
            }
            GeometryReader { geo in
                HStack(spacing: 3) {
                    Capsule()
                        .fill(FaceOffLook.colors[0])
                        .frame(width: max(8, (geo.size.width - 3) * share))
                    Capsule()
                        .fill(FaceOffLook.colors[1])
                }
            }
            .frame(height: 10)
        }
        .foregroundStyle(.white)
        .padding(12)
        .sticker(Theme.surface2, radius: 20, depth: 4)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L("duo.record", [
            "a": rivalry.first, "x": String(rivalry.firstWins),
            "b": rivalry.second, "y": String(rivalry.secondWins)
        ]))
    }
}
