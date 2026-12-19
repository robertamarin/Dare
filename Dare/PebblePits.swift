import SwiftUI

// Pebble Pits: a sowing game for two on one phone. Six pits each, four pebbles in every pit.
// Scoop up one of your pits and drop the pebbles one at a time round the board. Land the last
// one in your own store to go again, or in an empty pit of yours to steal what sits opposite.

// MARK: The rules

struct PitBoard: Equatable {
    /// Pits on each side.
    static let pits = 6
    /// Pebbles in every pit at the start.
    static let pebbles = 4
    /// Pits and stores together. Player 0 has places 0 to 5 and the store at 6, player 1 has
    /// 7 to 12 and the store at 13. Pebbles are sown upward through the numbers and round again.
    static let places = 14

    /// What a move did.
    enum Outcome: Equatable {
        case moved
        /// The last pebble landed in the mover's own store: they go again.
        case again
        /// The last pebble landed in an empty pit of the mover's: this many went to their store.
        case stole(Int)
    }

    private(set) var cells: [Int]
    private(set) var turn: Int
    /// The pit the last move was played from.
    private(set) var last: Int?
    /// When the game ends: who swept up what was left on their side, and how many.
    private(set) var swept: [Int] = [0, 0]

    init(first: Int) {
        var start = Array(repeating: PitBoard.pebbles, count: PitBoard.places)
        start[PitBoard.store(0)] = 0
        start[PitBoard.store(1)] = 0
        cells = start
        turn = first
    }

    /// Any position, for the tests.
    init(cells: [Int], turn: Int) {
        self.cells = cells
        self.turn = turn
    }

    static func store(_ player: Int) -> Int {
        player == 0 ? pits : places - 1
    }

    /// A player's pits, in the order pebbles are sown through them.
    static func pits(of player: Int) -> Range<Int> {
        player == 0 ? 0..<pits : (pits + 1)..<(places - 1)
    }

    /// Whose pit this is. Nil for a store.
    static func owner(of place: Int) -> Int? {
        if pits(of: 0).contains(place) { return 0 }
        if pits(of: 1).contains(place) { return 1 }
        return nil
    }

    /// The pit across the board.
    static func opposite(_ place: Int) -> Int {
        places - 2 - place
    }

    func score(_ player: Int) -> Int {
        cells[PitBoard.store(player)]
    }

    func left(on player: Int) -> Int {
        PitBoard.pits(of: player).reduce(0) { $0 + cells[$1] }
    }

    /// Every pit is empty: the pebbles are all in the stores.
    var isOver: Bool {
        left(on: 0) == 0 && left(on: 1) == 0
    }

    var winner: Int? {
        guard isOver, score(0) != score(1) else { return nil }
        return score(0) > score(1) ? 0 : 1
    }

    func canPlay(_ place: Int) -> Bool {
        !isOver && PitBoard.owner(of: place) == turn && cells[place] > 0
    }

    /// Sows the pebbles from one of the mover's pits. Nil if that pit cannot be played.
    @discardableResult
    mutating func play(_ place: Int) -> Outcome? {
        guard canPlay(place) else { return nil }
        let mover = turn
        var hand = cells[place]
        cells[place] = 0
        last = place
        var at = place
        while hand > 0 {
            at = (at + 1) % PitBoard.places
            // Nobody sows into the other player's store.
            if at == PitBoard.store(1 - mover) { continue }
            cells[at] += 1
            hand -= 1
        }
        var outcome = Outcome.moved
        if at == PitBoard.store(mover) {
            outcome = .again
        } else if PitBoard.owner(of: at) == mover, cells[at] == 1, cells[PitBoard.opposite(at)] > 0 {
            let haul = cells[PitBoard.opposite(at)] + 1
            cells[PitBoard.opposite(at)] = 0
            cells[at] = 0
            cells[PitBoard.store(mover)] += haul
            outcome = .stole(haul)
        }
        // When one side runs dry, the other player keeps whatever is left on theirs.
        if left(on: 0) == 0 || left(on: 1) == 0 {
            for player in 0..<2 {
                let rest = left(on: player)
                swept[player] = rest
                for pit in PitBoard.pits(of: player) {
                    cells[pit] = 0
                }
                cells[PitBoard.store(player)] += rest
            }
            return outcome
        }
        if outcome != .again {
            turn = 1 - mover
        }
        return outcome
    }
}

// MARK: The game on screen

@Observable
final class PitGame {
    enum Phase: Equatable {
        case playing, over
    }

    let names: [String]
    private(set) var board = PitBoard(first: 0)
    private(set) var phase = Phase.playing
    /// What the last move did and who made it, for the line under the names.
    private(set) var last: PitBoard.Outcome?
    private(set) var lastBy = 0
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

    func play(_ place: Int) {
        guard phase == .playing else { return }
        let mover = board.turn
        guard let outcome = board.play(place) else { return }
        last = outcome
        lastBy = mover
        guard board.isOver else {
            PartyFX.play(outcome == .moved ? .pick : .strike)
            return
        }
        PartyFX.play(.strike)
        if let winner = board.winner {
            wins[winner] += 1
        }
        // A moment to look at the stores before the screen changes.
        let mine = ticket
        DispatchQueue.main.asyncAfter(deadline: .now() + (AppModel.isUITest ? 1.2 : 2.2)) { [weak self] in
            guard let self = self, self.ticket == mine else { return }
            self.phase = .over
            PartyFX.play(.win)
        }
    }

    func rematch() {
        ticket += 1
        starter = loser ?? (1 - starter)
        board = PitBoard(first: starter)
        last = nil
        phase = .playing
    }

    /// Leaving the game: nothing may fire afterwards.
    func stop() {
        ticket += 1
    }

    var nightResult: NightResult? {
        guard let winner = winner, let loser = loser else { return nil }
        return NightResult(game: "pits", players: names, winners: [names[winner]], losers: [names[loser]])
    }
}

// MARK: Screen

struct PebblePitsView: View {
    @Environment(AppModel.self) private var model
    let game: PitGame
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
                game: .pits,
                title: L("pits.over.title", ["name": game.names[winner]]),
                detail: L("pits.over.detail", [
                    "name": game.names[winner],
                    "a": String(game.board.score(winner)),
                    "loser": game.names[loser],
                    "b": String(game.board.score(loser))
                ]),
                loser: game.names[loser],
                night: game.nightResult,
                again: { game.rematch() }
            )
        } else {
            DuoOver(
                game: .pits,
                title: L("pits.over.draw"),
                detail: L("pits.over.draw.detail"),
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
                .accessibilityIdentifier("pits-quit")
                StickerIcon(name: HomeGame.pits.icon, size: 44)
                Text(HomeGame.pits.title)
                    .font(Theme.rounded(22, .black))
                    .hardShadow(2)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                chip(1)
                chip(0)
            }
            Text(status)
                .font(Theme.rounded(20, .black))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .hardShadow(2)
                .frame(maxWidth: .infinity, minHeight: 30)
                .accessibilityIdentifier("pits-status")
            boardView
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private var status: String {
        if game.board.isOver {
            if let winner = game.winner { return L("pits.win", ["name": game.names[winner]]) }
            return L("pits.over.draw")
        }
        let name = game.names[game.board.turn]
        switch game.last {
        case .again?: return L("pits.again", ["name": name])
        case .stole(let haul)?: return L("pits.stole", ["name": game.names[game.lastBy], "n": String(haul)])
        default: return L("pits.turn", ["name": name])
        }
    }

    /// A player's name, color and pebbles in store. The one whose turn it is lights up.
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
            Text(String(game.board.score(side)))
                .font(Theme.rounded(17, .black))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(minWidth: 30, minHeight: 28)
                .background(Theme.ink.opacity(0.75), in: Capsule())
                .accessibilityIdentifier("pits-score-\(side)")
        }
        .foregroundStyle(active ? Theme.ink : .white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
        .sticker(active ? Theme.gold : Theme.surface2, radius: 16, depth: active ? 4 : 2, line: 2.5)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: active)
    }

    /// The board stands upright: blue's pits run down the left, pink's run up the right, and
    /// each player's store is at the end their pebbles travel toward.
    private var boardView: some View {
        GeometryReader { geo in
            let gap: CGFloat = 8
            let rows = CGFloat(PitBoard.pits)
            let storeHeight: CGFloat = 58
            let room = geo.size.height - 28 - storeHeight * 2 - gap * (rows + 1)
            let pit = max(34, min((geo.size.width - 28 - gap) / 2, room / rows))
            VStack(spacing: gap) {
                store(0, height: storeHeight)
                ForEach(0..<PitBoard.pits, id: \.self) { row in
                    HStack(spacing: gap) {
                        pitView(PitBoard.pits + 1 + row, height: pit)
                        pitView(PitBoard.pits - 1 - row, height: pit)
                    }
                }
                store(1, height: storeHeight)
            }
            .padding(14)
            .sticker(Color(hex: "#3B2A9E"), radius: 26, depth: 6)
            .animation(.easeInOut(duration: 0.25), value: game.board)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
        }
    }

    /// A player's store: a wide tray with the pebbles they have banked.
    private func store(_ player: Int, height: CGFloat) -> some View {
        HStack(spacing: 10) {
            Text(L("pits.store", ["name": game.names[player]]))
                .font(Theme.rounded(15, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(String(game.board.score(player)))
                .font(Theme.rounded(28, .black))
                .hardShadow(2)
                .contentTransition(.numericText())
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(FaceOffLook.colors[player].opacity(0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.ink, lineWidth: 2.5)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pits-store-\(player)")
    }

    /// One pit: how many pebbles are in it, and a few of them drawn underneath.
    private func pitView(_ place: Int, height: CGFloat) -> some View {
        let count = game.board.cells[place]
        let owner = PitBoard.owner(of: place) ?? 0
        let canGo = game.board.canPlay(place)
        let isLast = game.board.last == place
        return Button {
            game.play(place)
        } label: {
            VStack(spacing: 2) {
                Text(String(count))
                    .font(Theme.rounded(min(30, height * 0.44), .black))
                    .foregroundStyle(count == 0 ? Color.white.opacity(0.35) : .white)
                    .contentTransition(.numericText())
                HStack(spacing: 3) {
                    ForEach(0..<min(count, 8), id: \.self) { _ in
                        Circle()
                            .fill(Theme.paper)
                            .frame(width: 7, height: 7)
                            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1))
                    }
                }
                .frame(height: 8)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(canGo ? FaceOffLook.colors[owner] : Theme.ink.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isLast ? Color.white : FaceOffLook.colors[owner].opacity(canGo ? 0 : 0.8), lineWidth: isLast ? 3 : 2.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("a11y.pit", ["name": game.names[owner], "n": String(count)]))
        .accessibilityIdentifier(canGo ? "pits-open-\(place)" : "pits-pit-\(place)")
    }
}
