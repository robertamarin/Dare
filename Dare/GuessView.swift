import CoreMotion
import StoreKit
import SwiftUI

/// Feeds the phone's motion sensor into a TiltReading.
@Observable
final class TiltSensor {
    private(set) var reading = TiltReading()
    /// False on a device with no motion sensor (and in the simulator). The game then shows buttons.
    let available: Bool
    @ObservationIgnored private let manager: CMMotionManager

    init() {
        let manager = CMMotionManager()
        self.manager = manager
        self.available = manager.isDeviceMotionAvailable
    }

    func start() {
        guard available, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self = self, let gravity = motion?.gravity else { return }
            var next = self.reading
            next.update(x: gravity.x, z: gravity.z)
            // Only a real change is published, not thirty identical readings a second.
            if next != self.reading {
                self.reading = next
            }
        }
    }

    func stop() {
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
        }
    }
}

/// No Peeking, from the handover to the final scores.
/// The handover, the turn summary and the scores are ordinary upright screens. While a word is
/// up, the screen is drawn on its side and fills the display, because the phone is on a forehead.
struct GuessView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.requestReview) private var requestReview
    let game: GuessGame

    /// What the sideways part of a turn is doing.
    private enum Stage: Equatable {
        /// Not sideways: one of the upright screens is showing.
        case upright
        /// Waiting for the phone to reach a forehead.
        case placing
        case countdown(Int)
        case live
    }

    private enum Flash: Equatable {
        case correct, pass
    }

    @State private var sensor = TiltSensor()
    @State private var stage = Stage.upright
    @State private var remaining = GuessView.turnLength
    @State private var flash: Flash? = nil
    /// True for the first moment of a flash, so a quick answer is still seen.
    @State private var flashHeld = false
    @State private var clock: Task<Void, Never>? = nil
    @State private var confirmEnd = false
    @State private var forfeit: String? = nil
    @State private var crowned = false

    /// The walkthrough plays short turns.
    private static var turnLength: Int {
        AppModel.isUITest ? 10 : GuessGame.turnSeconds
    }

    private var forfeitKeys: [String] {
        model.forfeitKeys(adult: game.deck.adult)
    }

    var body: some View {
        ZStack {
            if stage == .upright {
                // On an iPad the upright screens are scaled up to fill it (see PadLayout).
                // The sideways board already fills the display, so it stays as it is.
                uprightScreen
                    .frame(maxWidth: 700)
                    .padCanvas()
                    .transition(.opacity)
            } else {
                sidewaysScreen
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: stage)
        .onAppear {
            Feedback.keepAwake(true)
            sensor.start()
        }
        .onDisappear {
            Feedback.keepAwake(false)
            sensor.stop()
            clock?.cancel()
        }
        .onChange(of: sensor.reading.lean) { _, lean in
            leaned(lean)
        }
        .onChange(of: sensor.reading.onForehead) { _, there in
            if there {
                beginCountdown()
            }
        }
        .onChange(of: game.phase) { _, phase in
            if phase == .over {
                model.playSound("Start")
                model.cheer()
                model.gameFinished(model.nightResult(for: game))
                crowned = true
            } else {
                crowned = false
            }
        }
        .confirmationDialog(L("guess.end.title"), isPresented: $confirmEnd, titleVisibility: .visible) {
            Button(L("guess.end.confirm"), role: .destructive) {
                model.endGame()
            }
            Button(L("guess.end.cancel"), role: .cancel) {}
        }
    }

    // MARK: Upright screens

    @ViewBuilder
    private var uprightScreen: some View {
        switch game.phase {
        case .ready, .playing:
            readyScreen
        case .summary:
            summaryScreen
        case .over:
            overScreen
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                confirmEnd = true
            } label: {
                Glyph("close", size: 19)
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(Theme.surface2), depth: 3, line: 2.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("game.end"))
            Spacer()
            Text(L("guess.round", ["n": String(game.lap)]))
                .font(Theme.rounded(14, .bold))
                .foregroundStyle(Theme.muted)
            Spacer()
            if model.stakes.isEmpty {
                Color.clear.frame(width: 42, height: 42)
            } else {
                StakesBadge(text: model.stakes)
            }
        }
    }

    private func scrolling<Content: View>(@ViewBuilder _ content: @escaping () -> Content) -> some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    content()
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    /// The phone is on its way to the next player.
    private var readyScreen: some View {
        scrolling {
            topBar
            Spacer(minLength: 12)
            DeckIcon(deck: game.deck, size: 112)
            Text(game.title)
                .font(Theme.rounded(14, .heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .stickerCapsule(Theme.gold)
                .rotationEffect(.degrees(-3))
            Text(L("guess.ready.name", ["name": game.currentPlayer.name]))
                .font(Theme.rounded(40, .black))
                .hardShadow(4)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .padding(.top, 14)
            Text(game.hint)
                .font(Theme.rounded(16, .bold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 14) {
                step("phone", L("guess.step.hold"))
                if sensor.available {
                    step("down", L("guess.step.down"))
                    step("up", L("guess.step.up"))
                } else {
                    step("tap", L("guess.noTilt"))
                }
                step("timer", L("guess.step.time", ["n": String(GuessView.turnLength)]))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .sticker(Theme.paper, radius: 24, depth: 6)
            .padding(.top, 20)
            .padding(.bottom, 6)

            Spacer(minLength: 20)
            Button(L("guess.ready.go")) {
                model.tap()
                remaining = GuessView.turnLength
                stage = .placing
                // Already on a forehead? Then there is nothing to wait for.
                if sensor.reading.onForehead {
                    beginCountdown()
                }
            }
            .buttonStyle(BigButtonStyle.deck(game.deck))
        }
    }

    private func step(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Glyph(symbol, size: 20)
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(game.deck.accent), depth: 2, line: 2.5))
                .accessibilityHidden(true)
            Text(text)
                .font(Theme.rounded(16, .heavy))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// What the player just guessed and missed.
    private var summaryScreen: some View {
        scrolling {
            topBar
            Spacer(minLength: 12)
            Text(L("guess.time"))
                .font(Theme.rounded(14, .heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .stickerCapsule(Theme.gold)
                .rotationEffect(.degrees(-3))
            Text(String(game.turnScore))
                .font(Theme.rounded(110, .black))
                .hardShadow(6)
                .accessibilityIdentifier("guess-turn-score")
            Text(
                game.turnScore == 0
                    ? L("guess.summary.none", ["name": game.currentPlayer.name])
                    : L("guess.summary", ["name": game.currentPlayer.name, "n": String(game.turnScore)])
            )
            .font(Theme.rounded(22, .black))
            .hardShadow(2)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            FlowLayout(spacing: 8) {
                ForEach(game.answers) { answer in
                    answerChip(answer)
                }
            }
            .padding(.top, 20)

            Spacer(minLength: 24)
            Button(nextLabel) {
                model.tap()
                game.next()
            }
            .buttonStyle(BigButtonStyle.deck(game.deck))
        }
    }

    private var nextLabel: String {
        if let next = game.nextPlayer {
            return L("guess.next", ["name": next.name])
        }
        return L("guess.scores")
    }

    private func answerChip(_ answer: GuessGame.Answer) -> some View {
        HStack(spacing: 6) {
            Glyph(answer.correct ? "check" : "close", size: 13)
            Text(answer.word)
                .font(Theme.rounded(18, .heavy))
                .lineLimit(1)
        }
        .foregroundStyle(answer.correct ? Theme.ink : Color.white.opacity(0.75))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .stickerCapsule(answer.correct ? Theme.success : Theme.surface2, depth: 2, line: 2.5)
        .padding(.bottom, 2)
    }

    /// Everyone has had a turn.
    private var overScreen: some View {
        scrolling {
            topBar
            Spacer(minLength: 12)
            StickerIcon(name: "Icon-fearless", size: 130)
                .scaleEffect(crowned ? 1 : 0.3)
                .rotationEffect(.degrees(crowned ? 0 : -30))
                .animation(.spring(response: 0.5, dampingFraction: 0.5), value: crowned)
            Text(L("guess.over.title"))
                .font(Theme.rounded(14, .heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .stickerCapsule(Theme.gold)
                .rotationEffect(.degrees(-3))
            Text(winnerLine)
                .font(Theme.rounded(40, .black))
                .hardShadow(4)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .padding(.top, 12)
                .padding(.bottom, 16)

            VStack(spacing: 10) {
                ForEach(Array(game.ranking.enumerated()), id: \.element.id) { item in
                    // Tied players share a place.
                    scoreRow(place: (game.ranking.firstIndex { $0.score == item.element.score } ?? item.offset) + 1, player: item.element)
                }
            }

            forfeitCard
                .padding(.top, 18)

            Spacer(minLength: 22)
            VStack(spacing: 10) {
                NightAwardsButton()

                Button(L("guess.over.again")) {
                    model.tap()
                    forfeit = nil
                    game.anotherLap()
                }
                .buttonStyle(BigButtonStyle.deck(game.deck))

                Button(L("over.home")) {
                    if model.shouldAskForRating() {
                        requestReview()
                    }
                    model.endGame()
                }
                .buttonStyle(BigButtonStyle.plain)
            }
        }
    }

    private var winnerLine: String {
        let winners = game.winners
        if winners.count == 1, let winner = winners.first {
            return L("guess.over.winner", ["name": winner.name])
        }
        if winners.count == game.players.count {
            return L("guess.over.allTie")
        }
        return L("guess.over.tie", ["names": winners.map { $0.name }.joined(separator: " & ")])
    }

    private func scoreRow(place: Int, player: GuessGame.Player) -> some View {
        let leads = game.winners.contains(player)
        return HStack(spacing: 12) {
            Text(String(place))
                .font(Theme.rounded(17, .black))
                .foregroundStyle(Theme.ink)
                .frame(width: 36, height: 36)
                .background(
                    StickerPlate(
                        shape: Circle(),
                        fill: AnyShapeStyle(leads ? Theme.gold : Theme.paper),
                        depth: 2,
                        line: 2.5
                    )
                )
            VStack(alignment: .leading, spacing: 1) {
                Text(player.name)
                    .font(Theme.rounded(18, .heavy))
                Text(L("guess.over.best", ["n": String(player.best)]))
                    .font(Theme.rounded(12, .semibold))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Text(String(player.score))
                .font(Theme.rounded(26, .black))
                .hardShadow(2)
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .padding(.vertical, 9)
        .sticker(Theme.surface2, radius: 20, depth: 4)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
    }

    /// Last place draws a forfeit, the same as losing a dare game.
    @ViewBuilder
    private var forfeitCard: some View {
        let names = game.losers.map { $0.name }.joined(separator: " & ")
        if !names.isEmpty, model.content.lineCount(keys: forfeitKeys) > 0 || !model.stakes.isEmpty {
            VStack(spacing: 10) {
                Text(L("over.forfeit.title"))
                    .font(Theme.rounded(13, .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .stickerCapsule(Theme.danger, depth: 2, line: 2)
                    .rotationEffect(.degrees(-2))
                Text(forfeit ?? L("guess.forfeit.hint", ["name": names]))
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
                            forfeit = model.content.line(keys: forfeitKeys, ["name": names], not: forfeit)
                        }
                    }
                    .buttonStyle(forfeit == nil ? BigButtonStyle.danger : BigButtonStyle.plainCompact)
                }
                if let forfeit = forfeit {
                    RecordShameButton(
                        loser: names,
                        punishment: forfeit,
                        game: model.content.deck(game.deck.id)?.title ?? L("home.shelf.peek")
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

    // MARK: The sideways screen

    /// The board is laid out for a phone on its side. An upright interface (every iPhone) gets it
    /// turned a quarter, toward whichever long edge is up. An iPad already on its side does not.
    private var sidewaysScreen: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height
            board
                .frame(
                    width: wide ? proxy.size.width : proxy.size.height,
                    height: wide ? proxy.size.height : proxy.size.width
                )
                .rotationEffect(.degrees(wide ? 0 : 90 * sensor.reading.side))
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
    }

    private var boardColor: Color {
        switch flash {
        case .correct: return Theme.success
        case .pass: return Theme.danger
        case nil: return game.deck.accent
        }
    }

    private var board: some View {
        ZStack {
            boardColor
            Circle()
                .fill(game.deck.accent2.opacity(flash == nil ? 0.55 : 0))
                .frame(width: 420, height: 420)
                .offset(x: -260, y: -170)
            Circle()
                .fill(game.deck.accent2.opacity(flash == nil ? 0.3 : 0))
                .frame(width: 260, height: 260)
                .offset(x: 300, y: 170)
            boardContent
                .padding(.horizontal, 64)
                .padding(.vertical, 22)
        }
        .clipped()
        .animation(.easeOut(duration: 0.12), value: flash)
    }

    @ViewBuilder
    private var boardContent: some View {
        switch stage {
        case .upright:
            EmptyView()
        case .placing:
            placingBoard
        case .countdown(let number):
            VStack(spacing: 4) {
                Text(L("guess.countdown"))
                    .font(Theme.rounded(22, .heavy))
                Text(String(number))
                    .font(Theme.rounded(150, .black))
                    .hardShadow(7)
                    .id(number)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        case .live:
            liveBoard
        }
    }

    private var placingBoard: some View {
        VStack(spacing: 10) {
            Text(L("guess.place"))
                .font(Theme.rounded(54, .black))
                .hardShadow(5)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)
            Text(L("guess.place.detail", ["name": game.currentPlayer.name]))
                .font(Theme.rounded(18, .heavy))
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button(L("guess.place.back")) {
                    clock?.cancel()
                    stage = .upright
                }
                .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.ink.opacity(0.35)), compact: true, depth: 0))
                .frame(maxWidth: 150)
                Button(L(sensor.available ? "guess.place.tap" : "guess.place.start")) {
                    beginCountdown()
                }
                .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.paper), foreground: Theme.ink, compact: true))
                .frame(maxWidth: 240)
                .accessibilityIdentifier("guess-start")
            }
            .padding(.top, 12)
        }
    }

    private var liveBoard: some View {
        VStack(spacing: 0) {
            HStack {
                Text(String(remaining))
                    .font(Theme.rounded(26, .black))
                    .monospacedDigit()
                    .foregroundStyle(remaining <= 5 ? Theme.danger : Theme.ink)
                    .frame(minWidth: 44)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .stickerCapsule(Theme.paper)
                    .accessibilityLabel(L("guess.left", ["n": String(remaining)]))
                Spacer()
                Text(game.title.uppercased())
                    .font(Theme.rounded(14, .heavy))
                    .opacity(0.85)
                Spacer()
                HStack(spacing: 6) {
                    Glyph("check", size: 18)
                    Text(String(game.turnScore))
                        .font(Theme.rounded(26, .black))
                        .monospacedDigit()
                }
                .foregroundStyle(Theme.ink)
                .frame(minWidth: 44)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .stickerCapsule(Theme.gold)
                .accessibilityLabel(L("guess.sofar", ["n": String(game.turnScore)]))
            }
            Spacer(minLength: 0)
            Group {
                switch flash {
                case .correct:
                    Text(L("guess.correct"))
                case .pass:
                    Text(L("guess.pass"))
                case nil:
                    Text(game.word)
                        .id(game.wordCount)
                        .accessibilityIdentifier("guess-word")
                }
            }
            .font(Theme.rounded(92, .black))
            .hardShadow(6)
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .minimumScaleFactor(0.3)
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            // Always there: tilting doesn't work for everyone. With a sensor they stay small and
            // see-through, facing the room, so a friend can tap for the guesser.
            HStack(spacing: 14) {
                Button(L("guess.button.pass")) {
                    answer(false)
                }
                .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.ink.opacity(0.4)), compact: true, depth: 0))
                Button(L("guess.button.correct")) {
                    answer(true)
                }
                .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.paper), foreground: Theme.ink, compact: true))
            }
            .opacity(sensor.available ? 0.6 : 1)
            .scaleEffect(sensor.available ? 0.85 : 1)
        }
    }

    // MARK: The turn

    /// Three, two, one, then the first word and the clock.
    private func beginCountdown() {
        guard stage == .placing else { return }
        stage = .countdown(3)
        clock?.cancel()
        clock = Task { @MainActor in
            let beat: UInt64 = AppModel.isUITest ? 300_000_000 : 1_000_000_000
            for number in [3, 2, 1] {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    stage = .countdown(number)
                }
                model.playSound("tick")
                model.tap()
                try? await Task.sleep(nanoseconds: beat)
                if Task.isCancelled { return }
            }
            remaining = GuessView.turnLength
            flash = nil
            flashHeld = false
            game.startTurn()
            stage = .live
            model.playSound("Start")
            while remaining > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                remaining -= 1
                if remaining > 0 && remaining <= 5 {
                    model.playSound("tick")
                }
            }
            model.playSound("buzzer")
            model.warn()
            // A word that only flashed up under "Got it" was never seen, so it isn't a miss.
            game.endTurn(countShown: flash == nil)
            flash = nil
            stage = .upright
        }
    }

    private func leaned(_ lean: TiltReading.Lean) {
        switch lean {
        case .down:
            answer(true)
        case .up:
            answer(false)
        case .level:
            clearFlash()
        }
    }

    /// Scores the word on the screen and shows the next one once the phone is level again.
    private func answer(_ correct: Bool) {
        guard stage == .live, flash == nil, game.phase == .playing else { return }
        game.mark(correct: correct)
        flash = correct ? .correct : .pass
        flashHeld = true
        if correct {
            model.playSound("ding")
            model.cheer()
        } else {
            model.playSound("skip")
            model.tap()
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            flashHeld = false
            clearFlash()
        }
    }

    private func clearFlash() {
        guard flash != nil, !flashHeld else { return }
        if !sensor.available || sensor.reading.lean == .level {
            flash = nil
        }
    }
}
