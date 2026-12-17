import SwiftUI

enum HomeSheet: Identifiable {
    case options
    case paywall
    case house
    case age(String)
    case game(PartyGame)
    case stakes
    case shame

    var id: String {
        switch self {
        case .options: return "options"
        case .paywall: return "paywall"
        case .house: return "house"
        case .stakes: return "stakes"
        case .shame: return "shame"
        case .age(let deckID): return "age." + deckID
        case .game(let game): return "game." + game.rawValue
        }
    }
}

/// A game on the home screen. The deck games open their shelf of decks; the party games open a page.
enum HomeGame: String, CaseIterable, Identifiable {
    case blend, night, doodle, dares, buzz, peek, links, fishbowl, punch, vibe, whosaid, fib, never

    var id: String { rawValue }
    var party: PartyGame? { PartyGame(rawValue: rawValue) }

    /// The games in the big carousel at the top.
    static let featured: [HomeGame] = [.blend, .night, .doodle, .buzz, .peek, .links, .dares]

    var title: String { party?.title ?? L("home.game.\(rawValue)") }
    var tagline: String { party?.tagline ?? L("home.game.\(rawValue).tagline") }

    var kicker: String {
        switch self {
        case .dares, .never: return L("home.kicker.pass")
        case .peek: return L("home.kicker.forehead")
        default: return party?.bestOnPhones == true ? L("home.kicker.phones") : L("home.kicker.both")
        }
    }

    var isNew: Bool {
        party != nil || self == .peek
    }

    var icon: String {
        switch self {
        case .dares: return "Icon-daredevil"
        case .peek: return "Icon-peek-mix"
        case .never: return "Icon-never"
        default: return party?.icon ?? ""
        }
    }

    var accent: Color {
        switch self {
        case .dares: return Color(hex: "#FF2D6F")
        case .peek: return Color(hex: "#F97316")
        case .never: return Color(hex: "#F59E0B")
        default: return party?.accent ?? Theme.surface2
        }
    }

    var accent2: Color {
        switch self {
        case .dares: return Color(hex: "#FF8A3D")
        case .peek: return Color(hex: "#FACC15")
        case .never: return Color(hex: "#EF4444")
        default: return party?.accent2 ?? Theme.surface
        }
    }

    /// The shelf a deck game scrolls to.
    var shelf: String? {
        switch self {
        case .dares: return "shelf-dares"
        case .peek: return "shelf-peek"
        case .never: return "shelf-never"
        default: return nil
        }
    }
}

/// The first screen: a carousel of games, shelves of games and decks, and who is playing.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var sheet: HomeSheet? = nil
    @State private var newName = ""
    @State private var hero = 0
    /// The carousel holds still for a while after someone swipes it.
    @State private var heroPausedUntil = Date.distantPast
    /// This device is being the big screen for a game on another phone.
    @State private var screenMode = false
    @FocusState private var nameFocused: Bool
    /// The iPad canvas: the shelves become grids of big tiles (see PadLayout).
    @Environment(\.padCanvas) private var pad

    var body: some View {
        ScrollViewReader { proxy in
            pages(proxy)
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !model.activeSelection.isEmpty {
                        bottomBar(proxy)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: model.activeSelection.isEmpty)
        .sheet(item: $sheet) { item in
            sheetContent(item)
                .environment(model)
        }
        .fullScreenCover(isPresented: $screenMode) {
            ScreenModeView()
                .environment(model)
                // Being the screen draws its own big layout, never the iPad canvas's.
                .environment(\.padCanvas, nil)
        }
    }

    private func decks(_ include: (DeckInfo) -> Bool) -> [DeckInfo] {
        model.content.manifest.decks.filter(include)
    }

    // MARK: Layout

    /// One long page. On an iPad on its side, tonight's setup gets its own column on the left
    /// and the games scroll on the right.
    @ViewBuilder
    private func pages(_ proxy: ScrollViewProxy) -> some View {
        if pad?.wide == true {
            sideBySide(proxy)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    topBar
                    heroCarousel(proxy)
                    tonightSections
                    gameSections(proxy)
                }
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
        }
    }

    private func sideBySide(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        tonightSections
                    }
                    .padding(.bottom, 28)
                }
                .frame(width: 370)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        heroCarousel(proxy)
                        gameSections(proxy)
                    }
                    .padding(.bottom, 28)
                }
            }
        }
        .padding(.top, 6)
    }

    /// Who's playing, how wild, and what the loser does.
    @ViewBuilder
    private var tonightSections: some View {
        playersSection
            .id("players")
        heatSection
            .padding(.horizontal, 20)
            .padding(.top, 18)
        stakesRow
            .padding(.horizontal, 20)
            .padding(.top, 12)
        // Near the top, so nobody has to dig for the TV.
        bigScreenSection
    }

    /// Every game and deck, shelf by shelf.
    @ViewBuilder
    private func gameSections(_ proxy: ScrollViewProxy) -> some View {
        lineupShelf(proxy)
        phonesShelf
        deckShelf(
            id: "shelf-dares",
            title: L("home.shelf.dares"),
            hint: L("home.mixHint"),
            decks: decks { $0.mode == .strikes },
            house: true
        )
        houseRow
            .padding(.horizontal, 20)
            .padding(.top, 14)
        deckShelf(
            id: "shelf-never",
            title: L("home.shelf.never"),
            hint: L("home.shelf.never.hint"),
            decks: decks { $0.mode == .fingers || $0.mode == .chat },
            house: false
        )
        deckShelf(
            id: "shelf-peek",
            title: L("home.shelf.peek"),
            hint: L("guess.homeHint"),
            decks: decks { $0.mode == .guess },
            house: false
        )
    }

    // MARK: Top

    private var topBar: some View {
        // One line, nothing wraps: a smaller logo, a short Join pill and two equal round buttons.
        HStack(spacing: 8) {
            Image("DareDaddy")
                .resizable()
                .scaledToFit()
                .frame(height: 38)
                .accessibilityLabel("Dare")
            Spacer(minLength: 8)
            Button {
                model.tap()
                model.joinParty()
            } label: {
                HStack(spacing: 5) {
                    Glyph("antenna", size: 16)
                    Text(L("home.join.short"))
                        .font(Theme.rounded(15, .black))
                        .lineLimit(1)
                        .fixedSize()
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .stickerCapsule(Theme.gold)
                .padding(.bottom, 3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("home.join"))
            .accessibilityIdentifier("home-join")
            Button {
                model.tap()
                sheet = .shame
            } label: {
                roundIcon("Icon-shame")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("shame.title"))
            .accessibilityIdentifier("home-shame")
            Button {
                sheet = .options
            } label: {
                roundIcon("Icon-gear")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("options.title"))
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    /// One of our stickers as a top bar button.
    private func roundIcon(_ sticker: String) -> some View {
        StickerIcon(name: sticker, size: 44)
            .frame(width: 44, height: 44)
    }

    /// The carousel is a poster on an iPad: taller, with a bigger sticker and title.
    private var heroHeight: CGFloat {
        guard let pad = pad else { return 290 }
        return pad.wide ? 340 : 380
    }

    private func heroCarousel(_ proxy: ScrollViewProxy) -> some View {
        let games = HomeGame.featured
        return VStack(spacing: 10) {
            TabView(selection: $hero) {
                ForEach(Array(games.enumerated()), id: \.offset) { item in
                    HeroCard(game: item.element, big: pad != nil) {
                        open(item.element, proxy)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 10)
                    .tag(item.offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: heroHeight)
            .simultaneousGesture(DragGesture().onChanged { _ in
                heroPausedUntil = Date().addingTimeInterval(15)
            })
            HStack(spacing: 7) {
                ForEach(games.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == hero ? Color.white : Color.white.opacity(0.3))
                        .frame(width: index == hero ? 22 : 8, height: 8)
                        .onTapGesture {
                            withAnimation {
                                hero = index
                            }
                        }
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hero)
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
        .task {
            // Turn the carousel every few seconds. Never during the screenshot walkthrough.
            guard !AppModel.isUITest else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard !Task.isCancelled else { return }
                guard Date() >= heroPausedUntil else { continue }
                withAnimation(.easeInOut(duration: 0.5)) {
                    hero = (hero + 1) % games.count
                }
            }
        }
    }

    // MARK: Players

    private var playersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("home.players"))
                .font(Theme.rounded(22, .black))
                .hardShadow(2)
            Text(L("home.players.hint"))
                .font(Theme.rounded(13, .semibold))
                .foregroundStyle(Theme.muted)
            FlowLayout(spacing: 8) {
                ForEach(Array(model.prefs.names.enumerated()), id: \.offset) { item in
                    nameChip(item.element, index: item.offset)
                }
                if model.canAddPlayer {
                    addField
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    private func nameChip(_ name: String, index: Int) -> some View {
        HStack(spacing: 8) {
            Text(name)
                .font(Theme.rounded(16, .bold))
            Button {
                model.removePlayer(at: index)
            } label: {
                Glyph("close", size: 13)
                    .frame(width: 22, height: 22)
                    .background(Theme.ink.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("home.remove", ["name": name]))
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .stickerCapsule(Theme.paper)
        .padding(.bottom, 3)
    }

    private var addField: some View {
        HStack(spacing: 6) {
            TextField(L("home.addPlayer"), text: $newName)
                .font(Theme.rounded(16, .semibold))
                .focused($nameFocused)
                .submitLabel(.done)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
                .onSubmit(addName)
                .frame(width: 112)
            Button(action: addName) {
                Glyph("plus", size: 17)
                    .foregroundStyle(Theme.ink)
                    .frame(width: 30, height: 30)
                    .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(Theme.gold), depth: 0, line: 2.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("home.addPlayer"))
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(Theme.backgroundDeep.opacity(0.55), in: Capsule())
        .overlay(
            Capsule().strokeBorder(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
        )
    }

    // MARK: Shelves

    private func shelfHeader(_ title: String, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(Theme.rounded(22, .black))
                .hardShadow(2)
            if !hint.isEmpty {
                Text(hint)
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20)
    }

    /// On an iPad a shelf is a grid of big tiles instead of a strip that scrolls sideways.
    private func shelfGrid<Tiles: View>(minimum: CGFloat, @ViewBuilder tiles: () -> Tiles) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: minimum), spacing: 14, alignment: .top)],
            alignment: .leading,
            spacing: 14
        ) {
            tiles()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func lineupShelf(_ proxy: ScrollViewProxy) -> some View {
        if pad != nil {
            VStack(alignment: .leading, spacing: 12) {
                shelfHeader(L("home.shelf.lineup"), hint: L("home.shelf.lineup.hint"))
                shelfGrid(minimum: 120) {
                    ForEach(HomeGame.allCases) { game in
                        PosterCard(game: game, fill: true) {
                            open(game, proxy)
                        }
                    }
                }
            }
            .padding(.top, 28)
        } else {
            phoneLineupShelf(proxy)
        }
    }

    private func phoneLineupShelf(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            shelfHeader(L("home.shelf.lineup"), hint: L("home.shelf.lineup.hint"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(HomeGame.allCases) { game in
                        PosterCard(game: game) {
                            open(game, proxy)
                        }
                        .shelfMotion()
                    }
                }
                .padding(.vertical, 4)
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .accessibilityIdentifier("shelf-lineup")
        }
        .padding(.top, 28)
    }

    @ViewBuilder
    private var phonesShelf: some View {
        if pad != nil {
            VStack(alignment: .leading, spacing: 12) {
                shelfHeader(L("home.shelf.phones"), hint: L("home.shelf.phones.hint"))
                shelfGrid(minimum: 260) {
                    ForEach(PartyGame.allCases) { game in
                        WideGameCard(game: game, fill: true) {
                            model.tap()
                            sheet = .game(game)
                        }
                    }
                }
            }
            .padding(.top, 28)
        } else {
            phonePhonesShelf
        }
    }

    private var phonePhonesShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            shelfHeader(L("home.shelf.phones"), hint: L("home.shelf.phones.hint"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(PartyGame.allCases) { game in
                        WideGameCard(game: game) {
                            model.tap()
                            sheet = .game(game)
                        }
                        .shelfMotion()
                    }
                }
                .padding(.vertical, 4)
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .accessibilityIdentifier("shelf-phones")
        }
        .padding(.top, 28)
    }

    @ViewBuilder
    private func deckShelf(id: String, title: String, hint: String, decks: [DeckInfo], house: Bool) -> some View {
        if pad != nil {
            VStack(alignment: .leading, spacing: 12) {
                shelfHeader(title, hint: hint)
                shelfGrid(minimum: 160) {
                    ForEach(decks) { deck in
                        gridDeck(deck, locked: model.isLocked(deck))
                            .accessibilityIdentifier("deck-" + deck.id)
                    }
                    if house && !model.prefs.house.isEmpty {
                        gridDeck(ContentStore.houseInfo, locked: false)
                            .accessibilityIdentifier("deck-house")
                    }
                }
            }
            .padding(.top, 28)
            .id(id)
        } else {
            phoneDeckShelf(id: id, title: title, hint: hint, decks: decks, house: house)
        }
    }

    /// One deck in an iPad shelf's grid.
    private func gridDeck(_ deck: DeckInfo, locked: Bool) -> some View {
        Button {
            tapped(deck)
        } label: {
            DeckTile(
                deck: deck,
                file: model.content.deck(deck.id),
                selected: model.isSelected(deck),
                locked: locked,
                tall: true
            )
        }
        .buttonStyle(.plain)
        .frame(height: 224)
    }

    private func phoneDeckShelf(id: String, title: String, hint: String, decks: [DeckInfo], house: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            shelfHeader(title, hint: hint)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(decks) { deck in
                        Button {
                            tapped(deck)
                        } label: {
                            DeckTile(
                                deck: deck,
                                file: model.content.deck(deck.id),
                                selected: model.isSelected(deck),
                                locked: model.isLocked(deck),
                                tall: true
                            )
                        }
                        .buttonStyle(.plain)
                        .frame(width: 172, height: 214)
                        .accessibilityIdentifier("deck-" + deck.id)
                        .shelfMotion()
                    }
                    if house && !model.prefs.house.isEmpty {
                        Button {
                            tapped(ContentStore.houseInfo)
                        } label: {
                            DeckTile(
                                deck: ContentStore.houseInfo,
                                file: model.content.deck(ContentStore.houseID),
                                selected: model.isSelected(ContentStore.houseInfo),
                                locked: false,
                                tall: true
                            )
                        }
                        .buttonStyle(.plain)
                        .frame(width: 172, height: 214)
                        .accessibilityIdentifier("deck-house")
                        .shelfMotion()
                    }
                }
                .padding(.vertical, 6)
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .accessibilityIdentifier(id)
        }
        .padding(.top, 28)
        .id(id)
    }

    /// A TV, an iPad or a spare phone as the big screen: this device can be the screen,
    /// or this phone can send its game to one.
    private var bigScreenSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            shelfHeader(L("home.shelf.screen"), hint: L("home.shelf.screen.hint"))
            VStack(spacing: 12) {
                screenModeRow
                TVButton()
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 28)
    }

    /// Opens Be the screen on this device.
    private var screenModeRow: some View {
        Button {
            screenMode = true
        } label: {
            HStack(spacing: 10) {
                StickerIcon(name: "Icon-radar", size: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("screen.entry"))
                        .font(Theme.rounded(17, .heavy))
                    Text(L("screen.entry.detail"))
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Glyph("chevron", size: 17)
                    .foregroundStyle(Theme.muted)
            }
            .foregroundStyle(.white)
            .padding(.leading, 8)
            .padding(.trailing, 14)
            .padding(.vertical, 8)
            .sticker(Theme.surface2, radius: 22, depth: 5)
            .padding(.bottom, 5)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("screen-mode")
    }

    /// The way into the House Deck editor.
    private var houseRow: some View {
        let count = model.prefs.house.count
        return Button {
            sheet = .house
        } label: {
            HStack(spacing: 10) {
                StickerIcon(name: "Icon-house", size: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L(count == 0 ? "house.write" : "house.edit"))
                        .font(Theme.rounded(17, .heavy))
                    Text(count == 0 ? L("house.write.detail") : L("house.edit.detail", ["n": String(count)]))
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Glyph("chevron", size: 17)
                    .foregroundStyle(Theme.muted)
            }
            .foregroundStyle(.white)
            .padding(.leading, 8)
            .padding(.trailing, 14)
            .padding(.vertical, 8)
            .sticker(Theme.surface2, radius: 22, depth: 5)
            .padding(.bottom, 5)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("house-row")
    }

    /// How wild tonight gets. One setting for every game in the app.
    private var heatSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("home.heat"))
                .font(Theme.rounded(22, .black))
                .hardShadow(2)
            HeatPicker(heat: model.prefs.heat) { heat in
                switch model.setHeat(heat) {
                case .changed:
                    model.tap()
                case .needsAgeCheck:
                    sheet = .age(HomeView.wildHeatID)
                case .needsPurchase:
                    break
                }
            }
        }
        .accessibilityIdentifier("heat-section")
    }

    /// Stands in for a deck id when the age check is for Wild heat.
    static let wildHeatID = "heat.wild"

    /// Tonight's stakes, for every game: tap to set what the loser has to do.
    private var stakesRow: some View {
        Button {
            model.tap()
            sheet = .stakes
        } label: {
            HStack(spacing: 12) {
                StickerIcon(name: "Icon-flame", size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("stakes.home"))
                        .font(Theme.rounded(16, .black))
                    Text(model.stakes.isEmpty ? L("stakes.home.none") : model.stakes)
                        .font(Theme.rounded(13, .semibold))
                        .opacity(0.8)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Glyph("chevron", size: 17)
                    .opacity(0.6)
            }
            .foregroundStyle(.white)
            .padding(.leading, 8)
            .padding(.trailing, 14)
            .padding(.vertical, 8)
            .sticker(Theme.surface2, radius: 22, depth: 5)
            .padding(.bottom, 5)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("stakes-row")
    }

    private func bottomBar(_ proxy: ScrollViewProxy) -> some View {
        Button {
            if model.canPlay {
                model.tap()
                model.startGame()
            } else if model.prefs.names.count < 2 {
                // Take them to where the names go instead of doing nothing.
                model.tap()
                withAnimation(.easeInOut(duration: 0.4)) {
                    proxy.scrollTo("players", anchor: .top)
                }
                nameFocused = true
            }
        } label: {
            VStack(spacing: 1) {
                if let problem = model.startProblem, model.prefs.names.count >= 2 {
                    Text(problem)
                        .font(Theme.rounded(14, .heavy))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(playLabel)
                }
                if model.canPlay {
                    Text(houseWarning ?? selectionSummary)
                        .font(Theme.rounded(12, .semibold))
                        .opacity(0.85)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(model.canPlay ? BigButtonStyle.deck(firstSelectedDeck) : BigButtonStyle.off)
        .frame(maxWidth: 560)
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [Theme.backgroundDeep.opacity(0), Theme.backgroundDeep, Theme.backgroundDeep],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        )
    }

    // MARK: Helpers

    private var playLabel: String {
        if model.prefs.names.count < 2 { return L("home.needPlayers") }
        if model.activeSelection.isEmpty { return L("home.needDeck") }
        return L("home.play")
    }

    /// A House Deck alone with only a few cards deals the same ones over and over.
    private var houseWarning: String? {
        guard model.activeSelection == [ContentStore.houseID], model.prefs.house.count < 10 else { return nil }
        return L("home.house.few", ["n": String(model.prefs.house.count)])
    }

    private var selectionSummary: String {
        var titles: [String] = []
        for id in model.activeSelection {
            titles.append(model.content.deck(id)?.title ?? id)
        }
        return titles.joined(separator: " + ")
    }

    private var firstSelectedDeck: DeckInfo? {
        guard let id = model.activeSelection.first else { return nil }
        return model.content.info(id)
    }

    private func open(_ game: HomeGame, _ proxy: ScrollViewProxy) {
        model.tap()
        if let party = game.party {
            sheet = .game(party)
        } else if let shelf = game.shelf {
            withAnimation(.easeInOut(duration: 0.45)) {
                proxy.scrollTo(shelf, anchor: .top)
            }
        }
    }

    private func addName() {
        if model.addPlayer(newName) {
            newName = ""
            model.tap()
            nameFocused = model.canAddPlayer
        } else {
            // Nothing to add: Done on an empty field puts the keyboard away.
            nameFocused = false
        }
    }

    private func tapped(_ deck: DeckInfo) {
        switch model.toggle(deck) {
        case .changed:
            model.tap()
        case .needsPurchase:
            sheet = .paywall
        case .needsAgeCheck:
            sheet = .age(deck.id)
        }
    }

    @ViewBuilder
    private func sheetContent(_ item: HomeSheet) -> some View {
        switch item {
        case .options:
            OptionsView()
        case .paywall:
            PaywallView()
        case .house:
            HouseDeckView()
        case .stakes:
            StakesSheet()
        case .shame:
            HallOfShameView()
        case .game(let game):
            PartyGameSheet(game: game) { phones in
                sheet = nil
                model.tap()
                model.startParty(game, phones: phones)
            }
        case .age(let deckID):
            AgeGateView(
                message: deckID == HomeView.wildHeatID ? L("age.body.heat") : L("age.body"),
                onConfirm: {
                    model.confirmAdult()
                    sheet = nil
                    if deckID == HomeView.wildHeatID {
                        _ = model.setHeat(.wild)
                    } else if let deck = model.content.info(deckID) {
                        _ = model.toggle(deck)
                    }
                },
                onCancel: {
                    sheet = nil
                }
            )
        }
    }
}

extension View {
    /// Cards in a shelf lean back and shrink a little as they scroll away from the middle.
    func shelfMotion() -> some View {
        scrollTransition(.interactive, axis: .horizontal) { content, phase in
            content
                .scaleEffect(phase.isIdentity ? 1 : 0.92)
                .rotation3DEffect(.degrees(phase.value * -14), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .opacity(phase.isIdentity ? 1 : 0.85)
        }
    }

    /// A slow float, for the big stickers.
    func bob(_ amount: CGFloat = 6) -> some View {
        phaseAnimator([false, true]) { content, up in
            content
                .offset(y: up ? -amount : amount * 0.6)
                .rotationEffect(.degrees(up ? 4 : -3))
        } animation: { _ in
            .easeInOut(duration: 1.6)
        }
    }
}

/// The big card in the carousel at the top of the home screen.
struct HeroCard: View {
    let game: HomeGame
    /// The iPad's taller carousel: a bigger sticker, title and blobs.
    var big = false
    let onPlay: () -> Void

    private let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)

    var body: some View {
        Button(action: onPlay) {
            ZStack(alignment: .bottomLeading) {
                shape.fill(game.accent)
                    .overlay(alignment: .topTrailing) {
                        Circle()
                            .fill(game.accent2)
                            .frame(width: big ? 380 : 270, height: big ? 380 : 270)
                            .offset(x: big ? 110 : 80, y: big ? -150 : -110)
                    }
                    .overlay(alignment: .bottomLeading) {
                        Circle()
                            .fill(game.accent2.opacity(0.35))
                            .frame(width: big ? 210 : 150, height: big ? 210 : 150)
                            .offset(x: big ? -70 : -50, y: big ? 96 : 70)
                    }
                    .overlay(alignment: .topTrailing) {
                        StickerIcon(name: game.icon, size: big ? 200 : 140)
                            .bob()
                            .padding(.top, big ? 22 : 14)
                            .padding(.trailing, big ? 26 : 16)
                    }
                    .clipShape(shape)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        if game.isNew {
                            Text(L("home.tab.new"))
                                .font(Theme.rounded(11, .black))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Theme.danger, in: Capsule())
                        }
                        Text(game.kicker.uppercased())
                            .font(Theme.rounded(11, .black))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Theme.ink.opacity(0.35), in: Capsule())
                    }
                    Text(game.title)
                        .font(Theme.rounded(big ? 46 : 36, .black))
                        .hardShadow(3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(game.tagline)
                        .font(Theme.rounded(big ? 17 : 15, .bold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.trailing, big ? 120 : 40)
                    HStack(spacing: 6) {
                        Glyph("play", size: 15)
                        Text(L("home.hero.play"))
                    }
                    .font(Theme.rounded(16, .black))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .stickerCapsule(Color.white)
                    .padding(.top, 6)
                }
                .padding(big ? 26 : 20)
            }
            .foregroundStyle(.white)
            .background(shape.fill(Theme.ink).offset(y: 7))
            .overlay(shape.strokeBorder(Theme.ink, lineWidth: 3.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hero-" + game.rawValue)
    }
}

/// A tall poster for one game, in the lineup shelf.
struct PosterCard: View {
    let game: HomeGame
    /// Fills its column in the iPad's grid instead of a fixed width.
    var fill = false
    let onOpen: () -> Void

    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 4) {
                StickerIcon(name: game.icon, size: 92)
                    .padding(.leading, -6)
                Spacer(minLength: 4)
                Text(game.title)
                    .font(Theme.rounded(19, .black))
                    .hardShadow(2)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                Text(game.kicker)
                    .font(Theme.rounded(11.5, .heavy))
                    .opacity(0.9)
                    .lineLimit(2)
            }
            .foregroundStyle(.white)
            .modifier(TileFrame(fill: fill, width: 128, height: 178))
            .padding(14)
            .background(
                ZStack {
                    shape.fill(Theme.ink).offset(y: 6)
                    shape.fill(game.accent)
                        .overlay(alignment: .top) {
                            Circle()
                                .fill(game.accent2)
                                .frame(width: 190, height: 190)
                                .offset(y: -96)
                        }
                        .clipShape(shape)
                    shape.strokeBorder(Theme.ink, lineWidth: 3)
                }
            )
            .overlay(alignment: .topTrailing) {
                if game.party != nil {
                    Glyph("antenna", size: 15)
                        .foregroundStyle(Theme.ink)
                        .frame(width: 28, height: 28)
                        .background(Color.white, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
                        .padding(10)
                }
            }
            .padding(.bottom, 6)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("poster-" + game.rawValue)
    }
}

/// A wide card for a game played on everyone's phone.
struct WideGameCard: View {
    let game: PartyGame
    /// Fills its column in the iPad's grid instead of a fixed width.
    var fill = false
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .top, spacing: 12) {
                StickerIcon(name: game.icon, size: 70)
                VStack(alignment: .leading, spacing: 4) {
                    Text(game.title)
                        .font(Theme.rounded(19, .black))
                        .hardShadow(2)
                    Text(game.tagline)
                        .font(Theme.rounded(13, .bold))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text(game.players.uppercased())
                        .font(Theme.rounded(10.5, .black))
                        .opacity(0.85)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .modifier(TileFrame(fill: fill, width: 250, height: 118))
            .padding(14)
            .sticker(LinearGradient(colors: [game.accent, game.accent2], startPoint: .topLeading, endPoint: .bottomTrailing), radius: 24, depth: 6)
            .padding(.bottom, 6)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("wide-" + game.rawValue)
    }
}

/// A home tile's size: fixed on a shelf, or as wide as its column in the iPad's grid.
private struct TileFrame: ViewModifier {
    let fill: Bool
    let width: CGFloat
    let height: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        if fill {
            content.frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        } else {
            content.frame(width: width, height: height, alignment: .topLeading)
        }
    }
}

/// The page for one party game: what it is, how it plays, and the two ways to start it.
struct PartyGameSheet: View {
    @Environment(AppModel.self) private var model
    let game: PartyGame
    let onStart: (Bool) -> Void
    @State private var newName = ""
    @FocusState private var typing: Bool

    private func addName() {
        if model.addPlayer(newName) {
            newName = ""
            PartyFX.play(.pick)
        }
        // Keep the keyboard up while names are still missing.
        typing = model.prefs.names.count < game.minPlayers
    }

    var body: some View {
        let missing = max(0, game.minPlayers - model.prefs.names.count)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(LinearGradient(colors: [game.accent, game.accent2], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(alignment: .topTrailing) {
                            StickerIcon(name: game.icon, size: 130)
                                .bob()
                                .padding(16)
                        }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(game.title)
                            .font(Theme.rounded(36, .black))
                            .hardShadow(3)
                        Text(game.players)
                            .font(Theme.rounded(13, .black))
                            .opacity(0.9)
                    }
                    .padding(20)
                }
                .frame(height: 200)
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.ink, lineWidth: 3.5))
                .padding(.bottom, 4)
                Text(game.tagline)
                    .font(Theme.rounded(18, .heavy))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(1...3, id: \.self) { step in
                        HStack(alignment: .top, spacing: 12) {
                            Text(String(step))
                                .font(Theme.rounded(15, .black))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 28, height: 28)
                                .background(Theme.gold, in: Circle())
                            Text(L("party.\(game.rawValue).how\(step)"))
                                .font(Theme.rounded(15, .semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(16)
                .sticker(Theme.surface2, radius: 20, depth: 4)
                .padding(.bottom, 4)
                if game == .blend {
                    UndercoverSwitch(on: Binding(
                        get: { model.prefs.undercover },
                        set: { model.prefs.undercover = $0 }
                    ))
                }
                StakesCard(text: Binding(
                    get: { model.stakes },
                    set: { model.stakes = $0 }
                ))
                Button {
                    onStart(true)
                } label: {
                    Label(L("party.mode.phones"), glyph: "antenna")
                }
                .buttonStyle(BigButtonStyle.color(game.accent))
                .accessibilityIdentifier("play-phones")
                Text(L("party.mode.phones.detail"))
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    onStart(false)
                } label: {
                    Label(L("party.mode.pass"), glyph: "phone")
                }
                .buttonStyle(missing == 0 ? BigButtonStyle.white : BigButtonStyle.off)
                .disabled(missing > 0)
                .accessibilityIdentifier("play-pass")
                if missing > 0 {
                    // Add the missing names right here instead of sending people back to the home screen.
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("party.mode.pass.add", ["n": String(missing), "game": game.title]))
                            .font(Theme.rounded(15, .heavy))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if !model.prefs.names.isEmpty {
                            Text(model.prefs.names.joined(separator: ", "))
                                .font(Theme.rounded(13, .bold))
                                .foregroundStyle(Theme.ink.opacity(0.7))
                        }
                        HStack(spacing: 8) {
                            TextField(L("home.addPlayer"), text: $newName)
                                .font(Theme.rounded(17, .bold))
                                .foregroundStyle(Theme.ink)
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .focused($typing)
                                .onSubmit(addName)
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .accessibilityIdentifier("sheet-add-name")
                            Button(action: addName) {
                                Glyph("plus", size: 20)
                                    .foregroundStyle(Theme.ink)
                                    .frame(width: 48, height: 48)
                                    .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .accessibilityLabel(L("home.addPlayer"))
                        }
                    }
                    .padding(14)
                    .sticker(Theme.gold, radius: 20, depth: 4)
                } else {
                    Text(L(game.bestOnPhones ? "party.mode.pass.typing" : "party.mode.pass.detail"))
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .padSheet()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.surface)
        .preferredColorScheme(.dark)
    }
}

/// One deck on the home screen: a flat color tile with the deck's sticker on a contrasting disc.
/// A picked tile presses down onto its shadow and gets a white outline.
struct DeckTile: View {
    let deck: DeckInfo
    let file: DeckFile?
    let selected: Bool
    let locked: Bool
    /// In a shelf every tile is the same height.
    var tall = false

    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    private let depth: CGFloat = 6

    private var countKey: String {
        if file?.cards.count == 1 { return "home.cards.one" }
        return deck.mode == .guess ? "home.words" : "home.cards"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DeckIcon(deck: deck, size: 74)
                .padding(.leading, -8)
                .padding(.top, -8)
            Spacer(minLength: 8)
            Text(file?.title ?? deck.id)
                .font(Theme.rounded(20, .black))
                .hardShadow(2)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(file?.tagline ?? "")
                .font(Theme.rounded(12.5, .bold))
                .lineLimit(tall ? 2 : 3)
                .padding(.top, 4)
            Text(L(countKey, ["n": String(file?.cards.count ?? 0)]).uppercased())
                .font(Theme.rounded(11, .heavy))
                .opacity(0.85)
                .padding(.top, 8)
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: tall ? .infinity : nil, alignment: .topLeading)
        .padding(14)
        .background(plate)
        .overlay(alignment: .topTrailing) {
            badge
                .padding(12)
        }
        .offset(y: selected ? depth - 2 : 0)
        .animation(.spring(response: 0.25, dampingFraction: 0.65), value: selected)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var plate: some View {
        ZStack {
            shape.fill(Theme.ink)
                .offset(y: selected ? 2 : depth)
            shape.fill(deck.accent)
                .overlay(alignment: .topLeading) {
                    Circle()
                        .fill(deck.accent2)
                        .frame(width: 150, height: 150)
                        .offset(x: -40, y: -48)
                }
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(deck.accent2.opacity(0.4))
                        .frame(width: 84, height: 84)
                        .offset(x: 34, y: 38)
                }
                .clipShape(shape)
            shape.strokeBorder(selected ? Color.white : Theme.ink, lineWidth: selected ? 4 : 3)
        }
    }

    @ViewBuilder
    private var badge: some View {
        if locked {
            badgeIcon("lock", filled: false)
                .accessibilityLabel(L("home.locked"))
        } else if selected {
            badgeIcon("check", filled: true)
        }
    }

    private func badgeIcon(_ symbol: String, filled: Bool) -> some View {
        Glyph(symbol, size: 15)
            .foregroundStyle(filled ? Theme.ink : Color.white)
            .frame(width: 30, height: 30)
            .background(
                StickerPlate(
                    shape: Circle(),
                    fill: AnyShapeStyle(filled ? Color.white : Theme.ink.opacity(0.55)),
                    depth: 0,
                    line: filled ? 2.5 : 0
                )
            )
    }
}

/// Where the players write their own cards.
struct HouseDeckView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    private var canAdd: Bool {
        model.canAddHouseCard && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        SheetScaffold(title: L("house.title"), tall: true) {
            Text(L("house.hint"))
                .font(Theme.rounded(14, .semibold))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            TextField(
                "",
                text: $text,
                prompt: Text(L("house.placeholder")).foregroundColor(Theme.ink.opacity(0.4)),
                axis: .vertical
            )
            .lineLimit(2...4)
            .font(Theme.rounded(17, .bold))
            .foregroundStyle(Theme.ink)
            .tint(Theme.ink)
            .focused($focused)
            .accessibilityLabel(L("house.field"))
            .padding(14)
            .sticker(Theme.paper, radius: 18, depth: 4)
            .padding(.bottom, 4)
            .onChange(of: text) { _, value in
                if value.count > AppModel.maxHouseCardLength {
                    text = String(value.prefix(AppModel.maxHouseCardLength))
                }
            }
            Button(L("house.add")) {
                add()
            }
            .buttonStyle(canAdd ? BigButtonStyle.deck(ContentStore.houseInfo) : BigButtonStyle.off)
            .disabled(!canAdd)

            Text(
                model.prefs.house.isEmpty
                    ? L("house.empty")
                    : L("house.count", ["n": String(model.prefs.house.count), "max": String(AppModel.maxHouseCards)])
            )
            .font(Theme.rounded(13, .bold))
            .foregroundStyle(Theme.muted)
            .padding(.top, 8)

            ForEach(model.prefs.house.reversed()) { card in
                HStack(alignment: .top, spacing: 10) {
                    Text(card.text)
                        .font(Theme.rounded(15, .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            model.removeHouseCard(card.id)
                        }
                    } label: {
                        Glyph("close", size: 14)
                            .frame(width: 26, height: 26)
                            .background(Color.white.opacity(0.16), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("house.delete"))
                }
                .padding(.leading, 14)
                .padding(.trailing, 10)
                .padding(.vertical, 12)
                .sticker(Theme.surface2, radius: 16, depth: 3, line: 2.5)
                .padding(.bottom, 3)
            }

            Button(L("house.done")) {
                dismiss()
            }
            .buttonStyle(BigButtonStyle.white)
            .accessibilityIdentifier("house-done")
            .padding(.top, 6)
        }
    }

    private func add() {
        if model.addHouseCard(text) {
            text = ""
            model.tap()
        }
    }
}
