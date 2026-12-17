import SwiftUI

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
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    topBar
                    header
                    CardView(card: card, segments: game.segments, deck: cardDeck, deckTitle: cardDeckTitle)
                        .id(game.turnCount)
                        .transition(
                            .asymmetric(
                                insertion: .scale(scale: 0.94).combined(with: .opacity),
                                removal: .opacity
                            )
                        )
                        // The banner sits on the card, so the next player's name stays readable.
                        .overlay(alignment: .top) {
                            toastView
                                .offset(y: -22)
                        }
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
        .sheet(item: $sheet) { item in
            sheetContent(item)
        }
        .onAppear {
            Feedback.keepAwake(true)
            showHowToTheFirstTime()
        }
        .onDisappear {
            Feedback.keepAwake(false)
            bombTask?.cancel()
        }
        .onChange(of: game.turnCount) { _, _ in
            bombTask?.cancel()
            bomb = .idle
            lockedUntil = Date().addingTimeInterval(turnLock)
        }
    }

    /// The banner that drops in after a move.
    @ViewBuilder
    private var toastView: some View {
        if let toast = toast {
            VStack(spacing: 2) {
                Text(toast.title)
                    .font(Theme.rounded(17, .black))
                if let roast = toast.roast {
                    Text(roast)
                        .font(Theme.rounded(14, .bold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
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
            Text(L("game.round", ["n": String(game.round)]))
                .font(Theme.rounded(14, .bold))
                .foregroundStyle(Theme.muted)
                .allowsHitTesting(false)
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
            Text(isEveryoneCard ? L("game.everyone") : player.name)
                .font(Theme.rounded(36, .black))
                .hardShadow(3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !isEveryoneCard {
                HStack(spacing: 4) {
                    ForEach(0..<limit, id: \.self) { index in
                        StrikeMark(filled: index < player.strikes, size: limit > 10 ? 17 : 22)
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
                Text(L("game.strikes", ["n": String(player.strikes), "limit": String(limit)]))
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.muted)
            }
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
                withAnimation(moveAnimation) {
                    game.nextQuestion()
                }
                model.tap()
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
                withAnimation(moveAnimation) {
                    game.acceptGroupRule()
                }
                model.tap()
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
                .buttonStyle(BigButtonStyle.danger)
            }
        }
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
                withAnimation(moveAnimation) {
                    game.resolveNever(haveDone: chosen)
                }
                model.tap()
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
        if game.completingRemovesStrike { return L("game.didHard") }
        return L("game.did")
    }

    private var skipLabel: String {
        let cost = game.skipCost
        return cost == 1 ? L("game.skipOne") : L("game.skip", ["n": String(cost)])
    }

    // MARK: Moves

    private func did() {
        guard isUnlocked else { return }
        let name = game.currentPlayer.name
        let wasHard = card.level == 3 && card.kind != .rule
        var removed = 0
        withAnimation(moveAnimation) {
            removed = game.complete()
        }
        model.tap()
        if removed > 0 {
            show(L("toast.removed"), roast: roast("hard", name))
        } else if wasHard {
            show(L("toast.hard"), roast: roast("hard", name))
        } else if Int.random(in: 0..<3) == 0, let line = roast("did", name) {
            show(L("toast.did"), roast: line)
        }
    }

    private func skip() {
        guard isUnlocked else { return }
        let index = game.turn
        let name = game.currentPlayer.name
        var cost = 0
        withAnimation(moveAnimation) {
            cost = game.skip()
        }
        model.warn()
        let title = cost == 1 ? L("toast.strike") : L("toast.strikes", ["n": String(cost)])
        show(title, roast: roast(isOnTheEdge(index) ? "edge" : "skip", name))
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
        withAnimation(moveAnimation) {
            game.resolveGroup(loser: loser)
        }
        model.tap()
        if let name = name {
            let key = loser.map(isOnTheEdge) == true ? "edge" : "vote"
            show(L("toast.player", ["name": name]), roast: roast(key, name))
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
        withAnimation(moveAnimation) {
            game.explode(on: holder)
        }
        model.tap()
        if let name = name, let holder = holder {
            let title = L("toast.bomb", ["name": name, "n": String(GameEngine.bombStrikes)])
            show(title, roast: roast(isOnTheEdge(holder) ? "edge" : "bomb", name))
        }
    }

    /// Takes back the last move, after a wrong tap or a double tap.
    private func undo() {
        guard isUnlocked, game.canUndo else { return }
        bombTask?.cancel()
        bomb = .idle
        picked = []
        withAnimation(moveAnimation) {
            game.undo()
        }
        model.tap()
        show(L("toast.undo"))
    }

    private func brokeRule(_ index: Int) {
        sheet = nil
        guard game.players.indices.contains(index) else { return }
        let name = game.players[index].name
        withAnimation(moveAnimation) {
            game.breakRule(by: index)
        }
        model.warn()
        show(L("toast.player", ["name": name]), roast: roast(isOnTheEdge(index) ? "edge" : "rule", name))
    }

    private func show(_ title: String, roast: String? = nil) {
        toastCount += 1
        let current = toastCount
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            toast = Toast(title: title, roast: roast)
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
        case .strikes: return (1...4).map { "howto.strikes.\($0)" }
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

    private var textSize: CGFloat {
        let length = segments.reduce(0) { $0 + $1.text.count }
        if length > 150 { return 21 }
        if length > 110 { return 23 }
        return 27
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
                if let level = card.level {
                    tag(L("level.\(level)"))
                }
                if showsKind {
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
            shape.fill(Theme.surface2)
                .overlay(shape.strokeBorder(Theme.ink, lineWidth: 3))
                .rotationEffect(.degrees(2.5))
                .offset(y: 6)
            shape.fill(accent)
                .overlay(shape.strokeBorder(Theme.ink, lineWidth: 3))
                .rotationEffect(.degrees(-2.5))
                .offset(y: 4)
            shape.fill(Theme.ink)
                .offset(y: 7)
            shape.fill(Theme.paper)
                .overlay(alignment: .bottomTrailing) {
                    if let deck = deck {
                        DeckIcon(deck: deck, size: 170)
                            .opacity(0.13)
                            .offset(x: 34, y: 38)
                    }
                }
                .clipShape(shape)
            shape.strokeBorder(Theme.ink, lineWidth: 3)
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
struct StrikeMark: View {
    let filled: Bool
    var size: CGFloat = 22

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        ZStack {
            shape.fill(filled ? Theme.danger : Theme.ink.opacity(0.45))
            shape.strokeBorder(Theme.ink, lineWidth: 2)
            if filled {
                Glyph("close", size: size * 0.55)
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(filled ? -8 : 0))
        .scaleEffect(filled ? 1.1 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.5), value: filled)
    }
}
