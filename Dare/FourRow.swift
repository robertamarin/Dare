import SwiftUI

// Four in a Row: two players share the phone and take turns dropping a disc into a column.
// Four of your own in a line, across, up or on a slant, wins. A full board with no line is a draw.
//
// This file also holds the pieces the one-phone games for two share: the ends of the phone,
// the name badges, the card that explains a round, and the screen at the end.

// MARK: The board

struct FourBoard: Equatable {
    struct Cell: Hashable {
        let column: Int
        let row: Int
    }

    static let columns = 7
    static let rows = 6
    /// Discs in a line to win.
    static let toWin = 4

    /// Each column from the bottom up: whose disc sits where.
    private(set) var cells: [[Int]]
    private(set) var turn: Int
    private(set) var winner: Int?
    /// The winning line, once there is one.
    private(set) var line: [Cell] = []
    private(set) var last: Cell?

    init(first: Int = 0) {
        cells = Array(repeating: [], count: FourBoard.columns)
        turn = first
    }

    func owner(_ column: Int, _ row: Int) -> Int? {
        guard cells.indices.contains(column), row >= 0, row < cells[column].count else { return nil }
        return cells[column][row]
    }

    var moves: Int { cells.reduce(0) { $0 + $1.count } }
    var isFull: Bool { cells.allSatisfy { $0.count >= FourBoard.rows } }
    var isOver: Bool { winner != nil || isFull }

    func canDrop(_ column: Int) -> Bool {
        !isOver && cells.indices.contains(column) && cells[column].count < FourBoard.rows
    }

    /// Drops the current player's disc. Returns where it landed, or nil if the column is full or the game is over.
    @discardableResult
    mutating func drop(_ column: Int) -> Cell? {
        guard canDrop(column) else { return nil }
        let cell = Cell(column: column, row: cells[column].count)
        cells[column].append(turn)
        last = cell
        if let found = winningLine(through: cell, for: turn) {
            winner = turn
            line = found
        } else {
            turn = 1 - turn
        }
        return cell
    }

    /// The line of this player's discs through a cell, if it is long enough to win.
    private func winningLine(through cell: Cell, for player: Int) -> [Cell]? {
        let ways = [(1, 0), (0, 1), (1, 1), (1, -1)]
        for way in ways {
            var run = [cell]
            for direction in [1, -1] {
                var column = cell.column + way.0 * direction
                var row = cell.row + way.1 * direction
                while owner(column, row) == player {
                    run.append(Cell(column: column, row: row))
                    column += way.0 * direction
                    row += way.1 * direction
                }
            }
            if run.count >= FourBoard.toWin { return run }
        }
        return nil
    }
}

// MARK: The game on screen

@Observable
final class FourGame {
    enum Phase: Equatable {
        case playing, over
    }

    let names: [String]
    private(set) var board = FourBoard(first: 0)
    private(set) var phase = Phase.playing
    /// Who dropped first this game. The loser starts the next one.
    private(set) var starter = 0
    /// Games won since the two sat down. Rematches keep counting.
    private(set) var wins = [0, 0]
    @ObservationIgnored private var ticket = 0

    init(names: [String]) {
        self.names = names
    }

    var winner: Int? { board.winner }
    var loser: Int? { board.winner.map { 1 - $0 } }

    func drop(_ column: Int) {
        guard phase == .playing, board.drop(column) != nil else { return }
        guard board.isOver else {
            PartyFX.play(.pick)
            return
        }
        PartyFX.play(board.winner == nil ? .twist : .strike)
        if let winner = board.winner {
            wins[winner] += 1
        }
        // A moment to look at the line before the screen changes.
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
        board = FourBoard(first: starter)
        phase = .playing
    }

    /// Leaving the game: nothing may fire afterwards.
    func stop() {
        ticket += 1
    }

    var nightResult: NightResult? {
        guard let winner = winner, let loser = loser else { return nil }
        return NightResult(game: "four", players: names, winners: [names[winner]], losers: [names[loser]])
    }
}

// MARK: Screen

struct FourRowView: View {
    @Environment(AppModel.self) private var model
    let game: FourGame
    @State private var asking = false

    var body: some View {
        Group {
            if game.phase == .over {
                DuoOver(
                    game: .four,
                    title: game.winner.map { L("four.over.title", ["name": game.names[$0]]) } ?? L("four.over.draw"),
                    detail: game.loser.map { L("four.over.detail", ["name": game.names[$0], "n": String(game.board.moves)]) } ?? L("four.over.draw.detail"),
                    loser: game.loser.map { game.names[$0] },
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
                .accessibilityIdentifier("four-quit")
                StickerIcon(name: HomeGame.four.icon, size: 44)
                Text(HomeGame.four.title)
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
                .font(Theme.rounded(22, .black))
                .multilineTextAlignment(.center)
                .hardShadow(2)
                .frame(maxWidth: .infinity, minHeight: 34)
                .accessibilityIdentifier("four-status")
            boardView
            Text(L("four.hint"))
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
        if let winner = game.winner { return L("four.win", ["name": game.names[winner]]) }
        if game.board.isFull { return L("four.draw") }
        return L("four.turn", ["name": game.names[game.board.turn]])
    }

    /// A player's name and color. The one whose turn it is lights up.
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
            // The running score, once there is one.
            if game.wins[0] + game.wins[1] > 0 {
                Text(String(game.wins[side]))
                    .font(Theme.rounded(15, .black))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(minWidth: 26, minHeight: 26)
                    .background(Theme.ink.opacity(0.75), in: Capsule())
                    .accessibilityIdentifier("four-wins-\(side)")
            }
        }
        .foregroundStyle(active ? Theme.ink : .white)
        .frame(maxWidth: .infinity, minHeight: 26)
        .padding(.vertical, 10)
        .padding(.horizontal, 10)
        .sticker(active ? Theme.gold : Theme.surface2, radius: 16, depth: active ? 4 : 2, line: 2.5)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: active)
    }

    /// Seven columns of six holes. A tap anywhere on a column drops a disc into it.
    private var boardView: some View {
        GeometryReader { geo in
            let gap: CGFloat = 6
            let across = CGFloat(FourBoard.columns)
            let cell = max(20, (geo.size.width - 24 - gap * (across - 1)) / across)
            HStack(spacing: gap) {
                ForEach(0..<FourBoard.columns, id: \.self) { column in
                    Button {
                        game.drop(column)
                    } label: {
                        VStack(spacing: gap) {
                            ForEach(0..<FourBoard.rows, id: \.self) { fromTop in
                                disc(column, FourBoard.rows - 1 - fromTop, size: cell)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("a11y.column", ["n": String(column + 1)]))
                    .accessibilityIdentifier("four-col-\(column)")
                }
            }
            .padding(12)
            .sticker(Color(hex: "#3B2A9E"), radius: 24, depth: 6)
            .animation(.easeIn(duration: 0.22), value: game.board)
            .frame(width: geo.size.width, alignment: .center)
        }
        .aspectRatio(CGFloat(FourBoard.columns) / (CGFloat(FourBoard.rows) + 0.35), contentMode: .fit)
    }

    private func disc(_ column: Int, _ row: Int, size: CGFloat) -> some View {
        let owner = game.board.owner(column, row)
        let inLine = game.board.line.contains(FourBoard.Cell(column: column, row: row))
        let dim = game.board.winner != nil && !inLine
        return ZStack {
            Circle()
                .fill(Theme.ink.opacity(0.6))
            if let owner = owner {
                Circle()
                    .fill(FaceOffLook.colors[owner])
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 3).padding(5))
                    .overlay(Circle().strokeBorder(inLine ? Theme.gold : Theme.ink, lineWidth: inLine ? 4.5 : 2.5))
                    .opacity(dim ? 0.4 : 1)
                    .pulse(inLine)
                    .transition(.offset(y: -size * CGFloat(FourBoard.rows - row)).combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: Shared by the one-phone games for two

/// The games that sit side by side are laid out for a phone. On an iPad the whole screen is
/// drawn bigger, so the board fills the space instead of sitting small at the top.
struct DuoStage: ViewModifier {
    /// How much bigger than a phone everything is drawn on a screen of this size.
    static func scale(for size: CGSize) -> CGFloat {
        guard size.width > 700, size.height > 700 else { return 1 }
        return max(1, min(1.6, size.width / 660, size.height / 760))
    }

    func body(content: Content) -> some View {
        GeometryReader { geo in
            let scale = DuoStage.scale(for: geo.size)
            content
                .frame(maxWidth: 620)
                .frame(width: geo.size.width / scale, height: geo.size.height / scale)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }
}

extension View {
    func duoStage() -> some View {
        modifier(DuoStage())
    }
}

/// The two ends of the phone, each in its player's color.
struct DuoHalves: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [FaceOffLook.deep[1], FaceOffLook.colors[1]], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [FaceOffLook.colors[0], FaceOffLook.deep[0]], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }
}

/// A small way out on the middle line, where nobody is tapping.
struct DuoQuitButton: View {
    let action: () -> Void

    var body: some View {
        HStack {
            Button(action: action) {
                Glyph("close", size: 14)
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Theme.ink.opacity(0.55), in: Circle())
            }
            .accessibilityLabel(L("duo.quit.title"))
            .accessibilityIdentifier("duo-quit")
            Spacer()
        }
        .padding(.leading, 8)
    }
}

/// A player's name, a pip for every round won, and a short note such as the cards they have left.
struct DuoBadge: View {
    let name: String
    let wins: Int
    let toWin: Int
    var note = ""

    var body: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(Theme.rounded(16, .black))
                .lineLimit(1)
            if toWin > 1 {
                HStack(spacing: 4) {
                    ForEach(0..<toWin, id: \.self) { pip in
                        Circle()
                            .fill(pip < wins ? Theme.gold : Color.white.opacity(0.25))
                            .frame(width: 11, height: 11)
                            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1.5))
                    }
                }
            }
            if !note.isEmpty {
                Text(note)
                    .font(Theme.rounded(13, .heavy))
                    .opacity(0.85)
                    .monospacedDigit()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .stickerCapsule(Theme.ink.opacity(0.55), depth: 0, line: 2)
    }
}

/// What the next round is and how to win it.
struct DuoCard: View {
    let title: String
    let how: String

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(Theme.rounded(30, .black))
                .foregroundStyle(Theme.ink)
            Text(how)
                .font(Theme.rounded(15, .heavy))
                .foregroundStyle(Theme.ink.opacity(0.75))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .sticker(Theme.paper, radius: 22, depth: 5)
    }
}

/// The all time score between two players on this phone, under a result or on a game's page.
/// Nothing shows until the two of them have finished a game.
struct HeadToHeadLine: View {
    @Environment(AppModel.self) private var model
    let names: [String]

    var body: some View {
        if names.count == 2 {
            let score = model.headToHead(names[0], names[1])
            if score.first + score.second > 0 {
                Text(L("duo.record", [
                    "a": names[0],
                    "x": String(score.first),
                    "b": names[1],
                    "y": String(score.second)
                ]))
                .font(Theme.rounded(14, .black))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Theme.ink.opacity(0.5), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 1.5))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("duo-record")
            }
        }
    }
}

/// The game is over: who won, what the loser has to do, and another go.
struct DuoOver: View {
    @Environment(AppModel.self) private var model
    let game: HomeGame
    let title: String
    let detail: String
    /// Nil when nobody lost.
    let loser: String?
    let night: NightResult?
    let again: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                StickerIcon(name: game.icon, size: 120)
                    .bob()
                    .partyPop(slam: true)
                Text(title)
                    .font(Theme.rounded(34, .black))
                    .multilineTextAlignment(.center)
                    .hardShadow(3)
                    .accessibilityIdentifier("duo-over")
                    .partyPop(delay: 0.18)
                Text(detail)
                    .font(Theme.rounded(16, .heavy))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .partyPop(delay: 0.32)
                if let night = night {
                    HeadToHeadLine(names: night.players)
                }
                if let loser = loser {
                    PunishmentCard(loser: loser, stakes: model.stakes, game: game.title)
                }
                Button(L("faceoff.over.again")) {
                    model.tap()
                    model.nightMovesOn()
                    again()
                }
                .buttonStyle(BigButtonStyle.color(game.accent))
                .accessibilityIdentifier("duo-again")
                Button(L("faceoff.over.done")) {
                    model.tap()
                    model.endDuo()
                }
                .buttonStyle(BigButtonStyle.white)
                .accessibilityIdentifier("duo-done")
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 36)
            .padding(.bottom, 28)
        }
        .overlay {
            // Somebody won: confetti in the game's colors. A draw gets none.
            if loser != nil {
                ConfettiBurst(colors: [game.accent, game.accent2, Theme.gold, Theme.pink, .white])
                    .ignoresSafeArea()
            }
        }
        .onAppear {
            if let night = night {
                model.recordNight(night)
            }
        }
    }
}

/// The card that opens a turn based game for two: a pink half and a blue half slide in from
/// either side with a name on each, and VS lands between them. About a second and a half, and a
/// tap anywhere skips it.
struct VersusIntro: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: AppModel.Versus
    let onDone: () -> Void
    @State private var arrived = false
    @State private var clash = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            // Drawn for a phone, and bigger on an iPad.
            let unit = max(1, min(1.9, min(size.width, size.height) / 390))
            ZStack {
                Theme.ink
                half(0, size: size, unit: unit)
                half(1, size: size, unit: unit)
                Text(L("faceoff.vs").uppercased())
                    .font(Theme.rounded(40 * unit, .black))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 104 * unit, height: 104 * unit)
                    .background(Theme.gold, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 5 * unit))
                    .background(Circle().fill(Theme.ink).offset(y: 7 * unit))
                    .rotationEffect(.degrees(clash ? -8 : 20))
                    .scaleEffect(clash ? 1 : (reduceMotion ? 1 : 2.6))
                    .opacity(clash ? 1 : 0)
                HStack(spacing: 10 * unit) {
                    StickerIcon(name: card.game.icon, size: 40 * unit)
                    Text(card.game.title)
                        .font(Theme.rounded(20 * unit, .black))
                        .foregroundStyle(.white)
                        .hardShadow(2)
                        .lineLimit(1)
                }
                .padding(.horizontal, 16 * unit)
                .padding(.vertical, 8 * unit)
                .background(Theme.ink.opacity(0.55), in: Capsule())
                .position(x: size.width / 2, y: size.height * 0.11)
                .opacity(arrived ? 1 : 0)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture {
            onDone()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.names.joined(separator: " " + L("faceoff.vs") + " "))
        .accessibilityAddTraits(.isButton)
        .task {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.74)) {
                arrived = true
            }
            try? await Task.sleep(for: .milliseconds(320))
            model.tap()
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.3, dampingFraction: 0.5)) {
                clash = true
            }
            try? await Task.sleep(for: .milliseconds(1150))
            onDone()
        }
    }

    /// One player's half: the top one comes from the left, the bottom one from the right.
    private func half(_ seat: Int, size: CGSize, unit: CGFloat) -> some View {
        let top = seat == 0
        let away = (top ? -1.0 : 1.0) * size.width * 1.7
        let name = card.names.indices.contains(seat) ? card.names[seat] : ""
        return ZStack {
            Rectangle()
                .fill(FaceOffLook.colors[seat])
                .overlay(alignment: top ? .bottom : .top) {
                    Rectangle()
                        .fill(FaceOffLook.deep[seat])
                        .frame(height: 10 * unit)
                }
                .frame(width: size.width * 1.7, height: size.height * 0.72)
            Text(name)
                .font(Theme.rounded(50 * unit, .black))
                .foregroundStyle(.white)
                .hardShadow(4)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: size.width * 0.84)
                .offset(y: (top ? 1 : -1) * size.height * 0.15)
        }
        .rotationEffect(.degrees(-9))
        .offset(
            x: arrived ? 0 : away,
            y: (top ? -1 : 1) * (size.height * 0.36 + 7 * unit)
        )
    }
}
