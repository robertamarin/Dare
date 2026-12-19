import SwiftUI

// Pair Up: a memory game for two on one phone. Eighteen cards lie face down. Take turns flipping
// two: a pair is yours and you go again, anything else goes back face down. Nine pairs, so
// there is always a winner.

// MARK: The rules

struct PairBoard: Equatable {
    static let pairs = 9
    static let columns = 3

    /// The stickers that can be on a card. Nine of them are dealt each game.
    static let art = [
        "Icon-peek-zoo", "Icon-peek-food", "Icon-peek-world", "Icon-peek-hum", "Icon-peek-mix",
        "Icon-peek-jobs", "Icon-skull", "Icon-target", "Icon-chicken", "Icon-crown",
        "Icon-chaos", "Icon-trophy", "Icon-fishbowl-goldfish", "Icon-fishbowl-jellyfish", "Icon-game-night",
        "Icon-heart", "Icon-spicy", "Icon-family", "Icon-guys", "Icon-truths",
        "Icon-spoons-slow", "Icon-tv", "Icon-lock", "Icon-game-doodle", "Icon-camera",
        "Icon-stopwatch", "Icon-megaphone", "Icon-night-crasher", "Icon-heat-chill", "Icon-masks"
    ]

    struct Card: Equatable {
        let face: Int
        /// Who found this card's pair. Nil while it is still in play.
        var owner: Int?
    }

    /// What turning a card over did.
    enum Outcome: Equatable {
        /// The first card of a turn.
        case first
        case match
        case miss
    }

    private(set) var cards: [Card]
    private(set) var turn: Int
    /// The cards turned up this turn. Two of them means a miss that is still on show.
    private(set) var up: [Int] = []
    private(set) var scores = [0, 0]
    /// How many times two cards have been turned over, hit or miss.
    private(set) var tries = 0

    /// A board with the faces in a given order, two of each.
    init(first: Int, faces: [Int]) {
        cards = faces.map { Card(face: $0, owner: nil) }
        turn = first
    }

    /// A shuffled board of nine pairs.
    init(first: Int) {
        let picked = Array(Array(0..<PairBoard.art.count).shuffled().prefix(PairBoard.pairs))
        self.init(first: first, faces: (picked + picked).shuffled())
    }

    /// Every pair side by side, for the walkthrough.
    static var ordered: [Int] {
        (0..<pairs).flatMap { [$0, $0] }
    }

    var isOver: Bool {
        cards.allSatisfy { $0.owner != nil }
    }

    /// Whoever found more pairs, once every pair is found.
    var winner: Int? {
        guard isOver, scores[0] != scores[1] else { return nil }
        return scores[0] > scores[1] ? 0 : 1
    }

    /// A miss is on show: nothing can be turned over until it is put back.
    var waiting: Bool { up.count == 2 }

    func isUp(_ index: Int) -> Bool {
        cards[index].owner != nil || up.contains(index)
    }

    @discardableResult
    mutating func flip(_ index: Int) -> Outcome? {
        guard cards.indices.contains(index), !waiting, !isUp(index) else { return nil }
        guard let first = up.first else {
            up = [index]
            return .first
        }
        tries += 1
        if cards[first].face == cards[index].face {
            cards[first].owner = turn
            cards[index].owner = turn
            scores[turn] += 1
            up = []
            return .match
        }
        up.append(index)
        return .miss
    }

    /// The two that did not match go back face down, and the other player is up.
    mutating func settle() {
        guard waiting else { return }
        up = []
        turn = 1 - turn
    }
}

// MARK: The game on screen

@Observable
final class PairGame {
    enum Phase: Equatable {
        case playing, over
    }

    let names: [String]
    private(set) var board: PairBoard
    private(set) var phase = Phase.playing
    /// What the last card turned over did, for the line under the names.
    private(set) var last: PairBoard.Outcome?
    /// Who flipped first this game. The loser starts the next one.
    private(set) var starter = 0
    /// Games won since the two sat down. Rematches keep counting.
    private(set) var wins = [0, 0]
    @ObservationIgnored private var ticket = 0
    @ObservationIgnored private let quick: Bool

    init(names: [String], quick: Bool = AppModel.isUITest) {
        self.names = names
        self.quick = quick
        board = quick ? PairBoard(first: 0, faces: PairBoard.ordered) : PairBoard(first: 0)
    }

    var winner: Int? { board.winner }
    var loser: Int? { board.winner.map { 1 - $0 } }

    func tap(_ index: Int) {
        guard phase == .playing else { return }
        // A tap while a miss is on show puts it back early.
        if board.waiting {
            settle()
            return
        }
        guard let outcome = board.flip(index) else { return }
        last = outcome
        switch outcome {
        case .first:
            PartyFX.play(.pick)
        case .match:
            PartyFX.play(.strike)
        case .miss:
            PartyFX.play(.pick)
            let mine = ticket
            DispatchQueue.main.asyncAfter(deadline: .now() + (quick ? 0.8 : 1.3)) { [weak self] in
                guard let self = self, self.ticket == mine else { return }
                self.settle()
            }
        }
        guard board.isOver else { return }
        if let winner = board.winner {
            wins[winner] += 1
        }
        // A moment to look at the board before the screen changes.
        let mine = ticket
        DispatchQueue.main.asyncAfter(deadline: .now() + (quick ? 1.0 : 1.6)) { [weak self] in
            guard let self = self, self.ticket == mine else { return }
            self.phase = .over
            PartyFX.play(.win)
        }
    }

    /// Puts a miss back face down and hands the turn over.
    func settle() {
        guard phase == .playing, board.waiting else { return }
        ticket += 1
        board.settle()
        last = nil
    }

    func rematch() {
        ticket += 1
        starter = loser ?? (1 - starter)
        board = quick ? PairBoard(first: starter, faces: PairBoard.ordered) : PairBoard(first: starter)
        last = nil
        phase = .playing
    }

    /// Leaving the game: nothing may fire afterwards.
    func stop() {
        ticket += 1
    }

    var nightResult: NightResult? {
        guard let winner = winner, let loser = loser else { return nil }
        return NightResult(game: "pairs", players: names, winners: [names[winner]], losers: [names[loser]])
    }
}

// MARK: Screen

/// A card that turns over: the back shows until it is halfway round, then the front.
private struct FlipCard<Front: View, Back: View>: View, Animatable {
    /// 0 is face down, 1 is face up.
    var turned: Double
    let front: Front
    let back: Back

    var animatableData: Double {
        get { turned }
        set { turned = newValue }
    }

    var body: some View {
        ZStack {
            back
                .opacity(turned < 0.5 ? 1 : 0)
            front
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(turned < 0.5 ? 0 : 1)
        }
        .rotation3DEffect(.degrees(turned * 180), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
    }
}

struct PairUpView: View {
    @Environment(AppModel.self) private var model
    let game: PairGame
    @State private var asking = false

    var body: some View {
        Group {
            if game.phase == .over {
                over
            } else {
                table
            }
        }
        .duoStage()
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

    @ViewBuilder
    private var over: some View {
        if let winner = game.winner, let loser = game.loser {
            DuoOver(
                game: .pairs,
                title: L("pairs.over.title", ["name": game.names[winner]]),
                detail: L("pairs.over.detail", [
                    "name": game.names[winner],
                    "a": String(game.board.scores[winner]),
                    "loser": game.names[loser],
                    "b": String(game.board.scores[loser])
                ]),
                loser: game.names[loser],
                night: game.nightResult,
                again: { game.rematch() }
            )
        } else {
            DuoOver(
                game: .pairs,
                title: L("pairs.over.draw"),
                detail: L("pairs.over.draw.detail"),
                loser: nil,
                night: nil,
                again: { game.rematch() }
            )
        }
    }

    private var table: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    asking = true
                } label: {
                    Glyph("close", size: 18)
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Theme.surface2, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("duo.quit.title"))
                .accessibilityIdentifier("pairs-quit")
                StickerIcon(name: HomeGame.pairs.icon, size: 44)
                Text(HomeGame.pairs.title)
                    .font(Theme.rounded(22, .black))
                    .hardShadow(2)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                chip(0)
                chip(1)
            }
            Text(status)
                .font(Theme.rounded(21, .black))
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .hardShadow(2)
                .frame(maxWidth: .infinity, minHeight: 30)
                .accessibilityIdentifier("pairs-status")
            grid
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private var status: String {
        let name = game.names[game.board.turn]
        if game.board.isOver {
            if let winner = game.winner { return L("pairs.win", ["name": game.names[winner]]) }
            return L("pairs.over.draw")
        }
        switch game.last {
        case .match?: return L("pairs.match", ["name": name])
        case .miss?: return L("pairs.miss")
        case .first?: return L("pairs.second", ["name": name])
        case nil: return L("pairs.turn", ["name": name])
        }
    }

    /// A player's name, color and pairs. The one whose turn it is lights up.
    private func chip(_ side: Int) -> some View {
        let active = game.board.turn == side && !game.board.isOver
        return HStack(spacing: 8) {
            Circle()
                .fill(FaceOffLook.colors[side])
                .frame(width: 22, height: 22)
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
            Text(game.names[side])
                .font(Theme.rounded(17, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(String(game.board.scores[side]))
                .font(Theme.rounded(17, .black))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(minWidth: 30, minHeight: 28)
                .background(Theme.ink.opacity(0.75), in: Capsule())
                .accessibilityIdentifier("pairs-score-\(side)")
        }
        .foregroundStyle(active ? Theme.ink : .white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
        .sticker(active ? Theme.gold : Theme.surface2, radius: 16, depth: active ? 4 : 2, line: 2.5)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: active)
    }

    /// Three cards across, as tall as the screen allows.
    private var grid: some View {
        GeometryReader { geo in
            let gap: CGFloat = 9
            let across = PairBoard.columns
            let down = max(1, (game.board.cards.count + across - 1) / across)
            let width = max(40, (geo.size.width - gap * CGFloat(across - 1)) / CGFloat(across))
            let tall = (geo.size.height - gap * CGFloat(down - 1)) / CGFloat(down)
            let height = max(36, min(width * 1.15, tall))
            VStack(spacing: gap) {
                ForEach(0..<down, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<across, id: \.self) { column in
                            let index = row * across + column
                            if index < game.board.cards.count {
                                card(index, width: width, height: height)
                            } else {
                                Color.clear.frame(width: width, height: height)
                            }
                        }
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
        }
    }

    private func card(_ index: Int, width: CGFloat, height: CGFloat) -> some View {
        let card = game.board.cards[index]
        let up = game.board.isUp(index)
        let plate: Color = card.owner.map { FaceOffLook.colors[$0] } ?? Theme.paper
        let art = PairBoard.art[card.face % PairBoard.art.count]
        return Button {
            game.tap(index)
        } label: {
            FlipCard(
                turned: up ? 1 : 0,
                front: StickerIcon(name: art, size: min(width, height) * 0.74)
                    .frame(width: width, height: height - 5)
                    .sticker(plate, radius: 16, depth: 3, line: 2.5),
                back: RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.white.opacity(0.28))
                    .frame(width: min(width, height) * 0.26, height: min(width, height) * 0.26)
                    .rotationEffect(.degrees(45))
                    .frame(width: width, height: height - 5)
                    .sticker(HomeGame.pairs.accent, radius: 16, depth: 5, line: 2.5)
            )
            .padding(.bottom, 5)
            .animation(.easeInOut(duration: 0.28), value: up)
            .animation(.easeInOut(duration: 0.2), value: card.owner)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(up ? "a11y.card.up" : "a11y.card.down", ["n": String(index + 1)]))
        .accessibilityIdentifier("pairs-card-\(index)")
        .accessibilityLabel(up ? art.replacingOccurrences(of: "Icon-", with: "") : L("pairs.card.down"))
    }
}
