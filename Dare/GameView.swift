import SwiftUI
import UIKit

enum GameSheet: Identifiable {
    case scores
    case rule(ActiveRule)
    case howTo

    var id: String {
        switch self {
        case .scores: return "scores"
        case .rule(let rule): return "rule.\(rule.id)"
        case .howTo: return "howto"
        }
    }
}

/// The screen for a game in progress, for all three modes.
struct GameView: View {
    @Environment(AppModel.self) private var model
    let game: GameEngine

    @State private var sheet: GameSheet? = nil
    @State private var picked: Set<Int> = []
    @State private var toast: Toast? = nil
    @State private var toastCount = 0
    @State private var lastRoast: String? = nil
    @State private var bomb = BombPhase.idle
    @State private var bombPulse = false
    @State private var bombTask: Task<Void, Never>? = nil
    /// Taps are ignored until then, so a double tap cannot answer the next player's card.
    @State private var lockedUntil = Date.distantPast
    /// The last move, which decides how the card on screen leaves when the next one is dealt.
    /// A box, because a leaving card keeps the transition it last drew with: the box lets it
    /// read the move that is sending it away.
    @State private var lastMove = CardMoveBox()
    /// What the Host says as the card comes up, when there is something worth saying.
    @State private var hostNote: HostNote? = nil
    /// The highest Heat Up step the Host has announced, so each one is announced once.
    @State private var heatAnnounced = 0
    /// True once the Host has called sudden death, so he calls it once.
    @State private var suddenAnnounced = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.padCanvas) private var pad

    /// How long the buttons rest after a new card, and after the bomb goes off.
    /// Short in the UI tests, which tap quickly.
    private var turnLock: TimeInterval { AppModel.isUITest ? 0.15 : 0.6 }
    private var boomLock: TimeInterval { AppModel.isUITest ? 0.15 : 1.0 }

    /// A Time Bomb card waits, ticks while the phone goes round, then asks who was holding it.
    private enum BombPhase {
        case idle, ticking, boom
    }

    /// The banner that drops in after a move: what happened, and what the game thinks of it.
    private struct Toast: Equatable {
        let title: String
        let roast: String?
        /// The struck player's row of strikes, with the new ones stamped in.
        var marks: Marks? = nil

        struct Marks: Equatable {
            let strikes: Int
            let limit: Int
            let gained: Int

            var firstNew: Int { strikes - gained }

            func isNew(_ index: Int) -> Bool {
                index >= firstNew && index < strikes
            }
        }
    }

    /// The Host's word as a card comes up: a challenge, a player on the edge, the heat going up.
    private struct HostNote: Equatable {
        let text: String
        let mood: HostMood
    }

    private let moveAnimation = Animation.spring(response: 0.35, dampingFraction: 0.82)
    private let twoColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var card: Card { game.current.card }

    /// Buttons take the color of the first chosen deck.
    private var mainDeck: DeckInfo? {
        model.content.info(game.deckIDs.first ?? "")
    }

    /// The card takes the color of the deck it came from. Group cards borrow the main deck's.
    private var cardDeck: DeckInfo? {
        model.content.info(game.current.deckID) ?? mainDeck
    }

    private var cardDeckTitle: String {
        guard let deck = cardDeck else { return "" }
        return model.content.deck(deck.id)?.title ?? ""
    }

    /// Votes and group rules are for the whole table, not one player.
    private var isEveryoneCard: Bool {
        game.isEveryoneCard
    }

    var body: some View {
        Group {
            if pad?.wide == true {
                sideBySide
            } else {
                GeometryReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            topBar
                            header
                            tableStrip
                            cardStack
                                .padding(.vertical, 16)
                            actions
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                        .frame(minHeight: proxy.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .overlay {
            HostEntrance(
                moment: "intro." + entranceKey,
                title: L("home.game." + (entranceKey == "never" ? "never" : "dares")),
                icon: entranceKey == "never" ? "Icon-never" : "Icon-daredevil",
                accent: entranceKey == "never" ? Color(hex: "#F59E0B") : Color(hex: "#FF2D6F"),
                values: ["name": game.players.indices.contains(game.turn) ? game.players[game.turn].name : ""]
            )
        }
        .sheet(item: $sheet) { item in
            sheetContent(item)
        }
        .onAppear {
            Feedback.keepAwake(true)
            showHowToTheFirstTime()
            heatAnnounced = max(heatAnnounced, game.heatTier)
            refreshHostNote(opening: game.turnCount == 0)
        }
        .onDisappear {
            Feedback.keepAwake(false)
            bombTask?.cancel()
            // A fuse that was cut (an iPad turned on its side swaps the layout) goes back to
            // unlit, so the card is never left ticking with nothing to tap.
            if bomb == .ticking {
                bomb = .idle
            }
        }
        .onChange(of: game.turnCount) { _, _ in
            bombTask?.cancel()
            bomb = .idle
            lockedUntil = Date().addingTimeInterval(turnLock)
            refreshHostNote()
        }
    }

    // MARK: The Host and the table

    /// What the Host has to say as a new card comes up: a Host's Challenge, a player one strike from
    /// losing, the heat going up, or a word to open the game. Most turns he keeps quiet.
    private func refreshHostNote(opening: Bool = false) {
        guard game.mode == .strikes, !game.isOver else {
            hostNote = nil
            return
        }
        let name = game.currentPlayer.name
        let tier = game.heatTier
        var next: HostNote? = nil
        var cue: PartyFX.Moment? = nil
        if game.isChallenge {
            next = note("challenge", name, mood: .sideeye)
            cue = .reveal
        } else if game.isSuddenDeath && !suddenAnnounced {
            next = note("sudden", name, mood: .cackle)
            cue = .twist
            suddenAnnounced = true
        } else if !isEveryoneCard && game.danger(game.turn) == .edge {
            next = note("turn.edge", name, mood: .gasp)
            cue = .tick
        } else if tier > heatAnnounced {
            next = note("heat.\(tier)", name, mood: .cackle)
            cue = .reveal
        } else if opening {
            next = note("start", name, mood: .smug)
        }
        heatAnnounced = max(heatAnnounced, tier)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            hostNote = next
        }
        // A beat after the card lands, so the cue does not drown in the move's own sound.
        if next != nil, let cue = cue {
            let turn = game.turnCount
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if game.turnCount == turn {
                    PartyFX.play(cue)
                }
            }
        }
    }

    private func note(_ key: String, _ name: String, mood: HostMood) -> HostNote? {
        guard let text = model.content.line(key, ["name": name], not: hostNote?.text) else { return nil }
        return HostNote(text: text, mood: mood)
    }

    /// Which opening the Host gives: Dares, Never Have I Ever, or questions.
    private var entranceKey: String {
        switch game.mode {
        case .fingers: return "never"
        case .chat: return "chat"
        default: return "dares"
        }
    }

    /// The Host's note under the player's name: his face and one line.
    @ViewBuilder
    private var hostNoteView: some View {
        if let shown = hostNote {
            HStack(alignment: .center, spacing: 8) {
                HostFace(mood: shown.mood, size: 48)
                Text(shown.text)
                    .font(Theme.rounded(13.5, .heavy))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            .sticker(game.isChallenge ? Theme.surface2 : Theme.surface, radius: 16, depth: 3, line: 2.5)
            .padding(.top, 10)
            .id(shown.text)
            .transition(.scale(scale: 0.9, anchor: .leading).combined(with: .opacity))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("game-host-note")
        }
    }

    /// The Host's Challenge, over the player's name: double or nothing.
    private var challengeBanner: some View {
        HStack(spacing: 6) {
            Glyph("flame", size: 15)
            Text(L("game.challenge").uppercased())
                .tracking(0.8)
            Text(L("game.challenge.banner"))
                .opacity(0.75)
        }
        .font(Theme.rounded(12, .black))
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .stickerCapsule(Theme.gold, depth: 2, line: 2)
        .rotationEffect(.degrees(-2))
        .padding(.bottom, 8)
        .transition(.scale(scale: 0.6).combined(with: .opacity))
        .accessibilityElement(children: .combine)
    }

    /// The order players sit in, starting with the player on turn.
    private var seatingFromTurn: [PlayerState] {
        let count = game.players.count
        guard count > 0 else { return [] }
        return (0..<count).map { game.players[(game.turn + $0) % count] }
    }

    /// Everyone's strikes at a glance under the player's name, so the table can see who is close to
    /// losing. Starts with the player on turn. Phones only: an iPad on its side has the standings column.
    @ViewBuilder
    private var tableStrip: some View {
        if game.mode == .strikes && game.players.count > 1 {
            let limit = game.settings.strikeLimit
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(seatingFromTurn) { player in
                        let up = player.id == game.turn && !isEveryoneCard
                        let danger = game.danger(player.id)
                        HStack(spacing: 6) {
                            Text(player.name)
                                .font(Theme.rounded(12, .heavy))
                                .lineLimit(1)
                            StrikeMeter(strikes: player.strikes, limit: limit, danger: danger, width: 34)
                            Text(L("game.strikes.short", ["n": String(player.strikes), "limit": String(limit)]))
                                .font(Theme.rounded(11, .bold))
                                .monospacedDigit()
                                .opacity(0.8)
                        }
                        .foregroundStyle(up ? Theme.ink : .white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .stickerCapsule(chipColor(up: up, danger: danger), depth: 2, line: 2)
                        .padding(.bottom, 2)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, 2)
                .animation(moveAnimation, value: game.turn)
            }
            .padding(.top, 12)
        }
    }

    /// Gold for the player on turn, red for anyone one strike from losing, plain for the rest.
    private func chipColor(up: Bool, danger: Danger) -> Color {
        if up { return Theme.gold }
        if danger == .edge { return Theme.danger }
        return Theme.surface2
    }

    /// The card in play on its pile, with the banner that drops onto it.
    private var cardStack: some View {
        ZStack {
            CardView(card: card, segments: game.segments, deck: cardDeck, deckTitle: cardDeckTitle, pile: false, big: pad != nil, challenge: game.isChallenge)
                .id(game.turnCount)
                // The card leaving stays on top while the next one comes off the pile under it.
                .zIndex(-Double(game.turnCount))
                .transition(cardTransition)
        }
        // The pile stays put while cards fly off it and are dealt from it.
        .background(CardPile(deck: cardDeck))
        // The banner sits on the card, so the next player's name stays readable.
        .overlay(alignment: .top) {
            toastView
                .offset(y: -22)
        }
    }

    /// An iPad on its side: the card fills the left, and whose turn it is, the buttons and
    /// everyone's standing sit in a column on the right, within reach.
    private var sideBySide: some View {
        VStack(spacing: 0) {
            topBar
            HStack(alignment: .top, spacing: 26) {
                cardStack
                    .padding(.top, 10)
                    .padding(.bottom, 18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                GeometryReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            header
                            standings
                                .padding(.top, 18)
                            // The buttons sit at the bottom, where a hand reaches them.
                            Spacer(minLength: 18)
                            actions
                        }
                        .padding(.bottom, 12)
                        .frame(minHeight: proxy.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                .frame(width: 330)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    /// Everyone's strikes or fingers at a glance, the player on turn first. iPad only.
    @ViewBuilder
    private var standings: some View {
        if game.mode == .strikes || game.mode == .fingers {
            let limit = game.settings.strikeLimit
            VStack(alignment: .leading, spacing: 6) {
                Text(L("game.scoreboard").uppercased())
                    .font(Theme.rounded(12, .black))
                    .foregroundStyle(Theme.muted)
                ForEach(game.players) { player in
                    let up = player.id == game.currentPlayer.id && !isEveryoneCard
                    let danger = game.danger(player.id)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(player.name)
                                .font(Theme.rounded(14, .heavy))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Spacer(minLength: 4)
                            if game.mode == .strikes {
                                Text(L("game.strikes", ["n": String(player.strikes), "limit": String(limit)]))
                                    .font(Theme.rounded(12, .bold))
                                    .monospacedDigit()
                                    .opacity(0.8)
                            } else {
                                Text(L("never.fingers", ["n": String(max(player.fingers, 0))]))
                                    .font(Theme.rounded(12, .bold))
                                    .opacity(0.8)
                            }
                        }
                        if game.mode == .strikes {
                            StrikeMeter(strikes: player.strikes, limit: limit, danger: danger)
                        }
                    }
                    .foregroundStyle(up ? Theme.ink : .white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .sticker(chipColor(up: up, danger: danger), radius: 14, depth: 3, line: 2.5)
                    .padding(.bottom, 2)
                    .animation(moveAnimation, value: player.strikes)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// How the card leaves and how the next one arrives. "Did it" flicks the card up and away
    /// with a spin, "Skip" shakes it and drops it, anything else fades it. The next card is dealt
    /// off the pile underneath. Reduce Motion gets a short fade and slide instead.
    private var cardTransition: AnyTransition {
        if AppModel.isUITest {
            return AnyTransition.opacity.animation(.easeOut(duration: 0.12))
        }
        if reduceMotion {
            return .asymmetric(
                insertion: AnyTransition.opacity.combined(with: .offset(y: 8)).animation(.easeOut(duration: 0.2)),
                removal: AnyTransition.opacity.animation(.easeIn(duration: 0.15))
            )
        }
        // The new card starts where the top card of the pile lies, then straightens up,
        // a beat after the old one starts to leave.
        let dealt = AnyTransition.modifier(
            active: CardDeal(y: 6, angle: -2.5, scale: 0.94),
            identity: CardDeal()
        )
        .animation(.spring(response: 0.38, dampingFraction: 0.72).delay(0.1))
        // One clock for every exit. The move in the box picks the path along it.
        let removal = AnyTransition.modifier(
            active: CardExit(progress: 1, box: lastMove),
            identity: CardExit(progress: 0, box: lastMove)
        )
        .animation(.linear(duration: 0.4))
        return .asymmetric(insertion: dealt, removal: removal)
    }

    /// The banner that drops in after a move.
    @ViewBuilder
    private var toastView: some View {
        if let toast = toast {
            VStack(spacing: 2) {
                Text(toast.title)
                    .font(Theme.rounded(17, .black))
                if let roast = toast.roast {
                    HStack(alignment: .center, spacing: 8) {
                        // The Host delivers the roast: he laughs at strikes and has opinions about the rest.
                        HostFace(mood: toast.marks != nil ? .cackle : HostMood.face(for: roast), size: 60)
                            .accessibilityHidden(true)
                        Text(roast)
                            .font(Theme.rounded(14, .bold))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 2)
                }
                if let marks = toast.marks {
                    HStack(spacing: 3) {
                        ForEach(0..<marks.limit, id: \.self) { index in
                            StrikeMark(
                                filled: index < marks.strikes,
                                size: marks.limit > 10 ? 13 : 16,
                                warning: marks.strikes == marks.limit - 1 && index == marks.limit - 1,
                                stampDelay: marks.isNew(index) ? 0.18 + 0.12 * Double(index - marks.firstNew) : nil
                            )
                        }
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 2)
                    // A fresh row for every banner, so each new strike stamps in.
                    .id(toastCount)
                    .accessibilityHidden(true)
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .sticker(Theme.gold, radius: 22, depth: 4)
            .rotationEffect(.degrees(-2))
            .padding(.horizontal, 10)
            .transition(.move(edge: .top).combined(with: .opacity))
            .allowsHitTesting(false)
        }
    }

    /// False for a moment after a new card shows up, so a double tap cannot land on it.
    private var isUnlocked: Bool {
        Date() >= lockedUntil
    }

    /// The how to play sheet opens by itself the first time each kind of game is played.
    private func showHowToTheFirstTime() {
        guard !AppModel.isUITest, game.mode != .guess else { return }
        let key = game.mode.rawValue
        guard !model.prefs.seenHowTo.contains(key) else { return }
        model.prefs.seenHowTo.append(key)
        sheet = .howTo
    }

    // MARK: Top of the screen

    /// Close (scores and the way out) and the stakes on the left, how to play and undo on the right.
    private var topBar: some View {
        HStack(spacing: 8) {
            circleButton(label: L("game.end")) {
                sheet = .scores
            } icon: {
                glyph("Glyph-close")
            }
            // The scoreboard opens from the close button. The UI tests still find it by this name.
            .accessibilityIdentifier("Scoreboard")
            if !model.stakes.isEmpty {
                StakesBadge(text: model.stakes)
            }
            Spacer(minLength: 0)
            if game.mode != .guess {
                circleButton(label: L("howto.button")) {
                    sheet = .howTo
                } icon: {
                    Glyph("question", size: 22)
                }
                .accessibilityIdentifier("game-howto")
            }
            circleButton(label: L("game.undo")) {
                undo()
            } icon: {
                glyph("Glyph-undo")
            }
            .opacity(game.canUndo ? 1 : 0.35)
            .disabled(!game.canUndo)
            .accessibilityIdentifier("game-undo")
        }
        .overlay {
            if game.isSuddenDeath {
                // Everyone is close to losing: the round number gives way to a warning.
                Text(L("game.sudden").uppercased())
                    .font(Theme.rounded(13, .black))
                    .tracking(0.8)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .stickerCapsule(Theme.danger, depth: 2, line: 2)
                    .modifier(EdgePulse(calm: reduceMotion || AppModel.isUITest, low: 0.7))
                    .allowsHitTesting(false)
            } else {
                Text(L("game.round", ["n": String(game.round)]))
                    .font(Theme.rounded(14, .bold))
                    .foregroundStyle(Theme.muted)
                    .allowsHitTesting(false)
            }
        }
        .padding(.bottom, 14)
    }

    private func glyph(_ name: String) -> some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: 18, height: 18)
    }

    private func circleButton<Icon: View>(
        label: String,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        Button(action: action) {
            icon()
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(Theme.surface2), depth: 3, line: 2.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var header: some View {
        switch game.mode {
        case .strikes:
            strikesHeader
        case .fingers:
            Text(L("never.reads", ["name": game.currentPlayer.name]))
                .font(Theme.rounded(26, .black))
                .hardShadow(2)
        case .chat:
            Text(L("chat.first", ["name": game.currentPlayer.name]))
                .font(Theme.rounded(26, .black))
                .hardShadow(2)
        case .guess:
            EmptyView()
        }
    }

    private var strikesHeader: some View {
        let player = game.currentPlayer
        let limit = game.settings.strikeLimit
        return VStack(alignment: .leading, spacing: 0) {
            if game.isChallenge && !isEveryoneCard {
                challengeBanner
            }
            Text(isEveryoneCard ? L("game.everyone") : player.name)
                .font(Theme.rounded(36, .black))
                .hardShadow(3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !isEveryoneCard {
                HStack(spacing: 4) {
                    ForEach(0..<limit, id: \.self) { index in
                        StrikeMark(
                            filled: index < player.strikes,
                            size: limit > 10 ? 17 : 22,
                            // One strike from losing: the last empty slot pulses red.
                            warning: player.strikes == limit - 1 && index == limit - 1,
                            stampsOnFill: true
                        )
                    }
                }
                // A new row for each player, so only a strike on this player stamps in.
                .id(player.id)
                .padding(.top, 10)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
                Text(L("game.strikes", ["n": String(player.strikes), "limit": String(limit)]))
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.muted)
                    .contentTransition(.numericText())
            }
            hostNoteView
            if !game.rules.isEmpty {
                rulesRow
                Text(L("game.rules.hint"))
                    .font(Theme.rounded(12, .semibold))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 4)
            }
        }
    }

    private var rulesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(game.rules) { rule in
                    Button {
                        sheet = .rule(rule)
                    } label: {
                        HStack(spacing: 5) {
                            Text(ownerName(rule))
                                .foregroundStyle(Theme.gold)
                            Text(rule.text)
                                .foregroundStyle(.white)
                        }
                        .font(Theme.rounded(12, .semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .frame(maxWidth: 240, alignment: .leading)
                        .sticker(Theme.surface2, radius: 12, depth: 2, line: 2)
                        .padding(.bottom, 2)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 10)
    }

    private func ownerName(_ rule: ActiveRule) -> String {
        game.players.indices.contains(rule.owner) ? game.players[rule.owner].name : ""
    }

    // MARK: Buttons under the card

    @ViewBuilder
    private var actions: some View {
        switch game.mode {
        case .strikes:
            strikeActions
        case .fingers:
            fingerActions
        case .chat:
            Button(L("chat.next")) {
                guard isUnlocked else { return }
                deal(.other) {
                    withAnimation(moveAnimation) {
                        game.nextQuestion()
                    }
                    model.tap()
                }
            }
            .buttonStyle(BigButtonStyle.deck(mainDeck))
        case .guess:
            // No Peeking has its own screen (GuessView).
            EmptyView()
        }
    }

    @ViewBuilder
    private var strikeActions: some View {
        if card.kind == .vote {
            VStack(spacing: 10) {
                prompt(L("game.vote.prompt"))
                LazyVGrid(columns: twoColumns, spacing: 10) {
                    ForEach(game.players) { player in
                        Button(player.name) {
                            groupResult(player.id)
                        }
                        .buttonStyle(BigButtonStyle.plainCompact)
                    }
                }
                Button(L("game.vote.nobody")) {
                    groupResult(nil)
                }
                .buttonStyle(BigButtonStyle.plainCompact)
            }
        } else if card.kind == .bomb {
            bombActions
        } else if card.kind == .duel {
            VStack(spacing: 10) {
                prompt(L("game.duel.prompt"))
                HStack(spacing: 10) {
                    Button(game.players[game.turn].name) {
                        groupResult(game.turn)
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    Button(game.players[game.otherA].name) {
                        groupResult(game.otherA)
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                }
                Button(L("game.duel.draw")) {
                    groupResult(nil)
                }
                .buttonStyle(BigButtonStyle.plainCompact)
            }
        } else if game.isGroupRule {
            Button(L("game.rule.accept")) {
                guard isUnlocked else { return }
                deal(.other) {
                    withAnimation(moveAnimation) {
                        game.acceptGroupRule()
                    }
                    model.tap()
                }
            }
            .buttonStyle(BigButtonStyle.deck(mainDeck))
        } else {
            VStack(spacing: 10) {
                Button(doneLabel) {
                    did()
                }
                .buttonStyle(BigButtonStyle.deck(mainDeck))
                Button(skipLabel) {
                    skip()
                }
                .buttonStyle(skipStyle)
            }
        }
    }

    /// Skip is red. A red or pink deck already paints "Did it" and "Rule is on" red, so there
    /// Skip turns dark with red lettering and the two buttons never look alike.
    private var skipStyle: BigButtonStyle {
        if looksRed(mainDeck?.accent ?? Theme.danger) {
            return BigButtonStyle(background: AnyShapeStyle(Theme.surface2), foreground: Theme.danger)
        }
        return BigButtonStyle.danger
    }

    private func looksRed(_ color: Color) -> Bool {
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        guard UIColor(color).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else {
            return false
        }
        return saturation > 0.45 && brightness > 0.45 && (hue < 0.07 || hue > 0.85)
    }

    @ViewBuilder
    private var bombActions: some View {
        let strikes = String(GameEngine.bombStrikes)
        switch bomb {
        case .idle:
            VStack(spacing: 10) {
                prompt(L("game.bomb.prompt", ["n": strikes]))
                Button(L("game.bomb.light")) {
                    lightFuse()
                }
                .buttonStyle(BigButtonStyle.danger)
            }
        case .ticking:
            VStack(spacing: 4) {
                StickerIcon(name: "Icon-chaos", size: 104)
                    .scaleEffect(bombPulse ? 1.16 : 0.94)
                    .rotationEffect(.degrees(bombPulse ? 8 : -8))
                    .animation(.spring(response: 0.18, dampingFraction: 0.45), value: bombPulse)
                Text(L("game.bomb.ticking"))
                    .font(Theme.rounded(22, .black))
                    .hardShadow(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 176)
        case .boom:
            VStack(spacing: 10) {
                Text(L("game.bomb.boom"))
                    .font(Theme.rounded(34, .black))
                    .foregroundStyle(.white)
                    .hardShadow(3)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 6)
                    .sticker(Theme.danger, radius: 20, depth: 5)
                    .rotationEffect(.degrees(-4))
                    .padding(.bottom, 4)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                prompt(L("game.bomb.who", ["n": strikes]))
                LazyVGrid(columns: twoColumns, spacing: 10) {
                    ForEach(game.players) { player in
                        Button(player.name) {
                            bombResult(player.id)
                        }
                        .buttonStyle(BigButtonStyle.plainCompact)
                    }
                }
                Button(L("game.bomb.nobody")) {
                    bombResult(nil)
                }
                .buttonStyle(BigButtonStyle.plainCompact)
            }
        }
    }

    private var fingerActions: some View {
        VStack(spacing: 12) {
            prompt(L("never.prompt"))
            LazyVGrid(columns: twoColumns, spacing: 10) {
                ForEach(game.players) { player in
                    Button {
                        if picked.contains(player.id) {
                            picked.remove(player.id)
                        } else {
                            picked.insert(player.id)
                        }
                        model.tap()
                    } label: {
                        personLabel(player, isPicked: picked.contains(player.id))
                    }
                    .buttonStyle(.plain)
                }
            }
            Button(L("never.next")) {
                guard isUnlocked else { return }
                let chosen = picked
                picked = []
                deal(.other) {
                    withAnimation(moveAnimation) {
                        game.resolveNever(haveDone: chosen)
                    }
                    model.tap()
                }
            }
            .buttonStyle(BigButtonStyle.deck(mainDeck))
        }
    }

    private func personLabel(_ player: PlayerState, isPicked: Bool) -> some View {
        let left = max(player.fingers, 0)
        let dots = String(repeating: "●", count: left) + String(repeating: "○", count: max(5 - left, 0))
        return VStack(alignment: .leading, spacing: 3) {
            Text(player.name)
                .font(Theme.rounded(16, .heavy))
                .lineLimit(1)
            Text(dots + "  " + L("never.fingers", ["n": String(left)]))
                .font(Theme.rounded(12, .bold))
                .opacity(0.8)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .sticker(isPicked ? Theme.danger : Theme.surface2, radius: 18, depth: isPicked ? 1 : 5)
        .offset(y: isPicked ? 4 : 0)
        .animation(.easeOut(duration: 0.1), value: isPicked)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private func prompt(_ text: String) -> some View {
        Text(text)
            .font(Theme.rounded(14, .bold))
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }

    private var doneLabel: String {
        if card.kind == .rule { return L("game.rule.accept") }
        let removes = game.strikesRemovedByDoing
        if removes > 1 { return L("game.didChallenge", ["n": String(removes)]) }
        if removes > 0 { return L("game.didHard") }
        return L("game.did")
    }

    private var skipLabel: String {
        let cost = game.skipCost
        return cost == 1 ? L("game.skipOne") : L("game.skip", ["n": String(cost)])
    }

    // MARK: Moves

    /// Makes a move that deals the next card, after noting how the card on screen should leave.
    private func deal(_ move: CardMove, _ change: () -> Void) {
        lastMove.move = move
        change()
    }

    private func did() {
        guard isUnlocked else { return }
        let name = game.currentPlayer.name
        let wasHard = card.level == 3 && card.kind != .rule
        let wasChallenge = game.isChallenge
        deal(.done) {
            var removed = 0
            withAnimation(moveAnimation) {
                removed = game.complete()
            }
            PartyFX.play(.done)
            if wasChallenge {
                // Double or nothing, and they took the double.
                let title = removed > 1
                    ? L("toast.removedMany", ["n": String(removed)])
                    : (removed == 1 ? L("toast.removed") : L("toast.challenge"))
                show(title, roast: roast("challenge.won", name) ?? roast("hard", name))
            } else if removed > 0 {
                show(L("toast.removed"), roast: roast("hard", name))
            } else if wasHard {
                show(L("toast.hard"), roast: roast("hard", name))
            } else if Int.random(in: 0..<3) == 0, let line = roast("did", name) {
                show(L("toast.did"), roast: line)
            }
        }
    }

    private func skip() {
        guard isUnlocked else { return }
        let index = game.turn
        let name = game.currentPlayer.name
        let wasChallenge = game.isChallenge
        deal(.skip) {
            var cost = 0
            withAnimation(moveAnimation) {
                cost = game.skip()
            }
            PartyFX.play(.strike)
            let title = cost == 1 ? L("toast.strike") : L("toast.strikes", ["n": String(cost)])
            let key = isOnTheEdge(index) ? "edge" : (wasChallenge ? "challenge.lost" : "skip")
            show(title, roast: roast(key, name) ?? roast("skip", name), marks: marks(index, gained: cost))
        }
    }

    /// The struck player's strikes for the banner, so the new ones can stamp in where everyone sees them.
    private func marks(_ index: Int, gained: Int) -> Toast.Marks? {
        guard game.mode == .strikes, gained > 0, game.players.indices.contains(index) else { return nil }
        let limit = game.settings.strikeLimit
        let have = min(max(game.players[index].strikes, 0), limit)
        guard have > 0 else { return nil }
        return Toast.Marks(strikes: have, limit: limit, gained: min(gained, have))
    }

    /// One strike away from losing.
    private func isOnTheEdge(_ index: Int) -> Bool {
        guard game.players.indices.contains(index), !game.isOver else { return false }
        return game.players[index].strikes == game.settings.strikeLimit - 1
    }

    /// A random one-liner about what just happened, never the same one twice in a row.
    private func roast(_ key: String, _ name: String) -> String? {
        let line = model.content.line(key, ["name": name], not: lastRoast)
        lastRoast = line ?? lastRoast
        return line
    }

    private func groupResult(_ loser: Int?) {
        guard isUnlocked else { return }
        var name: String?
        if let loser = loser, game.players.indices.contains(loser) {
            name = game.players[loser].name
        }
        deal(.other) {
            withAnimation(moveAnimation) {
                game.resolveGroup(loser: loser)
            }
            if let name = name, let loser = loser {
                PartyFX.play(.strike)
                let key = isOnTheEdge(loser) ? "edge" : "vote"
                show(L("toast.player", ["name": name]), roast: roast(key, name), marks: marks(loser, gained: 1))
            } else {
                model.tap()
            }
        }
    }

    /// Starts the hidden fuse. Nobody sees how long it is; the ticking speeds up as it burns down.
    private func lightFuse() {
        guard isUnlocked else { return }
        let total = AppModel.isUITest ? 1.5 : Double.random(in: 12...32)
        let startedOn = game.turnCount
        model.tap()
        withAnimation(moveAnimation) {
            bomb = .ticking
        }
        bombTask?.cancel()
        bombTask = Task { @MainActor in
            var left = total
            while left > 0 {
                let gap = min(left, 0.16 + 0.74 * (left / total))
                try? await Task.sleep(nanoseconds: UInt64(gap * 1_000_000_000))
                if Task.isCancelled { return }
                left -= gap
                bombPulse.toggle()
                if left > 0 {
                    model.playSound("tick")
                    model.tap()
                }
            }
            guard game.turnCount == startedOn, !game.isOver else { return }
            model.playSound("boom")
            model.warn()
            // Whoever was mid pass gets a second before the name buttons take taps.
            lockedUntil = Date().addingTimeInterval(boomLock)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
                bomb = .boom
            }
        }
    }

    private func bombResult(_ holder: Int?) {
        guard isUnlocked else { return }
        var name: String?
        if let holder = holder, game.players.indices.contains(holder) {
            name = game.players[holder].name
        }
        deal(.other) {
            withAnimation(moveAnimation) {
                game.explode(on: holder)
            }
            if let name = name, let holder = holder {
                PartyFX.play(.strike)
                let title = L("toast.bomb", ["name": name, "n": String(GameEngine.bombStrikes)])
                show(title, roast: roast(isOnTheEdge(holder) ? "edge" : "bomb", name),
                     marks: marks(holder, gained: GameEngine.bombStrikes))
            } else {
                model.tap()
            }
        }
    }

    /// Takes back the last move, after a wrong tap or a double tap.
    private func undo() {
        guard isUnlocked, game.canUndo else { return }
        bombTask?.cancel()
        bomb = .idle
        picked = []
        deal(.other) {
            withAnimation(moveAnimation) {
                game.undo()
            }
            model.tap()
            show(L("toast.undo"))
        }
    }

    private func brokeRule(_ index: Int) {
        sheet = nil
        guard game.players.indices.contains(index) else { return }
        let name = game.players[index].name
        withAnimation(moveAnimation) {
            game.breakRule(by: index)
        }
        PartyFX.play(.strike)
        show(L("toast.player", ["name": name]), roast: roast(isOnTheEdge(index) ? "edge" : "rule", name),
             marks: marks(index, gained: 1))
    }

    private func show(_ title: String, roast: String? = nil, marks: Toast.Marks? = nil) {
        toastCount += 1
        let current = toastCount
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            toast = Toast(title: title, roast: roast, marks: marks)
        }
        // A roast needs longer on screen than a bare "+1 strike".
        let delay: UInt64 = roast == nil ? 1_400_000_000 : 2_600_000_000
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: delay)
            if toastCount == current {
                withAnimation(.easeIn(duration: 0.25)) {
                    toast = nil
                }
            }
        }
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ item: GameSheet) -> some View {
        switch item {
        case .scores:
            ScoreboardSheet(
                game: game,
                onKeep: {
                    sheet = nil
                },
                onEnd: {
                    sheet = nil
                    model.endGame()
                },
                onFinish: {
                    sheet = nil
                    PartyFX.play(.reveal)
                    game.finishNow()
                }
            )
        case .rule(let rule):
            RuleSheet(
                rule: rule,
                players: game.players,
                onBroke: { index in
                    brokeRule(index)
                },
                onCancel: {
                    sheet = nil
                }
            )
        case .howTo:
            HowToSheet(mode: game.mode) {
                sheet = nil
            }
        }
    }
}

/// How a dare game works, in a few numbered steps. Opens by itself the first time, and from "?".
struct HowToSheet: View {
    let mode: GameMode
    let onDone: () -> Void

    /// The string keys of the steps, in order.
    static func steps(_ mode: GameMode) -> [String] {
        switch mode {
        case .strikes: return (1...5).map { "howto.strikes.\($0)" }
        case .fingers: return (1...3).map { "howto.fingers.\($0)" }
        case .chat: return (1...2).map { "howto.chat.\($0)" }
        case .guess: return []
        }
    }

    var body: some View {
        let steps = HowToSheet.steps(mode)
        SheetScaffold(title: L("howto.title")) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(steps.enumerated()), id: \.offset) { item in
                    HStack(alignment: .top, spacing: 12) {
                        Text(String(item.offset + 1))
                            .font(Theme.rounded(15, .black))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 28, height: 28)
                            .background(Theme.gold, in: Circle())
                        Text(L(item.element))
                            .font(Theme.rounded(15, .semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(16)
            .sticker(Theme.surface2, radius: 20, depth: 4)
            .padding(.bottom, 4)
            Button(L("howto.done"), action: onDone)
                .buttonStyle(BigButtonStyle.white)
                .accessibilityIdentifier("howto-done")
        }
    }
}

/// The card itself: where it came from, what it says, and a timer when it needs one.
struct CardView: View {
    let card: Card
    let segments: [TextSegment]
    let deck: DeckInfo?
    let deckTitle: String
    /// Draws two cards from the pile under this one. The game screen draws its own pile instead,
    /// so the pile stays put while cards are dealt off it.
    var pile = true

    /// The iPad's dare game: the card is much bigger than a phone's, so its words grow with it.
    var big = false

    /// A Host's Challenge: the card gets a gold tag and a dashed border, like a coupon nobody wants.
    var challenge = false

    @Environment(AppModel.self) private var model
    @State private var remaining: Int? = nil
    @State private var timerTask: Task<Void, Never>? = nil

    private var accent: Color {
        deck?.accent ?? Theme.danger
    }

    /// The card text, with player names in the deck's color.
    private var cardText: Text {
        var result = Text("")
        for segment in segments {
            let piece = Text(segment.text)
            result = result + (segment.isName ? piece.foregroundColor(accent) : piece)
        }
        return result
    }

    /// Big enough to read across a table. Longer cards step down so they still fit.
    private var textSize: CGFloat {
        let length = segments.reduce(0) { $0 + $1.text.count }
        let size: CGFloat
        if length > 150 {
            size = 27
        } else if length > 110 {
            size = 29
        } else if length > 70 {
            size = 31
        } else {
            size = 34
        }
        return big ? (size * 1.3).rounded() : size
    }

    private var showsKind: Bool {
        card.kind == .rule || card.kind == .vote || card.kind == .duel || card.kind == .truth || card.kind == .bomb
    }

    private let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    if let deck = deck {
                        DeckIcon(deck: deck, size: 20, small: true)
                    }
                    Text(deckTitle)
                }
                .foregroundStyle(.white)
                .padding(.leading, deck == nil ? 10 : 6)
                .padding(.trailing, 10)
                .padding(.vertical, 4)
                .stickerCapsule(accent, depth: 2, line: 2)
                if challenge {
                    // The tag row has room for one more: the challenge takes the kind's place.
                    Text(L("game.challenge"))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .stickerCapsule(Theme.gold, depth: 2, line: 2)
                }
                if let level = card.level {
                    tag(L("level.\(level)"))
                }
                if showsKind && !challenge {
                    tag(L("kind." + card.kind.rawValue))
                }
                Spacer(minLength: 0)
            }
            .font(Theme.rounded(12, .heavy))
            .lineLimit(1)

            cardText
                .font(Theme.rounded(textSize, .heavy))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 14)

            if let seconds = card.seconds {
                Button {
                    startTimer(seconds)
                } label: {
                    Label(timerLabel(seconds), glyph: "timer")
                        .font(Theme.rounded(14, .heavy))
                        .monospacedDigit()
                        .foregroundStyle(remaining == nil ? Theme.ink : Color.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .stickerCapsule(remaining == nil ? Theme.gold : Theme.ink, depth: 3)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 3)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 280, maxHeight: .infinity)
        .background(plate)
        .onDisappear {
            timerTask?.cancel()
        }
    }

    /// A cream card with the deck's sticker faded into one corner, on top of two more cards from the pile.
    private var plate: some View {
        ZStack {
            if pile {
                CardPile(deck: deck)
            }
            shape.fill(Theme.ink)
                .offset(y: 7)
            shape.fill(Theme.paper)
                .overlay(alignment: .bottomTrailing) {
                    if let deck = deck {
                        DeckIcon(deck: deck, size: 170)
                            .opacity(0.18)
                            .offset(x: 34, y: 38)
                    }
                }
                .clipShape(shape)
            shape.strokeBorder(Theme.ink, lineWidth: 3)
            if challenge {
                RoundedRectangle(cornerRadius: 21, style: .continuous)
                    .strokeBorder(Theme.ink.opacity(0.55), style: StrokeStyle(lineWidth: 2.5, dash: [9, 6]))
                    .padding(8)
            }
        }
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
    }

    private func timerLabel(_ seconds: Int) -> String {
        guard let remaining = remaining else {
            return L("game.timer", ["n": String(seconds)])
        }
        return remaining > 0 ? String(remaining) : L("game.timer.done")
    }

    private func startTimer(_ seconds: Int) {
        timerTask?.cancel()
        remaining = seconds
        timerTask = Task { @MainActor in
            var left = seconds
            while left > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                left -= 1
                remaining = left
            }
            model.warn()
        }
    }
}

/// Scores, plus the way out of the game.
struct ScoreboardSheet: View {
    let game: GameEngine
    let onKeep: () -> Void
    let onEnd: () -> Void
    /// Ends the game now with whoever is furthest behind as the loser.
    var onFinish: (() -> Void)? = nil

    private var ranked: [PlayerState] {
        if game.mode == .fingers {
            return game.players.sorted { $0.fingers > $1.fingers }
        }
        return game.players.sorted { $0.strikes < $1.strikes }
    }

    private func score(_ player: PlayerState) -> String {
        if game.mode == .fingers {
            return L("never.fingers", ["n": String(max(player.fingers, 0))])
        }
        return L("game.strikes", ["n": String(player.strikes), "limit": String(game.settings.strikeLimit)])
    }

    var body: some View {
        SheetScaffold(title: L("game.scoreboard")) {
            if game.mode != .chat {
                ForEach(ranked) { player in
                    HStack {
                        Text(player.name)
                            .font(Theme.rounded(16, .heavy))
                        Spacer()
                        Text(score(player))
                            .font(Theme.rounded(14, .bold))
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .sticker(Theme.surface2, radius: 14, depth: 3, line: 2.5)
                    .padding(.bottom, 3)
                }
            }
            Button(L("game.keep"), action: onKeep)
                .buttonStyle(BigButtonStyle.white)
                .padding(.top, 6)
            let behind = game.leadingLosers
            if let onFinish = onFinish, !behind.isEmpty {
                let names = behind.map { game.players[$0].name }
                Button(L(names.count == 1 ? "game.finish.one" : "game.finish.many", ["names": PartyNames.list(names)]), action: onFinish)
                    .buttonStyle(BigButtonStyle.color(Theme.gold))
                    .accessibilityIdentifier("game-finish")
            }
            Button(L("game.end"), action: onEnd)
                .buttonStyle(BigButtonStyle.danger)
        }
    }
}

/// Opens when an active rule is tapped: pick who broke it.
struct RuleSheet: View {
    let rule: ActiveRule
    let players: [PlayerState]
    let onBroke: (Int) -> Void
    let onCancel: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        SheetScaffold(title: L("game.rules")) {
            Text(rule.text)
                .font(Theme.rounded(16, .semibold))
            Text(L("game.rule.broke"))
                .font(Theme.rounded(14, .bold))
                .foregroundStyle(Theme.muted)
                .padding(.top, 6)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(players) { player in
                    Button(player.name) {
                        onBroke(player.id)
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                }
            }
            Button(L("game.rule.cancel"), action: onCancel)
                .buttonStyle(BigButtonStyle.white)
        }
    }
}

/// One slot in a player's row of strikes: empty, or stamped with a red X.
/// A new strike lands like a rubber stamp. The last empty slot can pulse red as a warning.
struct StrikeMark: View {
    let filled: Bool
    var size: CGFloat
    /// One strike from losing: this empty slot pulses red.
    var warning: Bool
    /// Starts empty and stamps in after this many seconds, for a strike that has just been given.
    var stampDelay: Double?
    /// Stamps when the slot fills while on screen. Only for a row that belongs to one player.
    var stampsOnFill: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stamps = 0
    @State private var waiting: Bool

    init(filled: Bool, size: CGFloat = 22, warning: Bool = false, stampDelay: Double? = nil, stampsOnFill: Bool = false) {
        self.filled = filled
        self.size = size
        self.warning = warning
        self.stampDelay = stampDelay
        self.stampsOnFill = stampsOnFill
        _waiting = State(initialValue: filled && stampDelay != nil && !AppModel.isUITest)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        let inked = filled && !waiting
        ZStack {
            shape.fill(inked ? Theme.danger : Theme.ink.opacity(0.45))
            if warning && !inked {
                shape.fill(Theme.danger)
                    .modifier(EdgePulse(calm: reduceMotion || AppModel.isUITest))
            }
            shape.strokeBorder(Theme.ink, lineWidth: 2)
            if inked {
                Glyph("close", size: size * 0.55)
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(inked ? -8 : 0))
        .scaleEffect(inked ? 1.1 : 1)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.3, dampingFraction: 0.5), value: inked)
        .keyframeAnimator(initialValue: StampPose(), trigger: stamps) { content, pose in
            content
                .scaleEffect(pose.scale)
                .rotationEffect(.degrees(pose.angle))
        } keyframes: { _ in
            // Comes down big, squashes a little past its size, settles.
            KeyframeTrack(\StampPose.scale) {
                MoveKeyframe(1.6)
                CubicKeyframe(0.86, duration: 0.13)
                CubicKeyframe(1.08, duration: 0.1)
                CubicKeyframe(1.0, duration: 0.12)
            }
            KeyframeTrack(\StampPose.angle) {
                MoveKeyframe(-16)
                CubicKeyframe(5, duration: 0.13)
                CubicKeyframe(0, duration: 0.22)
            }
        }
        .onChange(of: filled) { old, new in
            if stampsOnFill && new && !old {
                land()
            }
        }
        .onAppear {
            guard waiting, let delay = stampDelay else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                waiting = false
                land()
            }
        }
    }

    /// The stamp itself. Reduce Motion just fades the mark in.
    private func land() {
        guard !reduceMotion, !AppModel.isUITest else { return }
        stamps += 1
    }
}

/// A player's strikes as a bar that fills toward the limit: gold while they are safe,
/// red when they are close to losing.
struct StrikeMeter: View {
    let strikes: Int
    let limit: Int
    var danger: Danger = .safe
    /// A fixed width, or nil to fill the room it is given.
    var width: CGFloat? = nil
    var height: CGFloat = 7

    private var share: CGFloat {
        guard limit > 0 else { return 0 }
        return CGFloat(min(max(strikes, 0), limit)) / CGFloat(limit)
    }

    var body: some View {
        let filled = share
        let tall = height
        Capsule()
            .fill(Theme.ink.opacity(0.45))
            .overlay(alignment: .leading) {
                GeometryReader { box in
                    Capsule()
                        .fill(danger == .safe ? Theme.gold : Theme.danger)
                        .frame(width: filled > 0 ? max(box.size.width * filled, tall) : 0, height: tall)
                }
            }
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 1.5))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? CGFloat.infinity : nil)
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: strikes)
            .accessibilityHidden(true)
    }
}

/// Where a strike stamp is in its landing.
private struct StampPose {
    var scale: Double = 1
    var angle: Double = 0
}

/// A red glow that pulses on and off. Holds still under Reduce Motion.
private struct EdgePulse: ViewModifier {
    let calm: Bool
    /// How far it fades between pulses.
    var low = 0.15

    @ViewBuilder
    func body(content: Content) -> some View {
        if calm {
            content.opacity(max(0.55, low))
        } else {
            content.phaseAnimator([low, 0.9]) { view, level in
                view.opacity(level)
            } animation: { _ in
                .easeInOut(duration: 0.55)
            }
        }
    }
}

/// The two cards waiting under the one in play, in the deck's colors.
private struct CardPile: View {
    let deck: DeckInfo?
    private let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

    var body: some View {
        ZStack {
            shape.fill(deck?.accent2 ?? Theme.surface2)
                .overlay(shape.strokeBorder(Theme.ink, lineWidth: 3))
                .rotationEffect(.degrees(2.5))
                .offset(y: 6)
            shape.fill(deck?.accent ?? Theme.danger)
                .overlay(shape.strokeBorder(Theme.ink, lineWidth: 3))
                .rotationEffect(.degrees(-2.5))
                .offset(y: 4)
        }
        .animation(.easeInOut(duration: 0.3), value: deck?.id)
    }
}

/// What a move does to the card on screen: "Did it" flicks it away, "Skip" drops it.
private enum CardMove {
    case done, skip, other
}

/// Holds the last move for the card that is leaving. A plain class, so the leaving card reads
/// the move as it goes instead of the one it last drew with.
private final class CardMoveBox {
    var move = CardMove.other
}

/// A new card on its way from the pile: moved, turned and a little smaller.
private struct CardDeal: ViewModifier {
    var y: CGFloat = 0
    var angle: Double = 0
    var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .rotationEffect(.degrees(angle))
            .offset(y: y)
    }
}

/// A card leaving. `progress` runs from 0 (in place) to 1 (gone) on a linear clock, and the move
/// in the box picks the path: "Did it" flicks it up and away with a spin, "Skip" shakes it from
/// side to side and drops it off the bottom, anything else fades it out.
private struct CardExit: ViewModifier, Animatable {
    var progress: Double
    let box: CardMoveBox

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    /// The share of a skip spent shaking before the drop.
    private static let shakeShare = 0.35

    private var clamped: Double {
        min(max(progress, 0), 1)
    }

    /// The flick is done in the first 80 percent of the clock, eased in so it whips away.
    private var flick: Double {
        let t = min(clamped / 0.8, 1)
        return t * t
    }

    private var shake: Double {
        let share = CardExit.shakeShare
        guard clamped < share else { return 0 }
        let t = clamped / share
        return sin(t * .pi * 4) * 10 * (1 - t)
    }

    /// How far into the drop, eased in so it falls faster and faster.
    private var fall: Double {
        let share = CardExit.shakeShare
        guard clamped > share else { return 0 }
        let t = (clamped - share) / (1 - share)
        return t * t
    }

    private var x: CGFloat {
        switch box.move {
        case .done: return CGFloat(150 * flick)
        case .skip: return CGFloat(shake)
        case .other: return 0
        }
    }

    private var y: CGFloat {
        switch box.move {
        case .done: return CGFloat(-720 * flick)
        case .skip: return CGFloat(720 * fall)
        case .other: return 0
        }
    }

    private var angle: Double {
        switch box.move {
        case .done: return 18 * flick
        case .skip: return -10 * fall
        case .other: return 0
        }
    }

    private var scale: CGFloat {
        box.move == .done ? CGFloat(1 - 0.08 * flick) : 1
    }

    private var opacity: Double {
        switch box.move {
        case .done: return 1 - flick * flick
        case .skip: return 1 - fall * fall
        case .other: return 1 - min(clamped / 0.5, 1)
        }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .rotationEffect(.degrees(angle))
            .offset(x: x, y: y)
            .opacity(opacity)
    }
}
