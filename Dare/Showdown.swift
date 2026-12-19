import SwiftUI

// Showdown: a bidding duel for two on one phone. Each player holds the same seven cards, face up.
// A prize card lands in the middle and a count runs down. Each player holds a finger on the card
// they want to play, and may slide to another one until the count hits zero. The higher card
// takes the prize's points; a tie leaves the points on the table for the next round. Both hands
// and both fingers are in plain sight, so the game is all nerve: go late, or fake them out.

// MARK: The rules

struct Showdown: Equatable {
    /// Each player holds one of each of these. The prizes are the same seven, shuffled.
    static let ranks = Array(2...8)

    struct Round: Equatable {
        let prize: Int
        /// The points riding on the round: the prize, plus anything a tie left behind.
        let worth: Int
        /// What each player put down.
        let cards: [Int]
        /// Nil is a tie.
        let winner: Int?
    }

    private(set) var hands: [[Int]]
    let prizes: [Int]
    /// How many rounds have been played.
    private(set) var round = 0
    /// Points left on the table by ties.
    private(set) var carried = 0
    private(set) var scores = [0, 0]
    private(set) var last: Round?

    init(prizes: [Int] = Showdown.ranks.shuffled()) {
        self.prizes = prizes
        self.hands = [Showdown.ranks, Showdown.ranks]
    }

    /// The prize card on the table, or nil once every prize has gone.
    var prize: Int? {
        prizes.indices.contains(round) ? prizes[round] : nil
    }

    /// What this round is worth to whoever takes it.
    var worth: Int {
        (prize ?? 0) + carried
    }

    var isOver: Bool {
        round >= prizes.count
    }

    /// Who is ahead once it is over. Nil while it is going, and nil when the points are level.
    var winner: Int? {
        guard isOver, scores[0] != scores[1] else { return nil }
        return scores[0] > scores[1] ? 0 : 1
    }

    func holds(_ side: Int, _ rank: Int) -> Bool {
        hands.indices.contains(side) && hands[side].contains(rank)
    }

    /// The card a player plays without choosing one: their lowest.
    func lowest(_ side: Int) -> Int? {
        hands.indices.contains(side) ? hands[side].min() : nil
    }

    /// Both cards go down. Nil, with nothing changed, when either card is not in its player's hand.
    @discardableResult
    mutating func play(_ bottom: Int, _ top: Int) -> Round? {
        guard let prize = prize, holds(0, bottom), holds(1, top) else { return nil }
        hands[0].removeAll { $0 == bottom }
        hands[1].removeAll { $0 == top }
        let worth = prize + carried
        var winner: Int?
        if bottom != top {
            winner = bottom > top ? 0 : 1
        }
        if let winner = winner {
            scores[winner] += worth
            carried = 0
        } else {
            carried = worth
        }
        let result = Round(prize: prize, worth: worth, cards: [bottom, top], winner: winner)
        last = result
        round += 1
        return result
    }
}

// MARK: The game on screen

@Observable
final class ShowdownGame {
    enum Phase: Equatable {
        case intro
        /// A prize is up and fingers are choosing. The number counts down to the flip.
        case bidding(Int)
        /// Both cards are down, face up.
        case reveal
        case over
    }

    let names: [String]
    private(set) var game = Showdown()
    private(set) var phase = Phase.intro
    /// The card each player has a finger on, by rank. It stays picked when the finger lifts.
    private(set) var aim: [Int?] = [nil, nil]
    /// The "Quit?" question is up. The count waits.
    var held = false
    /// The UI walkthrough: short counts, and the bottom player always plays their best card.
    let quick: Bool

    /// Counts up whenever the screen changes, so a timer from an old screen does nothing.
    @ObservationIgnored private var ticket = 0

    init(names: [String], quick: Bool = AppModel.isUITest) {
        self.names = names
        self.quick = quick
    }

    var winner: Int? { game.winner }
    var loser: Int? { game.winner.map { 1 - $0 } }

    var isBidding: Bool {
        if case .bidding = phase { return true }
        return false
    }

    private func after(_ seconds: Double, _ work: @escaping () -> Void) {
        let mine = ticket
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self = self, self.ticket == mine else { return }
            work()
        }
    }

    private func move(to next: Phase) {
        ticket += 1
        phase = next
    }

    /// Both players are ready: the first prize goes down.
    func ready() {
        guard phase == .intro else { return }
        game = Showdown()
        startRound()
    }

    private func startRound() {
        aim = [nil, nil]
        count(3)
    }

    private func count(_ number: Int) {
        // Nothing is decided behind the "Quit?" question: the count holds where it is.
        if held {
            move(to: .bidding(max(1, number)))
            after(0.5) { [weak self] in
                self?.count(number)
            }
            return
        }
        guard number > 0 else {
            flip()
            return
        }
        move(to: .bidding(number))
        PartyFX.play(.tick)
        after(quick ? 0.6 : 1.0) { [weak self] in
            self?.count(number - 1)
        }
    }

    /// A finger on the play area. A touch on a card a player still holds picks it.
    func touch(_ touch: DuelTouch) {
        guard isBidding, touch.kind != .up else { return }
        guard let hit = ShowLayout(size: touch.size).card(at: touch.point), game.holds(hit.side, hit.rank) else { return }
        if aim[hit.side] != hit.rank {
            aim[hit.side] = hit.rank
            PartyFX.tap()
        }
    }

    /// The count hit zero: whatever each finger was on goes down. No pick plays the lowest card.
    private func flip() {
        var bottom = aim[0].flatMap { game.holds(0, $0) ? $0 : nil } ?? game.lowest(0)
        let top = aim[1].flatMap { game.holds(1, $0) ? $0 : nil } ?? game.lowest(1)
        if quick {
            bottom = game.hands[0].max()
        }
        guard let mine = bottom, let theirs = top, let result = game.play(mine, theirs) else {
            move(to: .over)
            return
        }
        aim = [nil, nil]
        move(to: .reveal)
        PartyFX.play(result.winner == nil ? .land : .strike)
        after(quick ? 1.6 : 2.4) { [weak self] in
            guard let self = self else { return }
            if self.game.isOver {
                self.move(to: .over)
                PartyFX.play(.win)
            } else {
                self.startRound()
            }
        }
    }

    func rematch() {
        game = Showdown()
        aim = [nil, nil]
        move(to: .intro)
    }

    /// Leaving the game: nothing may fire afterwards.
    func stop() {
        ticket += 1
    }

    var nightResult: NightResult? {
        guard let winner = winner, let loser = loser else { return nil }
        return NightResult(game: "showdown", players: names, winners: [names[winner]], losers: [names[loser]])
    }
}

// MARK: Where everything sits

/// Where the cards are on the play area. The screen draws from this and the fingers are read from
/// it, so a finger always lands on the card it looks like it is on.
struct ShowLayout {
    let size: CGSize

    static let gap: CGFloat = 5
    /// Room at each end for the player's name.
    static let edge: CGFloat = 58

    var cardWidth: CGFloat {
        let count = CGFloat(Showdown.ranks.count)
        return min(64, (size.width - 20 - ShowLayout.gap * (count - 1)) / count)
    }

    var cardHeight: CGFloat { cardWidth * 1.4 }

    /// A card in a hand. Each player reads their own hand low to high, from their own left.
    func frame(side: Int, rank: Int) -> CGRect {
        let count = Showdown.ranks.count
        let total = cardWidth * CGFloat(count) + ShowLayout.gap * CGFloat(count - 1)
        let start = (size.width - total) / 2
        let place = rank - (Showdown.ranks.first ?? 0)
        let column = side == 0 ? place : count - 1 - place
        let x = start + CGFloat(column) * (cardWidth + ShowLayout.gap)
        let y = side == 0 ? size.height - ShowLayout.edge - cardHeight : ShowLayout.edge
        return CGRect(x: x, y: y, width: cardWidth, height: cardHeight)
    }

    /// The card under a finger, with some slack round each card.
    func card(at point: CGPoint) -> (side: Int, rank: Int)? {
        for side in 0..<2 {
            for rank in Showdown.ranks {
                let area = frame(side: side, rank: rank).insetBy(dx: -ShowLayout.gap / 2, dy: -20)
                if area.contains(point) { return (side, rank) }
            }
        }
        return nil
    }

    var center: CGPoint {
        CGPoint(x: size.width / 2, y: size.height / 2)
    }

    var prizeWidth: CGFloat { min(84, size.width * 0.21) }
    var playedWidth: CGFloat { min(76, size.width * 0.19) }

    /// How far from the middle line a played card sits, toward its own player.
    var playedReach: CGFloat {
        prizeWidth / 2 + 16 + playedWidth * 0.7
    }

    /// Where a player's card lands when it is played.
    func played(_ side: Int) -> CGPoint {
        CGPoint(x: center.x, y: center.y + (side == 0 ? playedReach : -playedReach))
    }
}

// MARK: Screens

struct ShowdownView: View {
    @Environment(AppModel.self) private var model
    let game: ShowdownGame
    @State private var asking = false

    private static let suits: [PlayingCard.Suit] = [.hearts, .spades]

    var body: some View {
        Group {
            if game.phase == .over {
                over
                    .frame(maxWidth: 700)
            } else {
                arena
            }
        }
        .onAppear {
            Feedback.keepAwake(true)
        }
        .onDisappear {
            Feedback.keepAwake(false)
        }
        .onChange(of: asking) { _, now in
            game.held = now
        }
        .confirmationDialog(L("duo.quit.title"), isPresented: $asking, titleVisibility: .visible) {
            Button(L("faceoff.quit.yes"), role: .destructive) {
                model.endDuo()
            }
            Button(L("faceoff.quit.no"), role: .cancel) {}
        }
    }

    @ViewBuilder
    private var over: some View {
        if let winner = game.winner, let loser = game.loser {
            DuoOver(
                game: .showdown,
                title: L("showdown.over.title", ["name": game.names[winner]]),
                detail: L("showdown.over.score", [
                    "a": String(game.game.scores[winner]),
                    "b": String(game.game.scores[loser]),
                    "name": game.names[loser]
                ]),
                loser: game.names[loser],
                night: game.nightResult,
                again: { game.rematch() }
            )
        } else {
            DuoOver(
                game: .showdown,
                title: L("showdown.over.draw"),
                detail: L("showdown.over.draw.detail", ["n": String(game.game.scores[0])]),
                loser: nil,
                night: nil,
                again: { game.rematch() }
            )
        }
    }

    private var showsTable: Bool {
        game.phase != .intro
    }

    private var arena: some View {
        GeometryReader { geo in
            let layout = ShowLayout(size: geo.size)
            ZStack {
                DuoHalves()
                if showsTable {
                    table(layout)
                }
                if game.isBidding {
                    TouchSurface { touch in
                        game.touch(touch)
                    }
                    .accessibilityIdentifier("showdown-pad")
                }
                seats
                if game.phase == .intro {
                    intro
                }
                DuoQuitButton {
                    asking = true
                }
            }
        }
        .ignoresSafeArea(.keyboard)
    }

    /// The two hands, the prize in the middle, and the cards just played.
    private func table(_ layout: ShowLayout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<2, id: \.self) { side in
                ForEach(Showdown.ranks, id: \.self) { rank in
                    let frame = layout.frame(side: side, rank: rank)
                    handCard(side: side, rank: rank, width: layout.cardWidth)
                        .rotationEffect(.degrees(side == 1 ? 180 : 0))
                        .position(x: frame.midX, y: frame.midY)
                }
            }
            middle(layout)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: game.game)
        .animation(.spring(response: 0.18, dampingFraction: 0.75), value: game.aim)
        .animation(.easeOut(duration: 0.15), value: game.phase)
    }

    @ViewBuilder
    private func handCard(side: Int, rank: Int, width: CGFloat) -> some View {
        if game.game.holds(side, rank) {
            PlayingCardView(
                card: PlayingCard(rank: rank, suit: ShowdownView.suits[side]),
                width: width,
                selected: game.isBidding && game.aim[side] == rank
            )
        } else {
            RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: 2, dash: [5, 5]))
                .frame(width: width, height: width * 1.4)
        }
    }

    @ViewBuilder
    private func middle(_ layout: ShowLayout) -> some View {
        let center = layout.center
        switch game.phase {
        case .bidding(let number):
            if let prize = game.game.prize {
                // The prize lies on its side, so neither player reads it upside down.
                PlayingCardView(card: PlayingCard(rank: prize, suit: .diamonds), width: layout.prizeWidth)
                    .rotationEffect(.degrees(90))
                    .position(x: center.x, y: center.y)
                    .id("prize-\(game.game.round)")
                    .transition(.scale(scale: 1.3).combined(with: .opacity))
                ForEach(0..<2, id: \.self) { side in
                    let away = layout.prizeWidth / 2 + 30
                    VStack(spacing: 10) {
                        worthLabel
                        Text(String(number))
                            .font(Theme.rounded(62, .black))
                            .foregroundStyle(.white)
                            .hardShadow(5)
                            .id(number)
                            .transition(.scale(scale: 1.5).combined(with: .opacity))
                    }
                    .frame(height: 124, alignment: .top)
                    .rotationEffect(.degrees(side == 1 ? 180 : 0))
                    .position(x: center.x, y: center.y + (side == 0 ? away + 62 : -(away + 62)))
                }
            }
        case .reveal:
            if let last = game.game.last {
                PlayingCardView(card: PlayingCard(rank: last.prize, suit: .diamonds), width: layout.prizeWidth)
                    .rotationEffect(.degrees(90))
                    .position(x: center.x, y: center.y)
                ForEach(0..<2, id: \.self) { side in
                    let spot = layout.played(side)
                    let won = last.winner == side
                    PlayingCardView(
                        card: PlayingCard(rank: last.cards[side], suit: ShowdownView.suits[side]),
                        width: layout.playedWidth,
                        selected: won
                    )
                    .scaleEffect(won ? 1.08 : (last.winner == nil ? 1 : 0.9))
                    .opacity(won || last.winner == nil ? 1 : 0.7)
                    .rotationEffect(.degrees(side == 1 ? 180 : 0))
                    .position(x: spot.x, y: spot.y)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                    let reach = layout.playedReach + layout.playedWidth * 0.7 + 26
                    verdict(last, side: side)
                        .rotationEffect(.degrees(side == 1 ? 180 : 0))
                        .position(x: center.x, y: center.y + (side == 0 ? reach : -reach))
                }
            }
        case .intro, .over:
            EmptyView()
        }
    }

    private var worthLabel: some View {
        Text(L(game.game.carried > 0 ? "showdown.worth.rolled" : "showdown.worth", ["n": String(game.game.worth)]))
            .font(Theme.rounded(15, .black))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .stickerCapsule(Theme.gold, depth: 3, line: 2)
    }

    /// What the round meant for one player, facing them.
    private func verdict(_ round: Showdown.Round, side: Int) -> some View {
        let won = round.winner == side
        let text: String
        if round.winner == nil {
            text = L("showdown.tie", ["n": String(round.worth)])
        } else if won {
            text = L("showdown.take", ["n": String(round.worth)])
        } else {
            text = L("showdown.miss")
        }
        return Text(text)
            .font(Theme.rounded(won ? 24 : 16, .black))
            .foregroundStyle(won ? Theme.ink : .white)
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .stickerCapsule(won ? Theme.gold : Theme.ink.opacity(0.55), depth: won ? 3 : 0, line: 2)
    }

    /// Each player's name and points, at their own end and the right way up for them.
    private var seats: some View {
        VStack {
            DuoBadge(name: game.names[1], wins: 0, toWin: 0, note: note(1))
                .rotationEffect(.degrees(180))
            Spacer()
            DuoBadge(name: game.names[0], wins: 0, toWin: 0, note: note(0))
        }
        .padding(.vertical, 10)
        .allowsHitTesting(false)
    }

    private func note(_ side: Int) -> String {
        guard showsTable else { return "" }
        return L("showdown.points", ["n": String(game.game.scores[side])])
    }

    private var intro: some View {
        VStack(spacing: 18) {
            DuoCard(title: HomeGame.showdown.title, how: L("showdown.how"))
                .rotationEffect(.degrees(180))
            Button(L("faceoff.ready")) {
                model.tap()
                game.ready()
            }
            .buttonStyle(BigButtonStyle.white)
            .frame(maxWidth: 240)
            .accessibilityIdentifier("showdown-ready")
            DuoCard(title: HomeGame.showdown.title, how: L("showdown.how"))
        }
        .padding(.horizontal, 24)
        .transition(.scale(scale: 0.9).combined(with: .opacity))
    }
}
