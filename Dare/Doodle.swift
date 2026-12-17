import SwiftUI

// Doodle Chain: everyone starts a chain with a word. The next player draws it, the next
// guesses what the drawing is, the next draws that guess, and so on around the group.
// Then the chains are played back one step at a time, and everyone hands out hearts.

struct DoodleStroke: Codable, Equatable {
    var color: Int
    var width: Int
    /// x, y pairs from 0 to 1000 across the square pad.
    var points: [Int]
}

struct DoodleDrawing: Codable, Equatable {
    var strokes: [DoodleStroke] = []

    static let palette = ["#150833", "#FF4B4B", "#FF9F1C", "#FFD23F", "#2DD4A7", "#3B82F6", "#A855F7", "#FF9ED2"]
    /// Pen sizes, on a pad 320 points wide.
    static let widths: [CGFloat] = [3, 7, 16]
    /// Keeps a drawing small enough to send around the room quickly.
    static let maxPoints = 3000

    var isEmpty: Bool { strokes.isEmpty }
    var pointCount: Int { strokes.reduce(0) { $0 + $1.points.count / 2 } }

    /// A copy with every number in range and no more than `maxPoints` points.
    func cleaned() -> DoodleDrawing {
        var copy = DoodleDrawing()
        var budget = DoodleDrawing.maxPoints
        for stroke in strokes where budget > 0 && stroke.points.count >= 2 {
            let pairs = min(stroke.points.count / 2, budget)
            budget -= pairs
            let points = stroke.points.prefix(pairs * 2).map { min(1000, max(0, $0)) }
            copy.strokes.append(DoodleStroke(
                color: min(DoodleDrawing.palette.count - 1, max(0, stroke.color)),
                width: min(DoodleDrawing.widths.count - 1, max(0, stroke.width)),
                points: Array(points)
            ))
        }
        return copy
    }
}

final class DoodleRules: PartyRules {
    enum Phase: String, Codable {
        case play, reveal, over
    }

    enum Task: String, Codable {
        case write, draw, guess
    }

    struct Entry: Codable, Equatable {
        let author: Int
        var text: String?
        var drawing: DoodleDrawing?
        /// The player was away or out of time, so the last drawing or words were passed along for them.
        var skipped = false
    }

    /// One step of a chain, as the reveal shows it.
    struct Shown: Codable, Equatable, Identifiable {
        let chain: Int
        let index: Int
        let author: String
        let mine: Bool
        let text: String?
        let drawing: DoodleDrawing?
        let skipped: Bool
        var hearts: Int
        var liked: Bool
        var id: Int { chain * 1000 + index }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var step: Int
        var steps: Int
        var waitingFor: [String]
        /// The host said not to wait: a few seconds left before the chains move on.
        var hurry: Bool
        // While playing, this seat only.
        var seat: Int
        var task: Task?
        /// The word to draw, the suggested word to start a chain with, or, when there is
        /// no drawing to guess, the words that came before.
        var prompt: String?
        /// The drawing to guess.
        var drawing: DoodleDrawing?
        var done: Bool
        // The reveal, the same for everyone.
        var chain: Int
        var chains: Int
        var chainOwner: String
        var shown: [Shown]
        var chainLength: Int
        /// At the end: the moments with the most hearts, best first.
        var best: [Shown]
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case write(String)
        case draw(DoodleDrawing)
        case like(Int, Int)
        case next
        /// Host: the rest of this chain at once.
        case showAll
        case again
        case skipWaiting
        /// Host: the few seconds after "Don't wait" are up.
        case timeUp
    }

    static let maxSteps = 9
    static let maxText = 60
    /// Seconds everyone gets to finish after the host says not to wait.
    static let hurrySeconds: Double = 5
    /// How many favorites the end screen shows.
    static let bestCount = 3

    /// Steps in a chain. Always odd, so every chain ends on a guess and the replay has a punchline.
    static func steps(for players: Int) -> Int {
        var steps = min(players, maxSteps)
        if steps % 2 == 0 {
            steps -= 1
        }
        return max(1, steps)
    }

    let game = PartyGame.doodle
    let players: [String]
    let steps: Int
    private let prompts: [String]
    private var used: [Int] = []
    private(set) var phase = Phase.play
    private(set) var step = 0
    private(set) var chains: [[Entry]] = []
    private var suggestions: [String] = []
    private var away: Set<Int> = []
    private var hurryUntil: Date?
    private(set) var revealChain = 0
    private(set) var revealCount = 1
    /// Who gave a heart to each entry, keyed "chain-entry". The shared screen counts as one seat.
    private var hearts: [String: Set<Int>] = [:]
    private(set) var scores: [Int]

    init?(players: [String], prompts: [String]) {
        guard players.count >= PartyGame.doodle.minPlayers, prompts.count >= players.count else { return nil }
        self.players = players
        self.prompts = prompts
        self.steps = DoodleRules.steps(for: players.count)
        self.scores = Array(repeating: 0, count: players.count)
        deal()
    }

    private var seats: Range<Int> { 0..<players.count }

    private func deal() {
        var choices = Array(prompts.indices).filter { !used.contains($0) }.shuffled()
        if choices.count < players.count {
            used = []
            choices = Array(prompts.indices).shuffled()
        }
        let picked = Array(choices.prefix(players.count))
        used += picked
        suggestions = picked.map { prompts[$0] }
        chains = Array(repeating: [], count: players.count)
        step = 0
        phase = .play
        hurryUntil = nil
        revealChain = 0
        revealCount = 1
        hearts = [:]
        scores = Array(repeating: 0, count: players.count)
    }

    /// The chain a seat works on at a step. Chain `c` starts with seat `c` and moves one seat along each step.
    func chain(for seat: Int, step: Int) -> Int {
        let count = players.count
        return ((seat - step) % count + count) % count
    }

    func task(at step: Int) -> Task {
        step == 0 ? .write : step % 2 == 1 ? .draw : .guess
    }

    private func hasDone(_ seat: Int) -> Bool {
        chains[chain(for: seat, step: step)].count > step
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat), phase == .play else { return false }
        return !hasDone(seat)
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        moveOnIfReady()
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .write(raw):
            guard phase == .play, seats.contains(seat), task(at: step) != .draw, !hasDone(seat) else { return }
            let text = DoodleRules.clean(raw)
            guard !text.isEmpty else { return }
            chains[chain(for: seat, step: step)].append(Entry(author: seat, text: text, drawing: nil))
            moveOnIfReady()
        case let .draw(drawing):
            guard phase == .play, seats.contains(seat), task(at: step) == .draw, !hasDone(seat) else { return }
            let index = chain(for: seat, step: step)
            let clean = drawing.cleaned()
            // A blank page is passed along like a skipped turn, so the next player has something to guess.
            chains[index].append(clean.isEmpty ? filler(for: seat, chain: index) : Entry(author: seat, text: nil, drawing: clean))
            moveOnIfReady()
        case let .like(chain, entry):
            guard phase == .reveal || phase == .over, seats.contains(seat) || seat == PartySeat.table,
                  chains.indices.contains(chain), chains[chain].indices.contains(entry),
                  chains[chain][entry].author != seat, isRevealed(chain, entry) else { return }
            let key = "\(chain)-\(entry)"
            var given = hearts[key] ?? []
            if given.contains(seat) {
                given.remove(seat)
            } else {
                given.insert(seat)
            }
            hearts[key] = given
            tally()
        case .next:
            guard host, phase == .reveal else { return }
            if revealCount < chains[revealChain].count {
                revealCount += 1
            } else if revealChain + 1 < chains.count {
                revealChain += 1
                revealCount = 1
            } else {
                phase = .over
            }
        case .showAll:
            guard host, phase == .reveal, chains.indices.contains(revealChain) else { return }
            revealCount = chains[revealChain].count
        case .again:
            guard host, phase == .over else { return }
            deal()
        case .skipWaiting:
            guard host, phase == .play else { return }
            if task(at: step) == .write {
                // Nothing half done to lose: the suggested words start the chains.
                advance()
            } else if hurryUntil == nil {
                // Pencils down in a few seconds: every phone sends what it has, then the host calls time.
                hurryUntil = Date().addingTimeInterval(DoodleRules.hurrySeconds)
            }
        case .timeUp:
            guard host, phase == .play, let until = hurryUntil, Date() >= until.addingTimeInterval(-0.5) else { return }
            advance()
        }
    }

    private func isRevealed(_ chain: Int, _ entry: Int) -> Bool {
        phase == .over || chain < revealChain || (chain == revealChain && entry < revealCount)
    }

    static func clean(_ raw: String) -> String {
        let text = raw.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(text.prefix(maxText))
    }

    private func moveOnIfReady() {
        guard phase == .play else { return }
        if seats.filter({ !away.contains($0) }).allSatisfy({ hasDone($0) }) {
            advance()
        }
    }

    /// What goes in a chain for a player who didn't take their turn: the suggested words to start,
    /// the last drawing in the chain for a drawing (or the last words if nobody drew yet),
    /// and the last words for a guess. Never a blank page or a question mark.
    private func filler(for seat: Int, chain index: Int) -> Entry {
        let earlier = chains[index].prefix(step)
        let words = earlier.last { !($0.text ?? "").isEmpty }?.text ?? suggestions[index]
        switch task(at: step) {
        case .write:
            return Entry(author: seat, text: suggestions[index], drawing: nil)
        case .draw:
            if let drawing = earlier.last(where: { !($0.drawing?.isEmpty ?? true) })?.drawing {
                return Entry(author: seat, text: nil, drawing: drawing, skipped: true)
            }
            return Entry(author: seat, text: words, drawing: nil, skipped: true)
        case .guess:
            return Entry(author: seat, text: words, drawing: nil, skipped: true)
        }
    }

    /// Fills in for anyone who left or ran out of time, then moves every chain one seat along.
    private func advance() {
        for seat in seats where !hasDone(seat) {
            let index = chain(for: seat, step: step)
            chains[index].append(filler(for: seat, chain: index))
        }
        hurryUntil = nil
        step += 1
        if step >= steps {
            phase = .reveal
            revealChain = 0
            revealCount = 1
        } else {
            moveOnIfReady()
        }
    }

    private func tally() {
        var totals = Array(repeating: 0, count: players.count)
        for (key, given) in hearts {
            let parts = key.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 2, chains.indices.contains(parts[0]), chains[parts[0]].indices.contains(parts[1]) else { continue }
            totals[chains[parts[0]][parts[1]].author] += given.count
        }
        scores = totals
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    private func shownEntry(_ chain: Int, _ index: Int, for seat: Int) -> Shown {
        let entry = chains[chain][index]
        let given = hearts["\(chain)-\(index)"] ?? []
        return Shown(
            chain: chain,
            index: index,
            author: players.indices.contains(entry.author) ? players[entry.author] : "",
            mine: entry.author == seat,
            text: entry.text,
            drawing: entry.drawing,
            skipped: entry.skipped,
            hearts: given.count,
            liked: given.contains(seat)
        )
    }

    func view(for seat: Int) -> View {
        let player = seats.contains(seat)
        let playing = phase == .play && player
        let index = player ? chain(for: seat, step: step) : 0
        let task: Task? = playing ? self.task(at: step) : nil
        var prompt: String?
        var drawing: DoodleDrawing?
        if playing {
            let earlier = chains[index].prefix(step)
            switch task {
            case .write: prompt = suggestions[index]
            case .draw: prompt = chains[index].indices.contains(step - 1) ? chains[index][step - 1].text : nil
            case .guess:
                // The most recent real drawing. If nobody in this chain has drawn yet, the words instead.
                if let found = earlier.last(where: { !($0.drawing?.isEmpty ?? true) })?.drawing {
                    drawing = found
                } else {
                    prompt = earlier.last { !($0.text ?? "").isEmpty }?.text ?? suggestions[index]
                }
            case nil: break
            }
        }
        // The replay shows one chain at a time. At the end only the favorites go out, not a whole chain.
        let shown: [Shown] = phase == .reveal && chains.indices.contains(revealChain)
            ? (0..<min(revealCount, chains[revealChain].count)).map { shownEntry(revealChain, $0, for: seat) }
            : []
        var best: [Shown] = []
        if phase == .over {
            var loved: [Shown] = []
            for chain in chains.indices {
                for entry in chains[chain].indices where !(hearts["\(chain)-\(entry)"] ?? []).isEmpty {
                    loved.append(shownEntry(chain, entry, for: seat))
                }
            }
            best = Array(loved.sorted {
                $0.hearts != $1.hearts ? $0.hearts > $1.hearts : ($0.chain, $0.index) < ($1.chain, $1.index)
            }.prefix(DoodleRules.bestCount))
        }
        return View(
            phase: phase,
            step: step,
            steps: steps,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            hurry: phase == .play && hurryUntil != nil,
            seat: seat,
            task: task,
            prompt: prompt,
            drawing: drawing,
            done: playing && hasDone(seat),
            chain: revealChain,
            chains: chains.count,
            chainOwner: players.indices.contains(revealChain) ? players[revealChain] : "",
            shown: shown,
            chainLength: chains.indices.contains(revealChain) ? chains[revealChain].count : 0,
            best: best,
            scores: PartyScore.ranked(players, scores)
        )
    }

    static let botGuesses = [
        "A very tired horse", "Spaghetti tornado", "My landlord", "A haunted toaster", "Pizza on a rocket",
        "A sad snowman", "Grandma at the gym", "A cat lawyer", "The moon eating cheese", "A shark in a hat",
    ]

    /// A pretend player's drawing: a few loose scribbles.
    static func botDrawing() -> DoodleDrawing {
        var drawing = DoodleDrawing()
        for _ in 0..<Int.random(in: 2...4) {
            var x = Int.random(in: 200...800)
            var y = Int.random(in: 200...800)
            var points: [Int] = []
            for _ in 0..<24 {
                x = min(950, max(50, x + Int.random(in: -60...60)))
                y = min(950, max(50, y + Int.random(in: -60...60)))
                points += [x, y]
            }
            drawing.strokes.append(DoodleStroke(color: Int.random(in: 0..<DoodleDrawing.palette.count), width: 1, points: points))
        }
        return drawing
    }

    static func bot(_ view: View) -> Action? {
        guard view.phase == .play, !view.done, let task = view.task else { return nil }
        switch task {
        case .write: return .write(view.prompt ?? "A cat in a bathtub")
        case .draw: return .draw(botDrawing())
        case .guess: return .write(botGuesses.randomElement() ?? "A blob")
        }
    }
}

// MARK: Drawing

/// Draws a doodle into whatever square it is given.
struct DoodleCanvas: View {
    let drawing: DoodleDrawing
    var extra: DoodleStroke?

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 1000
            let pen = size.width / 320
            for stroke in drawing.strokes + (extra.map { [$0] } ?? []) {
                let color = Color(hex: DoodleDrawing.palette[min(stroke.color, DoodleDrawing.palette.count - 1)])
                let width = DoodleDrawing.widths[min(stroke.width, DoodleDrawing.widths.count - 1)] * pen
                let pairs = stroke.points.count / 2
                guard pairs > 0 else { continue }
                let first = CGPoint(x: CGFloat(stroke.points[0]) * scale, y: CGFloat(stroke.points[1]) * scale)
                if pairs == 1 {
                    let dot = CGRect(x: first.x - width / 2, y: first.y - width / 2, width: width, height: width)
                    context.fill(Path(ellipseIn: dot), with: .color(color))
                    continue
                }
                var path = Path()
                path.move(to: first)
                for index in 1..<pairs {
                    path.addLine(to: CGPoint(x: CGFloat(stroke.points[index * 2]) * scale, y: CGFloat(stroke.points[index * 2 + 1]) * scale))
                }
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .background(Theme.paper)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.ink, lineWidth: 3))
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.ink).offset(y: 5))
        .padding(.bottom, 5)
        .accessibilityLabel(L("doodle.drawing"))
    }
}

/// The drawing pad: draw with a finger, pick a color and a pen, undo, clear.
struct DoodlePad: View {
    @Binding var drawing: DoodleDrawing
    /// On a small screen the colors and pens share one row, and undo and clear sit on the pad,
    /// so the pad itself gets the room.
    var compact = false
    @State private var color = 0
    @State private var width = 1
    @State private var current: DoodleStroke?

    var body: some View {
        VStack(spacing: compact ? 8 : 10) {
            GeometryReader { box in
                let side = box.size.width
                DoodleCanvas(drawing: drawing, extra: current)
                    .frame(width: side, height: side)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onChanged { value in
                                add(value.location, side: side)
                            }
                            .onEnded { _ in
                                finish()
                            }
                    )
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityElement()
            .accessibilityLabel(L("doodle.pad"))
            .accessibilityIdentifier("doodle-pad")
            .overlay(alignment: .topTrailing) {
                if compact {
                    HStack(spacing: 6) {
                        undoButton
                        clearButton
                    }
                    .padding(8)
                }
            }
            if compact {
                HStack(spacing: 4) {
                    colorButtons(size: 24)
                    Spacer(minLength: 6)
                    penButtons(size: 28)
                }
            } else {
                HStack(spacing: 6) {
                    colorButtons(size: 30)
                }
                HStack(spacing: 8) {
                    penButtons(size: 40)
                    Spacer(minLength: 0)
                    undoButton
                    clearButton
                }
            }
        }
    }

    /// One round button per color. `size` is the width of each.
    @ViewBuilder
    private func colorButtons(size: CGFloat) -> some View {
        ForEach(DoodleDrawing.palette.indices, id: \.self) { index in
            Button {
                PartyFX.tap()
                color = index
            } label: {
                Circle()
                    .fill(Color(hex: DoodleDrawing.palette[index]))
                    .frame(width: size, height: size)
                    .overlay(Circle().strokeBorder(color == index ? Theme.gold : Theme.ink, lineWidth: color == index ? 4 : 2.5))
                    .scaleEffect(color == index ? 1.15 : 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("doodle.color", ["n": String(index + 1)]))
        }
    }

    /// One button per pen size, each showing a dot that size. `size` is the width of each.
    @ViewBuilder
    private func penButtons(size: CGFloat) -> some View {
        ForEach(DoodleDrawing.widths.indices, id: \.self) { index in
            Button {
                PartyFX.tap()
                width = index
            } label: {
                let dot = (size < 40 ? 4 : 6) + CGFloat(index) * (size < 40 ? 5 : 6)
                Circle()
                    .fill(width == index ? Theme.ink : .white)
                    .frame(width: dot, height: dot)
                    .frame(width: size, height: size < 40 ? size : 36)
                    .background(Capsule().fill(width == index ? Theme.gold : Theme.surface2))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("doodle.pen", ["n": String(index + 1)]))
        }
    }

    private var undoButton: some View {
        Button {
            PartyFX.tap()
            if !drawing.strokes.isEmpty {
                drawing.strokes.removeLast()
            }
        } label: {
            Glyph("undo", size: 18)
                .foregroundStyle(.white)
                .frame(width: compact ? 38 : 44, height: compact ? 32 : 36)
                .background(Capsule().fill(Theme.surface2))
                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: compact ? 2 : 0))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("doodle.undo"))
    }

    private var clearButton: some View {
        Button {
            PartyFX.warn()
            drawing.strokes.removeAll()
        } label: {
            Glyph("trash", size: 18)
                .foregroundStyle(.white)
                .frame(width: compact ? 38 : 44, height: compact ? 32 : 36)
                .background(Capsule().fill(Theme.surface2))
                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: compact ? 2 : 0))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("doodle.clear"))
    }

    private func add(_ location: CGPoint, side: CGFloat) {
        // The stroke still under the finger counts toward the limit too.
        let used = drawing.pointCount + (current?.points.count ?? 0) / 2
        guard side > 0, used < DoodleDrawing.maxPoints else { return }
        let x = Int((location.x / side * 1000).rounded())
        let y = Int((location.y / side * 1000).rounded())
        guard (0...1000).contains(x), (0...1000).contains(y) else { return }
        if current == nil {
            current = DoodleStroke(color: color, width: width, points: [x, y])
            return
        }
        guard var stroke = current else { return }
        let count = stroke.points.count
        let dx = x - stroke.points[count - 2]
        let dy = y - stroke.points[count - 1]
        // Skip points closer than about one percent of the pad, which keeps drawings small.
        guard dx * dx + dy * dy > 64 else { return }
        stroke.points += [x, y]
        current = stroke
    }

    private func finish() {
        if let stroke = current {
            drawing.strokes.append(stroke)
        }
        current = nil
    }
}

// MARK: Screen

struct DoodleScreen: View {
    let view: DoodleRules.View
    let ctx: PartyContext
    @State private var text = ""
    @State private var drawing = DoodleDrawing()
    /// When this phone saw the host say not to wait, for the pencils down countdown.
    @State private var hurryStart: Date?
    /// The height the page has to fill, to fit the drawing pad on a small screen.
    @State private var pageHeight: CGFloat = 0
    @FocusState private var typing: Bool

    /// Below this height the pad's controls squeeze into one row so the pad can be bigger.
    static let compactHeight: CGFloat = 720

    private func send(_ action: DoodleRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    private var kicker: String {
        switch view.phase {
        case .play: return L("doodle.step", ["n": String(view.step + 1), "of": String(view.steps)])
        case .reveal: return L("doodle.chainOf", ["n": String(view.chain + 1), "of": String(view.chains)])
        case .over: return L("doodle.favorites")
        }
    }

    /// The card the replay should scroll to: the newest step on show. Each card carries its step as its id.
    var scrollTarget: Int? {
        view.phase == .reveal && !view.shown.isEmpty ? view.shown.count - 1 : nil
    }

    private var canSendText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        PartyPage(game: .doodle, kicker: kicker, scrolls: !(view.task == .draw && !view.done), scrollTarget: scrollTarget) {
            switch view.phase {
            case .play: play
            case .reveal: reveal
            case .over:
                favorites
                PartyFinal(scores: view.scores, game: .doodle, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(DoodleRules.Action.again))
                }
            }
        }
        .background {
            GeometryReader { box in
                Color.clear
                    .onAppear {
                        pageHeight = box.size.height
                    }
                    .onChange(of: box.size.height) { _, now in
                        pageHeight = now
                    }
            }
        }
        .onAppear {
            if view.hurry {
                hurryStart = Date()
            }
        }
        .onChange(of: view.step) { _, _ in
            text = ""
            drawing = DoodleDrawing()
            if view.task != nil && !view.done {
                PartyFX.sound("whoosh")
                PartyFX.tap()
            }
        }
        .onChange(of: view.hurry) { _, now in
            hurryStart = now ? Date() : nil
        }
        .onChange(of: view.shown.count) { before, now in
            if now > before {
                PartyFX.sound("flip")
            }
        }
        .task(id: view.hurry) {
            guard view.hurry else { return }
            // Just before time is called, whatever is on the screen goes in.
            try? await Task.sleep(nanoseconds: UInt64((DoodleRules.hurrySeconds - 0.5) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            sendWhatIsThere()
            guard ctx.isHost else { return }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            send(.timeUp)
        }
    }

    /// Pencils down: sends the drawing or the words on this phone, if there are any.
    private func sendWhatIsThere() {
        guard ctx.seat >= 0, let task = view.task, !view.done else { return }
        switch task {
        case .draw:
            if !drawing.isEmpty {
                send(.draw(drawing))
            }
        case .write, .guess:
            if canSendText {
                typing = false
                send(.write(text))
            }
        }
    }

    /// Sends the words typed for a start or a guess. Also what Return on the keyboard should do.
    func sendText() {
        guard canSendText else { return }
        typing = false
        PartyFX.sound("pop")
        send(.write(text))
    }

    // MARK: Playing

    @ViewBuilder
    private var play: some View {
        pencilsDown
        if let task = view.task, ctx.seat >= 0, !view.done {
            switch task {
            case .write: write
            case .draw: draw
            case .guess: guess
            }
        } else {
            PartyHeadline(L("doodle.waiting"), detail: L("doodle.waiting.detail"))
            stepDots
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    /// The few seconds after the host said not to wait.
    @ViewBuilder
    private var pencilsDown: some View {
        if view.hurry, let start = hurryStart {
            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let left = max(0, DoodleRules.hurrySeconds - timeline.date.timeIntervalSince(start))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("doodle.pencilsDown", ["n": String(max(1, Int(left.rounded(.up))))]))
                        .font(Theme.rounded(20, .black))
                        .monospacedDigit()
                    Text(L("doodle.pencilsDown.detail"))
                        .font(Theme.rounded(13, .bold))
                        .opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .sticker(Theme.danger, radius: 18, depth: 4)
                .padding(.bottom, 4)
            }
            .accessibilityIdentifier("doodle-hurry")
        }
    }

    @ViewBuilder
    private var write: some View {
        PartyHeadline(L("doodle.write.title"), detail: L("doodle.write.detail"))
        PartyField(text: $text, placeholder: L("doodle.write.placeholder"), limit: DoodleRules.maxText, id: "doodle-field", typing: $typing, onReturn: { sendText() })
            .onAppear {
                if text.isEmpty {
                    text = view.prompt ?? ""
                }
            }
        sendButton(L("doodle.write.send"))
    }

    /// A card with words on it: what to draw, or what a chain said when nobody drew it.
    private func wordsCard(_ title: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Theme.rounded(13, .black))
                .opacity(0.7)
            Text(words)
                .font(Theme.rounded(24, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("doodle-prompt")
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .sticker(Theme.gold, radius: 18, depth: 4)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var draw: some View {
        wordsCard(L("doodle.draw.title"), view.prompt ?? "")
        DoodlePad(drawing: $drawing, compact: pageHeight > 0 && pageHeight < DoodleScreen.compactHeight)
        let ready = !drawing.isEmpty
        Button(L("doodle.draw.send")) {
            PartyFX.sound("pop")
            send(.draw(drawing))
        }
        .buttonStyle(ready ? BigButtonStyle.color(PartyGame.doodle.accent) : BigButtonStyle.off)
        .disabled(!ready)
        .accessibilityIdentifier("doodle-send-drawing")
    }

    @ViewBuilder
    private var guess: some View {
        PartyHeadline(L("doodle.guess.title"), detail: L("doodle.guess.detail"))
        if let drawing = view.drawing {
            DoodleCanvas(drawing: drawing)
                .frame(maxWidth: 360)
                .frame(maxWidth: .infinity)
        } else {
            wordsCard(L("doodle.guess.words"), view.prompt ?? "")
        }
        PartyField(text: $text, placeholder: L("doodle.guess.placeholder"), limit: DoodleRules.maxText, id: "doodle-field", typing: $typing, onReturn: { sendText() })
        sendButton(L("doodle.guess.send"))
    }

    private func sendButton(_ title: String) -> some View {
        let ready = canSendText
        return Button(title) {
            sendText()
        }
        .buttonStyle(ready ? BigButtonStyle.color(PartyGame.doodle.accent) : BigButtonStyle.off)
        .disabled(!ready)
        .accessibilityIdentifier("doodle-send")
    }

    /// One dot per step, filled in as the chains move along.
    private var stepDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<view.steps, id: \.self) { index in
                Circle()
                    .fill(index < view.step ? PartyGame.doodle.accent2 : index == view.step ? Theme.gold : Theme.surface2)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: Reveal

    @ViewBuilder
    private var reveal: some View {
        PartyHeadline(L("doodle.chain.title", ["name": view.chainOwner]), detail: L("doodle.chain.detail"))
        ForEach(view.shown) { entry in
            shownCard(entry)
                .partyPop()
                .id(entry.index)
        }
        if ctx.isHost {
            let last = view.shown.count >= view.chainLength
            let finalChain = view.chain + 1 >= view.chains
            Button(L(!last ? "doodle.next" : finalChain ? "doodle.toFavorites" : "doodle.nextChain")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.doodle.accent))
            .accessibilityIdentifier("doodle-next")
            if !last && view.chainLength - view.shown.count > 1 {
                Button(L("doodle.showAll")) {
                    send(.showAll)
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("doodle-show-all")
            }
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The end: the moments that got the most hearts, above the scores.
    @ViewBuilder
    private var favorites: some View {
        if !view.best.isEmpty {
            PartySection(L("doodle.best"))
            ForEach(view.best) { entry in
                shownCard(entry)
                    .partyPop()
            }
        }
    }

    private func shownCard(_ entry: DoodleRules.Shown) -> some View {
        let byline = entry.skipped
            ? entry.author + " " + L("doodle.skipped")
            : L(entry.drawing != nil ? "doodle.drew" : entry.index == 0 ? "doodle.started" : "doodle.guessed", ["name": entry.author])
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(byline)
                    .font(Theme.rounded(13, .black))
                    .opacity(0.75)
                Spacer(minLength: 0)
                heartButton(entry)
            }
            if let drawing = entry.drawing {
                DoodleCanvas(drawing: drawing)
                    .frame(maxWidth: 360)
                    .frame(maxWidth: .infinity)
            } else {
                Text(entry.text ?? "")
                    .font(Theme.rounded(24, .black))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(entry.drawing == nil ? Theme.ink : .white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(entry.drawing == nil ? Theme.paper : Theme.surface2, radius: 22, depth: 4)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func heartButton(_ entry: DoodleRules.Shown) -> some View {
        if entry.mine {
            if entry.hearts > 0 {
                Label(String(entry.hearts), glyph: "heart-fill", size: 15)
                    .font(Theme.rounded(14, .black))
                    .foregroundStyle(Theme.danger)
            }
        } else {
            Button {
                PartyFX.sound("pop")
                PartyFX.tap()
                send(.like(entry.chain, entry.index))
            } label: {
                HStack(spacing: 4) {
                    Glyph(entry.liked ? "heart-fill" : "heart", size: 16)
                    if entry.hearts > 0 {
                        Text(String(entry.hearts))
                    }
                }
                .font(Theme.rounded(15, .black))
                .foregroundStyle(entry.liked ? .white : Theme.danger)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(entry.liked ? Theme.danger : Color.white.opacity(0.9)))
                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
                .scaleEffect(entry.liked ? 1.08 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: entry.liked)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("doodle.heart"))
            .accessibilityIdentifier("heart-\(entry.index)")
        }
    }
}
