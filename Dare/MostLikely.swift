import SwiftUI

// Most Likely To
//
// Every round asks the room who is most likely to do something. Everyone picks a name in secret,
// all at the same time, so a room of twenty four moves as fast as a room of four: there are no
// turns and nobody waits for anybody. Then the votes are counted. The name with the most is the
// room's pick, and everyone who voted for them read the room and scores.
//
// The end has two winners: the best room reader on the scoreboard, and the name the room said
// the most all game.

final class MostlyRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case vote, reveal, over
    }

    /// One name and who voted for it, once the round is counted.
    struct Tally: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let voters: [String]
        var id: Int { seat }
        var votes: Int { voters.count }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        /// What the room is asked, as the end of "Who is most likely to".
        var prompt: String
        /// Everyone in the room. The grid never changes mid game, so a thumb never lands on a moved name.
        var choices: [PartyChoice]
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Skips and clocks sent for an earlier step are ignored.
        var step: Int
        /// Seconds on the clock for this step, and which clock it is (bumped when time is added).
        var timeLimit: Int
        var clock: Int
        // This seat only.
        var seat: Int
        /// Who this seat voted for, once locked in.
        var myPick: String?
        // The reveal.
        /// Every name that got a vote, most votes first.
        var tally: [Tally]
        /// The room's pick. More than one name when the top is a tie.
        var top: [String]
        /// Every vote went to the same name.
        var everyone: Bool
        /// What this seat scored this round.
        var gain: Int
        /// The room's pick voted for themself.
        var ownVote: Bool
        // The end.
        /// Who the room named the most over the whole game, most first. At most three.
        var named: [PartyScore]
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case pick(Int)
        case next
        case again
        case skipWaiting(step: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
    }

    /// Points for voting with the room.
    static let withRoom = 100
    /// Points each when the room's pick is a tie.
    static let splitRoom = 50
    static let voteSeconds = 30
    /// Added when the clock runs out before there are votes to count.
    static let extraSeconds = 15

    /// A quick game. A big room takes longer over each reveal, so it plays a couple fewer.
    static func rounds(players: Int) -> Int {
        players >= 9 ? 8 : 10
    }

    let game = PartyGame.mostly
    private(set) var players: [String]
    private let prompts: [String]
    private var used: [Int] = []
    private(set) var phase = Phase.vote
    private(set) var round = 0
    let rounds: Int
    private var prompt = ""
    /// Who each seat voted for this round.
    private(set) var picks: [Int: Int] = [:]
    private(set) var scores: [Int]
    /// How many votes each seat has been given over the whole game.
    private(set) var named: [Int]
    private var gains: [Int: Int] = [:]
    /// The room's pick this round.
    private(set) var top: [Int] = []
    private var away: Set<Int> = []
    private var extra = false
    /// Which clock is running for this step. Bumped when time is added, so every screen restarts it.
    private(set) var clock = 0

    init?(players: [String], prompts: [String]) {
        guard players.count >= PartyGame.mostly.minPlayers, !prompts.isEmpty else { return nil }
        self.players = players
        self.prompts = prompts
        self.rounds = MostlyRules.rounds(players: players.count)
        self.scores = Array(repeating: 0, count: players.count)
        self.named = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// Where the game is: the round and the phase.
    var step: Int {
        round * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The host may count the votes once there is more than one of them, or everyone here is in.
    var canSkip: Bool {
        guard phase == .vote else { return false }
        let here = seats.filter { !away.contains($0) }.count
        return picks.count >= min(2, max(1, here))
    }

    /// Seconds on the clock right now.
    var timeLimit: Int {
        guard phase == .vote else { return 0 }
        return extra ? MostlyRules.extraSeconds : PartyTimer.seconds(MostlyRules.voteSeconds)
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
        PartyMemory.remember(.mostly, prompts[pick])
        prompt = prompts[pick]
        picks = [:]
        gains = [:]
        top = []
        extra = false
        phase = .vote
        clock += 1
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        return phase == .vote && picks[seat] == nil
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        phase == .vote ? L("mostly.step") : ""
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        moveOnIfReady()
    }

    /// A phone that walks in mid game is dealt in on the spot: it can vote, and be voted for.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        named.append(0)
        return true
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .pick(choice):
            guard phase == .vote, seats.contains(seat), picks[seat] == nil, seats.contains(choice) else { return }
            picks[seat] = choice
            moveOnIfReady()
        case .next:
            guard host, phase == .reveal else { return }
            if round >= rounds {
                phase = .over
            } else {
                startRound()
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            named = Array(repeating: 0, count: players.count)
            round = 0
            // The questions already asked stay used, so a second game asks new ones.
            startRound()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            score()
        case let .timeUp(at, which):
            guard host, at == step, which == clock, phase == .vote else { return }
            // Enough votes to call it, or the extra time is up too: whoever is in is the room.
            if canSkip || (extra && !picks.isEmpty) {
                score()
            } else {
                // Nothing to count yet: a little more time instead of a dead end.
                extra = true
                clock += 1
            }
        }
    }

    /// The host can end the game whenever it is under way and not already on the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A vote still open is dropped; a round already counted keeps its points.
    func finishNow() {
        guard canFinish else { return }
        if phase == .vote {
            picks = [:]
        }
        phase = .over
    }

    private func moveOnIfReady() {
        guard phase == .vote, !picks.isEmpty else { return }
        let here = seats.filter { !away.contains($0) }
        if here.allSatisfy({ picks[$0] != nil }) {
            score()
        }
    }

    private func score() {
        guard phase == .vote, !picks.isEmpty else { return }
        var counts: [Int: Int] = [:]
        for choice in picks.values {
            counts[choice, default: 0] += 1
        }
        let most = counts.values.max() ?? 0
        top = counts.keys.filter { counts[$0] == most }.sorted()
        let points = top.count == 1 ? MostlyRules.withRoom : MostlyRules.splitRoom
        gains = [:]
        for seat in picks.keys.sorted() {
            guard let choice = picks[seat], top.contains(choice), scores.indices.contains(seat) else { continue }
            gains[seat] = points
            scores[seat] += points
        }
        for choice in counts.keys where named.indices.contains(choice) {
            named[choice] += counts[choice] ?? 0
        }
        phase = .reveal
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .reveal
        var tally: [Tally] = []
        if open {
            for choice in Set(picks.values).sorted() where seats.contains(choice) {
                let voters = picks.keys.sorted().filter { picks[$0] == choice && seats.contains($0) }
                tally.append(Tally(seat: choice, name: players[choice], voters: voters.map { players[$0] }))
            }
            tally.sort { $0.votes != $1.votes ? $0.votes > $1.votes : $0.seat < $1.seat }
        }
        var myPick: String? = nil
        if seats.contains(seat), let choice = picks[seat], seats.contains(choice) {
            myPick = players[choice]
        }
        var ownVote = false
        if open, top.count == 1, let only = top.first {
            ownVote = picks[only] == only
        }
        let mostNamed = PartyScore.ranked(players, named).filter { $0.score > 0 }
        return View(
            phase: phase,
            round: round,
            rounds: rounds,
            prompt: prompt,
            choices: seats.map { PartyChoice(seat: $0, name: players[$0]) },
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            timeLimit: timeLimit,
            clock: clock,
            seat: seat,
            myPick: myPick,
            tally: tally,
            top: open ? top.filter { seats.contains($0) }.map { players[$0] } : [],
            everyone: open && tally.count == 1 && picks.count >= 3,
            gain: open ? (gains[seat] ?? 0) : 0,
            ownVote: ownVote,
            named: phase == .over ? Array(mostNamed.prefix(3)) : [],
            scores: PartyScore.ranked(players, scores)
        )
    }

    /// The pretend players lean toward the first half of the room, so a walkthrough gets a clear pick.
    static func bot(_ view: View) -> Action? {
        guard view.phase == .vote, view.myPick == nil else { return nil }
        let near = view.choices.prefix(max(2, view.choices.count / 2))
        guard let pick = near.randomElement() else { return nil }
        return .pick(pick.seat)
    }
}

// MARK: Screen

struct MostlyScreen: View {
    let view: MostlyRules.View
    let ctx: PartyContext
    @State private var startedAt = PartyClock.now()
    @Environment(\.partyOnTV) private var onTV

    private var accent: Color { PartyGame.mostly.accent }

    private func send(_ action: MostlyRules.Action) {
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

    /// The shared screen: a TV, an iPad, or the passed phone between turns.
    private var onTable: Bool {
        ctx.seat < 0
    }

    /// From this many players the host's button sits above the lists, so it is never a scroll away.
    private var crowd: Bool {
        view.choices.count >= 8
    }

    /// Which clock is running. A new step, or time added, starts it again.
    private var clockKey: String {
        String(view.step) + "-" + String(view.clock)
    }

    /// Everyone on their own phone votes against the clock. One phone passed around does not.
    private var timed: Bool {
        !ctx.pass && view.phase == .vote && view.timeLimit > 0
    }

    /// Only phones act when time runs out: the big screen just shows the clock, and the
    /// UI walkthrough never runs out of time.
    private var clockSeconds: Int {
        timed && !onTV && !AppModel.isUITest ? view.timeLimit : 0
    }

    var body: some View {
        PartyPage(game: .mostly, kicker: kicker) {
            switch view.phase {
            case .vote:
                promptCard
                voting
            case .reveal:
                promptCard
                reveal
            case .over:
                namedCard
                PartyFinal(scores: view.scores, game: .mostly, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(MostlyRules.Action.again))
                }
            }
        }
        .partySuspense(
            view.phase == .reveal ? "reveal\(view.round)" : nil,
            game: .mostly,
            title: L("mostly.suspense"),
            climb: climb
        )
        .onChange(of: clockKey, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .partyClock(key: clockKey, seconds: clockSeconds) {
            timeUp()
        }
    }

    /// The clock ran out: the host counts whatever votes are in.
    private func timeUp() {
        guard ctx.isHost else { return }
        let step = view.step
        let clock = view.clock
        // A moment for the last votes to arrive before the host calls time.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            send(.timeUp(step: step, clock: clock))
        }
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("mostly.lead").uppercased())
                .font(Theme.rounded(12, .black))
                .opacity(0.6)
            Text(view.prompt + "?")
                .font(Theme.rounded(onTable ? 28 : 24, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("mostly-prompt")
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    // MARK: Voting

    @ViewBuilder
    private var voting: some View {
        if ctx.seat >= 0 && view.myPick == nil {
            PartyNote(L("mostly.pick.detail"))
            if timed {
                PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: PartyGame.mostly.accent2)
            }
            PartyPicker(choices: view.choices, accent: accent) { seat in
                send(.pick(seat))
            }
            .id(view.round)
        } else if ctx.seat >= 0 {
            PartyHeadline(L("mostly.locked"), detail: L("mostly.locked.detail", ["name": view.myPick ?? ""]))
            if timed {
                PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: PartyGame.mostly.accent2)
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            PartyHeadline(L("mostly.waiting"), detail: L("mostly.waiting.detail"))
            if timed {
                PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: PartyGame.mostly.accent2)
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    // MARK: The reveal

    @ViewBuilder
    private var reveal: some View {
        PartyBanner(
            title: bannerTitle,
            detail: L(view.top.count > 1 ? "mostly.banner.split" : "mostly.banner.detail", ["prompt": view.prompt]),
            color: accent,
            icon: PartyGame.mostly.icon
        )
        .partyPop(delay: 0.1, slam: true)
        .accessibilityIdentifier("mostly-pick")
        HostLine(text: hostText, delay: 0.5)
        if ctx.seat >= 0 {
            PartyPill(text: myLine, color: view.gain > 0 ? accent : Theme.surface2)
        }
        if crowd {
            hostNext
        }
        PartySection(L("mostly.votes"))
        ForEach(rows) { row in
            PartyRow(
                title: row.name,
                detail: row.voters.joined(separator: ", "),
                value: String(row.votes),
                highlight: view.top.contains(row.name)
            )
        }
        if !singles.isEmpty {
            PartyNote(L("mostly.singles", ["names": singleNames]))
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: accent)
        if !crowd {
            hostNext
        }
    }

    /// The host's way on, or a word on who has it.
    @ViewBuilder
    private var hostNext: some View {
        if ctx.isHost {
            Button(L(view.round >= view.rounds ? "party.seeWinner" : "party.nextRound")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("mostly-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The runners-up, fewest votes first, called out before the room's pick.
    private var climb: [String] {
        view.tally
            .filter { !view.top.contains($0.name) }
            .sorted { $0.votes < $1.votes }
            .suffix(4)
            .map { L("mostly.climb", ["name": $0.name, "n": String($0.votes)]) }
    }

    /// The names worth a row of their own. In a small count that is everyone with a vote.
    private var rows: [MostlyRules.Tally] {
        if view.tally.count <= 6 { return view.tally }
        return view.tally.filter { $0.votes >= 2 || view.top.contains($0.name) }
    }

    /// In a big count, the names with a single vote share one line.
    private var singles: [MostlyRules.Tally] {
        if view.tally.count <= 6 { return [] }
        return view.tally.filter { $0.votes < 2 && !view.top.contains($0.name) }
    }

    private var singleNames: String {
        singles
            .map { L("mostly.single", ["name": $0.name, "voter": $0.voters.first ?? ""]) }
            .joined(separator: ", ")
    }

    private var bannerTitle: String {
        if view.top.count <= 3 { return BlendRules.listed(view.top) }
        return L("mostly.tie", ["n": String(view.top.count)])
    }

    private var hostText: String? {
        let name = view.top.first ?? ""
        let salt = "mostly" + String(view.round) + name
        if view.top.count > 1 {
            return HostSays("mostly.split", ["names": bannerTitle], salt: salt)
        }
        if view.everyone {
            return HostSays("mostly.sweep", ["name": name], salt: salt)
        }
        if view.ownVote {
            return HostSays("mostly.own", ["name": name], salt: salt)
        }
        return HostSays("mostly.pick", ["name": name], salt: salt)
    }

    /// How this phone's vote did.
    private var myLine: String {
        guard let pick = view.myPick else { return L("mostly.you.none") }
        if view.gain > 0 {
            return L(view.top.count > 1 ? "mostly.you.split" : "mostly.you.room", ["n": String(view.gain)])
        }
        return L("mostly.you.alone", ["name": pick])
    }

    // MARK: The end

    /// Who the room named the most all game: the other winner, above the scoreboard.
    @ViewBuilder
    private var namedCard: some View {
        if let first = view.named.first {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("mostly.named").uppercased())
                    .font(Theme.rounded(12, .black))
                    .opacity(0.7)
                Text(first.name)
                    .font(Theme.rounded(30, .black))
                    .hardShadow(2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(L("mostly.named.detail", ["n": String(first.score)]))
                    .font(Theme.rounded(15, .heavy))
                    .opacity(0.9)
                if view.named.count > 1 {
                    Text(L("mostly.named.next", ["names": view.named.dropFirst().map(\.name).joined(separator: ", ")]))
                        .font(Theme.rounded(13, .bold))
                        .opacity(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .sticker(Theme.surface2, radius: 22, depth: 4)
            .padding(.bottom, 4)
            .accessibilityIdentifier("mostly-named")
        }
    }
}
