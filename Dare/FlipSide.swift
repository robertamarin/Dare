import SwiftUI

// Flip Side: a disc flipping board game for two on one phone. Place a disc so that it traps a
// straight line of the other player's discs between two of yours, and they all flip to your
// color. When nobody can move, most discs wins.

// MARK: The rules

struct DiscBoard: Equatable {
    /// Squares along each side.
    static let size = 6
    /// The eight ways a line can run from a square.
    static let ways: [(Int, Int)] = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]

    /// Whose disc is on each square, row by row.
    private(set) var cells: [Int?]
    private(set) var turn: Int
    /// The square the last disc went on.
    private(set) var last: Int?
    /// The discs the last move flipped.
    private(set) var flipped: [Int] = []
    /// The player who just had to miss a turn because they had nowhere to go.
    private(set) var passed: Int?

    /// The opening position: two discs each in the middle, crossed.
    init(first: Int) {
        let size = DiscBoard.size
        var start: [Int?] = Array(repeating: nil, count: size * size)
        let low = size / 2 - 1
        let high = size / 2
        start[low * size + low] = 1
        start[high * size + high] = 1
        start[low * size + high] = 0
        start[high * size + low] = 0
        cells = start
        turn = first
    }

    /// Any position, for the tests.
    init(cells: [Int?], turn: Int) {
        self.cells = cells
        self.turn = turn
    }

    private func owner(_ column: Int, _ row: Int) -> Int? {
        let size = DiscBoard.size
        guard (0..<size).contains(column), (0..<size).contains(row) else { return nil }
        return cells[row * size + column]
    }

    /// The discs that would flip if this player went on this square. Empty means they cannot go there.
    func flips(for player: Int, at cell: Int) -> [Int] {
        let size = DiscBoard.size
        guard cells.indices.contains(cell), cells[cell] == nil else { return [] }
        let column = cell % size
        let row = cell / size
        var all: [Int] = []
        for way in DiscBoard.ways {
            var run: [Int] = []
            var x = column + way.0
            var y = row + way.1
            while owner(x, y) == 1 - player {
                run.append(y * size + x)
                x += way.0
                y += way.1
            }
            if !run.isEmpty, owner(x, y) == player {
                all.append(contentsOf: run)
            }
        }
        return all
    }

    /// Every square this player could go on.
    func moves(for player: Int) -> [Int] {
        cells.indices.filter { !flips(for: player, at: $0).isEmpty }
    }

    func count(_ player: Int) -> Int {
        cells.filter { $0 == player }.count
    }

    /// Nobody has anywhere to go.
    var isOver: Bool {
        moves(for: 0).isEmpty && moves(for: 1).isEmpty
    }

    /// Whoever has more discs at the end. Nil while it is going, and nil when it is level.
    var winner: Int? {
        guard isOver, count(0) != count(1) else { return nil }
        return count(0) > count(1) ? 0 : 1
    }

    /// Places a disc for the player to move. False if nothing would flip.
    @discardableResult
    mutating func play(_ cell: Int) -> Bool {
        let won = flips(for: turn, at: cell)
        guard !won.isEmpty else { return false }
        cells[cell] = turn
        for index in won {
            cells[index] = turn
        }
        last = cell
        flipped = won
        let other = 1 - turn
        if !moves(for: other).isEmpty {
            turn = other
            passed = nil
        } else if !moves(for: turn).isEmpty {
            // The other player is stuck, so the same one goes again.
            passed = other
        } else {
            passed = nil
        }
        return true
    }
}

// MARK: The game on screen

@Observable
final class FlipGame {
    enum Phase: Equatable {
        case playing, over
    }

    let names: [String]
    private(set) var board = DiscBoard(first: 0)
    private(set) var phase = Phase.playing
    /// Who went first this game. The loser starts the next one.
    private(set) var starter = 0
    /// Games won since the two sat down. Rematches keep counting.
    private(set) var wins = [0, 0]
    @ObservationIgnored private var ticket = 0

    init(names: [String]) {
        self.names = names
    }

    var winner: Int? { board.winner }
    var loser: Int? { board.winner.map { 1 - $0 } }

    func play(_ cell: Int) {
        guard phase == .playing, board.play(cell) else { return }
        guard board.isOver else {
            PartyFX.play(board.passed == nil ? .pick : .twist)
            return
        }
        PartyFX.play(.strike)
        if let winner = board.winner {
            wins[winner] += 1
        }
        // A moment to look at the board before the screen changes.
        let mine = ticket
        DispatchQueue.main.asyncAfter(deadline: .now() + (AppModel.isUITest ? 1.2 : 2.0)) { [weak self] in
            guard let self = self, self.ticket == mine else { return }
            self.phase = .over
            PartyFX.play(.win)
        }
    }

    func rematch() {
        ticket += 1
        starter = loser ?? (1 - starter)
        board = DiscBoard(first: starter)
        phase = .playing
    }

    /// Leaving the game: nothing may fire afterwards.
    func stop() {
        ticket += 1
    }

    var nightResult: NightResult? {
        guard let winner = winner, let loser = loser else { return nil }
        return NightResult(game: "flip", players: names, winners: [names[winner]], losers: [names[loser]])
    }
}

// MARK: Screen

struct FlipSideView: View {
    @Environment(AppModel.self) private var model
    let game: FlipGame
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
                game: .flip,
                title: L("flip.over.title", ["name": game.names[winner]]),
                detail: L("flip.over.detail", [
                    "name": game.names[winner],
                    "a": String(game.board.count(winner)),
                    "loser": game.names[loser],
                    "b": String(game.board.count(loser))
                ]),
                loser: game.names[loser],
                night: game.nightResult,
                again: { game.rematch() }
            )
        } else {
            DuoOver(
                game: .flip,
                title: L("flip.over.draw"),
                detail: L("flip.over.draw.detail"),
                loser: nil,
                night: nil,
                again: { game.rematch() }
            )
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
                .accessibilityIdentifier("flip-quit")
                StickerIcon(name: HomeGame.flip.icon, size: 44)
                Text(HomeGame.flip.title)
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
                .minimumScaleFactor(0.55)
                .hardShadow(2)
                .frame(maxWidth: .infinity, minHeight: 32)
                .accessibilityIdentifier("flip-status")
            boardView
            Text(L("flip.hint"))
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
        if game.board.isOver {
            if let winner = game.winner { return L("flip.win", ["name": game.names[winner]]) }
            return L("flip.over.draw")
        }
        let name = game.names[game.board.turn]
        if let stuck = game.board.passed {
            return L("flip.pass", ["other": game.names[stuck], "name": name])
        }
        return L("flip.turn", ["name": name])
    }

    /// A player's name, color and discs. The one whose turn it is lights up.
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
            Text(String(game.board.count(side)))
                .font(Theme.rounded(17, .black))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(minWidth: 30, minHeight: 28)
                .background(Theme.ink.opacity(0.75), in: Capsule())
                .accessibilityIdentifier("flip-score-\(side)")
        }
        .foregroundStyle(active ? Theme.ink : .white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
        .sticker(active ? Theme.gold : Theme.surface2, radius: 16, depth: active ? 4 : 2, line: 2.5)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: active)
    }

    /// Six squares by six. The dots are where the player to move can go.
    private var boardView: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let gap: CGFloat = 5
            let across = CGFloat(DiscBoard.size)
            let cell = max(20, (side - 24 - gap * (across - 1)) / across)
            let spots: Set<Int> = game.phase == .playing ? Set(game.board.moves(for: game.board.turn)) : []
            VStack(spacing: gap) {
                ForEach(0..<DiscBoard.size, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<DiscBoard.size, id: \.self) { column in
                            let index = row * DiscBoard.size + column
                            square(index, size: cell, canGo: spots.contains(index))
                        }
                    }
                }
            }
            .padding(12)
            .sticker(Color(hex: "#3B2A9E"), radius: 24, depth: 6)
            .animation(.easeInOut(duration: 0.25), value: game.board)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(.bottom, 6)
    }

    private func square(_ index: Int, size: CGFloat, canGo: Bool) -> some View {
        let owner = game.board.cells[index]
        let isLast = game.board.last == index
        let dotColor = FaceOffLook.colors[game.board.turn].opacity(0.75)
        let place = L("a11y.cell", ["r": String(index / DiscBoard.size + 1), "c": String(index % DiscBoard.size + 1)])
        let holder = owner.map { game.names[$0] } ?? L("a11y.empty")
        return Button {
            game.play(index)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.ink.opacity(0.5))
                if let owner = owner {
                    Circle()
                        .fill(FaceOffLook.colors[owner])
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 3).padding(5))
                        .overlay(Circle().strokeBorder(isLast ? Color.white : Theme.ink, lineWidth: isLast ? 3.5 : 2.5))
                        .padding(4)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                } else if canGo {
                    Circle()
                        .fill(dotColor)
                        .frame(width: size * 0.26, height: size * 0.26)
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
                }
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(place + ", " + holder)
        .accessibilityIdentifier(canGo ? "flip-move-\(index)" : "flip-cell-\(index)")
    }
}
