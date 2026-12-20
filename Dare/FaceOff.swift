import Observation
import SwiftUI
import UIKit

// Face Off: two players, one phone, a player at each end.
//
// A match is first to three wins. Every round is a quick duel picked from a shuffled bag of five:
// Quick Draw, Tap Race, Memory Flip, Puck Shot and Tug of War. The loser of the match takes the
// punishment the group set, or draws one.
//
// Player 0 sits at the bottom of the phone and player 1 at the top, so everything player 1 reads
// is drawn upside down. The rules of each duel are plain structs with no screen in them, so the
// unit tests can play them.

// MARK: The duels

enum Duel: String, CaseIterable, Equatable {
    /// Wait for the flash, then tap first. Tap early and you lose.
    case draw
    /// First to a number of taps.
    case race
    /// Take turns flipping two cards. A pair is a point and another go.
    case flip
    /// Slide your paddle and knock the puck into the other goal.
    case puck
    /// Every tap pulls the knot your way.
    case tug

    var title: String { L("faceoff.duel.\(rawValue)") }
    var how: String { L("faceoff.duel.\(rawValue).how") }
}

/// The score of a match and which duel comes next.
struct FaceOffMatch: Equatable {
    static let toWin = 3

    let names: [String]
    private(set) var wins = [0, 0]
    /// Duels finished so far, draws included.
    private(set) var played = 0
    private(set) var order: [Duel]

    init(names: [String], order: [Duel] = Duel.allCases.shuffled()) {
        var two = Array(names.prefix(2))
        while two.count < 2 {
            two.append(L(two.isEmpty ? "faceoff.side.bottom" : "faceoff.side.top"))
        }
        self.names = two
        self.order = order.isEmpty ? Duel.allCases : order
    }

    /// The duel up next. The bag goes round again if a match runs long on draws.
    var duel: Duel { order[played % order.count] }
    var winner: Int? { wins.firstIndex(where: { $0 >= FaceOffMatch.toWin }) }
    var loser: Int? { winner.map { 1 - $0 } }
    var isOver: Bool { winner != nil }

    /// Scores a duel. Nil is a draw: nobody scores and the match moves on.
    mutating func finish(winner side: Int?) {
        guard !isOver else { return }
        if let side = side, wins.indices.contains(side) {
            wins[side] += 1
        }
        played += 1
    }
}

/// Quick Draw: nothing counts until the flash. The first tap after it wins, a tap before it loses.
struct QuickDraw: Equatable {
    private(set) var live = false
    private(set) var winner: Int?
    /// Who tapped before the flash, if anyone.
    private(set) var jumped: Int?

    mutating func go() {
        if winner == nil { live = true }
    }

    mutating func tap(_ side: Int) {
        guard winner == nil, side == 0 || side == 1 else { return }
        if live {
            winner = side
        } else {
            jumped = side
            winner = 1 - side
        }
    }
}

/// Tap Race: first to the goal.
struct TapRace: Equatable {
    let goal: Int
    private(set) var taps = [0, 0]

    init(goal: Int = 30) {
        self.goal = max(1, goal)
    }

    var winner: Int? { taps.firstIndex(where: { $0 >= goal }) }

    func progress(_ side: Int) -> Double {
        guard taps.indices.contains(side) else { return 0 }
        return min(1, Double(taps[side]) / Double(goal))
    }

    mutating func tap(_ side: Int) {
        guard winner == nil, taps.indices.contains(side) else { return }
        taps[side] += 1
    }
}

/// Tug of War: one knot, and every tap pulls it one step toward the tapper.
struct TugOfWar: Equatable {
    let reach: Int
    /// Positive is toward player 0.
    private(set) var pull = 0

    init(reach: Int = 12) {
        self.reach = max(1, reach)
    }

    var winner: Int? {
        if pull >= reach { return 0 }
        if pull <= -reach { return 1 }
        return nil
    }

    /// Where the knot is, from -1 (player 1 wins) to 1 (player 0 wins).
    var position: Double { Double(pull) / Double(reach) }

    mutating func tap(_ side: Int) {
        guard winner == nil else { return }
        if side == 0 {
            pull += 1
        } else if side == 1 {
            pull -= 1
        }
    }
}

/// Memory Flip: twelve cards face down, six pairs. Flip two: a pair is yours and you go again.
struct MemoryFlip: Equatable {
    static let pairs = 6

    /// The picture on each card, as a number from 0 to 5.
    private(set) var cards: [Int]
    /// Who took each card, once its pair is found.
    private(set) var owner: [Int?]
    /// The cards turned over this go. Two here means a miss that is still showing.
    private(set) var up: [Int] = []
    private(set) var turn: Int
    private(set) var found = [0, 0]

    init(cards: [Int]? = nil, first: Int = 0) {
        let fresh = ((0..<MemoryFlip.pairs).map { $0 } + (0..<MemoryFlip.pairs).map { $0 }).shuffled()
        let deck = cards ?? fresh
        self.cards = deck
        self.owner = Array(repeating: nil, count: deck.count)
        self.turn = first == 1 ? 1 : 0
    }

    /// A miss is face up, waiting to be turned back.
    var waiting: Bool { up.count == 2 }
    var isOver: Bool { !owner.contains(where: { $0 == nil }) }

    /// Whoever found more pairs. Nil while it is level.
    var winner: Int? {
        if found[0] == found[1] { return nil }
        return found[0] > found[1] ? 0 : 1
    }

    func isUp(_ index: Int) -> Bool {
        guard owner.indices.contains(index) else { return false }
        return owner[index] != nil || up.contains(index)
    }

    /// Turns a card over. False when the card cannot be picked right now.
    @discardableResult
    mutating func pick(_ index: Int) -> Bool {
        guard !waiting, cards.indices.contains(index), owner[index] == nil, !up.contains(index) else { return false }
        up.append(index)
        if up.count == 2, cards[up[0]] == cards[up[1]] {
            owner[up[0]] = turn
            owner[up[1]] = turn
            found[turn] += 1
            up = []
        }
        return true
    }

    /// Turns a miss back over and passes the turn.
    mutating func settle() {
        guard waiting else { return }
        up = []
        turn = 1 - turn
    }
}

/// A point or a push on the puck table.
struct Vec: Equatable {
    var x: Double
    var y: Double

    static func + (a: Vec, b: Vec) -> Vec { Vec(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: Vec, b: Vec) -> Vec { Vec(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: Vec, k: Double) -> Vec { Vec(x: a.x * k, y: a.y * k) }
    func dot(_ other: Vec) -> Double { x * other.x + y * other.y }
    var length: Double { (x * x + y * y).squareRoot() }
}

/// Puck Shot: a table one unit wide. Player 0 guards the goal at the bottom (y = length),
/// player 1 the goal at the top (y = 0). The first goal wins the duel.
struct PuckTable: Equatable {
    static let puckRadius = 0.045
    static let paddleRadius = 0.09
    static let goalWidth = 0.44
    static let topSpeed = 2.4

    let length: Double
    private(set) var puck: Vec
    private(set) var speed = Vec(x: 0, y: 0)
    private(set) var paddles: [Vec]
    private var aims: [Vec]
    private var paddleSpeed = [Vec(x: 0, y: 0), Vec(x: 0, y: 0)]
    /// Who scored, once the puck is in a goal.
    private(set) var scorer: Int?

    /// The puck starts at rest on the server's side of the middle.
    init(length: Double, serveTo side: Int) {
        let long = max(1.2, length)
        self.length = long
        let offset = long * 0.12
        puck = Vec(x: 0.5, y: long / 2 + (side == 0 ? offset : -offset))
        let home = [Vec(x: 0.5, y: long - 0.22), Vec(x: 0.5, y: 0.22)]
        paddles = home
        aims = home
    }

    /// Where a player's finger is. The paddle follows it but stays in its own half.
    mutating func aim(_ side: Int, at point: Vec) {
        guard aims.indices.contains(side) else { return }
        aims[side] = clamp(point, side: side)
    }

    /// Sends the puck off, for the tests.
    mutating func shoot(_ push: Vec) {
        speed = push
    }

    private func clamp(_ point: Vec, side: Int) -> Vec {
        let r = PuckTable.paddleRadius
        let x = min(max(point.x, r), 1 - r)
        let half = length / 2
        let y = side == 0 ? min(max(point.y, half + r), length - r) : min(max(point.y, r), half - r)
        return Vec(x: x, y: y)
    }

    /// Moves everything on by `dt` seconds.
    mutating func step(_ dt: Double) {
        guard scorer == nil, dt > 0 else { return }
        for side in 0..<2 {
            let before = paddles[side]
            paddles[side] = aims[side]
            var moved = (paddles[side] - before) * (1 / dt)
            // A finger that jumps across the table is not a cannon.
            let fast = moved.length
            if fast > 4 { moved = moved * (4 / fast) }
            paddleSpeed[side] = moved
        }
        puck = puck + speed * dt
        speed = speed * max(0, 1 - 0.35 * dt)

        let r = PuckTable.puckRadius
        if puck.x < r {
            puck.x = r
            speed.x = abs(speed.x)
        } else if puck.x > 1 - r {
            puck.x = 1 - r
            speed.x = -abs(speed.x)
        }
        let inMouth = abs(puck.x - 0.5) < PuckTable.goalWidth / 2 - r * 0.5
        if puck.y < r {
            if inMouth {
                if puck.y < -r { scorer = 0 }
            } else {
                puck.y = r
                speed.y = abs(speed.y)
            }
        } else if puck.y > length - r {
            if inMouth {
                if puck.y > length + r { scorer = 1 }
            } else {
                puck.y = length - r
                speed.y = -abs(speed.y)
            }
        }
        guard scorer == nil else { return }

        for side in 0..<2 {
            let gap = puck - paddles[side]
            let far = gap.length
            let touch = r + PuckTable.paddleRadius
            guard far < touch else { continue }
            let away = far > 0.0001 ? gap * (1 / far) : Vec(x: 0, y: side == 0 ? -1 : 1)
            puck = paddles[side] + away * touch
            let closing = (speed - paddleSpeed[side]).dot(away)
            if closing < 0 {
                speed = speed - away * (1.9 * closing)
            }
        }
        let now = speed.length
        if now > PuckTable.topSpeed {
            speed = speed * (PuckTable.topSpeed / now)
        }
    }
}

// MARK: The match on screen

/// Calls back on every frame of the display, for the puck.
private final class FrameClock: NSObject {
    var onFrame: ((CFTimeInterval) -> Void)?

    @objc func tick(_ link: CADisplayLink) {
        onFrame?(link.timestamp)
    }
}

/// One touch on the play area.
struct DuelTouch {
    enum Kind { case down, move, up }

    let kind: Kind
    let finger: Int
    let point: CGPoint
    let size: CGSize
}

@Observable
final class FaceOffGame {
    enum Phase: Equatable {
        /// The next duel's name and how it works, waiting for both players.
        case intro
        case countdown(Int)
        case playing
        /// Who took the duel. Nil is a draw.
        case result(Int?)
        case over
    }

    private(set) var match: FaceOffMatch
    /// The duel on screen. It stays put through its result, while the match already points at the next one.
    private(set) var duel: Duel
    private(set) var phase = Phase.intro
    /// The "Quit?" question is up. Nothing is decided behind it.
    var held = false
    private(set) var draw = QuickDraw()
    private(set) var race = TapRace()
    private(set) var tug = TugOfWar()
    private(set) var flip = MemoryFlip()
    private(set) var table = PuckTable(length: 1.8, serveTo: 0)

    /// The UI walkthrough: a fixed order of duels, short goals and no waiting about.
    let quick: Bool
    /// The play area, so the puck table matches the screen.
    @ObservationIgnored var area = CGSize(width: 390, height: 760)

    /// Counts up whenever the screen changes, so a timer from an old screen does nothing.
    @ObservationIgnored private var ticket = 0
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var clock: FrameClock?
    @ObservationIgnored private var lastFrame: CFTimeInterval = 0
    /// Which player each finger on the puck table belongs to.
    @ObservationIgnored private var fingers: [Int: Int] = [:]
    /// Who served last, so the puck starts on the other side next time.
    @ObservationIgnored private var lastServe = 1

    init(names: [String], quick: Bool = AppModel.isUITest) {
        self.quick = quick
        let started = quick
            ? FaceOffMatch(names: names, order: [.draw, .race, .flip, .puck, .tug])
            : FaceOffMatch(names: names)
        match = started
        duel = started.duel
    }

    deinit {
        link?.invalidate()
    }

    var names: [String] { match.names }

    /// Quick Draw's signal. It never fires behind the "Quit?" question.
    private func armDraw(in seconds: Double) {
        after(seconds) { [weak self] in
            guard let self = self, self.phase == .playing, self.duel == .draw else { return }
            if self.held {
                self.armDraw(in: 0.8)
                return
            }
            self.draw.go()
            PartyFX.play(.land)
        }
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

    /// Both players are ready: three, two, one.
    func ready() {
        guard phase == .intro else { return }
        count(3)
    }

    private func count(_ number: Int) {
        guard number > 0 else {
            begin()
            return
        }
        move(to: .countdown(number))
        PartyFX.play(.tick)
        after(quick ? 0.25 : 0.75) { [weak self] in
            self?.count(number - 1)
        }
    }

    private func begin() {
        switch duel {
        case .draw:
            draw = QuickDraw()
        case .race:
            race = TapRace(goal: quick ? 5 : 30)
        case .tug:
            tug = TugOfWar(reach: quick ? 4 : 12)
        case .flip:
            let sorted = (0..<MemoryFlip.pairs).flatMap { [$0, $0] }
            flip = MemoryFlip(cards: quick ? sorted : nil, first: match.played % 2)
        case .puck:
            lastServe = 1 - lastServe
            let long = area.width > 0 ? Double(area.height / area.width) : 1.8
            table = PuckTable(length: long, serveTo: lastServe)
            fingers = [:]
        }
        move(to: .playing)
        switch duel {
        case .draw:
            armDraw(in: quick ? 1.5 : Double.random(in: 1.6...4.8))
        case .puck:
            startClock()
            if quick {
                // The walkthrough cannot aim a paddle, so the top player gets this one after a look.
                after(5) { [weak self] in
                    self?.finishDuel(1)
                }
            }
        default:
            break
        }
    }

    /// A finger on the play area. The bottom half belongs to player 0, the top half to player 1.
    func touch(_ touch: DuelTouch) {
        guard phase == .playing, touch.size.height > 0, touch.size.width > 0 else { return }
        let side = touch.point.y > touch.size.height / 2 ? 0 : 1
        switch duel {
        case .draw:
            guard touch.kind == .down else { return }
            draw.tap(side)
            if let winner = draw.winner { finishDuel(winner) }
        case .race:
            guard touch.kind == .down else { return }
            race.tap(side)
            PartyFX.tap()
            if let winner = race.winner { finishDuel(winner) }
        case .tug:
            guard touch.kind == .down else { return }
            tug.tap(side)
            PartyFX.tap()
            if let winner = tug.winner { finishDuel(winner) }
        case .puck:
            if touch.kind == .up {
                fingers[touch.finger] = nil
                return
            }
            if touch.kind == .down {
                fingers[touch.finger] = side
            }
            guard let owner = fingers[touch.finger] else { return }
            let scale = Double(touch.size.width)
            table.aim(owner, at: Vec(x: Double(touch.point.x) / scale, y: Double(touch.point.y) / scale))
        case .flip:
            break
        }
    }

    /// A card in Memory Flip.
    func pick(_ index: Int) {
        guard phase == .playing, duel == .flip else { return }
        guard flip.pick(index) else { return }
        PartyFX.play(.pick)
        if flip.isOver {
            finishDuel(flip.winner)
        } else if flip.waiting {
            after(quick ? 0.4 : 1.0) { [weak self] in
                self?.flip.settle()
            }
        } else if flip.up.isEmpty {
            PartyFX.play(.land)
        }
    }

    private func startClock() {
        stopClock()
        let clock = FrameClock()
        clock.onFrame = { [weak self] time in
            self?.frame(time)
        }
        let link = CADisplayLink(target: clock, selector: #selector(FrameClock.tick(_:)))
        link.add(to: .main, forMode: .common)
        self.clock = clock
        self.link = link
        lastFrame = 0
    }

    private func stopClock() {
        link?.invalidate()
        link = nil
        clock = nil
    }

    private func frame(_ time: CFTimeInterval) {
        // The "Quit?" question is up: the puck waits where it is.
        guard !held else {
            lastFrame = 0
            return
        }
        guard phase == .playing, duel == .puck else { return }
        defer { lastFrame = time }
        guard lastFrame > 0 else { return }
        // Two small steps a frame, so a fast puck does not pass through a paddle.
        let dt = min(0.05, time - lastFrame) / 2
        table.step(dt)
        table.step(dt)
        if let scorer = table.scorer {
            finishDuel(scorer)
        }
    }

    private func finishDuel(_ winner: Int?) {
        guard phase == .playing else { return }
        stopClock()
        match.finish(winner: winner)
        move(to: .result(winner))
        PartyFX.play(winner == nil ? .twist : .strike)
        after(quick ? 1.2 : 2.2) { [weak self] in
            self?.next()
        }
    }

    private func next() {
        if match.isOver {
            move(to: .over)
            PartyFX.play(.win)
        } else {
            duel = match.duel
            move(to: .intro)
        }
    }

    /// The same two players go again, and the loser of the last match is not kept waiting.
    func rematch() {
        stopClock()
        match = quick
            ? FaceOffMatch(names: names, order: [.draw, .race, .flip, .puck, .tug])
            : FaceOffMatch(names: names)
        duel = match.duel
        move(to: .intro)
    }

    /// Leaving the game: nothing may fire afterwards.
    func stop() {
        ticket += 1
        stopClock()
    }

    /// What the night remembers of a finished match.
    var nightResult: NightResult? {
        guard let winner = match.winner, let loser = match.loser else { return nil }
        return NightResult(game: "faceoff", players: names, winners: [names[winner]], losers: [names[loser]])
    }
}

// MARK: Screens

enum FaceOffLook {
    /// Player 0 at the bottom is pink, player 1 at the top is blue.
    static let colors = [Color(hex: "#FF2D6F"), Color(hex: "#2F9BFF")]
    static let deep = [Color(hex: "#7A1140"), Color(hex: "#123E7A")]
    static let cards = [
        Color(hex: "#FFD23F"), Color(hex: "#35C46B"), Color(hex: "#FF8A3D"),
        Color(hex: "#B26BFF"), Color(hex: "#3DE0E0"), Color(hex: "#FF6FB5")
    ]
}

/// Catches every finger on the play area, several at once, the moment it lands.
struct TouchSurface: UIViewRepresentable {
    let onTouch: (DuelTouch) -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .clear
        view.onTouch = onTouch
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.onTouch = onTouch
    }

    final class TouchView: UIView {
        var onTouch: ((DuelTouch) -> Void)?

        private func send(_ touches: Set<UITouch>, _ kind: DuelTouch.Kind) {
            for touch in touches {
                onTouch?(DuelTouch(kind: kind, finger: touch.hash, point: touch.location(in: self), size: bounds.size))
            }
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            send(touches, .down)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            send(touches, .move)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            send(touches, .up)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            send(touches, .up)
        }
    }
}

/// The whole game: the two halves, the duel in play, and the cards that come over the top.
struct FaceOffView: View {
    @Environment(AppModel.self) private var model
    let game: FaceOffGame
    @State private var asking = false

    var body: some View {
        Group {
            if game.phase == .over {
                FaceOffOver(game: game)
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
        .confirmationDialog(L("faceoff.quit.title"), isPresented: $asking, titleVisibility: .visible) {
            Button(L("faceoff.quit.yes"), role: .destructive) {
                model.endFaceOff()
            }
            Button(L("faceoff.quit.no"), role: .cancel) {}
        }
    }

    private var arena: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                halves
                board(size)
                if game.phase == .playing && game.duel != .flip {
                    TouchSurface { touch in
                        game.touch(touch)
                    }
                    .accessibilityIdentifier("faceoff-pad")
                }
                seats
                overlay
                quitButton
            }
            .onAppear {
                game.area = size
            }
            .onChange(of: size) { _, now in
                game.area = now
            }
        }
        .ignoresSafeArea(.keyboard)
    }

    /// The two ends of the phone, each in its player's color.
    private var halves: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [FaceOffLook.deep[1], FaceOffLook.colors[1]], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [FaceOffLook.colors[0], FaceOffLook.deep[0]], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func board(_ size: CGSize) -> some View {
        if game.phase == .playing || isResult {
            switch game.duel {
            case .draw: DrawBoard(draw: game.draw)
            case .race: RaceBoard(race: game.race)
            case .tug: TugBoard(tug: game.tug, size: size)
            case .flip: FlipBoard(game: game)
            case .puck: PuckBoard(table: game.table, size: size)
            }
        }
    }

    private var isResult: Bool {
        if case .result = game.phase { return true }
        return false
    }

    /// Each player's name and wins, at their own end and the right way up for them.
    private var seats: some View {
        VStack {
            SeatBadge(name: game.names[1], wins: game.match.wins[1], color: FaceOffLook.colors[1])
                .rotationEffect(.degrees(180))
            Spacer()
            SeatBadge(name: game.names[0], wins: game.match.wins[0], color: FaceOffLook.colors[0])
        }
        .padding(.vertical, 10)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var overlay: some View {
        switch game.phase {
        case .intro:
            VStack(spacing: 18) {
                DuelCard(duel: game.duel)
                    .rotationEffect(.degrees(180))
                Button(L("faceoff.ready")) {
                    model.tap()
                    game.ready()
                }
                .buttonStyle(BigButtonStyle.white)
                .frame(maxWidth: 240)
                .accessibilityIdentifier("faceoff-ready")
                DuelCard(duel: game.duel)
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
                ResultShout(text: shout(for: 1, winner: winner), won: winner == 1)
                    .rotationEffect(.degrees(180))
                    .frame(maxHeight: .infinity)
                ResultShout(text: shout(for: 0, winner: winner), won: winner == 0)
                    .frame(maxHeight: .infinity)
            }
            .allowsHitTesting(false)
            .accessibilityIdentifier("faceoff-result")
        case .playing, .over:
            EmptyView()
        }
    }

    private func shout(for side: Int, winner: Int?) -> String {
        guard let winner = winner else { return L("faceoff.result.draw") }
        if game.duel == .draw, game.draw.jumped == side { return L("faceoff.result.early") }
        return L(winner == side ? "faceoff.result.win" : "faceoff.result.lose")
    }

    /// A small way out on the middle line, where nobody is tapping.
    private var quitButton: some View {
        HStack {
            Button {
                asking = true
            } label: {
                Glyph("close", size: 14)
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Theme.ink.opacity(0.55), in: Circle())
            }
            .accessibilityLabel(L("faceoff.quit.title"))
            .accessibilityIdentifier("faceoff-quit")
            Spacer()
        }
        .padding(.leading, 8)
    }
}

/// A player's name and a pip for every duel won.
private struct SeatBadge: View {
    let name: String
    let wins: Int
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(Theme.rounded(16, .black))
                .lineLimit(1)
            HStack(spacing: 4) {
                ForEach(0..<FaceOffMatch.toWin, id: \.self) { pip in
                    Circle()
                        .fill(pip < wins ? Theme.gold : Color.white.opacity(0.25))
                        .frame(width: 11, height: 11)
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1.5))
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .stickerCapsule(Theme.ink.opacity(0.55), depth: 0, line: 2)
    }
}

/// What the next duel is and how to win it.
private struct DuelCard: View {
    let duel: Duel

    var body: some View {
        VStack(spacing: 6) {
            Text(duel.title)
                .font(Theme.rounded(30, .black))
                .foregroundStyle(Theme.ink)
            Text(duel.how)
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

struct CountNumber: View {
    let number: Int

    var body: some View {
        Text(String(number))
            .font(Theme.rounded(120, .black))
            .foregroundStyle(.white)
            .hardShadow(6)
            .id(number)
            .transition(.scale(scale: 1.6).combined(with: .opacity))
    }
}

struct ResultShout: View {
    let text: String
    let won: Bool

    var body: some View {
        Text(text)
            .font(Theme.rounded(won ? 44 : 30, .black))
            .foregroundStyle(won ? Theme.ink : .white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .sticker(won ? Theme.gold : Theme.ink.opacity(0.6), radius: 22, depth: won ? 6 : 0)
            .rotationEffect(.degrees(won ? -3 : 0))
            .padding(.horizontal, 20)
    }
}

// MARK: Boards

/// Quick Draw: both ends say wait, then the whole phone flashes.
private struct DrawBoard: View {
    let draw: QuickDraw

    var body: some View {
        ZStack {
            if draw.live {
                Theme.gold.ignoresSafeArea()
            }
            VStack(spacing: 0) {
                word
                    .rotationEffect(.degrees(180))
                    .frame(maxHeight: .infinity)
                word
                    .frame(maxHeight: .infinity)
            }
        }
        .allowsHitTesting(false)
    }

    private var word: some View {
        Text(L(draw.live ? "faceoff.draw.go" : "faceoff.draw.wait"))
            .font(Theme.rounded(draw.live ? 72 : 34, .black))
            .foregroundStyle(draw.live ? Theme.ink : .white)
            .hardShadow(draw.live ? 0 : 3)
            .opacity(draw.winner == nil ? 1 : 0)
            .accessibilityIdentifier(draw.live ? "faceoff-go" : "faceoff-wait")
    }
}

/// Tap Race: a ring at each end that fills as its player taps.
private struct RaceBoard: View {
    let race: TapRace

    var body: some View {
        VStack(spacing: 0) {
            ring(1)
                .rotationEffect(.degrees(180))
                .frame(maxHeight: .infinity)
            ring(0)
                .frame(maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }

    private func ring(_ side: Int) -> some View {
        ZStack {
            Circle()
                .stroke(Theme.ink.opacity(0.35), lineWidth: 22)
            Circle()
                .trim(from: 0, to: race.progress(side))
                .stroke(Theme.gold, style: StrokeStyle(lineWidth: 22, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.08), value: race.taps[side])
            VStack(spacing: 2) {
                Text(String(max(0, race.goal - race.taps[side])))
                    .font(Theme.rounded(64, .black))
                    .hardShadow(4)
                Text(L("faceoff.race.left"))
                    .font(Theme.rounded(14, .heavy))
                    .opacity(0.85)
            }
            .foregroundStyle(.white)
        }
        .frame(width: 210, height: 210)
    }
}

/// Tug of War: a rope down the middle of the phone and a knot that moves toward whoever taps faster.
private struct TugBoard: View {
    let tug: TugOfWar
    let size: CGSize

    var body: some View {
        let travel = size.height * 0.3
        ZStack {
            Capsule()
                .fill(Theme.paper)
                .frame(width: 12, height: size.height * 0.66)
                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2.5))
            line.offset(y: -travel)
            line.offset(y: travel)
            Circle()
                .fill(Theme.gold)
                .frame(width: 62, height: 62)
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 4))
                .offset(y: travel * tug.position)
                .animation(.spring(response: 0.18, dampingFraction: 0.7), value: tug.pull)
            VStack(spacing: 0) {
                hint
                    .rotationEffect(.degrees(180))
                    .frame(maxHeight: .infinity, alignment: .top)
                hint
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .padding(.vertical, 64)
        }
        .allowsHitTesting(false)
    }

    /// Pull the knot past this line to win.
    private var line: some View {
        Rectangle()
            .fill(Color.white.opacity(0.8))
            .frame(width: 150, height: 5)
    }

    private var hint: some View {
        Text(L("faceoff.tug.pull"))
            .font(Theme.rounded(26, .black))
            .foregroundStyle(.white)
            .hardShadow(3)
    }
}

/// Memory Flip: twelve cards in the middle, and a light on the end whose turn it is.
private struct FlipBoard: View {
    let game: FaceOffGame

    var body: some View {
        let flip = game.flip
        VStack(spacing: 12) {
            turnLabel(1)
                .rotationEffect(.degrees(180))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(flip.cards.indices, id: \.self) { index in
                    Button {
                        game.pick(index)
                    } label: {
                        FlipCard(picture: flip.cards[index], up: flip.isUp(index), owner: flip.owner[index])
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("flip-\(index)")
                }
            }
            .frame(maxWidth: 330)
            turnLabel(0)
        }
        .padding(.horizontal, 24)
    }

    private func turnLabel(_ side: Int) -> some View {
        let mine = game.flip.turn == side
        return Text(mine ? L("faceoff.flip.turn") : L("faceoff.flip.wait"))
            .font(Theme.rounded(mine ? 22 : 15, .black))
            .foregroundStyle(mine ? Theme.ink : .white)
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .stickerCapsule(mine ? Theme.gold : Theme.ink.opacity(0.45), depth: mine ? 3 : 0, line: 2)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: mine)
    }
}

private struct FlipCard: View {
    let picture: Int
    let up: Bool
    let owner: Int?

    private let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    var body: some View {
        ZStack {
            shape.fill(Theme.ink).offset(y: 4)
            if up {
                shape.fill(Theme.paper)
                CardPicture(picture: picture)
                    .padding(14)
            } else {
                shape.fill(Theme.surface2)
                Text("?")
                    .font(Theme.rounded(30, .black))
                    .foregroundStyle(.white.opacity(0.5))
            }
            shape.strokeBorder(owner.map { FaceOffLook.colors[$0] } ?? Theme.ink, lineWidth: owner == nil ? 3 : 5)
        }
        .frame(height: 78)
        .opacity(owner == nil ? 1 : 0.8)
        .animation(.spring(response: 0.25, dampingFraction: 0.75), value: up)
    }
}

/// Six pictures that read the same from either end of the phone: a shape and a color each.
private struct CardPicture: View {
    let picture: Int

    var body: some View {
        let color = FaceOffLook.cards[picture % FaceOffLook.cards.count]
        Group {
            switch picture % 6 {
            case 0: Circle().fill(color)
            case 1: RoundedRectangle(cornerRadius: 6, style: .continuous).fill(color)
            case 2: Diamond().fill(color)
            case 3: Capsule().fill(color).frame(height: 24)
            case 4: Circle().strokeBorder(color, lineWidth: 11)
            default: Cross().fill(color)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

private struct Diamond: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

private struct Cross: Shape {
    func path(in rect: CGRect) -> Path {
        let third = rect.width / 3
        var path = Path()
        path.addRect(CGRect(x: rect.minX + third, y: rect.minY, width: third, height: rect.height))
        path.addRect(CGRect(x: rect.minX, y: rect.minY + rect.height / 3, width: rect.width, height: rect.height / 3))
        return path
    }
}

/// Puck Shot: the table is the whole phone, with a goal at each end.
private struct PuckBoard: View {
    let table: PuckTable
    let size: CGSize

    var body: some View {
        let unit = size.width
        let mouth = unit * PuckTable.goalWidth
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color.white.opacity(0.5))
                .frame(width: unit, height: 4)
                .offset(y: size.height / 2 - 2)
            Circle()
                .strokeBorder(Color.white.opacity(0.5), lineWidth: 4)
                .frame(width: unit * 0.36, height: unit * 0.36)
                .offset(x: unit * 0.32, y: size.height / 2 - unit * 0.18)
            goal
                .frame(width: mouth, height: 14)
                .offset(x: (unit - mouth) / 2, y: 0)
            goal
                .frame(width: mouth, height: 14)
                .offset(x: (unit - mouth) / 2, y: size.height - 14)
            disc(table.paddles[1], radius: PuckTable.paddleRadius, fill: FaceOffLook.colors[1], unit: unit)
            disc(table.paddles[0], radius: PuckTable.paddleRadius, fill: FaceOffLook.colors[0], unit: unit)
            disc(table.puck, radius: PuckTable.puckRadius, fill: Theme.paper, unit: unit)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private var goal: some View {
        Capsule()
            .fill(Theme.ink)
            .overlay(Capsule().strokeBorder(Theme.gold, lineWidth: 3))
    }

    private func disc(_ at: Vec, radius: Double, fill: Color, unit: CGFloat) -> some View {
        let wide = CGFloat(radius * 2) * unit
        return Circle()
            .fill(fill)
            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 4))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 2).padding(7))
            .frame(width: wide, height: wide)
            .offset(x: CGFloat(at.x) * unit - wide / 2, y: CGFloat(at.y) * unit - wide / 2)
    }
}

// MARK: The end

/// The match is over: who won, what the loser has to do, and another go.
private struct FaceOffOver: View {
    @Environment(AppModel.self) private var model
    let game: FaceOffGame

    var body: some View {
        let winner = game.match.winner ?? 0
        let loser = game.match.loser ?? 1
        ScrollView {
            VStack(spacing: 18) {
                StickerIcon(name: "Icon-game-faceoff", size: 120)
                    .bob()
                    .partyPop(slam: true)
                Text(L("faceoff.over.title", ["name": game.names[winner]]))
                    .font(Theme.rounded(34, .black))
                    .multilineTextAlignment(.center)
                    .hardShadow(3)
                    .accessibilityIdentifier("faceoff-over")
                    .partyPop(delay: 0.18)
                Text(L("faceoff.over.score", [
                    "a": String(game.match.wins[winner]),
                    "b": String(game.match.wins[loser]),
                    "name": game.names[loser]
                ]))
                .font(Theme.rounded(16, .heavy))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                HeadToHeadLine(names: game.names)
                PunishmentCard(loser: game.names[loser], stakes: model.stakes, game: L("home.game.faceoff"))
                Button(L("faceoff.over.again")) {
                    model.tap()
                    model.nightMovesOn()
                    game.rematch()
                }
                .buttonStyle(BigButtonStyle.color(FaceOffLook.colors[0]))
                .accessibilityIdentifier("faceoff-again")
                Button(L("faceoff.over.done")) {
                    model.tap()
                    model.endFaceOff()
                }
                .buttonStyle(BigButtonStyle.white)
                .accessibilityIdentifier("faceoff-done")
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 36)
            .padding(.bottom, 28)
        }
        .overlay {
            ConfettiBurst(colors: [FaceOffLook.colors[winner % 2], Theme.gold, Theme.pink, .white])
                .ignoresSafeArea()
        }
        .onAppear {
            if let result = game.nightResult {
                model.recordNight(result)
            }
        }
    }
}

// MARK: The page on Home

/// The page of a one-phone game for two: what it is, who is playing, and the button that starts it.
struct FaceOffSheet: View {
    @Environment(AppModel.self) private var model
    var game = HomeGame.faceoff
    let onStart: ([String]) -> Void
    /// Which two of tonight's names are playing.
    @State private var picks = [0, 1]

    private var names: [String] {
        let known = model.prefs.names
        return picks.enumerated().map { seat, pick in
            known.indices.contains(pick) ? known[pick] : L(seat == 0 ? "faceoff.side.bottom" : "faceoff.side.top")
        }
    }

    var body: some View {
        let accent = game.accent
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(LinearGradient(colors: [accent, game.accent2], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(alignment: .topTrailing) {
                            StickerIcon(name: game.icon, size: 130)
                                .bob()
                                .padding(16)
                        }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(game.title)
                            .font(Theme.rounded(36, .black))
                            .hardShadow(3)
                        Text(L("faceoff.players"))
                            .font(Theme.rounded(13, .black))
                            .opacity(0.9)
                    }
                    .padding(20)
                }
                .frame(height: 200)
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.ink, lineWidth: 3.5))
                .overlay(alignment: .topLeading) {
                    FavoriteButton(game: game)
                        .padding(12)
                }
                .padding(.bottom, 4)
                Text(game.tagline)
                    .font(Theme.rounded(18, .heavy))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(1...3, id: \.self) { step in
                        HStack(alignment: .top, spacing: 12) {
                            Text(String(step))
                                .font(Theme.rounded(15, .black))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 28, height: 28)
                                .background(Theme.gold, in: Circle())
                            Text(L("\(game.rawValue).how\(step)"))
                                .font(Theme.rounded(15, .semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(16)
                .sticker(Theme.surface2, radius: 20, depth: 4)
                .padding(.bottom, 4)
                seats
                HeadToHeadLine(names: names)
                StakesCard(text: Binding(
                    get: { model.stakes },
                    set: { model.stakes = $0 }
                ))
                Button {
                    onStart(names)
                } label: {
                    Label(L("faceoff.start"), glyph: "play")
                }
                .buttonStyle(BigButtonStyle.color(accent))
                .shine()
                .accessibilityIdentifier("faceoff-start")
                Text(L("\(game.rawValue).start.detail"))
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .padSheet()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.surface)
        .preferredColorScheme(.dark)
    }

    /// Who sits at which end. With more than two names on Home, a tap moves to the next one.
    private var seats: some View {
        let canSwap = model.prefs.names.count > 2
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                seat(1)
                Text(L("faceoff.vs"))
                    .font(Theme.rounded(16, .black))
                    .opacity(0.7)
                seat(0)
            }
            if canSwap {
                Text(L("faceoff.swap"))
                    .font(Theme.rounded(13, .semibold))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    /// The ends of the phone, or the disc colors in a game played side by side.
    private func seatLabel(_ seat: Int) -> String {
        if [.four, .pairs, .boxes, .vanish, .flip, .fuse, .pits].contains(game) { return seat == 0 ? "faceoff.side.bottom" : "faceoff.side.top" }
        if game == .yesno { return seat == 0 ? "yesno.seat.keeper" : "yesno.seat.asker" }
        return seat == 0 ? "faceoff.end.bottom" : "faceoff.end.top"
    }

    private func seat(_ seat: Int) -> some View {
        Button {
            let count = model.prefs.names.count
            guard count > 2 else { return }
            model.tap()
            var next = (picks[seat] + 1) % count
            if next == picks[1 - seat] { next = (next + 1) % count }
            picks[seat] = next
        } label: {
            VStack(spacing: 2) {
                Text(L(seatLabel(seat)).uppercased())
                    .font(Theme.rounded(10.5, .black))
                    .opacity(0.8)
                Text(names[seat])
                    .font(Theme.rounded(18, .black))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 8)
            .sticker(FaceOffLook.colors[seat], radius: 16, depth: 4, line: 2.5)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("faceoff-seat-\(seat)")
    }
}
