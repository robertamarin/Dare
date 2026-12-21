import SwiftUI

// Mafia: some of the players are secretly the Mafia. Every night everyone taps their phone
// at the same time, and everyone confirms, so nobody can tell who is doing what: the Mafia
// picks who gets whacked, the Doctor saves someone, the Detective checks someone, and
// everyone else marks who they suspect. In the day the town talks and votes someone out.
// The night, the talk and the vote each run against a clock, so nobody can stall the game.
// Anyone who is out plays on as a ghost, guessing who is Mafia, and the best ghost is named at the end.

final class NightRules: PartyRules {
    enum Role: String, Codable {
        case devil, angel, snoop, guest, crasher
    }

    enum Phase: String, Codable {
        case reveal, night, morning, vote, verdict, over
    }

    enum Winner: String, Codable {
        case devils, guests, crasher
    }

    /// Why nobody went out in a day vote.
    enum NoneReason: String, Codable {
        /// The top of the vote was shared.
        case tie
        /// More votes for nobody than for anyone.
        case nobody
        /// Nobody voted at all.
        case noVotes
    }

    struct Seat: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        var alive: Bool
        /// Shown when the player is out, at the end, or to a fellow Mafia member.
        var role: Role?
        var votes: Int?
        /// The day (or night) this player went out. Everyone hears about it, so it is public.
        var outDay: Int? = nil
        /// True when the town voted them out, false when the Mafia whacked them.
        var outByVote: Bool? = nil
        var id: Int { seat }
    }

    struct News: Codable, Equatable {
        var out: String?
        var outRole: Role?
        var saved = false
        /// The Mafia never picked anyone (the clock ran out on them).
        var slept = false
        var suspect: String?
        /// True when the town voted this out in the day, false for a night's whacking.
        var byVote = false
        /// A day vote that put nobody out, and why.
        var noneReason: NoneReason?
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var day: Int
        var seats: [Seat]
        /// Names the game waits for. Empty at night, so nobody learns who has more to do.
        var waitingFor: [String]
        /// At night: how many players are still tapping.
        var nightLeft: Int
        var news: News?
        var winner: Winner?
        /// This game's lineup: how many Mafia, and whether there is a Jester.
        var mafia: Int
        var jester: Bool
        /// Mafia still in. Public: everyone knows the lineup and sees the role of everyone who is out.
        var mafiaLeft: Int
        /// In the day: vote out the wrong person and the Mafia can win tonight.
        var decisive: Bool
        /// Votes for nobody, once the votes are counted.
        var nobodyVotes: Int
        /// Three or fewer left: the last call. The talk is half as long and the vote is out loud.
        var lastCall: Bool
        /// In an out loud vote, who voted for whom, live, for everyone to see.
        var ballots: [String]
        /// Seconds on the clock for this step, 0 for no clock, and which clock it is.
        /// The clock number goes up whenever a new step starts, so every screen starts it again.
        /// Added time raises `timeLimit` on the same clock.
        var timeLimit: Int
        var clock: Int
        /// At the end, for everyone: the Detective's notes and how many times the Doctor saved someone.
        var notes: [String]
        var saves: Int
        // This seat only.
        var seat: Int
        var role: Role?
        var alive: Bool
        var seen: Bool
        var acted: Bool
        var choices: [Int]
        var canSkip: Bool
        var partners: [String]
        var partnerPicks: [String]
        var snooped: String?
        var snoopedDevil: Bool?
        /// The Detective's notes from every night so far.
        var findings: [String]
        var votedFor: String?
        // This seat only, and only for a ghost: a player who is out and still guessing who is Mafia.
        // Optional, so a phone on an older build still reads the rest.
        /// Who the ghost may guess right now. Empty between rounds and once this round's guess is in.
        var ghostChoices: [Int]? = nil
        /// Right guesses that are public by now, because that player's role came out. Nil for anyone who is not a ghost.
        var ghostPoints: Int? = nil
        /// Every guess so far, oldest first.
        var ghostLog: [String]? = nil
        /// At the end, for everyone: the ghost with the most right guesses.
        var bestGhost: String? = nil
    }

    enum Action: Codable, Equatable {
        case seen
        case pick(Int)
        case skip
        case ack
        case startVote
        case nextNight
        case skipWaiting
        case again
        /// Host: the clock for this step ran out. `step` is the day, `clock` the clock that ran out.
        case timeUp(step: Int, clock: Int)
        /// Host: thirty more seconds to talk before the vote.
        case moreTime
        /// A ghost's guess at who is Mafia. It never touches the night or the vote.
        case ghost(Int)
    }

    /// One night's investigation.
    private struct Check {
        let day: Int
        let seat: Int
    }

    /// One ghost's guess at who is Mafia, made at night or during a day's vote.
    private struct GhostGuess {
        let day: Int
        let atNight: Bool
        let seat: Int
    }

    /// Seconds for everyone to make their night move and confirm it.
    static let nightSeconds = 45
    /// Seconds to vote.
    static let voteSeconds = 30
    /// Seconds the host adds to the talk with each tap.
    static let moreSeconds = 30
    /// The last call starts with this many players left, or fewer.
    static let lastCallPlayers = 3

    /// Seconds to talk before the vote: more for a bigger table, two to three minutes.
    /// Half that at the last call.
    static func talkSeconds(living: Int) -> Int {
        let full = min(180, max(120, 60 + 15 * living))
        return living <= lastCallPlayers ? full / 2 : full
    }

    let game = PartyGame.night
    let players: [String]
    /// One phone passed around: nothing is timed.
    let onePhone: Bool
    private(set) var roles: [Role] = []
    private(set) var alive: [Bool]
    private(set) var phase = Phase.reveal
    private(set) var day = 1
    /// Which clock is running. Never goes back down, not even for a new game, so screens always restart it.
    private(set) var clock = 0
    private var seen: Set<Int> = []
    private var picks: [Int: Int] = [:]
    private var acked: Set<Int> = []
    private var lastProtected: Int?
    private(set) var votes: [Int: Int] = [:]
    private var skipped: Set<Int> = []
    private var news: News?
    private(set) var winner: Winner?
    private var away: Set<Int> = []
    private var checked: [Check] = []
    /// Seconds the host added to today's talk.
    private var added = 0
    /// Today's vote is out loud: it started at the last call.
    private var openVote = false
    /// When each player went out, and which of them the town voted out.
    private var outOn: [Int: Int] = [:]
    private var votedOut: Set<Int> = []
    /// Nights the Doctor saved the Mafia's pick.
    private(set) var saves = 0
    /// What every ghost has guessed this game, by the ghost's seat.
    private var ghostGuesses: [Int: [GhostGuess]] = [:]

    init?(players: [String], onePhone: Bool = false) {
        guard players.count >= PartyGame.night.minPlayers else { return nil }
        self.players = players
        self.onePhone = onePhone
        self.alive = Array(repeating: true, count: players.count)
        deal()
    }

    private var seats: Range<Int> { 0..<players.count }
    private var living: [Int] { seats.filter { alive[$0] } }
    private var devils: [Int] { living.filter { roles[$0] == .devil } }

    static func devilCount(for players: Int) -> Int {
        // About one in four, so a big town still has a fight on its hands.
        players >= 19 ? 5 : players >= 14 ? 4 : players >= 10 ? 3 : players >= 7 ? 2 : 1
    }

    private func deal() {
        let count = players.count
        var hand = Array(repeating: Role.devil, count: NightRules.devilCount(for: count))
        hand.append(.snoop)
        hand.append(.angel)
        if count >= 7 {
            hand.append(.crasher)
        }
        while hand.count < count {
            hand.append(.guest)
        }
        roles = hand.shuffled()
        alive = Array(repeating: true, count: count)
        day = 1
        seen = []
        picks = [:]
        acked = []
        lastProtected = nil
        votes = [:]
        skipped = []
        news = nil
        winner = nil
        checked = []
        outOn = [:]
        votedOut = []
        saves = 0
        ghostGuesses = [:]
        openVote = false
        enter(.reveal)
    }

    /// Moves to a new step. Every step gets a fresh clock.
    private func enter(_ next: Phase) {
        phase = next
        added = 0
        clock += 1
    }

    /// Seconds on the clock right now, counting any time the host added. Nothing is timed on one phone passed around.
    var timeLimit: Int {
        guard !onePhone else { return 0 }
        switch phase {
        case .night: return PartyTimer.seconds(NightRules.nightSeconds)
        case .morning:
            let talk = PartyTimer.seconds(NightRules.talkSeconds(living: living.count))
            return talk > 0 ? talk + added : 0
        case .vote: return PartyTimer.seconds(NightRules.voteSeconds)
        default: return 0
        }
    }

    /// Three or fewer left: the talk is half as long and the vote is out loud.
    private var lastCall: Bool {
        living.count <= NightRules.lastCallPlayers
    }

    /// An out loud vote, as it stands: who voted for whom, in seat order.
    private var ballots: [String] {
        guard openVote, phase == .vote || phase == .verdict || phase == .over else { return [] }
        return seats.compactMap { seat -> String? in
            if let target = votes[seat] {
                return L("night.ballot", ["name": players[seat], "target": players[target]])
            }
            if skipped.contains(seat) {
                return L("night.ballot.nobody", ["name": players[seat]])
            }
            return nil
        }
    }

    /// Get today's vote wrong and the Mafia can win tonight: an innocent voted out and one more
    /// whacked tonight would leave the Mafia matching everyone else.
    private var decisive: Bool {
        let mafia = devils.count
        return mafia > 0 && 2 * mafia >= living.count - 2
    }

    /// Who a seat may pick at night, or vote for in the day.
    private func choices(for seat: Int) -> [Int] {
        guard seats.contains(seat), alive[seat] else { return [] }
        switch phase {
        case .night:
            switch roles[seat] {
            case .devil: return living.filter { roles[$0] != .devil }
            case .angel: return living.filter { $0 != lastProtected }
            default: return living.filter { $0 != seat }
            }
        case .vote:
            return living.filter { $0 != seat }
        default:
            return []
        }
    }

    // MARK: Ghosts

    /// Someone who is out and still has something to guess. A Mafia member who is out already knows
    /// the others, so they only watch. On one phone nobody hands the phone to a ghost.
    private func isGhost(_ seat: Int) -> Bool {
        !onePhone && seats.contains(seat) && !alive[seat] && roles[seat] != .devil
    }

    /// Who a ghost may guess right now: anyone still in, once a night and once a vote.
    private func ghostChoices(for seat: Int) -> [Int] {
        guard isGhost(seat), phase == .night || phase == .vote else { return [] }
        let atNight = phase == .night
        let guessed = (ghostGuesses[seat] ?? []).contains { $0.day == day && $0.atNight == atNight }
        return guessed ? [] : living
    }

    /// A guess is only marked once the role is public. Marking it any sooner would tell the ghost who is Mafia.
    private func isOpen(_ guess: GhostGuess) -> Bool {
        phase == .over || !alive[guess.seat]
    }

    private func ghostPoints(for seat: Int) -> Int {
        (ghostGuesses[seat] ?? []).filter { isOpen($0) && roles[$0.seat] == .devil }.count
    }

    /// One line of a ghost's guesses: who, when, and whether it was right if that is out by now.
    private func ghostLine(_ guess: GhostGuess) -> String {
        let when = L(guess.atNight ? "night.kicker.night" : "night.kicker.day", ["n": String(guess.day)])
        let key: String
        if !isOpen(guess) {
            key = "night.ghost.line.open"
        } else if roles[guess.seat] == .devil {
            key = "night.ghost.line.right"
        } else {
            key = "night.ghost.line.wrong"
        }
        return L(key, ["when": when, "name": players[guess.seat]])
    }

    /// The most right guesses of any ghost, once the game is over. Nobody if no ghost got one.
    private var bestGhost: String? {
        guard phase == .over else { return nil }
        let points = seats.map { ghostPoints(for: $0) }
        let top = points.max() ?? 0
        guard top > 0 else { return nil }
        let names = seats.filter { points[$0] == top }.map { players[$0] }
        return L(names.count == 1 ? "night.ghost.best" : "night.ghost.best.tie", ["name": PartyNames.list(names), "n": String(top)])
    }

    /// Ghosts are never waited for: only players still in hold up a night or a vote.
    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .reveal:
            return !seen.contains(seat)
        case .night:
            // Every role picks and then confirms, so the Detective's extra tap gives nothing away.
            guard alive[seat] else { return false }
            return picks[seat] == nil || !acked.contains(seat)
        case .vote:
            return alive[seat] && votes[seat] == nil && !skipped.contains(seat)
        default:
            return false
        }
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        if isAway && onePhone {
            leaveTable(seat)
        }
        moveOnIfReady()
    }

    /// One phone: someone who sat out is out of the game, so the Mafia is never an empty chair
    /// that sleeps through every night.
    private func leaveTable(_ seat: Int) {
        guard seats.contains(seat), phase != .over, alive[seat] else { return }
        if phase == .reveal, roles[seat] != .guest {
            // Nobody has played yet: their role goes to someone who has not looked at their card.
            let heirs = seats.filter { $0 != seat && !away.contains($0) && !seen.contains($0) && roles[$0] == .guest }
            if let heir = heirs.randomElement() {
                roles.swapAt(seat, heir)
            }
        }
        alive[seat] = false
        outOn[seat] = day
        picks[seat] = nil
        votes[seat] = nil
        if checkWinner() {
            picks = [:]
            acked = []
            votes = [:]
            skipped = []
            openVote = false
            news = nil
            enter(.over)
        }
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case .seen:
            guard phase == .reveal, seats.contains(seat) else { return }
            seen.insert(seat)
            moveOnIfReady()
        case let .pick(target):
            guard choices(for: seat).contains(target) else { return }
            if phase == .night, picks[seat] == nil {
                picks[seat] = target
                moveOnIfReady()
            } else if phase == .vote, votes[seat] == nil, !skipped.contains(seat) {
                votes[seat] = target
                moveOnIfReady()
            }
        case .skip:
            guard phase == .vote, seats.contains(seat), alive[seat], votes[seat] == nil else { return }
            skipped.insert(seat)
            moveOnIfReady()
        case .ack:
            guard phase == .night, seats.contains(seat), picks[seat] != nil else { return }
            acked.insert(seat)
            moveOnIfReady()
        case .startVote:
            guard host, phase == .morning else { return }
            startVote()
        case .nextNight:
            guard host, phase == .verdict else { return }
            day += 1
            startNight()
        case .skipWaiting:
            guard host else { return }
            switch phase {
            case .reveal: startNight()
            case .night: endNight()
            case .vote: endVote()
            default: break
            }
        case let .timeUp(step, which):
            // Only the clock that is running counts, and only once: a late or repeated call does nothing.
            guard host, step == day, which == clock else { return }
            switch phase {
            case .night: endNight()
            case .morning: startVote()
            case .vote: endVote()
            default: break
            }
        case .moreTime:
            // The same clock with more on it, so every screen keeps counting from where it was.
            guard host, phase == .morning, !onePhone else { return }
            added += NightRules.moreSeconds
        case let .ghost(target):
            // Kept apart from the picks and votes, and the game never moves on because of it.
            guard ghostChoices(for: seat).contains(target) else { return }
            ghostGuesses[seat, default: []].append(GhostGuess(day: day, atNight: phase == .night, seat: target))
        case .again:
            guard host, phase == .over else { return }
            deal()
        }
    }

    private func startNight() {
        picks = [:]
        acked = []
        enter(.night)
        moveOnIfReady()
    }

    private func startVote() {
        votes = [:]
        skipped = []
        openVote = lastCall
        enter(.vote)
        moveOnIfReady()
    }

    private func moveOnIfReady() {
        let here = seats.filter { !away.contains($0) }
        switch phase {
        case .reveal:
            if here.allSatisfy({ seen.contains($0) }) {
                startNight()
            }
        case .night:
            if here.allSatisfy({ !isWaiting(for: $0) }) {
                endNight()
            }
        case .vote:
            if here.allSatisfy({ !isWaiting(for: $0) }) {
                endVote()
            }
        default:
            break
        }
    }

    /// Ends the night with whatever moves are in. A move that never came does nothing:
    /// no pick from the Mafia means nobody gets whacked, no pick from the Doctor means nobody is saved.
    private func endNight() {
        var report = News()
        // The Detective's answer goes in their notes, for the rest of the game.
        if let detective = living.first(where: { roles[$0] == .snoop }), let pick = picks[detective] {
            checked.append(Check(day: day, seat: pick))
        }
        // The Mafia's pick: most votes among them, a coin flip on a tie.
        var devilPicks: [Int: Int] = [:]
        for (seat, target) in picks where roles[seat] == .devil && alive[seat] {
            devilPicks[seat] = target
        }
        let target = PartyTally.leaders(devilPicks).randomElement()
        let protected = picks.first { roles[$0.key] == .angel && alive[$0.key] }?.value
        lastProtected = protected
        if let target = target {
            if target == protected {
                report.saved = true
                saves += 1
            } else {
                alive[target] = false
                outOn[target] = day
                report.out = players[target]
                report.outRole = roles[target]
            }
        } else {
            report.slept = !devils.isEmpty
        }
        // Everyone else's picks become the anonymous "most suspected".
        var hunches: [Int: Int] = [:]
        for (seat, pick) in picks where roles[seat] == .guest || roles[seat] == .crasher {
            if alive[pick] {
                hunches[seat] = pick
            }
        }
        let suspects = PartyTally.leaders(hunches)
        if suspects.count == 1 {
            report.suspect = players[suspects[0]]
        }
        news = report
        enter(checkWinner() ? .over : .morning)
    }

    /// Counts the votes that came in. Anyone who never voted simply doesn't count.
    private func endVote() {
        var report = News()
        report.byVote = true
        let leaders = PartyTally.leaders(votes)
        let top = leaders.first.map { PartyTally.count(votes, for: $0) } ?? 0
        if leaders.count == 1, top > skipped.count {
            let out = leaders[0]
            alive[out] = false
            outOn[out] = day
            votedOut.insert(out)
            report.out = players[out]
            report.outRole = roles[out]
            if roles[out] == .crasher {
                winner = .crasher
                news = report
                enter(.over)
                return
            }
        } else if votes.isEmpty && skipped.isEmpty {
            report.noneReason = .noVotes
        } else if skipped.count > top {
            report.noneReason = .nobody
        } else {
            report.noneReason = .tie
        }
        news = report
        enter(checkWinner() ? .over : .verdict)
    }

    /// The host can end the game at any point until a side has won.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now with no winning side: Mafia has no score to go by. Every role comes out on
    /// the ending, as it always does. The night's moves or the day's votes still coming in are dropped.
    func finishNow() {
        guard canFinish else { return }
        picks = [:]
        acked = []
        votes = [:]
        skipped = []
        openVote = false
        news = nil
        winner = nil
        // A fresh clock number, so a late time up from the step that was running is ignored.
        enter(.over)
    }

    /// Ends the game when the Mafia is all out, or when it matches everyone else.
    private func checkWinner() -> Bool {
        let devilsLeft = devils.count
        let othersLeft = living.count - devilsLeft
        if devilsLeft == 0 {
            winner = .guests
        } else if devilsLeft >= othersLeft {
            winner = .devils
        }
        return winner != nil
    }

    /// One line of the Detective's notes.
    private func note(_ check: Check) -> String {
        let result = L(roles[check.seat] == .devil ? "night.snoop.devil" : "night.snoop.clean", ["name": players[check.seat]])
        return L("night.finding", ["n": String(check.day), "result": result])
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let player = seats.contains(seat)
        let myRole = player ? roles[seat] : nil
        let isDevil = myRole == .devil
        let open = phase == .over
        let counting = phase == .verdict || phase == .over
        let list = seats.map { index -> Seat in
            let show = open || !alive[index] || (isDevil && roles[index] == .devil)
            return Seat(
                seat: index,
                name: players[index],
                alive: alive[index],
                role: show ? roles[index] : nil,
                votes: counting && !votes.isEmpty ? PartyTally.count(votes, for: index) : nil,
                outDay: alive[index] ? nil : outOn[index],
                outByVote: alive[index] ? nil : votedOut.contains(index)
            )
        }
        var partners: [String] = []
        var partnerPicks: [String] = []
        if isDevil {
            for index in seats where roles[index] == .devil && index != seat {
                partners.append(players[index])
                if phase == .night, let pick = picks[index] {
                    partnerPicks.append(L("night.partnerPick", ["name": players[index], "target": players[pick]]))
                }
            }
        }
        var snooped: String?
        var snoopedDevil: Bool?
        var findings: [String] = []
        if myRole == .snoop {
            var notes = checked
            if phase == .night, let pick = picks[seat] {
                snooped = players[pick]
                snoopedDevil = roles[pick] == .devil
                if acked.contains(seat) {
                    notes.append(Check(day: day, seat: pick))
                }
            }
            findings = notes.map { note($0) }
        }
        let mine: Int? = player ? (phase == .night ? picks[seat] : votes[seat]) : nil
        let waiting = seats.filter { isWaiting(for: $0) }
        let daytime = phase == .morning || phase == .vote
        let ghost = isGhost(seat)
        let guesses = ghost ? ghostGuesses[seat] ?? [] : []
        return View(
            phase: phase,
            day: day,
            seats: list,
            waitingFor: phase == .night ? [] : waiting.map { players[$0] },
            nightLeft: phase == .night ? waiting.count : 0,
            news: phase == .morning || phase == .verdict || phase == .over ? news : nil,
            winner: winner,
            mafia: roles.filter { $0 == .devil }.count,
            jester: roles.contains(.crasher),
            mafiaLeft: devils.count,
            decisive: daytime && decisive,
            nobodyVotes: counting ? skipped.count : 0,
            lastCall: (phase == .morning && lastCall) || ((phase == .vote || phase == .verdict) && openVote),
            ballots: ballots,
            timeLimit: timeLimit,
            clock: clock,
            notes: open ? checked.map { note($0) } : [],
            saves: open ? saves : 0,
            seat: seat,
            role: myRole,
            alive: player ? alive[seat] : true,
            seen: seen.contains(seat),
            acted: player && !isWaiting(for: seat),
            choices: choices(for: seat),
            canSkip: phase == .vote && player && alive[seat],
            partners: partners,
            partnerPicks: partnerPicks,
            snooped: snooped,
            snoopedDevil: snoopedDevil,
            findings: findings,
            votedFor: mine.map { players[$0] },
            ghostChoices: ghost ? ghostChoices(for: seat) : nil,
            ghostPoints: ghost ? ghostPoints(for: seat) : nil,
            ghostLog: ghost ? guesses.map { ghostLine($0) } : nil,
            bestGhost: bestGhost
        )
    }

    static func bot(_ view: View) -> Action? {
        // A pretend player who is out guesses like any other ghost.
        if let guess = view.ghostChoices?.randomElement() {
            return .ghost(guess)
        }
        switch view.phase {
        case .reveal:
            return view.seen ? nil : .seen
        case .night:
            guard view.alive, view.role != nil else { return nil }
            if view.votedFor == nil {
                return view.choices.randomElement().map { .pick($0) }
            }
            // Every role confirms its pick, like a person would.
            return view.acted ? nil : .ack
        case .vote:
            guard view.alive, !view.acted else { return nil }
            return view.choices.randomElement().map { .pick($0) }
        default:
            return nil
        }
    }
}

// MARK: Screen

extension NightRules.Role {
    var title: String { L("night.role.\(rawValue)") }
    var goal: String { L("night.role.\(rawValue).goal") }
    var icon: String {
        switch self {
        case .devil: return "Icon-daredevil"
        case .angel: return "Icon-night-angel"
        case .snoop: return "Icon-night-snoop"
        case .guest: return "Icon-night-guest"
        case .crasher: return "Icon-night-crasher"
        }
    }
    var color: Color {
        switch self {
        case .devil: return Theme.danger
        case .angel: return Color(hex: "#38BDF8")
        case .snoop: return Theme.gold
        case .guest: return Theme.success
        case .crasher: return Theme.pink
        }
    }

    /// True when this role is on the side that won.
    func won(_ winner: NightRules.Winner) -> Bool {
        switch winner {
        case .devils: return self == .devil
        case .crasher: return self == .crasher
        case .guests: return self != .devil && self != .crasher
        }
    }
}

struct NightScreen: View {
    let view: NightRules.View
    let ctx: PartyContext
    @Environment(\.partyOnTV) private var onTV
    /// The role card has been turned over.
    @State private var flipped = false
    /// When this screen saw the current clock start, and which clock that was. Each phone keeps
    /// its own start time, so phones with slightly different clocks still agree.
    @State private var startedAt = PartyClock.now()
    @State private var startedClock = -1
    /// The clock the Host has warned about (thirty seconds left to talk).
    @State private var warnedClock: Int?

    /// The Host warns when this many seconds of talk are left.
    private static let warnAt = 30

    private func send(_ action: NightRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The shared screen: a TV, an iPad, or the phone in the middle on one phone.
    private var isTable: Bool {
        view.seat == PartySeat.table
    }

    private var kicker: String {
        switch view.phase {
        case .reveal: return L("night.kicker.reveal")
        case .over: return L("night.kicker.over")
        case .night: return L("night.kicker.night", ["n": String(view.day)])
        case .vote: return L("night.kicker.vote", ["n": String(view.day)])
        default: return L("night.kicker.day", ["n": String(view.day)])
        }
    }

    var body: some View {
        PartyPage(game: .night, kicker: kicker, dark: view.phase == .night || view.phase == .reveal) {
            switch view.phase {
            case .reveal: reveal
            case .night: night
            case .morning: morning
            case .vote: vote
            case .verdict: verdict
            case .over: over
            }
        }
        .partySuspense(suspense, game: .night, title: L(sunrise ? "night.suspense.morning" : "party.counting"), bad: badNews)
        .onChange(of: view.phase) { _, now in
            if now == .reveal {
                flipped = false
            }
        }
        .onChange(of: view.clock, initial: true) { _, now in
            startedAt = PartyClock.now()
            startedClock = now
        }
        // Outside the drumroll, so the clock keeps running while the morning news waits behind it.
        // Added time changes the key too, and the clock picks up with what is left.
        .partyClock(key: "night-clock-\(view.clock)-\(view.timeLimit)", seconds: callsTime ? secondsLeft + 1 : 0) { [day = view.day, clock = view.clock] in
            timeUp(day: day, clock: clock)
        }
        .partyTask(id: "night-warn-\(view.clock)-\(view.timeLimit)") {
            await warnLater()
        }
    }

    // MARK: Clock

    /// Everyone on their own phone plays against the clock, and the big screen shows it.
    /// One phone passed around does not.
    private var timed: Bool {
        !ctx.pass && view.timeLimit > 0 && (view.phase == .night || view.phase == .morning || view.phase == .vote)
    }

    /// Only the host's own phone calls time. Never the TV, and never in the UI walkthrough.
    private var callsTime: Bool {
        timed && ctx.isHost && !onTV && !AppModel.isUITest
    }

    /// When the running clock started on this screen. A clock that has only just changed starts now.
    private var clockStart: Date {
        startedClock == view.clock ? startedAt : PartyClock.now()
    }

    /// Whole seconds left on the running clock.
    private var secondsLeft: Int {
        let left = Double(view.timeLimit) - PartyClock.now().timeIntervalSince(clockStart)
        return max(0, Int(left.rounded(.up)))
    }

    /// A moment after the clock runs out (for the last taps to land), the host moves the game on.
    private func timeUp(day: Int, clock: Int) {
        guard ctx.isHost, !ctx.pass, !onTV, !AppModel.isUITest else { return }
        send(.timeUp(step: day, clock: clock))
    }

    /// Thirty seconds before the talk ends, the Host says so on every screen.
    private func warnLater() async {
        guard timed, view.phase == .morning, !PartyClock.shared.held else { return }
        let clock = view.clock
        let wait = secondsLeft - NightScreen.warnAt
        if wait > 0 {
            // Time was added: the old warning no longer holds.
            if warnedClock == clock {
                warnedClock = nil
            }
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
        } else if warnedClock == clock || secondsLeft < 5 {
            return
        }
        warnedClock = clock
        if ctx.isHost && !onTV {
            PartyFX.play(.tick)
        }
    }

    @ViewBuilder
    private var clockBar: some View {
        if timed {
            PartyClockBar(limit: view.timeLimit, startedAt: clockStart, color: view.phase == .night ? PartyGame.night.accent2 : Theme.gold)
        }
    }

    // MARK: Drumroll

    /// The morning news and the vote's result wait behind a drumroll.
    private var suspense: String? {
        switch view.phase {
        case .morning: return "morning\(view.day)"
        case .verdict: return "verdict\(view.day)"
        // A game the host ended early has nothing to drum up.
        case .over: return view.winner == nil ? nil : "over\(view.day)"
        default: return nil
        }
    }

    /// The drumroll comes before a morning, including a morning that ends the game.
    private var sunrise: Bool {
        view.phase == .morning || (view.phase == .over && view.news?.byVote == false)
    }

    /// News the room won't like gets the sting: someone whacked, an innocent voted out, the town losing.
    private var badNews: Bool {
        switch view.phase {
        case .morning: return view.news?.out != nil
        case .verdict: return view.news?.out != nil && view.news?.outRole != .devil
        case .over: return view.winner != .guests
        default: return false
        }
    }

    // MARK: Host

    /// The same salt on every phone, so the whole room hears the same line.
    private func salt(_ moment: String) -> String {
        moment + String(view.day) + view.seats.map(\.name).joined()
    }

    private var revealLine: String? {
        HostSays("night.reveal", ["n": String(view.mafia)], salt: salt("reveal"))
    }

    private var nightLine: String? {
        HostSays("night.fall", ["n": String(view.day)], salt: salt("fall"))
    }

    private var voteLine: String? {
        let moment = view.lastCall ? "night.lastcall" : view.decisive ? "night.decisive" : "night.vote"
        return HostSays(moment, [:], salt: salt("vote"))
    }

    private func morningLine(_ news: NightRules.News) -> String? {
        let moment: String
        if news.out != nil {
            moment = "night.morning.out"
        } else if news.saved {
            moment = "night.morning.saved"
        } else if news.slept {
            moment = "night.morning.slept"
        } else {
            moment = "night.morning.quiet"
        }
        return HostSays(moment, ["name": news.out ?? ""], salt: "morning" + String(view.day) + (news.out ?? ""))
    }

    /// The host on a day vote: a hit, a miss, or why nobody went out.
    private func verdictLine(_ news: NightRules.News) -> String? {
        let values = ["name": news.out ?? ""]
        let salt = "verdict" + String(view.day) + (news.out ?? "")
        guard news.out != nil else {
            let reason = (news.noneReason ?? .tie).rawValue
            return HostSays("night.verdict.none.\(reason)", values, salt: salt) ?? HostSays("night.verdict.none", values, salt: salt)
        }
        return HostSays(news.outRole == .devil ? "night.verdict.devil" : "night.verdict.wrong", values, salt: salt)
    }

    /// This game's lineup, so everyone knows how many Mafia to hunt.
    private var lineup: String {
        L(view.jester ? "night.lineup.jester" : "night.lineup", ["n": String(view.mafia)])
    }

    // MARK: Phases

    @ViewBuilder
    private var reveal: some View {
        if let role = view.role, !view.seen {
            PartyFlipCard(game: .night, title: L("night.flip"), detail: L("blend.flip.detail"), onFlip: { flipped = true }) {
                roleCard(role)
            }
            if flipped {
                Button(L("night.hide")) {
                    send(.seen)
                }
                .buttonStyle(BigButtonStyle.color(role.color))
                .accessibilityIdentifier("night-seen")
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        } else {
            PartyHeadline(L("night.reveal.title"), detail: L(view.role == nil ? "night.reveal.detail" : "night.reveal.done"))
            HostLine(text: revealLine)
            PartyNote(lineup)
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
            myRoleStrip
        }
    }

    @ViewBuilder
    private var night: some View {
        clockBar
        if let role = view.role, view.alive {
            if view.votedFor == nil {
                PartyHeadline(L("night.do.\(role.rawValue)"), detail: L("night.do.\(role.rawValue).detail"))
                if !view.partnerPicks.isEmpty {
                    ForEach(view.partnerPicks, id: \.self) { line in
                        PartyPill(text: line, color: Theme.danger)
                    }
                }
                PartyPicker(
                    choices: view.choices.map { PartyChoice(seat: $0, name: name($0)) },
                    accent: role.color,
                    confirmKey: "night.confirm.\(role.rawValue)"
                ) { seat in
                    send(.pick(seat))
                }
            } else if !view.acted {
                // Everyone confirms their pick, so the Detective's extra tap looks like everyone else's.
                if let snooped = view.snooped {
                    PartyBanner(
                        title: L(view.snoopedDevil == true ? "night.snoop.devil" : "night.snoop.clean", ["name": snooped]),
                        detail: L("night.snoop.keep"),
                        color: view.snoopedDevil == true ? Theme.danger : Theme.success,
                        icon: NightRules.Role.snoop.icon
                    )
                } else {
                    PartyHeadline(L("night.picked", ["name": view.votedFor ?? ""]), detail: L("night.picked.detail"))
                }
                Button(L("night.snoop.ack")) {
                    send(.ack)
                }
                .buttonStyle(BigButtonStyle.white)
                .accessibilityIdentifier("night-ack")
            } else {
                PartyHeadline(L("night.done"), detail: L("night.done.detail"))
                HostLine(text: nightLine)
                NightWaiting(left: view.nightLeft, ctx: ctx, skip: { send(.skipWaiting) })
            }
            myRoleStrip
        } else {
            // The big screen watches the dark. Anyone who is out guesses as a ghost, except the Mafia.
            if ghostTurn {
                ghostPicker
            } else if isGhost {
                PartyHeadline(L("night.ghost.done"), detail: L("night.ghost.done.detail"))
            } else {
                PartyHeadline(L(view.role == nil ? "night.table" : "night.out"), detail: L(view.role == nil ? "night.table.detail" : "night.out.detail"))
            }
            HostLine(text: nightLine)
            NightWaiting(left: view.nightLeft, ctx: ctx, skip: { send(.skipWaiting) })
            if isTable {
                townBoard
            }
            ghostCard
            myRoleStrip
        }
    }

    @ViewBuilder
    private var morning: some View {
        if let news = view.news {
            nightNews(news)
            if let suspect = news.suspect {
                PartyPill(text: L("night.suspect", ["name": suspect]), color: Theme.gold)
            }
            HostLine(text: morningLine(news))
        }
        clockBar
        if timed && warnedClock == view.clock {
            HostLine(text: HostSays("night.talk.warn", [:], salt: salt("warn")), delay: 0, mood: .gasp)
        }
        PartyHeadline(L("night.talk"), detail: talkDetail)
        stakesPill
        townBoard
        ghostCard
        myRoleStrip
        if ctx.isHost {
            Button(L("night.vote.start")) {
                send(.startVote)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.night.accent))
            .accessibilityIdentifier("night-start-vote")
            if timed {
                Button(L("night.more")) {
                    PartyFX.tap()
                    send(.moreTime)
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("night-more-time")
            }
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// What rides on today, in one pill: the last call, or a vote that could end the game.
    @ViewBuilder
    private var stakesPill: some View {
        if view.lastCall {
            PartyPill(text: L("night.lastCall"), color: Theme.danger)
        } else if view.decisive {
            PartyPill(text: L("night.decisive"), color: Theme.danger)
        }
    }

    /// The out loud vote at the last call: every ballot as it comes in.
    @ViewBuilder
    private var ballotList: some View {
        if !view.ballots.isEmpty {
            PartySection(L("night.ballots"))
            FlowLayout(spacing: 8) {
                ForEach(view.ballots, id: \.self) { line in
                    Text(line)
                        .font(Theme.rounded(14, .heavy))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .stickerCapsule(Theme.gold)
                        .padding(.bottom, 3)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: view.ballots)
        }
    }

    /// What the talk is for, in one line, for whoever is looking.
    private var talkDetail: String {
        if view.role != nil && !view.alive {
            return L("night.talk.detail.out")
        }
        if timed {
            return L("night.talk.detail.timed")
        }
        return L(ctx.pass ? "night.talk.detail.pass" : "night.talk.detail")
    }

    /// What a phone that is not voting says while the votes come in.
    private var voteDetail: String {
        if view.role == nil {
            return L("night.vote.table")
        }
        if !view.alive {
            if isGhost {
                return L("night.ghost.done.detail")
            }
            return L("night.vote.out")
        }
        return view.votedFor.map { L("night.vote.mine", ["name": $0]) } ?? L("night.vote.secret")
    }

    @ViewBuilder
    private var vote: some View {
        clockBar
        if view.role != nil, view.alive, !view.acted {
            PartyHeadline(L("night.vote.title"), detail: L(timed ? "night.vote.detail.timed" : "night.vote.detail"))
            stakesPill
            ballotList
            PartyPicker(
                choices: view.choices.map { PartyChoice(seat: $0, name: name($0)) },
                accent: PartyGame.night.accent,
                confirmKey: "night.confirm.vote"
            ) { seat in
                send(.pick(seat))
            }
            Button(L("night.vote.skip")) {
                send(.skip)
            }
            .buttonStyle(BigButtonStyle.plain)
        } else {
            if ghostTurn {
                ghostPicker
            } else {
                PartyHeadline(L("night.vote.waiting"), detail: voteDetail)
            }
            HostLine(text: voteLine)
            ballotList
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
            if isTable {
                townBoard
            }
            ghostCard
            myRoleStrip
        }
    }

    @ViewBuilder
    private var verdict: some View {
        if let news = view.news {
            if let out = news.out {
                NightFate(
                    title: L("night.verdict.out", ["name": out]),
                    detail: news.outRole.map { L("night.wasA", ["role": $0.title]) } ?? "",
                    icon: news.outRole?.icon ?? PartyGame.night.icon,
                    color: news.outRole == .devil ? Theme.success : Theme.danger
                )
            } else {
                NightFate(
                    title: L("night.verdict.none"),
                    detail: L("night.verdict.none.\((news.noneReason ?? .tie).rawValue)"),
                    icon: PartyGame.night.icon,
                    color: Theme.surface2
                )
            }
            HostLine(text: verdictLine(news))
        }
        if !tally.isEmpty {
            PartySection(L("night.votes"))
            NightTally(lines: tally)
        }
        ballotList
        townBoard
        ghostCard
        myRoleStrip
        if ctx.isHost {
            Button(L("night.next")) {
                send(.nextNight)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.night.accent))
            .accessibilityIdentifier("night-next")
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The day's vote, most votes first, with the votes for nobody at the bottom.
    private var tally: [NightTally.Line] {
        var lines = view.seats
            .filter { ($0.votes ?? 0) > 0 }
            .sorted { ($0.votes ?? 0) > ($1.votes ?? 0) }
            .map { NightTally.Line(id: String($0.seat), name: $0.name, votes: $0.votes ?? 0, out: $0.name == view.news?.out) }
        if view.nobodyVotes > 0 {
            lines.append(NightTally.Line(id: "nobody", name: L("night.nobody"), votes: view.nobodyVotes, out: false))
        }
        return lines
    }

    @ViewBuilder
    private var over: some View {
        // The move that ended the game: a last whacking, or the vote that settled it.
        if let news = view.news, let out = news.out {
            PartyBanner(
                title: L(news.byVote ? "night.verdict.out" : "night.morning.out", ["name": out]),
                detail: news.outRole.map { L("night.wasA", ["role": $0.title]) } ?? "",
                color: news.byVote && news.outRole == .devil ? Theme.success : Theme.danger,
                icon: news.outRole?.icon ?? PartyGame.night.icon
            )
        }
        if let winner = view.winner {
            NightFate(
                title: L("night.win.\(winner.rawValue)"),
                detail: L("night.win.\(winner.rawValue).detail"),
                icon: winnerRole(winner).icon,
                color: winner == .guests ? Theme.success : winnerRole(winner).color
            )
            .overlay(alignment: .top) {
                ConfettiBurst(colors: winnerColors(winner))
                    .frame(height: 560)
                    .offset(y: -60)
                    .allowsHitTesting(false)
            }
            HostLine(text: overLine(winner))
        } else {
            // The host ended the game early: no side wins, and every role comes out.
            NightFate(
                title: L("night.win.none"),
                detail: L("night.mafiaLeft", ["n": String(view.mafiaLeft)]),
                icon: PartyGame.night.icon,
                color: Theme.surface2
            )
        }
        PartySection(L("night.everyone"))
        ForEach(Array(view.seats.enumerated()), id: \.element.id) { item in
            NightRoleRow(seat: item.element, fate: fate(item.element), won: view.winner.map { item.element.role?.won($0) ?? false } ?? false)
                .partyPop(delay: Double(min(item.offset, 10)) * 0.12)
        }
        if !view.notes.isEmpty {
            PartySection(L("night.notes"))
            ForEach(view.notes, id: \.self) { line in
                PartyNote(line)
            }
        }
        if view.saves > 0 {
            PartyPill(
                text: view.saves == 1 ? L("night.saves.one") : L("night.saves", ["n": String(view.saves)]),
                color: NightRules.Role.angel.color
            )
        }
        ghostEnding
        if !onTV {
            NightAwardsButton(result: NightResult.mafia(view))
        }
        PartyNote(L("night.again.note"))
        if ctx.isHost {
            PartyAgainButtons(ctx: ctx, accent: PartyGame.night.accent, again: PartyCoder.encode(NightRules.Action.again))
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The host on how it ended, naming the Mafia (or the Jester).
    private func overLine(_ winner: NightRules.Winner) -> String? {
        let named: NightRules.Role = winner == .crasher ? .crasher : .devil
        let names = view.seats.filter { $0.role == named }.map(\.name)
        return HostSays("night.over.\(winner.rawValue)", ["name": PartyNames.list(names)], salt: view.seats.map(\.name).joined() + String(view.day))
    }

    /// The face of the winning side: the Mafia, the Jester, or the Doctor for the town.
    private func winnerRole(_ winner: NightRules.Winner) -> NightRules.Role {
        switch winner {
        case .devils: return .devil
        case .crasher: return .crasher
        case .guests: return .angel
        }
    }

    private func winnerColors(_ winner: NightRules.Winner) -> [Color] {
        switch winner {
        case .devils: return [Theme.danger, PartyGame.night.accent, .white]
        case .crasher: return [Theme.pink, Theme.gold, .white]
        case .guests: return [Theme.success, Theme.gold, PartyGame.night.accent2, .white]
        }
    }

    /// How a player's night ended, for the role reveal.
    private func fate(_ seat: NightRules.Seat) -> String {
        guard !seat.alive, let day = seat.outDay else {
            return L("night.fate.alive")
        }
        return L(seat.outByVote == true ? "night.fate.voted" : "night.fate.whacked", ["n": String(day)])
    }

    // MARK: Ghosts

    /// This phone's player is out and guessing who is Mafia.
    private var isGhost: Bool {
        view.ghostPoints != nil
    }

    /// The ghost still has this round's guess to make.
    private var ghostTurn: Bool {
        !(view.ghostChoices ?? []).isEmpty
    }

    @ViewBuilder
    private var ghostPicker: some View {
        PartyHeadline(L("night.ghost.title"), detail: L("night.ghost.detail"))
        PartyPicker(
            choices: (view.ghostChoices ?? []).map { PartyChoice(seat: $0, name: name($0)) },
            accent: PartyGame.night.accent,
            confirmKey: "night.ghost.confirm"
        ) { seat in
            send(.ghost(seat))
        }
    }

    /// At the end: the best ghost for the whole room, then this ghost's own guesses, all marked.
    @ViewBuilder
    private var ghostEnding: some View {
        if let best = view.bestGhost {
            PartyPill(text: best, color: PartyGame.night.accent)
                .accessibilityIdentifier("night-best-ghost")
        }
        ghostCard
    }

    /// The ghost's points and every guess so far. Nobody else's phone shows this.
    @ViewBuilder
    private var ghostCard: some View {
        if let points = view.ghostPoints {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("night.ghost.points", ["n": String(points)]))
                    .font(Theme.rounded(16, .black))
                    .accessibilityIdentifier("night-ghost-points")
                ForEach(view.ghostLog ?? [], id: \.self) { line in
                    Text(line)
                        .font(Theme.rounded(13, .bold))
                        .opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .sticker(Theme.surface2, radius: 16, depth: 3, line: 2.5)
            .padding(.bottom, 3)
        }
    }

    // MARK: Pieces

    /// The morning's big news: who got whacked, or who made it.
    @ViewBuilder
    private func nightNews(_ news: NightRules.News) -> some View {
        if let out = news.out {
            NightFate(
                title: L("night.morning.out", ["name": out]),
                detail: news.outRole.map { L("night.wasA", ["role": $0.title]) } ?? "",
                icon: news.outRole?.icon ?? PartyGame.night.icon,
                color: Theme.danger
            )
        } else {
            NightFate(
                title: L("night.morning.safe"),
                detail: L(news.saved ? "night.morning.saved" : news.slept ? "night.morning.slept" : "night.morning.quiet"),
                icon: NightRules.Role.angel.icon,
                color: Theme.success
            )
        }
    }

    private func name(_ seat: Int) -> String {
        view.seats.first { $0.seat == seat }?.name ?? ""
    }

    private func roleCard(_ role: NightRules.Role) -> some View {
        VStack(spacing: 12) {
            Text(L("night.youAre"))
                .font(Theme.rounded(15, .heavy))
                .opacity(0.7)
            StickerIcon(name: role.icon, size: 104)
            Text(role.title)
                .font(Theme.rounded(38, .black))
                .foregroundStyle(role == .devil ? Theme.danger : Theme.ink)
                .accessibilityIdentifier("night-role")
            Text(role.goal)
                .font(Theme.rounded(16, .bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !view.partners.isEmpty {
                Text(L("night.partners", ["names": view.partners.joined(separator: ", ")]))
                    .font(Theme.rounded(15, .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .stickerCapsule(Theme.danger)
            }
            Text(lineup)
                .font(Theme.rounded(13, .bold))
                .opacity(0.7)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.ink)
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 300)
        .sticker(Theme.paper, radius: 28, depth: 6)
        .padding(.bottom, 6)
    }

    /// Your role, any fellow Mafia, and the Detective's notes, any time you need a reminder.
    @ViewBuilder
    private var myRoleStrip: some View {
        if let role = view.role {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    StickerIcon(name: role.icon, size: 34)
                    Text(view.alive ? L("night.stillA", ["role": role.title]) : L(isGhost ? "night.ghost.strip" : "night.youreOut"))
                        .font(Theme.rounded(14, .heavy))
                    Spacer(minLength: 0)
                }
                if !view.partners.isEmpty {
                    Text(L("night.partners", ["names": view.partners.joined(separator: ", ")]))
                        .font(Theme.rounded(13, .bold))
                        .opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(view.findings, id: \.self) { line in
                    Text(line)
                        .font(Theme.rounded(13, .bold))
                        .opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .sticker(Theme.surface2, radius: 16, depth: 3, line: 2.5)
            .padding(.bottom, 3)
        }
    }

    /// Everyone at the table: who is still in, and the role of everyone who is out.
    /// Topped with the head count and how many Mafia are still hiding among them.
    private var townBoard: some View {
        let still = view.seats.filter(\.alive).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                NightChip(glyph: "people", text: L("night.alive", ["n": String(still)]), color: Theme.surface2)
                NightChip(glyph: "masks", text: L("night.mafiaLeft", ["n": String(view.mafiaLeft)]), color: Theme.danger)
                Spacer(minLength: 0)
            }
            FlowLayout(spacing: 8) {
                ForEach(view.seats) { seat in
                    NightSeatChip(seat: seat)
                }
            }
        }
        .padding(.top, 4)
    }
}

/// The night's waiting line: only a head count, so nobody learns who still has something to do.
/// The host may still move on without them.
private struct NightWaiting: View {
    let left: Int
    let ctx: PartyContext
    let skip: () -> Void

    var body: some View {
        if left > 0 {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(.white)
                    Text(L("night.waitingCount", ["n": String(left)]))
                        .font(Theme.rounded(15, .heavy))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if ctx.isHost && !ctx.pass {
                    Button(L("party.dontWait")) {
                        skip()
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                }
            }
            .padding(.top, 4)
        }
    }
}

/// A big reveal: who got whacked, who got voted out, who won. Slams in after the drumroll.
private struct NightFate: View {
    let title: String
    let detail: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 10) {
            StickerIcon(name: icon, size: 96)
                .partyPop(delay: 0.1, slam: true)
            Text(title)
                .font(Theme.rounded(30, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !detail.isEmpty {
                Text(detail)
                    .font(Theme.rounded(17, .heavy))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity)
        .sticker(color, radius: 26, depth: 6)
        .padding(.bottom, 6)
        .partyPop()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("party-banner")
    }
}

/// A small label with a glyph, for the head count above the town.
private struct NightChip: View {
    let glyph: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Glyph(glyph, size: 15)
            Text(text)
                .font(Theme.rounded(14, .heavy))
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .stickerCapsule(color)
        .padding(.bottom, 3)
    }
}

/// One person in the town: a bright name while they're in, their role once they're out.
private struct NightSeatChip: View {
    let seat: NightRules.Seat

    var body: some View {
        HStack(spacing: 6) {
            if !seat.alive, let role = seat.role {
                StickerIcon(name: role.icon, size: 22)
            }
            Text(seat.name)
                .font(Theme.rounded(15, .bold))
                .strikethrough(!seat.alive)
                .lineLimit(1)
            if !seat.alive, let role = seat.role {
                Text(role.title)
                    .font(Theme.rounded(12, .black))
                    .foregroundStyle(role.color)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(seat.alive ? Theme.ink : Color.white.opacity(0.65))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .stickerCapsule(seat.alive ? Theme.paper : Theme.surface)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
    }
}

/// The day's votes as bars that grow, the one who went out in gold.
private struct NightTally: View {
    struct Line: Identifiable {
        let id: String
        let name: String
        let votes: Int
        let out: Bool
    }

    let lines: [Line]
    @State private var grown = !PartyFX.slow

    var body: some View {
        let top = max(1, lines.map(\.votes).max() ?? 1)
        VStack(spacing: 6) {
            ForEach(Array(lines.enumerated()), id: \.element.id) { item in
                let line = item.element
                let share = grown ? Double(line.votes) / Double(top) : 0
                HStack(spacing: 10) {
                    Text(line.name)
                        .font(Theme.rounded(16, .heavy))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(String(line.votes))
                        .font(Theme.rounded(20, .black))
                        .monospacedDigit()
                }
                .foregroundStyle(line.out ? Theme.ink : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(alignment: .leading) {
                    GeometryReader { box in
                        Rectangle()
                            .fill(line.out ? Color.white.opacity(0.35) : PartyGame.night.accent.opacity(0.6))
                            .frame(width: box.size.width * share)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .sticker(line.out ? Theme.gold : Theme.surface2, radius: 16, depth: 3, line: 2.5)
                .padding(.bottom, 3)
                .partyPop(delay: Double(item.offset) * 0.15)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 1.0, dampingFraction: 0.85).delay(0.35)) {
                grown = true
            }
        }
    }
}

/// One line of the final role reveal: the role, the name, and how their night ended.
private struct NightRoleRow: View {
    let seat: NightRules.Seat
    let fate: String
    let won: Bool

    var body: some View {
        HStack(spacing: 12) {
            StickerIcon(name: seat.role?.icon ?? PartyGame.night.icon, size: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(seat.name)
                    .font(Theme.rounded(17, .heavy))
                    .lineLimit(1)
                Text(fate)
                    .font(Theme.rounded(12.5, .semibold))
                    .opacity(0.8)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text(seat.role?.title ?? "")
                .font(Theme.rounded(16, .black))
                .foregroundStyle(won ? Theme.ink : (seat.role?.color ?? .white))
                .lineLimit(1)
        }
        .foregroundStyle(won ? Theme.ink : .white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .sticker(won ? Theme.gold : Theme.surface2, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
    }
}
