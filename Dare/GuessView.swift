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
    /// The latest gravity z, kept out of `reading` so thirty updates a second don't redraw the screen.
    @ObservationIgnored private var lastZ = 0.0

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
            self.lastZ = gravity.z
            var next = self.reading
            next.update(x: gravity.x, z: gravity.z)
            // Only a real change is published, not thirty identical readings a second.
            if next != self.reading {
                self.reading = next
            }
        }
    }

    /// Takes the way the phone sits on this forehead right now as level, for the turn about to start.
    func calibrate() {
        guard available, manager.isDeviceMotionActive else { return }
        var next = reading
        next.calibrate(z: lastZ)
        if next != reading {
            reading = next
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
    @Environment(\.scenePhase) private var scenePhase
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
    @State private var remaining = 0
    @State private var flash: Flash? = nil
    /// True for the first moment of a flash, so a quick answer is still seen.
    @State private var flashHeld = false
    /// Counts answers, so a late timer can tell whether the flash it was waiting on is still up.
    @State private var flashCount = 0
    @State private var clock: Task<Void, Never>? = nil
    @State private var confirmEnd = false
    /// A turn is stopped for a moment: the clock waits and tilts do not count.
    @State private var paused = false
    @State private var forfeit: String? = nil
    @State private var crowned = false
    /// The Host's reaction to the turn that just ended.
    @State private var hostReaction: String? = nil
    /// The winner's name is held back for a drumroll on the final scores. Shown at once in the walkthrough.
    @State private var revealed = AppModel.isUITest

    /// The walkthrough plays short turns. A lightning lap has shorter ones.
    private var turnLength: Int {
        AppModel.isUITest ? 10 : game.secondsPerTurn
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
                    .overlay {
                        HostEntrance(moment: "intro.peek", title: L("home.game.peek"), icon: "Icon-peek-mix", accent: Color(hex: "#F97316"))
                    }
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
            switch phase {
            case .summary:
                hostReaction = reaction()
            case .over:
                model.gameFinished(model.nightResult(for: game))
                crowned = true
                revealWinner()
            case .ready, .playing:
                crowned = false
                revealed = AppModel.isUITest
                hostReaction = nil
            }
        }
        .confirmationDialog(L("guess.end.title"), isPresented: $confirmEnd, titleVisibility: .visible) {
            if game.canFinish {
                Button(L("guess.end.finish")) {
                    game.finishNow()
                }
            }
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

    /// The phone is on its way to the next player: whose turn it is, big enough to read across
    /// the room, where the lap is up to, and how to hold it.
    private var readyScreen: some View {
        scrolling {
            topBar
            Spacer(minLength: 12)
            turnOrder
                .padding(.bottom, 16)
            DeckIcon(deck: game.deck, size: 92)
            Text(game.lightning ? L("guess.lightning") : game.title)
                .font(Theme.rounded(14, .heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .stickerCapsule(Theme.gold)
                .rotationEffect(.degrees(-3))
            Text(L("guess.ready.name", ["name": game.currentPlayer.name]))
                .font(Theme.rounded(46, .black))
                .hardShadow(4)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .padding(.top, 14)
                .id(game.current)
                .transition(.scale(scale: 1.4).combined(with: .opacity))
            Text(L("guess.ready.forehead"))
                .font(Theme.rounded(19, .black))
                .foregroundStyle(Theme.gold)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            Text(game.lightning ? L("guess.lightning.detail", ["n": String(turnLength)]) : game.hint)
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
                step("timer", L("guess.step.time", ["n": String(turnLength)]))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .sticker(Theme.paper, radius: 24, depth: 6)
            .padding(.top, 20)
            .padding(.bottom, 6)

            Spacer(minLength: 20)
            Button(L("guess.ready.go")) {
                model.tap()
                remaining = turnLength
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

    /// Where the lap is up to: "Turn 2 of 4" and everyone in order, the ones who have gone with
    /// their score, the one up now in gold.
    private var turnOrder: some View {
        VStack(spacing: 8) {
            Text(L("guess.turn", ["n": String(game.turnNumber), "total": String(game.players.count)]).uppercased())
                .font(Theme.rounded(12, .black))
                .tracking(0.8)
                .foregroundStyle(Theme.muted)
            FlowLayout(spacing: 6) {
                ForEach(game.players) { player in
                    let gone = player.id < game.current
                    let up = player.id == game.current
                    HStack(spacing: 5) {
                        if gone {
                            Glyph("check", size: 11)
                        }
                        Text(player.name)
                            .font(Theme.rounded(13, .heavy))
                            .lineLimit(1)
                        if gone || game.lap > 1 {
                            Text(String(player.score))
                                .font(Theme.rounded(13, .black))
                                .monospacedDigit()
                                .opacity(0.75)
                        }
                    }
                    .foregroundStyle(up ? Theme.ink : Color.white.opacity(gone ? 0.65 : 1))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .stickerCapsule(up ? Theme.gold : Theme.surface2, depth: up ? 3 : 2, line: 2)
                    .padding(.bottom, 2)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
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
                .overlay(alignment: .topTrailing) {
                    if game.lightning && game.turnScore > 0 {
                        Text(L("guess.double"))
                            .font(Theme.rounded(18, .black))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .stickerCapsule(Theme.gold, depth: 2, line: 2)
                            .rotationEffect(.degrees(8))
                            .offset(x: 46, y: 18)
                    }
                }
            Text(
                game.turnScore == 0
                    ? L("guess.summary.none", ["name": game.currentPlayer.name])
                    : L("guess.summary", ["name": game.currentPlayer.name, "n": String(game.turnScore)])
            )
            .font(Theme.rounded(22, .black))
            .hardShadow(2)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            HostLine(text: hostReaction, delay: 0.3)
                .padding(.top, 16)

            answerGroup(L("guess.got", ["n": String(game.turnScore)]), correct: true)
                .padding(.top, 16)
            answerGroup(L("guess.passed", ["n": String(game.turnPassed)]), correct: false)
                .padding(.top, 12)

            standingsSoFar
                .padding(.top, 20)

            Spacer(minLength: 24)
        }
        // The hand over stays in reach however long the recap is.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(nextLabel) {
                model.tap()
                game.next()
            }
            .buttonStyle(BigButtonStyle.deck(game.deck))
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 10)
            .background(
                LinearGradient(
                    colors: [Theme.backgroundDeep.opacity(0), Theme.backgroundDeep.opacity(0.92)],
                    startPoint: .top,
                    endPoint: .center
                )
            )
        }
    }

    private var nextLabel: String {
        if let next = game.nextPlayer {
            return L("guess.next", ["name": next.name])
        }
        return L("guess.scores")
    }

    /// The words got, or the words passed, under a heading with the count. Nothing when there are none.
    @ViewBuilder
    private func answerGroup(_ title: String, correct: Bool) -> some View {
        let words = game.answers.filter { $0.correct == correct }
        if !words.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title.uppercased())
                    .font(Theme.rounded(12, .black))
                    .tracking(0.8)
                    .foregroundStyle(correct ? Theme.success : Theme.muted)
                FlowLayout(spacing: 8) {
                    ForEach(Array(words.enumerated()), id: \.element.id) { item in
                        answerChip(item.element)
                            // The words got land one after another, like a tally.
                            .partyPop(delay: correct ? 0.15 + 0.07 * Double(min(item.offset, 12)) : 0.5)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Everyone's score so far, so the next player knows what they are up against.
    private var standingsSoFar: some View {
        let ranked = game.ranking
        return VStack(alignment: .leading, spacing: 6) {
            Text(L("guess.standings").uppercased())
                .font(Theme.rounded(12, .black))
                .tracking(0.8)
                .foregroundStyle(Theme.muted)
            ForEach(Array(ranked.enumerated()), id: \.element.id) { item in
                let player = item.element
                let place = (ranked.firstIndex { $0.score == player.score } ?? item.offset) + 1
                let mine = player.id == game.current
                HStack(spacing: 10) {
                    Text(String(place))
                        .font(Theme.rounded(13, .black))
                        .monospacedDigit()
                        .frame(width: 22)
                    Text(player.name)
                        .font(Theme.rounded(15, .heavy))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(String(player.score))
                        .font(Theme.rounded(17, .black))
                        .monospacedDigit()
                }
                .foregroundStyle(mine ? Theme.ink : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .sticker(mine ? Theme.gold : Theme.surface2, radius: 14, depth: 2, line: 2)
                .padding(.bottom, 2)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
            // The trophy waits, small and tilted, through the drumroll, then lands with the winner's name.
            StickerIcon(name: "Icon-trophy", size: 130)
                .scaleEffect(revealed ? 1 : (crowned ? 0.8 : 0.3))
                .rotationEffect(.degrees(revealed ? 0 : -12))
                .animation(.spring(response: 0.45, dampingFraction: 0.45), value: revealed)
                .animation(.spring(response: 0.5, dampingFraction: 0.5), value: crowned)
            Text(L("guess.over.title"))
                .font(Theme.rounded(14, .heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .stickerCapsule(Theme.gold)
                .rotationEffect(.degrees(-3))
            Text(revealed ? winnerLine : L("guess.over.drumroll"))
                .font(Theme.rounded(revealed ? 40 : 28, .black))
                .hardShadow(4)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .id(revealed)
                .transition(.asymmetric(insertion: .scale(scale: 2.2).combined(with: .opacity), removal: .opacity))
                .padding(.top, 12)
                .padding(.bottom, revealed ? 8 : 16)
            if revealed {
                HostLine(text: finalLine, delay: 0.4)
                    .padding(.bottom, 12)
            }

            // Last place first, counting up to the winner.
            VStack(spacing: 10) {
                let ranked = game.ranking
                let step = rowStep
                ForEach(Array(ranked.enumerated()), id: \.element.id) { item in
                    // Tied players share a place.
                    scoreRow(place: (ranked.firstIndex { $0.score == item.element.score } ?? item.offset) + 1, player: item.element)
                        .partyPop(delay: 0.3 + step * Double(ranked.count - 1 - item.offset))
                }
            }

            if revealed {
                forfeitCard
                    .padding(.top, 18)
            }

            Spacer(minLength: 22)
            VStack(spacing: 10) {
                NightAwardsButton()

                Button(L("guess.over.again")) {
                    model.tap()
                    forfeit = nil
                    game.anotherLap()
                }
                .buttonStyle(BigButtonStyle.deck(game.deck))

                // The comeback round: shorter turns, every word worth two.
                Button {
                    model.tap()
                    forfeit = nil
                    game.anotherLap(lightning: true)
                } label: {
                    Label(L("guess.over.lightning"), glyph: "flame")
                }
                .buttonStyle(BigButtonStyle.plain)
                .accessibilityIdentifier("guess-lightning")

                Button(L("over.home")) {
                    if model.shouldAskForRating() {
                        requestReview()
                    }
                    model.endGame()
                }
                .buttonStyle(BigButtonStyle.plain)
            }
        }
        .overlay {
            if revealed {
                ConfettiBurst(colors: [Theme.gold, game.deck.accent, game.deck.accent2, Theme.paper])
                    .ignoresSafeArea()
            }
        }
    }

    /// The Host's word on the final scores. The same line on every replay of this lap.
    private var finalLine: String? {
        let cue = game.finalCue
        return HostSays(cue.moment, cue.values, salt: game.title + String(game.lap))
    }

    /// How long apart the score rows land: they all land within about a second and a half.
    private var rowStep: Double {
        min(0.25, 1.3 / Double(max(game.players.count, 1)))
    }

    /// The final scores: the rows land from last place up, a drumroll plays, then the winner's
    /// name slams in with a fanfare and confetti. All at once in the walkthrough.
    private func revealWinner() {
        guard !AppModel.isUITest else {
            revealed = true
            return
        }
        revealed = false
        model.playSound("drumroll")
        let wait = 0.6 + rowStep * Double(game.players.count)
        let lap = game.lap
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            guard game.phase == .over, game.lap == lap else { return }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.55)) {
                revealed = true
            }
            PartyFX.play(.win)
        }
    }

    /// The Host's one-liner about the turn that just ended, from lines.json.
    private func reaction() -> String? {
        let values = ["name": game.currentPlayer.name, "n": String(game.turnScore)]
        return model.content.line("peek." + game.turnVerdict.rawValue, values)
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
            if paused && stage == .live {
                pauseBoard
                    .transition(.opacity)
            }
        }
        .clipped()
        .onChange(of: scenePhase) { _, now in
            // A call, a text or the lock button mid turn: the turn waits instead of running on unseen.
            if now != .active && stage == .live {
                paused = true
            }
        }
        .animation(.easeOut(duration: 0.15), value: paused)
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

    /// The way out in the middle of a turn: carry on, stop this turn, or end the whole game.
    private var pauseBoard: some View {
        ZStack {
            // Solid, so the word is hidden: whoever takes the phone down to pause must not read it.
            Theme.ink
            VStack(spacing: 14) {
                Text(L("guess.pause.title"))
                    .font(Theme.rounded(46, .black))
                    .hardShadow(4)
                Text(L("guess.pause.detail", ["n": String(remaining)]))
                    .font(Theme.rounded(17, .heavy))
                    .opacity(0.85)
                HStack(spacing: 12) {
                    Button(L("guess.end.confirm")) {
                        clock?.cancel()
                        paused = false
                        model.endGame()
                    }
                    .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.danger), compact: true))
                    .frame(maxWidth: 170)
                    .accessibilityIdentifier("guess-pause-end")
                    Button(L("guess.pause.turn")) {
                        stopTurn()
                    }
                    .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.surface2), compact: true))
                    .frame(maxWidth: 190)
                    .accessibilityIdentifier("guess-pause-turn")
                    Button(L("guess.end.cancel")) {
                        model.tap()
                        paused = false
                    }
                    .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.paper), foreground: Theme.ink, compact: true))
                    .frame(maxWidth: 190)
                    .accessibilityIdentifier("guess-pause-resume")
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 64)
        }
    }

    /// Ends the turn early. The word on the screen is not counted as a miss.
    private func stopTurn() {
        clock?.cancel()
        paused = false
        model.tap()
        game.endTurn(countShown: false)
        flash = nil
        stage = .upright
    }

    private var liveBoard: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    model.tap()
                    paused = true
                } label: {
                    Glyph("close", size: 15)
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Theme.ink.opacity(0.4), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("guess.pause"))
                .accessibilityIdentifier("guess-pause")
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
                Text((game.lightning ? L("guess.lightning") : game.title).uppercased())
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
            remaining = turnLength
            flash = nil
            flashHeld = false
            paused = false
            // However this head holds the phone right now counts as level for this turn.
            sensor.calibrate()
            game.startTurn()
            stage = .live
            model.playSound("Start")
            while remaining > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                // The clock waits while the turn is paused.
                if paused { continue }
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
        guard stage == .live, flash == nil, !paused, game.phase == .playing else { return }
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
        flashCount += 1
        let mine = flashCount
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            flashHeld = false
            clearFlash()
            // The phone never read level again (a head held at an odd angle, a shaky sensor):
            // show the next word anyway rather than leave the turn stuck on the flash.
            // The tip still has to come back to level before it can answer again.
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            if flashCount == mine, flash != nil, stage == .live {
                flash = nil
            }
        }
    }

    private func clearFlash() {
        guard flash != nil, !flashHeld else { return }
        if !sensor.available || sensor.reading.lean == .level {
            flash = nil
        }
    }
}
