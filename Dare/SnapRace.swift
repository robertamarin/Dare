import SwiftUI

// Snap Race: a card race for two on one phone.
//
// The phone lies flat between the players, one at each end. Each has five cards face up and a
// pile to refill them from. Two piles sit in the middle. There are no turns: tap one of your
// cards and it lands on a middle pile if it is one higher or one lower than the card on top
// (a King and an Ace are next to each other). First to get rid of every card wins the race,
// and the match is the best of three races.
//
// The rules are plain structs with no clock in them, so the tests can play them move by move.

// MARK: The race

struct SnapRace: Equatable {
    static let handSize = 5
    /// The cards each player refills their hand from.
    static let stockSize = 10

    /// The cards each player can play, face up. A slot is nil once it is empty for good.
    private(set) var hands: [[PlayingCard?]]
    private(set) var stocks: [[PlayingCard]]
    /// The two piles in the middle. The last card is on top.
    private(set) var piles: [[PlayingCard]]
    /// Fresh cards for the piles when neither player can move.
    private(set) var reserve: [PlayingCard]

    init(deck: [PlayingCard] = PlayingCard.shuffled()) {
        var cards = deck
        func take(_ count: Int) -> [PlayingCard] {
            let taken = Array(cards.prefix(count))
            cards.removeFirst(min(count, cards.count))
            return taken
        }
        var hands: [[PlayingCard?]] = []
        var stocks: [[PlayingCard]] = []
        for _ in 0..<2 {
            let hand: [PlayingCard?] = take(SnapRace.handSize)
            hands.append(hand + Array(repeating: nil, count: SnapRace.handSize - hand.count))
            stocks.append(take(SnapRace.stockSize))
        }
        self.hands = hands
        self.stocks = stocks
        self.piles = [take(1), take(1)]
        self.reserve = cards
    }

    /// A table set by hand, for the tests.
    init(hands: [[PlayingCard?]], stocks: [[PlayingCard]], piles: [[PlayingCard]], reserve: [PlayingCard]) {
        self.hands = hands
        self.stocks = stocks
        self.piles = piles
        self.reserve = reserve
    }

    /// One higher or one lower, and the King and the Ace are neighbors.
    static func fits(_ card: PlayingCard, on top: PlayingCard) -> Bool {
        let gap = abs(card.rank - top.rank)
        return gap == 1 || gap == 12
    }

    func top(_ pile: Int) -> PlayingCard? {
        piles.indices.contains(pile) ? piles[pile].last : nil
    }

    /// The pile this card can land on, or nil if it fits neither.
    func pile(for side: Int, slot: Int) -> Int? {
        guard hands.indices.contains(side), hands[side].indices.contains(slot), let card = hands[side][slot] else { return nil }
        return piles.indices.first { index in
            top(index).map { SnapRace.fits(card, on: $0) } ?? false
        }
    }

    func canMove(_ side: Int) -> Bool {
        guard hands.indices.contains(side) else { return false }
        return hands[side].indices.contains { pile(for: side, slot: $0) != nil }
    }

    /// How many cards this player still has to get rid of.
    func left(_ side: Int) -> Int {
        guard hands.indices.contains(side) else { return 0 }
        return hands[side].compactMap { $0 }.count + stocks[side].count
    }

    var winner: Int? {
        hands.indices.first { left($0) == 0 }
    }

    /// Neither player has a card that fits, so the piles need fresh cards.
    var stuck: Bool {
        winner == nil && !canMove(0) && !canMove(1)
    }

    /// Plays the card in this slot. Returns the pile it landed on, or nil if it does not fit.
    @discardableResult
    mutating func play(_ side: Int, slot: Int) -> Int? {
        guard winner == nil, let pile = pile(for: side, slot: slot), let card = hands[side][slot] else { return nil }
        piles[pile].append(card)
        hands[side][slot] = stocks[side].isEmpty ? nil : stocks[side].removeLast()
        return pile
    }

    /// A fresh card on each pile. When the fresh cards run out, the buried ones go round again.
    mutating func flip() {
        guard winner == nil else { return }
        if reserve.count < piles.count {
            var buried: [PlayingCard] = []
            for index in piles.indices where piles[index].count > 1 {
                buried += piles[index].dropLast()
                piles[index] = Array(piles[index].suffix(1))
            }
            reserve += buried.shuffled()
        }
        guard reserve.count >= piles.count else { return }
        for index in piles.indices {
            piles[index].append(reserve.removeLast())
        }
    }
}

// MARK: The match on screen

@Observable
final class SnapGame {
    enum Phase: Equatable {
        case intro
        case countdown(Int)
        case playing
        /// Who took the race.
        case result(Int)
        case over
    }

    let names: [String]
    /// Races to win the match.
    let toWin: Int
    private(set) var wins = [0, 0]
    private(set) var race = SnapRace()
    private(set) var phase = Phase.intro
    /// A player who tapped a card that does not fit sits out for a moment.
    private(set) var frozen = [false, false]
    /// Nobody can move: fresh cards are on their way.
    private(set) var stuck = false
    /// The UI walkthrough: one short race that ends by itself.
    let quick: Bool

    /// Counts up whenever the screen changes, so a timer from an old screen does nothing.
    @ObservationIgnored private var ticket = 0

    init(names: [String], quick: Bool = AppModel.isUITest) {
        self.names = names
        self.quick = quick
        self.toWin = quick ? 1 : 2
    }

    var winner: Int? { wins.indices.first { wins[$0] >= toWin } }
    var loser: Int? { winner.map { 1 - $0 } }

    private func after(_ seconds: Double, _ work: @escaping () -> Void) {
        let mine = ticket
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self = self, self.ticket == mine else { return }
            work()
        }
    }

    private func move(to next: Phase) {
        ticket += 1
        frozen = [false, false]
        stuck = false
        phase = next
    }

    /// Both players are ready: three, two, one.
    func ready() {
        guard phase == .intro else { return }
        race = SnapRace()
        count(3)
    }

    private func count(_ number: Int) {
        guard number > 0 else {
            move(to: .playing)
            checkStuck()
            if quick {
                // The walkthrough cannot read the cards, so the bottom player gets this one after a look.
                after(4) { [weak self] in
                    self?.finish(0)
                }
            }
            return
        }
        move(to: .countdown(number))
        PartyFX.play(.tick)
        after(quick ? 0.25 : 0.75) { [weak self] in
            self?.count(number - 1)
        }
    }

    /// A tap on one of a player's cards.
    func tap(side: Int, slot: Int) {
        guard phase == .playing, !stuck, frozen.indices.contains(side), !frozen[side] else { return }
        guard race.hands[side].indices.contains(slot), race.hands[side][slot] != nil else { return }
        if race.play(side, slot: slot) != nil {
            PartyFX.play(.pick)
            if let winner = race.winner {
                finish(winner)
            } else {
                checkStuck()
            }
        } else {
            // A card that does not fit costs a moment, so mashing every card loses the race.
            PartyFX.tap()
            frozen[side] = true
            after(0.6) { [weak self] in
                self?.frozen[side] = false
            }
        }
    }

    private func checkStuck() {
        guard phase == .playing, race.stuck else { return }
        stuck = true
        after(quick ? 0.5 : 1.3) { [weak self] in
            guard let self = self, self.phase == .playing else { return }
            self.race.flip()
            self.stuck = false
            PartyFX.play(.land)
            self.checkStuck()
        }
    }

    private func finish(_ winner: Int) {
        guard phase == .playing else { return }
        wins[winner] += 1
        move(to: .result(winner))
        PartyFX.play(.strike)
        after(quick ? 1.2 : 2.2) { [weak self] in
            guard let self = self else { return }
            if self.winner != nil {
                self.move(to: .over)
                PartyFX.play(.win)
            } else {
                self.move(to: .intro)
            }
        }
    }

    func rematch() {
        wins = [0, 0]
        move(to: .intro)
    }

    /// Leaving the game: nothing may fire afterwards.
    func stop() {
        ticket += 1
    }

    var nightResult: NightResult? {
        guard let winner = winner, let loser = loser else { return nil }
        return NightResult(game: "snap", players: names, winners: [names[winner]], losers: [names[loser]])
    }
}

// MARK: Where everything sits

/// Where the cards are on the play area. The screen draws from this and the taps are read from it,
/// so a finger always lands on the card it looks like it is on.
struct SnapLayout {
    let size: CGSize

    static let gap: CGFloat = 6
    /// Room at each end for the player's name.
    static let edge: CGFloat = 58

    var cardWidth: CGFloat {
        min(78, (size.width - 24 - SnapLayout.gap * CGFloat(SnapRace.handSize - 1)) / CGFloat(SnapRace.handSize))
    }

    var cardHeight: CGFloat { cardWidth * 1.4 }

    /// A card in a hand. Each player counts their slots from their own left.
    func frame(side: Int, slot: Int) -> CGRect {
        let count = CGFloat(SnapRace.handSize)
        let total = cardWidth * count + SnapLayout.gap * (count - 1)
        let start = (size.width - total) / 2
        let column = side == 0 ? slot : SnapRace.handSize - 1 - slot
        let x = start + CGFloat(column) * (cardWidth + SnapLayout.gap)
        let y = side == 0 ? size.height - SnapLayout.edge - cardHeight : SnapLayout.edge
        return CGRect(x: x, y: y, width: cardWidth, height: cardHeight)
    }

    var pileWidth: CGFloat { min(92, size.width * 0.23) }

    /// A middle pile. The piles lie on their side, so neither player reads them upside down.
    func pileCenter(_ pile: Int) -> CGPoint {
        let long = pileWidth * 1.4
        let shift = (long + 14) / 2
        return CGPoint(x: size.width / 2 + (pile == 0 ? -shift : shift), y: size.height / 2)
    }

    /// The card under a finger, with a little slack round each card.
    func slot(at point: CGPoint) -> (side: Int, slot: Int)? {
        for side in 0..<2 {
            for slot in 0..<SnapRace.handSize {
                let area = frame(side: side, slot: slot).insetBy(dx: -SnapLayout.gap / 2, dy: -14)
                if area.contains(point) { return (side, slot) }
            }
        }
        return nil
    }
}

// MARK: Screens

struct SnapRaceView: View {
    @Environment(AppModel.self) private var model
    let game: SnapGame
    @State private var asking = false

    var body: some View {
        Group {
            if game.phase == .over {
                DuoOver(
                    game: .snap,
                    title: L("snap.over.title", ["name": game.names[game.winner ?? 0]]),
                    detail: L("snap.over.score", [
                        "a": String(game.wins[game.winner ?? 0]),
                        "b": String(game.wins[game.loser ?? 1]),
                        "name": game.names[game.loser ?? 1]
                    ]),
                    loser: game.names[game.loser ?? 1],
                    night: game.nightResult,
                    again: { game.rematch() }
                )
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
        .confirmationDialog(L("duo.quit.title"), isPresented: $asking, titleVisibility: .visible) {
            Button(L("faceoff.quit.yes"), role: .destructive) {
                model.endDuo()
            }
            Button(L("faceoff.quit.no"), role: .cancel) {}
        }
    }

    private var isPlaying: Bool {
        game.phase == .playing
    }

    private var showsTable: Bool {
        if case .result = game.phase { return true }
        return isPlaying
    }

    private var arena: some View {
        GeometryReader { geo in
            let layout = SnapLayout(size: geo.size)
            ZStack {
                DuoHalves()
                if showsTable {
                    table(layout)
                }
                if isPlaying {
                    TouchSurface { touch in
                        guard touch.kind == .down, let hit = SnapLayout(size: touch.size).slot(at: touch.point) else { return }
                        game.tap(side: hit.side, slot: hit.slot)
                    }
                    .accessibilityIdentifier("snap-pad")
                }
                seats
                overlay
                DuoQuitButton {
                    asking = true
                }
            }
        }
        .ignoresSafeArea(.keyboard)
    }

    /// The two hands and the piles in the middle.
    private func table(_ layout: SnapLayout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<2, id: \.self) { side in
                ForEach(0..<SnapRace.handSize, id: \.self) { slot in
                    let frame = layout.frame(side: side, slot: slot)
                    handCard(side: side, slot: slot, width: layout.cardWidth)
                        .rotationEffect(.degrees(side == 1 ? 180 : 0))
                        .position(x: frame.midX, y: frame.midY)
                }
            }
            ForEach(0..<2, id: \.self) { pile in
                let center = layout.pileCenter(pile)
                pileCard(pile, width: layout.pileWidth)
                    .rotationEffect(.degrees(90))
                    .position(x: center.x, y: center.y)
            }
            if game.stuck {
                let center = CGPoint(x: layout.size.width / 2, y: layout.size.height / 2)
                let away = layout.pileWidth / 2 + 34
                stuckLabel
                    .rotationEffect(.degrees(180))
                    .position(x: center.x, y: center.y - away)
                stuckLabel
                    .position(x: center.x, y: center.y + away)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .animation(.spring(response: 0.22, dampingFraction: 0.8), value: game.race)
        .animation(.easeOut(duration: 0.15), value: game.frozen)
    }

    @ViewBuilder
    private func handCard(side: Int, slot: Int, width: CGFloat) -> some View {
        if let card = game.race.hands[side][slot] {
            PlayingCardView(card: card, width: width)
                .id(card.id)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
                .opacity(game.frozen[side] ? 0.4 : 1)
        } else {
            RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.25), style: StrokeStyle(lineWidth: 2.5, dash: [6, 6]))
                .frame(width: width, height: width * 1.4)
        }
    }

    @ViewBuilder
    private func pileCard(_ pile: Int, width: CGFloat) -> some View {
        if let card = game.race.top(pile) {
            PlayingCardView(card: card, width: width)
                .id(card.id)
                .transition(.scale(scale: 1.25).combined(with: .opacity))
        }
    }

    private var stuckLabel: some View {
        Text(L("snap.stuck"))
            .font(Theme.rounded(15, .black))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .stickerCapsule(Theme.gold, depth: 3, line: 2)
    }

    /// Each player's name, races won and cards left, at their own end and the right way up for them.
    private var seats: some View {
        VStack {
            DuoBadge(name: game.names[1], wins: game.wins[1], toWin: game.toWin, note: note(1))
                .rotationEffect(.degrees(180))
            Spacer()
            DuoBadge(name: game.names[0], wins: game.wins[0], toWin: game.toWin, note: note(0))
        }
        .padding(.vertical, 10)
        .allowsHitTesting(false)
    }

    private func note(_ side: Int) -> String {
        guard showsTable else { return "" }
        if game.frozen[side] { return L("snap.frozen") }
        return L("snap.left", ["n": String(game.race.left(side))])
    }

    @ViewBuilder
    private var overlay: some View {
        switch game.phase {
        case .intro:
            VStack(spacing: 18) {
                DuoCard(title: HomeGame.snap.title, how: L("snap.how"))
                    .rotationEffect(.degrees(180))
                Button(L("faceoff.ready")) {
                    model.tap()
                    game.ready()
                }
                .buttonStyle(BigButtonStyle.white)
                .frame(maxWidth: 240)
                .accessibilityIdentifier("snap-ready")
                DuoCard(title: HomeGame.snap.title, how: L("snap.how"))
            }
            .padding(.horizontal, 24)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
        case .countdown(let number):
            VStack(spacing: 60) {
                CountNumber(number: number)
                    .rotationEffect(.degrees(180))
                CountNumber(number: number)
            }
            .allowsHitTesting(false)
        case .result(let winner):
            VStack(spacing: 0) {
                ResultShout(text: L(winner == 1 ? "snap.result.win" : "snap.result.lose"), won: winner == 1)
                    .rotationEffect(.degrees(180))
                    .frame(maxHeight: .infinity)
                ResultShout(text: L(winner == 0 ? "snap.result.win" : "snap.result.lose"), won: winner == 0)
                    .frame(maxHeight: .infinity)
            }
            .allowsHitTesting(false)
            .accessibilityIdentifier("snap-result")
        case .playing, .over:
            EmptyView()
        }
    }
}
