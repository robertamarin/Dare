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
            return HomeGame.allCases.filter { $0.party != nil && !$0.isCardGame }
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
