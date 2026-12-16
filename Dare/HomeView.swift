import SwiftUI

enum HomeSheet: Identifiable {
    case options
    case paywall
    case house
    case age(String)

    var id: String {
        switch self {
        case .options: return "options"
        case .paywall: return "paywall"
        case .house: return "house"
        case .age(let deckID): return "age." + deckID
        }
    }
}

/// The two kinds of game on the home screen.
enum HomeTab {
    /// The dare decks, Never Have I Ever and the question deck.
    case dares
    /// No Peeking, the forehead guessing game.
    case guess
}

/// The first screen: who is playing and which decks.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var sheet: HomeSheet? = nil
    @State private var tab = HomeTab.dares
    @State private var newName = ""
    @FocusState private var nameFocused: Bool

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                playersSection
                decksSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
        }
        .sheet(item: $sheet) { item in
            sheetContent(item)
                .environment(model)
        }
        .onAppear {
            // Come back to the kind of game that was last picked.
            if model.isGuessSelection {
                tab = .guess
            }
        }
    }

    // MARK: Sections

    private var header: some View {
        VStack(spacing: 4) {
            Image("DareDaddy")
                .resizable()
                .scaledToFit()
                .frame(height: 84)
                .accessibilityLabel("Dare")
            Text(L("app.tagline"))
                .font(Theme.rounded(14, .heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .stickerCapsule(Theme.pink)
                .rotationEffect(.degrees(-2))
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 28)
    }

    private var playersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("home.players"))
                .font(Theme.rounded(24, .black))
                .hardShadow(2)
            FlowLayout(spacing: 8) {
                ForEach(Array(model.prefs.names.enumerated()), id: \.offset) { item in
                    nameChip(item.element, index: item.offset)
                }
                if model.canAddPlayer {
                    addField
                }
            }
        }
        .padding(.bottom, 30)
    }

    private func nameChip(_ name: String, index: Int) -> some View {
        HStack(spacing: 8) {
            Text(name)
                .font(Theme.rounded(16, .bold))
            Button {
                model.removePlayer(at: index)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .heavy))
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
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .heavy))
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

    private var decksSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("home.decks"))
                .font(Theme.rounded(24, .black))
                .hardShadow(2)
            modeSwitch
                .padding(.top, 8)
            Text(L(tab == .guess ? "guess.homeHint" : "home.mixHint"))
                .font(Theme.rounded(14, .medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .padding(.bottom, 10)
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(shownDecks) { deck in
                    Button {
                        tapped(deck)
                    } label: {
                        DeckTile(
                            deck: deck,
                            file: model.content.deck(deck.id),
                            selected: model.isSelected(deck),
                            locked: model.isLocked(deck)
                        )
                    }
                    .buttonStyle(.plain)
                }
                if tab == .dares && !model.prefs.house.isEmpty {
                    Button {
                        tapped(ContentStore.houseInfo)
                    } label: {
                        DeckTile(
                            deck: ContentStore.houseInfo,
                            file: model.content.deck(ContentStore.houseID),
                            selected: model.isSelected(ContentStore.houseInfo),
                            locked: false
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("deck-house")
                }
            }
            if tab == .dares {
                houseRow
                    .padding(.top, 24)
            }
        }
    }

    /// The decks of the kind of game that is showing.
    private var shownDecks: [DeckInfo] {
        model.content.manifest.decks.filter { ($0.mode == .guess) == (tab == .guess) }
    }

    /// Dares on one side, No Peeking on the other.
    private var modeSwitch: some View {
        HStack(spacing: 10) {
            modeButton(.dares, L("home.tab.dares"), badge: nil)
            modeButton(.guess, L("guess.title"), badge: L("home.tab.new"))
        }
    }

    private func modeButton(_ value: HomeTab, _ title: String, badge: String?) -> some View {
        let on = tab == value
        return Button {
            model.tap()
            withAnimation(.easeOut(duration: 0.15)) {
                tab = value
            }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(Theme.rounded(16, .heavy))
                    .lineLimit(1)
                if let badge = badge {
                    Text(badge)
                        .font(Theme.rounded(10, .black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.danger, in: Capsule())
                }
            }
            .foregroundStyle(on ? Theme.ink : Color.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .stickerCapsule(on ? Theme.gold : Theme.surface2, depth: on ? 1 : 4)
            .offset(y: on ? 3 : 0)
            .padding(.bottom, 4)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(value == .guess ? "tab-guess" : "tab-dares")
        .accessibilityAddTraits(on ? .isSelected : [])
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
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .heavy))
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

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button {
                sheet = .options
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(Theme.surface2)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("options.title"))

            Button {
                if model.canPlay {
                    model.tap()
                    model.startGame()
                }
            } label: {
                VStack(spacing: 1) {
                    Text(playLabel)
                    if model.canPlay {
                        Text(selectionSummary)
                            .font(Theme.rounded(12, .semibold))
                            .opacity(0.85)
                            .lineLimit(1)
                    }
                }
            }
            .buttonStyle(model.canPlay ? BigButtonStyle.deck(firstSelectedDeck) : BigButtonStyle.off)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 14)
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
        case .age(let deckID):
            AgeGateView(
                onConfirm: {
                    model.confirmAdult()
                    sheet = nil
                    if let deck = model.content.info(deckID) {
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

/// One deck on the home screen: a flat color tile with the deck's sticker on a contrasting disc.
/// A picked tile presses down onto its shadow and gets a white outline.
struct DeckTile: View {
    let deck: DeckInfo
    let file: DeckFile?
    let selected: Bool
    let locked: Bool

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
                .lineLimit(3)
                .padding(.top, 4)
            Text(L(countKey, ["n": String(file?.cards.count ?? 0)]).uppercased())
                .font(Theme.rounded(11, .heavy))
                .opacity(0.85)
                .padding(.top, 8)
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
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
            badgeIcon("lock.fill", filled: false)
                .accessibilityLabel(L("home.locked"))
        } else if selected {
            badgeIcon("checkmark", filled: true)
        }
    }

    private func badgeIcon(_ symbol: String, filled: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .heavy))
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
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .heavy))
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
