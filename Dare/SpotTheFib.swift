import SwiftUI

// Two Truths and a Lie (Spot the Fib in the code): everyone secretly writes three things about
// themselves, two true and one made up. Then each person's three come up in turn, and the room
// votes on which one is the lie. Finding it scores. Every fooled voter scores for the writer,
// and fooling the whole room earns a Poker Face bonus. The last set of the game counts double.
// The reveal drops each voter's name on the statement they picked, turns the truths over one
// at a time, and stamps the lie last.
// On one passed phone, everyone picks the lie in every set in a single turn instead.

final class FibRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case write, vote, voteAll, reveal, over
    }

    /// One writer's three, on a passed phone where everyone votes on them all at once.
    struct Shown: Codable, Equatable, Identifiable {
        /// Where this writer sits in the reveal order.
        let id: Int
        let writer: String
        let statements: [String]
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var number: Int
        var total: Int
        var writer: String
        var statements: [String]
        /// This set counts double: the last one of the game.
        var double: Bool
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Votes and skips sent for an earlier step are ignored.
        var step: Int
        /// Seconds on the clock for this step, and which clock it is (bumped when time is added).
        var timeLimit: Int
        var clock: Int
        // This seat only.
        var seat: Int
        var wrote: Bool
        var isMine: Bool
        var myVote: Int?
        var ideas: [String]
        /// One phone: everyone else's three, to vote on in one go.
        var sets: [Shown]
        var lockedIn: Bool
        // The reveal.
        var lie: Int?
        var counts: [Int]
        /// Who picked each statement, in the order they're shown.
        var voters: [[String]]
        var finders: [String]
        var pokerFace: Bool
        /// How many voters the writer fooled, and what the writer scored for it.
        var fooled: Int
        var writerPoints: Int
        /// What each person who found the lie scored this turn.
        var findPoints: Int
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case write([String], lie: Int)
        case vote(Int, step: Int)
        /// One phone: a pick for every writer, in reveal order. The voter's own three are ignored.
        case voteAll([Int], step: Int)
        case next
        case again
        case skipWaiting(step: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
    }

    static let maxStatement = 90
    /// Finding the lie.
    static let findPoints = 100
    /// For the writer, for each voter fooled.
    static let foolPoints = 100
    /// For the writer, on top, when every voter was fooled.
    static let pokerFaceBonus = 200
    /// Time to write three things and mark the lie.
    static let writeSeconds = 120
    /// Time to pick the lie in one set.
    static let voteSeconds = 25
    /// Added when the clock runs out before two people have written.
    static let extraSeconds = 30

    let game = PartyGame.fib
    let players: [String]
    /// One phone passed around: everyone votes on every set in one turn.
    let onePhone: Bool
    private let ideas: [String]
    private(set) var phase = Phase.write
    private var statements: [Int: [String]] = [:]
    private var lies: [Int: Int] = [:]
    /// The order each writer's three are shown in.
    private var shuffles: [Int: [Int]] = [:]
    private(set) var order: [Int] = []
    private(set) var current = 0
    private(set) var votes: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var seatIdeas: [Int: [String]] = [:]
    private var away: Set<Int> = []
    /// One phone: each voter's picks, one per writer in reveal order.
    private var allVotes: [Int: [Int]] = [:]
    /// Which clock is running for this step. Bumped when time is added, so every screen restarts it.
    private(set) var clock = 0
    private var extra = false

    init?(players: [String], ideas: [String], onePhone: Bool = false) {
        guard players.count >= PartyGame.fib.minPlayers, ideas.count >= 3 else { return nil }
        self.players = players
        self.ideas = ideas
        self.onePhone = onePhone
        self.scores = Array(repeating: 0, count: players.count)
        start()
    }

    private var seats: Range<Int> { 0..<players.count }
    private var writer: Int? { order.indices.contains(current) ? order[current] : nil }

    /// Where the game is: the writer on screen and the phase.
    var step: Int {
        current * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The host may skip the stragglers: while writing only once two people have written.
    var canSkip: Bool {
        switch phase {
        case .write: return statements.count >= 2
        case .vote, .voteAll: return true
        default: return false
        }
    }

    /// Seconds on the clock right now. One phone passed around is never timed.
    var timeLimit: Int {
        guard !onePhone else { return 0 }
        switch phase {
        case .write: return extra ? FibRules.extraSeconds : PartyTimer.seconds(FibRules.writeSeconds)
        case .vote: return PartyTimer.seconds(FibRules.voteSeconds)
        default: return 0
        }
    }

    /// The set on screen is the last of the game.
    private var lastSet: Bool {
        order.count >= 2 && current == order.count - 1
    }

    /// The last set counts double, from its vote through its reveal.
    private var isDouble: Bool {
        lastSet && (phase == .vote || phase == .reveal)
    }

    private func start() {
        phase = .write
        statements = [:]
        lies = [:]
        shuffles = [:]
        order = []
        current = 0
        votes = [:]
        allVotes = [:]
        seatIdeas = [:]
        clock += 1
        extra = false
        for seat in seats {
            seatIdeas[seat] = Array(ideas.shuffled().prefix(3))
        }
        PartyMemory.remember(.fib, seatIdeas.values.flatMap { $0 })
    }

    /// Where the lie sits in the order the current writer's three are shown.
    var lieShown: Int? {
        guard let writer = writer, let lie = lies[writer], let shuffle = shuffles[writer] else { return nil }
        return shuffle.firstIndex(of: lie)
    }

    private func canVote(_ seat: Int) -> Bool {
        seats.contains(seat) && seat != writer
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .write: return statements[seat] == nil
        case .vote: return canVote(seat) && votes[seat] == nil
        case .voteAll: return allVotes[seat] == nil && order.contains { $0 != seat }
        default: return false
        }
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        switch phase {
        case .write: return L("fib.step.write")
        case .vote, .voteAll: return L("fib.step.vote")
        default: return ""
        }
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        moveOnIfReady()
    }

    static func clean(_ raw: String) -> String {
        let text = raw.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(text.prefix(maxStatement))
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .write(raw, lie):
            let lines = raw.map(FibRules.clean)
            guard phase == .write, seats.contains(seat), statements[seat] == nil,
                  lines.count == 3, lines.allSatisfy({ !$0.isEmpty }), (0..<3).contains(lie) else { return }
            statements[seat] = lines
            lies[seat] = lie
            shuffles[seat] = [0, 1, 2].shuffled()
            moveOnIfReady()
        case let .vote(index, at):
            guard phase == .vote, at == step, canVote(seat), votes[seat] == nil, (0..<3).contains(index) else { return }
            votes[seat] = index
            moveOnIfReady()
        case let .voteAll(picks, at):
            guard phase == .voteAll, at == step, isWaiting(for: seat), picks.count == order.count else { return }
            for (index, pick) in picks.enumerated() where order[index] != seat {
                guard (0..<3).contains(pick) else { return }
            }
            allVotes[seat] = picks
            moveOnIfReady()
        case .next:
            guard host, phase == .reveal else { return }
            if current + 1 < order.count {
                current += 1
                if onePhone {
                    // Everyone already voted: the table walks through the reveals.
                    loadVotes()
                    reveal()
                } else {
                    votes = [:]
                    phase = .vote
                    clock += 1
                    moveOnIfReady()
                }
            } else {
                phase = .over
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            start()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            switch phase {
            case .write: startVoting()
            case .vote: reveal()
            case .voteAll: startReveals()
            default: break
            }
        case let .timeUp(at, which):
            guard host, at == step, which == clock else { return }
            switch phase {
            case .write:
                if statements.count >= 2 {
                    startVoting()
                } else {
                    // Not enough sets to play yet: a little more time instead of a dead end.
                    extra = true
                    clock += 1
                }
            case .vote:
                reveal()
            default:
                break
            }
        }
    }

    /// The host can end the game whenever it's under way and not already on the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. Sets still being written or voted on are dropped with no points;
    /// sets already revealed keep theirs. Then straight to the final scores.
    func finishNow() {
        guard canFinish else { return }
        if phase != .reveal {
            votes = [:]
            allVotes = [:]
        }
        extra = false
        // Any clock still running belongs to a step that is gone.
        clock += 1
        phase = .over
    }

    private func moveOnIfReady() {
        let here = seats.filter { !away.contains($0) }
        if phase == .write, here.allSatisfy({ statements[$0] != nil }) {
            startVoting()
        } else if phase == .vote, here.allSatisfy({ !isWaiting(for: $0) }) {
            reveal()
        } else if phase == .voteAll, here.allSatisfy({ !isWaiting(for: $0) }) {
            startReveals()
        }
    }

    private func startVoting() {
        order = statements.keys.shuffled()
        current = 0
        votes = [:]
        allVotes = [:]
        clock += 1
        extra = false
        guard order.count >= 2 else {
            // Not enough people wrote three things to play.
            phase = .over
            return
        }
        phase = onePhone ? .voteAll : .vote
        moveOnIfReady()
    }

    /// One phone: everyone is in, so start revealing from the first writer.
    private func startReveals() {
        current = 0
        loadVotes()
        reveal()
    }

    /// One phone: the votes for the writer on screen, out of everyone's picks.
    private func loadVotes() {
        votes = [:]
        guard let writer = writer else { return }
        for (voter, picks) in allVotes where voter != writer && picks.indices.contains(current) {
            votes[voter] = picks[current]
        }
    }

    private func reveal() {
        guard let writer = writer, let lie = lieShown else { return }
        let multiplier = lastSet ? 2 : 1
        var fooled = 0
        for (voter, pick) in votes {
            if pick == lie {
                scores[voter] += FibRules.findPoints * multiplier
            } else {
                fooled += 1
            }
        }
        scores[writer] += fooled * FibRules.foolPoints * multiplier
        if votes.count >= 2 && fooled == votes.count {
            scores[writer] += FibRules.pokerFaceBonus * multiplier
        }
        phase = .reveal
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .reveal
        let shownLines: [String]
        if let writer = writer, phase == .vote || phase == .reveal,
           let lines = statements[writer], let shuffle = shuffles[writer] {
            shownLines = shuffle.map { lines[$0] }
        } else {
            shownLines = []
        }
        var sets: [Shown] = []
        if phase == .voteAll && seats.contains(seat) {
            for index in order.indices where order[index] != seat {
                let who = order[index]
                guard let lines = statements[who], let shuffle = shuffles[who] else { continue }
                sets.append(Shown(id: index, writer: players[who], statements: shuffle.map { lines[$0] }))
            }
        }
        let multiplier = lastSet ? 2 : 1
        let lie = open ? lieShown : nil
        let counts = open ? (0..<3).map { index in votes.values.filter { $0 == index }.count } : []
        let voters: [[String]] = open ? (0..<3).map { index in
            votes.filter { $0.value == index }.keys.sorted().map { players[$0] }
        } : []
        let finders = open ? votes.filter { $0.value == lie }.keys.sorted().map { players[$0] } : []
        let pokerFace = open && votes.count >= 2 && finders.isEmpty
        let fooled = open ? votes.count - finders.count : 0
        return View(
            phase: phase,
            number: current + 1,
            total: order.count,
            writer: writer.map { players[$0] } ?? "",
            statements: shownLines,
            double: isDouble,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            timeLimit: timeLimit,
            clock: clock,
            seat: seat,
            wrote: statements[seat] != nil,
            isMine: writer == seat && seats.contains(seat) && phase != .voteAll,
            myVote: votes[seat],
            ideas: seatIdeas[seat] ?? [],
            sets: sets,
            lockedIn: allVotes[seat] != nil,
            lie: lie,
            counts: counts,
            voters: voters,
            finders: finders,
            pokerFace: pokerFace,
            fooled: fooled,
            writerPoints: (fooled * FibRules.foolPoints + (pokerFace ? FibRules.pokerFaceBonus : 0)) * multiplier,
            findPoints: FibRules.findPoints * multiplier,
            scores: PartyScore.ranked(players, scores)
        )
    }

    static let botFacts = [
        "I have been on TV once", "I can't whistle", "I have broken my arm twice", "I met a famous chef",
        "I've never seen the ocean", "I can solve a puzzle cube", "I was a spelling bee champion",
        "I'm scared of butterflies", "I once got lost at an airport for six hours", "I have a twin",
    ]

    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .write:
            guard !view.wrote, view.seat >= 0 else { return nil }
            return .write(Array(botFacts.shuffled().prefix(3)), lie: Int.random(in: 0..<3))
        case .vote:
            guard !view.isMine, view.myVote == nil, view.seat >= 0 else { return nil }
            return .vote(Int.random(in: 0..<3), step: view.step)
        case .voteAll:
            guard !view.lockedIn, !view.sets.isEmpty, view.seat >= 0 else { return nil }
            var picks = Array(repeating: -1, count: view.total)
            for shown in view.sets where picks.indices.contains(shown.id) {
                picks[shown.id] = Int.random(in: 0..<3)
            }
            return .voteAll(picks, step: view.step)
        default:
            return nil
        }
    }
}

// MARK: Screen

struct FibScreen: View {
    let view: FibRules.View
    let ctx: PartyContext
    @State private var lines = ["", "", ""]
    @State private var lie: Int?
    @State private var picked: Int?
    /// One phone: the pick for each writer, by their place in the reveal order.
    @State private var picks: [Int: Int] = [:]
    @State private var startedAt = PartyClock.now()
    /// Which of the three boxes has the keyboard. Return moves on to the next one.
    @FocusState private var focus: Int?
    @Environment(\.partyOnTV) private var onTV

    private func send(_ action: FibRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The host's "Don't wait" for this step. The rules ignore it until there is enough to go on.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    private var kicker: String {
        switch view.phase {
        case .write: return L("fib.kicker.write")
        case .voteAll: return L("fib.kicker.all")
        case .vote, .reveal: return L("fib.kicker.vote", ["n": String(view.number), "of": String(view.total)])
        case .over: return L("party.final")
        }
    }

    /// The shared screen: a TV, an iPad, or the passed phone between turns.
    private var onTable: Bool {
        ctx.seat < 0
    }

    /// Which clock is running. A new step, or time added, starts it again.
    private var clockKey: String {
        String(view.step) + "-" + String(view.clock)
    }

    /// Everyone on their own phone plays against the clock. One phone passed around does not.
    private var timed: Bool {
        !ctx.pass && (view.phase == .write || view.phase == .vote) && view.timeLimit > 0
    }

    /// Only phones act when time runs out: the big screen just shows the clock, and the
    /// UI walkthrough never runs out of time.
    private var clockSeconds: Int {
        timed && !onTV && !AppModel.isUITest ? view.timeLimit : 0
    }

    /// Bad news under the drumroll: votes came in and none of them found the lie.
    private var nobodyFound: Bool {
        view.phase == .reveal && !noVotes && view.finders.isEmpty
    }

    var body: some View {
        PartyPage(game: .fib, kicker: kicker) {
            switch view.phase {
            case .write: write
            case .vote: vote
            case .voteAll: voteAll
            case .reveal: reveal
            case .over:
                PartyFinal(scores: view.scores, game: .fib, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(FibRules.Action.again))
                }
            }
        }
        .partySuspense(view.phase == .reveal ? "reveal\(view.number)" : nil, game: .fib, title: L("fib.suspense"), bad: nobodyFound)
        .onChange(of: view.number) { _, _ in
            picked = nil
        }
        .onChange(of: view.phase) { _, now in
            picks = [:]
            if now == .write {
                lines = ["", "", ""]
                lie = nil
            }
        }
        .onChange(of: clockKey, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .partyClock(key: clockKey, seconds: clockSeconds) {
            timeUp()
        }
    }

    /// The clock ran out: send whatever is ready, then the host moves the game on.
    private func timeUp() {
        let step = view.step
        let clock = view.clock
        if ctx.seat >= 0 {
            switch view.phase {
            case .write:
                // Three things and a marked lie go in. Anything less can't be played.
                let full = lines.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                if !view.wrote, full, let marked = lie {
                    focus = nil
                    PartyFX.play(.send)
                    send(.write(lines, lie: marked))
                }
            case .vote:
                if !view.isMine, view.myVote == nil, let choice = picked {
                    PartyFX.play(.send)
                    send(.vote(choice, step: step))
                }
            default:
                break
            }
        }
        guard ctx.isHost else { return }
        // A moment for the last answers to arrive before the host calls time.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            send(.timeUp(step: step, clock: clock))
        }
    }

    /// The clock for this step, running down. The big screen shows it too.
    @ViewBuilder
    private var clockBar: some View {
        if timed {
            PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: PartyGame.fib.accent2)
        }
    }

    // MARK: Writing

    @ViewBuilder
    private var write: some View {
        if ctx.seat >= 0 && !view.wrote {
            PartyHeadline(L("fib.write.title"), detail: L("fib.write.detail"))
            clockBar
            if !view.ideas.isEmpty {
                PartySection(L("fib.ideas"))
                FlowLayout(spacing: 6) {
                    ForEach(view.ideas, id: \.self) { idea in
                        Text(idea)
                            .font(Theme.rounded(12.5, .heavy))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .stickerCapsule(Theme.paper, depth: 2, line: 2)
                    }
                }
            }
            ForEach(0..<3, id: \.self) { index in
                statementField(index)
            }
            let ready = lines.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } && lie != nil
            Button(lie == nil ? L("fib.pickLie") : L("fib.send")) {
                focus = nil
                PartyFX.play(.send)
                send(.write(lines, lie: lie ?? 0))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.fib.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("fib-send")
        } else {
            if ctx.seat >= 0 {
                PartyPill(text: L("fib.sent"), color: Theme.surface2)
            }
            PartyHeadline(L("fib.writing"), detail: L("fib.writing.detail"))
            clockBar
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    private func statementField(_ index: Int) -> some View {
        let isLie = lie == index
        return VStack(alignment: .leading, spacing: 6) {
            TextField("", text: $lines[index], prompt: Text(L("fib.placeholder", ["n": String(index + 1)])).foregroundColor(Color.white.opacity(0.45)), axis: .vertical)
                .lineLimit(1...2)
                .font(Theme.rounded(20, .heavy))
                .focused($focus, equals: index)
                .submitLabel(index < 2 ? .next : .done)
                .padding(16)
                .sticker(Theme.surface2, radius: 18, depth: 4)
                .padding(.bottom, 4)
                .accessibilityIdentifier("fib-field-\(index)")
                .onChange(of: lines[index]) { _, value in
                    // Return jumps to the next box, or puts the keyboard away after the last one.
                    if value.contains(where: \.isNewline) {
                        lines[index] = String(value.filter { !$0.isNewline }.prefix(FibRules.maxStatement))
                        focus = index < 2 ? index + 1 : nil
                    } else if value.count > FibRules.maxStatement {
                        lines[index] = String(value.prefix(FibRules.maxStatement))
                    }
                }
            Button {
                PartyFX.tap()
                lie = index
            } label: {
                Label(L(isLie ? "fib.isLie" : "fib.markLie"), glyph: "masks")
                    .font(Theme.rounded(13, .black))
                    .foregroundStyle(isLie ? .white : Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .stickerCapsule(isLie ? Theme.danger : Theme.paper, depth: 2, line: 2)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("fib-lie-\(index)")
        }
        .padding(.bottom, 4)
    }

    // MARK: Voting

    private var canPick: Bool {
        ctx.seat >= 0 && !view.isMine && view.myVote == nil && view.phase == .vote
    }

    /// One line on what to do now: vote, keep a straight face, or watch.
    private var voteDetail: String {
        if view.isMine { return L("fib.vote.yours") }
        if onTable { return L("fib.vote.table") }
        return L("fib.vote.detail")
    }

    @ViewBuilder
    private var vote: some View {
        if view.double {
            FibRoundBanner(text: L("fib.double.banner"))
            HostLine(text: HostSays("fib.double", ["name": view.writer], salt: view.writer), delay: 0.5)
        }
        PartyHeadline(L("fib.vote.title", ["name": view.writer]), detail: voteDetail)
        clockBar
        ForEach(view.statements.indices, id: \.self) { index in
            statementCard(index)
                .partyPop(delay: PartyFX.slow ? Double(index) * 0.15 : 0)
        }
        if canPick {
            Button(picked == nil ? L("fib.vote.pick") : L("fib.vote.send")) {
                if let picked = picked {
                    PartyFX.play(.send)
                    send(.vote(picked, step: view.step))
                }
            }
            .buttonStyle(picked == nil ? BigButtonStyle.off : BigButtonStyle.color(PartyGame.fib.accent))
            .disabled(picked == nil)
            .accessibilityIdentifier("fib-vote")
        } else {
            if let mine = view.myVote {
                PartyPill(text: L("fib.vote.locked", ["n": String(mine + 1)]), color: Theme.surface2)
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    private func statementCard(_ index: Int) -> some View {
        let chosen = picked == index || view.myVote == index
        let pickable = canPick
        return Button {
            guard pickable else { return }
            PartyFX.play(.pick)
            picked = index
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(String(index + 1))
                    .font(Theme.rounded(onTable ? 20 : 16, .black))
                    .frame(width: onTable ? 36 : 30, height: onTable ? 36 : 30)
                    .background(Circle().fill(Theme.ink.opacity(0.12)))
                Text(view.statements[index])
                    .font(Theme.rounded(onTable ? 24 : 18, .heavy))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.ink)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sticker(chosen ? Theme.gold : Theme.paper, radius: 18, depth: chosen ? 2 : 4)
            .offset(y: chosen ? 2 : 0)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("fib-statement-\(index)")
    }

    // MARK: One phone: every set in one turn

    @ViewBuilder
    private var voteAll: some View {
        if ctx.seat >= 0 && !view.lockedIn && !view.sets.isEmpty {
            PartyHeadline(L("fib.all.title"), detail: L("fib.all.detail"))
            ForEach(view.sets) { shown in
                PartySection(L("fib.all.set", ["name": shown.writer]))
                ForEach(shown.statements.indices, id: \.self) { index in
                    pickCard(shown, index)
                }
            }
            let ready = view.sets.allSatisfy { picks[$0.id] != nil }
            Button(ready ? L("fib.all.send") : L("fib.all.pick")) {
                PartyFX.play(.send)
                let all = (0..<view.total).map { picks[$0] ?? -1 }
                send(.voteAll(all, step: view.step))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.fib.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("fib-vote-all")
        } else {
            PartyHeadline(L("fib.all.voting"), detail: L("fib.all.voting.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    private func pickCard(_ shown: FibRules.Shown, _ index: Int) -> some View {
        let chosen = picks[shown.id] == index
        return Button {
            PartyFX.tap()
            picks[shown.id] = index
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(String(index + 1))
                    .font(Theme.rounded(16, .black))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.ink.opacity(0.12)))
                Text(shown.statements[index])
                    .font(Theme.rounded(17, .heavy))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.ink)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sticker(chosen ? Theme.gold : Theme.paper, radius: 18, depth: chosen ? 2 : 4)
            .offset(y: chosen ? 2 : 0)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("fib-all-\(shown.id)-\(index)")
    }

    // MARK: Reveal

    private var noVotes: Bool {
        view.counts.reduce(0, +) == 0
    }

    /// The gap between voter chips landing, and when the first one lands.
    private var chipGap: Double {
        PartyFX.slow ? 0.3 : 0
    }

    private var chipsAt: Double {
        PartyFX.slow ? 0.4 : 0
    }

    /// When the truths start turning over, once every voter chip is down.
    private var truthsAt: Double {
        guard PartyFX.slow else { return 0 }
        let chips = view.voters.reduce(0) { $0 + $1.count }
        return chipsAt + Double(chips) * chipGap + 0.4
    }

    /// When the lie is stamped: last, after both truths.
    private var lieAt: Double {
        PartyFX.slow ? truthsAt + 1.3 : 0
    }

    /// Who picked a statement.
    private func voters(_ index: Int) -> [String] {
        view.voters.indices.contains(index) ? view.voters[index] : []
    }

    /// How many voter chips land before this statement's.
    private func firstChip(_ index: Int) -> Int {
        (0..<index).reduce(0) { $0 + voters($1).count }
    }

    /// When a statement turns over: the truths one at a time in order, the lie last.
    private func flipAt(_ index: Int) -> Double {
        guard PartyFX.slow else { return 0 }
        if index == view.lie {
            return lieAt
        }
        let truthsBefore = (0..<index).filter { $0 != view.lie }.count
        return truthsAt + Double(truthsBefore) * 0.5
    }

    /// The host's take: nobody found the lie, everybody did, or the room split. Quiet when nobody voted.
    private var hostLine: String? {
        let votes = view.counts.reduce(0, +)
        guard votes > 0 else { return nil }
        let moment = view.finders.isEmpty ? "fib.nobody" : view.finders.count >= votes ? "fib.everyone" : "fib.some"
        return HostSays(moment, ["name": view.writer, "finder": view.finders.first ?? ""], salt: view.writer + String(view.number))
    }

    private var bannerTitle: String {
        if view.pokerFace {
            return L("fib.pokerFace", ["name": view.writer])
        }
        return noVotes ? L("fib.noVotes") : L("fib.found", ["n": String(view.finders.count)])
    }

    private var bannerDetail: String {
        if noVotes {
            return L("fib.noVotes.detail", ["name": view.writer])
        }
        return view.finders.isEmpty ? L("fib.nobody") : view.finders.joined(separator: ", ")
    }

    private func withDouble(_ text: String) -> String {
        view.double ? text + ", x2" : text
    }

    /// Why the writer scored what they did.
    private var writerDetail: String {
        let text: String
        if view.pokerFace {
            text = L("fib.points.poker", ["each": String(FibRules.foolPoints), "bonus": String(FibRules.pokerFaceBonus)])
        } else if view.fooled == 0 {
            text = L("fib.points.none")
        } else {
            text = L("fib.points.fooled", ["n": String(view.fooled), "each": String(FibRules.foolPoints)])
        }
        return withDouble(text)
    }

    /// This phone's own result, in one line.
    private var myResult: String? {
        guard ctx.seat >= 0, !noVotes else { return nil }
        if view.isMine {
            return view.writerPoints > 0
                ? L("fib.mine.fooled", ["n": String(view.fooled), "p": String(view.writerPoints)])
                : L("fib.mine.caught")
        }
        guard let pick = view.myVote else { return nil }
        return pick == view.lie ? L("fib.mine.found", ["p": String(view.findPoints)]) : L("fib.mine.missed")
    }

    @ViewBuilder
    private var reveal: some View {
        if ctx.pass && view.double {
            // One phone has no vote step for the last set, so the double is announced here.
            FibRoundBanner(text: L("fib.double.banner"))
        }
        PartyHeadline(L("fib.vote.title", ["name": view.writer]))
        ForEach(view.statements.indices, id: \.self) { index in
            Button(action: {}) {
                FibRevealCard(
                    number: index + 1,
                    text: view.statements[index],
                    voters: voters(index),
                    isLie: view.lie == index,
                    picked: view.myVote == index,
                    big: onTable,
                    chipsAt: chipsAt + Double(firstChip(index)) * chipGap,
                    chipGap: chipGap,
                    flipAt: flipAt(index),
                    sting: nobodyFound
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("fib-statement-\(index)")
        }
        PartyBanner(
            title: bannerTitle,
            detail: bannerDetail,
            color: view.pokerFace ? Theme.danger : PartyGame.fib.accent,
            icon: PartyGame.fib.icon
        )
        .partyPop(delay: lieAt + 0.3)
        if let line = myResult {
            PartyPill(text: line, color: (view.isMine ? view.writerPoints > 0 : view.myVote == view.lie) ? PartyGame.fib.accent : Theme.surface2)
                .partyPop(delay: lieAt + 0.45)
        }
        HostLine(text: hostLine, delay: lieAt + 0.8)
        if !noVotes {
            VStack(alignment: .leading, spacing: 12) {
                PartySection(L("fib.points"))
                PartyRow(
                    title: view.writer,
                    detail: writerDetail,
                    value: view.writerPoints > 0 ? "+" + String(view.writerPoints) : "",
                    highlight: view.pokerFace
                )
                ForEach(view.finders, id: \.self) { name in
                    PartyRow(title: name, detail: withDouble(L("fib.points.found")), value: "+" + String(view.findPoints), highlight: true)
                }
            }
            .partyPop(delay: lieAt + 0.5)
        }
        Group {
            PartySection(L("party.scores"))
            PartyScores(scores: view.scores, color: PartyGame.fib.accent)
        }
        if ctx.isHost {
            Button(L(view.number >= view.total ? "party.seeWinner" : "fib.next")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.fib.accent))
            .accessibilityIdentifier("fib-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}

/// The last set announces itself: a red plate slammed in once, with the multiplier.
private struct FibRoundBanner: View {
    let text: String
    @Environment(\.partyOnTV) private var onTV

    var body: some View {
        HStack(spacing: 10) {
            StickerIcon(name: "IconSmall-flame", size: 30)
            Text(text)
                .font(Theme.rounded(17, .black))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text("x2")
                .font(Theme.rounded(26, .black))
                .foregroundStyle(Theme.gold)
                .hardShadow(2)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .sticker(Theme.danger, radius: 18, depth: 4)
        .padding(.bottom, 4)
        .partyPop(delay: 0.2, slam: true)
        .accessibilityElement(children: .combine)
        .onAppear {
            guard !onTV else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + (PartyFX.slow ? 0.35 : 0)) {
                PartyFX.play(.land)
            }
        }
    }
}

/// Falls into place from above the first time it shows. Reduce Motion gets a plain fade.
private struct FibDrop: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = !PartyFX.slow

    func body(content: Content) -> some View {
        content
            .offset(y: landed || reduceMotion ? 0 : -40)
            .scaleEffect(landed || reduceMotion ? 1 : 1.3)
            .opacity(landed ? 1 : 0)
            .onAppear {
                let animation: Animation = reduceMotion ? .easeOut(duration: 0.25) : .spring(response: 0.4, dampingFraction: 0.6)
                withAnimation(animation.delay(delay)) {
                    landed = true
                }
            }
    }
}

/// The rubber stamp that lands on the lie.
private struct FibStamp: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.rounded(22, .black))
            .tracking(2)
            .foregroundStyle(Theme.danger)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.paper))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.danger, lineWidth: 3.5))
            .rotationEffect(.degrees(-12))
            .shadow(color: Theme.ink.opacity(0.6), radius: 0, x: 0, y: 3)
            .accessibilityHidden(true)
    }
}

/// One statement in the reveal. Voters' names land on it, then it turns over: green for a truth,
/// red with a stamp for the lie.
private struct FibRevealCard: View {
    let number: Int
    let text: String
    let voters: [String]
    let isLie: Bool
    /// This phone picked it.
    let picked: Bool
    /// Bigger type on the shared screen.
    let big: Bool
    /// When this card's first voter chip lands, and the gap to each next one.
    let chipsAt: Double
    let chipGap: Double
    /// When this card turns over.
    let flipAt: Double
    /// Nobody found the lie: its stamp gets the sting instead of the thud.
    let sting: Bool
    @State private var flipped = !PartyFX.slow
    @Environment(\.partyOnTV) private var onTV

    private var votesText: String {
        voters.count == 1 ? L("fib.vote.one") : L("fib.votes", ["n": String(voters.count)])
    }

    var body: some View {
        let fill: Color = flipped ? (isLie ? Theme.danger : Theme.success) : Theme.paper
        HStack(alignment: .top, spacing: 12) {
            Text(String(number))
                .font(Theme.rounded(big ? 20 : 16, .black))
                .frame(width: big ? 36 : 30, height: big ? 36 : 30)
                .background(Circle().fill(Theme.ink.opacity(0.12)))
            VStack(alignment: .leading, spacing: 8) {
                Text(text)
                    .font(Theme.rounded(big ? 24 : 18, .heavy))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !voters.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(Array(voters.enumerated()), id: \.offset) { item in
                            Text(item.element)
                                .font(Theme.rounded(12.5, .black))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .stickerCapsule(Theme.gold, depth: 2, line: 2)
                                .modifier(FibDrop(delay: chipsAt + Double(item.offset) * chipGap))
                        }
                    }
                }
                HStack(spacing: 8) {
                    if flipped {
                        Text(L(isLie ? "fib.thelie" : "fib.true"))
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                    Text(votesText)
                    if picked {
                        Text(L("fib.yourPick"))
                    }
                }
                .font(Theme.rounded(12.5, .black))
                .opacity(0.85)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(flipped ? Color.white : Theme.ink)
        .padding(14)
        .padding(.trailing, isLie ? 30 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(fill, radius: 18, depth: 4)
        .overlay(alignment: .topTrailing) {
            if isLie {
                FibStamp(text: L("fib.stamp"))
                    .partyPop(delay: flipAt, slam: true)
                    .offset(x: 8, y: -12)
            }
        }
        .scaleEffect(flipped && isLie ? 1.03 : 1)
        .padding(.bottom, 4)
        .onAppear {
            guard PartyFX.slow else { return }
            if !onTV {
                for index in voters.indices {
                    DispatchQueue.main.asyncAfter(deadline: .now() + chipsAt + Double(index) * chipGap + 0.2) {
                        PartyFX.play(.tick)
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + flipAt) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                    flipped = true
                }
                guard !onTV else { return }
                if !isLie {
                    PartyFX.sound("flip")
                } else if sting {
                    PartyFX.play(.twist)
                } else {
                    PartyFX.play(.strike)
                }
            }
        }
    }
}
