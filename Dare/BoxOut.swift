import SwiftUI

// Box Out: dots and boxes for two on one phone. Take turns drawing a line between two dots.
// Draw the fourth side of a box and it is yours, and you go again. Twenty five boxes, so
// there is always a winner.

// MARK: The rules

struct BoxBoard: Equatable {
    /// Boxes along each side.
    static let size = 5

    /// One line between two dots that sit next to each other.
    struct Line: Hashable {
        /// True for a line that runs left to right, false for one that runs top to bottom.
        let across: Bool
        /// The dot the line starts at: its left end, or its top end.
        let column: Int
        let row: Int
    }

    /// Every line on the board: the ones across first, row by row, then the ones down.
    static let lines: [Line] = {
        var all: [Line] = []
        for row in 0...size {
            for column in 0..<size {
                all.append(Line(across: true, column: column, row: row))
            }
        }
        for row in 0..<size {
            for column in 0...size {
                all.append(Line(across: false, column: column, row: row))
            }
        }
        return all
    }()

    /// Who drew each line.
    private(set) var drawn: [Line: Int] = [:]
    /// Who closed each box, row by row. Nil while it is open.
    private(set) var boxes: [Int?] = Array(repeating: nil, count: BoxBoard.size * BoxBoard.size)
    private(set) var turn: Int
    private(set) var scores = [0, 0]
    private(set) var last: Line?

    init(first: Int) {
        turn = first
    }

    static func isReal(_ line: Line) -> Bool {
        if line.across {
            return (0..<size).contains(line.column) && (0...size).contains(line.row)
        }
        return (0...size).contains(line.column) && (0..<size).contains(line.row)
    }

    /// The four sides of a box.
    static func sides(column: Int, row: Int) -> [Line] {
        [
            Line(across: true, column: column, row: row),
            Line(across: true, column: column, row: row + 1),
            Line(across: false, column: column, row: row),
            Line(across: false, column: column + 1, row: row)
        ]
    }

    /// The one or two boxes a line is a side of, as places in `boxes`.
    static func touching(_ line: Line) -> [Int] {
        var found: [Int] = []
        let first = line.across ? (line.column, line.row - 1) : (line.column - 1, line.row)
        let second = (line.column, line.row)
        for box in [first, second] where (0..<size).contains(box.0) && (0..<size).contains(box.1) {
            found.append(box.1 * size + box.0)
        }
        return found
    }

    func owner(column: Int, row: Int) -> Int? {
        boxes[row * BoxBoard.size + column]
    }

    func sidesDrawn(column: Int, row: Int) -> Int {
        BoxBoard.sides(column: column, row: row).filter { drawn[$0] != nil }.count
    }

    var isOver: Bool {
        drawn.count == BoxBoard.lines.count
    }

    /// Whoever closed more boxes, once every line is drawn.
    var winner: Int? {
        guard isOver, scores[0] != scores[1] else { return nil }
        return scores[0] > scores[1] ? 0 : 1
    }

    /// Draws a line. Returns how many boxes it closed, or nil if it cannot be drawn.
    @discardableResult
    mutating func draw(_ line: Line) -> Int? {
        guard BoxBoard.isReal(line), drawn[line] == nil else { return nil }
        drawn[line] = turn
        last = line
        var closed = 0
        for box in BoxBoard.touching(line) where boxes[box] == nil {
            let column = box % BoxBoard.size
            let row = box / BoxBoard.size
            if sidesDrawn(column: column, row: row) == 4 {
                boxes[box] = turn
                closed += 1
            }
        }
        scores[turn] += closed
        if closed == 0 {
            turn = 1 - turn
        }
        return closed
    }
}

// MARK: The game on screen

@Observable
final class BoxGame {
    enum Phase: Equatable {
        case playing, over
    }

    let names: [String]
    private(set) var board = BoxBoard(first: 0)
    private(set) var phase = Phase.playing
    /// How many boxes the last line closed, for the line under the names.
    private(set) var closed = 0
    /// Who drew first this game. The loser starts the next one.
    private(set) var starter = 0
    /// Games won since the two sat down. Rematches keep counting.
    private(set) var wins = [0, 0]
    @ObservationIgnored private var ticket = 0

    init(names: [String]) {
        self.names = names
    }

    var winner: Int? { board.winner }
    var loser: Int? { board.winner.map { 1 - $0 } }

    func draw(_ line: BoxBoard.Line) {
        guard phase == .playing, let made = board.draw(line) else { return }
        closed = made
        PartyFX.play(made > 0 ? .strike : .pick)
        guard board.isOver else { return }
        if let winner = board.winner {
            wins[winner] += 1
        }
        // A moment to look at the board before the screen changes.
        let mine = ticket
        DispatchQueue.main.asyncAfter(deadline: .now() + (AppModel.isUITest ? 1.2 : 1.8)) { [weak self] in
            guard let self = self, self.ticket == mine else { return }
            self.phase = .over
            PartyFX.play(.win)
        }
    }

    func rematch() {
        ticket += 1
        starter = loser ?? (1 - starter)
        board = BoxBoard(first: starter)
        closed = 0
        phase = .playing
    }

    /// Leaving the game: nothing may fire afterwards.
    func stop() {
        ticket += 1
    }

    var nightResult: NightResult? {
        guard let winner = winner, let loser = loser else { return nil }
        return NightResult(game: "boxes", players: names, winners: [names[winner]], losers: [names[loser]])
    }
}

// MARK: Screen

/// The part of the board that belongs to one line: widest at its middle, a point at each dot.
private struct LineReach: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct BoxOutView: View {
    @Environment(AppModel.self) private var model
    let game: BoxGame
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
                game: .boxes,
                title: L("boxes.over.title", ["name": game.names[winner]]),
                detail: L("boxes.over.detail", [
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
                game: .boxes,
                title: L("boxes.over.draw"),
                detail: L("boxes.over.draw.detail"),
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
                .accessibilityIdentifier("boxes-quit")
                StickerIcon(name: HomeGame.boxes.icon, size: 44)
                Text(HomeGame.boxes.title)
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
                .accessibilityIdentifier("boxes-status")
            boardView
            Text(L("boxes.hint"))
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
            if let winner = game.winner { return L("boxes.win", ["name": game.names[winner]]) }
            return L("boxes.over.draw")
        }
        let name = game.names[game.board.turn]
        if game.closed > 1 { return L("boxes.again.two", ["name": name]) }
        if game.closed == 1 { return L("boxes.again", ["name": name]) }
        return L("boxes.turn", ["name": name])
    }

    /// A player's name, color and boxes. The one whose turn it is lights up.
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
                .accessibilityIdentifier("boxes-score-\(side)")
        }
        .foregroundStyle(active ? Theme.ink : .white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
        .sticker(active ? Theme.gold : Theme.surface2, radius: 16, depth: active ? 4 : 2, line: 2.5)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: active)
    }

    // MARK: The board

    /// Where a dot sits, counted in boxes from the top left dot.
    private func spot(_ column: CGFloat, _ row: CGFloat, cell: CGFloat, pad: CGFloat) -> CGPoint {
        CGPoint(x: pad + column * cell, y: pad + row * cell)
    }

    private func middle(of line: BoxBoard.Line, cell: CGFloat, pad: CGFloat) -> CGPoint {
        let column = CGFloat(line.column) + (line.across ? 0.5 : 0)
        let row = CGFloat(line.row) + (line.across ? 0 : 0.5)
        return spot(column, row, cell: cell, pad: pad)
    }

    private func middle(ofBox index: Int, cell: CGFloat, pad: CGFloat) -> CGPoint {
        let column = CGFloat(index % BoxBoard.size) + 0.5
        let row = CGFloat(index / BoxBoard.size) + 0.5
        return spot(column, row, cell: cell, pad: pad)
    }

    private func dot(_ index: Int, cell: CGFloat, pad: CGFloat) -> CGPoint {
        let across = BoxBoard.size + 1
        return spot(CGFloat(index % across), CGFloat(index / across), cell: cell, pad: pad)
    }

    private var boardView: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let pad: CGFloat = 24
            let cell = max(20, (side - pad * 2) / CGFloat(BoxBoard.size))
            let dots = (BoxBoard.size + 1) * (BoxBoard.size + 1)
            ZStack {
                ForEach(0..<(BoxBoard.size * BoxBoard.size), id: \.self) { index in
                    boxView(index, cell: cell)
                        .position(middle(ofBox: index, cell: cell, pad: pad))
                }
                ForEach(BoxBoard.lines, id: \.self) { line in
                    lineView(line, cell: cell)
                        .position(middle(of: line, cell: cell, pad: pad))
                }
                ForEach(0..<dots, id: \.self) { index in
                    Circle()
                        .fill(Color.white)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
                        .position(dot(index, cell: cell, pad: pad))
                        .allowsHitTesting(false)
                }
            }
            .frame(width: side, height: side)
            .sticker(Color(hex: "#3B2A9E"), radius: 24, depth: 6)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: game.board)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(.bottom, 6)
    }

    /// A closed box, in its owner's color with their initial.
    @ViewBuilder
    private func boxView(_ index: Int, cell: CGFloat) -> some View {
        if let owner = game.board.boxes[index] {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(FaceOffLook.colors[owner])
                .overlay(
                    Text(String(game.names[owner].prefix(1)).uppercased())
                        .font(Theme.rounded(cell * 0.42, .black))
                        .foregroundStyle(Color.white)
                        .hardShadow(2)
                )
                .frame(width: cell - 16, height: cell - 16)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
                .allowsHitTesting(false)
        }
    }

    /// One line: faint until someone draws it, then in their color. The newest has a white edge.
    private func lineView(_ line: BoxBoard.Line, cell: CGFloat) -> some View {
        let owner = game.board.drawn[line]
        let long = cell - 16
        let thick: CGFloat = owner == nil ? 7 : 10
        let fill: Color = owner.map { FaceOffLook.colors[$0] } ?? Color.white.opacity(0.16)
        let edge: Color = game.board.last == line ? Color.white : (owner == nil ? Color.clear : Theme.ink)
        let reach = cell * 0.74
        return Button {
            game.draw(line)
        } label: {
            Capsule()
                .fill(fill)
                .overlay(Capsule().strokeBorder(edge, lineWidth: 2))
                .frame(width: line.across ? long : thick, height: line.across ? thick : long)
                .frame(width: line.across ? cell : reach, height: line.across ? reach : cell)
                .contentShape(LineReach())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(line.across ? "a11y.line.across" : "a11y.line.down", ["c": String(line.column + 1), "r": String(line.row + 1)]))
        .accessibilityIdentifier("boxes-\(line.across ? "h" : "v")-\(line.column)-\(line.row)")
    }
}
