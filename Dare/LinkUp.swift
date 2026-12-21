import SwiftUI

// Code Words (Link Up in the code): two teams, Sun and Moon, and a board of twenty words.
// Each team's captain sees which words belong to whom and gives a one-word clue and a number.
// Teammates flip words, and a bigger team has to agree on each one. The Gold word flips one of
// your words for free. The Devil word loses the game on the spot. Captains and guessers play
// against a clock, unless the host turns it off.

final class LinksRules: PartyRules {
    enum Team: Int, Codable {
        case sun = 0, moon = 1
        var other: Team { self == .sun ? .moon : .sun }
    }

    enum Tile: String, Codable {
        case sun, moon, plain, gold, devil

        static func of(_ team: Team) -> Tile {
            team == .sun ? .sun : .moon
        }
    }

    enum Phase: String, Codable {
        case teams, clue, guess, over
    }

    /// How a turn ended.
    enum TurnEnd: String, Codable {
        /// Flipped a word that was nobody's.
        case plain
        /// Flipped the other team's word.
        case theirs
        /// Found a word with the last flip the clue allowed.
        case used
        /// The team chose to stop.
        case stopped
        /// The clock ran out, for the clue or for the guessing.
        case time
        /// The host skipped a team with nobody here to flip.
        case skipped
    }

    /// The turn that just ended: the note on the board and the host's comment come from it.
    struct Recap: Codable, Equatable {
        /// Which turn of the board it was, from 1.
        var number: Int
        var team: Team
        var captain: String
        /// Nil when the captain ran out of time before giving one.
        var clue: String?
        var count: Int
        /// The team's own words found on the turn, the Gold word's free one included.
        var found: Int
        var end: TurnEnd
        /// The word whose flip ended the turn.
        var word: String?
    }

    struct Card: Codable, Equatable, Identifiable {
        let index: Int
        let word: String
        /// What the word is. Only filled in once it is flipped, or for a captain.
        var tile: Tile?
        var flipped: Bool
        var id: Int { index }
    }

    struct Member: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let team: Team
        let captain: Bool
        var id: Int { seat }
    }

    /// One guesser's pick: the word they want the team to flip.
    struct Pick: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        /// The word's place on the board.
        let index: Int
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var turn: Team
        var members: [Member]
        var cards: [Card]
        /// Words still to find: [Sun, Moon].
        var left: [Int]
        /// Words each team had to find on this board: [Sun, Moon].
        var total: [Int]
        var clue: String?
        var count: Int
        var guessesLeft: Int
        var flippedThisTurn: Int
        /// The team's own words found so far this turn.
        var foundThisTurn: Int
        var winner: Team?
        var devilHit: Bool
        /// The winners were three or more words behind at some point.
        var comeback: Bool
        /// Both teams are down to their last words: a wrong word now loses.
        var suddenDeath: Bool
        /// The game ended on a wrong word in sudden death.
        var lostSudden: Bool
        /// The host ended the board early: the team with fewer words left won.
        var early: Bool?
        var lastFlip: String?
        /// The word the Gold word flipped for free, until the next flip.
        var lastFree: String?
        /// The turn that just ended, until the next one ends.
        var recap: Recap?
        /// One phone: the turn just changed and the table sees why before the phone goes to the captain.
        var handoff: Bool
        /// Players on the team whose turn it is who are here and may flip.
        var guessersHere: Int
        /// A clue is due and nobody on the team whose turn it is is here to give one.
        var teamGone: Bool?
        var waitingFor: [String]
        var games: [Int]
        /// Who captains the next board, [Sun, Moon]. Captains swap every game.
        var nextCaptains: [String]
        /// The host's clock switch.
        var timers: Bool
        /// Where the game is. A clock that ran out for an earlier step is ignored.
        var step: Int
        /// Seconds on the clock for this step (0 for no clock), and which clock it is.
        var timeLimit: Int
        var clock: Int
        // This seat only.
        var seat: Int
        var myTeam: Team?
        var captain: Bool
        /// Held the key earlier on this board, so they let their teammates flip.
        var sawKey: Bool
        var canClue: Bool
        var canGuess: Bool
        /// What the guessers have picked so far. Only the team on turn and the table see it.
        var picks: [Pick]?
        /// Picks a word needs before it flips. Nil or 1 means one pick is enough.
        var picksNeeded: Int?
    }

    enum Action: Codable, Equatable {
        case shuffle
        case start
        case clue(String, Int)
        /// A guesser wants this word. It flips once enough of the team want it too.
        case pick(Int)
        /// A guesser takes their pick back.
        case takeBack
        case endTurn
        case again
        case skipWaiting
        /// One phone: the table has seen how the turn ended. The phone goes to the next captain.
        case ready
        /// Host, before a board: the clocks on or off.
        case timers(Bool)
        /// Host: the clock for this step ran out. The turn passes.
        case timeUp(step: Int, clock: Int)
        /// Host: more time. `seconds` is what the new clock starts from.
        case moreTime(step: Int, clock: Int, seconds: Int)
    }

    /// Why a clue cannot be sent.
    enum ClueProblem: Equatable {
        case empty
        case long
        /// Too close to this word on the board.
        case close(String)
    }

    static let boardSize = 20
    static let maxClue = 24
    /// Seconds for a captain to give a clue, and for the team to guess.
    static let clueSeconds = 90
    static let guessSeconds = 60
    /// What the host's "more time" button adds.
    static let extraSeconds = 30
    static let maxSeconds = 300
    /// Words behind that make winning a comeback.
    static let comebackGap = 3
    /// Sudden death starts once both teams have this many words left or fewer.
    static let suddenDeathAt = 2

    let game = PartyGame.links
    let players: [String]
    /// One phone passed around: turns pause on the table before the phone moves on, and nothing is timed.
    let onePhone: Bool
    private let words: [String]
    private(set) var teams: [Team]
    /// Index into each team's members of its captain.
    private var captainTurn = [0, 0]
    private(set) var phase = Phase.teams
    private(set) var turn = Team.sun
    private var starter = Team.sun
    private(set) var board: [String] = []
    private(set) var key: [Tile] = []
    private(set) var flipped: [Bool] = []
    private var clue: String?
    private var count = 0
    private(set) var guessesLeft = 0
    private var flippedThisTurn = 0
    private var foundThisTurn = 0
    private(set) var winner: Team?
    private var devilHit = false
    private(set) var lostSudden = false
    /// The host ended the board before anyone found every word.
    private(set) var endedEarly = false
    /// The word each guesser wants to flip, by seat. Empty again after every flip.
    private var picks: [Int: Int] = [:]
    private var lastFlip: String?
    private var lastFree: String?
    private(set) var handoff = false
    private var wins = [0, 0]
    private var away: Set<Int> = []
    /// The host's switch: captains and guessers play against the clock.
    private(set) var timers = PartyTimer.pace > 0
    /// Which clock is running. Bumped whenever one starts, so every screen restarts its bar.
    private(set) var clock = 0
    private var limit = 0
    /// Turns on this board so far, from 1 once it starts.
    private(set) var turns = 0
    private(set) var recap: Recap?
    /// Everyone who has been a captain on this board, and so has seen the key.
    private(set) var keyHolders: Set<Int> = []
    /// The most words each team has been behind on this board.
    private var worst = [0, 0]

    init?(players: [String], words: [String], onePhone: Bool = false) {
        let unique = Array(Set(words.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }))
        guard players.count >= PartyGame.links.minPlayers, unique.count >= LinksRules.boardSize else { return nil }
        self.players = players
        self.onePhone = onePhone
        self.words = unique
        self.teams = players.indices.map { $0 % 2 == 0 ? .sun : .moon }
        deal()
    }

    private var seats: Range<Int> { 0..<players.count }

    func members(of team: Team) -> [Int] {
        seats.filter { teams[$0] == team }
    }

    func captain(of team: Team) -> Int {
        let list = members(of: team)
        guard !list.isEmpty else { return 0 }
        return list[captainTurn[team.rawValue] % list.count]
    }

    /// Who captains this team on the next board.
    private func nextCaptain(of team: Team) -> String {
        let list = members(of: team)
        guard !list.isEmpty else { return "" }
        return players[list[(captainTurn[team.rawValue] + 1) % list.count]]
    }

    /// Who on the team on turn may flip: everyone here but the captain. Someone who held the key
    /// earlier on this board sits out too, unless there is nobody else here to flip.
    private var guessers: [Int] {
        let here = members(of: turn).filter { $0 != captain(of: turn) && !away.contains($0) }
        let fresh = here.filter { !keyHolders.contains($0) }
        return fresh.isEmpty ? here : fresh
    }

    /// Picks a word needs to flip: more than half of the guessers who are here, so the fastest
    /// thumb never decides for a big team. With one or two guessers, one pick is enough.
    private var picksNeeded: Int {
        let here = guessers.count
        return onePhone || here <= 2 ? 1 : here / 2 + 1
    }

    private func pickCount(_ index: Int) -> Int {
        picks.values.filter { $0 == index }.count
    }

    /// A phone left or came back while the team was picking. Picks from anyone who may not flip now
    /// are dropped, and if more than half of those left already agree on a word, it flips.
    private func recountPicks() {
        guard phase == .guess, !picks.isEmpty else { return }
        let here = guessers
        picks = picks.filter { here.contains($0.key) }
        if let index = picks.values.first(where: { pickCount($0) * 2 > here.count }) {
            flip(index)
        } else if picksNeeded == 1 {
            // One pick flips a word now, so the old ones must not linger as if they still counted.
            picks = [:]
        }
    }

    /// The team on turn never waits on a captain whose phone has gone: the next teammate takes over.
    /// True when the captain changed.
    @discardableResult
    private func skipAwayCaptain() -> Bool {
        let before = captain(of: turn)
        var tries = members(of: turn).count
        while tries > 0 && away.contains(captain(of: turn)) {
            captainTurn[turn.rawValue] += 1
            tries -= 1
        }
        return captain(of: turn) != before
    }

    /// Both captains can see the key now. Remember them, so they never flip for their team later.
    private func noteCaptains() {
        for team in [Team.sun, Team.moon] where !members(of: team).isEmpty {
            keyHolders.insert(captain(of: team))
        }
    }

    private func deal() {
        board = Array(words.shuffled().prefix(LinksRules.boardSize))
        PartyMemory.remember(.links, board)
        var tiles = Array(repeating: Tile.of(starter), count: 7)
        tiles += Array(repeating: Tile.of(starter.other), count: 6)
        tiles += Array(repeating: Tile.plain, count: 5)
        tiles += [.gold, .devil]
        key = tiles.shuffled()
        flipped = Array(repeating: false, count: board.count)
        turn = starter
        clue = nil
        count = 0
        guessesLeft = 0
        flippedThisTurn = 0
        foundThisTurn = 0
        winner = nil
        devilHit = false
        lostSudden = false
        endedEarly = false
        picks = [:]
        lastFlip = nil
        lastFree = nil
        handoff = false
        turns = 0
        recap = nil
        keyHolders = []
        worst = [0, 0]
        limit = 0
    }

    func left(_ team: Team) -> Int {
        key.indices.filter { key[$0] == Tile.of(team) && !flipped[$0] }.count
    }

    /// Both teams down to their last couple of words: the next wrong word loses the game.
    var suddenDeath: Bool {
        (phase == .clue || phase == .guess)
            && left(.sun) <= LinksRules.suddenDeathAt && left(.moon) <= LinksRules.suddenDeathAt
    }

    // MARK: Clock

    /// Clocks run on everyone's phones, not on one phone passed around, and only when the host wants them.
    private var timed: Bool {
        timers && !onePhone
    }

    /// Where the game is: the turn, and whether the clue is in.
    var step: Int {
        turns * 10 + (phase == .guess ? 1 : 0)
    }

    /// Seconds on the clock right now. Zero for no clock.
    var timeLimit: Int {
        guard timed, !handoff, phase == .clue || phase == .guess else { return 0 }
        return limit
    }

    private func startClock(_ seconds: Int) {
        clock += 1
        limit = PartyTimer.always(seconds)
    }

    // MARK: Seats

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        return phase == .clue && !handoff && seat == captain(of: turn)
    }

    /// On one phone: what the captain is being handed the phone for.
    func stepTitle(for seat: Int) -> String {
        guard phase == .clue, !handoff, seat == captain(of: turn) else { return "" }
        return L("links.step.clue", ["team": turn.title])
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
            if phase == .clue && skipAwayCaptain() {
                // A new captain gets a fresh clock.
                noteCaptains()
                startClock(LinksRules.clueSeconds)
            }
        } else {
            away.remove(seat)
        }
        recountPicks()
    }

    private func canGuess(_ seat: Int) -> Bool {
        guard phase == .guess else { return false }
        if seat == PartySeat.table { return true }
        return seats.contains(seat) && guessers.contains(seat)
    }

    // MARK: Actions

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case .shuffle:
            guard host, phase == .teams else { return }
            // Shuffle while keeping the teams even.
            let order = Array(seats).shuffled()
            for (position, player) in order.enumerated() {
                teams[player] = position % 2 == 0 ? .sun : .moon
            }
            captainTurn = [0, 0]
        case .start:
            guard host, phase == .teams else { return }
            phase = .clue
            turns = 1
            skipAwayCaptain()
            noteCaptains()
            startClock(LinksRules.clueSeconds)
        case let .clue(raw, number):
            guard phase == .clue, !handoff,
                  seat == captain(of: turn) || (seat == PartySeat.table && away.contains(captain(of: turn))) else { return }
            let word = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard LinksRules.isFair(word, board: board), (1...9).contains(number) else { return }
            clue = String(word.prefix(LinksRules.maxClue))
            count = number
            guessesLeft = number + 1
            flippedThisTurn = 0
            foundThisTurn = 0
            picks = [:]
            lastFlip = nil
            lastFree = nil
            phase = .guess
            startClock(LinksRules.guessSeconds)
        case let .pick(index):
            guard canGuess(seat), board.indices.contains(index), !flipped[index] else { return }
            guard seat != PartySeat.table, picksNeeded > 1 else {
                flip(index)
                return
            }
            // Picking another word moves the pick there.
            picks[seat] = index
            if pickCount(index) >= picksNeeded {
                flip(index)
            }
        case .takeBack:
            guard phase == .guess else { return }
            picks[seat] = nil
        case .endTurn:
            // The host may also skip a team that has nobody here to flip, or nobody here to give a clue.
            if phase == .clue {
                guard host, !handoff, away.contains(captain(of: turn)) else { return }
            } else {
                guard phase == .guess, host || (canGuess(seat) && flippedThisTurn > 0) else { return }
            }
            lastFlip = nil
            lastFree = nil
            endTurn(flippedThisTurn > 0 ? .stopped : .skipped, word: nil)
        case .again:
            guard host, phase == .over else { return }
            starter = starter.other
            // New captains every board.
            captainTurn[0] += 1
            captainTurn[1] += 1
            deal()
            // Back to the teams, so the group can shuffle before the next board.
            phase = .teams
        case .skipWaiting:
            // The captain's phone is gone, or they are stuck: the next teammate becomes captain.
            guard host, phase == .clue else { return }
            captainTurn[turn.rawValue] += 1
            skipAwayCaptain()
            noteCaptains()
            startClock(LinksRules.clueSeconds)
        case .ready:
            guard host, handoff else { return }
            handoff = false
            startClock(LinksRules.clueSeconds)
        case let .timers(on):
            guard host, phase == .teams else { return }
            timers = on
        case let .timeUp(at, which):
            guard host, timed, !handoff, at == step, which == clock, phase == .clue || phase == .guess else { return }
            // Out of time: no clue, or no more flips. The other team goes.
            lastFlip = nil
            lastFree = nil
            endTurn(.time, word: nil)
        case let .moreTime(at, which, seconds):
            guard host, timed, !handoff, at == step, which == clock, phase == .clue || phase == .guess else { return }
            startClock(min(max(seconds, LinksRules.extraSeconds), LinksRules.maxSeconds))
        }
    }

    /// A clue is one word (or a short phrase) that is not on the board and not too close to a word on it.
    static func isFair(_ word: String, board: [String]) -> Bool {
        problem(with: word, board: board) == nil
    }

    /// What is wrong with a clue, if anything. Japan is fine next to Pan; Sun is not fine next to Sunflower.
    static func problem(with word: String, board: [String]) -> ClueProblem? {
        let cleaned = word.trimmingCharacters(in: .whitespacesAndNewlines)
        let mine = parts(cleaned)
        guard !mine.isEmpty else { return .empty }
        guard cleaned.count <= maxClue else { return .long }
        for tile in board {
            let theirs = parts(tile)
            if mine.contains(where: { part in theirs.contains { tooClose(part, $0) } }) {
                return .close(tile)
            }
        }
        return nil
    }

    /// The words in a clue or a tile, lowercased, split on spaces, hyphens and other marks.
    private static func parts(_ text: String) -> [String] {
        text.lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    /// The same word, a plural of it, or one starting with the other (when the shorter has three letters or more).
    private static func tooClose(_ one: String, _ two: String) -> Bool {
        if one == two || one == two + "s" || one == two + "es" || two == one + "s" || two == one + "es" {
            return true
        }
        return min(one.count, two.count) >= 3 && (one.hasPrefix(two) || two.hasPrefix(one))
    }

    private func flip(_ index: Int) {
        // Decided before this word turns over: a right word can start sudden death, not end it.
        let sudden = suddenDeath
        flipped[index] = true
        // Every word starts from no picks.
        picks = [:]
        flippedThisTurn += 1
        lastFlip = board[index]
        lastFree = nil
        let tile = key[index]
        if tile == .gold, let free = key.indices.filter({ key[$0] == Tile.of(turn) && !flipped[$0] }).randomElement() {
            // A free word for the team that found it, and the turn goes on.
            flipped[free] = true
            lastFree = board[free]
            foundThisTurn += 1
        }
        if tile == Tile.of(turn) {
            foundThisTurn += 1
        }
        trackLead()
        switch tile {
        case .devil:
            devilHit = true
            finish(turn.other)
        case .gold:
            if left(turn) == 0 {
                finish(turn)
            }
        case .plain:
            if sudden {
                lostSudden = true
                finish(turn.other)
            } else {
                endTurn(.plain, word: board[index])
            }
        default:
            if tile == Tile.of(turn) {
                if left(turn) == 0 {
                    finish(turn)
                    return
                }
                guessesLeft -= 1
                if guessesLeft <= 0 {
                    endTurn(.used, word: board[index])
                }
            } else {
                if left(turn.other) == 0 {
                    finish(turn.other)
                } else if sudden {
                    lostSudden = true
                    finish(turn.other)
                } else {
                    endTurn(.theirs, word: board[index])
                }
            }
        }
    }

    /// Remembers how far behind each team has been, for the comeback at the end.
    private func trackLead() {
        for team in [Team.sun, Team.moon] {
            worst[team.rawValue] = max(worst[team.rawValue], left(team) - left(team.other))
        }
    }

    private func endTurn(_ how: TurnEnd, word: String?) {
        recap = Recap(
            number: turns,
            team: turn,
            captain: players[captain(of: turn)],
            clue: clue,
            count: count,
            found: foundThisTurn,
            end: how,
            word: word
        )
        picks = [:]
        turn = turn.other
        clue = nil
        count = 0
        guessesLeft = 0
        flippedThisTurn = 0
        foundThisTurn = 0
        phase = .clue
        turns += 1
        // On one phone the table sees how the turn ended before the phone goes to the captain.
        handoff = onePhone
        skipAwayCaptain()
        noteCaptains()
        startClock(LinksRules.clueSeconds)
    }

    private func finish(_ team: Team) {
        winner = team
        wins[team.rawValue] += 1
        handoff = false
        phase = .over
    }

    /// The host can end the board once it has started, until someone wins it.
    var canFinish: Bool {
        phase == .clue || phase == .guess
    }

    /// Ends the board now. The team with fewer words left to find wins, and it counts in the games
    /// won tonight. The turn in progress just stops: its clue is dropped, and words already flipped stay.
    func finishNow() {
        guard canFinish else { return }
        let sun = left(.sun)
        let moon = left(.moon)
        let team: Team
        if sun != moon {
            team = sun < moon ? .sun : .moon
        } else {
            // Equal words left. The final screen always names one winning team (it has no draw),
            // so the closest fair call is the team that found more words. The team that started had
            // one more word to find, so with the same number left it has found one more and wins.
            let foundSun = key.filter { $0 == .sun }.count - sun
            let foundMoon = key.filter { $0 == .moon }.count - moon
            team = foundSun == foundMoon ? starter : (foundSun > foundMoon ? .sun : .moon)
        }
        clue = nil
        count = 0
        guessesLeft = 0
        flippedThisTurn = 0
        foundThisTurn = 0
        picks = [:]
        lastFlip = nil
        lastFree = nil
        endedEarly = true
        // Stops every clock still running, so a late time up is ignored.
        clock += 1
        limit = 0
        finish(team)
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let player = seats.contains(seat)
        let myTeam: Team? = player ? teams[seat] : nil
        let isCaptain = player && (seat == captain(of: .sun) || seat == captain(of: .moon))
        let showKey = isCaptain || phase == .over
        let cards = board.indices.map { index in
            Card(index: index, word: board[index], tile: showKey || flipped[index] ? key[index] : nil, flipped: flipped[index])
        }
        let list = seats.map { index in
            Member(seat: index, name: players[index], team: teams[index], captain: index == captain(of: teams[index]))
        }
        // The other team does not get to watch the picks come in.
        let seesPicks = phase == .guess && (!player || teams[seat] == turn)
        let picked = picks.sorted { $0.key < $1.key }.map { Pick(seat: $0.key, name: players[$0.key], index: $0.value) }
        let cameBack = phase == .over && winner.map { worst[$0.rawValue] >= LinksRules.comebackGap } == true
        return View(
            phase: phase,
            turn: turn,
            members: list,
            cards: cards,
            left: [left(.sun), left(.moon)],
            total: [key.filter { $0 == .sun }.count, key.filter { $0 == .moon }.count],
            clue: clue,
            count: count,
            guessesLeft: guessesLeft,
            flippedThisTurn: flippedThisTurn,
            foundThisTurn: foundThisTurn,
            winner: winner,
            devilHit: devilHit,
            comeback: cameBack,
            suddenDeath: suddenDeath,
            lostSudden: lostSudden,
            early: endedEarly,
            lastFlip: lastFlip,
            lastFree: lastFree,
            recap: recap,
            handoff: handoff,
            guessersHere: guessers.count,
            teamGone: phase == .clue && !handoff && away.contains(captain(of: turn)),
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            games: wins,
            nextCaptains: [nextCaptain(of: .sun), nextCaptain(of: .moon)],
            timers: timed,
            step: step,
            timeLimit: timeLimit,
            clock: clock,
            seat: seat,
            myTeam: myTeam,
            captain: isCaptain,
            sawKey: player && !isCaptain && keyHolders.contains(seat),
            canClue: phase == .clue && !handoff && player && seat == captain(of: turn),
            canGuess: canGuess(seat),
            picks: seesPicks ? picked : nil,
            picksNeeded: phase == .guess ? picksNeeded : nil
        )
    }

    static func bot(_ view: View) -> Action? {
        if view.canClue {
            let options = ["Signal", "Spark", "Orbit", "Velvet", "Thunder", "Puzzle", "Lantern", "Breeze", "Marble"]
            let board = view.cards.map(\.word)
            guard let word = options.first(where: { isFair($0, board: board) }) else { return nil }
            return .clue(word, 2)
        }
        if view.canGuess {
            if view.flippedThisTurn > 0 && Int.random(in: 0..<3) == 0 {
                return .endTurn
            }
            // A bigger team has to agree, so go with the word most teammates want.
            let picks = view.picks ?? []
            if (view.picksNeeded ?? 1) > 1, !picks.isEmpty {
                let counts = Dictionary(grouping: picks, by: { $0.index }).mapValues { $0.count }
                let most = counts.values.max() ?? 0
                guard let top = counts.filter({ $0.value == most }).map({ $0.key }).min() else { return nil }
                let mine = picks.first { $0.seat == view.seat }?.index
                return mine == top ? nil : .pick(top)
            }
            return view.cards.filter { !$0.flipped }.randomElement().map { .pick($0.index) }
        }
        return nil
    }
}

// MARK: Screen

extension LinksRules.Team {
    var title: String { L(self == .sun ? "links.sun" : "links.moon") }
    var color: Color { self == .sun ? Color(hex: "#FF9F1C") : Color(hex: "#5B6CFF") }
    var symbol: String { self == .sun ? "sun" : "moon" }
}

struct LinksScreen: View {
    let view: LinksRules.View
    let ctx: PartyContext
    @Environment(\.partyOnTV) private var onTV
    /// On an iPad the board spreads out: five words to a row, bigger tiles and type.
    @Environment(\.padCanvas) private var pad
    @State private var clue = ""
    @State private var number = 2
    @State private var armed: Int?
    /// The word that just flipped, for a moment: it pops and glows so every eye finds it.
    @State private var landed: Int?
    /// When this screen's clock started. Each screen keeps its own, so phones never argue.
    @State private var startedAt = PartyClock.now()
    @FocusState private var typing: Bool

    /// What to do right now, in one line.
    private struct Now {
        let text: String
        let glyph: String
        let color: Color
        var dark = false
    }

    private func send(_ action: LinksRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// Five words to a row and bigger type on an iPad and on the big screen.
    private var wide: Bool {
        pad != nil || onTV
    }

    var body: some View {
        PartyPage(game: .links, kicker: kicker) {
            switch view.phase {
            case .teams: teams
            case .clue, .guess: board
            case .over: over
            }
        }
        .onChange(of: view.phase) { _, _ in
            armed = nil
        }
        .onChange(of: needsAgreement) { _, _ in
            // A tap means something else now, so a word lit up for the old way lets go.
            armed = nil
        }
        .onChange(of: view.clock, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .onChange(of: flippedCount) { before, now in
            guard now > before else { return }
            flipLanded()
        }
        .partyClock(key: clockKey, seconds: runsClock ? view.timeLimit : 0) {
            callTime()
        }
        .partySuspense(view.phase == .over ? "over\(view.games.reduce(0, +))" : nil, game: .links, title: L("links.suspense"), bad: view.devilHit || view.lostSudden)
    }

    private var kicker: String {
        guard view.phase == .clue || view.phase == .guess else { return PartyGame.links.title }
        return L("links.turn", ["team": view.turn.title])
    }

    /// The captain of the team on turn.
    private var captainName: String {
        view.members.first { $0.team == view.turn && $0.captain }?.name ?? ""
    }

    private var flippedCount: Int {
        view.cards.filter(\.flipped).count
    }

    /// Three or more guessers: a tap is this person's pick, and the word flips when most of the team agree.
    private var needsAgreement: Bool {
        view.phase == .guess && (view.picksNeeded ?? 1) > 1
    }

    /// Who has picked this word so far.
    private func picks(on index: Int) -> [LinksRules.Pick] {
        guard needsAgreement else { return [] }
        return (view.picks ?? []).filter { $0.index == index }
    }

    /// The word this phone's person has picked.
    private var myPick: Int? {
        guard needsAgreement else { return nil }
        return view.picks?.first { $0.seat == view.seat }?.index
    }

    // MARK: Clock

    /// A new key for every clock, so time added or a new step starts the countdown again.
    private var clockKey: String {
        "\(view.phase.rawValue)-\(view.step)-\(view.clock)"
    }

    /// Only the host's own phone calls time: never the TV, never one passed phone, never the UI walkthrough.
    private var runsClock: Bool {
        ctx.isHost && !ctx.pass && !onTV && !AppModel.isUITest && view.timeLimit > 0
    }

    private var showsClock: Bool {
        view.timeLimit > 0 && (view.phase == .clue || view.phase == .guess) && !view.handoff
    }

    private func callTime() {
        send(.timeUp(step: view.step, clock: view.clock))
    }

    /// The host gives the table a little longer: what is left on this screen's clock, plus some.
    private func addTime() {
        let left = max(0, Double(view.timeLimit) - PartyClock.now().timeIntervalSince(startedAt))
        PartyFX.play(.send)
        send(.moreTime(step: view.step, clock: view.clock, seconds: Int(left.rounded(.up)) + LinksRules.extraSeconds))
    }

    private var clockRow: some View {
        HStack(alignment: .top, spacing: 10) {
            PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: view.turn.color)
            if ctx.isHost && !onTV {
                Button {
                    addTime()
                } label: {
                    Text(L("links.moreTime", ["n": String(LinksRules.extraSeconds)]))
                        .font(Theme.rounded(13, .black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .stickerCapsule(Theme.surface2)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("links-more-time")
            }
        }
    }

    // MARK: Flips

    /// A word just flipped: it pops on every screen, and the phones make the right noise.
    private func flipLanded() {
        // A teammate on another phone may have flipped the word this phone had picked.
        if let picked = armed, view.cards.contains(where: { $0.index == picked && $0.flipped }) {
            armed = nil
        }
        guard let word = view.lastFlip, let card = view.cards.first(where: { $0.word == word }) else { return }
        let index = card.index
        withAnimation(.spring(response: 0.32, dampingFraction: 0.5)) {
            landed = index
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (PartyFX.slow ? 1.2 : 0.2)) {
            withAnimation(.easeOut(duration: 0.3)) {
                if landed == index {
                    landed = nil
                }
            }
        }
        // The TV stays quiet, and the last word of a game gets its drumroll instead.
        guard !onTV else { return }
        guard view.phase != .over else {
            PartyFX.tap()
            return
        }
        switch card.tile {
        case .gold:
            PartyFX.sound("reveal")
            PartyFX.cheer()
        case .plain:
            PartyFX.sound("skip")
            PartyFX.tap()
        default:
            if view.phase == .clue && view.recap?.end == .theirs {
                // A word handed to the other team.
                PartyFX.play(.twist)
            } else {
                PartyFX.sound("ding")
                PartyFX.tap()
            }
        }
    }

    // MARK: Teams

    @ViewBuilder
    private var teams: some View {
        PartyHeadline(L("links.teams.title"), detail: L("links.teams.detail"))
        teamColumns
        if onTV {
            PartyNote(L("links.teams.tv"))
        } else if ctx.isHost {
            Button(L("links.start")) {
                send(.start)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.links.accent))
            .accessibilityIdentifier("links-start")
            Button(L("links.shuffle")) {
                send(.shuffle)
            }
            .buttonStyle(BigButtonStyle.plain)
            .accessibilityIdentifier("links-shuffle")
            if !ctx.pass {
                clockSwitch
            }
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The host's switch for the clocks. On by default; one phone passed around never has them.
    private var clockSwitch: some View {
        Toggle(isOn: Binding(get: { view.timers }, set: { on in send(.timers(on)) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("links.timers"))
                    .font(Theme.rounded(16, .heavy))
                Text(L("links.timers.detail", ["clue": String(LinksRules.clueSeconds), "guess": String(LinksRules.guessSeconds)]))
                    .font(Theme.rounded(12.5, .semibold))
                    .opacity(0.75)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(PartyGame.links.accent)
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .sticker(Theme.surface, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 4)
        .accessibilityIdentifier("links-timers")
    }

    private var teamColumns: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach([LinksRules.Team.sun, LinksRules.Team.moon], id: \.rawValue) { team in
                VStack(alignment: .leading, spacing: 8) {
                    Label(team.title, glyph: team.symbol)
                        .font(Theme.rounded(18, .black))
                    ForEach(view.members.filter { $0.team == team }) { member in
                        HStack(spacing: 6) {
                            Text(member.name)
                                .font(Theme.rounded(15, .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            if member.captain {
                                Text(L("links.captain"))
                                    .font(Theme.rounded(10, .black))
                                    .foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Theme.gold, in: Capsule())
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(14)
                .sticker(team.color, radius: 20, depth: 4)
                .padding(.bottom, 4)
            }
        }
    }

    // MARK: Board

    @ViewBuilder
    private var board: some View {
        scoreStrip
        nowLine
        if showsClock {
            clockRow
        }
        if view.handoff {
            // One phone: the table sees how the turn ended, then hands the phone to the next captain.
            PartyBanner(
                title: L("links.handoff", ["team": view.turn.title]),
                detail: turnNote ?? "",
                color: view.turn.color,
                icon: PartyGame.links.icon
            )
            HostLine(text: recapLine, delay: 0.4)
            if ctx.isHost {
                Button(L("links.passTo", ["name": captainName])) {
                    send(.ready)
                }
                .buttonStyle(BigButtonStyle.color(view.turn.color))
                .accessibilityIdentifier("links-pass")
            }
        } else if view.phase == .clue, let note = turnNote {
            // How the last turn went. The captain at work only gets the short version.
            if !view.canClue {
                HostLine(text: recapLine, delay: 0.4)
            }
            PartyPill(text: note, color: Theme.surface2)
        }
        if view.suddenDeath && !view.handoff {
            suddenDeathBar
        }
        clueStrip
        if view.captain {
            captainKey
        }
        grid
        if view.phase == .guess && !onTV, let free = view.lastFree {
            // Under the board, so the words never move while people tap.
            HostLine(text: HostSays("links.gold", ["word": free, "team": view.turn.title], salt: free), delay: 0.2)
        }
        if view.canClue {
            clueForm
        } else if view.teamGone == true && ctx.isHost && !onTV {
            // The whole team has left the table, on one phone or on everyone's: the other team goes.
            PartyNote(L("links.nobodyHere", ["team": view.turn.title]))
            Button(L("links.skipTurn", ["team": view.turn.title])) {
                send(.endTurn)
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("links-skip-team")
        } else if view.phase == .clue && !view.handoff && ctx.isHost && !ctx.pass && !onTV {
            // The captain's phone dropped, or they are stuck: someone else on the team gives the clue.
            Button(L("links.newCaptain")) {
                send(.skipWaiting)
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("links-new-captain")
        }
        if view.canGuess && !onTV && view.flippedThisTurn > 0 {
            Button(L("links.endTurn")) {
                send(.endTurn)
            }
            .buttonStyle(BigButtonStyle.plain)
            .accessibilityIdentifier("links-end-turn")
        }
        if view.phase == .guess && (view.guessersHere == 0 || (!view.timers && !view.canGuess)) && ctx.isHost && !ctx.pass && !onTV {
            // Nobody on this team may flip: the captain never flips, and everyone else has gone.
            // With the clocks off, the host can also move past a team that has stopped playing.
            if view.guessersHere == 0 {
                PartyNote(L("links.nobodyHere", ["team": view.turn.title]))
            }
            Button(L("links.skipTurn", ["team": view.turn.title])) {
                send(.endTurn)
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("links-skip-turn")
        }
    }

    /// What this screen's person should do right now: captain, guesser, the other team, or the table.
    private var now: Now? {
        let team = view.turn
        switch view.phase {
        case .clue:
            if view.handoff { return nil }
            if view.canClue {
                return Now(text: L("links.now.clue", ["team": team.title]), glyph: "lock", color: team.color)
            }
            if view.myTeam == nil {
                return Now(text: L("links.now.tableClue", ["name": captainName, "team": team.title]), glyph: "hourglass", color: team.color)
            }
            if view.myTeam == team {
                return Now(text: L("links.now.waitMine", ["name": captainName]), glyph: "hourglass", color: team.color)
            }
            return Now(text: L("links.now.waitTheirs", ["team": team.title]), glyph: "hourglass", color: Theme.surface2)
        case .guess:
            if view.canGuess {
                if onTV {
                    // The clue card in the team's color says it on the big screen, with room to spare for the board.
                    return nil
                }
                if needsAgreement {
                    let need = String(view.picksNeeded ?? 1)
                    if let mine = myPick, let card = view.cards.first(where: { $0.index == mine }) {
                        return Now(
                            text: L("links.now.picked", ["word": card.word, "n": String(picks(on: mine).count), "need": need]),
                            glyph: "tap",
                            color: Theme.gold,
                            dark: true
                        )
                    }
                    return Now(text: L("links.now.agree", ["need": need]), glyph: "tap", color: team.color)
                }
                if let armed = armed, let card = view.cards.first(where: { $0.index == armed }) {
                    return Now(text: L("links.now.again", ["word": card.word]), glyph: "tap", color: Theme.gold, dark: true)
                }
                if view.myTeam == nil {
                    // One phone on the table: the team on turn taps for itself.
                    return Now(text: L("links.now.tableTap", ["team": team.title]), glyph: "tap", color: team.color)
                }
                return Now(text: L("links.now.guess"), glyph: "tap", color: team.color)
            }
            if view.myTeam == team {
                if view.captain {
                    return Now(text: L("links.now.captainQuiet"), glyph: "eye-off", color: team.color)
                }
                if view.sawKey {
                    return Now(text: L("links.now.sawKey"), glyph: "eye-off", color: Theme.surface2)
                }
                return Now(text: L("links.now.tableGuess", ["team": team.title]), glyph: "people", color: team.color)
            }
            return Now(text: L("links.now.theirGuess", ["team": team.title]), glyph: "eye", color: Theme.surface2)
        default:
            return nil
        }
    }

    @ViewBuilder
    private var nowLine: some View {
        if let now = now {
            HStack(spacing: 10) {
                Glyph(now.glyph, size: wide ? 22 : 18)
                Text(now.text)
                    .font(Theme.rounded(wide ? 19 : 16, .black))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
            }
            .foregroundStyle(now.dark ? Theme.ink : Color.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .sticker(now.color, radius: 16, depth: 3, line: 2.5)
            .padding(.bottom, 3)
            .animation(.easeOut(duration: 0.15), value: now.text)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("links-now")
        }
    }

    private var scoreStrip: some View {
        HStack(spacing: 10) {
            ForEach([LinksRules.Team.sun, LinksRules.Team.moon], id: \.rawValue) { team in
                scorePlate(team)
            }
        }
    }

    /// One team's words still to find, with a dot for each word on the board, the found ones lit.
    private func scorePlate(_ team: LinksRules.Team) -> some View {
        let up = view.turn == team && view.phase != .over
        let left = view.left.indices.contains(team.rawValue) ? view.left[team.rawValue] : 0
        let total = view.total.indices.contains(team.rawValue) ? view.total[team.rawValue] : 0
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Glyph(team.symbol, size: wide ? 22 : 18)
                Text(team.title)
                    .font(Theme.rounded(wide ? 18 : 15, .black))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if view.myTeam == team {
                    tag(L("links.you"), fill: Color.white)
                }
                if up {
                    tag(L("links.upNow"), fill: Theme.gold)
                }
            }
            HStack(alignment: .center, spacing: 6) {
                Text(String(left))
                    .font(Theme.rounded(wide ? 34 : 26, .black))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(L("links.toFind"))
                    .font(Theme.rounded(wide ? 14 : 12, .heavy))
                    .lineLimit(1)
                    .opacity(0.85)
                Spacer(minLength: 4)
                // A dot for each of the team's words, lit once found.
                HStack(spacing: wide ? 4 : 3) {
                    ForEach(0..<max(total, 0), id: \.self) { index in
                        Circle()
                            .fill(index < total - left ? Color.white : Color.white.opacity(0.25))
                            .frame(width: wide ? 10 : 6, height: wide ? 10 : 6)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .sticker(team.color.opacity(up ? 1 : 0.4), radius: 16, depth: up ? 4 : 1)
        .scaleEffect(up ? 1 : 0.97)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: up)
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: left)
        .accessibilityElement(children: .combine)
    }

    /// Both teams are nearly there: one wrong word now loses.
    private var suddenDeathBar: some View {
        HStack(spacing: 10) {
            StickerIcon(name: "Icon-daredevil", size: wide ? 34 : 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(L("links.sudden"))
                    .font(Theme.rounded(wide ? 18 : 15, .black))
                Text(L("links.sudden.detail"))
                    .font(Theme.rounded(wide ? 14 : 12, .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .opacity(0.9)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .sticker(Theme.danger, radius: 16, depth: 3, line: 2.5)
        .partyPop()
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("links-sudden")
    }

    private func tag(_ text: String, fill: Color) -> some View {
        Text(text)
            .font(Theme.rounded(10, .black))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(fill, in: Capsule())
    }

    /// The clue for this turn, big, with its number and the flips left.
    @ViewBuilder
    private var clueStrip: some View {
        if view.phase == .guess, let clue = view.clue {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    Text(clue.uppercased())
                        .font(Theme.rounded(wide ? 34 : 26, .black))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityIdentifier("links-clue")
                    Text(String(view.count))
                        .font(Theme.rounded(wide ? 28 : 22, .black))
                        .foregroundStyle(Theme.ink)
                        .frame(width: wide ? 48 : 38, height: wide ? 48 : 38)
                        .background(Circle().fill(Theme.gold))
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
                    Spacer(minLength: 0)
                    Text(L("links.guessesLeft", ["n": String(view.guessesLeft)]))
                        .font(Theme.rounded(wide ? 15 : 12, .heavy))
                        .multilineTextAlignment(.trailing)
                        .opacity(0.9)
                }
                // Always one line here, so the board under it never jumps while people tap.
                Text(clueSubline)
                    .font(Theme.rounded(wide ? 15 : 13, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .opacity(0.92)
            }
            .foregroundStyle(.white)
            .padding(14)
            .sticker(view.turn.color, radius: 18, depth: 4)
            .partyPop()
            .padding(.bottom, 4)
        }
    }

    private var clueSubline: String {
        if let free = view.lastFree {
            return L("links.note.gold", ["word": free])
        }
        return L("links.clueBy", ["name": captainName, "n": String(view.foundThisTurn)])
    }

    /// Unmistakable: the captain's phone says so, and every word wears its color.
    @ViewBuilder
    private var captainKey: some View {
        if view.phase != .over {
            HStack(spacing: 10) {
                StickerIcon(name: "IconSmall-lock", size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("links.key.title"))
                        .font(Theme.rounded(15, .black))
                    Text(L("links.key.detail"))
                        .font(Theme.rounded(12, .bold))
                        .opacity(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .sticker(Theme.gold, radius: 16, depth: 3, line: 2.5)
            .padding(.bottom, 3)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("links-key")
            keyLegend
        }
    }

    /// The captain's key: what each color means.
    private var keyLegend: some View {
        FlowLayout(spacing: 8) {
            keySwatch(LinksRules.Team.sun.title, color: LinksRules.Team.sun.color)
            keySwatch(LinksRules.Team.moon.title, color: LinksRules.Team.moon.color)
            keySwatch(L("links.key.plain"), color: tileColor(.plain))
            keySwatch(L("links.key.gold"), color: tileColor(.gold), icon: "Icon-links-gold")
            keySwatch(L("links.key.devil"), color: Theme.danger, icon: "Icon-daredevil")
        }
    }

    private func keySwatch(_ text: String, color: Color, icon: String? = nil) -> some View {
        HStack(spacing: 6) {
            if let icon = icon {
                StickerIcon(name: icon, size: 16)
            }
            Capsule()
                .fill(color)
                .frame(width: 16, height: 6)
            Text(text)
                .font(Theme.rounded(12, .heavy))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .stickerCapsule(Theme.surface2)
        .padding(.bottom, 3)
    }

    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: wide ? 10 : 7), count: wide ? 5 : 4), spacing: wide ? 12 : 9) {
            ForEach(view.cards) { card in
                tile(card)
            }
        }
    }

    private func tile(_ card: LinksRules.Card) -> some View {
        let agreeing = needsAgreement
        let isArmed = !card.flipped && (agreeing ? myPick == card.index : armed == card.index)
        let pickers = card.flipped ? [] : picks(on: card.index)
        let isLanded = landed == card.index
        // The captain's key, or the whole key once the game is over.
        let keyShown = !card.flipped && card.tile != nil
        let light = card.flipped || (keyShown && card.tile == .devil)
        return Button {
            guard view.canGuess, !onTV, !card.flipped else { return }
            if agreeing {
                // The pick shows on the whole team's phones. The same word again takes it back.
                PartyFX.play(isArmed ? .pick : .send)
                send(isArmed ? .takeBack : .pick(card.index))
            } else if isArmed {
                armed = nil
                PartyFX.play(.send)
                send(.pick(card.index))
            } else {
                PartyFX.tap()
                armed = card.index
            }
        } label: {
            VStack(spacing: 2) {
                if let tile = card.tile, tile == .gold || tile == .devil {
                    StickerIcon(name: tile == .gold ? "Icon-links-gold" : "Icon-daredevil", size: card.flipped ? (wide ? 28 : 22) : (wide ? 20 : 16))
                        .opacity(card.flipped ? 1 : 0.9)
                }
                Text(card.word)
                    .font(Theme.rounded(wordSize(card.word), .heavy))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.center)
                    .strikethrough(card.flipped && card.tile == .plain)
            }
            .foregroundStyle(light ? Color.white : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: onTV ? 66 : (wide ? 76 : 58))
            .padding(.horizontal, 4)
            .background(
                StickerPlate(
                    shape: RoundedRectangle(cornerRadius: 14, style: .continuous),
                    fill: AnyShapeStyle(tileFill(card, armed: isArmed)),
                    depth: card.flipped ? 1 : 3,
                    line: 2.5
                )
            )
            .overlay(alignment: .bottom) {
                if keyShown {
                    Capsule()
                        .fill(card.tile == .devil ? Theme.danger : tileColor(card.tile))
                        .frame(height: 6)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                }
            }
            .overlay(alignment: .topLeading) {
                // A team's flipped word wears its sun or moon too, not just the color.
                if card.flipped, let symbol = teamSymbol(card.tile) {
                    Glyph(symbol, size: wide ? 14 : 11)
                        .foregroundStyle(Color.white.opacity(0.9))
                        .padding(6)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.gold, lineWidth: 4)
                    .opacity(isLanded ? 1 : 0)
            }
            .overlay(alignment: .top) {
                // On the tile's top edge, clear of the word and of the captain's color bar.
                pickBadges(pickers)
            }
            .offset(y: card.flipped ? 2 : 0)
            .padding(.bottom, 3)
            .rotation3DEffect(.degrees(card.flipped ? 360 : 0), axis: (x: 0, y: 1, z: 0))
            .scaleEffect(isLanded ? 1.12 : (isArmed ? 1.06 : 1))
            .animation(.spring(response: 0.6, dampingFraction: 0.7), value: card.flipped)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isArmed)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: pickers)
        }
        .buttonStyle(.plain)
        .zIndex(isLanded || isArmed ? 1 : 0)
        .accessibilityLabel(spoken(card))
        .accessibilityIdentifier("tile-\(card.index)")
    }

    /// Who wants this word: one initial each, this phone's own in gold. A big crowd ends in a count.
    private func pickBadges(_ pickers: [LinksRules.Pick]) -> some View {
        let most = 5
        let shown = pickers.count > most ? Array(pickers.prefix(most - 1)) : pickers
        let lift: CGFloat = wide ? -9 : -7
        return HStack(spacing: -2) {
            ForEach(shown) { pick in
                pickBadge(String(pick.name.prefix(1)).uppercased(), fill: pick.seat == view.seat ? Theme.gold : Color.white)
            }
            if pickers.count > shown.count {
                pickBadge("+" + String(pickers.count - shown.count), fill: Color.white)
            }
        }
        .fixedSize()
        .offset(y: lift)
    }

    private func pickBadge(_ text: String, fill: Color) -> some View {
        let size: CGFloat = wide ? 22 : 16
        return Text(text)
            .font(Theme.rounded(wide ? 13 : 9.5, .black))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            .background(Circle().fill(fill))
            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1.5))
    }

    /// Long words a little smaller, so they still fit their tile.
    private func wordSize(_ word: String) -> CGFloat {
        if wide {
            return word.count > 8 ? 15 : 17
        }
        return word.count > 8 ? 12 : 13.5
    }

    private func teamSymbol(_ tile: LinksRules.Tile?) -> String? {
        switch tile {
        case .sun: return LinksRules.Team.sun.symbol
        case .moon: return LinksRules.Team.moon.symbol
        default: return nil
        }
    }

    /// Flipped words in full color. The key, unflipped, in pale versions of the same colors,
    /// with the Devil word dark so a captain can't miss it.
    private func tileFill(_ card: LinksRules.Card, armed: Bool) -> Color {
        if card.flipped {
            return card.tile == .devil ? Theme.danger : tileColor(card.tile)
        }
        if armed {
            return Theme.gold
        }
        switch card.tile {
        case .sun: return Color(hex: "#FFD9A6")
        case .moon: return Color(hex: "#CFD4FF")
        case .plain: return Color(hex: "#E4E1EE")
        case .gold: return Color(hex: "#FFEC99")
        case .devil: return Theme.ink
        case nil: return Theme.paper
        }
    }

    private func tileColor(_ tile: LinksRules.Tile?) -> Color {
        switch tile {
        case .sun: return LinksRules.Team.sun.color
        case .moon: return LinksRules.Team.moon.color
        case .plain: return Color(hex: "#8B8AA8")
        case .gold: return Color(hex: "#E8B100")
        case .devil: return Theme.ink
        case nil: return Theme.paper
        }
    }

    /// What VoiceOver says for a word: the word, who has picked it, and whose it is when that is known.
    private func spoken(_ card: LinksRules.Card) -> String {
        let names = card.flipped ? [] : picks(on: card.index).map { $0.name }
        let word = names.isEmpty ? card.word : card.word + ", " + L("links.pickedBy", ["names": names.joined(separator: ", ")])
        guard let tile = card.tile else { return word }
        let kind: String
        switch tile {
        case .sun: kind = LinksRules.Team.sun.title
        case .moon: kind = LinksRules.Team.moon.title
        case .plain: kind = L("links.key.plain")
        case .gold: kind = L("links.key.gold")
        case .devil: kind = L("links.key.devil")
        }
        return word + ", " + kind
    }

    // MARK: How the last turn went

    /// How the last turn went, in a few words: what the team found, and why it ended.
    private var turnNote: String? {
        guard let recap = view.recap else { return nil }
        let word = recap.word ?? ""
        let why: String
        switch recap.end {
        case .plain:
            why = L("links.note.plain", ["word": word])
        case .theirs:
            why = L("links.note.theirs", ["word": word, "team": recap.team.other.title])
        case .used:
            why = L("links.note.used", ["word": word])
        case .stopped:
            // Says how many they found already.
            return L("links.note.stopped", ["team": recap.team.title, "n": String(recap.found)])
        case .time:
            if recap.clue == nil {
                return L("links.note.noClue", ["name": recap.captain])
            }
            why = L("links.note.time", ["team": recap.team.title])
        case .skipped:
            return L("links.note.skipped", ["team": recap.team.title])
        }
        guard recap.found > 0 else { return why }
        return L("links.note.found", ["team": recap.team.title, "n": String(recap.found)]) + " " + why
    }

    /// The host on the turn that just ended: a great clue, a gift to the other team, a whiff,
    /// a clock that beat them. Ordinary turns get no comment.
    private var recapLine: String? {
        guard let recap = view.recap else { return nil }
        let moment: String
        if recap.clue == nil {
            moment = "links.slowClue"
        } else if recap.found >= 3 {
            moment = "links.great"
        } else if recap.end == .theirs {
            moment = "links.gift"
        } else if recap.end == .time {
            moment = "links.timeUp"
        } else if recap.found == 0 && recap.end == .plain {
            moment = "links.whiff"
        } else if view.suddenDeath {
            moment = "links.sudden"
        } else {
            return nil
        }
        let values = [
            "name": recap.captain,
            "team": recap.team.title,
            "other": recap.team.other.title,
            "clue": recap.clue ?? "",
            "n": String(recap.found),
            "word": recap.word ?? "",
        ]
        return HostSays(moment, values, salt: String(recap.number) + (recap.clue ?? "") + (recap.word ?? ""))
    }

    // MARK: Clue

    private func sendClue() {
        guard LinksRules.isFair(clue, board: view.cards.map(\.word)) else { return }
        typing = false
        PartyFX.play(.send)
        send(.clue(clue, number))
        clue = ""
    }

    private var clueForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("links.yourClue"))
                .font(Theme.rounded(17, .black))
            Text(L("links.yourClue.hint", ["team": view.turn.title]))
                .font(Theme.rounded(13, .semibold))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { value in
                    Button {
                        PartyFX.play(.pick)
                        number = value
                    } label: {
                        Text(String(value))
                            .font(Theme.rounded(18, .black))
                            .foregroundStyle(number == value ? Theme.ink : .white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .stickerCapsule(number == value ? Theme.gold : Theme.surface2)
                            .padding(.bottom, 3)
                    }
                    .buttonStyle(.plain)
                }
            }
            TextField("", text: $clue, prompt: Text(L("links.clue.placeholder")).foregroundColor(Theme.ink.opacity(0.4)))
                .font(Theme.rounded(20, .heavy))
                .foregroundStyle(Theme.ink)
                .tint(Theme.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.send)
                .onSubmit {
                    sendClue()
                }
                .focused($typing)
                .padding(14)
                .sticker(Theme.paper, radius: 16, depth: 3)
                .accessibilityIdentifier("links-clue-field")
                .onChange(of: clue) { _, value in
                    if value.count > LinksRules.maxClue {
                        clue = String(value.prefix(LinksRules.maxClue))
                    }
                }
            let problem = LinksRules.problem(with: clue, board: view.cards.map(\.word))
            if let problem = problem, problem != .empty {
                Text(clueError(problem))
                    .font(Theme.rounded(13, .bold))
                    .foregroundStyle(Theme.danger)
            }
            Button(L("links.clue.send", ["n": String(number)])) {
                sendClue()
            }
            .buttonStyle(problem == nil ? BigButtonStyle.color(view.turn.color) : BigButtonStyle.off)
            .disabled(problem != nil)
            .accessibilityIdentifier("links-send-clue")
        }
        .padding(16)
        .sticker(Theme.surface2, radius: 22, depth: 4)
        .padding(.bottom, 4)
    }

    private func clueError(_ problem: LinksRules.ClueProblem) -> String {
        switch problem {
        case .empty: return ""
        case .long: return L("links.clue.long", ["n": String(LinksRules.maxClue)])
        case let .close(word): return L("links.clue.close", ["word": word])
        }
    }

    // MARK: Over

    /// The host on how the board ended: the Devil, a comeback, a blowout, a photo finish.
    private var overLine: String? {
        // The host's lines are about how a board was won. A board the host ended early gets none.
        guard let winner = view.winner, view.early != true else { return nil }
        let loser = winner.other
        let behind = view.left.indices.contains(loser.rawValue) ? view.left[loser.rawValue] : 0
        let moment: String
        if view.devilHit {
            moment = "links.devil"
        } else if view.lostSudden {
            moment = "links.suddenLoss"
        } else if view.comeback {
            moment = "links.comeback"
        } else if behind >= 4 {
            moment = "links.blowout"
        } else if behind <= 1 {
            moment = "links.close"
        } else {
            moment = "links.won"
        }
        let values = [
            "team": winner.title,
            "other": loser.title,
            "word": view.lastFlip ?? "",
            "n": String(behind),
        ]
        return HostSays(moment, values, salt: String(view.games.reduce(0, +)) + (view.lastFlip ?? ""))
    }

    @ViewBuilder
    private var over: some View {
        let winner = view.winner ?? .sun
        PartyBanner(
            title: L("links.win", ["team": winner.title]),
            detail: overDetail(winner),
            color: winner.color,
            icon: view.devilHit ? "Icon-daredevil" : PartyGame.links.icon
        )
        .overlay(alignment: .top) {
            ConfettiBurst(colors: [winner.color, Theme.gold, Color.white, PartyGame.links.accent2])
                .frame(height: 560)
                .offset(y: -40)
                .allowsHitTesting(false)
        }
        HostLine(text: overLine, delay: 0.7)
        seriesTally
        grid
        if view.nextCaptains.count == 2 && !view.nextCaptains[0].isEmpty && !view.nextCaptains[1].isEmpty {
            PartyPill(text: L("links.nextCaptains", ["sun": view.nextCaptains[0], "moon": view.nextCaptains[1]]), color: Theme.surface2)
        }
        if !onTV {
            NightAwardsButton(result: NightResult.links(view))
        }
        if ctx.isHost && !onTV {
            PartyAgainButtons(ctx: ctx, accent: PartyGame.links.accent, again: PartyCoder.encode(LinksRules.Action.again))
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// Under the winner: they found every word, or the other team blew it.
    private func overDetail(_ winner: LinksRules.Team) -> String {
        let word = view.lastFlip ?? ""
        if view.early == true {
            return L("links.win.early")
        }
        if view.devilHit {
            return L("links.win.devilBy", ["team": winner.other.title, "word": word])
        }
        if view.lostSudden {
            return L("links.win.sudden", ["team": winner.other.title, "word": word])
        }
        return L("links.win.detail")
    }

    /// Games won tonight, team against team.
    private var seriesTally: some View {
        VStack(alignment: .leading, spacing: 6) {
            PartySection(L("links.series"))
            HStack(spacing: 10) {
                ForEach([LinksRules.Team.sun, LinksRules.Team.moon], id: \.rawValue) { team in
                    HStack(spacing: 8) {
                        Glyph(team.symbol, size: 20)
                        Text(team.title)
                            .font(Theme.rounded(16, .heavy))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(String(view.games.indices.contains(team.rawValue) ? view.games[team.rawValue] : 0))
                            .font(Theme.rounded(28, .black))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .sticker(team.color.opacity(view.winner == team ? 1 : 0.4), radius: 16, depth: view.winner == team ? 4 : 1)
                    .padding(.bottom, 4)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("links-tally")
        }
    }
}
