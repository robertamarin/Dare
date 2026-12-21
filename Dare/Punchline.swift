import SwiftUI

// Punchline (Fill in the Blank): everyone finishes the same line in secret, then votes for the
// funniest answer without knowing who wrote what. Votes are points. The last round counts double,
// and opens with its own intro on every screen.
//
// A small room votes on every answer at once. From seven players the answers meet two at a time
// instead: everyone but the two writers picks a side, the split comes up, and the next pair is on.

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
        /// Who voted for this answer, once the votes are in.
        var voters: [String]?
        /// A safety answer the game wrote for them, sent unchanged: it scores half. Shown once the votes are in.
        var safe: Bool?
        /// Someone else wrote the very same thing, so neither scores. Shown once the votes are in.
        var jinx: Bool?
    }

    /// Which matchup of the round is on screen.
    struct Matchup: Codable, Equatable {
        /// Counts from one.
        var number: Int
        var of: Int
        /// The votes are in, and the split and the writers are up.
        var showing: Bool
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
        /// Set in a round played as matchups, from the first vote to the results. While the votes are
        /// on, `entries` holds only the answers in this matchup.
        var matchup: Matchup?
    }

    enum Action: Codable, Equatable {
        case answer(String)
        case vote(Int, step: Int)
        case next
        case again
        /// Host: on without the stragglers, or on from a matchup's split to the next one.
        case skipWaiting(step: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
    }

    /// Rounds in a normal game, and the fewest lines the game needs.
    static let rounds = 3
    /// From this many players, two rounds. A round has a matchup for every two answers by then, and
    /// a third one would keep the room at it for a quarter of an hour.
    static let bigGroup = 13
    static let bigRounds = 2

    static func roundCount(players: Int, onePhone: Bool) -> Int {
        !onePhone && players >= bigGroup ? bigRounds : rounds
    }

    /// From this many players in the room, the answers meet in matchups instead of on one long ballot.
    static let matchupsFrom = 7
    /// The clock on each matchup. Two short answers are quick to read.
    static let matchSeconds = 12
    /// How long a matchup's split stays up before the next pair. The host can move on sooner.
    static let showSeconds = 6

    static let writeSeconds = 75
    static let voteSeconds = 30

    /// A crowd writes more answers, and reading them all takes longer.
    static func voteSeconds(players: Int) -> Int {
        voteSeconds + 3 * max(0, players - 8)
    }
    /// Added when the clock runs out before there are two answers to vote between.
    static let extraSeconds = 30
    /// The final round's intro plays on every screen before the writing starts. Its clock allows for it.
    static let introSeconds = 4
    static let maxAnswer = 80
    static let pointsPerVote = 100
    static let sweepBonus = 250

    let game = PartyGame.punch
    private(set) var players: [String]
    /// One phone passed around: nobody plays against a clock.
    let onePhone: Bool
    private let prompts: [String]
    private var used: [Int] = []
    private(set) var phase = Phase.write
    private(set) var round = 0
    private(set) var rounds: Int
    private var prompt = ""
    private(set) var answers: [Int: String] = [:]
    /// The order answers are shown in, as seats.
    private var order: [Int] = []
    /// Who voted for whom. In a round of matchups, only the votes in the matchup on screen.
    private(set) var votes: [Int: Int] = [:]
    /// The answers that meet each other, as seats. Empty when everything is on one ballot.
    private(set) var matches: [[Int]] = []
    /// The matchup on screen.
    private(set) var match = 0
    /// The matchup's votes are closed and its split is up.
    private(set) var showing = false
    /// The votes from every matchup already closed, in order.
    private var closed: [[Int: Int]] = []
    private(set) var scores: [Int]
    private var away: Set<Int> = []
    /// Players a "{name}" prompt has already put on the hook, so everyone gets a turn.
    private var named: Set<Int> = []
    /// Which clock is running for this step. Bumped when time is added, so every screen restarts it.
    private(set) var clock = 0
    private var extra = false

    init?(players: [String], prompts: [String], onePhone: Bool = false) {
        guard players.count >= PartyGame.punch.minPlayers, prompts.count >= PunchRules.rounds else { return nil }
        self.players = players
        self.onePhone = onePhone
        self.prompts = prompts
        self.rounds = PunchRules.roundCount(players: players.count, onePhone: onePhone)
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }
    private var isDouble: Bool { round == rounds }

    /// Where the game is: the round, the phase, and the matchup with its votes open or closed.
    var step: Int {
        let place = phase == .vote ? match * 2 + (showing ? 1 : 0) : 0
        return round * 1000 + (Phase.allCases.firstIndex(of: phase) ?? 0) * 100 + place
    }

    /// The host may skip the stragglers: while writing only once there are two answers to vote between.
    /// On a matchup's split there is nobody to skip, and the host's button brings on the next pair.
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
        PartyMemory.remember(.punch, prompts[pick])
        // "{name}" in a prompt puts someone at the party on the hook.
        let line = prompts[pick]
        prompt = line.contains("{name}") ? line.replacingOccurrences(of: "{name}", with: players[nextNamed()]) : line
        answers = [:]
        clearVotes()
        phase = .write
        clock += 1
        extra = false
    }

    /// Takes every answer off the ballot, and every vote with it.
    private func clearVotes() {
        order = []
        votes = [:]
        matches = []
        match = 0
        showing = false
        closed = []
    }

    /// Seconds on the clock right now. None when one phone is passed around.
    var timeLimit: Int {
        guard !onePhone else { return 0 }
        switch phase {
        case .write:
            if extra { return PunchRules.extraSeconds }
            return PartyTimer.seconds(PunchRules.writeSeconds) + (isDouble && PartyTimer.pace > 0 ? PunchRules.introSeconds : 0)
        case .vote:
            // With no timer picked, the split waits for the host like everything else.
            if showing { return PartyTimer.pace > 0 ? PunchRules.showSeconds : 0 }
            if !matches.isEmpty { return PartyTimer.seconds(PunchRules.matchSeconds) }
            return PartyTimer.seconds(PunchRules.voteSeconds(players: players.count))
        default: return 0
        }
    }

    /// The answers up for votes right now: the matchup on screen, or all of them.
    private var ballot: [Int] {
        matches.indices.contains(match) ? matches[match] : order
    }

    /// A seat can vote when there is at least one answer that is not its own. The writers in a
    /// matchup sit it out: the only vote left to them would be one for the other side.
    private func canVote(_ seat: Int) -> Bool {
        if matches.isEmpty { return order.contains { $0 != seat } }
        return !showing && !ballot.contains(seat)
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
        case .write: return L(isDouble ? "punch.step.final" : "punch.step.write")
        case .vote: return L("punch.step.vote")
        default: return ""
        }
    }

    /// A phone that walks in mid game takes the next seat and plays from here on.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        // A room that fills up as it plays drops a round it no longer has time for. Never the one it
        // is in, and that one never turns into the final round halfway through.
        if round < rounds {
            rounds = min(rounds, max(round + 1, PunchRules.roundCount(players: players.count, onePhone: onePhone)))
        }
        return true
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
            guard phase == .vote, at == step, seats.contains(seat), canVote(seat),
                  author != seat, ballot.contains(author), votes[seat] == nil else { return }
            votes[seat] = author
            moveOnIfReady()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            if phase == .write {
                startVote()
            } else if phase == .vote {
                moveVoteOn()
            }
        case let .timeUp(at, which):
            guard host, !onePhone, at == step, which == clock else { return }
            if phase == .write {
                if answers.count >= 2 {
                    startVote()
                } else if !extra {
                    // Not enough to vote between yet: a little more time instead of a dead end.
                    extra = true
                    clock += 1
                } else {
                    // Still not two answers after the extra time: show what there is and move on.
                    clearVotes()
                    order = answers.keys.sorted()
                    score()
                }
            } else if phase == .vote {
                moveVoteOn()
            }
        case .next:
            guard host, phase == .results else { return }
            if round >= rounds {
                phase = .over
            } else {
                startRound()
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            rounds = PunchRules.roundCount(players: players.count, onePhone: onePhone)
            round = 0
            startRound()
        }
    }

    /// The host can end the game at any point before the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A round still being written or voted on is dropped, so nobody gets half
    /// a round's points. A round already on its results has been scored and counts.
    func finishNow() {
        guard canFinish else { return }
        if phase != .results {
            answers = [:]
            clearVotes()
        }
        phase = .over
        // Stops every clock still running, so a late time up is ignored.
        clock += 1
        extra = false
    }

    private func moveOnIfReady() {
        let here = seats.filter { !away.contains($0) }
        if phase == .write, here.allSatisfy({ answers[$0] != nil }) {
            startVote()
        } else if phase == .vote, !showing, here.allSatisfy({ !isWaiting(for: $0) }) {
            moveVoteOn()
        }
    }

    private func startVote() {
        clearVotes()
        order = answers.keys.shuffled()
        let here = seats.filter { !away.contains($0) }.count
        if !onePhone && here >= PunchRules.matchupsFrom {
            matches = dealMatches()
        }
        phase = .vote
        clock += 1
        moveOnIfReady()
    }

    /// Pairs the answers off at random. Two people who wrote the very same thing are kept apart when
    /// they can be, since a choice between twins is no choice.
    private func dealMatches() -> [[Int]] {
        var deal = PunchRules.paired(order)
        for _ in 0..<12 where deal.contains(where: hasTwins) {
            deal = PunchRules.paired(order.shuffled())
        }
        return deal
    }

    private func hasTwins(_ group: [Int]) -> Bool {
        Set(group.map { PunchRules.normalized(answers[$0] ?? "") }).count < group.count
    }

    /// Two at a time. An odd one out makes the last matchup a three way one, so every answer
    /// written gets its moment and its shot at votes.
    static func paired(_ seats: [Int]) -> [[Int]] {
        guard seats.count >= 2, let last = seats.last else { return [] }
        var groups = stride(from: 0, to: seats.count - 1, by: 2).map { [seats[$0], seats[$0 + 1]] }
        if seats.count % 2 == 1 {
            groups[groups.count - 1].append(last)
        }
        return groups
    }

    /// The votes are done. One ballot goes straight to the results. A matchup shows its split first,
    /// then the next pair is up, and the results come after the last one.
    private func moveVoteOn() {
        if matches.isEmpty {
            score()
        } else if !showing {
            closed.append(votes)
            showing = true
            clock += 1
        } else if match + 1 < matches.count {
            match += 1
            votes = [:]
            showing = false
            clock += 1
            moveOnIfReady()
        } else {
            showing = false
            score()
        }
    }

    /// The votes cast on the ballot this answer was on.
    private func cast(on author: Int) -> [Int: Int] {
        guard let index = matches.firstIndex(where: { $0.contains(author) }) else { return votes }
        return closed.indices.contains(index) ? closed[index] : [:]
    }

    private func score() {
        for author in order {
            scores[author] += gained(author)
        }
        phase = .results
        // Stops every clock still running for the vote.
        clock += 1
    }

    /// What an answer earns this round: points per vote, the sweep bonus, doubled in the last round.
    /// A safety answer earns half. A jinx earns nothing.
    private func gained(_ author: Int) -> Int {
        guard !isJinx(author) else { return 0 }
        let multiplier = isDouble ? 2 : 1
        let votePoints = PartyTally.count(cast(on: author), for: author) * PunchRules.pointsPerVote
        let bonus = isSweep(author) ? PunchRules.sweepBonus : 0
        let total = (votePoints + bonus) * multiplier
        return isSafe(author) ? total / 2 : total
    }

    /// An answer boiled down to its letters and numbers, so "A haunted air fryer!" matches "a haunted AIR fryer".
    static func normalized(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// The answer is one of the safety lines, word for word. Edit it even a little and it's yours.
    private func isSafe(_ author: Int) -> Bool {
        guard let text = answers[author] else { return false }
        let key = PunchRules.normalized(text)
        return !key.isEmpty && PunchRules.botLines.contains { PunchRules.normalized($0) == key }
    }

    /// Someone else wrote the very same thing. A jinx: neither answer scores.
    private func isJinx(_ author: Int) -> Bool {
        guard let text = answers[author] else { return false }
        let key = PunchRules.normalized(text)
        guard !key.isEmpty else { return false }
        return order.contains { other in
            other != author && PunchRules.normalized(answers[other] ?? "") == key
        }
    }

    /// Every other voter picked this answer, and there were at least three of them. In a matchup
    /// that means every vote cast in it.
    private func isSweep(_ author: Int) -> Bool {
        let votes = cast(on: author)
        let voters = votes.keys.filter { $0 != author }
        return voters.count >= 3 && voters.allSatisfy { votes[$0] == author }
    }

    /// The names of everyone who voted for an answer, in seat order.
    private func voters(for author: Int) -> [String] {
        let votes = cast(on: author)
        return votes.keys.sorted().filter { votes[$0] == author && players.indices.contains($0) }.map { players[$0] }
    }

    private var matchup: Matchup? {
        guard !matches.isEmpty, phase == .vote || phase == .results else { return nil }
        return Matchup(number: match + 1, of: matches.count, showing: showing)
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .results || (phase == .vote && showing)
        var entries = (phase == .vote ? ballot : order).map { author in
            Entry(
                id: author,
                text: answers[author] ?? "",
                mine: author == seat,
                author: open ? players[author] : nil,
                votes: open ? PartyTally.count(cast(on: author), for: author) : nil,
                sweep: open && isSweep(author),
                gained: open ? gained(author) : nil,
                voters: open ? voters(for: author) : nil,
                safe: open ? isSafe(author) : nil,
                jinx: open ? isJinx(author) : nil
            )
        }
        if phase == .results {
            // Most votes first. A tie keeps the order the answers were shown in, the same on every screen.
            entries = entries.enumerated()
                .sorted { first, second in
                    let left = first.element.votes ?? 0
                    let right = second.element.votes ?? 0
                    return left != right ? left > right : first.offset < second.offset
                }
                .map { $0.element }
        }
        return View(
            phase: phase,
            round: round,
            rounds: rounds,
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
            clock: clock,
            matchup: matchup
        )
    }

    /// What pretend players write, and the safety answers for anyone out of ideas.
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
    @State private var startedAt = PartyClock.now()
    /// The round whose final round intro has already played on this screen.
    @State private var introPlayed = 0
    @FocusState private var typing: Bool
    @Environment(\.partyOnTV) private var onTV

    private func send(_ action: PunchRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The screen the whole room watches: a TV, or the phone lying on the table when it's passed around.
    private var big: Bool {
        ctx.seat == PartySeat.table
    }

    private var kicker: String {
        view.phase == .over ? L("party.final") : L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])
    }

    var body: some View {
        PartyPage(game: .punch, kicker: kicker) {
            if showsIntro {
                finalIntro
            } else {
                promptCard
                if clockShown {
                    PartyClockBar(limit: view.timeLimit, startedAt: startedAt)
                }
                switch view.phase {
                case .write: write
                case .vote:
                    if let matchup = view.matchup {
                        // A fresh screen for every pair, so each one lands with its own entrance.
                        PunchMatchup(view: view, ctx: ctx, matchup: matchup, big: big, quiet: onTV, skip: skip)
                            .id(matchup.number)
                    } else {
                        vote
                    }
                case .results: PunchReveal(view: view, ctx: ctx, big: big, quiet: onTV)
                case .over: PartyFinal(scores: view.scores, game: .punch, ctx: ctx) { ctx.playAgain(PartyCoder.encode(PunchRules.Action.again)) }
                }
            }
        }
        .partySuspense(view.phase == .results ? "results\(view.round)" : nil, game: .punch)
        .onChange(of: view.phase) { _, _ in
            picked = nil
            text = ""
        }
        .onChange(of: view.clock, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .partyTask(id: "punch-\(view.clock)") {
            await runClock()
        }
    }

    // MARK: Clock

    /// A game on everyone's own phone plays against the clock, and every screen shows it, the TV too.
    /// One phone passed around has no clock.
    private var clockShown: Bool {
        clockRuns && !showingSplit
    }

    private var clockRuns: Bool {
        !ctx.pass && (view.phase == .write || view.phase == .vote) && view.timeLimit > 0
    }

    /// A matchup's split is up. It moves on by itself, with no countdown to watch.
    private var showingSplit: Bool {
        view.phase == .vote && view.matchup?.showing == true
    }

    /// Only the phones act when time runs out. Never the TV, and never in the UI walkthrough.
    private var clockFires: Bool {
        clockRuns && !onTV && !AppModel.isUITest
    }

    /// When the clock runs out: send whatever is typed or picked, then the host moves the game on.
    private func runClock() async {
        guard clockFires else { return }
        let step = view.step
        let clock = view.clock
        let limit = view.timeLimit
        let phase = view.phase
        let end = PartyClock.shared.end("punch-\(clock)", seconds: Double(limit))
        guard await PartyClock.shared.wait(until: end) else { return }
        if phase == .write && ctx.seat >= 0 && !view.answered {
            let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !typed.isEmpty {
                typing = false
                send(.answer(typed))
            }
        } else if phase == .vote && view.canVote && view.myVote == nil, let picked = picked {
            send(.vote(picked, step: step))
        }
        // A moment for the last answers to arrive before the host calls time. Nothing is on its way
        // while a split is up.
        let grace = showingSplit ? 0 : 1.5
        guard await PartyClock.shared.wait(until: end.addingTimeInterval(grace)), ctx.isHost else { return }
        send(.timeUp(step: step, clock: clock))
    }

    // MARK: Final round

    /// The final round opens with its own moment. A phone being passed around skips it:
    /// the curtain already says it's the final round, and the table shows the intro.
    private var showsIntro: Bool {
        view.double && view.phase == .write && introPlayed != view.round && !(ctx.pass && ctx.seat >= 0)
    }

    /// The host's warm up for the final round: a dig at the leader, or a word to everyone.
    private var finalLine: String? {
        let scores = view.scores
        if scores.count > 1, scores[0].score > 0, scores[1].score < scores[0].score {
            return HostSays("punch.final.leader", ["name": scores[0].name], salt: scores[0].name + view.prompt)
        }
        return HostSays("punch.final", salt: view.prompt)
    }

    private var finalIntro: some View {
        VStack(spacing: 14) {
            StickerIcon(name: "Icon-flame", size: big ? 150 : 120)
                .partyPop(slam: true)
            Text(L("punch.final.title"))
                .font(Theme.rounded(big ? 54 : 44, .black))
                .hardShadow(4)
                .multilineTextAlignment(.center)
                .partyPop(delay: PartyFX.slow ? 0.2 : 0, slam: true)
            Text(L("punch.final.detail"))
                .font(Theme.rounded(big ? 24 : 19, .heavy))
                .foregroundStyle(Theme.gold)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .partyPop(delay: PartyFX.slow ? 0.5 : 0)
            HostLine(text: finalLine, delay: 0.9)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
        .accessibilityIdentifier("punch-final-intro")
        .task(id: view.round) {
            let round = view.round
            if !onTV {
                PartyFX.play(.reveal)
            }
            try? await Task.sleep(for: .seconds(PartyFX.slow ? Double(PunchRules.introSeconds) : 0.2))
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                introPlayed = round
            }
        }
    }

    // MARK: Prompt

    @ViewBuilder
    private var promptCard: some View {
        if view.phase != .over {
            VStack(alignment: .leading, spacing: 8) {
                if view.double {
                    Text(L("punch.double"))
                        .font(Theme.rounded(big ? 15 : 12, .black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.danger, in: Capsule())
                }
                Text(view.prompt)
                    .font(Theme.rounded(big ? 36 : 24, .black))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("punch-prompt")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(big ? 24 : 20)
            .sticker(Theme.paper, radius: 26, depth: 6)
            .padding(.bottom, 6)
        }
    }

    /// What to do right now, in one short line.
    private func nowLine(_ text: String) -> some View {
        Text(text)
            .font(Theme.rounded(17, .heavy))
            .foregroundStyle(Theme.gold)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Write

    @ViewBuilder
    private var write: some View {
        if ctx.seat >= 0 && !view.answered {
            nowLine(L("punch.write.now"))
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
            safetyButton
            let ready = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            Button(L("punch.send")) {
                typing = false
                send(.answer(text))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.punch.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("punch-send")
            PartyNote(L("punch.secret"))
        } else if big {
            PartyHeadline(L("punch.table.write"), detail: L("punch.table.write.detail"))
            HostLine(text: HostSays("punch.write", salt: view.prompt), delay: 0.5)
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            if let mine = view.myAnswer {
                PartyPill(text: L("punch.yours", ["text": mine]), color: Theme.surface2)
            }
            PartyHeadline(L("punch.writing"), detail: L("punch.writing.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    /// Out of ideas: drops a ready-made funny line into the box. It's still theirs to edit or send.
    private var safetyButton: some View {
        HStack {
            Spacer(minLength: 0)
            Button {
                PartyFX.play(.pick)
                let current = text
                let options = PunchRules.botLines.filter { $0 != current }
                text = options.randomElement() ?? current
            } label: {
                Label(L(text.isEmpty ? "punch.safety" : "punch.safety.again"), glyph: "dice", size: 15)
                    .font(Theme.rounded(14, .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .stickerCapsule(Theme.surface2, depth: 2, line: 2)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("punch-safety")
        }
        .padding(.bottom, 2)
    }

    /// The host's "Don't wait" for this step. The rules ignore it until there is enough to go on.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    // MARK: Vote

    /// What one vote is worth this round.
    private var pointsPerVote: Int {
        PunchRules.pointsPerVote * (view.double ? 2 : 1)
    }

    @ViewBuilder
    private var vote: some View {
        if view.canVote && view.myVote == nil {
            PartyHeadline(L("punch.vote.title"), detail: L("punch.vote.points", ["n": String(pointsPerVote)]))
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
        } else if big {
            // The room reads the answers off the big screen while the phones vote.
            PartyHeadline(L("punch.table.vote"), detail: L("punch.vote.points", ["n": String(pointsPerVote)]))
            ForEach(Array(view.entries.enumerated()), id: \.element.id) { item in
                tableAnswer(number: item.offset + 1, text: item.element.text)
                    .partyPop(delay: PartyFX.slow ? Double(item.offset) * 0.18 : 0)
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            if let mine = view.myVote, let entry = view.entries.first(where: { $0.id == mine }) {
                PartyPill(text: L("punch.voted", ["text": entry.text]), color: Theme.surface2)
            }
            PartyHeadline(L("punch.voting"), detail: L("punch.voting.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    /// One answer on the big screen during the vote, numbered so the room can talk about it.
    private func tableAnswer(number: Int, text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(String(number))
                .font(Theme.rounded(20, .black))
                .foregroundStyle(Theme.ink)
                .frame(width: 38, height: 38)
                .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(Theme.gold), depth: 2, line: 2.5))
            Text(text)
                .font(Theme.rounded(26, .heavy))
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(Theme.surface2, radius: 20, depth: 4)
        .padding(.bottom, 4)
    }
}

// MARK: Matchup

/// One matchup in a big room: two answers up big, one tap to vote, then the split and who wrote them.
/// The writers see it too, and can only watch.
private struct PunchMatchup: View {
    let view: PunchRules.View
    let ctx: PartyContext
    let matchup: PunchRules.Matchup
    let big: Bool
    /// The TV stays quiet: sounds come from the phones.
    let quiet: Bool
    /// Host: on without the stragglers, or on to the next matchup.
    let skip: () -> Void
    @State private var picked: Int?

    private var open: Bool {
        view.canVote && view.myVote == nil
    }

    private var wroteOne: Bool {
        view.entries.contains { $0.mine }
    }

    private var pointsPerVote: Int {
        PunchRules.pointsPerVote * (view.double ? 2 : 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PartySection(L("punch.match.of", ["n": String(matchup.number), "of": String(matchup.of)]))
            if matchup.showing {
                split
            } else {
                voting
            }
        }
    }

    // MARK: Voting

    @ViewBuilder
    private var voting: some View {
        if big {
            PartyHeadline(L("punch.table.vote"), detail: L("punch.match.points", ["n": String(pointsPerVote)]))
        } else if wroteOne {
            PartyHeadline(L("punch.match.yours"), detail: L("punch.match.yours.detail"))
        } else if open {
            PartyHeadline(L("punch.vote.title"), detail: L("punch.match.tap", ["n": String(pointsPerVote)]))
        } else {
            PartyHeadline(L("punch.voting"), detail: L("punch.voting.detail"))
        }
        ForEach(Array(view.entries.enumerated()), id: \.element.id) { item in
            if item.offset > 0 {
                versus
            }
            Button {
                guard open else { return }
                picked = item.element.id
                PartyFX.play(.send)
                ctx.send(PartyCoder.encode(PunchRules.Action.vote(item.element.id, step: view.step)))
            } label: {
                answer(item.element)
            }
            .buttonStyle(.plain)
            // Not `disabled`, which would fade the answers for everyone who is only watching.
            .allowsHitTesting(open)
            .accessibilityIdentifier("entry-\(item.element.id)")
            .partyPop(delay: PartyFX.slow ? Double(item.offset) * 0.2 : 0)
        }
        if !open {
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    private var versus: some View {
        Text(L("punch.match.vs"))
            .font(Theme.rounded(big ? 24 : 18, .black))
            .foregroundStyle(Theme.gold)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    private func answer(_ entry: PunchRules.Entry) -> some View {
        let chosen = (view.myVote ?? picked) == entry.id
        return VStack(alignment: .leading, spacing: 6) {
            if entry.mine {
                Text(L("punch.mine"))
                    .font(Theme.rounded(12, .black))
                    .opacity(0.7)
            }
            Text(entry.text)
                .font(Theme.rounded(big ? 34 : 24, .black))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(chosen ? Theme.ink : .white)
        .padding(big ? 26 : 20)
        .frame(maxWidth: .infinity, minHeight: big ? 130 : 96, alignment: .leading)
        .sticker(chosen ? Theme.gold : Theme.surface2, radius: 22, depth: 5)
        .padding(.bottom, 4)
    }

    // MARK: Split

    private var topVotes: Int {
        view.entries.compactMap { $0.votes }.max() ?? 0
    }

    private var leaders: [PunchRules.Entry] {
        topVotes > 0 ? view.entries.filter { $0.votes == topVotes } : []
    }

    /// The votes as a score, highest first: "7 to 2".
    private var tally: String {
        let counts = view.entries.map { $0.votes ?? 0 }.sorted(by: >)
        return counts.map { String($0) }.joined(separator: " " + L("punch.match.to") + " ")
    }

    private var verdict: String {
        guard let top = leaders.first else { return L("punch.match.none") }
        if leaders.count > 1 { return L("punch.match.tie", ["split": tally]) }
        return L(top.sweep ? "punch.match.sweep" : "punch.match.won", ["name": top.author ?? "", "split": tally])
    }

    private var isLast: Bool {
        matchup.number >= matchup.of
    }

    @ViewBuilder
    private var split: some View {
        PartyHeadline(verdict, detail: view.entries.contains { $0.jinx == true } ? L("punch.match.jinx") : "")
            .accessibilityIdentifier("punch-split")
        // The answers stay where they were, so nobody has to find theirs again.
        ForEach(view.entries) { entry in
            PunchAnswerCard(
                entry: entry,
                won: topVotes > 0 && entry.votes == topVotes,
                double: view.double,
                big: big,
                delay: 0,
                landGap: PartyFX.slow ? 0.4 : 0,
                quiet: quiet
            )
        }
        if ctx.isHost {
            Button(L(isLast ? "punch.match.results" : "punch.match.next")) {
                skip()
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.punch.accent))
            .accessibilityIdentifier("punch-match-next")
        } else if view.timeLimit == 0 {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}

// MARK: Results

/// A round's results, played as a show. The answers land from last place up, each one's votes and
/// author a beat after its words, the winners last. Then the Host has his say and the scores come in.
private struct PunchReveal: View {
    let view: PunchRules.View
    let ctx: PartyContext
    let big: Bool
    /// The TV stays quiet: sounds come from the phones.
    let quiet: Bool
    /// Everything has landed: the scores and the host's button show.
    @State private var finished = !PartyFX.slow

    private func send(_ action: PunchRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    private var topVotes: Int {
        view.entries.first?.votes ?? 0
    }

    /// How many answers share the top spot. None when nobody got a vote.
    private var winners: Int {
        topVotes > 0 ? view.entries.filter { ($0.votes ?? 0) == topVotes }.count : 0
    }

    /// The answers to list. After a round of matchups the room has already seen them all, so only
    /// the best few come back.
    private var shown: [PunchRules.Entry] {
        view.matchup == nil ? view.entries : Array(view.entries.prefix(max(3, winners)))
    }

    /// The gap between answers coming in. A big group goes a little quicker.
    private var gap: Double {
        guard PartyFX.slow else { return 0 }
        return max(0.4, min(1.1, 5.0 / Double(max(shown.count - 1, 1))))
    }

    /// How long after an answer's words its votes and author land.
    private var landGap: Double {
        PartyFX.slow ? 0.55 : 0
    }

    /// When an answer comes in. The list reads top down, winners first, but fills in bottom up:
    /// last place first, then the winners together after a held breath.
    private func delay(_ index: Int) -> Double {
        let count = shown.count
        if index < winners {
            return gap * Double(count - winners) + (PartyFX.slow ? 0.5 : 0)
        }
        return gap * Double(max(count - 1 - index, 0))
    }

    /// When the last answer's votes have landed.
    private var landed: Double {
        delay(0) + landGap + (PartyFX.slow ? 0.4 : 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if view.entries.count < 2 {
                PartyHeadline(L("punch.empty.title"), detail: L("punch.empty.detail"))
            }
            if view.matchup != nil {
                PartySection(L("punch.match.best"))
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { item in
                PunchAnswerCard(
                    entry: item.element,
                    won: item.offset < winners,
                    double: view.double,
                    big: big,
                    delay: delay(item.offset),
                    landGap: landGap,
                    quiet: quiet
                )
            }
            HostLine(text: hostLine, delay: landed)
            if finished {
                // In a big room the host's button comes before the long scoreboard.
                if view.scores.count >= 8 {
                    nextButton
                }
                PartySection(L("party.scores"))
                PartyScores(scores: view.scores, color: PartyGame.punch.accent)
                if view.scores.count < 8 {
                    nextButton
                }
            }
        }
        .task {
            guard !finished else { return }
            try? await Task.sleep(for: .seconds(landed + 1.0))
            withAnimation(.easeOut(duration: 0.3)) {
                finished = true
            }
        }
    }

    /// The host's take on the round: a clean sweep, a tie at the top, a winner, or nobody laughing.
    private var hostLine: String? {
        let entries = view.entries
        if entries.count < 2 {
            return HostSays("punch.empty", salt: view.prompt)
        }
        let top = entries.first
        let tied = winners > 1
        let flop = entries.last { ($0.votes ?? 0) == 0 }?.author
        let jinxed = entries.filter { $0.jinx == true }.compactMap { $0.author }
        if topVotes > 0 && top?.safe == true && top?.jinx != true {
            // The winning line was one the game wrote for them.
            return HostSays("punch.safe", ["name": top?.author ?? ""], salt: String(view.round) + (top?.text ?? ""))
        }
        if jinxed.count >= 2 && top?.sweep != true {
            return HostSays("punch.jinx", ["name": jinxed[0], "other": jinxed[1]], salt: String(view.round) + jinxed.joined())
        }
        let moment: String
        if topVotes == 0 {
            moment = "punch.silence"
        } else if top?.sweep == true && !tied {
            // Two matchups can both be swept in one round, and then it's a tie.
            moment = "punch.sweep"
        } else if tied {
            moment = "punch.tie"
        } else if flop != nil {
            moment = "punch.flop"
        } else {
            moment = "punch.win"
        }
        return HostSays(
            moment,
            ["name": top?.author ?? "", "other": tied ? (entries[1].author ?? "") : "", "flop": flop ?? ""],
            salt: String(view.round) + (top?.text ?? "")
        )
    }

    private var nextKey: String {
        if view.round >= view.rounds { return "party.seeWinner" }
        return view.round + 1 == view.rounds ? "punch.toFinal" : "party.nextRound"
    }

    @ViewBuilder
    private var nextButton: some View {
        if ctx.isHost {
            Button(L(nextKey)) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.punch.accent))
            .accessibilityIdentifier("punch-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}

/// One answer in the results, or in a matchup's split: its words first, then its votes, its author and who voted for it.
private struct PunchAnswerCard: View {
    let entry: PunchRules.Entry
    let won: Bool
    let double: Bool
    let big: Bool
    let delay: Double
    let landGap: Double
    let quiet: Bool

    private var votesText: String {
        entry.votes == 1 ? L("punch.vote.one") : L("punch.votes", ["n": String(entry.votes ?? 0)])
    }

    private var wordsSize: CGFloat {
        if won { return big ? 30 : 23 }
        return big ? 24 : 18
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.text)
                .font(Theme.rounded(wordsSize, .heavy))
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(L("punch.by", ["name": entry.author ?? ""]))
                        .font(Theme.rounded(big ? 18 : 14, .black))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if entry.sweep {
                        badge(L("punch.sweep"))
                    }
                    if entry.jinx == true {
                        badge(L("punch.jinx.badge"))
                    } else if entry.safe == true {
                        badge(L("punch.safe.badge"))
                    }
                    Spacer(minLength: 0)
                    Text(votesText)
                        .font(Theme.rounded(big ? 17 : 13, .black))
                        .opacity(0.85)
                    if let gained = entry.gained, gained > 0 {
                        Text("+" + String(gained))
                            .font(Theme.rounded(big ? 24 : 18, .black))
                            .monospacedDigit()
                        if double {
                            badge(L("punch.x2"))
                        }
                    }
                }
                if let voters = entry.voters, !voters.isEmpty {
                    Text(L("punch.votedBy", ["names": PartyNames.list(voters)]))
                        .font(Theme.rounded(big ? 15 : 12, .bold))
                        .opacity(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .partyPop(delay: delay + landGap)
        }
        .foregroundStyle(won ? Theme.ink : .white)
        .padding(won ? 18 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(won ? Theme.gold : Theme.surface2, radius: 18, depth: won ? 5 : 4)
        // After the sticker, so the whole plate pops and not just the words on it.
        .partyPop(delay: delay, slam: won)
        .padding(.bottom, 4)
        .onAppear {
            // A tick as each answer's votes land, and the big sound for the winner.
            guard !quiet, won || PartyFX.slow else { return }
            let moment: PartyFX.Moment = won ? .land : .tick
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + landGap) {
                PartyFX.play(moment)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(won ? "punch-winner" : "punch-answer")
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(Theme.rounded(big ? 13 : 11, .black))
            .foregroundStyle(won ? Theme.gold : Theme.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(won ? Theme.ink : Theme.gold, in: Capsule())
    }
}
