import CoreMotion
import SwiftUI

enum HomeSheet: Identifiable {
    case options
    case paywall
    case house
    case age(String)
    case game(PartyGame)
    case stakes
    case shame
    case heat
    case duo(HomeGame)
    case browse(GameShelf)
    case news
    case scores

    var id: String {
        switch self {
        case .options: return "options"
        case .paywall: return "paywall"
        case .house: return "house"
        case .stakes: return "stakes"
        case .heat: return "heat"
        case .duo(let game): return "duo." + game.rawValue
        case .browse(let shelf): return "browse." + shelf.rawValue
        case .news: return "news"
        case .scores: return "scores"
        case .shame: return "shame"
        case .age(let deckID): return "age." + deckID
        case .game(let game): return "game." + game.rawValue
        }
    }
}

/// A game on the home screen. The deck games open their shelf of decks; the party games open a page.
enum HomeGame: String, CaseIterable, Identifiable {
    case blend, night, doodle, dares, buzz, peek, links, fishbowl, punch, vibe, whosaid, fib, never, sync, mostly, greatminds, lineup, ballpark, blitz, missions, oneclue, kings, spoons, derby, bus, cheat, faceoff, snap, four, showdown, yesno, pairs, boxes, vanish, flip, fuse, pits

    /// Every game Home shows. Horse Race and Ride the Bus are put away: after the first pick
    /// there is nothing left to decide, so they fall flat. Their code stays for a comeback.
    static let allCases: [HomeGame] = [.blend, .night, .doodle, .dares, .buzz, .peek, .links, .fishbowl, .punch, .vibe, .whosaid, .fib, .never, .sync, .mostly, .greatminds, .lineup, .ballpark, .blitz, .missions, .oneclue, .kings, .spoons, .cheat, .faceoff, .snap, .four, .showdown, .yesno, .pairs, .boxes, .vanish, .flip, .fuse, .pits]

    /// A game taken off Home and out of the rooms.
    var isShelved: Bool { party?.isShelved == true }

    var id: String { rawValue }
    var party: PartyGame? { PartyGame(rawValue: rawValue) }

    /// The games in the big carousel at the top.
    static let featured: [HomeGame] = [.greatminds, .blend, .oneclue, .mostly, .missions, .faceoff, .night, .doodle, .buzz, .peek, .links, .dares]

    /// Every game two people can play, the one made for two first.
    static let forTwo: [HomeGame] = [.faceoff, .showdown, .snap, .yesno, .fuse, .pairs, .vanish, .boxes, .four, .flip, .pits, .sync] + allCases.filter { !$0.isDuo && $0 != .sync && ($0.party?.minPlayers ?? 2) <= 2 }

    /// Played by two on this one phone, with no room to open.
    var isDuo: Bool {
        self == .faceoff || self == .snap || self == .four || self == .showdown || self == .yesno || self == .pairs || self == .boxes || self == .vanish || self == .flip || self == .fuse || self == .pits
    }

    var title: String { party?.title ?? L("home.game.\(rawValue)") }
    var tagline: String { party?.tagline ?? L("home.game.\(rawValue).tagline") }

    var kicker: String {
        switch self {
        case .dares, .never: return L("home.kicker.pass")
        case .peek: return L("home.kicker.forehead")
        case .faceoff, .snap, .four, .showdown, .yesno, .pairs, .boxes, .vanish, .flip, .fuse, .pits: return L("home.kicker.two")
        default: return party?.bestOnPhones == true ? L("home.kicker.phones") : L("home.kicker.both")
        }
    }

    /// Played with a deck of cards on the phones. These get their own shelf on Home.
    var isCardGame: Bool {
        switch self {
        case .kings, .spoons, .derby, .bus, .cheat: return true
        default: return false
        }
    }

    /// The games that suit a group of this size, for "Pick for us". Two people get the games made
    /// for two, a bigger group gets the party and card games it has enough players for, and with
    /// fewer than two names on the card anything with a page of its own can come up.
    static func picks(players: Int) -> [HomeGame] {
        let paged = allCases.filter { $0.isDuo || $0.party != nil }
        if players < 2 {
            return paged
        }
        if players == 2 {
            return forTwo.filter { paged.contains($0) }
        }
        return paged.filter { game in
            guard let party = game.party else { return false }
            return party.minPlayers <= players && party.suits(players)
        }
    }

    /// The newest batch of games. They wear a New tag until the next batch arrives.
    static let fresh: Set<HomeGame> = [.greatminds, .lineup, .ballpark, .blitz, .missions, .oneclue]

    var isNew: Bool {
        HomeGame.fresh.contains(self)
    }

    var icon: String {
        switch self {
        case .dares: return "Icon-daredevil"
        case .peek: return "Icon-peek-mix"
        case .never: return "Icon-never"
        case .faceoff, .snap, .four, .showdown, .yesno, .pairs, .boxes, .vanish, .flip, .fuse, .pits: return "Icon-game-" + rawValue
        default: return party?.icon ?? ""
        }
    }

    var accent: Color {
        switch self {
        case .dares: return Color(hex: "#FF2D6F")
        case .peek: return Color(hex: "#F97316")
        case .never: return Color(hex: "#F59E0B")
        case .faceoff: return Color(hex: "#7C3AED")
        case .snap: return Color(hex: "#DC2626")
        case .four: return Color(hex: "#2563EB")
        case .showdown: return Color(hex: "#BE185D")
        case .yesno: return Color(hex: "#15803D")
        case .pairs: return Color(hex: "#A21CAF")
        case .boxes: return Color(hex: "#0F766E")
        case .vanish: return Color(hex: "#C2410C")
        case .flip: return Color(hex: "#4338CA")
        case .fuse: return Color(hex: "#A16207")
        case .pits: return Color(hex: "#475569")
        default: return party?.accent ?? Theme.surface2
        }
    }

    var accent2: Color {
        switch self {
        case .dares: return Color(hex: "#FF8A3D")
        case .peek: return Color(hex: "#FACC15")
        case .never: return Color(hex: "#EF4444")
        case .faceoff: return Color(hex: "#FF2D6F")
        case .snap: return Color(hex: "#F97316")
        case .four: return Color(hex: "#06B6D4")
        case .showdown: return Color(hex: "#F59E0B")
        case .yesno: return Color(hex: "#84CC16")
        case .pairs: return Color(hex: "#F472B6")
        case .boxes: return Color(hex: "#2DD4BF")
        case .vanish: return Color(hex: "#FB923C")
        case .flip: return Color(hex: "#818CF8")
        case .fuse: return Color(hex: "#FACC15")
        case .pits: return Color(hex: "#94A3B8")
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

/// The first screen: a carousel of games, one card for tonight's setup, then each group of games once.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var sheet: HomeSheet? = nil
    @State private var newName = ""
    @State private var hero = 0
    /// The carousel holds still for a while after someone swipes it.
    @State private var heroPausedUntil = Date.distantPast
    /// At Chill and Classic the 18+ decks are tucked away until someone asks to see them.
    @State private var showSpicy = false
    /// The game picked on the All games page: its page opens on top of that one.
    @State private var browsePick: HomeGame? = nil
    /// The badges just earned, while the notice about them is up.
    @State private var badgeToast: [AppModel.Badge] = []
    /// A shelf to scroll to once the All games page has closed.
    @State private var pendingShelf: String? = nil
    @FocusState private var nameFocused: Bool
    /// The iPad canvas: the shelves become grids of big tiles (see PadLayout).
    @Environment(\.padCanvas) private var pad

    /// The one gap between the groups on the page, so it reads as a calm column of sections.
    private static let gap: CGFloat = 32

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
                .onChange(of: pendingShelf) { _, shelf in
                    guard let shelf = shelf else { return }
                    pendingShelf = nil
                    // After the All games page has slid away.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        withAnimation(.easeInOut(duration: 0.45)) {
                            proxy.scrollTo(shelf, anchor: .top)
                        }
                    }
                }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: model.activeSelection.isEmpty)
        .onChange(of: spicyHidden) { _, hidden in
            if hidden { dropHiddenDecks() }
        }
        .onAppear {
            // A group that saved 18+ picks and opens the app already at Chill or Classic loses them too.
            if spicyHidden { dropHiddenDecks() }
            Parallax.shared.start()
            model.watchForRooms()
        }
        .onDisappear {
            Parallax.shared.stop()
            model.stopWatchingForRooms()
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.nearby)
        .task {
            // Home never stays hidden: if the opening moment has not lifted in three seconds,
            // the pieces arrive anyway.
            for _ in 0..<15 where !model.splashDone {
                try? await Task.sleep(for: .milliseconds(200))
            }
            model.splashDone = true
            // After an update: the newest games, once, when Home has settled.
            try? await Task.sleep(for: .milliseconds(900))
            if model.needsNews, sheet == nil {
                model.finishNews()
                sheet = .news
            }
            // Back from a game, or just opened: any badge earned since the last look.
            let earned = model.claimBadges()
            if !earned.isEmpty, sheet == nil, !AppModel.isUITest {
                PartyFX.play(.win)
                withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) {
                    badgeToast = earned
                }
                try? await Task.sleep(for: .milliseconds(4200))
                withAnimation(.easeInOut(duration: 0.3)) {
                    badgeToast = []
                }
            }
        }
        .overlay(alignment: .top) {
            if let badge = badgeToast.first {
                badgeNotice(badge, count: badgeToast.count)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .sheet(item: $sheet) { item in
            sheetContent(item)
                .environment(model)
        }
    }

    /// Tucked-away decks leave tonight's mix too, so nothing 18+ plays by surprise.
    private func dropHiddenDecks() {
        let adult = Set(model.content.manifest.decks.filter(\.adult).map(\.id))
        if model.prefs.selected.contains(where: { adult.contains($0) }) {
            model.prefs.selected.removeAll { adult.contains($0) }
        }
    }

    private func decks(_ include: (DeckInfo) -> Bool) -> [DeckInfo] {
        model.content.manifest.decks.filter { include($0) && !(spicyHidden && $0.adult) }
    }

    /// Chill and Classic keep the 18+ decks off the shelves, unless the group asks for them.
    private var spicyHeat: Bool {
        model.prefs.heat == .chill || model.prefs.heat == .classic
    }

    private var spicyHidden: Bool {
        spicyHeat && !showSpicy
    }

    /// "Show the 18+ decks" (or hide them again), only at Chill and Classic.
    @ViewBuilder
    private var spicyRow: some View {
        let count = model.content.manifest.decks.filter(\.adult).count
        if spicyHeat && count > 0 {
            Button {
                model.tap()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    showSpicy.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    StickerIcon(name: "IconSmall-flame", size: 30)
                    Text(showSpicy ? L("home.spicy.hide") : L("home.spicy.show", ["n": String(count)]))
                        .font(Theme.rounded(15, .heavy))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Glyph(showSpicy ? "eye-off" : "eye", size: 17)
                        .opacity(0.7)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .sticker(Theme.surface2, radius: 18, depth: 3, line: 2.5)
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("home-spicy")
            .padding(.horizontal, 20)
        }
    }

    // MARK: Layout

    /// One long page: the top bar, the carousel, the Tonight card, then each group of games once.
    /// On an iPad on its side, the Tonight card gets its own column on the left and the games
    /// scroll on the right.
    @ViewBuilder
    private func pages(_ proxy: ScrollViewProxy) -> some View {
        if pad?.wide == true {
            sideBySide(proxy)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    topBar
                        .entrance(model.splashDone, 0)
                    nearbyCard
                    heroCarousel(proxy)
                        .entrance(model.splashDone, 1)
                    tonightCard
                        .padding(.top, HomeView.gap)
                        .entrance(model.splashDone, 2)
                    gameSections(proxy)
                        .entrance(model.splashDone, 3)
                }
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
        }
    }

    private func sideBySide(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
                .entrance(model.splashDone, 0)
            nearbyCard
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    tonightCard
                        .padding(.top, 14)
                        .padding(.bottom, 28)
                }
                .frame(width: 370)
                .entrance(model.splashDone, 1)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        heroCarousel(proxy)
                        gameSections(proxy)
                    }
                    .padding(.bottom, 28)
                }
                .entrance(model.splashDone, 2)
            }
        }
        .padding(.top, 6)
    }

    /// Tonight's setup in one card: who's playing on top, then how wild, the loser's punishment
    /// and the big screen as three pills that each open their own sheet.
    private var tonightCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            playersSection
            HStack(alignment: .top, spacing: 10) {
                heatPill
                stakesPill
                TVButton(compact: true)
            }
        }
        .padding(16)
        .sticker(Theme.surface, radius: 26, depth: 5)
        .padding(.bottom, 5)
        .padding(.horizontal, 20)
        .id("players")
    }

    /// Every group of games once, each under its own header, with the same gap between groups.
    @ViewBuilder
    private func gameSections(_ proxy: ScrollViewProxy) -> some View {
        pickRow(proxy)
        favoriteShelf(proxy)
        recentShelf(proxy)
        partyShelf(proxy)
            .padding(.top, HomeView.gap)
        partyShelf(proxy, cards: true)
            .padding(.top, HomeView.gap)
        duoShelf(proxy)
            .padding(.top, HomeView.gap)
        VStack(alignment: .leading, spacing: 14) {
            deckShelf(
                id: "shelf-dares",
                title: L("home.game.dares"),
                hint: L("home.mixHint"),
                accent: HomeGame.dares.accent,
                decks: decks { $0.mode == .strikes },
                house: true
            )
            houseRow
                .padding(.horizontal, 20)
            spicyRow
        }
        .padding(.top, HomeView.gap)
        deckShelf(
            id: "shelf-never",
            title: L("home.shelf.never"),
            hint: L("home.shelf.never.hint"),
            accent: Color(hex: "#38BDF8"),
            decks: decks { $0.mode == .fingers || $0.mode == .chat },
            house: false
        )
        .padding(.top, HomeView.gap)
        deckShelf(
            id: "shelf-peek",
            title: L("home.game.peek"),
            hint: L("guess.homeHint"),
            accent: HomeGame.peek.accent,
            decks: decks { $0.mode == .guess },
            house: false
        )
        .padding(.top, HomeView.gap)
    }

    // MARK: Top

    /// A friend's room is open nearby: one tap and this phone is in it.
    @ViewBuilder
    private var nearbyCard: some View {
        if let room = model.nearby.first {
            let many = model.nearby.count > 1
            Button {
                model.tap()
                model.join(nearby: room)
            } label: {
                HStack(spacing: 12) {
                    Glyph("antenna", size: 24)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Theme.ink.opacity(0.12)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(many ? L("home.nearby.many", ["n": String(model.nearby.count)]) : L("home.nearby.title", ["name": room.host]))
                            .font(Theme.rounded(18, .black))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(L(many ? "home.nearby.pick" : "home.nearby.detail"))
                            .font(Theme.rounded(13, .bold))
                            .opacity(0.75)
                    }
                    Spacer(minLength: 0)
                    Text(L("home.nearby.join"))
                        .font(Theme.rounded(15, .black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(Theme.ink, in: Capsule())
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .sticker(Theme.gold, radius: 22, depth: 5)
            }
            .buttonStyle(.press)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 14)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityIdentifier("home-nearby")
        }
    }

    private var topBar: some View {
        // One slim row: the logo on the left, then Join and the icons together on the right.
        topButtons
            .padding(.horizontal, 20)
            // The iPad's buttons are taller than their row, so they need room to clear the status bar.
            .padding(.top, pad == nil ? 4 : 16)
            .padding(.bottom, 6)
    }

    /// The logo on the left; Join, the Hall of Shame and settings grouped on the right.
    private var topButtons: some View {
        HStack(spacing: 8) {
            // On a phone the logo sits in the middle of the room it has, so the gaps either side
            // match. An iPad has far more room than logo, so there it keeps to the left.
            Image("DareDaddy")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: pad == nil ? 48 : 60)
                .shadow(color: Theme.ink, radius: 0, x: 0, y: 2)
                .padding(.leading, pad == nil ? 0 : 6)
                .frame(maxWidth: .infinity, alignment: pad == nil ? .center : .leading)
                .accessibilityLabel("Dare")
                .accessibilityAddTraits(.isHeader)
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
            .buttonStyle(.press)
            .accessibilityLabel(L("home.join"))
            .accessibilityIdentifier("home-join")
            Button {
                model.tap()
                sheet = .shame
            } label: {
                roundIcon("Icon-shame")
            }
            .buttonStyle(.press)
            .accessibilityLabel(L("shame.title"))
            .accessibilityIdentifier("home-shame")
            Button {
                sheet = .options
            } label: {
                roundIcon("Icon-gear")
            }
            .buttonStyle(.press)
            .accessibilityLabel(L("options.title"))
        }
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

    /// The top of the Tonight card: the names, and a field to add one more.
    private var playersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("home.players"))
                .font(Theme.rounded(20, .black))
                .hardShadow(2)
            Text(L("home.players.hint"))
                .font(Theme.rounded(12.5, .semibold))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 8) {
                ForEach(Array(model.prefs.names.enumerated()), id: \.offset) { item in
                    nameChip(item.element, index: item.offset)
                }
                if model.canAddPlayer {
                    addField
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.6), value: model.prefs.names)
            .padding(.top, 2)
        }
    }

    private func nameChip(_ name: String, index: Int) -> some View {
        HStack(spacing: 8) {
            // The player's color and initial: pink and blue first, as in the games for two.
            Text(String(name.prefix(1)).uppercased())
                .font(Theme.rounded(12, .black))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(AppModel.playerColor(index), in: Circle())
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
                .accessibilityHidden(true)
            Text(name)
                .font(Theme.rounded(16, .bold))
            Button {
                model.removePlayer(at: index)
            } label: {
                Glyph("close", size: 13)
                    .frame(width: 22, height: 22)
                    .background(Theme.ink.opacity(0.12), in: Circle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(L("home.remove", ["name": name]))
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .padding(.vertical, 7)
        .stickerCapsule(Theme.paper)
        .padding(.bottom, 3)
        .transition(.scale(scale: 0.4).combined(with: .opacity))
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
            .buttonStyle(.press)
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

    /// A group's header: one accent bar, the title, and a one-line hint.
    private func shelfHeader(_ title: String, hint: String, accent: Color, all: GameShelf? = nil) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Capsule()
                .fill(accent)
                .frame(width: 5, height: 24)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 8) {
                    Text(title)
                        .font(Theme.rounded(22, .black))
                        .hardShadow(2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if let all = all {
                        seeAll(all)
                    }
                }
                if !hint.isEmpty {
                    Text(hint)
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 20)
    }

    /// Opens the page with every game on it, on this shelf's group.
    private func seeAll(_ shelf: GameShelf) -> some View {
        Button {
            model.tap()
            sheet = .browse(shelf)
        } label: {
            HStack(spacing: 3) {
                Text(L("home.seeAll"))
                    .font(Theme.rounded(13, .black))
                    .lineLimit(1)
                    .fixedSize()
                Glyph("chevron", size: 11)
            }
            .foregroundStyle(.white)
            .padding(.leading, 12)
            .padding(.trailing, 9)
            .frame(height: 28)
            .stickerCapsule(Theme.surface2, depth: 2, line: 2)
            .padding(.bottom, 2)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("see-all-" + shelf.rawValue)
    }

    /// "Can't decide?": opens the page of a game that suits the number of names on the card.
    private func pickRow(_ proxy: ScrollViewProxy) -> some View {
        let count = model.prefs.names.count
        return HStack(spacing: 12) {
            quickTile(
                glyph: "dice",
                title: L("home.pick"),
                hint: count < 2 ? L("home.pick.any") : L("home.pick.for", ["n": String(count)]),
                id: "home-pick"
            ) {
                if let game = model.pickGame() {
                    open(game, proxy)
                }
            }
            // The Scoreboard: what this phone has played most, and who is beating whom.
            quickTile(glyph: "trophy", title: L("home.scores"), hint: L("home.scores.hint"), id: "home-scores") {
                model.tap()
                sheet = .scores
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    /// "Badge earned": drops in from the top of Home, and a tap opens the Scoreboard.
    private func badgeNotice(_ badge: AppModel.Badge, count: Int) -> some View {
        Button {
            model.tap()
            badgeToast = []
            sheet = .scores
        } label: {
            HStack(spacing: 10) {
                BadgeMedal(badge: badge, earned: true, size: 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("badge.earned"))
                        .font(Theme.rounded(11.5, .heavy))
                        .opacity(0.7)
                    Text(count == 1 ? badge.title : L("badge.earned.many", ["n": String(count)]))
                        .font(Theme.rounded(17, .black))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.leading, 9)
            .padding(.trailing, 20)
            .padding(.vertical, 6)
            .stickerCapsule(Theme.paper, depth: 4)
            .padding(.bottom, 4)
        }
        .buttonStyle(.press)
        .padding(.top, 6)
        .accessibilityIdentifier("badge-notice")
    }

    /// One of the two small tiles under the Tonight card.
    private func quickTile(glyph: String, title: String, hint: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Glyph(glyph, size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(Theme.rounded(15, .black))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(hint)
                        .font(Theme.rounded(11.5, .semibold))
                        .opacity(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .sticker(Theme.surface2, radius: 20, depth: 4)
            .padding(.bottom, 4)
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    /// Favorites: the games somebody gave a heart. Hidden until there is one.
    @ViewBuilder
    private func favoriteShelf(_ proxy: ScrollViewProxy) -> some View {
        let games = model.favoriteGames
        if !games.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                shelfHeader(L("home.shelf.favorites"), hint: L("home.shelf.favorites.hint"), accent: Theme.danger)
                if pad != nil {
                    shelfGrid(minimum: 120) {
                        ForEach(games) { game in
                            PosterCard(game: game, fill: true, tag: "fav") {
                                open(game, proxy)
                            }
                        }
                    }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(games) { game in
                                PosterCard(game: game, tag: "fav") {
                                    open(game, proxy)
                                }
                                .shelfMotion()
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .contentMargins(.horizontal, 20, for: .scrollContent)
                    .accessibilityIdentifier("shelf-favorites")
                }
            }
            .padding(.top, HomeView.gap)
            .id("shelf-favorites")
        }
    }

    /// Play again: the games this phone played last, newest first. Hidden until there are two.
    @ViewBuilder
    private func recentShelf(_ proxy: ScrollViewProxy) -> some View {
        let games = model.recentGames
        if games.count >= 2 {
            VStack(alignment: .leading, spacing: 12) {
                shelfHeader(L("home.shelf.recent"), hint: L("home.shelf.recent.hint"), accent: Theme.success)
                if pad != nil {
                    shelfGrid(minimum: 120) {
                        ForEach(games) { game in
                            PosterCard(game: game, fill: true, tag: "recent") {
                                open(game, proxy)
                            }
                        }
                    }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(games) { game in
                                PosterCard(game: game, tag: "recent") {
                                    open(game, proxy)
                                }
                                .shelfMotion()
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .contentMargins(.horizontal, 20, for: .scrollContent)
                    .accessibilityIdentifier("shelf-recent")
                }
            }
            .padding(.top, HomeView.gap)
            .id("shelf-recent")
        }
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

    /// Every party game once, as a poster that opens its page: a strip on a phone, a grid on an iPad.
    /// The card games get a shelf of their own under the party games.
    private func partyShelf(_ proxy: ScrollViewProxy, cards: Bool = false) -> some View {
        // In Sync is made for two, so it lives on the shelf for two.
        let games = HomeGame.allCases.filter { $0.party != nil && $0.isCardGame == cards && $0 != .sync }
        let shelf = cards ? "shelf-cards" : "shelf-party"
        return VStack(alignment: .leading, spacing: 12) {
            shelfHeader(L(cards ? "home.shelf.cards" : "home.shelf.party"), hint: L(cards ? "home.shelf.cards.hint" : "home.shelf.party.hint"), accent: cards ? Color(hex: "#F43F5E") : Theme.gold, all: cards ? .cards : .party)
            if pad != nil {
                shelfGrid(minimum: 120) {
                    ForEach(games) { game in
                        PosterCard(game: game, fill: true) {
                            open(game, proxy)
                        }
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(games) { game in
                            PosterCard(game: game) {
                                open(game, proxy)
                            }
                            .shelfMotion()
                        }
                    }
                    .padding(.vertical, 4)
                }
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .accessibilityIdentifier(shelf)
            }
        }
        .id(shelf)
    }

    /// Just the two of us: every game that works with two players, Face Off first.
    private func duoShelf(_ proxy: ScrollViewProxy) -> some View {
        let games = HomeGame.forTwo
        return VStack(alignment: .leading, spacing: 12) {
            shelfHeader(L("home.shelf.two"), hint: L("home.shelf.two.hint"), accent: HomeGame.faceoff.accent2, all: .two)
            if pad != nil {
                shelfGrid(minimum: 120) {
                    ForEach(games) { game in
                        PosterCard(game: game, fill: true, tag: "duo") {
                            open(game, proxy)
                        }
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(games) { game in
                            PosterCard(game: game, tag: "duo") {
                                open(game, proxy)
                            }
                            .shelfMotion()
                        }
                    }
                    .padding(.vertical, 4)
                }
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .accessibilityIdentifier("shelf-two")
            }
        }
        .id("shelf-two")
    }

    @ViewBuilder
    private func deckShelf(id: String, title: String, hint: String, accent: Color, decks: [DeckInfo], house: Bool) -> some View {
        if pad != nil {
            VStack(alignment: .leading, spacing: 12) {
                shelfHeader(title, hint: hint, accent: accent)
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
            .id(id)
        } else {
            phoneDeckShelf(id: id, title: title, hint: hint, accent: accent, decks: decks, house: house)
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
        .buttonStyle(.press)
        .frame(height: 224)
    }

    private func phoneDeckShelf(id: String, title: String, hint: String, accent: Color, decks: [DeckInfo], house: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            shelfHeader(title, hint: hint, accent: accent)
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
                        .buttonStyle(.press)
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
                        .buttonStyle(.press)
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
        .id(id)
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
        .buttonStyle(.press)
        .accessibilityIdentifier("house-row")
    }

    /// How wild tonight gets, one setting for every game: the pill shows it, its sheet changes it.
    private var heatPill: some View {
        let heat = model.prefs.heat
        return Button {
            model.tap()
            sheet = .heat
        } label: {
            HomePill(
                icon: "Icon-heat-" + heat.rawValue,
                title: L("home.pill.heat"),
                value: L("heat." + heat.rawValue)
            )
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("heat-pill")
    }

    /// A heat picked in the heat sheet. Wild asks the age question first, as it always has.
    private func pickHeat(_ heat: Heat) {
        switch model.setHeat(heat) {
        case .changed:
            model.tap()
        case .needsAgeCheck:
            sheet = .age(HomeView.wildHeatID)
        case .needsPurchase:
            break
        }
    }

    /// Stands in for a deck id when the age check is for Wild heat.
    static let wildHeatID = "heat.wild"

    /// Tonight's stakes, for every game: tap to set what the loser has to do.
    private var stakesPill: some View {
        Button {
            model.tap()
            sheet = .stakes
        } label: {
            HomePill(
                icon: "Icon-skull",
                title: L("home.pill.stakes"),
                value: model.stakes.isEmpty ? L("home.pill.stakes.none") : model.stakes
            )
        }
        .buttonStyle(.press)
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
        if game.isDuo {
            sheet = .duo(game)
        } else if let party = game.party {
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
        case .heat:
            HeatSheet { heat in
                pickHeat(heat)
            }
        case .shame:
            HallOfShameView()
        case .browse(let shelf):
            AllGamesView(shelf: shelf) { game in
                model.tap()
                if game.isDuo || game.party != nil {
                    browsePick = game
                } else {
                    // A deck game: back to Home, at its shelf of decks.
                    sheet = nil
                    pendingShelf = game.shelf
                }
            }
            .sheet(item: $browsePick) { game in
                pickedPage(game)
                    .environment(model)
            }
        case .scores:
            ScoreboardView {
                sheet = nil
            }
        case .news:
            WhatsNewView(onOpen: { game in
                model.tap()
                browsePick = game
            }, onDone: {
                sheet = nil
            })
            .sheet(item: $browsePick) { game in
                pickedPage(game)
                    .environment(model)
            }
        case .duo(let game):
            FaceOffSheet(game: game) { names in
                sheet = nil
                model.tap()
                model.startDuo(game, names: names)
            }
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

extension HomeView {
    /// The page of a game picked on the All games page. Starting it closes both pages.
    @ViewBuilder
    fileprivate func pickedPage(_ game: HomeGame) -> some View {
        if game.isDuo {
            FaceOffSheet(game: game) { names in
                browsePick = nil
                sheet = nil
                model.tap()
                model.startDuo(game, names: names)
            }
        } else if let party = game.party {
            PartyGameSheet(game: party) { phones in
                browsePick = nil
                sheet = nil
                model.tap()
                model.startParty(party, phones: phones)
            }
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
        modifier(BobMotion(amount: amount))
    }
}

/// The slow bob the stickers do. It holds still for people who switched on Reduce Motion.
private struct BobMotion: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let amount: CGFloat

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.phaseAnimator([false, true]) { view, up in
                view
                    .offset(y: up ? -amount : amount * 0.6)
                    .rotationEffect(.degrees(up ? 4 : -3))
            } animation: { _ in
                .easeInOut(duration: 1.6)
            }
            .modifier(TiltShift(reach: amount * 1.7))
        }
    }
}

/// How the phone is being held, for the small shift the big stickers make as it tilts. It runs
/// while Home is up, on a phone, and never in the screenshot tests.
@Observable
final class Parallax {
    static let shared = Parallax()
    /// Side to side, and toward or away from you: each from -1 to 1, smoothed.
    private(set) var x = 0.0
    private(set) var y = 0.0
    @ObservationIgnored private let manager = CMMotionManager()

    func start() {
        guard !AppModel.isUITest, !PadCanvas.isPad, manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self = self, let gravity = motion?.gravity else { return }
            // A phone in the hand leans back a little: that counts as level.
            let wantX = max(-1, min(1, gravity.x * 2.2))
            let wantY = max(-1, min(1, (gravity.y + 0.7) * 2.2))
            let nextX = self.x + (wantX - self.x) * 0.18
            let nextY = self.y + (wantY - self.y) * 0.18
            // Only a real change is published, not thirty identical readings a second.
            if abs(nextX - self.x) > 0.004 || abs(nextY - self.y) > 0.004 {
                self.x = nextX
                self.y = nextY
            }
        }
    }

    func stop() {
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
        }
        x = 0
        y = 0
    }
}

/// Slides its view a few points with the tilt of the phone. A negative reach slides it the other
/// way, which puts it behind whatever slides the usual way.
private struct TiltShift: ViewModifier {
    let reach: CGFloat

    func body(content: Content) -> some View {
        content.offset(
            x: CGFloat(Parallax.shared.x) * reach,
            y: CGFloat(-Parallax.shared.y) * reach * 0.7
        )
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
                            .modifier(TiltShift(reach: -9))
                            .allowsHitTesting(false)
                    }
                    .overlay(alignment: .bottomLeading) {
                        Circle()
                            .fill(game.accent2.opacity(0.35))
                            .frame(width: big ? 210 : 150, height: big ? 210 : 150)
                            .offset(x: big ? -70 : -50, y: big ? 96 : 70)
                            .allowsHitTesting(false)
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
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hero-" + game.rawValue)
    }
}

/// A tall poster for one game, in the party games shelf.
struct PosterCard: View {
    @Environment(AppModel.self) private var model
    let game: HomeGame
    /// Fills its column in the iPad's grid instead of a fixed width.
    var fill = false
    /// The start of its test name. A game on two shelves needs a different one on each.
    var tag = "poster"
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
                            // Clipping only hides the part of the blob above the card. Without
                            // this it still took taps up there, over whatever sits above a poster.
                            Circle()
                                .fill(game.accent2)
                                .frame(width: 190, height: 190)
                                .offset(y: -96)
                                .allowsHitTesting(false)
                        }
                        .clipShape(shape)
                    shape.strokeBorder(Theme.ink, lineWidth: 3)
                }
            )
            .contentShape(shape)
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 5) {
                    if model.isFavorite(game) {
                        Glyph("heart-fill", size: 12)
                            .foregroundStyle(Theme.danger)
                            .frame(width: 22, height: 22)
                            .background(.white, in: Circle())
                            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
                    }
                    if game.isNew {
                        Text(L("home.tab.new"))
                            .font(Theme.rounded(10, .black))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Theme.danger, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
                            .pulse()
                    }
                }
                .padding(9)
            }
            .padding(.bottom, 6)
        }
        .buttonStyle(.press)
        .accessibilityValue(model.isFavorite(game) ? L("fav.is") : "")
        .contextMenu {
            Button(L(model.isFavorite(game) ? "fav.remove" : "fav.add")) {
                model.toggleFavorite(game)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(tag + "-" + game.rawValue)
    }
}

/// The heart on a game's page. A game with a heart sits on the Favorites shelf on Home.
struct FavoriteButton: View {
    @Environment(AppModel.self) private var model
    let game: HomeGame
    /// True for a moment after a tap: the heart swells and settles.
    @State private var pop = false

    var body: some View {
        let on = model.isFavorite(game)
        Button {
            model.tap()
            model.toggleFavorite(game)
            pop = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                pop = false
            }
        } label: {
            Glyph(on ? "heart-fill" : "heart", size: 22)
                .foregroundStyle(on ? Theme.danger : Theme.ink)
                .scaleEffect(pop ? 1.45 : 1)
                .animation(.spring(response: 0.26, dampingFraction: 0.42), value: pop)
                .frame(width: 44, height: 44)
                .background(.white, in: Circle())
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 3))
        }
        .buttonStyle(.press)
        .accessibilityLabel(L(on ? "fav.remove" : "fav.add"))
        .accessibilityIdentifier("favorite-" + game.rawValue)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One of the three settings in the Tonight card: a sticker, what it is, and what it is set to.
/// The big screen pill (TVButton's compact style) uses it too, so all three match.
struct HomePill: View {
    let icon: String
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            StickerIcon(name: icon, size: 38)
                .padding(.bottom, 2)
            Text(title.uppercased())
                .font(Theme.rounded(10.5, .black))
                .opacity(0.65)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(value)
                .font(Theme.rounded(14, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .padding(.vertical, 10)
        .sticker(Theme.surface2, radius: 18, depth: 4, line: 2.5)
        .padding(.bottom, 4)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// How wild tonight gets, opened from the Heat pill. The same four choices and their details
/// as before; picking Wild for the first time still asks the age question.
private struct HeatSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onPick: (Heat) -> Void

    var body: some View {
        SheetScaffold(title: L("home.heat")) {
            HeatPicker(heat: model.prefs.heat, onPick: onPick)
                .accessibilityIdentifier("heat-section")
            Button(L("home.heat.done")) {
                dismiss()
            }
            .buttonStyle(BigButtonStyle.white)
            .accessibilityIdentifier("heat-done")
            .padding(.top, 8)
        }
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
                .overlay(alignment: .topLeading) {
                    if let home = HomeGame(rawValue: game.rawValue) {
                        FavoriteButton(game: home)
                            .padding(12)
                    }
                }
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
                .shine()
                .accessibilityIdentifier("play-phones")
                Text(L("party.mode.phones.detail"))
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if game.canPass {
                Button {
                    onStart(false)
                } label: {
                    Label(L("party.mode.pass"), glyph: "phone")
                }
                .buttonStyle(missing == 0 ? BigButtonStyle.white : BigButtonStyle.off)
                .disabled(missing > 0)
                .accessibilityIdentifier("play-pass")
                }
                if missing > 0 && game.canPass {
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
                        .allowsHitTesting(false)
                }
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(deck.accent2.opacity(0.4))
                        .frame(width: 84, height: 84)
                        .offset(x: 34, y: 38)
                        .allowsHitTesting(false)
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
                    .buttonStyle(.press)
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
