import Foundation
import Observation

/// No Peeking: one player holds the phone to their forehead and guesses the word on it
/// from the clues the others shout. A hit scores a point, a pass scores nothing.
/// Everyone gets one turn per lap. Nothing in this file touches the UI or the clock.
@Observable
final class GuessGame {
    enum Phase: Equatable {
        /// The phone is being handed to the next player.
        case ready
        /// The clock is running and a word is on the screen.
        case playing
        /// The turn is over: what was guessed and what was missed.
        case summary
        /// Everyone has had a turn.
        case over
    }

    struct Player: Identifiable, Equatable {
        let id: Int
        let name: String
        var score = 0
        /// The most words guessed in a single turn.
        var best = 0
    }

    /// One word from the turn in progress, and whether it was guessed.
    struct Answer: Identifiable, Equatable {
        let id: Int
        let word: String
        let correct: Bool
    }

    /// How a finished turn went, for the Host's reaction on the turn summary.
    enum TurnVerdict: String, Equatable {
        /// Not a single word.
        case blank
        /// One or two.
        case low
        case good
        /// A big turn: `hotTurn` words or more.
        case hot
        /// The best turn of the game so far, beating every earlier turn.
        case record
    }

    /// One of the Host's moments from party/host.json, with what to fill in.
    struct HostCue: Equatable {
        let moment: String
        let values: [String: String]
    }

    static let turnSeconds = 60
    /// The lightning lap: a shorter turn where every word counts double.
    static let lightningSeconds = 30
    /// A turn with this many words is a big one.
    static let hotTurn = 8
    /// With fewer unseen words than this left, the deck starts over.
    static let freshMinimum = 20

    let deck: DeckInfo
    let title: String
    /// How clues are given in this deck: describe, act, hum.
    let hint: String

    private(set) var players: [Player]
    private(set) var current = 0
    private(set) var phase = Phase.ready
    private(set) var word = ""
    private(set) var answers: [Answer] = []
    private(set) var lap = 1
    /// Goes up with every word shown, so the screen can tell two words apart.
    private(set) var wordCount = 0
    /// Every finished turn's words, in the order they were played, across laps.
    private(set) var turnScores: [Int] = []
    /// A lightning lap is on: shorter turns, and every word scores two points.
    private(set) var lightning = false
    /// When the turn in progress started, so a big screen can run the same clock. Nil between turns.
    private(set) var turnStarted: Date? = nil

    @ObservationIgnored private let allWords: [Card]
    @ObservationIgnored private var pool: [Card] = []
    @ObservationIgnored private let memory: CardMemory?

    init?(playerNames: [String], deck: LoadedDeck, memory: CardMemory? = nil) {
        let words = deck.file.cards.filter { !$0.text.isEmpty }
        guard playerNames.count >= 2, !words.isEmpty else { return nil }
        self.deck = deck.info
        self.title = deck.file.title
        self.hint = deck.file.tagline
        self.players = playerNames.enumerated().map { Player(id: $0.offset, name: $0.element) }
        self.allWords = words
        self.memory = memory

        // Words this group has not seen come first.
        let seen = memory?.seen ?? []
        var fresh = words.filter { !seen.contains($0.id) }
        if fresh.count < min(words.count, GuessGame.freshMinimum) {
            memory?.forget(words.map { $0.id })
            fresh = words
        }
        self.pool = fresh.shuffled()
    }

    var currentPlayer: Player { players[current] }

    var isOver: Bool { phase == .over }

    var isLastTurnOfLap: Bool { current == players.count - 1 }

    /// The player who goes after the current one, when there is one in this lap.
    var nextPlayer: Player? {
        isLastTurnOfLap ? nil : players[current + 1]
    }

    /// Words guessed in the turn in progress.
    var turnScore: Int {
        answers.filter { $0.correct }.count
    }

    /// Points for each word guessed: two in a lightning lap.
    var pointsPerWord: Int { lightning ? 2 : 1 }

    /// Points the turn in progress has scored.
    var turnPoints: Int { turnScore * pointsPerWord }

    /// How long a turn lasts in this lap.
    var secondsPerTurn: Int { lightning ? GuessGame.lightningSeconds : GuessGame.turnSeconds }

    /// Words passed in the turn in progress, including the one on screen when time ran out.
    var turnPassed: Int {
        answers.count - turnScore
    }

    /// Whose turn it is in this lap, counting from 1.
    var turnNumber: Int { current + 1 }

    /// How the turn that just ended went. Only meaningful on the turn summary.
    var turnVerdict: TurnVerdict {
        let score = turnScore
        if score == 0 { return .blank }
        // The turn that just ended is the last one in the list. A record beats every turn before it.
        let earlier = turnScores.dropLast()
        if let top = earlier.max(), score > top, score >= 3 { return .record }
        if score >= GuessGame.hotTurn { return .hot }
        if score <= 2 { return .low }
        return .good
    }

    /// What the Host says over the final scores: everyone level, a tie at the top, a runaway win,
    /// a photo finish, or a word for whoever came last.
    var finalCue: HostCue {
        let ranked = ranking
        let top = winners
        let names = top.map { $0.name }.joined(separator: " & ")
        if top.count == players.count {
            return HostCue(moment: "final.everyone", values: [:])
        }
        if top.count > 1 {
            return HostCue(moment: "final.tie", values: ["name": names])
        }
        let first = ranked[0]
        let second = ranked[1]
        let margin = first.score - second.score
        if margin <= 1 {
            return HostCue(moment: "final.close", values: ["name": first.name, "second": second.name])
        }
        if margin >= max(4, first.score / 2) {
            return HostCue(moment: "final.blowout", values: ["name": first.name, "second": second.name])
        }
        if let last = losers.first, losers.count == 1 {
            return HostCue(moment: "final.last", values: ["name": last.name])
        }
        return HostCue(moment: "final.blowout", values: ["name": first.name, "second": second.name])
    }

    /// Everyone, best score first. Ties keep the seating order.
    var ranking: [Player] {
        players.sorted { first, second in
            first.score != second.score ? first.score > second.score : first.id < second.id
        }
    }

    var winners: [Player] {
        let top = players.map { $0.score }.max() ?? 0
        return players.filter { $0.score == top }
    }

    /// Last place. Empty when everyone is level, because then nobody lost.
    var losers: [Player] {
        let scores = players.map { $0.score }
        guard let low = scores.min(), let high = scores.max(), low != high else { return [] }
        return players.filter { $0.score == low }
    }

    // MARK: Moves

    /// The phone is on a forehead: show the first word.
    func startTurn() {
        guard phase == .ready else { return }
        answers = []
        phase = .playing
        turnStarted = Date()
        draw()
    }

    /// The word on the screen was guessed (true) or passed (false).
    func mark(correct: Bool) {
        guard phase == .playing else { return }
        answers.append(Answer(id: answers.count, word: word, correct: correct))
        if correct {
            players[current].score += pointsPerWord
        }
        draw()
    }

    /// Time is up. The word still on the screen counts as missed, unless `countShown` is false
    /// because nobody ever saw it (the turn ended while the last answer was still flashing).
    func endTurn(countShown: Bool = true) {
        guard phase == .playing else { return }
        if countShown && !word.isEmpty {
            answers.append(Answer(id: answers.count, word: word, correct: false))
        }
        players[current].best = max(players[current].best, turnScore)
        turnScores.append(turnScore)
        turnStarted = nil
        word = ""
        phase = .summary
    }

    /// Hands the phone on, or ends the lap after the last player.
    func next() {
        guard phase == .summary else { return }
        if isLastTurnOfLap {
            phase = .over
        } else {
            current += 1
            answers = []
            phase = .ready
        }
    }

    /// True between turns once someone has played: the game can stop here and show the scores.
    var canFinish: Bool {
        (phase == .ready || phase == .summary) && !turnScores.isEmpty
    }

    /// Stops the game between turns and goes straight to the final scores.
    func finishNow() {
        guard canFinish else { return }
        answers = []
        phase = .over
    }

    /// Everyone goes again and the scores carry on. A lightning lap has shorter turns and
    /// every word counts double, so whoever is behind can still catch up.
    func anotherLap(lightning: Bool = false) {
        guard phase == .over else { return }
        self.lightning = lightning
        lap += 1
        current = 0
        answers = []
        phase = .ready
    }

    private func draw() {
        if pool.isEmpty {
            // The whole deck has been played: shuffle it back in.
            memory?.forget(allWords.map { $0.id })
            pool = allWords.shuffled()
            if pool.count > 1, pool.last?.text == word {
                pool.swapAt(0, pool.count - 1)
            }
        }
        let next = pool.removeLast()
        memory?.mark(next.id)
        word = next.text
        wordCount += 1
    }
}

/// Turns the pull of gravity on the phone into what the game cares about:
/// is the phone upright on a forehead, and has it been tipped down or up.
/// The numbers come from the motion sensor; this type only does the thresholds,
/// so it can be tested without a phone.
struct TiltReading: Equatable {
    enum Lean: Equatable {
        case level, down, up
    }

    /// Past this much, the phone counts as tipped over.
    static let tipped = 0.72
    /// Back inside this much, it counts as level again.
    static let settled = 0.4
    static let uprightLimit = 0.5
    /// The most a resting head tilt is allowed to move "level", about 20 degrees either way.
    static let restLimit = 0.35

    private(set) var lean = Lean.level
    /// Where the phone rests on this forehead, as gravity z, taken when the turn starts. People hold
    /// their heads tipped back a little, so tips are measured from here and not from straight up.
    /// Without it, a head held back far enough could never read level again and the words would stop.
    private(set) var rest = 0.0
    /// True while the screen faces forward rather than the floor or the ceiling.
    private(set) var upright = false
    /// True while the phone is turned on its side.
    private(set) var sideways = false
    /// Upright and on its side: where it sits on a forehead.
    var onForehead: Bool { upright && sideways }
    /// Which long edge of the phone is up: 1 when the words should be turned a quarter clockwise,
    /// -1 for the other way.
    private(set) var side = 1.0

    /// x and z are gravity in the phone's own frame: z is 1 with the screen facing the floor,
    /// -1 facing the ceiling. x is -1 with the left edge down, 1 with the right edge down.
    mutating func update(x: Double, z: Double) {
        // Compared as angles, so a tip from a tilted rest takes the same turn of the head as from upright.
        let tilt = TiltReading.degrees(z) - TiltReading.degrees(rest)
        switch lean {
        case .level:
            if tilt > TiltReading.degrees(TiltReading.tipped) {
                lean = .down
            } else if tilt < -TiltReading.degrees(TiltReading.tipped) {
                lean = .up
            }
        case .down, .up:
            if abs(tilt) < TiltReading.degrees(TiltReading.settled) {
                lean = .level
            }
        }
        upright = abs(z) < TiltReading.uprightLimit
        sideways = abs(x) > 0.6
        if x < -0.5 {
            side = 1
        } else if x > 0.5 {
            side = -1
        }
    }

    /// Takes the phone's tilt right now (gravity z) as its rest, for the turn about to start.
    /// A rest further back than `restLimit` is held at the limit, so a tip still reaches the threshold.
    mutating func calibrate(z: Double) {
        // The lean is left as it is: a phone already tipped (or lying flat) must come back
        // to level before a tip counts, so starting a turn never answers a word by itself.
        rest = min(max(z, -TiltReading.restLimit), TiltReading.restLimit)
    }

    /// Gravity z as the angle of the screen from upright, in degrees.
    static func degrees(_ z: Double) -> Double {
        asin(min(max(z, -1), 1)) * 180 / Double.pi
    }
}
