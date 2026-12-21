import SwiftUI

// Fishbowl: everyone drops three words or names into the bowl, then Team Goldfish and Team
// Jellyfish race through the same bowl three times. Round 1, describe it. Round 2, one word
// only. Round 3, act it out without a sound, and every word counts double. A clue giver gets
// 45 seconds a turn: every word their team guesses scores, and a skipped word goes back in
// the bowl. If the bowl runs dry mid-turn, the clue giver keeps the seconds left and carries
// straight on into the next round.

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
        /// Points each word scored.
        let worth: Int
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
        /// Seconds in this turn, or in the turn about to start.
        var timeLimit: Int
        /// Seconds the clue giver carried over from the last round, or zero.
        var bonus: Int
        /// Points a word scores this round.
        var worth: Int
        var gotThisTurn: Int
        var recap: Recap?
        /// The clue givers after this one, in order.
        var nextUp: [Member]
        /// Seats that dropped out.
        var away: [Int]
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
        /// How many slips each player writes.
        var slipsEach: Int
        var isGiver: Bool
        /// The word on the clue giver's screen. Nobody else gets it.
        var word: String?
        /// Counts every word drawn, so a late or doubled tap never scores the wrong word.
        var draw: Int
        /// Goes up whenever the countdown starts again: a new turn, or a turn carrying on after a pause.
        var clock: Int
        /// The clue giver's phone dropped out mid-turn. The clock is stopped until it is back.
        var paused: Bool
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
    /// A crowd drops two each, so the bowl stays a size a party can get through.
    static let crowdWordsEach = 2
    static let crowdFrom = 11
    /// The most slips a bowl holds. A full house writes more than one game can get through.
    static let bowlCap = 36
    static let turnSeconds = 45
    static let maxWord = 32
    static let ideasEach = 9
    /// Fewer seconds than this left when the bowl runs dry aren't worth carrying over.
    static let minCarry = 5
    /// How many clue givers the screens list as coming up.
    static let nextUpCount = 3
    /// A turn that carries on after a pause gets at least this many seconds.
    static let minResume = 10
    /// A "Got it" tapped right at the buzzer can reach the host a moment after time ran out.
    /// For this long after a turn ends, it still counts.
    static var buzzerGrace: TimeInterval = 3

    /// Points a word scores: the last round counts double, so a team that's behind can catch up.
    static func worth(round: Int) -> Int {
        round >= rounds ? 2 : 1
    }

    let game = PartyGame.fishbowl
    private(set) var players: [String]
    /// Seconds in a normal turn.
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
    private var turnStarted = PartyClock.now()
    /// Seconds in the turn being played.
    private(set) var turnLimit: Int
    /// Seconds the clue giver carries into the next round after emptying the bowl.
    private(set) var carry: Int?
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
    /// Everyone's phone: a phone that drops out is waited for, because it is nearly always back
    /// in seconds and the person never left the room. The host can still move on without it.
    /// One phone passed around: someone sitting out is gone, and the game carries on at once.
    let waitsForPhones: Bool
    private(set) var clock = 0
    private(set) var paused = false
    private var pausedLeft = 0
    /// The slip that was in the clue giver's hand when the last turn ran out of time.
    private var buzzer: (draw: Int, slip: Int, team: Team, round: Int, giver: Int, at: Date)?

    /// Slips each player drops in the bowl.
    let slipsEach: Int

    init?(players: [String], words: [String], seconds: Int = FishbowlRules.turnSeconds, waitsForPhones: Bool = false) {
        var seen = Set<String>()
        let unique = words.map(FishbowlRules.clean).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        guard players.count >= PartyGame.fishbowl.minPlayers, unique.count >= FishbowlRules.wordsEach else { return nil }
        self.players = players
        self.library = unique
        self.turnSeconds = max(0, seconds)
        self.turnLimit = max(0, seconds)
        self.waitsForPhones = waitsForPhones
        self.slipsEach = players.count >= FishbowlRules.crowdFrom ? FishbowlRules.crowdWordsEach : FishbowlRules.wordsEach
        self.teams = players.indices.map { $0 % 2 == 0 ? .goldfish : .jellyfish }
        self.given = Array(repeating: 0, count: players.count)
        makeTeams()
        dealIdeas()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// Somebody walked in mid-game. The smaller team gets them, at the end of its line of clue
    /// givers. While the bowl is still being filled they write slips like everyone else;
    /// after that they play with the slips already in it.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < PartyGame.fishbowl.maxPlayers else { return false }
        let seat = players.count
        players.append(name)
        let gold = lineup[Team.goldfish.rawValue].count
        let jelly = lineup[Team.jellyfish.rawValue].count
        let team: Team = gold <= jelly ? .goldfish : .jellyfish
        teams.append(team)
        lineup[team.rawValue].append(seat)
        given.append(0)
        if phase == .teams || phase == .fill {
            seatIdeas[seat] = Array(library.shuffled().prefix(FishbowlRules.ideasEach))
        } else {
            entries[seat] = []
        }
        return true
    }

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
        guard seats.contains(seat), waitsForPhones || !away.contains(seat) else { return false }
        switch phase {
        case .fill: return entries[seat] == nil
        case .ready, .turn: return seat == giver
        default: return false
        }
    }

    /// On one phone: what the phone is being handed over for.
    func stepTitle(for seat: Int) -> String {
        switch phase {
        case .fill:
            return L("fishbowl.step.fill")
        case .ready, .turn:
            return seat == giver ? L("fishbowl.step.give", ["team": turnTeam.title]) : ""
        default:
            return ""
        }
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        if isAway && seat == giver {
            switch phase {
            case .ready:
                // One phone: a clue giver who left before starting the clock hands the turn to a
                // teammate. Everyone's phone: the turn waits for them, and the host can pass it on.
                if !waitsForPhones {
                    carry = nil
                    nextGiver[turnTeam.rawValue] += 1
                    pickGiver()
                }
            case .turn:
                if waitsForPhones {
                    // The clock stops and the turn carries on when the phone is back.
                    pauseTurn()
                } else {
                    // A clue giver who left mid-turn ends it, so the room isn't stuck watching a dead clock.
                    endTurn()
                }
            default:
                break
            }
        } else if !isAway && seat == giver && paused {
            resumeTurn()
        }
        moveOnIfReady()
    }

    private func pauseTurn() {
        guard phase == .turn, !paused else { return }
        if turnLimit > 0 {
            let left = Double(turnLimit) - PartyClock.now().timeIntervalSince(turnStarted)
            pausedLeft = max(FishbowlRules.minResume, Int(left.rounded(.up)))
        } else {
            pausedLeft = 0
        }
        paused = true
        clock += 1
    }

    /// The clue giver is back: the same turn, the same word, with the seconds that were left.
    private func resumeTurn() {
        guard phase == .turn, paused else { return }
        paused = false
        turnLimit = pausedLeft
        turnStarted = PartyClock.now()
        clock += 1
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
            guard phase == .fill, seats.contains(seat), entries[seat] == nil, words.count == slipsEach else { return }
            entries[seat] = words
            moveOnIfReady()
        case .go:
            guard phase == .ready, seat == giver, seats.contains(seat) else { return }
            startTurn()
        case let .got(number):
            if phase == .ready {
                scoreAtTheBuzzer(number, from: seat)
                return
            }
            guard phase == .turn, seat == giver, number == draw, let slip = current else { return }
            let team = turnTeam.rawValue
            let points = FishbowlRules.worth(round: round)
            scores[team] += points
            if roundScores.indices.contains(round - 1) {
                roundScores[round - 1][team] += points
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
            guard phase == .turn, !paused, number == turnNumber, seat == giver || host,
                  PartyClock.now().timeIntervalSince(turnStarted) >= Double(turnLimit) - 1 else { return }
            endTurn()
        case .again:
            guard host, phase == .over else { return }
            gamesPlayed += 1
            entries = [:]
            bowl = []
            remaining = []
            current = nil
            recap = nil
            carry = nil
            paused = false
            turnLimit = turnSeconds
            dealIdeas()
            phase = .teams
        case .skipWaiting:
            guard host else { return }
            switch phase {
            case .fill:
                beginPlay()
            case .ready:
                // The clue giver isn't here: the next teammate takes the turn.
                carry = nil
                let stuck = giver
                nextGiver[turnTeam.rawValue] += 1
                pickGiver()
                // They were the only one on their team still here: the other team goes instead.
                if giver == stuck {
                    turnTeam = turnTeam.other
                    pickGiver()
                }
            case .turn:
                endTurn()
            default:
                break
            }
        }
    }

    private func moveOnIfReady() {
        guard phase == .fill else { return }
        // On everyone's phone the bowl waits for every player's own words, even from a phone
        // that dropped out for a moment. The host can start without them.
        let here = seats.filter { waitsForPhones || !away.contains($0) }
        if here.allSatisfy({ entries[$0] != nil }) {
            beginPlay()
        }
    }

    /// Everyone has filled their slips: tip them all in the bowl and start round one.
    private func beginPlay() {
        // Anyone who didn't fill their slips gets the built-in ones, so the bowl is never short.
        for seat in seats where entries[seat] == nil {
            entries[seat] = Array((seatIdeas[seat] ?? []).prefix(slipsEach))
        }
        var slips = seats.flatMap { entries[$0] ?? [] }
        if slips.count > FishbowlRules.bowlCap {
            // Too many for one game: every player keeps one slip in the bowl, and the rest of
            // the room in it is drawn from what is left.
            var kept: [String] = []
            var spare: [String] = []
            for seat in seats {
                var mine = (entries[seat] ?? []).shuffled()
                if !mine.isEmpty {
                    kept.append(mine.removeFirst())
                }
                spare += mine
            }
            kept += spare.shuffled().prefix(max(0, FishbowlRules.bowlCap - kept.count))
            slips = kept
        }
        bowl = slips
        PartyMemory.remember(.fishbowl, bowl)
        remaining = Array(bowl.indices).shuffled()
        current = nil
        round = 1
        scores = [0, 0]
        roundScores = Array(repeating: [0, 0], count: FishbowlRules.rounds)
        given = Array(repeating: 0, count: players.count)
        winner = nil
        recap = nil
        carry = nil
        turnLimit = turnSeconds
        fresh = true
        turnWords = []
        let hostTeam = teams.first ?? .goldfish
        turnTeam = gamesPlayed % 2 == 0 ? hostTeam : hostTeam.other
        phase = .ready
        pickGiver()
    }

    /// The first player on `team` who is still here, starting at place `from` in its lineup,
    /// and how many places on from there they are.
    private func firstHere(on team: Team, from: Int) -> (seat: Int, step: Int)? {
        let list = lineup[team.rawValue]
        guard !list.isEmpty else { return nil }
        for step in 0..<list.count {
            let seat = list[(from + step) % list.count]
            if !away.contains(seat) {
                return (seat, step)
            }
        }
        return nil
    }

    /// The next clue giver on the team whose turn it is, passing over phones that dropped out.
    /// A team with nobody left hands its turn to the other team, so the game never waits on an empty side.
    private func pickGiver() {
        for _ in 0..<2 {
            if let found = firstHere(on: turnTeam, from: nextGiver[turnTeam.rawValue]) {
                nextGiver[turnTeam.rawValue] += found.step
                giver = found.seat
                return
            }
            turnTeam = turnTeam.other
        }
        // Nobody at all is here: keep whoever is next, and the host can move on.
        let list = lineup[turnTeam.rawValue]
        if !list.isEmpty {
            giver = list[nextGiver[turnTeam.rawValue] % list.count]
        }
    }

    /// The clue givers after the one up now, worked out the same way the turns will go.
    private func upcoming(_ count: Int) -> [Member] {
        guard phase == .ready || phase == .turn else { return [] }
        var next = nextGiver
        var team = turnTeam
        var found: [Member] = []
        for _ in 0..<count {
            next[team.rawValue] += 1
            team = team.other
            var chosen: Int?
            for _ in 0..<2 {
                if let hit = firstHere(on: team, from: next[team.rawValue]) {
                    next[team.rawValue] += hit.step
                    chosen = hit.seat
                    break
                }
                team = team.other
            }
            guard let seat = chosen else { break }
            found.append(Member(seat: seat, name: players[seat], team: teams[seat]))
        }
        return found
    }

    private func startTurn() {
        buzzer = nil
        turnNumber += 1
        turnStarted = PartyClock.now()
        turnLimit = carry ?? turnSeconds
        carry = nil
        paused = false
        clock += 1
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
            round: round,
            worth: FishbowlRules.worth(round: round)
        )
    }

    /// The word the team shouted as the clock hit zero: the tap got here just after the turn
    /// ended, so it still scores, once, as long as the next turn has not started.
    private func scoreAtTheBuzzer(_ number: Int, from seat: Int) {
        guard let late = buzzer, seat == late.giver, number == late.draw, round == late.round,
              Date().timeIntervalSince(late.at) <= FishbowlRules.buzzerGrace,
              let place = remaining.firstIndex(of: late.slip) else { return }
        buzzer = nil
        remaining.remove(at: place)
        let points = FishbowlRules.worth(round: late.round)
        scores[late.team.rawValue] += points
        if roundScores.indices.contains(late.round - 1) {
            roundScores[late.round - 1][late.team.rawValue] += points
        }
        if given.indices.contains(late.giver) {
            given[late.giver] += 1
        }
        if let old = recap {
            recap = Recap(team: old.team, giver: old.giver, words: old.words + [bowl[late.slip]], emptied: old.emptied, round: old.round, worth: old.worth)
        }
        // That was the last slip: the round is over, and the team already up starts the next one.
        if remaining.isEmpty {
            if round >= FishbowlRules.rounds {
                finish()
            } else {
                round += 1
                remaining = Array(bowl.indices).shuffled()
                fresh = true
            }
        }
    }

    /// Time is up: the word in hand goes back, and the other team is up.
    private func endTurn() {
        buzzer = nil
        if let slip = current {
            remaining.append(slip)
            current = nil
            buzzer = (draw: draw, slip: slip, team: turnTeam, round: round, giver: giver, at: Date())
        }
        recap = turnRecap(emptied: false)
        paused = false
        nextGiver[turnTeam.rawValue] += 1
        turnTeam = turnTeam.other
        fresh = false
        phase = .ready
        pickGiver()
    }

    /// The bowl is empty: the round is over. With enough time left, the same clue giver
    /// carries straight on into the next round; otherwise the other team starts it.
    private func endRound() {
        recap = turnRecap(emptied: true)
        current = nil
        let left = turnLimit > 0 ? Double(turnLimit) - PartyClock.now().timeIntervalSince(turnStarted) : 0
        if round >= FishbowlRules.rounds {
            nextGiver[turnTeam.rawValue] += 1
            finish()
            return
        }
        round += 1
        remaining = Array(bowl.indices).shuffled()
        fresh = true
        phase = .ready
        if left >= Double(FishbowlRules.minCarry) && !away.contains(giver) {
            carry = Int(left.rounded(.down))
            return
        }
        carry = nil
        nextGiver[turnTeam.rawValue] += 1
        turnTeam = turnTeam.other
        pickGiver()
    }

    /// The host can end the game once the bowl is in play, until the final scores.
    var canFinish: Bool {
        phase == .ready || phase == .turn
    }

    /// Ends the game now. Every word a team already got stays scored, since each one counted the
    /// moment it was guessed. The slip in the clue giver's hand goes back unscored, the clock stops,
    /// and the higher team score wins, or it is a tie, as at the end of round three.
    func finishNow() {
        guard canFinish else { return }
        if phase == .turn {
            if let slip = current {
                remaining.append(slip)
                current = nil
            }
            recap = turnRecap(emptied: false)
            // This clue giver had their turn, so the next game starts with their teammate.
            nextGiver[turnTeam.rawValue] += 1
        }
        // A new turn number, so a late time up for the turn that was running is ignored.
        turnNumber += 1
        finish()
    }

    private func finish() {
        buzzer = nil
        carry = nil
        paused = false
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
        let bonus = phase == .ready ? (carry ?? 0) : 0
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
            timeLimit: phase == .turn ? (paused ? pausedLeft : turnLimit) : (carry ?? turnSeconds),
            bonus: bonus,
            worth: FishbowlRules.worth(round: round),
            gotThisTurn: turnWords.count,
            recap: recap,
            nextUp: upcoming(FishbowlRules.nextUpCount),
            away: away.sorted(),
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
            slipsEach: slipsEach,
            isGiver: isGiver,
            word: isGiver && phase == .turn ? current.map { bowl[$0] } : nil,
            draw: draw,
            clock: clock,
            paused: phase == .turn && paused
        )
    }

    static func bot(_ view: View) -> Action? {
        guard view.seat >= 0 else { return nil }
        switch view.phase {
        case .fill:
            guard !view.filled else { return nil }
            let each = max(1, view.slipsEach)
            let words = view.ideas.count >= each ? Array(view.ideas.prefix(each)) : Array(["Pizza", "Pirate", "Volcano"].prefix(each))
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
    /// The team's full-color sticker.
    var sticker: String { self == .goldfish ? "Icon-fishbowl-goldfish" : "Icon-fishbowl-jellyfish" }
}

struct FishbowlScreen: View {
    let view: FishbowlRules.View
    let ctx: PartyContext
    @State private var slips = Array(repeating: "", count: FishbowlRules.wordsEach)
    @State private var ideaPage = 0
    /// The slip this phone already answered, by its draw number. The buttons rest until the
    /// next slip arrives, so one tap is one answer and the clue giver can see it went.
    @State private var answered: Int?
    /// When this phone saw the turn start, for the countdown.
    @State private var startedAt = PartyClock.now()
    @FocusState private var typing: Bool
    @Environment(\.partyOnTV) private var onTV

    /// A real big screen, which nobody can scroll: the stage layout, everything at once.
    private var stage: Bool { onTV && ctx.seat < 0 }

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
            startedAt = PartyClock.now()
        }
        .onChange(of: view.clock) { _, _ in
            // A turn carrying on after a pause counts down from the seconds it had left.
            startedAt = PartyClock.now()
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
        .partyTask(id: clockKey) {
            await runClock()
        }
    }

    private var kicker: String {
        switch view.phase {
        case .teams: return L("fishbowl.kicker.teams")
        case .fill: return L("fishbowl.kicker.fill")
        case .ready, .turn:
            return L("fishbowl.kicker.round", [
                "n": String(view.round), "of": String(view.rounds), "title": L("fishbowl.round\(view.round).title"),
            ])
        case .over: return L("party.final")
        }
    }

    private func score(_ team: FishbowlRules.Team) -> Int {
        view.scores.indices.contains(team.rawValue) ? view.scores[team.rawValue] : 0
    }

    private func secondsLeft(at date: Date) -> Int {
        let left = Double(view.timeLimit) - PartyClock.shared.time(date).timeIntervalSince(startedAt)
        return max(0, Int(left.rounded(.up)))
    }

    /// What to do right now, in one short line.
    private func cue(_ text: String, glyph: String = "tap") -> some View {
        Label(text, glyph: glyph, size: stage ? 20 : 16)
            .font(Theme.rounded(stage ? 19 : 15, .heavy))
            .foregroundStyle(Theme.gold)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("fishbowl-cue")
    }

    // MARK: Clock

    private var clockKey: String {
        "\(view.turnNumber)-\(view.phase.rawValue)-\(view.clock)-\(view.paused)"
    }

    /// Counts the turn down. The clue giver's phone ticks through the last five seconds,
    /// and the clue giver's phone and the host's both call time when it runs out.
    private func runClock() async {
        guard view.phase == .turn, !view.paused, view.timeLimit > 0, !onTV else { return }
        let limit = view.timeLimit
        let turn = view.turnNumber
        let giver = view.isGiver
        guard giver || ctx.isHost, !PartyClock.shared.held else { return }
        // Counted on the room's clock, so a turn picked up after a pause has the seconds it had left.
        let end = PartyClock.shared.end("fishbowl-" + clockKey, seconds: Double(limit))
        var left = Int(end.timeIntervalSince(PartyClock.now()).rounded(.up))
        while left > 0 {
            guard await PartyClock.shared.wait(until: end.addingTimeInterval(-Double(left - 1))) else { return }
            left -= 1
            if giver && left > 0 && left <= 5 {
                PartyFX.sound("tick")
            }
        }
        guard await PartyClock.shared.wait(until: end.addingTimeInterval(0.3)) else { return }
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
        if ctx.isHost && !onTV {
            cue(L("fishbowl.cue.teams"))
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
            if let mine = view.myTeam {
                cue(L("fishbowl.cue.myTeam", ["team": mine.title]), glyph: mine.symbol)
            }
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    private var teamColumns: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(FishbowlRules.Team.allCases, id: \.rawValue) { team in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        StickerIcon(name: team.sticker, size: stage ? 40 : 32)
                        Text(team.title)
                            .font(Theme.rounded(stage ? 22 : 18, .black))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    ForEach(view.members.filter { $0.team == team }) { member in
                        HStack(spacing: 6) {
                            // Someone who dropped out is crossed off, so the room knows why their turn was skipped.
                            Text(member.name)
                                .font(Theme.rounded(stage ? 18 : 15, .bold))
                                .strikethrough(view.away.contains(member.seat))
                                .lineLimit(1)
                                .opacity(view.away.contains(member.seat) ? 0.45 : 1)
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
                        HStack(spacing: 8) {
                            Text(L("fishbowl.round\(number).title"))
                                .font(Theme.rounded(16, .black))
                            if FishbowlRules.worth(round: number) > 1 {
                                doubleTag
                            }
                        }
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

    /// "Double points", on the last round.
    private var doubleTag: some View {
        Text(L("fishbowl.round.double"))
            .font(Theme.rounded(11, .black))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Theme.gold))
            .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 1.5))
    }

    // MARK: Filling the bowl

    @ViewBuilder
    private var fillStage: some View {
        if ctx.seat >= 0 && !view.filled {
            PartyHeadline(L("fishbowl.fill.title"), detail: L("fishbowl.fill.detail", ["n": String(view.slipsEach)]))
            ForEach(0..<min(view.slipsEach, slips.count), id: \.self) { index in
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
            let mine = Array(slips.prefix(view.slipsEach))
            let ready = mine.count == view.slipsEach && mine.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            Button(L("fishbowl.fill.send")) {
                typing = false
                PartyFX.sound("pop")
                PartyFX.tap()
                send(.fill(mine))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.fishbowl.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("fishbowl-send")
            PartyNote(L("fishbowl.fill.secret"))
        } else {
            HStack(spacing: 14) {
                StickerIcon(name: PartyGame.fishbowl.icon, size: stage ? 110 : 76)
                PartyHeadline(
                    L("fishbowl.filling"),
                    detail: L("fishbowl.filling.detail", ["n": String(view.filledCount), "of": String(view.members.count)])
                )
            }
            if !view.myWords.isEmpty {
                PartySection(L("fishbowl.mine"))
                slipChips(view.myWords)
            }
            if stage {
                teamColumns
                cue(L("fishbowl.cue.fill"), glyph: "phone")
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    /// Fills the slips from the built-in list. Tapping again brings new ones.
    private func autofill() {
        let ideas = view.ideas
        let each = max(1, min(view.slipsEach, slips.count))
        guard !ideas.isEmpty else { return }
        let pages = max(1, ideas.count / each)
        let start = (ideaPage % pages) * each
        for index in 0..<each {
            slips[index] = ideas[(start + index) % ideas.count]
        }
        ideaPage += 1
        typing = false
        PartyFX.sound("flip")
        PartyFX.tap()
    }

    private func slipChips(_ words: [String], big: Bool = false) -> some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(words.enumerated()), id: \.offset) { item in
                Text(item.element)
                    .font(Theme.rounded(big ? 16 : 13, .heavy))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .stickerCapsule(Theme.paper, depth: 2, line: 2)
            }
        }
    }

    // MARK: Between turns

    /// The Host explains the new round's rule in one line, at the start of every round.
    private var roundLine: String? {
        HostSays(
            "fishbowl.round\(view.round)",
            ["name": view.giver, "team": view.turnTeam.title],
            salt: String(view.round) + "-" + String(view.turnNumber) + view.giver
        )
    }

    @ViewBuilder
    private var readyStage: some View {
        if stage {
            stageReady
        } else {
            if view.fresh {
                roundCard(big: true)
                HostLine(text: roundLine)
            }
            if let recap = view.recap {
                recapCard(recap)
                if !view.fresh {
                    HostLine(text: hostLine(recap))
                }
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
                    Text(giverDetail)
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
                if let mine = view.myTeam {
                    cue(L(mine == view.turnTeam ? "fishbowl.cue.guessNext" : "fishbowl.cue.watchNext", ["name": view.giver]))
                } else {
                    cue(L("fishbowl.cue.stage", ["name": view.giver]), glyph: "phone")
                }
                PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
            }
        }
    }

    private var giverDetail: String {
        if view.bonus > 0 {
            return L("fishbowl.you.up.bonus", ["team": view.turnTeam.title, "n": String(view.bonus)])
        }
        return L("fishbowl.you.up.detail", ["team": view.turnTeam.title, "n": String(view.timeLimit)])
    }

    /// Between turns on a TV: the round and the Host on the left, the room on the right.
    @ViewBuilder
    private var stageReady: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                if view.fresh {
                    roundCard(big: true)
                    HostLine(text: roundLine)
                }
                if let recap = view.recap {
                    recapCard(recap)
                    if !view.fresh {
                        HostLine(text: hostLine(recap))
                    }
                }
                if !view.fresh {
                    roundCard(big: false)
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
            VStack(alignment: .leading, spacing: 10) {
                stageScores
                upNext
                nextUpList
            }
            .frame(width: 270)
        }
        cue(L("fishbowl.cue.stage", ["name": view.giver]), glyph: "phone")
    }

    /// The round's rule. Big at the start of a round, small as a reminder after that.
    private func roundCard(big: Bool) -> some View {
        VStack(alignment: big ? .center : .leading, spacing: big ? 8 : 4) {
            HStack(spacing: 8) {
                Text(L("fishbowl.round.kicker", ["n": String(view.round), "of": String(view.rounds)]))
                    .font(Theme.rounded(big ? 14 : 12, .black))
                    .opacity(0.6)
                if view.worth > 1 {
                    doubleTag
                }
            }
            Text(L("fishbowl.round\(view.round).title"))
                .font(Theme.rounded(big ? 44 : 24, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(L("fishbowl.round\(view.round).rule"))
                .font(Theme.rounded(big ? 17 : 14, .bold))
                .fixedSize(horizontal: false, vertical: true)
            if big && view.bonus > 0 {
                Text(L("fishbowl.carry", ["name": view.giver, "n": String(view.bonus)]))
                    .font(Theme.rounded(15, .black))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .stickerCapsule(view.turnTeam.color)
                    .padding(.top, 4)
            }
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
        .partyPop(slam: big)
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
        if recap.worth > 1 && !recap.words.isEmpty {
            return L("fishbowl.recap.points", ["name": recap.giver, "n": String(recap.words.count), "points": String(recap.words.count * recap.worth)])
        }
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
                .font(Theme.rounded(stage ? 26 : 24, .black))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Label(L("fishbowl.upNext.team", ["team": view.turnTeam.title]), glyph: view.turnTeam.symbol)
                .font(Theme.rounded(14, .heavy))
            if view.bonus > 0 {
                Text(L("fishbowl.upNext.bonus", ["n": String(view.bonus)]))
                    .font(Theme.rounded(14, .black))
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(view.turnTeam.color, radius: 22, depth: 5)
        .padding(.bottom, 5)
    }

    /// The next few clue givers, so everyone knows who's on deck.
    @ViewBuilder
    private var nextUpList: some View {
        if !view.nextUp.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("fishbowl.nextUp").uppercased())
                    .font(Theme.rounded(12, .black))
                    .foregroundStyle(Theme.muted)
                FlowLayout(spacing: 6) {
                    ForEach(Array(view.nextUp.enumerated()), id: \.offset) { item in
                        HStack(spacing: 4) {
                            Glyph(item.element.team.symbol, size: 13)
                            Text(item.element.name)
                                .font(Theme.rounded(14, .heavy))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .stickerCapsule(item.element.team.color, depth: 2, line: 2)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("fishbowl-next-up")
        }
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

    /// The two team scores on a TV, stacked and big.
    private var stageScores: some View {
        VStack(spacing: 8) {
            ForEach(FishbowlRules.Team.allCases, id: \.rawValue) { team in
                let points = score(team)
                let up = view.turnTeam == team
                HStack(spacing: 10) {
                    StickerIcon(name: team.sticker, size: 40)
                    Text(team.title)
                        .font(Theme.rounded(19, .black))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text(String(points))
                        .font(Theme.rounded(40, .black))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: points)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .sticker(team.color.opacity(up ? 1 : 0.5), radius: 18, depth: up ? 5 : 2)
                .padding(.bottom, 3)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("fishbowl-scores")
    }

    /// How much of the bowl is left this round, as a bar.
    private var bowlMeter: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("fishbowl.left", ["n": String(view.left)]))
                .font(Theme.rounded(stage ? 17 : 14, .heavy))
            GeometryReader { box in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surface2)
                    Capsule()
                        .fill(Theme.gold)
                        .frame(width: box.size.width * CGFloat(view.total > 0 ? Double(view.left) / Double(view.total) : 0))
                }
            }
            .frame(height: 12)
            .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
            .animation(.easeOut(duration: 0.3), value: view.left)
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
    }

    /// The round's rule, short, for while the clock is running.
    private var ruleLine: some View {
        HStack(spacing: 8) {
            Text(L("fishbowl.round\(view.round).title").uppercased())
                .font(Theme.rounded(stage ? 16 : 13, .black))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Theme.gold))
            Text(L("fishbowl.round\(view.round).short"))
                .font(Theme.rounded(stage ? 19 : 15, .heavy))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if view.worth > 1 {
                doubleTag
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("fishbowl-rule")
    }

    // MARK: A turn

    @ViewBuilder
    private var turnStage: some View {
        if view.isGiver {
            giverStage
        } else if stage {
            stageTurn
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
        if view.timeLimit > 0 && !view.paused {
            PartyClockBar(limit: view.timeLimit, startedAt: startedAt)
        }
        ZStack {
            if let word = view.word {
                wordCard(word)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.35, dampingFraction: 0.72), value: view.draw)
        let waiting = answered == view.draw
        HStack(spacing: 12) {
            Button {
                PartyFX.sound("skip")
                answered = view.draw
                send(.skip(view.draw))
            } label: {
                Label(L("fishbowl.skip"), glyph: "undo")
            }
            .buttonStyle(BigButtonStyle.plain)
            .accessibilityIdentifier("fishbowl-skip")
            Button {
                PartyFX.sound("ding")
                PartyFX.tap()
                answered = view.draw
                send(.got(view.draw))
            } label: {
                Label(L(waiting ? "fishbowl.got.sent" : "fishbowl.got"), glyph: "check")
            }
            .buttonStyle(BigButtonStyle.color(view.turnTeam.color))
            .accessibilityIdentifier("fishbowl-got")
        }
        .opacity(waiting ? 0.55 : 1)
        .disabled(waiting)
        .task(id: answered) {
            // If the next slip has not come after a few seconds, the buttons wake up again.
            guard let mine = answered else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled && answered == mine {
                answered = nil
            }
        }
        ruleLine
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

    /// The countdown in the clue giver's team color: who's giving clues, the seconds, the haul.
    private func countdownCard(big: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let left = view.paused ? view.timeLimit : secondsLeft(at: timeline.date)
            VStack(spacing: 4) {
                Label(L("fishbowl.watch.giving", ["name": view.giver]), glyph: view.turnTeam.symbol)
                    .font(Theme.rounded(big ? 22 : 17, .heavy))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(String(left))
                    .font(Theme.rounded(big ? 150 : 86, .black))
                    .monospacedDigit()
                    .foregroundStyle(left <= 5 ? Theme.gold : Color.white)
                    .hardShadow(big ? 6 : 4)
                Text(L("fishbowl.watch.got", ["n": String(view.gotThisTurn)]))
                    .font(Theme.rounded(big ? 20 : 15, .heavy))
                    .opacity(0.9)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: view.gotThisTurn)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(20)
            .sticker(view.turnTeam.color, radius: 26, depth: 6)
            .padding(.bottom, 6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("fishbowl-watch")
    }

    @ViewBuilder
    private var watchStage: some View {
        countdownCard(big: false)
        if view.paused {
            // The clue giver's phone dropped out: nothing is lost, the turn waits for it.
            PartyPill(text: L("fishbowl.paused", ["name": view.giver]), color: Theme.danger)
                .accessibilityIdentifier("fishbowl-paused")
            PartyNote(L("fishbowl.paused.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
        ruleLine
        if let mine = view.myTeam {
            PartyPill(
                text: L(mine == view.turnTeam ? "fishbowl.guessing" : "fishbowl.watching"),
                color: mine == view.turnTeam ? view.turnTeam.color : Theme.surface2
            )
        }
        scoreStrip
        bowlMeter
    }

    /// A turn on a TV: a giant clock, the round's rule, the scores, the bowl, and who's on deck.
    @ViewBuilder
    private var stageTurn: some View {
        ruleLine
        HStack(alignment: .top, spacing: 14) {
            countdownCard(big: true)
            VStack(alignment: .leading, spacing: 12) {
                stageScores
                bowlMeter
                nextUpList
            }
            .frame(width: 270)
        }
        cue(L("fishbowl.cue.shout", ["team": view.turnTeam.title]), glyph: "mic")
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
