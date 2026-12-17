import SwiftUI

// Fishbowl: everyone drops three words or names into the bowl, then Team Goldfish and Team
// Jellyfish race through the same bowl three times. Round 1, describe it. Round 2, one word
// only. Round 3, act it out without a sound. A clue giver gets 45 seconds a turn: every word
// their team guesses is a point, and a skipped word goes back in the bowl.

final class FishbowlRules: PartyRules {
    enum Team: Int, Codable, CaseIterable {
        case goldfish = 0, jellyfish = 1
        var other: Team { self == .goldfish ? .jellyfish : .goldfish }
    }

    enum Phase: String, Codable {
        case teams, fill, ready, turn, over
    }

    struct Member: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let team: Team
        var id: Int { seat }
    }

    /// How the last turn went.
    struct Recap: Codable, Equatable {
        let team: Team
        let giver: String
        let words: [String]
        /// The bowl ran dry during this turn, which ended the round.
        let emptied: Bool
        let round: Int
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        var members: [Member]
        /// Points so far: [Goldfish, Jellyfish].
        var scores: [Int]
        /// Points in each round: [[Goldfish, Jellyfish], ...].
        var roundScores: [[Int]]
        var turnTeam: Team
        var giver: String
        /// No turn has been played yet this round.
        var fresh: Bool
        /// Words still in the bowl this round.
        var left: Int
        var total: Int
        var turnNumber: Int
        var timeLimit: Int
        var gotThisTurn: Int
        var recap: Recap?
        var winner: Team?
        /// The clue giver whose team guessed the most words, at the end.
        var star: String?
        var starCount: Int
        var filledCount: Int
        var waitingFor: [String]
        /// Games won: [Goldfish, Jellyfish].
        var games: [Int]
        // This seat only.
        var seat: Int
        var myTeam: Team?
        var filled: Bool
        var myWords: [String]
        /// Suggestions from the built-in list, for "Fill it for me".
        var ideas: [String]
        var isGiver: Bool
        /// The word on the clue giver's screen. Nobody else gets it.
        var word: String?
        /// Counts every word drawn, so a late or doubled tap never scores the wrong word.
        var draw: Int
    }

    enum Action: Codable, Equatable {
        case shuffle
        case start
        case fill([String])
        case go
        case got(Int)
        case skip(Int)
        case timeUp(Int)
        case again
        case skipWaiting
    }

    static let rounds = 3
    static let wordsEach = 3
    static let turnSeconds = 45
    static let maxWord = 32
    static let ideasEach = 9

    let game = PartyGame.fishbowl
    let players: [String]
    /// Seconds in a turn.
    let turnSeconds: Int
    private let library: [String]
    private(set) var teams: [Team]
    /// Each team's clue givers, in the order they take turns.
    private(set) var lineup: [[Int]] = [[], []]
    /// For each team, where its next clue giver sits in its lineup.
    private var nextGiver = [0, 0]
    private(set) var phase = Phase.teams
    private(set) var round = 1
    private(set) var turnTeam = Team.goldfish
    private(set) var giver = 0
    private var entries: [Int: [String]] = [:]
    /// Every slip in the bowl. Rounds use the same bowl.
    private(set) var bowl: [String] = []
    /// Slips still in the bowl this round, as places in `bowl`.
    private(set) var remaining: [Int] = []
    /// The slip in the clue giver's hand.
    private(set) var current: Int?
    private(set) var draw = 0
    private(set) var turnNumber = 0
    private var turnStarted = Date()
    private var turnWords: [Int] = []
    private var fresh = true
    private var recap: Recap?
    private(set) var scores = [0, 0]
    private(set) var roundScores: [[Int]] = Array(repeating: [0, 0], count: FishbowlRules.rounds)
    private(set) var winner: Team?
    /// Words each player's team guessed while they gave the clues.
    private var given: [Int]
    private var wins = [0, 0]
    private var gamesPlayed = 0
    private var seatIdeas: [Int: [String]] = [:]
    private var away: Set<Int> = []

    init?(players: [String], words: [String], seconds: Int = FishbowlRules.turnSeconds) {
        var seen = Set<String>()
        let unique = words.map(FishbowlRules.clean).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        guard players.count >= PartyGame.fishbowl.minPlayers, unique.count >= FishbowlRules.wordsEach else { return nil }
        self.players = players
        self.library = unique
        self.turnSeconds = max(0, seconds)
        self.teams = players.indices.map { $0 % 2 == 0 ? .goldfish : .jellyfish }
        self.given = Array(repeating: 0, count: players.count)
        makeTeams()
        dealIdeas()
    }

    private var seats: Range<Int> { 0..<players.count }

    static func clean(_ raw: String) -> String {
        let text = raw.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(text.prefix(maxWord))
    }

    /// Two even teams at random. The host gives the first clues for their team.
    private func makeTeams() {
        let order = Array(seats).shuffled()
        for (position, seat) in order.enumerated() {
            teams[seat] = position % 2 == 0 ? .goldfish : .jellyfish
        }
        lineup = Team.allCases.map { team in
            var list = seats.filter { teams[$0] == team }.shuffled()
            if let host = list.firstIndex(of: 0) {
                list.remove(at: host)
                list.insert(0, at: 0)
            }
            return list
        }
        nextGiver = [0, 0]
    }

    /// Hands every player their own suggestions from the built-in list.
    private func dealIdeas() {
        let deck = library.shuffled()
        seatIdeas = [:]
        guard !deck.isEmpty else { return }
        for seat in seats {
            seatIdeas[seat] = (0..<FishbowlRules.ideasEach).map { deck[(seat * FishbowlRules.ideasEach + $0) % deck.count] }
        }
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .fill: return entries[seat] == nil
        case .ready, .turn: return seat == giver
        default: return false
        }
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        // A clue giver who left before starting the clock hands the turn to a teammate.
        if isAway && phase == .ready && seat == giver {
            nextGiver[turnTeam.rawValue] += 1
            pickGiver()
        }
        moveOnIfReady()
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case .shuffle:
            guard host, phase == .teams else { return }
            makeTeams()
        case .start:
            guard host, phase == .teams else { return }
            entries = [:]
            phase = .fill
            moveOnIfReady()
        case let .fill(raw):
            let words = raw.map(FishbowlRules.clean).filter { !$0.isEmpty }
            guard phase == .fill, seats.contains(seat), entries[seat] == nil, words.count == FishbowlRules.wordsEach else { return }
            entries[seat] = words
            moveOnIfReady()
        case .go:
            guard phase == .ready, seat == giver, seats.contains(seat) else { return }
            startTurn()
        case let .got(number):
            guard phase == .turn, seat == giver, number == draw, let slip = current else { return }
            let team = turnTeam.rawValue
            scores[team] += 1
            if roundScores.indices.contains(round - 1) {
                roundScores[round - 1][team] += 1
            }
            if given.indices.contains(giver) {
                given[giver] += 1
            }
            turnWords.append(slip)
            current = nil
            if remaining.isEmpty {
                endRound()
            } else {
                drawSlip()
            }
        case let .skip(number):
            guard phase == .turn, seat == giver, number == draw, let slip = current else { return }
            // Back in the bowl, under the slips still to come.
            remaining.append(slip)
            current = nil
            drawSlip()
        case let .timeUp(number):
            guard phase == .turn, number == turnNumber, seat == giver || host,
                  Date().timeIntervalSince(turnStarted) >= Double(turnSeconds) - 1 else { return }
            endTurn()
        case .again:
            guard host, phase == .over else { return }
            gamesPlayed += 1
            entries = [:]
            bowl = []
            remaining = []
            current = nil
            recap = nil
            dealIdeas()
            phase = .teams
        case .skipWaiting:
            guard host else { return }
            switch phase {
            case .fill:
                beginPlay()
            case .ready:
                // The clue giver isn't here: the next teammate takes the turn.
                nextGiver[turnTeam.rawValue] += 1
                pickGiver()
            case .turn:
                endTurn()
            default:
                break
            }
        }
    }

    private func moveOnIfReady() {
        guard phase == .fill else { return }
        let here = seats.filter { !away.contains($0) }
        if here.allSatisfy({ entries[$0] != nil }) {
            beginPlay()
        }
    }

    /// Everyone has filled their slips: tip them all in the bowl and start round one.
    private func beginPlay() {
        // Anyone who didn't fill their slips gets the built-in ones, so the bowl is never short.
        for seat in seats where entries[seat] == nil {
            entries[seat] = Array((seatIdeas[seat] ?? []).prefix(FishbowlRules.wordsEach))
        }
        bowl = seats.flatMap { entries[$0] ?? [] }
        remaining = Array(bowl.indices).shuffled()
        current = nil
        round = 1
        scores = [0, 0]
        roundScores = Array(repeating: [0, 0], count: FishbowlRules.rounds)
        given = Array(repeating: 0, count: players.count)
        winner = nil
        recap = nil
        fresh = true
        turnWords = []
        let hostTeam = teams.first ?? .goldfish
        turnTeam = gamesPlayed % 2 == 0 ? hostTeam : hostTeam.other
        phase = .ready
        pickGiver()
    }

    /// The next clue giver on the team whose turn it is, passing over phones that dropped out.
    private func pickGiver() {
        let team = turnTeam.rawValue
        let list = lineup[team]
        guard !list.isEmpty else { return }
        for step in 0..<list.count {
            let place = (nextGiver[team] + step) % list.count
            if !away.contains(list[place]) {
                nextGiver[team] += step
                giver = list[place]
                return
            }
        }
        giver = list[nextGiver[team] % list.count]
    }

    private func startTurn() {
        turnNumber += 1
        turnStarted = Date()
        turnWords = []
        remaining.shuffle()
        phase = .turn
        drawSlip()
    }

    private func drawSlip() {
        guard !remaining.isEmpty else {
            current = nil
            return
        }
        current = remaining.removeFirst()
        draw += 1
    }

    private func turnRecap(emptied: Bool) -> Recap {
        Recap(
            team: turnTeam,
            giver: players.indices.contains(giver) ? players[giver] : "",
            words: turnWords.map { bowl[$0] },
            emptied: emptied,
            round: round
        )
    }

    /// Time is up: the word in hand goes back, and the other team is up.
    private func endTurn() {
        if let slip = current {
            remaining.append(slip)
            current = nil
        }
        recap = turnRecap(emptied: false)
        nextGiver[turnTeam.rawValue] += 1
        turnTeam = turnTeam.other
        fresh = false
        phase = .ready
        pickGiver()
    }

    /// The bowl is empty: the round is over. Unused time does not carry over.
    private func endRound() {
        recap = turnRecap(emptied: true)
        nextGiver[turnTeam.rawValue] += 1
        current = nil
        if round >= FishbowlRules.rounds {
            finish()
            return
        }
        round += 1
        remaining = Array(bowl.indices).shuffled()
        turnTeam = turnTeam.other
        fresh = true
        phase = .ready
        pickGiver()
    }

    private func finish() {
        if scores[0] == scores[1] {
            winner = nil
        } else {
            let top: Team = scores[0] > scores[1] ? .goldfish : .jellyfish
            winner = top
            wins[top.rawValue] += 1
        }
        phase = .over
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let player = seats.contains(seat)
        let isGiver = player && seat == giver && (phase == .ready || phase == .turn)
        let top = given.max() ?? 0
        let starSeat: Int? = phase == .over && top > 0 ? given.firstIndex(of: top) : nil
        return View(
            phase: phase,
            round: round,
            rounds: FishbowlRules.rounds,
            members: seats.map { Member(seat: $0, name: players[$0], team: teams[$0]) },
            scores: scores,
            roundScores: roundScores,
            turnTeam: turnTeam,
            giver: players.indices.contains(giver) ? players[giver] : "",
            fresh: fresh,
            left: remaining.count + (current == nil ? 0 : 1),
            total: bowl.count,
            turnNumber: turnNumber,
            timeLimit: turnSeconds,
            gotThisTurn: turnWords.count,
            recap: recap,
            winner: winner,
            star: starSeat.map { players[$0] },
            starCount: top,
            filledCount: entries.count,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            games: wins,
            seat: seat,
            myTeam: player ? teams[seat] : nil,
            filled: entries[seat] != nil,
            myWords: entries[seat] ?? [],
            ideas: seatIdeas[seat] ?? [],
            isGiver: isGiver,
            word: isGiver && phase == .turn ? current.map { bowl[$0] } : nil,
            draw: draw
        )
    }

    static func bot(_ view: View) -> Action? {
        guard view.seat >= 0 else { return nil }
        switch view.phase {
        case .fill:
            guard !view.filled else { return nil }
            let words = view.ideas.count >= wordsEach ? Array(view.ideas.prefix(wordsEach)) : ["Pizza", "Pirate", "Volcano"]
            return .fill(words)
        case .ready:
            return view.isGiver ? .go : nil
        case .turn:
            guard view.isGiver, view.word != nil else { return nil }
            return Int.random(in: 0..<6) == 0 ? .skip(view.draw) : .got(view.draw)
        default:
            return nil
        }
    }
}

// MARK: Screen

extension FishbowlRules.Team {
    var title: String { L(self == .goldfish ? "fishbowl.team.goldfish" : "fishbowl.team.jellyfish") }
    var teamName: String { L("fishbowl.teamName", ["team": title]) }
    var color: Color { self == .goldfish ? Color(hex: "#FF8A3D") : Color(hex: "#EC4899") }
    var symbol: String { self == .goldfish ? "fish" : "jelly" }
}

struct FishbowlScreen: View {
    let view: FishbowlRules.View
    let ctx: PartyContext
    @State private var slips = Array(repeating: "", count: FishbowlRules.wordsEach)
    @State private var ideaPage = 0
    /// When this phone saw the turn start, for the countdown.
    @State private var startedAt = Date()
    @FocusState private var typing: Bool
    @Environment(\.partyOnTV) private var onTV

    private func send(_ action: FishbowlRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    var body: some View {
        PartyPage(game: .fishbowl, kicker: kicker) {
            switch view.phase {
            case .teams: teamsStage
            case .fill: fillStage
            case .ready: readyStage
            case .turn: turnStage
            case .over: overStage
            }
        }
        .partySuspense(view.phase == .over ? "over\(view.turnNumber)" : nil, game: .fishbowl, title: L("fishbowl.suspense"))
        .onChange(of: view.turnNumber) { _, _ in
            startedAt = Date()
        }
        .onChange(of: view.phase) { _, now in
            if now == .fill {
                slips = Array(repeating: "", count: FishbowlRules.wordsEach)
                ideaPage = 0
            }
        }
        .onChange(of: view.round) { before, now in
            // The bowl ran dry: a little party before the next round.
            guard now > before, !onTV else { return }
            PartyFX.sound("reveal")
            PartyFX.cheer()
        }
        .task(id: clockKey) {
            await runClock()
        }
    }

    private var kicker: String {
        switch view.phase {
        case .teams: return L("fishbowl.kicker.teams")
        case .fill: return L("fishbowl.kicker.fill")
        case .ready, .turn: return L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])
        case .over: return L("party.final")
        }
    }

    private func score(_ team: FishbowlRules.Team) -> Int {
        view.scores.indices.contains(team.rawValue) ? view.scores[team.rawValue] : 0
    }

    private func secondsLeft(at date: Date) -> Int {
        let left = Double(view.timeLimit) - date.timeIntervalSince(startedAt)
        return max(0, Int(left.rounded(.up)))
    }

    // MARK: Clock

    private var clockKey: String {
        "\(view.turnNumber)-\(view.phase.rawValue)"
    }

    /// Counts the turn down. The clue giver's phone ticks through the last five seconds,
    /// and the clue giver's phone and the host's both call time when it runs out.
    private func runClock() async {
        guard view.phase == .turn, view.timeLimit > 0, !onTV else { return }
        let limit = view.timeLimit
        let turn = view.turnNumber
        let giver = view.isGiver
        guard giver || ctx.isHost else { return }
        var second = 0
        while second < limit {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if Task.isCancelled { return }
            second += 1
            let left = limit - second
            if giver && left > 0 && left <= 5 {
                PartyFX.sound("tick")
            }
        }
        try? await Task.sleep(nanoseconds: 300_000_000)
        if Task.isCancelled { return }
        if giver {
            PartyFX.sound("buzzer")
            PartyFX.warn()
        }
        send(.timeUp(turn))
    }

    // MARK: Teams

    @ViewBuilder
    private var teamsStage: some View {
        PartyHeadline(L("fishbowl.teams.title"), detail: L("fishbowl.teams.detail"))
        teamColumns
        roundsList
        if ctx.isHost {
            Button(L("fishbowl.teams.go")) {
                PartyFX.sound("pop")
                send(.start)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.fishbowl.accent))
            .accessibilityIdentifier("fishbowl-teams-go")
            Button(L("fishbowl.teams.shuffle")) {
                PartyFX.tap()
                send(.shuffle)
            }
            .buttonStyle(BigButtonStyle.plain)
            .accessibilityIdentifier("fishbowl-shuffle")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    private var teamColumns: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(FishbowlRules.Team.allCases, id: \.rawValue) { team in
                VStack(alignment: .leading, spacing: 8) {
                    Label(team.title, glyph: team.symbol)
                        .font(Theme.rounded(18, .black))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    ForEach(view.members.filter { $0.team == team }) { member in
                        HStack(spacing: 6) {
                            Text(member.name)
                                .font(Theme.rounded(15, .bold))
                                .lineLimit(1)
                            if member.seat == view.seat {
                                youBadge
                            }
                        }
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(14)
                .sticker(team.color, radius: 20, depth: 4)
                .padding(.bottom, 4)
            }
        }
    }

    private var youBadge: some View {
        Text(L("fishbowl.you"))
            .font(Theme.rounded(10, .black))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.white, in: Capsule())
    }

    private var roundsList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("fishbowl.rounds").uppercased())
                .font(Theme.rounded(12, .black))
                .opacity(0.7)
            ForEach(1...FishbowlRules.rounds, id: \.self) { number in
                HStack(alignment: .top, spacing: 12) {
                    Text(String(number))
                        .font(Theme.rounded(15, .black))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 28, height: 28)
                        .background(Theme.gold, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("fishbowl.round\(number).title"))
                            .font(Theme.rounded(16, .black))
                        Text(L("fishbowl.round\(number).rule"))
                            .font(Theme.rounded(13, .semibold))
                            .opacity(0.8)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(Theme.surface2, radius: 20, depth: 4)
        .padding(.bottom, 4)
    }

    // MARK: Filling the bowl

    @ViewBuilder
    private var fillStage: some View {
        if ctx.seat >= 0 && !view.filled {
            PartyHeadline(L("fishbowl.fill.title"), detail: L("fishbowl.fill.detail"))
            ForEach(0..<FishbowlRules.wordsEach, id: \.self) { index in
                PartyField(
                    text: $slips[index],
                    placeholder: L("fishbowl.fill.placeholder", ["n": String(index + 1)]),
                    limit: FishbowlRules.maxWord,
                    id: "fishbowl-field-\(index)",
                    lines: 1,
                    typing: $typing
                )
            }
            Button {
                autofill()
            } label: {
                Label(L("fishbowl.fill.auto"), glyph: "dice")
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("fishbowl-autofill")
            let ready = slips.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            Button(L("fishbowl.fill.send")) {
                typing = false
                PartyFX.sound("pop")
                PartyFX.tap()
                send(.fill(slips))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.fishbowl.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("fishbowl-send")
            PartyNote(L("fishbowl.fill.secret"))
        } else {
            PartyHeadline(
                L("fishbowl.filling"),
                detail: L("fishbowl.filling.detail", ["n": String(view.filledCount), "of": String(view.members.count)])
            )
            if !view.myWords.isEmpty {
                PartySection(L("fishbowl.mine"))
                slipChips(view.myWords)
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    /// Fills the three slips from the built-in list. Tapping again brings three more.
    private func autofill() {
        let ideas = view.ideas
        let each = FishbowlRules.wordsEach
        guard !ideas.isEmpty else { return }
        let pages = max(1, ideas.count / each)
        let start = (ideaPage % pages) * each
        slips = (0..<each).map { ideas[(start + $0) % ideas.count] }
        ideaPage += 1
        typing = false
        PartyFX.sound("flip")
        PartyFX.tap()
    }

    private func slipChips(_ words: [String]) -> some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(words.enumerated()), id: \.offset) { item in
                Text(item.element)
                    .font(Theme.rounded(13, .heavy))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .stickerCapsule(Theme.paper, depth: 2, line: 2)
            }
        }
    }

    // MARK: Between turns

    @ViewBuilder
    private var readyStage: some View {
        if view.fresh {
            roundCard(big: true)
        }
        if let recap = view.recap {
            recapCard(recap)
            HostLine(text: hostLine(recap))
        }
        if !view.fresh {
            roundCard(big: false)
        }
        scoreStrip
        if view.isGiver {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("fishbowl.you.up"))
                    .font(Theme.rounded(30, .black))
                    .hardShadow(3)
                Text(L("fishbowl.you.up.detail", ["team": view.turnTeam.title, "n": String(view.timeLimit)]))
                    .font(Theme.rounded(15, .bold))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                PartyFX.sound("whoosh")
                PartyFX.tap()
                send(.go)
            } label: {
                Label(L("fishbowl.go"), glyph: "timer")
            }
            .buttonStyle(BigButtonStyle.color(view.turnTeam.color))
            .accessibilityIdentifier("fishbowl-go")
        } else {
            upNext
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    /// The round's rule. Big at the start of a round, small as a reminder after that.
    private func roundCard(big: Bool) -> some View {
        VStack(alignment: big ? .center : .leading, spacing: big ? 8 : 4) {
            Text(L("fishbowl.round.kicker", ["n": String(view.round), "of": String(view.rounds)]))
                .font(Theme.rounded(big ? 14 : 12, .black))
                .opacity(0.6)
            Text(L("fishbowl.round\(view.round).title"))
                .font(Theme.rounded(big ? 44 : 24, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(L("fishbowl.round\(view.round).rule"))
                .font(Theme.rounded(big ? 17 : 14, .bold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.ink)
        .multilineTextAlignment(big ? .center : .leading)
        .frame(maxWidth: .infinity, alignment: big ? .center : .leading)
        .padding(big ? 24 : 16)
        .sticker(Theme.paper, radius: 26, depth: big ? 7 : 5)
        .overlay(alignment: .topTrailing) {
            if big {
                StickerIcon(name: PartyGame.fishbowl.icon, size: 58)
                    .rotationEffect(.degrees(12))
                    .offset(x: 8, y: -18)
            }
        }
        .padding(.bottom, big ? 7 : 5)
        .partyPop()
        .id("round-\(view.round)-\(big)")
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("fishbowl-round")
    }

    private func recapCard(_ recap: FishbowlRules.Recap) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(recap.emptied ? L("fishbowl.recap.emptied", ["round": String(recap.round)]) : L("fishbowl.recap.time"))
                .font(Theme.rounded(12, .black))
                .opacity(0.85)
            Text(recapTitle(recap))
                .font(Theme.rounded(22, .black))
                .fixedSize(horizontal: false, vertical: true)
            if recap.words.isEmpty {
                Text(L("fishbowl.recap.none"))
                    .font(Theme.rounded(14, .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                slipChips(recap.words)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(recap.team.color, radius: 22, depth: 5)
        .padding(.bottom, 5)
        .partyPop()
        .id("recap-\(view.turnNumber)")
    }

    private func recapTitle(_ recap: FishbowlRules.Recap) -> String {
        if recap.words.count == 1 {
            return L("fishbowl.recap.one", ["name": recap.giver])
        }
        return L("fishbowl.recap.many", ["name": recap.giver, "n": String(recap.words.count)])
    }

    /// The host's take on the turn: nothing at all, a hot streak, or the last slip in the bowl.
    private func hostLine(_ recap: FishbowlRules.Recap) -> String? {
        let moment: String
        if recap.words.isEmpty {
            moment = "fishbowl.blank"
        } else if recap.emptied {
            moment = "fishbowl.cleared"
        } else if recap.words.count >= 6 {
            moment = "fishbowl.hot"
        } else {
            return nil
        }
        return HostSays(moment, ["name": recap.giver, "team": recap.team.title], salt: recap.giver + String(view.turnNumber))
    }

    private var upNext: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("fishbowl.upNext", ["name": view.giver]))
                .font(Theme.rounded(24, .black))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Label(L("fishbowl.upNext.team", ["team": view.turnTeam.title]), glyph: view.turnTeam.symbol)
                .font(Theme.rounded(14, .heavy))
            if let mine = view.myTeam {
                Text(L(mine == view.turnTeam ? "fishbowl.guessing" : "fishbowl.watching"))
                    .font(Theme.rounded(14, .semibold))
                    .opacity(0.85)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(view.turnTeam.color, radius: 22, depth: 5)
        .padding(.bottom, 5)
    }

    private var scoreStrip: some View {
        HStack(spacing: 10) {
            ForEach(FishbowlRules.Team.allCases, id: \.rawValue) { team in
                let points = score(team)
                let up = view.turnTeam == team || view.phase == .over
                HStack(spacing: 8) {
                    Glyph(team.symbol, size: 18)
                    Text(team.title)
                        .font(Theme.rounded(15, .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text(String(points))
                        .font(Theme.rounded(24, .black))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: points)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .sticker(team.color.opacity(up ? 1 : 0.45), radius: 16, depth: up ? 4 : 1)
                .overlay(alignment: .topTrailing) {
                    if view.myTeam == team {
                        youBadge
                            .offset(x: -8, y: -8)
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .padding(.top, 4)
    }

    // MARK: A turn

    @ViewBuilder
    private var turnStage: some View {
        if view.isGiver {
            giverStage
        } else {
            watchStage
        }
    }

    @ViewBuilder
    private var giverStage: some View {
        HStack(spacing: 8) {
            PartyPill(text: L("fishbowl.round\(view.round).title"), color: view.turnTeam.color)
            Spacer(minLength: 0)
            Text(L("fishbowl.gotCount", ["n": String(view.gotThisTurn)]))
                .font(Theme.rounded(15, .black))
                .contentTransition(.numericText())
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: view.gotThisTurn)
        }
        clockBar
        ZStack {
            if let word = view.word {
                wordCard(word)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.35, dampingFraction: 0.72), value: view.draw)
        HStack(spacing: 12) {
            Button {
                PartyFX.sound("skip")
                send(.skip(view.draw))
            } label: {
                Label(L("fishbowl.skip"), glyph: "undo")
            }
            .buttonStyle(BigButtonStyle.plain)
            .accessibilityIdentifier("fishbowl-skip")
            Button {
                PartyFX.sound("ding")
                PartyFX.tap()
                send(.got(view.draw))
            } label: {
                Label(L("fishbowl.got"), glyph: "check")
            }
            .buttonStyle(BigButtonStyle.color(view.turnTeam.color))
            .accessibilityIdentifier("fishbowl-got")
        }
        PartyNote(L("fishbowl.round\(view.round).rule"))
        PartyNote(L("fishbowl.left", ["n": String(view.left)]))
    }

    private func wordCard(_ word: String) -> some View {
        VStack(spacing: 10) {
            Text(L("fishbowl.yourWord"))
                .font(Theme.rounded(12, .black))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(view.turnTeam.color))
            Text(word)
                .font(Theme.rounded(46, .black))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.4)
                .accessibilityIdentifier("fishbowl-word")
        }
        .frame(maxWidth: .infinity, minHeight: 200)
        .padding(20)
        .sticker(Theme.paper, radius: 28, depth: 7)
        .padding(.bottom, 7)
        .id(view.draw)
        .transition(AnyTransition.asymmetric(
            insertion: AnyTransition.scale(scale: 0.7).combined(with: AnyTransition.opacity),
            removal: AnyTransition.move(edge: .top).combined(with: AnyTransition.opacity)
        ))
    }

    /// A bar that runs down while the clue giver talks.
    private var clockBar: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
            let left = max(0, Double(view.timeLimit) - timeline.date.timeIntervalSince(startedAt))
            let share = left / Double(max(1, view.timeLimit))
            HStack(spacing: 10) {
                Glyph("timer", size: 19)
                Text(String(Int(left.rounded(.up))))
                    .font(Theme.rounded(18, .black))
                    .monospacedDigit()
                    .frame(width: 30)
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
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var watchStage: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let left = secondsLeft(at: timeline.date)
            VStack(spacing: 4) {
                Label(L("fishbowl.watch.giving", ["name": view.giver]), glyph: view.turnTeam.symbol)
                    .font(Theme.rounded(17, .heavy))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(String(left))
                    .font(Theme.rounded(86, .black))
                    .monospacedDigit()
                    .foregroundStyle(left <= 5 ? Theme.gold : Color.white)
                    .hardShadow(4)
                Text(L("fishbowl.watch.got", ["n": String(view.gotThisTurn)]))
                    .font(Theme.rounded(15, .heavy))
                    .opacity(0.9)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(20)
            .sticker(view.turnTeam.color, radius: 26, depth: 6)
            .padding(.bottom, 6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("fishbowl-watch")
        roundCard(big: false)
        if let mine = view.myTeam {
            PartyPill(
                text: L(mine == view.turnTeam ? "fishbowl.guessing" : "fishbowl.watching"),
                color: mine == view.turnTeam ? view.turnTeam.color : Theme.surface2
            )
        }
        scoreStrip
        PartyNote(L("fishbowl.left", ["n": String(view.left)]))
    }

    // MARK: Over

    private var finalScores: [PartyScore] {
        let teams = FishbowlRules.Team.allCases
        return PartyScore.ranked(teams.map { $0.teamName }, teams.map { score($0) })
    }

    @ViewBuilder
    private var overStage: some View {
        PartyFinal(scores: finalScores, game: .fishbowl, ctx: ctx, again: {
            ctx.playAgain(PartyCoder.encode(FishbowlRules.Action.again))
        }, night: NightResult.fishbowl(view))
        PartySection(L("fishbowl.byRound"))
        ForEach(0..<min(view.rounds, view.roundScores.count), id: \.self) { index in
            roundRow(index)
        }
        if let star = view.star {
            PartyPill(text: L("fishbowl.star", ["name": star, "n": String(view.starCount)]), color: PartyGame.fishbowl.accent)
        }
        if view.games.count == 2 && view.games.reduce(0, +) > 1 {
            PartyNote(L("fishbowl.games", [
                "gold": FishbowlRules.Team.goldfish.title, "a": String(view.games[0]),
                "jelly": FishbowlRules.Team.jellyfish.title, "b": String(view.games[1]),
            ]))
        }
    }

    private func roundRow(_ index: Int) -> some View {
        let points = view.roundScores[index]
        let gold = points.count > 0 ? points[0] : 0
        let jelly = points.count > 1 ? points[1] : 0
        let best: FishbowlRules.Team? = gold == jelly ? nil : (gold > jelly ? .goldfish : .jellyfish)
        let detail = FishbowlRules.Team.goldfish.title + " " + String(gold) + ", " + FishbowlRules.Team.jellyfish.title + " " + String(jelly)
        return PartyRow(
            title: L("fishbowl.round\(index + 1).title"),
            detail: detail,
            value: best.map { $0.title } ?? L("fishbowl.even")
        )
    }
}
