import SwiftUI

// Blend In, the imposter game: everyone gets the same secret word except the Imposter, who
// only knows the topic. Everyone says one word about it in turn, the room talks it over, then
// votes. In a room of thirteen or more the turns would take all night, so everyone types their
// word at the same time and the words flip over together on a wall. The Imposter wins the round
// by not being voted out, or by guessing the word after getting caught. Otherwise the room wins.
// Groups of seven or more get two Imposters, thirteen or more get three, and in Undercover mode
// the Imposters get a near-miss word and don't know it. A game is a set number of rounds, and
// the last one is Double Agent: nobody knows whether there are zero, one or two Imposters, and
// points count double.
//
// On everyone's phone every turn, the talk, the vote and the caught Imposter's guess run on a
// clock, so nobody can stall the room. One phone passed around is never timed.

struct BlendTopic: Codable {
    let name: String
    let words: [String]
    /// Near-miss pairs for Undercover mode, like Lifeguard and Surfer: one becomes the secret,
    /// the other the Imposters' word. Optional, so older files without pairs still load.
    let pairs: [[String]]?

    init(name: String, words: [String], pairs: [[String]]? = nil) {
        self.name = name
        self.words = words
        self.pairs = pairs
    }

    // Field by field, so a file without pairs still reads.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decode(String.self, forKey: .name)
        words = try values.decode([String].self, forKey: .words)
        pairs = try? values.decodeIfPresent([[String]].self, forKey: .pairs)
    }

    /// The pairs that can be used: two different words each.
    var nearMisses: [[String]] {
        (pairs ?? []).compactMap { pair in
            let two = Array(pair.prefix(2))
            return two.count == 2 && two[0] != two[1] ? two : nil
        }
    }
}

struct BlendFile: Codable {
    let topics: [BlendTopic]
    /// Grown-up topics, mixed in on a wild night.
    var wild: [BlendTopic]? = nil
}

final class BlendRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case reveal, clues, vote, guess, result, over
    }

    struct Voter: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        var voted: Bool
        /// Only filled in once the votes are counted.
        var votes: Int?
        var votedFor: String?
        /// Who they voted for once the votes are counted: a seat, or `BlendRules.nobody`.
        var target: Int?
        /// Dropped out or sitting out: nobody waits on them, and they are not on the ballot.
        var away: Bool
        var id: Int { seat }
    }

    /// Why someone scored in a round.
    enum Reason: String, Codable {
        /// Voted for an Imposter.
        case found
        /// Voted that there was no Imposter, in a final round that had none.
        case cleared
        /// An Imposter the room did not vote out.
        case escaped
        /// A caught Imposter who guessed the word.
        case stole
    }

    /// Who won the round. Nil in a final round that had no Imposter.
    enum Verdict: String, Codable {
        /// The room voted out an Imposter, who then missed the word.
        case room
        /// Nobody voted an Imposter out, or the one who got caught guessed the word.
        case imposters
    }

    /// Points that landed this round, and why.
    struct Gain: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let points: Int
        let reason: Reason
        var id: String { String(seat) + reason.rawValue }
    }

    /// A line in the case files at the end of a game, like the Imposter who got away the most.
    struct Award: Codable, Equatable, Identifiable {
        /// "escapes", "steals", "finds" or "suspect".
        let kind: String
        /// Everyone tied for it, joined with an ampersand.
        let names: String
        let count: Int
        var id: String { kind }
    }

    /// One player's card on the wall of words.
    struct Clue: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        /// What they typed. Nil when they sent nothing in time.
        let word: String?
        /// Their words from the laps before this one.
        let before: [String]
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        /// Rounds in a game. The host can end it sooner.
        var rounds: Int
        /// The final round: Double Agent. Nobody knows how many Imposters there are, and points double.
        var double: Bool
        var topic: String
        /// Who said the first word this lap.
        var starter: String
        /// Who says their word when, starting with the starter. Only players who are still here.
        var order: [String]
        /// Whose turn it is to say a word. Nil once everyone has had a turn: the room talks it over.
        var speaker: String?
        var lap: Int
        var voters: [Voter]
        /// The seats that can be voted for. On everyone's phone that is the whole room, even
        /// someone whose phone dropped out: they are still sitting right there.
        var ballot: [Int]
        var scores: [PartyScore]
        var waitingFor: [String]
        /// How many Imposters this round. Hidden (zero) during a Double Agent round until the end.
        var imposters: Int
        var undercover: Bool
        /// Games played with this group, so a new game's first round gets its own drumroll.
        var games: Int
        /// After the vote: nobody had the most votes on their own.
        var tie: Bool
        /// After the vote: nobody voted at all.
        var noVotes: Bool
        /// After the vote: most of the room said there was no Imposter.
        var calledNobody: Bool
        /// After the vote: the player the room voted out when it got the wrong one.
        var outName: String?
        /// One phone: someone got caught and the table sees it before the phone goes to them.
        var guessHandoff: Bool
        /// Where the game is. Skips and time-ups sent for an earlier step are ignored.
        var step: Int
        /// Seconds on the clock for this step (zero for no clock), and which clock it is.
        /// The clock number goes up whenever a clock starts again, so every screen restarts it.
        var timeLimit: Int
        var clock: Int
        // This seat only.
        /// One phone: this player forgot their word and gets another look.
        var rechecking: Bool
        var seat: Int
        /// It is this seat's turn to say a word.
        var myTurn: Bool
        /// The word on this phone. In Undercover mode an Imposter sees a near-miss word here.
        var word: String?
        /// True once this phone knows it is an Imposter.
        var isFaker: Bool
        /// For an Imposter who knows: a few loose words from the topic to lean on. Never the secret.
        var hints: [String]
        var seen: Bool
        var myVote: Int?
        var options: [String]
        // After the vote.
        var fakerName: String?
        var fakerSeats: [Int]
        var caughtName: String?
        var escapedName: String?
        var secret: String?
        var decoy: String?
        var caught: Bool
        /// The caught Imposter guessed the word.
        var stole: Bool
        /// Who won the round, once it is over.
        var verdict: Verdict?
        var fakerGuess: String?
        /// The points that landed this round, Imposters first.
        var gains: [Gain]
        /// The case files, at the end of a game.
        var awards: [Award]
        // Big rooms. Optional, so a phone on an older build still reads the rest.
        /// True while everyone types their word at the same time, false once the words are up.
        /// Nil when the words are said out loud in turn.
        var writing: Bool? = nil
        /// Everyone's words, from the moment they flip over until the round is settled.
        var wall: [Clue]? = nil
        /// The word this phone sent.
        var myClue: String? = nil
    }

    enum Action: Codable, Equatable {
        case seen
        /// A seat, or `BlendRules.nobody` in the final round.
        case vote(Int)
        case guess(String)
        case anotherLap
        case startVote
        case next
        case end
        case again
        case skipWaiting(step: Int)
        /// One phone: this player forgot their word. The phone goes to them for another look.
        case forgot(Int)
        /// One phone: the table has seen who got caught. The phone goes to them for their guess.
        case ready
        /// The speaker said their word, or the host moves on to the next speaker.
        case spoke(clock: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
        /// Big rooms: this player's one word, typed.
        case clue(String)
    }

    /// Groups this big get two Imposters.
    static let twoImpostersFrom = 7
    /// And a real crowd gets three.
    static let threeImpostersFrom = 13

    /// Names in a row: "Ben & Finn", or "Ben, Finn & Lena".
    static func listed(_ names: [String]) -> String {
        guard names.count > 2 else { return names.joined(separator: " & ") }
        return names.dropLast().joined(separator: ", ") + " & " + names[names.count - 1]
    }

    static func imposterCount(players: Int) -> Int {
        players >= threeImpostersFrom ? 3 : players >= twoImpostersFrom ? 2 : 1
    }
    /// A vote for nobody: there is no Imposter. Only in the final round.
    static let nobody = -2
    static let findPoints = 1
    /// An Imposter nobody voted out wins the round outright.
    static let escapePoints = 3
    /// A caught Imposter who guesses the word wins it too, and the votes that caught them score nothing.
    static let stealPoints = 2
    /// The final round counts this many times over.
    static let finalTimes = 2
    /// A soft clock for each speaker's one word. When it runs out the next one is up.
    static let speakSeconds = 15
    /// From this many players everyone types their word at the same time instead of taking turns.
    static let togetherFrom = 13
    /// The clock for typing it.
    static let writeSeconds = 30
    /// The longest word that is kept, and the most the text box takes.
    static let maxClue = 20
    static let maxDraft = 24
    static let voteSeconds = 30
    static let guessSeconds = 25

    /// Rounds in a game: five, and a round each in bigger groups, up to eight.
    static func rounds(players: Int) -> Int {
        // A big room takes longer over every round, so it plays fewer of them.
        if players >= threeImpostersFrom { return 5 }
        if players >= crowdRoundsFrom { return 6 }
        return min(max(players, 5), 8)
    }

    /// From this many players a game is six rounds, and five once there are three Imposters.
    static let crowdRoundsFrom = 9
    /// Taking turns in a big room, only this many give a clue each round. Everyone still talks and votes.
    static let speakerCap = 8
    /// The room size from which that cap applies.
    static let crowdSpeakersFrom = 11

    /// The talk after everyone has said a word. Bigger rooms get longer.
    static func debateSeconds(players: Int) -> Int {
        players >= threeImpostersFrom ? 90 : players >= twoImpostersFrom ? 75 : 60
    }

    /// A typed clue the way the room sees it: the first word only, and not a long one.
    /// Nil when nothing was typed.
    static func tidy(_ text: String) -> String? {
        guard let first = text.split(whereSeparator: { $0.isWhitespace }).first else { return nil }
        return String(first.prefix(maxClue))
    }

    /// True when a clue is the player's own word, or that word with an ending stuck on.
    static func givesAway(_ clue: String, word: String?) -> Bool {
        let secret = plain(word ?? "")
        return !secret.isEmpty && plain(clue).hasPrefix(secret)
    }

    private static func plain(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    let game = PartyGame.blend
    private(set) var players: [String]
    let undercover: Bool
    /// One phone passed around: the table sees who got caught before the phone goes to them,
    /// and nothing is timed.
    let onePhone: Bool
    let rounds: Int
    private let topics: [BlendTopic]
    private(set) var games = 0
    /// One phone: the player getting another look at their word.
    private var recheck: Int?
    /// One phone: false until the table has seen who got caught.
    private var guessReady = true
    private var recent: [Int] = []
    private(set) var phase = Phase.reveal
    private(set) var round = 0
    private var topic = 0
    private(set) var secret = ""
    private(set) var decoy = ""
    private(set) var fakers: [Int] = []
    /// Players who have been an Imposter since everyone last had a turn at it.
    private var dealt: Set<Int> = []
    private var hints: [String] = []
    private var starter = 0
    private var lap = 1
    /// The speaking order for this lap, and whose turn it is. Nil once everyone has spoken.
    private var lapOrder: [Int] = []
    /// How many clues each seat has given this game, so the turns go round a big room fairly.
    private var spoken: [Int] = []
    private(set) var speaking: Int?
    /// This lap's words are typed by everyone at the same time.
    private var together = false
    /// Everyone is typing right now.
    private(set) var writing = false
    /// The words typed this lap, and the ones from the laps before it.
    private(set) var written: [Int: String] = [:]
    private var past: [Int: [String]] = [:]
    private var seen: Set<Int> = []
    private(set) var votes: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var away: Set<Int> = []
    private var options: [String] = []
    /// The Imposter the group voted out, if the vote found one.
    private(set) var caughtSeat: Int?
    private var fakerGuess: String?
    /// Which clock is running. Goes up every time a step or a turn starts, or gets more time.
    private(set) var clock = 0
    /// The points that landed in the round just finished.
    private(set) var gained: [Gain] = []
    // For the case files at the end of a game.
    private var escapes: [Int]
    private var steals: [Int]
    private var finds: [Int]
    /// Votes a player took while they knew the word.
    private var suspicion: [Int]

    init?(players: [String], topics: [BlendTopic], undercover: Bool = false, onePhone: Bool = false) {
        let usable = topics.filter { $0.words.count >= 9 }
        guard players.count >= PartyGame.blend.minPlayers, !usable.isEmpty else { return nil }
        self.players = players
        self.topics = usable
        self.undercover = undercover
        self.onePhone = onePhone
        self.rounds = BlendRules.rounds(players: players.count)
        let zeros = Array(repeating: 0, count: players.count)
        self.scores = zeros
        self.escapes = zeros
        self.steals = zeros
        self.finds = zeros
        self.suspicion = zeros
        startRound()
    }

    /// Somebody walked in mid-game. They take the next seat and play from this moment: they
    /// see this round's word like everyone else and can vote, and from the next round they
    /// can be an Imposter too.
    func admit(_ name: String) -> Bool {
        guard !onePhone, phase != .over, players.count < PartyGame.blend.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        escapes.append(0)
        steals.append(0)
        finds.append(0)
        suspicion.append(0)
        return true
    }

    /// The first Imposter. Most rounds have only one.
    var faker: Int { fakers.first ?? 0 }
    /// The last round of a game: Double Agent.
    var isFinal: Bool { round >= rounds }
    private var caught: Bool { caughtSeat != nil }
    private var seats: Range<Int> { 0..<players.count }
    private var present: [Int] { seats.filter { !away.contains($0) } }

    /// Where the game is: the game, the round and the phase.
    var step: Int {
        games * 1000 + round * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// Seconds on the clock right now. Nothing is timed on one phone.
    var timeLimit: Int {
        guard !onePhone else { return 0 }
        switch phase {
        case .clues:
            if writing {
                return PartyTimer.seconds(BlendRules.writeSeconds)
            }
            return PartyTimer.seconds(speaking != nil ? BlendRules.speakSeconds : BlendRules.debateSeconds(players: players.count))
        case .vote: return PartyTimer.seconds(BlendRules.voteSeconds)
        case .guess: return PartyTimer.seconds(BlendRules.guessSeconds)
        default: return 0
        }
    }

    /// Moves to a step and starts its clock.
    private func go(_ next: Phase) {
        phase = next
        clock += 1
    }

    private func startRound() {
        round += 1
        // Avoid the last few topics.
        var choices = Array(topics.indices).filter { !recent.contains($0) }
        if choices.isEmpty {
            recent = []
            choices = Array(topics.indices)
        }
        topic = choices.randomElement() ?? 0
        recent.append(topic)
        PartyMemory.remember(.blend, topics[topic].name)
        if recent.count > min(6, topics.count - 1) {
            recent.removeFirst()
        }
        let words = topics[topic].words.shuffled()
        secret = words[0]
        decoy = words[1]
        // Undercover works best with a real near miss, so the Imposters' word fits the clues too.
        if undercover, let pair = topics[topic].nearMisses.randomElement() {
            let order = pair.shuffled()
            secret = order[0]
            decoy = order[1]
        }
        // Help for a nervous Imposter: loose words from the topic, never the secret.
        hints = Array(topics[topic].words.filter { $0 != secret && $0 != decoy }.shuffled().prefix(3))
        var count = BlendRules.imposterCount(players: players.count)
        if isFinal {
            // Double Agent: zero, one or two Imposters, and nobody is told which.
            let most = players.count >= 4 ? 2 : 1
            count = [0, 1, 1, 2].filter { $0 <= most }.randomElement() ?? 1
        }
        // Everyone here gets a turn as the Imposter before anyone gets a second one.
        let here = present.isEmpty ? Array(seats) : present
        var pool = here.filter { !dealt.contains($0) }.shuffled()
        if pool.count < count {
            dealt = []
            let rest = here.filter { !pool.contains($0) }.shuffled()
            pool += rest
        }
        fakers = Array(pool.prefix(count)).sorted()
        dealt.formUnion(fakers)
        // Anyone can go first, Imposters too, so going first gives nothing away.
        starter = here.randomElement() ?? 0
        lap = 1
        lapOrder = []
        speaking = nil
        together = false
        writing = false
        written = [:]
        past = [:]
        seen = []
        votes = [:]
        options = []
        caughtSeat = nil
        fakerGuess = nil
        recheck = nil
        guessReady = true
        gained = []
        go(.reveal)
    }

    /// Everyone here, around the room from the starter.
    private func aroundTheRoom() -> [Int] {
        let here = present
        return here.filter { $0 >= starter } + here.filter { $0 < starter }
    }

    /// Who gives a clue this lap, in order. A small room: everyone. A big room: the starter
    /// and the people who have spoken least so far, so nobody sits through twenty clues.
    private func speakers() -> [Int] {
        let room = aroundTheRoom()
        guard !onePhone, room.count >= BlendRules.crowdSpeakersFrom else { return room }
        while spoken.count < players.count {
            spoken.append(0)
        }
        var picked: Set<Int> = room.contains(starter) ? [starter] : []
        let rest = room.filter { !picked.contains($0) }.shuffled().sorted { spoken[$0] < spoken[$1] }
        picked.formUnion(rest.prefix(max(0, BlendRules.speakerCap - picked.count)))
        for seat in picked {
            spoken[seat] += 1
        }
        return room.filter { picked.contains($0) }
    }

    /// Everyone has their card: the first speaker is up, or the whole room starts typing.
    private func startClues() {
        recheck = nil
        startLap()
        go(.clues)
    }

    /// Deals out the lap. A big room types its words all at once; a smaller one takes turns.
    private func startLap() {
        together = !onePhone && players.count >= BlendRules.togetherFrom
        written = [:]
        writing = together
        lapOrder = together ? aroundTheRoom() : speakers()
        speaking = together ? nil : lapOrder.first
    }

    /// The typing is over: every word goes up at once, and the talk starts.
    private func showWall() {
        guard writing else { return }
        writing = false
        clock += 1
    }

    /// The wall of words, around the room from the starter. Nil while people are still typing,
    /// and when nobody sent anything.
    private var wall: [Clue]? {
        let shown: [Phase] = [.clues, .vote, .guess]
        guard together, !writing, shown.contains(phase), !(written.isEmpty && past.isEmpty) else { return nil }
        // Someone who walked in while the room was typing goes last.
        let late = seats.filter { !lapOrder.contains($0) }
        // A phone that dropped out without a word is not on the wall: an empty card looks guilty.
        let up = (lapOrder + late).filter { written[$0] != nil || !away.contains($0) }
        return up.map { Clue(seat: $0, name: players[$0], word: written[$0], before: past[$0] ?? []) }
    }

    /// The word on a player's card. An Imposter has none, or the near miss in Undercover mode.
    private func card(for seat: Int) -> String? {
        guard fakers.contains(seat) else { return secret }
        return undercover ? decoy : nil
    }

    /// The next speaker in this lap who is still here, or the talk once everyone has spoken.
    private func nextSpeaker() {
        if let now = speaking, let index = lapOrder.firstIndex(of: now) {
            speaking = lapOrder[(index + 1)...].first(where: { !away.contains($0) })
        } else {
            speaking = nil
        }
        clock += 1
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .reveal: return !seen.contains(seat)
        case .clues: return seat == recheck || (writing && written[seat] == nil)
        case .vote: return votes[seat] == nil
        case .guess: return seat == caughtSeat && fakerGuess == nil && guessReady
        default: return false
        }
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        switch phase {
        case .reveal: return L("blend.step.card")
        case .clues: return L("blend.step.recheck")
        case .vote: return L("blend.step.vote")
        case .guess: return L("blend.step.guess")
        default: return ""
        }
    }

    /// The host can stop the game whenever it is under way and see the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Straight to the final scores as they stand. A round still being played is dropped:
    /// points only land when a round ends, so nobody scores for it. A finished round keeps its points.
    func finishNow() {
        guard canFinish else { return }
        if phase != .result {
            votes = [:]
            caughtSeat = nil
            fakerGuess = nil
            gained = []
        }
        recheck = nil
        speaking = nil
        writing = false
        guessReady = true
        go(.over)
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        // One phone: every Imposter in the round sat out, so there is nobody left to catch.
        // The round is dealt again for the people still at the table.
        let open: [Phase] = [.reveal, .clues, .vote]
        if isAway, onePhone, open.contains(phase), !fakers.isEmpty,
           fakers.allSatisfy({ away.contains($0) }), present.count >= 2 {
            round -= 1
            startRound()
            return
        }
        moveOnIfReady()
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case .seen:
            guard seats.contains(seat) else { return }
            if phase == .reveal {
                seen.insert(seat)
                moveOnIfReady()
            } else if phase == .clues, seat == recheck {
                recheck = nil
            }
        case let .forgot(target):
            guard host, phase == .clues, seats.contains(target), !away.contains(target) else { return }
            recheck = target
        case .ready:
            guard host, phase == .guess, !guessReady else { return }
            guessReady = true
            clock += 1
        case let .vote(target):
            let allowed = seats.contains(target) || (target == BlendRules.nobody && isFinal)
            guard phase == .vote, seats.contains(seat), allowed, target != seat else { return }
            votes[seat] = target
            moveOnIfReady()
        case let .guess(word):
            guard phase == .guess, seat == caughtSeat, guessReady, fakerGuess == nil else { return }
            fakerGuess = word
            finishRound()
        case let .spoke(which):
            // The speaker or the host, once per turn: a double tap does not skip anyone.
            guard phase == .clues, which == clock, let now = speaking, host || seat == now else { return }
            nextSpeaker()
        case let .clue(text):
            // Once per lap. The word itself is refused, judged only by the card this player holds,
            // so an Imposter who types the secret by luck learns nothing from it.
            guard phase == .clues, writing, seats.contains(seat), written[seat] == nil,
                  let word = BlendRules.tidy(text), !BlendRules.givesAway(text, word: card(for: seat)) else { return }
            written[seat] = word
            moveOnIfReady()
        case .anotherLap:
            guard host, phase == .clues, !writing else { return }
            for (author, word) in written {
                past[author, default: []].append(word)
            }
            lap += 1
            startLap()
            clock += 1
        case .startVote:
            guard host, phase == .clues else { return }
            startVote()
        case let .skipWaiting(at):
            guard host, at == step else { return }
            switch phase {
            case .reveal:
                startClues()
            case .clues:
                // Only the typing has anyone to wait for. The talk has its own button.
                showWall()
            case .vote:
                countVotes()
            case .guess:
                fakerGuess = ""
                finishRound()
            default:
                break
            }
        case let .timeUp(at, which):
            // Accepted once: the clock moves on, so a second one no longer matches.
            guard host, at == step, which == clock else { return }
            switch phase {
            case .clues:
                if writing {
                    showWall()
                } else if speaking != nil {
                    nextSpeaker()
                } else {
                    startVote()
                }
            case .vote:
                countVotes()
            case .guess:
                guard guessReady, fakerGuess == nil else { return }
                fakerGuess = ""
                finishRound()
            default:
                break
            }
        case .next:
            guard host, phase == .result else { return }
            if round >= rounds {
                go(.over)
            } else {
                startRound()
            }
        case .end:
            guard host, phase == .result else { return }
            go(.over)
        case .again:
            guard host, phase == .over else { return }
            let zeros = Array(repeating: 0, count: players.count)
            scores = zeros
            escapes = zeros
            steals = zeros
            finds = zeros
            suspicion = zeros
            spoken = zeros
            round = 0
            games += 1
            startRound()
        }
    }

    private func moveOnIfReady() {
        switch phase {
        case .reveal:
            if present.allSatisfy({ seen.contains($0) }) {
                startClues()
            }
        case .clues:
            if let seat = recheck, away.contains(seat) {
                recheck = nil
            }
            // The speaker left: the next one is up.
            if let seat = speaking, away.contains(seat) {
                nextSpeaker()
            }
            // The last word is in.
            if writing, present.allSatisfy({ written[$0] != nil }) {
                showWall()
            }
        case .vote:
            if present.allSatisfy({ votes[$0] != nil }) {
                countVotes()
            }
        case .guess:
            // On one phone the caught Imposter left the table, so there is no guess. On everyone's
            // phone a dropped phone is usually back in seconds: the guess stays open until the clock runs out.
            if onePhone, let seat = caughtSeat, away.contains(seat), fakerGuess == nil {
                fakerGuess = ""
                finishRound()
            }
        default:
            break
        }
    }

    private func startVote() {
        recheck = nil
        speaking = nil
        writing = false
        go(.vote)
        // One player left has nobody to vote for.
        if present.count < 2 {
            finishRound()
            return
        }
        moveOnIfReady()
    }

    private func countVotes() {
        let leaders = PartyTally.leaders(votes)
        if leaders.count == 1, fakers.contains(leaders[0]) {
            caughtSeat = leaders[0]
        }
        if let seat = caughtSeat, !(onePhone && away.contains(seat)) {
            // The caught Imposter's own word is never one of the options in Undercover mode.
            var pool = topics[topic].words.filter { $0 != secret && !(undercover && $0 == decoy) }.shuffled()
            pool = Array(pool.prefix(7))
            options = (pool + [secret]).shuffled()
            // On one phone the table sees who got caught first, then passes them the phone.
            guessReady = !onePhone
            go(.guess)
        } else {
            finishRound()
        }
    }

    private var guessedRight: Bool {
        guard let guess = fakerGuess else { return false }
        return guess.caseInsensitiveCompare(secret) == .orderedSame
    }

    private func finishRound() {
        let times = isFinal ? BlendRules.finalTimes : 1
        var list: [Gain] = []
        // With more than one Imposter they win or lose together: once the room votes one out
        // and that one misses the word, the round is the room's and no Imposter scores.
        let roomWon = caughtSeat != nil && !guessedRight
        for seat in fakers where !roomWon {
            // One phone: an Imposter who left the table was never on the ballot, so no points
            // for slipping away. On everyone's phone a dropped phone changes nothing.
            if onePhone && seat != caughtSeat && away.contains(seat) {
                continue
            }
            if seat != caughtSeat {
                list.append(Gain(seat: seat, name: players[seat], points: BlendRules.escapePoints * times, reason: .escaped))
                escapes[seat] += 1
            } else if guessedRight {
                list.append(Gain(seat: seat, name: players[seat], points: BlendRules.stealPoints * times, reason: .stole))
                steals[seat] += 1
            }
        }
        // A vote for an Imposter scores, unless it came from the other Imposter. So does a vote
        // for nobody in a final round that had no Imposter.
        let stolen: Int? = guessedRight ? caughtSeat : nil
        for voter in seats where !fakers.contains(voter) {
            guard let target = votes[voter] else { continue }
            if fakers.contains(target) {
                finds[voter] += 1
                // A caught Imposter who guesses the word wins the round: catching them scores nothing.
                if target == stolen {
                    continue
                }
                list.append(Gain(seat: voter, name: players[voter], points: BlendRules.findPoints * times, reason: .found))
            } else if target == BlendRules.nobody && fakers.isEmpty {
                list.append(Gain(seat: voter, name: players[voter], points: BlendRules.findPoints * times, reason: .cleared))
                finds[voter] += 1
            }
        }
        for target in votes.values where seats.contains(target) && !fakers.contains(target) {
            suspicion[target] += 1
        }
        for gain in list {
            scores[gain.seat] += gain.points
        }
        gained = list
        go(.result)
    }

    /// Who won the round just finished.
    private var verdict: Verdict? {
        guard !fakers.isEmpty else { return nil }
        let beaten = fakers.filter { $0 == caughtSeat && !guessedRight }
        if beaten.isEmpty {
            return .imposters
        }
        return .room
    }

    /// Whoever has the most of something, ties together. Nil when nobody has any.
    private func award(_ kind: String, _ counts: [Int]) -> Award? {
        guard let top = counts.max(), top > 0 else { return nil }
        let names = seats.filter { counts[$0] == top }.map { players[$0] }
        return Award(kind: kind, names: names.joined(separator: " & "), count: top)
    }

    private var awards: [Award] {
        let all: [Award?] = [
            award("escapes", escapes),
            award("steals", steals),
            award("finds", finds),
            award("suspect", suspicion),
        ]
        return all.compactMap { $0 }
    }

    private func name(_ target: Int) -> String {
        target == BlendRules.nobody ? L("blend.nobody") : (seats.contains(target) ? players[target] : "")
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .result || phase == .over
        let counted = open || phase == .guess
        let voters = seats.map { index -> Voter in
            Voter(
                seat: index,
                name: players[index],
                voted: votes[index] != nil,
                votes: counted ? PartyTally.count(votes, for: index) : nil,
                votedFor: counted ? votes[index].map { name($0) } : nil,
                target: counted ? votes[index] : nil,
                away: away.contains(index)
            )
        }
        let player = seats.contains(seat)
        let imposter = player && fakers.contains(seat)
        // In Undercover mode an Imposter only finds out when caught, or when the round ends.
        let knows = imposter && (!undercover || phase == .guess || open)
        let word: String? = player ? card(for: seat) : nil
        let escaped = fakers.filter { $0 != caughtSeat }.map { players[$0] }
        let leaders = PartyTally.leaders(votes)
        let wrong: String? = open && leaders.count == 1 && seats.contains(leaders[0]) && !fakers.contains(leaders[0]) ? players[leaders[0]] : nil
        // In the clues the order is this lap's; before that, around the room from the starter.
        let order = (phase == .clues ? lapOrder : aroundTheRoom()).filter { !away.contains($0) }
        let first = order.first ?? starter
        // Double Agent keeps the head count secret until the end, Imposters included.
        let hideCount = isFinal && !open
        return View(
            phase: phase,
            round: round,
            rounds: rounds,
            double: isFinal,
            topic: topics[topic].name,
            starter: players[first],
            order: order.map { players[$0] },
            speaker: phase == .clues ? speaking.map { players[$0] } : nil,
            lap: lap,
            voters: voters,
            ballot: seats.filter { !(onePhone && away.contains($0)) },
            scores: PartyScore.ranked(players, scores),
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            imposters: hideCount ? 0 : fakers.count,
            undercover: undercover,
            games: games,
            tie: open && leaders.count > 1,
            noVotes: open && votes.isEmpty,
            calledNobody: open && leaders == [BlendRules.nobody],
            outName: wrong,
            guessHandoff: phase == .guess && !guessReady,
            step: step,
            timeLimit: timeLimit,
            clock: clock,
            rechecking: player && phase == .clues && seat == recheck,
            seat: seat,
            myTurn: player && phase == .clues && speaking == seat,
            word: word,
            isFaker: knows,
            hints: knows && (phase == .reveal || phase == .clues) ? hints : [],
            seen: seen.contains(seat),
            myVote: votes[seat],
            options: player && seat == caughtSeat && phase == .guess ? options : [],
            fakerName: open && !fakers.isEmpty ? BlendRules.listed(fakers.map { players[$0] }) : nil,
            fakerSeats: open ? fakers : [],
            caughtName: open || phase == .guess ? caughtSeat.map { players[$0] } : nil,
            escapedName: open && !escaped.isEmpty ? BlendRules.listed(escaped) : nil,
            secret: open ? secret : nil,
            decoy: open && undercover && !fakers.isEmpty ? decoy : nil,
            caught: caught,
            stole: open && caught && guessedRight,
            verdict: open ? verdict : nil,
            fakerGuess: open ? fakerGuess : nil,
            gains: open ? gained : [],
            awards: phase == .over ? awards : [],
            writing: phase == .clues && together ? writing : nil,
            wall: wall,
            myClue: player && phase == .clues ? written[seat] : nil
        )
    }

    /// Words that fit almost anything, for the pretend players.
    static let botClues = ["Classic", "Weekend", "Expensive", "Childhood", "Loud", "Tiny", "Fancy", "Summer", "Messy", "Dangerous", "Everyday", "Overrated"]

    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .reveal:
            return view.seen ? nil : .seen
        case .clues:
            if view.writing == true {
                return view.myClue == nil ? .clue(botClues.randomElement() ?? "Classic") : nil
            }
            return view.myTurn ? .spoke(clock: view.clock) : nil
        case .vote:
            guard view.myVote == nil else { return nil }
            return view.ballot.filter { $0 != view.seat }.randomElement().map { .vote($0) }
        case .guess:
            return view.options.randomElement().map { .guess($0) }
        default:
            return nil
        }
    }
}

// MARK: Screen

struct BlendScreen: View {
    let view: BlendRules.View
    let ctx: PartyContext
    @State private var peek = false
    /// The secret card has been turned over this round.
    @State private var flipped = false
    /// One phone: the table is picking who forgot their word.
    @State private var forgetting = false
    /// The name picked in the vote, before it is locked in. Sent by itself if time runs out.
    @State private var picked: Int?
    /// When this screen saw the current clock start.
    @State private var startedAt = PartyClock.now()
    /// Big rooms: the word being typed. Sent by itself if time runs out.
    @State private var draft = ""
    @FocusState private var typing: Bool
    @Environment(\.partyOnTV) private var onTV

    private func send(_ action: BlendRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The shared screen: a TV, an iPad, or the phone in the middle of the table.
    private var onTable: Bool {
        ctx.seat < 0
    }

    var body: some View {
        PartyPage(game: .blend, kicker: kicker) {
            switch view.phase {
            case .reveal: reveal
            case .clues: clues
            case .vote: vote
            case .guess: guess
            case .result: result
            case .over: over
            }
        }
        .partySuspense(suspense, game: .blend, title: suspenseTitle, bad: badNews)
        .onChange(of: view.phase) { _, now in
            // The card starts face down again every round, and in every new game.
            if now == .reveal {
                flipped = false
            }
            forgetting = false
            picked = nil
        }
        .onChange(of: view.rechecking) { _, now in
            if now {
                flipped = false
            }
        }
        .onChange(of: view.clock, initial: true) { _, _ in
            startedAt = PartyClock.now()
            draft = ""
        }
        .partyClock(key: "blend-\(view.clock)-\(firesClock)", seconds: firesClock ? view.timeLimit : 0) {
            timeRanOut()
        }
    }

    private var kicker: String {
        if view.phase == .over {
            return L("party.final")
        }
        if view.double {
            return L("blend.double.kicker")
        }
        return L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])
    }

    // MARK: Clock

    /// The steps people can stall: each turn, the talk, the vote and the caught Imposter's guess.
    private var timedPhase: Bool {
        switch view.phase {
        case .clues: return !view.rechecking
        case .vote: return true
        case .guess: return !view.guessHandoff
        default: return false
        }
    }

    /// Every screen shows the clock, the TV too. One phone passed around has none.
    private var showsClock: Bool {
        !ctx.pass && timedPhase && view.timeLimit > 0
    }

    /// Only phones act when time runs out, never the TV, and never in the UI walkthrough.
    private var firesClock: Bool {
        showsClock && !onTV && !AppModel.isUITest
    }

    /// Time is up: this phone sends the name it picked or the word it typed, then the host moves the game on.
    private func timeRanOut() {
        let step = view.step
        let clock = view.clock
        if view.phase == .vote, ctx.seat >= 0, view.myVote == nil, let pick = picked {
            send(.vote(pick))
        }
        if view.writing == true, ctx.seat >= 0, view.myClue == nil, BlendRules.tidy(draft) != nil {
            send(.clue(draft))
        }
        guard ctx.isHost else { return }
        // A moment for the last votes and words to arrive before the host calls time.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            send(.timeUp(step: step, clock: clock))
        }
    }

    @ViewBuilder
    private var clockBar: some View {
        if showsClock {
            PartyClockBar(limit: view.timeLimit, startedAt: startedAt)
        }
    }

    /// The host's "Don't wait" for this step. The rules ignore it once the step has moved on.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    // MARK: Drumroll

    /// Who got caught, and how the round ended, wait behind a drumroll. The game count keeps
    /// round one of a new game from reusing the last game's key.
    private var suspense: String? {
        switch view.phase {
        case .guess: return view.options.isEmpty ? "game\(view.games)round\(view.round)caught" : nil
        case .result: return "game\(view.games)round\(view.round)"
        default: return nil
        }
    }

    /// The guess gets checked; a vote gets the count to three.
    private var suspenseTitle: String {
        if view.phase == .result && view.caught && view.fakerGuess != nil {
            return L("blend.suspense.guess")
        }
        return L("blend.suspense.point")
    }

    /// The room hates an escape or a steal; the Imposter loves it. Each screen gets the sting
    /// or the fanfare from its own side.
    private var badNews: Bool {
        guard view.phase == .result else { return false }
        let roomLost = view.imposters == 0 ? !view.calledNobody : (!view.caught || view.stole)
        return view.fakerSeats.contains(view.seat) ? !roomLost : roomLost
    }

    /// The staged count takes this long before the verdict comes down.
    private var tallyTime: Double {
        guard PartyFX.slow else { return 0 }
        let cast = view.voters.filter { $0.target != nil }.count
        return 0.4 + Double(cast) * 0.14
    }

    // MARK: Phases

    @ViewBuilder
    private var reveal: some View {
        if ctx.seat >= 0 && !view.seen {
            if view.double {
                PartyFlipCard(game: .blend, title: L("blend.double.flip"), detail: L("blend.double.flip.detail"), onFlip: { flipped = true }) {
                    secretCard
                }
            } else {
                PartyFlipCard(game: .blend, onFlip: { flipped = true }) {
                    secretCard
                }
            }
            if flipped {
                Button(L("blend.hide")) {
                    send(.seen)
                }
                .buttonStyle(BigButtonStyle.color(PartyGame.blend.accent))
                .accessibilityIdentifier("blend-seen")
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        } else {
            if view.double {
                doubleBanner
            }
            PartyHeadline(L("blend.reveal.title"), detail: L("blend.reveal.detail"))
            topicCard
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: skip)
            if onTable {
                let moment = view.double ? "blend.double" : "blend.cards"
                HostLine(text: HostSays(moment, [:], salt: "cards" + String(view.round) + view.topic), delay: 0.3)
            }
        }
    }

    @ViewBuilder
    private var clues: some View {
        if view.rechecking {
            // One phone: another look at the card for whoever forgot their word.
            PartyFlipCard(game: .blend, onFlip: { flipped = true }) {
                secretCard
            }
            if flipped {
                Button(L("blend.hide")) {
                    send(.seen)
                }
                .buttonStyle(BigButtonStyle.color(PartyGame.blend.accent))
                .accessibilityIdentifier("blend-seen")
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        } else if view.writing == true {
            writeTogether
        } else {
            cluesTable
        }
    }

    /// Big rooms: everyone types one word at the same time. The same screen for everyone,
    /// Imposter or not, so a glance at a phone gives nothing away.
    @ViewBuilder
    private var writeTogether: some View {
        if ctx.seat >= 0 && view.myClue == nil {
            PartyHeadline(L("blend.write.title"), detail: L("blend.write.detail"))
            clockBar
            peekCard
            clueBox
            clueCount
            topicCard
        } else {
            PartyHeadline(L("blend.write.waiting"), detail: L("blend.write.secret"))
            if let mine = view.myClue {
                PartyPill(text: L("blend.write.yours", ["word": mine]), color: Theme.surface2)
            }
            clueCount
            clockBar
            topicCard
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: skip)
        }
    }

    /// The text box, and a button that shows exactly what will be sent.
    @ViewBuilder
    private var clueBox: some View {
        let word = BlendRules.tidy(draft)
        let secret = BlendRules.givesAway(draft, word: view.word)
        let ready = word != nil && !secret
        PartyField(
            text: $draft,
            placeholder: L("blend.write.placeholder"),
            limit: BlendRules.maxDraft,
            id: "blend-clue-field",
            lines: 1,
            typing: $typing,
            onReturn: { sendClue() }
        )
        .autocorrectionDisabled()
        if secret {
            Text(L("blend.write.same"))
                .font(Theme.rounded(14, .bold))
                .foregroundStyle(Theme.danger)
                .fixedSize(horizontal: false, vertical: true)
        }
        Button(ready ? L("blend.write.send", ["word": word ?? ""]) : L("blend.write.empty")) {
            sendClue()
        }
        .buttonStyle(ready ? BigButtonStyle.color(PartyGame.blend.accent2) : BigButtonStyle.off)
        .disabled(!ready)
        .accessibilityIdentifier("blend-clue-send")
    }

    private func sendClue() {
        guard BlendRules.tidy(draft) != nil, !BlendRules.givesAway(draft, word: view.word) else { return }
        typing = false
        PartyFX.play(.send)
        send(.clue(draft))
    }

    /// How many words are in, big enough to read from the couch.
    private var clueCount: some View {
        let here = view.voters.filter { !$0.away }.count
        let done = max(0, here - view.waitingFor.count)
        return Text(L("blend.write.count", ["n": String(done), "of": String(here)]))
            .font(Theme.rounded(onTable ? 30 : 22, .black))
            .monospacedDigit()
            .hardShadow(2)
            .contentTransition(.numericText())
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: done)
            .accessibilityIdentifier("blend-clue-count")
    }

    /// The words are up: the wall first, with the host's buttons right under it.
    @ViewBuilder
    private func wallTalk(_ wall: [BlendRules.Clue]) -> some View {
        clockBar
        BlendWall(clues: wall, mine: view.seat, big: onTable)
            // A new wall turns its cards over again.
            .id("wall-\(view.games)-\(view.round)-\(view.lap)")
        talkControls
    }

    /// The turn ring: one word each, in order, then the room talks it over.
    /// The same words on every phone, Imposter or not, so a glance at a screen gives nothing away.
    @ViewBuilder
    private var cluesTable: some View {
        if let speaker = view.speaker {
            if view.myTurn {
                PartyHeadline(L("blend.turn.you"), detail: L("blend.turn.you.detail"))
            } else {
                PartyHeadline(L("blend.turn.title", ["name": speaker]), detail: L("blend.turn.detail"))
            }
            if onTable {
                spotlight(speaker)
            }
        } else if view.wall != nil {
            PartyHeadline(L("blend.wall.title"), detail: L(showsClock ? "blend.wall.detail.clock" : "blend.wall.detail"))
        } else {
            PartyHeadline(L("blend.debate.title"), detail: L(showsClock ? "blend.debate.detail.clock" : "blend.debate.detail"))
        }
        if let wall = view.wall {
            wallTalk(wall)
        }
        topicCard
        if ctx.seat >= 0 {
            peekCard
        }
        if view.wall == nil {
            turnTalk
        }
        if ctx.pass && ctx.seat < 0 {
            // One phone: whoever forgot their word gets the phone back for another look.
            if forgetting {
                PartyHeadline(L("blend.forgot"), detail: L("blend.forgot.detail"))
                PartyPicker(
                    choices: view.voters.filter { view.ballot.contains($0.seat) }.map { PartyChoice(seat: $0.seat, name: $0.name) },
                    accent: PartyGame.blend.accent,
                    confirmKey: "blend.forgot.confirm"
                ) { seat in
                    forgetting = false
                    send(.forgot(seat))
                }
            } else {
                Button(L("blend.forgot")) {
                    forgetting = true
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("blend-forgot")
            }
        }
        if onTable {
            if view.speaker == nil {
                HostLine(text: HostSays("blend.debate", [:], salt: "debate" + String(view.round) + String(view.lap)), delay: 0.3)
            } else if view.speaker == view.starter && view.lap == 1 {
                HostLine(text: HostSays("blend.clues", ["name": view.starter], salt: "clues" + String(view.round) + view.starter), delay: 0.4)
            }
        }
    }

    /// Taking turns: who speaks when, the clock, and the speaker's own button.
    @ViewBuilder
    private var turnTalk: some View {
        // A big room where nobody typed anything has no turns to show.
        if view.writing == nil {
            turnRing
        }
        clockBar
        if view.myTurn {
            let clock = view.clock
            Button(L("blend.turn.done")) {
                PartyFX.play(.send)
                send(.spoke(clock: clock))
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.blend.accent2))
            .accessibilityIdentifier("blend-spoke")
        }
        talkControls
    }

    /// The host moves the turns along, calls the vote or asks for another lap.
    @ViewBuilder
    private var talkControls: some View {
        if ctx.isHost {
            if let speaker = view.speaker {
                if !view.myTurn {
                    let clock = view.clock
                    Button(L("blend.turn.next", ["name": speaker])) {
                        send(.spoke(clock: clock))
                    }
                    .buttonStyle(BigButtonStyle.color(PartyGame.blend.accent))
                    .accessibilityIdentifier("blend-next-speaker")
                }
                Button(L("blend.vote.start")) {
                    send(.startVote)
                }
                .buttonStyle(BigButtonStyle.plain)
            } else {
                Button(L("blend.vote.start")) {
                    send(.startVote)
                }
                .buttonStyle(BigButtonStyle.color(PartyGame.blend.accent))
                Button(L("blend.lap.again")) {
                    send(.anotherLap)
                }
                .buttonStyle(BigButtonStyle.plain)
            }
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    @ViewBuilder
    private var vote: some View {
        if ctx.seat >= 0 && view.myVote == nil {
            PartyHeadline(L("blend.vote.title"), detail: L(view.double ? "blend.vote.detail.double" : "blend.vote.detail"))
            clockBar
            votePicker
            PartyNote(L(showsClock ? "blend.vote.tie.clock" : "blend.vote.tie"))
        } else {
            PartyHeadline(L("blend.vote.waiting"), detail: L("blend.vote.secret"))
            if let mine = view.myVote {
                let name = mine == BlendRules.nobody ? L("blend.nobody") : (view.voters.first(where: { $0.seat == mine })?.name ?? "")
                PartyPill(text: L("blend.vote.yours", ["name": name]), color: Theme.surface2)
            }
            voteCount
            clockBar
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: skip)
            stillWall
            if onTable {
                HostLine(text: HostSays("blend.voting", [:], salt: "voting" + String(view.round) + view.topic), delay: 0.3)
            }
        }
    }

    @ViewBuilder
    private var guess: some View {
        let faker = view.caughtName ?? ""
        if !view.options.isEmpty {
            PartyHeadline(
                L("blend.guess.title"),
                detail: view.undercover
                    ? L("blend.guess.undercover", ["word": view.word ?? ""])
                    : L("blend.guess.detail", ["topic": view.topic])
            )
            clockBar
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
                ForEach(view.options, id: \.self) { word in
                    Button(word) {
                        PartyFX.play(.send)
                        send(.guess(word))
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    .accessibilityIdentifier("blend-option")
                }
            }
            stillWall
        } else {
            // The count first, then the stamp comes down on whoever the room picked.
            let wait = tallyTime
            tallyBoard(start: 0)
            verdictCard(
                kicker: L("blend.caught.kicker"),
                name: faker,
                stamp: L("blend.stamp.caught"),
                stampColor: Theme.danger,
                delay: wait
            )
            if view.guessHandoff {
                // One phone: everyone sees who got caught, then the phone goes to them.
                PartyHeadline(L("blend.caught", ["name": faker]), detail: L("blend.guess.wait", ["name": faker]))
                    .partyPop(delay: wait + 0.4)
                if ctx.isHost {
                    Button(L("blend.passTo", ["name": faker])) {
                        send(.ready)
                    }
                    .buttonStyle(BigButtonStyle.color(PartyGame.blend.accent))
                    .accessibilityIdentifier("blend-pass")
                }
            } else {
                PartyHeadline(L("blend.guess.now", ["name": faker]), detail: L("blend.guess.wait", ["name": faker]))
                    .partyPop(delay: wait + 0.4)
                clockBar
                PartyWaiting(names: view.waitingFor, ctx: ctx, skip: skip)
            }
            HostLine(text: HostSays("blend.guessing", ["name": faker], salt: "guess" + String(view.round) + faker), delay: wait + 0.9)
        }
    }

    /// The host on how the round went: no Imposter at all, a steal, a catch, a silent room,
    /// two Imposters, a split vote, Undercover and the wrong person thrown out each get their own lines.
    private var hostMoment: String {
        if view.imposters == 0 {
            return view.calledNobody ? "blend.none.called" : "blend.none.fooled"
        }
        if view.caught {
            return view.stole ? "blend.stole" : "blend.caught"
        }
        if view.noVotes {
            return "blend.escaped.silent"
        }
        if view.imposters > 1 {
            return "blend.escaped.two"
        }
        if view.tie {
            return "blend.escaped.tie"
        }
        if view.undercover {
            return "blend.escaped.undercover"
        }
        return view.outName != nil ? "blend.escaped.wrong" : "blend.escaped"
    }

    private var hostLine: String? {
        let caught = view.caughtName ?? ""
        let values: [String: String] = [
            "name": view.caught ? caught : (view.fakerName ?? ""),
            "word": view.secret ?? "",
            "out": view.outName ?? "",
        ]
        let salt = (view.secret ?? "") + caught
        return HostSays(hostMoment, values, salt: salt) ?? HostSays("blend.escaped", values, salt: salt)
    }

    private var outcomeTitle: String {
        if view.imposters == 0 {
            return L(view.calledNobody ? "blend.result.none.called" : "blend.result.none.fooled")
        }
        // Who won the round comes first, in so many words.
        switch view.verdict {
        case .imposters?:
            return L(view.imposters > 1 ? "blend.win.imposters" : "blend.win.imposter")
        default:
            return L("blend.win.room")
        }
    }

    /// Why it went the way it did, in a line.
    private var outcomeDetail: String {
        var lines: [String] = []
        let caught = view.caughtName ?? ""
        if view.imposters > 0 {
            if !view.caught {
                lines.append(L("blend.won.escaped", ["name": view.fakerName ?? ""]))
            } else if view.stole {
                lines.append(L("blend.won.stole", ["name": caught]))
            } else if view.verdict == .room {
                lines.append(L("blend.won.room", ["name": caught]))
            }
        }
        if view.noVotes {
            lines.append(L("blend.result.noVotes"))
        } else if view.tie {
            lines.append(L("blend.result.tie"))
        } else if let out = view.outName {
            lines.append(L("blend.result.wrong", ["name": out]))
        }
        if view.caught, let partners = view.escapedName {
            // The other Imposters share the caught one's fate.
            lines.append(L(view.stole ? "blend.result.escapedToo" : "blend.result.partner", ["name": partners]))
        }
        return lines.joined(separator: " ")
    }

    /// The stamp on the unmasking: green when the room won the round, red when it lost.
    private var stampText: String {
        if view.imposters == 0 {
            return L(view.calledNobody ? "blend.stamp.called" : "blend.stamp.fooled")
        }
        if !view.caught {
            return L("blend.stamp.escaped")
        }
        return L(view.stole ? "blend.stamp.stole" : "blend.stamp.caught")
    }

    private var stampColor: Color {
        let roomWon = view.imposters == 0 ? view.calledNobody : (view.caught && !view.stole)
        return roomWon ? Theme.success : Theme.danger
    }

    @ViewBuilder
    private var result: some View {
        // Straight from the vote, the count comes first. After a guess it was seen already.
        let counted = view.fakerGuess == nil
        let start = counted ? tallyTime : 0
        if counted {
            tallyBoard(start: 0)
        }
        verdictCard(
            kicker: L(view.imposters > 1 ? "blend.reveal.were" : "blend.reveal.was"),
            name: view.imposters == 0 ? L("blend.reveal.nobody") : (view.fakerName ?? ""),
            stamp: stampText,
            stampColor: stampColor,
            delay: start
        )
        wordCard
            .partyPop(delay: start + 0.35)
        PartyHeadline(outcomeTitle, detail: outcomeDetail)
            .partyPop(delay: start + 0.6)
        HostLine(text: hostLine, delay: start + 0.9)
        if view.seat >= 0 {
            let mine = view.gains.filter { $0.seat == view.seat }.reduce(0) { $0 + $1.points }
            PartyPill(
                text: mine > 0 ? L("blend.you.gained", ["n": String(mine)]) : L("blend.you.nothing"),
                color: mine > 0 ? Theme.success : Theme.surface2
            )
            .partyPop(delay: start + 1.1)
        }
        // In a crowd the lists below run long, so the host's buttons come first.
        let crowded = view.voters.count > BlendScreen.crowdFrom
        if crowded {
            hostNext
        }
        PartySection(L(view.double ? "blend.gains.double" : "blend.gains"))
        if view.gains.isEmpty {
            PartyNote(L("blend.gain.none"))
        }
        if crowded {
            // One row for everyone who scored the same way, instead of twenty rows saying the same thing.
            ForEach(Array(gainGroups.enumerated()), id: \.element.id) { item in
                gainGroupRow(item.element)
                    .partyPop(delay: start + 1.2 + Double(item.offset) * 0.15)
            }
        } else {
            ForEach(Array(view.gains.enumerated()), id: \.element.id) { item in
                gainRow(item.element)
                    .partyPop(delay: start + 1.2 + Double(item.offset) * 0.15)
            }
        }
        PartyNote(L("blend.points"))
        if !counted {
            tallyBoard(start: 0)
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: PartyGame.blend.accent)
        if !crowded {
            hostNext
        }
    }

    /// More players than this and the result page is laid out for a crowd.
    static let crowdFrom = 8

    /// The host moves the game on. Everyone else is told who they are waiting for.
    @ViewBuilder
    private var hostNext: some View {
        if ctx.isHost {
            let last = view.round >= view.rounds
            let toFinal = view.round + 1 == view.rounds
            Button(L(last ? "party.seeWinner" : toFinal ? "blend.next.final" : "party.nextRound")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.blend.accent))
            .accessibilityIdentifier("blend-next")
            if !last {
                Button(L("party.finish")) {
                    send(.end)
                }
                .buttonStyle(BigButtonStyle.plain)
            }
        } else if !onTV {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    @ViewBuilder
    private var over: some View {
        PartyFinal(scores: view.scores, game: .blend, ctx: ctx) {
            ctx.playAgain(PartyCoder.encode(BlendRules.Action.again))
        }
        if !view.awards.isEmpty {
            // The case files come in after the podium.
            let wait = PartyScores.podiumTime(view.scores.count) + 2.0
            PartySection(L("blend.awards"))
                .partyPop(delay: wait)
            ForEach(Array(view.awards.enumerated()), id: \.element.id) { item in
                PartyRow(
                    title: item.element.names,
                    detail: L("blend.award." + item.element.kind),
                    value: String(item.element.count)
                )
                .partyPop(delay: wait + 0.25 * Double(item.offset + 1))
            }
        }
    }

    // MARK: Pieces

    /// The words again, already turned over, for looking back during the vote and the guess.
    @ViewBuilder
    private var stillWall: some View {
        if let wall = view.wall {
            PartySection(L("blend.wall.again"))
            BlendWall(clues: wall, mine: view.seat, big: onTable, still: true)
        }
    }

    private var secretCard: some View {
        VStack(spacing: 14) {
            StickerIcon(name: view.isFaker ? "Icon-game-blend" : "Icon-fearless", size: 92)
            if view.isFaker {
                Text(L("blend.you.faker"))
                    .font(Theme.rounded(34, .black))
                    .foregroundStyle(Theme.danger)
                Text(L("blend.you.faker.detail", ["topic": view.topic]))
                    .font(Theme.rounded(17, .bold))
                    .multilineTextAlignment(.center)
                if view.imposters > 1 {
                    Text(L(view.imposters > 2 ? "blend.many.detail" : "blend.two.detail"))
                        .font(Theme.rounded(14, .heavy))
                        .opacity(0.7)
                        .multilineTextAlignment(.center)
                }
                if !view.hints.isEmpty {
                    Text(L("blend.hints", ["words": view.hints.joined(separator: ", ")]))
                        .font(Theme.rounded(14, .heavy))
                        .opacity(0.75)
                        .multilineTextAlignment(.center)
                }
            } else {
                Text(L("blend.you.word"))
                    .font(Theme.rounded(15, .heavy))
                    .opacity(0.7)
                Text(view.word ?? "")
                    .font(Theme.rounded(40, .black))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .accessibilityIdentifier("blend-word")
                Text(L("blend.topic", ["topic": view.topic]))
                    .font(Theme.rounded(16, .bold))
                    .opacity(0.7)
            }
            if view.double {
                Text(L("blend.double.card"))
                    .font(Theme.rounded(13, .heavy))
                    .opacity(0.7)
                    .multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 300)
        .sticker(Theme.paper, radius: 28, depth: 6)
        .padding(.bottom, 6)
    }

    /// The secret stays covered until it is held down, so nobody reads it over a shoulder.
    /// An Imposter holding it also sees their hint words.
    private var peekCard: some View {
        HStack(spacing: 12) {
            Glyph(peek ? "eye" : "eye-off", size: 21)
            VStack(alignment: .leading, spacing: 2) {
                Text(peek ? (view.isFaker ? L("blend.you.faker") : (view.word ?? "")) : L("blend.peek"))
                    .font(Theme.rounded(18, .heavy))
                if peek && view.isFaker && !view.hints.isEmpty {
                    Text(L("blend.hints", ["words": view.hints.joined(separator: ", ")]))
                        .font(Theme.rounded(13, .bold))
                        .opacity(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.ink)
        .padding(16)
        .sticker(peek ? Theme.gold : Theme.paper, radius: 18, depth: 4)
        .padding(.bottom, 4)
        .onLongPressGesture(minimumDuration: 0.05, maximumDistance: 40, perform: {}, onPressingChanged: { down in
            peek = down
        })
        .accessibilityLabel(L("blend.peek"))
    }

    /// The final round, announced.
    private var doubleBanner: some View {
        PartyBanner(title: L("blend.double.title"), detail: L("blend.double.detail"), color: Theme.danger, icon: "Icon-masks")
    }

    /// The topic, big, with what is special about this round. Everyone may see it, the Imposter knows it too.
    private var topicCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("blend.topic.kicker"))
                .font(Theme.rounded(13, .black))
                .tracking(1.5)
                .opacity(0.65)
            Text(view.topic)
                .font(Theme.rounded(onTable ? 40 : 30, .black))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
            if view.double || view.imposters > 1 || view.undercover || view.lap > 1 {
                FlowLayout(spacing: 8) {
                    if view.double {
                        tag(L("blend.double"), color: Theme.danger)
                    } else if view.imposters > 1 {
                        tag(view.imposters > 2 ? L("blend.many", ["n": String(view.imposters)]) : L("blend.two"), color: Theme.danger)
                    }
                    if view.undercover {
                        tag(L("blend.undercover"), color: Theme.surface2)
                    }
                    if view.lap > 1 {
                        tag(L("blend.lap", ["n": String(view.lap)]), color: PartyGame.blend.accent)
                    }
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(Theme.paper, radius: 24, depth: 5)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("blend-topic")
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(Theme.rounded(13, .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .stickerCapsule(color, depth: 2, line: 2)
            .padding(.bottom, 2)
    }

    /// On the big screen: whose turn it is, big enough to read across the room.
    private func spotlight(_ name: String) -> some View {
        VStack(spacing: 4) {
            Text(L("blend.turn.kicker"))
                .font(Theme.rounded(14, .black))
                .tracking(1.5)
                .opacity(0.7)
            Text(name)
                .font(Theme.rounded(52, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .foregroundStyle(Theme.ink)
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .sticker(Theme.gold, radius: 26, depth: 6)
        .id(name)
        .partyPop(slam: true)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("blend-spotlight")
    }

    /// Who speaks when. Done speakers get a check, the speaker now is lit, the rest wait their turn.
    private var turnRing: some View {
        let now = view.speaker.flatMap { view.order.firstIndex(of: $0) } ?? (view.phase == .clues ? view.order.count : -1)
        return VStack(alignment: .leading, spacing: 8) {
            PartySection(L("blend.order"))
            if view.voters.count >= BlendRules.crowdSpeakersFrom && view.order.count < view.voters.count && view.order.count >= BlendRules.speakerCap {
                // A big room: not everyone gives a clue each round.
                Text(L("blend.order.some", ["n": String(view.order.count)]))
                    .font(Theme.rounded(13, .bold))
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
            FlowLayout(spacing: 8) {
                ForEach(Array(view.order.enumerated()), id: \.offset) { item in
                    let lit = item.offset == now
                    let done = item.offset < now
                    HStack(spacing: 6) {
                        Group {
                            if done {
                                Glyph("check", size: 13)
                            } else if lit {
                                Glyph("mic", size: 14)
                            } else {
                                Text(String(item.offset + 1))
                                    .font(Theme.rounded(13, .black))
                                    .monospacedDigit()
                            }
                        }
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(lit ? Theme.ink.opacity(0.15) : Color.white.opacity(0.15)))
                        Text(item.element)
                            .font(Theme.rounded(onTable ? 18 : 15, .heavy))
                            .lineLimit(1)
                    }
                    .foregroundStyle(lit ? Theme.ink : .white)
                    .padding(.leading, 6)
                    .padding(.trailing, 12)
                    .padding(.vertical, 6)
                    .stickerCapsule(lit ? Theme.gold : (done ? Theme.surface : Theme.surface2))
                    .opacity(done ? 0.7 : 1)
                    .scaleEffect(lit ? 1.06 : 1)
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: lit)
                    .padding(.bottom, 3)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("blend-ring")
    }

    /// The vote, on this phone. Tap a name to pick it, then lock it in. In the final round
    /// there is also "Nobody".
    private var votePicker: some View {
        let choices = view.voters.filter { $0.seat != view.seat && view.ballot.contains($0.seat) }
        // A full house fits three names to a row, so the button under them stays on screen.
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: choices.count > 16 ? 3 : 2)
        return VStack(spacing: 12) {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(choices) { voter in
                    pickButton(voter.name, clue: clueLine(voter.seat), seat: voter.seat)
                        .accessibilityIdentifier("choice-\(voter.seat)")
                }
            }
            if view.double {
                pickButton(L("blend.vote.nobody"), seat: BlendRules.nobody)
                    .accessibilityIdentifier("blend-nobody")
            }
            let name = picked == BlendRules.nobody ? L("blend.nobody") : (choices.first(where: { $0.seat == picked })?.name ?? "")
            Button(picked == nil ? L("party.pickOne") : L("party.confirm", ["name": name])) {
                if let pick = picked {
                    PartyFX.play(.send)
                    send(.vote(pick))
                }
            }
            .buttonStyle(picked == nil ? BigButtonStyle.off : BigButtonStyle.color(PartyGame.blend.accent))
            .disabled(picked == nil)
            .accessibilityIdentifier("choice-confirm")
        }
    }

    /// What this player typed, to go under their name in the vote. Nil when words were said out loud.
    private func clueLine(_ seat: Int) -> String? {
        guard let clue = view.wall?.first(where: { $0.seat == seat }) else { return nil }
        let all = clue.before + (clue.word.map { [$0] } ?? [])
        return all.isEmpty ? L("blend.wall.blank") : all.joined(separator: ", ")
    }

    private func pickButton(_ title: String, clue: String? = nil, seat: Int) -> some View {
        let chosen = picked == seat
        return Button {
            PartyFX.play(.pick)
            picked = seat
        } label: {
            VStack(spacing: 1) {
                Text(title)
                    .font(Theme.rounded(17, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let clue = clue {
                    Text(clue)
                        .font(Theme.rounded(13, .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .opacity(0.8)
                }
            }
            .foregroundStyle(chosen ? Theme.ink : .white)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 54)
            .sticker(chosen ? Theme.gold : Theme.surface2, radius: 16, depth: chosen ? 1 : 4)
            .offset(y: chosen ? 3 : 0)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
    }

    /// How many votes are in, big enough to read from the couch.
    private var voteCount: some View {
        let here = view.voters.filter { !$0.away }
        let done = here.filter(\.voted).count
        return Text(L("blend.vote.count", ["n": String(done), "of": String(here.count)]))
            .font(Theme.rounded(onTable ? 30 : 22, .black))
            .monospacedDigit()
            .hardShadow(2)
            .contentTransition(.numericText())
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: done)
            .accessibilityIdentifier("blend-vote-count")
    }

    /// Everyone who got a vote, most first, then Nobody. Each row knows how many chips land
    /// before its own, so the chips land one after another down the board.
    private var tallyRows: [BlendTallyRow] {
        let suspects = view.voters
            .filter { ($0.votes ?? 0) > 0 }
            .sorted { ($0.votes ?? 0) != ($1.votes ?? 0) ? ($0.votes ?? 0) > ($1.votes ?? 0) : $0.seat < $1.seat }
        var rows: [BlendTallyRow] = []
        var before = 0
        for suspect in suspects {
            let voters = view.voters.filter { $0.target == suspect.seat }
            rows.append(BlendTallyRow(seat: suspect.seat, name: suspect.name, voters: voters, before: before))
            before += voters.count
        }
        let nobody = view.voters.filter { $0.target == BlendRules.nobody }
        if !nobody.isEmpty {
            rows.append(BlendTallyRow(seat: BlendRules.nobody, name: L("blend.nobody"), voters: nobody, before: before))
        }
        return rows
    }

    /// The count: each voter's chip lands on who they picked, then the number slams down.
    @ViewBuilder
    private func tallyBoard(start: Double) -> some View {
        let rows = tallyRows
        let silent = view.voters.filter { $0.target == nil && !$0.away }
        let step: Double = PartyFX.slow ? 0.14 : 0
        PartySection(L("blend.result.votes"))
        if rows.isEmpty {
            PartyNote(L("blend.result.noVotes"))
        } else {
            ForEach(rows) { row in
                tallyRow(row, base: start + 0.3 + Double(row.before) * step, step: step)
            }
            if !silent.isEmpty {
                PartyNote(L("blend.result.silent", ["names": silent.map(\.name).joined(separator: ", ")]))
            }
        }
    }

    private func tallyRow(_ row: BlendTallyRow, base: Double, step: Double) -> some View {
        let imposter = view.fakerSeats.contains(row.seat)
        let voters = row.voters
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(row.name)
                    .font(Theme.rounded(onTable ? 22 : 18, .black))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(String(voters.count))
                    .font(Theme.rounded(onTable ? 30 : 24, .black))
                    .monospacedDigit()
                    .partyPop(delay: base + Double(voters.count) * step, slam: true)
            }
            FlowLayout(spacing: 6) {
                ForEach(Array(voters.enumerated()), id: \.element.id) { chip in
                    Text(chip.element.name)
                        .font(Theme.rounded(13, .heavy))
                        .lineLimit(1)
                        .foregroundStyle(imposter ? .white : Theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .stickerCapsule(imposter ? Theme.surface2 : Theme.paper, depth: 2, line: 2)
                        .partyPop(delay: base + Double(chip.offset) * step)
                        .padding(.bottom, 2)
                }
            }
        }
        .foregroundStyle(imposter ? Theme.ink : .white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(imposter ? Theme.gold : Theme.surface2, radius: 18, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
    }

    /// A name unmasked: who the room voted out, or who the Imposter was, with a stamp on top.
    private func verdictCard(kicker: String, name: String, stamp: String, stampColor: Color, delay: Double) -> some View {
        VStack(spacing: 8) {
            Text(kicker)
                .font(Theme.rounded(14, .black))
                .tracking(1.5)
                .opacity(0.7)
                .multilineTextAlignment(.center)
            Text(name)
                .font(Theme.rounded(onTable ? 48 : 38, .black))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
        }
        .foregroundStyle(Theme.ink)
        .padding(.top, 26)
        .padding(.bottom, 20)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .overlay(alignment: .topTrailing) {
            BlendStamp(text: stamp, color: stampColor)
                .offset(x: 6, y: -14)
                .partyPop(delay: delay + 0.45, slam: true)
        }
        .partyPop(delay: delay, slam: true)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("blend-verdict")
        .onAppear {
            // The stamp comes down with a thump, on every phone but the TV.
            guard !onTV else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + (PartyFX.slow ? delay + 0.55 : 0)) {
                PartyFX.play(.strike)
            }
        }
    }

    /// The secret word, and the Imposter's word and guess when there were any.
    private var wordCard: some View {
        VStack(spacing: 6) {
            Text(L("blend.reveal.word"))
                .font(Theme.rounded(13, .black))
                .tracking(1.5)
                .opacity(0.8)
            Text(view.secret ?? "")
                .font(Theme.rounded(onTable ? 40 : 32, .black))
                .hardShadow(2)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
            if let decoy = view.decoy {
                Text(L("blend.result.decoy", ["word": decoy]))
                    .font(Theme.rounded(15, .heavy))
                    .opacity(0.9)
                    .multilineTextAlignment(.center)
            }
            if view.caught, let guess = view.fakerGuess, !guess.isEmpty {
                Text(L("blend.result.guessed", ["name": view.caughtName ?? "", "word": guess]))
                    .font(Theme.rounded(15, .heavy))
                    .opacity(0.9)
                    .multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity)
        .sticker(PartyGame.blend.accent, radius: 24, depth: 5)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
    }

    /// One line of points: how many, who, and why. This phone's own points are gold.
    /// Everyone who scored the same points for the same reason, in the order they first appear.
    private var gainGroups: [BlendGainGroup] {
        var groups: [BlendGainGroup] = []
        for gain in view.gains {
            if let at = groups.firstIndex(where: { $0.reason == gain.reason && $0.points == gain.points }) {
                groups[at].names.append(gain.name)
                groups[at].mine = groups[at].mine || gain.seat == view.seat
            } else {
                groups.append(BlendGainGroup(reason: gain.reason, points: gain.points, names: [gain.name], mine: gain.seat == view.seat))
            }
        }
        return groups
    }

    private func gainGroupRow(_ group: BlendGainGroup) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("+" + String(group.points))
                .font(Theme.rounded(22, .black))
                .monospacedDigit()
                .frame(minWidth: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("blend.gain." + group.reason.rawValue))
                    .font(Theme.rounded(15, .heavy))
                    .fixedSize(horizontal: false, vertical: true)
                Text(group.names.joined(separator: ", "))
                    .font(Theme.rounded(13, .semibold))
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(group.mine ? Theme.ink : .white)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .sticker(group.mine ? Theme.gold : Theme.surface2, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
    }

    private func gainRow(_ gain: BlendRules.Gain) -> some View {
        let mine = gain.seat == view.seat
        return HStack(spacing: 12) {
            Text("+" + String(gain.points))
                .font(Theme.rounded(22, .black))
                .monospacedDigit()
                .frame(minWidth: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(gain.name)
                    .font(Theme.rounded(16, .heavy))
                    .lineLimit(1)
                Text(L("blend.gain." + gain.reason.rawValue))
                    .font(Theme.rounded(12.5, .semibold))
                    .opacity(0.8)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(mine ? Theme.ink : .white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .sticker(mine ? Theme.gold : Theme.surface2, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
    }
}

/// The wall of words: a card for everyone, turned over one after another.
private struct BlendWall: View {
    let clues: [BlendRules.Clue]
    /// This phone's seat, or below zero on a shared screen.
    let mine: Int
    let big: Bool
    /// Already turned over, for a second look.
    var still = false
    /// How many cards have been turned over so far.
    @State private var turned = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The wait between two cards. A full house still gets through the wall in about six seconds.
    private var gap: Double {
        min(0.4, 6 / Double(max(1, clues.count)))
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: big ? 140 : 100), spacing: 8)], spacing: 8) {
            ForEach(Array(clues.enumerated()), id: \.element.id) { item in
                BlendWallCard(
                    clue: item.element,
                    mine: item.element.seat == mine,
                    big: big,
                    up: still || item.offset < turned,
                    calm: reduceMotion
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("blend-wall")
        .task {
            await turnThemOver()
        }
    }

    @MainActor
    private func turnThemOver() async {
        guard !still else { return }
        guard PartyFX.slow else {
            turned = clues.count
            return
        }
        try? await Task.sleep(nanoseconds: 700_000_000)
        while turned < clues.count, !Task.isCancelled {
            // Each phone only sounds for its own card, so the flips run around the room.
            if clues[turned].seat == mine {
                PartyFX.sound("flip")
                PartyFX.tap()
            }
            turned += 1
            try? await Task.sleep(nanoseconds: UInt64(gap * 1_000_000_000))
        }
    }
}

/// One card on the wall: a name on the cover, their word underneath.
private struct BlendWallCard: View {
    let clue: BlendRules.Clue
    let mine: Bool
    let big: Bool
    let up: Bool
    /// Reduce Motion: the word fades in instead of turning over.
    let calm: Bool

    private var word: String {
        clue.word ?? L("blend.wall.blank")
    }

    private var tall: CGFloat {
        (big ? 84 : 64) + (clue.before.isEmpty ? 0 : 18)
    }

    var body: some View {
        let angle: Double = up ? 180 : 0
        Group {
            if calm {
                ZStack {
                    cover.opacity(up ? 0 : 1)
                    face.opacity(up ? 1 : 0)
                }
                .animation(.easeOut(duration: 0.25), value: up)
            } else {
                ZStack {
                    cover
                        .modifier(BlendCardSide(angle: angle, front: true))
                    face
                        .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                        .modifier(BlendCardSide(angle: angle, front: false))
                }
                .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                .animation(.spring(response: 0.5, dampingFraction: 0.72), value: up)
            }
        }
        .padding(.bottom, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(up ? clue.name + ", " + (clue.before + [word]).joined(separator: ", ") : clue.name)
    }

    private var cover: some View {
        VStack(spacing: 4) {
            Glyph("masks", size: big ? 24 : 18)
                .opacity(0.8)
            Text(clue.name)
                .font(Theme.rounded(big ? 18 : 14, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: tall)
        .sticker(PartyGame.blend.accent, radius: 14, depth: 3, line: 2.5)
    }

    private var face: some View {
        VStack(spacing: 2) {
            Text(word)
                .font(Theme.rounded(big ? 26 : 19, .black))
                .opacity(clue.word == nil ? 0.45 : 1)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if !clue.before.isEmpty {
                Text(clue.before.joined(separator: ", "))
                    .font(Theme.rounded(big ? 15 : 12, .bold))
                    .opacity(0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Text(clue.name)
                .font(Theme.rounded(big ? 16 : 12.5, .heavy))
                .opacity(0.7)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: tall)
        .sticker(mine ? Theme.gold : Theme.paper, radius: 14, depth: 3, line: 2.5)
    }
}

/// Shows each side of a wall card only while that side faces the room.
private struct BlendCardSide: ViewModifier, Animatable {
    var angle: Double
    let front: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity((angle < 90) == front ? 1 : 0)
    }
}

/// Players who scored the same points for the same reason in a round.
private struct BlendGainGroup: Identifiable {
    let reason: BlendRules.Reason
    let points: Int
    var names: [String]
    var mine: Bool
    var id: String { reason.rawValue + String(points) }
}

/// One name on the vote count, with the people who voted for it.
private struct BlendTallyRow: Identifiable {
    /// A seat, or `BlendRules.nobody`.
    let seat: Int
    let name: String
    let voters: [BlendRules.Voter]
    /// How many chips land on the rows above this one.
    let before: Int
    var id: Int { seat }
}

/// A rubber stamp across the corner of a card, like CAUGHT.
private struct BlendStamp: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(Theme.rounded(20, .black))
            .tracking(2)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.paper))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(color, lineWidth: 3.5))
            .rotationEffect(.degrees(-10))
    }
}
