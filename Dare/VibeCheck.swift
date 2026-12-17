import SwiftUI

// Vibe Check: a question on a scale, like "How much of a morning person are you?".
// Everyone secretly puts themselves on the scale, then guesses where the room will land
// on average. The closer the guess, the more points. Then the whole room is laid out
// on one line for everyone to argue about.

struct VibeScale: Codable, Equatable {
    let q: String
    let low: String
    let high: String
}

struct VibeFile: Codable {
    let scales: [VibeScale]
    /// Grown-up scales, mixed in on a wild night.
    var wild: [VibeScale]? = nil
}

final class VibeRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case answer, reveal, over
    }

    struct Dot: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let me: Int
        let guess: Int
        let points: Int
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        var scale: VibeScale
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Skips sent for an earlier step are ignored.
        var step: Int
        // This seat only.
        var seat: Int
        var answered: Bool
        // The reveal.
        var average: Int?
        var dots: [Dot]
        /// Whoever read the room best, tied names joined. Nil when nobody scored.
        var closest: String?
        /// The seats that read the room best.
        var best: [Int]
        var outlier: String?
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case answer(me: Int, guess: Int)
        case next
        case again
        case skipWaiting(step: Int)
    }

    static let rounds = 5
    /// Points for a perfect guess. Each step away from the average costs four.
    static let perfect = 100
    /// Someone is only out on their own this far from the average...
    static let outlierDistance = 25
    /// ...and this much further out than the next person.
    static let outlierGap = 15

    let game = PartyGame.vibe
    let players: [String]
    private let scales: [VibeScale]
    private var used: [Int] = []
    private(set) var phase = Phase.answer
    private(set) var round = 0
    private var scale: VibeScale
    private(set) var answers: [Int: (me: Int, guess: Int)] = [:]
    private var points: [Int: Int] = [:]
    private(set) var average = 0
    private(set) var scores: [Int]
    private var away: Set<Int> = []

    init?(players: [String], scales: [VibeScale]) {
        guard players.count >= PartyGame.vibe.minPlayers, scales.count >= VibeRules.rounds, let first = scales.first else { return nil }
        self.players = players
        self.scales = scales
        self.scale = first
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// Where the game is: the round and the phase.
    var step: Int {
        round * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The host may skip the stragglers once two people are in, so there is a room to read.
    var canSkip: Bool {
        phase == .answer && answers.count >= 2
    }

    private func startRound() {
        round += 1
        var choices = Array(scales.indices).filter { !used.contains($0) }
        if choices.isEmpty {
            used = []
            choices = Array(scales.indices)
        }
        let pick = choices.randomElement() ?? 0
        used.append(pick)
        scale = scales[pick]
        answers = [:]
        points = [:]
        phase = .answer
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        return phase == .answer && answers[seat] == nil
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        phase == .answer ? L("vibe.step.answer") : ""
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
        case let .answer(me, guess):
            guard phase == .answer, seats.contains(seat), answers[seat] == nil else { return }
            answers[seat] = (me: min(100, max(0, me)), guess: min(100, max(0, guess)))
            moveOnIfReady()
        case .next:
            guard host, phase == .reveal else { return }
            if round >= VibeRules.rounds {
                phase = .over
            } else {
                startRound()
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            round = 0
            // The scales already played stay used, so a second game asks new ones.
            startRound()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            score()
        }
    }

    private func moveOnIfReady() {
        guard phase == .answer else { return }
        if seats.filter({ !away.contains($0) }).allSatisfy({ answers[$0] != nil }) {
            score()
        }
    }

    private func score() {
        let values = answers.values.map { $0.me }
        guard !values.isEmpty else { return }
        average = Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
        for (seat, answer) in answers {
            let gained = max(0, VibeRules.perfect - 4 * abs(answer.guess - average))
            points[seat] = gained
            scores[seat] += gained
        }
        phase = .reveal
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .reveal
        let dots: [Dot] = open ? answers.keys.sorted().compactMap { index in
            guard let answer = answers[index] else { return nil }
            return Dot(seat: index, name: players[index], me: answer.me, guess: answer.guess, points: points[index] ?? 0)
        } : []
        // The best guess, shared when tied, and nobody's if nobody scored.
        let top = dots.map(\.points).max() ?? 0
        let best = top > 0 ? dots.filter { $0.points == top } : []
        // Out on their own: well away from the average, and well beyond the next furthest.
        var odd: Dot?
        if dots.count >= 3 {
            let far = dots.sorted { abs($0.me - average) > abs($1.me - average) }
            let first = abs(far[0].me - average)
            let second = abs(far[1].me - average)
            if first >= VibeRules.outlierDistance && first - second >= VibeRules.outlierGap {
                odd = far[0]
            }
        }
        return View(
            phase: phase,
            round: round,
            rounds: VibeRules.rounds,
            scale: scale,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            seat: seat,
            answered: answers[seat] != nil,
            average: open ? average : nil,
            dots: dots,
            closest: best.isEmpty ? nil : best.map(\.name).joined(separator: " & "),
            best: best.map(\.seat),
            outlier: odd.map(\.name),
            scores: PartyScore.ranked(players, scores)
        )
    }

    static func bot(_ view: View) -> Action? {
        guard view.phase == .answer, !view.answered else { return nil }
        return .answer(me: Int.random(in: 0...100), guess: Int.random(in: 20...80))
    }
}

// MARK: Screen

/// A scale from one end to the other, with a marker to drag or tap into place.
struct VibeSlider: View {
    @Binding var value: Double
    let color: Color
    let label: String
    /// Decided at the start of each drag: sideways moves the marker, up and down scrolls the page.
    @State private var sliding: Bool?

    private func move(to x: CGFloat, width: CGFloat) {
        let raw = Double((x - 24) / max(1, width - 48)) * 100
        let next = min(100, max(0, raw)).rounded()
        if next != value.rounded() && Int(next) % 10 == 0 {
            PartyFX.tap()
        }
        value = next
    }

    var body: some View {
        GeometryReader { box in
            let width = box.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: [Theme.surface2, color.opacity(0.9)], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 22)
                    .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2.5))
                Text(String(Int(value.rounded())))
                    .font(Theme.rounded(17, .black))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Theme.gold))
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 3))
                    .background(Circle().fill(Theme.ink).offset(y: 3))
                    .offset(x: (width - 48) * value / 100)
            }
            .frame(height: 52)
            .contentShape(Rectangle())
            .onTapGesture { location in
                move(to: location.x, width: width)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { drag in
                        if sliding == nil {
                            sliding = abs(drag.translation.width) >= abs(drag.translation.height)
                        }
                        // A mostly up and down swipe is the page scrolling, so the marker stays put.
                        guard sliding == true else { return }
                        move(to: drag.location.x, width: width)
                    }
                    .onEnded { _ in
                        sliding = nil
                    }
            )
        }
        .frame(height: 52)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(String(Int(value.rounded())))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(100, value + 10)
            case .decrement: value = max(0, value - 10)
            @unknown default: break
            }
        }
    }
}

struct VibeScreen: View {
    let view: VibeRules.View
    let ctx: PartyContext
    @State private var me = 50.0
    @State private var guess = 50.0

    private func send(_ action: VibeRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The host's "Don't wait" for this step. The rules ignore it until there is enough to go on.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    private var kicker: String {
        view.phase == .over ? L("party.final") : L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])
    }

    var body: some View {
        PartyPage(game: .vibe, kicker: kicker) {
            questionCard
            switch view.phase {
            case .answer: answer
            case .reveal: reveal
            case .over:
                PartyFinal(scores: view.scores, game: .vibe, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(VibeRules.Action.again))
                }
            }
        }
        .partySuspense(view.phase == .reveal ? "reveal\(view.round)" : nil, game: .vibe, title: L("vibe.suspense"))
        .onChange(of: view.round) { _, _ in
            me = 50
            guess = 50
        }
    }

    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(view.scale.q)
                .font(Theme.rounded(23, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("vibe-question")
            HStack {
                Label(view.scale.low, glyph: "back")
                Spacer(minLength: 8)
                Label(view.scale.high, glyph: "forward")
                    .labelStyle(TrailingIconLabel())
                    .multilineTextAlignment(.trailing)
            }
            .font(Theme.rounded(13, .heavy))
            .opacity(0.7)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var answer: some View {
        if ctx.seat >= 0 && !view.answered {
            PartySection(L("vibe.me"))
            VibeSlider(value: $me, color: PartyGame.vibe.accent2, label: L("vibe.me"))
                .accessibilityIdentifier("vibe-me")
            scaleEnds
            PartySection(L("vibe.room"))
            VibeSlider(value: $guess, color: PartyGame.vibe.accent, label: L("vibe.room"))
                .accessibilityIdentifier("vibe-room")
            scaleEnds
            PartyNote(L("vibe.how"))
            Button(L("vibe.send")) {
                PartyFX.sound("pop")
                send(.answer(me: Int(me.rounded()), guess: Int(guess.rounded())))
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.vibe.accent))
            .accessibilityIdentifier("vibe-send")
        } else {
            PartyHeadline(L("vibe.waiting"), detail: L("vibe.waiting.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    private var scaleEnds: some View {
        HStack {
            Text(view.scale.low)
            Spacer(minLength: 8)
            Text(view.scale.high)
                .multilineTextAlignment(.trailing)
        }
        .font(Theme.rounded(12, .heavy))
        .foregroundStyle(Theme.muted)
    }

    @ViewBuilder
    private var reveal: some View {
        let average = view.average ?? 50
        PartyBanner(
            title: L("vibe.average", ["n": String(average)]),
            detail: view.closest.map { L("vibe.closest", ["name": $0]) } ?? "",
            color: PartyGame.vibe.accent,
            icon: PartyGame.vibe.icon
        )
        RoomLine(dots: view.dots, average: average, color: PartyGame.vibe.accent2)
        scaleEnds
        if let outlier = view.outlier {
            PartyPill(text: L("vibe.outlier", ["name": outlier]), color: Theme.danger)
        }
        // A tie for best guess gets the line about the whole room instead of one name.
        HostLine(text: HostSays(
            view.outlier != nil ? "vibe.outlier" : view.best.count == 1 ? "vibe.closest" : "vibe.room",
            ["name": view.outlier ?? view.closest ?? "", "n": String(average)],
            salt: view.scale.low + String(view.round)
        ))
        PartySection(L("vibe.guesses"))
        ForEach(view.dots.sorted { $0.points > $1.points }) { dot in
            PartyRow(
                title: dot.name,
                detail: L("vibe.dot", ["me": String(dot.me), "guess": String(dot.guess)]),
                value: "+" + String(dot.points),
                highlight: view.best.contains(dot.seat)
            )
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: PartyGame.vibe.accent)
        if ctx.isHost {
            Button(L(view.round >= view.rounds ? "party.seeWinner" : "party.nextRound")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.vibe.accent))
            .accessibilityIdentifier("vibe-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}

/// Everyone in the room on one line, with the average marked in gold.
private struct RoomLine: View {
    let dots: [VibeRules.Dot]
    let average: Int
    let color: Color
    @State private var spread = !PartyFX.slow

    /// How far apart two dots on the same row must be, on the 0 to 100 scale, so their names never overlap.
    private static let gap = 20
    private static let maxRows = 4
    private static let rowHeight: CGFloat = 58

    /// Each seat's row, counted up from the line, and how many rows there are.
    private var layout: (rows: [Int: Int], count: Int) {
        var lastOnRow: [Int] = []
        var rows: [Int: Int] = [:]
        for dot in dots.sorted(by: { $0.me < $1.me }) {
            let row: Int
            if let free = lastOnRow.firstIndex(where: { dot.me - $0 >= RoomLine.gap }) {
                row = free
            } else if lastOnRow.count < RoomLine.maxRows {
                row = lastOnRow.count
                lastOnRow.append(dot.me)
            } else {
                // Every row is crowded here: take the one with the most room.
                row = lastOnRow.indices.min { lastOnRow[$0] < lastOnRow[$1] } ?? 0
            }
            lastOnRow[row] = dot.me
            rows[dot.seat] = row
        }
        return (rows, max(1, lastOnRow.count))
    }

    var body: some View {
        let plan = layout
        let height = CGFloat(plan.count) * RoomLine.rowHeight + 14
        GeometryReader { box in
            let width = box.size.width - 40
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Theme.surface2)
                    .frame(height: 10)
                    .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
                    .offset(y: height - 12)
                Rectangle()
                    .fill(Theme.gold)
                    .frame(width: 4, height: height)
                    .offset(x: 18 + width * CGFloat(average) / 100)
                ForEach(dots) { dot in
                    let row = plan.rows[dot.seat] ?? 0
                    VStack(spacing: 2) {
                        Text(String(dot.name.prefix(1)).uppercased())
                            .font(Theme.rounded(15, .black))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(color))
                            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
                        Text(dot.name)
                            .font(Theme.rounded(10, .heavy))
                            .lineLimit(1)
                            .frame(width: 60)
                    }
                    .offset(
                        x: 3 + width * CGFloat(spread ? dot.me : average) / 100 - 13,
                        y: CGFloat(plan.count - 1 - row) * RoomLine.rowHeight
                    )
                }
            }
        }
        .frame(height: height)
        .padding(.vertical, 6)
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.7).delay(0.3)) {
                spread = true
            }
        }
    }
}

/// A label with its icon after the text.
private struct TrailingIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon
        }
    }
}
