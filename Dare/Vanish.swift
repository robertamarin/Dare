import SwiftUI

// Vanish: three in a row for two on one phone, with a twist. Each player keeps only three marks
// on the board. Place a fourth and the oldest one disappears, so the board never fills up and
// nobody can sit on a draw.

// MARK: The rules

struct VanishBoard: Equatable {
    /// How many marks a player keeps on the board.
    static let keep = 3
    /// After this many moves with no winner the board is cleared and the round starts over.
    static let longest = 60
    static let rows: [[Int]] = [
        [0, 1, 2], [3, 4, 5], [6, 7, 8],
        [0, 3, 6], [1, 4, 7], [2, 5, 8],
        [0, 4, 8], [2, 4, 6]
    ]

    /// Who holds each of the nine squares, row by row.
    private(set) var cells: [Int?] = Array(repeating: nil, count: 9)
    /// Each player's marks, oldest first.
    private(set) var marks: [[Int]] = [[], []]
    private(set) var turn: Int
    private(set) var moves = 0
    /// The three squares that won it. Empty until someone wins.
    private(set) var line: [Int] = []

    init(first: Int) {
        turn = first
    }

    var winner: Int? {
        line.first.flatMap { cells[$0] }
    }

    /// Too long with no winner: the round is called off.
    var isStuck: Bool {
        winner == nil && moves >= VanishBoard.longest
    }

    var isOver: Bool {
        winner != nil || isStuck
    }

    /// The mark that disappears when the player to move places their next one.
    var fading: Int? {
        guard !isOver, marks[turn].count >= VanishBoard.keep else { return nil }
        return marks[turn].first
    }

    func canPlay(_ cell: Int) -> Bool {
        !isOver && cells.indices.contains(cell) && cells[cell] == nil
    }

    /// Places a mark for the player to move. False if the square is taken or the round is over.
    @discardableResult
    mutating func play(_ cell: Int) -> Bool {
        guard canPlay(cell) else { return false }
        if marks[turn].count >= VanishBoard.keep {
            let oldest = marks[turn].removeFirst()
            cells[oldest] = nil
        }
        cells[cell] = turn
        marks[turn].append(cell)
        moves += 1
        let mine = turn
        let now = cells
        if let won = VanishBoard.rows.first(where: { row in row.allSatisfy { now[$0] == mine } }) {
            line = won
        } else {
            turn = 1 - turn
        }
        return true
    }
}

// MARK: The game on screen

@Observable
final class VanishGame {
    enum Phase: Equatable {
        case playing
        /// A round just ended: a moment to look before the board clears.
        case between
        case over
    }

    let names: [String]
    let toWin: Int
    private(set) var board = VanishBoard(first: 0)
    private(set) var phase = Phase.playing
    private(set) var wins = [0, 0]
    /// Who went first this round. The other one starts the next.
    private(set) var starter = 0
    @ObservationIgnored private var ticket = 0
    @ObservationIgnored private let quick: Bool

    init(names: [String], quick: Bool = AppModel.isUITest) {
        self.names = names
        self.quick = quick
        toWin = quick ? 2 : 3
    }

    var winner: Int? { wins.firstIndex { $0 >= toWin } }
    var loser: Int? { winner.map { 1 - $0 } }

    func play(_ cell: Int) {
        guard phase == .playing, board.play(cell) else { return }
        guard board.isOver else {
            PartyFX.play(.pick)
            return
        }
        if let won = board.winner {
            wins[won] += 1
            PartyFX.play(.strike)
        } else {
            PartyFX.play(.twist)
        }
        phase = .between
        let mine = ticket
        DispatchQueue.main.asyncAfter(deadline: .now() + (quick ? 1.2 : 1.8)) { [weak self] in
            guard let self = self, self.ticket == mine else { return }
            self.nextRound()
        }
    }

    /// Clears the board for the next round, or ends the game when someone has enough rounds.
    func nextRound() {
        guard phase == .between else { return }
        ticket += 1
        if winner != nil {
            phase = .over
            PartyFX.play(.win)
            return
        }
        // Whoever lost the round goes first. After a round that was called off, the other one does.
        starter = board.winner.map { 1 - $0 } ?? (1 - starter)
        board = VanishBoard(first: starter)
        phase = .playing
    }

    func rematch() {
        ticket += 1
        starter = loser ?? (1 - starter)
        wins = [0, 0]
        board = VanishBoard(first: starter)
        phase = .playing
    }

    /// Leaving the game: nothing may fire afterwards.
    func stop() {
        ticket += 1
    }

    var nightResult: NightResult? {
        guard let winner = winner, let loser = loser else { return nil }
        return NightResult(game: "vanish", players: names, winners: [names[winner]], losers: [names[loser]])
    }
}

// MARK: Screen

/// A player's mark: a ring for the first player, a cross for the second.
private struct VanishMark: View {
    let side: Int
    let size: CGFloat

    var body: some View {
        let color = FaceOffLook.colors[side]
        let thick = max(6, size * 0.2)
        ZStack {
            if side == 0 {
                Circle()
                    .strokeBorder(Theme.ink, lineWidth: thick + 5)
                Circle()
                    .strokeBorder(color, lineWidth: thick)
                    .padding(2.5)
            } else {
                bar(size * 1.1 + 5, thick + 5, Theme.ink, 45)
                bar(size * 1.1 + 5, thick + 5, Theme.ink, -45)
                bar(size * 1.1, thick, color, 45)
                bar(size * 1.1, thick, color, -45)
            }
        }
        .frame(width: size, height: size)
    }

    private func bar(_ long: CGFloat, _ thick: CGFloat, _ color: Color, _ degrees: Double) -> some View {
        Capsule()
            .fill(color)
            .frame(width: long, height: thick)
            .rotationEffect(.degrees(degrees))
    }
}

struct VanishView: View {
    @Environment(AppModel.self) private var model
    let game: VanishGame
    @State private var asking = false
    @State private var pulse = false

    var body: some View {
        Group {
            if game.phase == .over, let winner = game.winner, let loser = game.loser {
                DuoOver(
                    game: .vanish,
                    title: L("vanish.over.title", ["name": game.names[winner]]),
                    detail: L("vanish.over.detail", [
                        "a": String(game.wins[winner]),
                        "b": String(game.wins[loser]),
                        "name": game.names[loser]
                    ]),
                    loser: game.names[loser],
                    night: game.nightResult,
                    again: { game.rematch() }
                )
            } else {
                table
            }
        }
        .duoStage()
        .onAppear {
            Feedback.keepAwake(true)
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                pulse = true
            }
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

    private var table: some View {
        VStack(spacing: 14) {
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
                .accessibilityIdentifier("vanish-quit")
                StickerIcon(name: HomeGame.vanish.icon, size: 44)
                Text(HomeGame.vanish.title)
                    .font(Theme.rounded(22, .black))
                    .hardShadow(2)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                chip(0)
                chip(1)
            }
            // The play area sits in the middle of the room under the names, not hard against them.
            Spacer(minLength: 0)
            Text(status)
                .font(Theme.rounded(21, .black))
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .hardShadow(2)
                .frame(maxWidth: .infinity, minHeight: 32)
                .accessibilityIdentifier("vanish-status")
            boardView
            Text(L("vanish.hint"))
                .font(Theme.rounded(14, .semibold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.top, 10)
    }

    private var status: String {
        if let won = game.board.winner { return L("vanish.round", ["name": game.names[won]]) }
        if game.board.isStuck { return L("vanish.stuck") }
        return L("vanish.turn", ["name": game.names[game.board.turn]])
    }

    /// A player's mark, name and rounds won. The one whose turn it is lights up.
    private func chip(_ side: Int) -> some View {
        let active = game.board.turn == side && !game.board.isOver
        return HStack(spacing: 8) {
            VanishMark(side: side, size: 20)
            Text(game.names[side])
                .font(Theme.rounded(17, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: 4) {
                ForEach(0..<game.toWin, id: \.self) { pip in
                    Circle()
                        .fill(pip < game.wins[side] ? FaceOffLook.colors[side] : Color.white.opacity(0.3))
                        .frame(width: 11, height: 11)
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1.5))
                }
            }
        }
        .foregroundStyle(active ? Theme.ink : .white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 10)
        .sticker(active ? Theme.gold : Theme.surface2, radius: 16, depth: active ? 4 : 2, line: 2.5)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: active)
    }

    /// Three squares by three.
    private var boardView: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let gap: CGFloat = 10
            let cell = max(30, (side - 28 - gap * 2) / 3)
            VStack(spacing: gap) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<3, id: \.self) { column in
                            square(row * 3 + column, size: cell)
                        }
                    }
                }
            }
            .padding(14)
            .sticker(Color(hex: "#3B2A9E"), radius: 26, depth: 6)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: game.board)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(.bottom, 6)
    }

    private func square(_ index: Int, size: CGFloat) -> some View {
        let owner = game.board.cells[index]
        let fading = game.board.fading == index
        let won = game.board.line.contains(index)
        let dim = game.board.winner != nil && !won
        let place = L("a11y.cell", ["r": String(index / 3 + 1), "c": String(index % 3 + 1)])
        let holder = owner.map { game.names[$0] } ?? L("a11y.empty")
        return Button {
            game.play(index)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(won ? Theme.gold : Theme.ink.opacity(0.55))
                if let owner = owner {
                    VanishMark(side: owner, size: size * 0.56)
                        .opacity(fading ? (pulse ? 0.22 : 0.5) : (dim ? 0.45 : 1))
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(place + ", " + holder)
        .accessibilityIdentifier("vanish-cell-\(index)")
    }
}
