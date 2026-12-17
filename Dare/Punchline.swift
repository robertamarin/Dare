import SwiftUI

// Punchline: everyone finishes the same line in secret, then votes for the funniest answer
// without knowing who wrote what. Votes are points. The last round counts double.

final class PunchRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case write, vote, results, over
    }

    struct Entry: Codable, Equatable, Identifiable {
        let id: Int
        let text: String
        var mine: Bool
        /// Filled in once the votes are in.
        var author: String?
        var votes: Int?
        var sweep: Bool
        /// The points this answer earned this round, once the votes are in.
        var gained: Int?
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        var prompt: String
        var double: Bool
        var entries: [Entry]
        var scores: [PartyScore]
        var waitingFor: [String]
        // This seat only.
        var seat: Int
        var answered: Bool
        var myAnswer: String?
        var myVote: Int?
        var canVote: Bool
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Votes and skips sent for an earlier step are ignored.
        var step: Int
        /// Seconds on the clock for this step, and which clock it is (bumped when time is added).
        var timeLimit: Int
        var clock: Int
    }

    enum Action: Codable, Equatable {
        case answer(String)
        case vote(Int, step: Int)
        case next
        case again
        case skipWaiting(step: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
    }

    static let rounds = 3
    static let writeSeconds = 75
    static let voteSeconds = 30
    /// Added when the clock runs out before there are two answers to vote between.
    static let extraSeconds = 30
    static let maxAnswer = 80
    static let pointsPerVote = 100
    static let sweepBonus = 250

    let game = PartyGame.punch
    let players: [String]
    private let prompts: [String]
    private var used: [Int] = []
    private(set) var phase = Phase.write
    private(set) var round = 0
    private var prompt = ""
    private(set) var answers: [Int: String] = [:]
    /// The order answers are shown in, as seats.
    private var order: [Int] = []
    private(set) var votes: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var away: Set<Int> = []
    /// Players a "{name}" prompt has already put on the hook, so everyone gets a turn.
    private var named: Set<Int> = []
    /// Which clock is running for this step. Bumped when time is added, so every screen restarts it.
    private(set) var clock = 0
    private var extra = false

    init?(players: [String], prompts: [String]) {
        guard players.count >= PartyGame.punch.minPlayers, prompts.count >= PunchRules.rounds else { return nil }
        self.players = players
        self.prompts = prompts
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }
    private var isDouble: Bool { round == PunchRules.rounds }

    /// Where the game is: the round and the phase.
    var step: Int {
        round * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The host may skip the stragglers: while writing only once there are two answers to vote between.
    var canSkip: Bool {
        switch phase {
        case .write: return answers.count >= 2
        case .vote: return true
        default: return false
        }
    }

    /// Someone at the table who hasn't been named in a prompt yet.
    private func nextNamed() -> Int {
        let here = seats.filter { !away.contains($0) }
        var pool = here.filter { !named.contains($0) }
        if pool.isEmpty {
            named = []
            pool = here.isEmpty ? Array(seats) : here
        }
        let pick = pool.randomElement() ?? 0
        named.insert(pick)
        return pick
    }

    private func startRound() {
        round += 1
        var choices = Array(prompts.indices).filter { !used.contains($0) }
        if choices.isEmpty {
            used = []
            choices = Array(prompts.indices)
        }
        let pick = choices.randomElement() ?? 0
        used.append(pick)
        // "{name}" in a prompt puts someone at the party on the hook.
        let line = prompts[pick]
        prompt = line.contains("{name}") ? line.replacingOccurrences(of: "{name}", with: players[nextNamed()]) : line
        answers = [:]
        order = []
        votes = [:]
        phase = .write
        clock += 1
        extra = false
    }

    /// Seconds on the clock right now.
    var timeLimit: Int {
        switch phase {
        case .write: return extra ? PunchRules.extraSeconds : PunchRules.writeSeconds
        case .vote: return PunchRules.voteSeconds
        default: return 0
        }
    }

    /// A seat can vote when there is at least one answer that is not its own.
    private func canVote(_ seat: Int) -> Bool {
        order.contains { $0 != seat }
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .write: return answers[seat] == nil
        case .vote: return votes[seat] == nil && canVote(seat)
        default: return false
        }
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        switch phase {
        case .write: return L("punch.step.write")
        case .vote: return L("punch.step.vote")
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

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .answer(raw):
            let text = raw.split(whereSeparator: \.isNewline).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard phase == .write, seats.contains(seat), !text.isEmpty else { return }
            answers[seat] = String(text.prefix(PunchRules.maxAnswer))
            moveOnIfReady()
        case let .vote(author, at):
            guard phase == .vote, at == step, seats.contains(seat), author != seat, order.contains(author), votes[seat] == nil else { return }
            votes[seat] = author
            moveOnIfReady()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            if phase == .write {
                startVote()
            } else if phase == .vote {
                score()
            }
        case let .timeUp(at, which):
            guard host, at == step, which == clock else { return }
            if phase == .write {
                if answers.count >= 2 {
                    startVote()
                } else {
                    // Not enough to vote between yet: a little more time instead of a dead end.
                    extra = true
                    clock += 1
                }
            } else if phase == .vote {
                score()
            }
        case .next:
            guard host, phase == .results else { return }
            if round >= PunchRules.rounds {
                phase = .over
            } else {
                startRound()
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            round = 0
            startRound()
        }
    }

    private func moveOnIfReady() {
        let here = seats.filter { !away.contains($0) }
        if phase == .write, here.allSatisfy({ answers[$0] != nil }) {
            startVote()
        } else if phase == .vote, here.allSatisfy({ !isWaiting(for: $0) }) {
            score()
        }
    }

    private func startVote() {
        order = answers.keys.shuffled()
        votes = [:]
        phase = .vote
        clock += 1
        moveOnIfReady()
    }

    private func score() {
        for author in order {
            scores[author] += gained(author)
        }
        phase = .results
    }

    /// What an answer earns this round: points per vote, the sweep bonus, doubled in the last round.
    private func gained(_ author: Int) -> Int {
        let multiplier = isDouble ? 2 : 1
        let votePoints = PartyTally.count(votes, for: author) * PunchRules.pointsPerVote
        let bonus = isSweep(author) ? PunchRules.sweepBonus : 0
        return (votePoints + bonus) * multiplier
    }

    /// Every other voter picked this answer, and there were at least three of them.
    private func isSweep(_ author: Int) -> Bool {
        let voters = votes.keys.filter { $0 != author }
        return voters.count >= 3 && voters.allSatisfy { votes[$0] == author }
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .results
        var entries = order.map { author in
            Entry(
                id: author,
                text: answers[author] ?? "",
                mine: author == seat,
                author: open ? players[author] : nil,
                votes: open ? PartyTally.count(votes, for: author) : nil,
                sweep: open && isSweep(author),
                gained: open ? gained(author) : nil
            )
        }
        if open {
            entries.sort { ($0.votes ?? 0) > ($1.votes ?? 0) }
        }
        return View(
            phase: phase,
            round: round,
            rounds: PunchRules.rounds,
            prompt: prompt,
            double: isDouble,
            entries: phase == .write ? [] : entries,
            scores: PartyScore.ranked(players, scores),
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            seat: seat,
            answered: answers[seat] != nil,
            myAnswer: answers[seat],
            myVote: votes[seat],
            canVote: phase == .vote && seats.contains(seat) && canVote(seat),
            canSkip: canSkip,
            step: step,
            timeLimit: timeLimit,
            clock: clock
        )
    }

    static let botLines = [
        "A suspiciously confident raccoon", "My uncle's karaoke voice", "Three ducks in a trench coat",
        "Whatever is in the back of the fridge", "A strongly worded group chat", "Free samples, all of them",
        "A haunted air fryer", "My browser history, read aloud", "Forty pigeons and a dream",
        "An emotional support cactus", "Grandma's secret second family", "A sword fight in a Costco",
        "The world's angriest mime", "One single, damp sock", "Interpretive dance about taxes",
        "A motivational speech from a goat", "Accidentally liking a photo from 2014", "A tiny, furious hat",
        "Getting knighted by a toddler", "The group project that ruined friendships", "A llama with a lawyer",
        "Way too much glitter", "Reply all, but worse", "A mysterious smell with a personality",
        "Crying at a car commercial", "The last slice, guarded by wolves",
    ]

    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .write:
            return view.answered ? nil : .answer(botLines.randomElement() ?? "Something")
        case .vote:
            guard view.canVote, view.myVote == nil else { return nil }
            return view.entries.filter { !$0.mine }.randomElement().map { .vote($0.id, step: view.step) }
        default:
            return nil
        }
    }
}

// MARK: Screen

struct PunchScreen: View {
    let view: PunchRules.View
    let ctx: PartyContext
    @State private var text = ""
    @State private var picked: Int?
    @State private var startedAt = Date()
    @FocusState private var typing: Bool
    @Environment(\.partyOnTV) private var onTV

    private func send(_ action: PunchRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    var body: some View {
        PartyPage(game: .punch, kicker: view.phase == .over ? L("party.final") : L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])) {
            promptCard
            clockBar
            switch view.phase {
            case .write: write
            case .vote: vote
            case .results: results
            case .over: PartyFinal(scores: view.scores, game: .punch, ctx: ctx) { ctx.playAgain(PartyCoder.encode(PunchRules.Action.again)) }
            }
        }
        .partySuspense(view.phase == .results ? "results\(view.round)" : nil, game: .punch)
        .onChange(of: view.phase) { _, _ in
            picked = nil
            text = ""
        }
        .onChange(of: view.clock, initial: true) { _, _ in
            startedAt = Date()
        }
        .task(id: view.clock) {
            await runClock()
        }
    }

    /// Everyone on their own phone plays against the clock. One phone passed around does not.
    private var timed: Bool {
        !ctx.pass && !onTV && (view.phase == .write || view.phase == .vote) && view.timeLimit > 0
    }

    /// When the clock runs out: send whatever is typed, then the host moves the game on.
    private func runClock() async {
        guard timed else { return }
        let step = view.step
        let clock = view.clock
        let limit = view.timeLimit
        try? await Task.sleep(for: .seconds(limit))
        guard !Task.isCancelled else { return }
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if view.phase == .write && ctx.seat >= 0 && !view.answered && !typed.isEmpty {
            typing = false
            send(.answer(typed))
        }
        // A moment for the last answers to arrive before the host calls time.
        try? await Task.sleep(for: .seconds(1.5))
        guard !Task.isCancelled, ctx.isHost else { return }
        send(.timeUp(step: step, clock: clock))
    }

    /// The clock for this step, running down.
    @ViewBuilder
    private var clockBar: some View {
        if timed {
            let started = startedAt
            let limit = Double(max(1, view.timeLimit))
            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let left = max(0, limit - timeline.date.timeIntervalSince(started))
                let share = left / limit
                HStack(spacing: 10) {
                    Glyph("timer", size: 19)
                    Text(String(Int(left.rounded(.up))))
                        .font(Theme.rounded(18, .black))
                        .monospacedDigit()
                        .frame(width: 34)
                    GeometryReader { box in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.surface2)
                            Capsule()
                                .fill(share < 0.25 ? Theme.danger : Theme.gold)
                                .frame(width: box.size.width * share)
                        }
                    }
                    .frame(height: 14)
                    .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
                }
            }
            .foregroundStyle(.white)
            .padding(.bottom, 4)
            .accessibilityIdentifier("punch-clock")
        }
    }

    @ViewBuilder
    private var promptCard: some View {
        if view.phase != .over {
            VStack(alignment: .leading, spacing: 8) {
                if view.double {
                    Text(L("punch.double"))
                        .font(Theme.rounded(12, .black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.danger, in: Capsule())
                }
                Text(view.prompt)
                    .font(Theme.rounded(24, .black))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("punch-prompt")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .sticker(Theme.paper, radius: 26, depth: 6)
            .padding(.bottom, 6)
        }
    }

    @ViewBuilder
    private var write: some View {
        if ctx.seat >= 0 && !view.answered {
            TextField("", text: $text, prompt: Text(L("punch.placeholder")).foregroundColor(Color.white.opacity(0.45)), axis: .vertical)
                .lineLimit(2...4)
                .font(Theme.rounded(20, .heavy))
                .focused($typing)
                .submitLabel(.done)
                .padding(16)
                .sticker(Theme.surface2, radius: 18, depth: 4)
                .padding(.bottom, 4)
                .accessibilityIdentifier("punch-field")
                .onChange(of: text) { _, value in
                    // Return puts the keyboard away instead of starting a new line, so Send is never hidden.
                    if value.contains(where: \.isNewline) {
                        text = String(value.filter { !$0.isNewline }.prefix(PunchRules.maxAnswer))
                        typing = false
                    } else if value.count > PunchRules.maxAnswer {
                        text = String(value.prefix(PunchRules.maxAnswer))
                    }
                }
            let ready = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            Button(L("punch.send")) {
                typing = false
                send(.answer(text))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.punch.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("punch-send")
            PartyNote(L("punch.secret"))
        } else {
            if let mine = view.myAnswer {
                PartyPill(text: L("punch.yours", ["text": mine]), color: Theme.surface2)
            }
            PartyHeadline(L("punch.writing"), detail: L("punch.writing.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    /// The host's "Don't wait" for this step. The rules ignore it until there is enough to go on.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    @ViewBuilder
    private var vote: some View {
        if view.canVote && view.myVote == nil {
            PartyHeadline(L("punch.vote.title"), detail: L("punch.vote.detail"))
            ForEach(view.entries) { entry in
                Button {
                    guard !entry.mine else { return }
                    PartyFX.play(.pick)
                    picked = entry.id
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Text(entry.text)
                            .font(Theme.rounded(18, .heavy))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if entry.mine {
                            Text(L("punch.mine"))
                                .font(Theme.rounded(11, .black))
                                .opacity(0.7)
                        }
                    }
                    .foregroundStyle(picked == entry.id ? Theme.ink : .white)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .sticker(picked == entry.id ? Theme.gold : (entry.mine ? Theme.surface : Theme.surface2), radius: 18, depth: entry.mine ? 1 : 4)
                    .opacity(entry.mine ? 0.6 : 1)
                    .padding(.bottom, 4)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("entry-\(entry.id)")
            }
            Button(L("punch.vote.send")) {
                if let picked = picked {
                    PartyFX.play(.send)
                    send(.vote(picked, step: view.step))
                }
            }
            .buttonStyle(picked == nil ? BigButtonStyle.off : BigButtonStyle.color(PartyGame.punch.accent))
            .disabled(picked == nil)
            .accessibilityIdentifier("punch-vote")
        } else {
            PartyHeadline(L("punch.voting"), detail: L("punch.voting.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    /// The host's take on the round: a clean sweep, a tie at the top, a winner, or nobody laughing.
    private var hostLine: String? {
        let top = view.entries.first
        let topVotes = top?.votes ?? 0
        let tied = view.entries.count > 1 && (view.entries[1].votes ?? 0) == topVotes
        let flop = view.entries.last { ($0.votes ?? 0) == 0 }?.author
        let moment: String
        if topVotes == 0 {
            moment = "punch.silence"
        } else if top?.sweep == true {
            moment = "punch.sweep"
        } else if tied {
            moment = "punch.tie"
        } else if flop != nil && view.entries.count >= 2 {
            moment = "punch.flop"
        } else {
            moment = "punch.win"
        }
        return HostSays(
            moment,
            ["name": top?.author ?? "", "other": tied ? (view.entries[1].author ?? "") : "", "flop": flop ?? ""],
            salt: String(view.round) + (top?.text ?? "")
        )
    }

    /// The gap between answers as they come in, last place first.
    private var revealStep: Double {
        PartyFX.slow ? 0.35 : 0
    }

    /// When an answer comes in. The list reads top down, winner first, but reveals bottom up,
    /// so the winner lands last.
    private func revealDelay(_ index: Int) -> Double {
        revealStep * Double(max(view.entries.count - 1 - index, 0))
    }

    @ViewBuilder
    private var results: some View {
        // The host has their say once the winner is in.
        HostLine(text: hostLine, delay: revealDelay(0) + 0.6)
        ForEach(Array(view.entries.enumerated()), id: \.element.id) { item in
            let entry = item.element
            let won = item.offset == 0 && (entry.votes ?? 0) > 0
            let delay = revealDelay(item.offset)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(entry.author ?? "")
                        .font(Theme.rounded(13, .black))
                        .opacity(0.75)
                    if entry.sweep {
                        Text(L("punch.sweep"))
                            .font(Theme.rounded(11, .black))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Theme.gold, in: Capsule())
                    }
                    Spacer(minLength: 0)
                    Text(entry.votes == 1 ? L("punch.vote.one") : L("punch.votes", ["n": String(entry.votes ?? 0)]))
                        .font(Theme.rounded(13, .black))
                    if let gained = entry.gained, gained > 0 {
                        Text("+" + String(gained))
                            .font(Theme.rounded(15, .black))
                    }
                }
                Text(entry.text)
                    .font(Theme.rounded(won ? 22 : 18, .heavy))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(won ? Theme.ink : .white)
            .padding(won ? 18 : 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sticker(won ? Theme.gold : Theme.surface2, radius: 18, depth: won ? 5 : 4)
            // After the sticker, so the whole plate pops and not just the words on it.
            .partyPop(delay: delay, slam: won)
            .padding(.bottom, 4)
            .onAppear {
                guard won, !onTV else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + delay + (PartyFX.slow ? 0.2 : 0)) {
                    PartyFX.play(.land)
                }
            }
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: PartyGame.punch.accent)
        if ctx.isHost {
            Button(L(view.round >= view.rounds ? "party.seeWinner" : "party.nextRound")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.punch.accent))
            .accessibilityIdentifier("punch-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}
