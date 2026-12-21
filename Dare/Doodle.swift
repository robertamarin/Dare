import SwiftUI

// Sketchy: everyone is dealt a secret word (or writes their own) and that chain is their sketchbook.
// It travels around the group, draw, guess, draw, guess, each step on a clock, and comes back to
// its owner ending on a guess. Then the books play back on every phone, a page at a time on a steady
// beat (on one phone, somebody taps), each ending on what it started as next to what it ended as, and
// its owner picks its best drawing and best guess. A big room sees a short cut of each book.
// Points: a guess that gets the drawing right scores for the drawer and the guesser, each owner's
// two picks score, and a book that comes back still saying its word scores for everyone in it.

struct DoodleStroke: Codable, Equatable {
    var color: Int
    var width: Int
    /// x, y pairs from 0 to 1000 across the square pad.
    var points: [Int]
}

struct DoodleDrawing: Codable, Equatable {
    var strokes: [DoodleStroke] = []

    static let palette = ["#150833", "#FF4B4B", "#FF9F1C", "#FFD23F", "#2DD4A7", "#3B82F6", "#A855F7", "#FF9ED2"]
    /// Pen sizes, on a pad 320 points wide.
    static let widths: [CGFloat] = [3, 7, 16]
    /// Keeps a drawing small enough to send around the room quickly.
    static let maxPoints = 3000

    var isEmpty: Bool { strokes.isEmpty }
    var pointCount: Int { strokes.reduce(0) { $0 + $1.points.count / 2 } }

    /// A copy with every number in range and no more than `maxPoints` points.
    func cleaned() -> DoodleDrawing {
        var copy = DoodleDrawing()
        var budget = DoodleDrawing.maxPoints
        for stroke in strokes where budget > 0 && stroke.points.count >= 2 {
            let pairs = min(stroke.points.count / 2, budget)
            budget -= pairs
            let points = stroke.points.prefix(pairs * 2).map { min(1000, max(0, $0)) }
            copy.strokes.append(DoodleStroke(
                color: min(DoodleDrawing.palette.count - 1, max(0, stroke.color)),
                width: min(DoodleDrawing.widths.count - 1, max(0, stroke.width)),
                points: Array(points)
            ))
        }
        return copy
    }
}

/// Decides whether a guess got a drawing right. Generous on purpose: case, accents, punctuation,
/// little words like "a" and "the", plurals and word order don't matter, and half the words is enough.
enum DoodleMatch {
    /// Words that carry no meaning in a guess.
    static let little: Set<String> = [
        "a", "an", "the", "some", "my", "your", "yours", "his", "her", "hers", "their", "theirs", "our", "ours",
        "its", "it", "is", "are", "was", "be", "this", "that", "thats", "these", "those", "there", "theres",
        "of", "on", "in", "at", "with", "and", "to", "for", "from", "by", "im", "i", "what", "whats",
        "maybe", "probably", "think", "guess", "look", "looks", "like", "kind", "sort",
    ]

    /// True when `guess` says what `target` said, near enough.
    static func matches(_ guess: String, _ target: String) -> Bool {
        let said = core(words(guess))
        let wanted = core(words(target))
        guard !said.isEmpty, !wanted.isEmpty else { return false }
        // "Ice cream" and "icecream".
        if said.joined() == wanted.joined() { return true }
        let shared = wanted.filter { word in said.contains { same($0, word) } }.count
        // At least half of the words on the longer side. Listing every idea you have doesn't count.
        return shared * 2 >= max(said.count, wanted.count)
    }

    /// Lowercase words without accents or punctuation. "It's" becomes "its".
    static func words(_ text: String) -> [String] {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US")).lowercased()
        var kept = String.UnicodeScalarView()
        for scalar in folded.unicodeScalars {
            if scalar == "'" || scalar == "\u{2019}" {
                continue
            }
            let space: Unicode.Scalar = " "
            kept.append(CharacterSet.alphanumerics.contains(scalar) ? scalar : space)
        }
        return String(kept).split(separator: " ").map { String($0) }
    }

    /// The words that carry the meaning, each once. A guess of only little words keeps them all.
    static func core(_ words: [String]) -> [String] {
        var seen: [String] = []
        for word in words where !seen.contains(word) {
            seen.append(word)
        }
        let big = seen.filter { !little.contains($0) }
        return big.isEmpty ? seen : big
    }

    /// The same word, give or take a plural, or one slip of the thumb in a long word.
    static func same(_ a: String, _ b: String) -> Bool {
        if a == b || a + "s" == b || b + "s" == a || a + "es" == b || b + "es" == a {
            return true
        }
        if a.hasSuffix("y") && String(a.dropLast()) + "ies" == b { return true }
        if b.hasSuffix("y") && String(b.dropLast()) + "ies" == a { return true }
        // Short words that differ by a letter are usually different things: horse, house.
        guard min(a.count, b.count) >= 7, abs(a.count - b.count) <= 1 else { return false }
        return distance(Array(a), Array(b)) <= 1
    }

    /// How many letters to add, take away or change to turn one word into the other.
    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        guard !a.isEmpty else { return b.count }
        guard !b.isEmpty else { return a.count }
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                let change = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + change)
            }
            previous = current
        }
        return previous[b.count]
    }
}

final class DoodleRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        /// The chains go around: write, draw, guess, draw, guess.
        case play
        /// One chain plays back, a step at a time.
        case reveal
        /// The book's ending is out. Its owner picks the best drawing and the best guess in it.
        case pick
        /// The owner's picks and the book's points.
        case results
        case over
    }

    enum Task: String, Codable {
        case write, draw, guess
    }

    struct Entry: Codable, Equatable {
        let author: Int
        var text: String?
        var drawing: DoodleDrawing?
        /// The player was away or out of time, so the last drawing or words were passed along for them.
        var skipped = false
    }

    /// One step of a chain, as the reveal shows it.
    struct Shown: Codable, Equatable, Identifiable {
        let chain: Int
        let index: Int
        let author: String
        let mine: Bool
        let text: String?
        let drawing: DoodleDrawing?
        let skipped: Bool
        /// Whoever started the chain.
        let owner: String
        /// A guess that got the drawing before it right: points for the guesser and for `drawer`.
        let match: Bool
        let drawer: String?
        /// The owner may pick it as the book's best drawing or best guess: not skipped, not their own.
        let pickable: Bool
        /// The owner picked it, once the picks are in.
        let picked: Bool
        /// How many pages the short cut of a big room left out just before this one. Nil when none.
        var jumped: Int?
        var id: Int { chain * 1000 + index }
    }

    /// What one player earned from one book.
    struct Gain: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let points: Int
        /// Guesses that got the drawing right, counting both the drawings and the guesses.
        let matches: Int
        let bestDrawing: Bool
        let bestGuess: Bool
        /// In a book that came back still saying its word.
        let survived: Bool
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var step: Int
        var steps: Int
        var waitingFor: [String]
        /// The host said not to wait: a few seconds left before the chains move on.
        var hurry: Bool
        /// Seconds left on the clock, or until the replay turns its own page. Nil when nothing is timed (one phone).
        var timeLeft: Double?
        /// How long the running clock is in all, for the bar.
        var timeLimit: Double
        /// Where the replay is. A Next sent from an older screen is ignored, so two taps never skip a step.
        var position: Int
        // While playing, this seat only.
        var seat: Int
        var task: Task?
        /// The word to draw, the suggested word to start a chain with, or, when there is
        /// no drawing to guess, the words that came before.
        var prompt: String?
        /// The drawing to guess.
        var drawing: DoodleDrawing?
        var done: Bool
        /// Who handed this seat what it is working on. Nil for your own words.
        var from: String?
        /// Who gets this seat's work next. Nil on the last step, or when it is yours again.
        var passTo: String?
        /// The writer draws their own words next (even numbers of players).
        var drawsOwn: Bool
        // The replay, the same for everyone.
        var chain: Int
        var chains: Int
        var chainOwner: String
        /// This seat started the chain on show, so it runs the replay.
        var myChain: Bool
        /// Whoever moves the replay on: the book's owner, or after the picks whoever's book is next.
        var presenter: String
        /// The owner of the next chain, if there is one.
        var nextOwner: String?
        /// This seat may move the replay on.
        var canAdvance: Bool
        var shown: [Shown]
        /// How many pages of this book the replay shows, its ending included.
        var chainLength: Int
        /// The chain's first words and its last guess, once the replay gets to the end.
        var opener: Shown?
        var finale: Shown?
        /// The last guess came back to the words the chain started with.
        var survived: Bool
        /// The drawings and guesses of the book, to pick from and then to show the picks.
        var moments: [Shown]
        /// Who picks this book's favorites: its owner, or the host if the owner left.
        var picker: String
        /// This seat picks this book's favorites now.
        var canPick: Bool
        /// Still to pick: the best drawing, the best guess.
        var pickDrawing: Bool
        var pickGuess: Bool
        /// After the picks: who scored what in this book, most first.
        var gains: [Gain]
        /// At the end: every owner's picks, book by book.
        var best: [Shown]
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case write(String)
        case draw(DoodleDrawing)
        /// The owner of the book on show: its best drawing or its best guess. One tap each, never their own.
        case pick(chain: Int, entry: Int)
        /// The chain's owner or the host: the next step of the replay. Carries the view's position.
        case next(Int)
        /// The chain's owner or the host: everything but the ending at once.
        case showAll(Int)
        /// The chain's owner or the host: leave this book and open the next one.
        case skipBook(Int)
        case again
        case skipWaiting
        /// Host: the clock ran out, or the few seconds after "Don't wait" are up.
        case timeUp
    }

    static let maxSteps = 9
    static let maxText = 60
    /// Seconds everyone gets to finish after the host says not to wait.
    static let hurrySeconds: Double = 5
    /// Seconds on the clock for each kind of step, and for the owner's picks. Nothing is timed on one phone.
    static let writeSeconds: Double = 30
    static let drawSeconds: Double = 70
    static let guessSeconds: Double = 30
    static let pickSeconds: Double = 20
    /// How long the replay stays on a page of words and on a drawing before it turns the page itself.
    /// The host's timer choice doesn't change these: nobody has anything to finish.
    static let wordsPageSeconds: Double = 3.5
    static let drawingPageSeconds: Double = 4.5
    /// How long a book's picks and points stay up before the next book opens, drumroll included.
    static let resultsSeconds: Double = 10
    /// With this many books or more, the replay shows a short cut of each one.
    static let shortCutBooks = 9
    /// "Nailed it": a guess that gets the drawing right, to the guesser and to the drawer each.
    static let matchPoints = 2
    /// The owner's pick for best drawing, and for best guess.
    static let pickPoints = 1
    /// A book that comes back still saying its word, to everyone who drew or guessed in it.
    static let survivalPoints = 1

    /// Steps in a chain. Always odd, so every chain ends on a guess and the replay has a punchline.
    /// With an even number of players, whoever writes the prompt also draws it first, so the chain
    /// still passes through every player instead of leaving one of them out.
    static func steps(for players: Int) -> Int {
        if players % 2 == 0 && players + 1 <= maxSteps {
            return players + 1
        }
        var steps = min(players, maxSteps)
        if steps % 2 == 0 {
            steps -= 1
        }
        return max(1, steps)
    }

    static func seconds(for task: Task) -> Double {
        switch task {
        case .write: return writeSeconds
        case .draw: return drawSeconds
        case .guess: return guessSeconds
        }
    }

    let game = PartyGame.doodle
    let players: [String]
    let steps: Int
    /// One phone passed around: nothing is timed, and each owner picks their favorites on the shared screen.
    let onePhone: Bool
    private let prompts: [String]
    private var used: [Int] = []
    private(set) var phase = Phase.play
    private(set) var step = 0
    private(set) var chains: [[Entry]] = []
    private var suggestions: [String] = []
    private var away: Set<Int> = []
    private var hurryUntil: Date?
    private var clockStart = Date()
    /// Nil while nothing is timed.
    private var clockLength: Double?
    private(set) var revealChain = 0
    private(set) var revealCount = 1
    /// Each book's picks by its owner: the entries of its best drawing and its best guess.
    private(set) var picks: [Int: [Int]] = [:]
    /// The host ended the game early: how far the replay had got (the book on show, how many of its
    /// pages were out, and whether its owner's picks were in). Nothing past it scores. Nil when the
    /// game ran to its end, so every book counts.
    private var stoppedAt: (chain: Int, count: Int, picks: Bool)?
    /// The time now. The tests move it on to run the clock out.
    var now: () -> Date = { PartyClock.now() }

    init?(players: [String], prompts: [String], onePhone: Bool = false) {
        guard players.count >= PartyGame.doodle.minPlayers, prompts.count >= players.count else { return nil }
        self.players = players
        self.prompts = prompts
        self.onePhone = onePhone
        self.steps = DoodleRules.steps(for: players.count)
        deal()
    }

    private var seats: Range<Int> { 0..<players.count }

    private func deal() {
        var choices = Array(prompts.indices).filter { !used.contains($0) }.shuffled()
        if choices.count < players.count {
            used = []
            choices = Array(prompts.indices).shuffled()
        }
        let picked = Array(choices.prefix(players.count))
        used += picked
        suggestions = picked.map { prompts[$0] }
        PartyMemory.remember(.doodle, suggestions)
        chains = Array(repeating: [], count: players.count)
        step = 0
        phase = .play
        revealChain = 0
        revealCount = 1
        picks = [:]
        stoppedAt = nil
        startClock(DoodleRules.seconds(for: .write))
    }

    // MARK: Clock

    private func startClock(_ seconds: Double) {
        clockStart = now()
        let paced = PartyTimer.seconds(Int(seconds))
        clockLength = onePhone || paced == 0 ? nil : Double(paced)
        hurryUntil = nil
    }

    private func stopClock() {
        clockLength = nil
        hurryUntil = nil
    }

    /// Starts the time the replay stays where it is. On one phone it waits for a tap instead.
    private func startBeat() {
        guard !onePhone else {
            stopClock()
            return
        }
        clockStart = now()
        clockLength = beat
        hurryUntil = nil
    }

    /// Seconds for what the replay has on show: a drawing gets a little longer than words.
    private var beat: Double {
        if phase == .results { return DoodleRules.resultsSeconds }
        return isDrawing(revealChain, revealCount - 1) ? DoodleRules.drawingPageSeconds : DoodleRules.wordsPageSeconds
    }

    /// When the step, the picks or the page on show runs out: their own clock, or sooner if the host
    /// said not to wait.
    var deadline: Date? {
        guard phase != .over else { return nil }
        var end = clockLength.map { clockStart.addingTimeInterval($0) }
        if let hurry = hurryUntil {
            end = min(end ?? hurry, hurry)
        }
        return end
    }

    // MARK: Chains

    /// True when the prompt writer also draws their own prompt (even player counts).
    var ownerDraws: Bool { steps > players.count }

    /// The chain a seat works on at a step. Chain `c` starts with seat `c` and moves one seat along each step.
    /// When the writer draws their own prompt, the chain stays with them for the first drawing.
    func chain(for seat: Int, step: Int) -> Int {
        let count = players.count
        let offset = ownerDraws ? max(0, step - 1) : step
        return ((seat - offset) % count + count) % count
    }

    func task(at step: Int) -> Task {
        step == 0 ? .write : step % 2 == 1 ? .draw : .guess
    }

    private func hasDone(_ seat: Int) -> Bool {
        chains[chain(for: seat, step: step)].count > step
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .play:
            return !hasDone(seat)
        case .pick:
            // On one phone the owner picks on the shared screen, in front of everyone, so nobody is handed the phone.
            return !onePhone && seat == picker && !picksLeft.isEmpty
        default:
            return false
        }
    }

    /// On one phone: what the next person is being handed the phone for.
    func stepTitle(for seat: Int) -> String {
        guard phase == .play, seats.contains(seat) else { return "" }
        switch task(at: step) {
        case .write: return L("doodle.step.write")
        case .draw: return L("doodle.step.draw")
        case .guess: return L("doodle.step.guess")
        }
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        moveOnIfReady()
        closePicksIfReady()
    }

    /// Where the replay is, so a Next from an older screen can be told apart from a fresh one.
    var position: Int {
        revealChain * 1000 + revealCount * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The replay turns its own pages, but the book's owner may hurry it along. After the picks,
    /// whoever's book is next may start it. The host (or the shared screen on one phone) always can.
    func canAdvance(_ seat: Int) -> Bool {
        guard phase == .reveal || phase == .results else { return false }
        if PartySeat.isHost(seat) { return true }
        guard seats.contains(seat) else { return false }
        return seat == revealChain || (phase == .results && seat == revealChain + 1)
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .write(raw):
            guard phase == .play, seats.contains(seat), task(at: step) != .draw, !hasDone(seat) else { return }
            let text = DoodleRules.clean(raw)
            guard !text.isEmpty else { return }
            chains[chain(for: seat, step: step)].append(Entry(author: seat, text: text, drawing: nil))
            moveOnIfReady()
        case let .draw(drawing):
            guard phase == .play, seats.contains(seat), task(at: step) == .draw, !hasDone(seat) else { return }
            let index = chain(for: seat, step: step)
            let clean = drawing.cleaned()
            // A blank page is passed along like a skipped turn, so the next player has something to guess.
            chains[index].append(clean.isEmpty ? filler(for: seat, chain: index) : Entry(author: seat, text: nil, drawing: clean))
            moveOnIfReady()
        case let .pick(chain, entry):
            guard phase == .pick, chain == revealChain, seat == picker, canPick(chain, entry) else { return }
            let kind = isDrawing(chain, entry)
            // One best drawing and one best guess. The first tap of each kind counts.
            guard !(picks[chain] ?? []).contains(where: { isDrawing(chain, $0) == kind }) else { return }
            picks[chain, default: []].append(entry)
            closePicksIfReady()
        case let .next(at):
            guard at == position, canAdvance(seat) else { return }
            moveReveal()
        case let .showAll(at):
            guard phase == .reveal, at == position, canAdvance(seat), chains.indices.contains(revealChain) else { return }
            // Everything but the ending, which is saved for the big finish.
            revealCount = max(revealCount, chains[revealChain].count - 1)
            startBeat()
        case let .skipBook(at):
            guard phase == .reveal, at == position, canAdvance(seat) else { return }
            openNextBook()
        case .again:
            guard host, phase == .over else { return }
            deal()
        case .skipWaiting:
            guard host else { return }
            if phase == .pick {
                closePicks()
            } else if phase == .play {
                if task(at: step) == .write {
                    // Nothing half done to lose: the suggested words start the chains.
                    advance()
                } else if hurryUntil == nil {
                    // Pencils down in a few seconds: every phone sends what it has, then the host calls time.
                    hurryUntil = now().addingTimeInterval(DoodleRules.hurrySeconds)
                }
            }
        case .timeUp:
            guard host, let end = deadline, now() >= end.addingTimeInterval(-0.5) else { return }
            switch phase {
            case .play: advance()
            case .pick: closePicks()
            case .reveal, .results: moveReveal()
            case .over: break
            }
        }
    }

    static func clean(_ raw: String) -> String {
        let text = raw.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(text.prefix(maxText))
    }

    private func moveOnIfReady() {
        guard phase == .play else { return }
        if seats.filter({ !away.contains($0) }).allSatisfy({ hasDone($0) }) {
            advance()
        }
    }

    /// What goes in a chain for a player who didn't take their turn: the suggested words to start,
    /// the last drawing in the chain for a drawing (or the last words if nobody drew yet),
    /// and the last words for a guess. Never a blank page or a question mark.
    private func filler(for seat: Int, chain index: Int) -> Entry {
        let earlier = chains[index].prefix(step)
        let words = earlier.last { !($0.text ?? "").isEmpty }?.text ?? suggestions[index]
        switch task(at: step) {
        case .write:
            return Entry(author: seat, text: suggestions[index], drawing: nil)
        case .draw:
            if let drawing = earlier.last(where: { !($0.drawing?.isEmpty ?? true) })?.drawing {
                return Entry(author: seat, text: nil, drawing: drawing, skipped: true)
            }
            return Entry(author: seat, text: words, drawing: nil, skipped: true)
        case .guess:
            return Entry(author: seat, text: words, drawing: nil, skipped: true)
        }
    }

    /// Fills in for anyone who left or ran out of time, then moves every chain one seat along.
    private func advance() {
        for seat in seats where !hasDone(seat) {
            let index = chain(for: seat, step: step)
            chains[index].append(filler(for: seat, chain: index))
        }
        step += 1
        if step >= steps {
            phase = .reveal
            revealChain = 0
            revealCount = 1
            startBeat()
        } else {
            startClock(DoodleRules.seconds(for: task(at: step)))
            moveOnIfReady()
        }
    }

    // MARK: Replay and picks

    /// The pages of a book the replay shows. Up to eight books, all of them. In a bigger room only the
    /// first words, the drawing nearest the middle and the last guess, or the replay takes all night.
    /// The pages in between still score, and the owner can still pick them.
    func pages(in chain: Int) -> [Int] {
        guard chains.indices.contains(chain) else { return [] }
        let all = Array(chains[chain].indices)
        guard chains.count >= DoodleRules.shortCutBooks, all.count > 3 else { return all }
        let half = all.count / 2
        // A drawing somebody really made, not one passed along for a player who was away.
        let drawn = all.filter { isDrawing(chain, $0) && !chains[chain][$0].skipped }
        let middle = drawn.min { abs($0 - half) < abs($1 - half) } ?? half
        return [0, middle, all.count - 1]
    }

    /// How many pages the short cut leaves out right before a page it shows.
    private func jumped(_ chain: Int, _ index: Int) -> Int? {
        let cut = pages(in: chain)
        guard cut.contains(index), let before = cut.last(where: { $0 < index }) else { return nil }
        let left = index - before - 1
        return left > 0 ? left : nil
    }

    /// The next page of the replay. The last page of a book is its ending, and the owner's picks open with it.
    private func moveReveal() {
        guard chains.indices.contains(revealChain) else { return }
        switch phase {
        case .reveal:
            if let next = pages(in: revealChain).first(where: { $0 >= revealCount }), next + 1 < chains[revealChain].count {
                revealCount = next + 1
                startBeat()
            } else {
                startPicks()
            }
        case .results:
            openNextBook()
        default:
            break
        }
    }

    /// The next book from its first page, or the final scores after the last one.
    private func openNextBook() {
        if revealChain + 1 < chains.count {
            revealChain += 1
            revealCount = 1
            phase = .reveal
            startBeat()
        } else {
            phase = .over
            stopClock()
        }
    }

    private func startPicks() {
        revealCount = chains[revealChain].count
        phase = .pick
        startClock(DoodleRules.pickSeconds)
        closePicksIfReady()
    }

    /// Who picks the favorites in the book on show: its owner, the host if the owner left,
    /// or on one phone the shared screen, where the owner picks in front of everyone.
    var picker: Int {
        if onePhone { return PartySeat.table }
        return away.contains(revealChain) ? 0 : revealChain
    }

    /// A drawing or guess the owner may pick: not skipped, and not the owner's own. Pages the short cut
    /// left out count too, so a good one can still get its moment.
    func canPick(_ chain: Int, _ entry: Int) -> Bool {
        guard chains.indices.contains(chain), entry >= 1, chains[chain].indices.contains(entry) else { return false }
        return !chains[chain][entry].skipped && chains[chain][entry].author != chain
    }

    private func isDrawing(_ chain: Int, _ entry: Int) -> Bool {
        guard chains.indices.contains(chain), chains[chain].indices.contains(entry) else { return false }
        return !(chains[chain][entry].drawing?.isEmpty ?? true)
    }

    /// What the owner still has to pick in the book on show: true for a drawing, false for a guess.
    /// A kind with nothing to pick from is not asked for.
    private var picksLeft: [Bool] {
        guard chains.indices.contains(revealChain) else { return [] }
        let made = picks[revealChain] ?? []
        return [true, false].filter { kind in
            let available = chains[revealChain].indices.contains { canPick(revealChain, $0) && isDrawing(revealChain, $0) == kind }
            let done = made.contains { isDrawing(revealChain, $0) == kind }
            return available && !done
        }
    }

    private func closePicksIfReady() {
        guard phase == .pick else { return }
        if picksLeft.isEmpty {
            closePicks()
        }
    }

    private func closePicks() {
        guard phase == .pick else { return }
        phase = .results
        startBeat()
    }

    private func isRevealed(_ chain: Int, _ entry: Int) -> Bool {
        switch phase {
        case .play: return false
        case .over:
            guard let stop = stoppedAt else { return true }
            return chain < stop.chain || (chain == stop.chain && entry < stop.count)
        default: return chain < revealChain || (chain == revealChain && entry < revealCount)
        }
    }

    /// The book's picks count once its owner is done picking.
    private func picksAreIn(_ chain: Int) -> Bool {
        switch phase {
        case .play: return false
        case .over:
            guard let stop = stoppedAt else { return true }
            return chain < stop.chain || (chain == stop.chain && stop.picks)
        default: return chain < revealChain || (chain == revealChain && phase == .results)
        }
    }

    /// The host can end the game at any point before the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now, on the final scores as they stand. Points that were on the scoreboard stay:
    /// nailed-it guesses already shown in the replay, the ending of a book already out, and picks already
    /// in. Books still going around, pages not yet shown and picks half made score nothing.
    func finishNow() {
        guard canFinish else { return }
        switch phase {
        case .play:
            stoppedAt = (chain: 0, count: 0, picks: false)
        case .pick:
            // The owner had not finished picking: their picks so far are dropped.
            picks[revealChain] = nil
            stoppedAt = (chain: revealChain, count: revealCount, picks: false)
        case .reveal, .results:
            stoppedAt = (chain: revealChain, count: revealCount, picks: phase == .results)
        case .over:
            break
        }
        phase = .over
        stopClock()
    }

    /// A guess that got the drawing right: who drew it and who guessed it. Turns that were
    /// skipped or passed along never count, and neither does a guess with no drawing to go on.
    func match(_ chain: Int, _ entry: Int) -> (drawer: Int, guesser: Int)? {
        guard chains.indices.contains(chain), entry >= 2, chains[chain].indices.contains(entry), task(at: entry) == .guess else { return nil }
        let guess = chains[chain][entry]
        let drawn = chains[chain][entry - 1]
        let source = chains[chain][entry - 2]
        guard !guess.skipped, !drawn.skipped, !(drawn.drawing?.isEmpty ?? true), guess.author != drawn.author,
              let said = guess.text, let wanted = source.text, DoodleMatch.matches(said, wanted) else { return nil }
        return (drawn.author, guess.author)
    }

    /// The book came back to its owner still saying the word it started with.
    func survived(_ chain: Int) -> Bool {
        guard chains.indices.contains(chain), chains[chain].count > 1, let last = chains[chain].last,
              !last.skipped, let start = chains[chain][0].text, let end = last.text else { return false }
        return DoodleMatch.matches(end, start)
    }

    /// Everyone who took a real turn in a book.
    private func crew(_ chain: Int) -> Set<Int> {
        Set(chains[chain].filter { !$0.skipped }.map(\.author).filter { seats.contains($0) })
    }

    /// Points from one book, seat by seat, as far as the replay has got.
    private func points(in chain: Int) -> (matches: [Int], drawing: Int?, guess: Int?, survived: Bool) {
        var matches = Array(repeating: 0, count: players.count)
        for entry in chains[chain].indices where isRevealed(chain, entry) {
            if let pair = match(chain, entry) {
                matches[pair.drawer] += 1
                matches[pair.guesser] += 1
            }
        }
        var drawing: Int?
        var guess: Int?
        if picksAreIn(chain) {
            for entry in picks[chain] ?? [] where chains[chain].indices.contains(entry) {
                if isDrawing(chain, entry) {
                    drawing = chains[chain][entry].author
                } else {
                    guess = chains[chain][entry].author
                }
            }
        }
        let ending = !chains[chain].isEmpty && isRevealed(chain, chains[chain].count - 1)
        return (matches, drawing, guess, ending && survived(chain))
    }

    /// Points so far: nailed-it guesses as they come up in the replay, the survival bonus at the
    /// book's ending, and the owner's picks once they are in.
    var scores: [Int] {
        var totals = Array(repeating: 0, count: players.count)
        for chain in chains.indices {
            for gain in gains(in: chain) {
                totals[gain.seat] += gain.points
            }
        }
        return totals
    }

    /// Who scored what in one book, most first.
    private func gains(in chain: Int) -> [Gain] {
        guard chains.indices.contains(chain) else { return [] }
        let got = points(in: chain)
        let around = got.survived ? crew(chain) : []
        let list: [Gain] = seats.compactMap { seat in
            let bestDrawing = got.drawing == seat
            let bestGuess = got.guess == seat
            let made = around.contains(seat)
            let total = got.matches[seat] * DoodleRules.matchPoints
                + (bestDrawing ? DoodleRules.pickPoints : 0)
                + (bestGuess ? DoodleRules.pickPoints : 0)
                + (made ? DoodleRules.survivalPoints : 0)
            guard total > 0 else { return nil }
            return Gain(seat: seat, name: players[seat], points: total, matches: got.matches[seat],
                        bestDrawing: bestDrawing, bestGuess: bestGuess, survived: made)
        }
        return list.sorted { $0.points != $1.points ? $0.points > $1.points : $0.seat < $1.seat }
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    private func shownEntry(_ chain: Int, _ index: Int, for seat: Int) -> Shown {
        let entry = chains[chain][index]
        let pair = isRevealed(chain, index) ? match(chain, index) : nil
        return Shown(
            chain: chain,
            index: index,
            author: players.indices.contains(entry.author) ? players[entry.author] : "",
            mine: entry.author == seat,
            text: entry.text,
            drawing: entry.drawing,
            skipped: entry.skipped,
            owner: players.indices.contains(chain) ? players[chain] : "",
            match: pair != nil,
            drawer: pair.map { players[$0.drawer] },
            pickable: canPick(chain, index),
            picked: picksAreIn(chain) && (picks[chain] ?? []).contains(index),
            jumped: jumped(chain, index)
        )
    }

    /// Someone who is still at the party, or the host if they left.
    private func presentName(_ seat: Int) -> String {
        guard seats.contains(seat) else { return players.first ?? "" }
        return away.contains(seat) ? (players.first ?? "") : players[seat]
    }

    func view(for seat: Int) -> View {
        let player = seats.contains(seat)
        let playing = phase == .play && player
        let index = player ? chain(for: seat, step: step) : 0
        let task: Task? = playing ? self.task(at: step) : nil
        var prompt: String?
        var drawing: DoodleDrawing?
        var from: String?
        var passTo: String?
        var drawsOwn = false
        if playing {
            let earlier = chains[index].prefix(step)
            switch task {
            case .write: prompt = suggestions[index]
            case .draw: prompt = chains[index].indices.contains(step - 1) ? chains[index][step - 1].text : nil
            case .guess:
                // The most recent real drawing. If nobody in this chain has drawn yet, the words instead.
                if let found = earlier.last(where: { !($0.drawing?.isEmpty ?? true) })?.drawing {
                    drawing = found
                } else {
                    prompt = earlier.last { !($0.text ?? "").isEmpty }?.text ?? suggestions[index]
                }
            case nil: break
            }
            if step > 0, chains[index].indices.contains(step - 1) {
                let author = chains[index][step - 1].author
                if author != seat && seats.contains(author) {
                    from = players[author]
                }
            }
            if step + 1 < steps, let next = seats.first(where: { chain(for: $0, step: step + 1) == index }) {
                if next == seat {
                    drawsOwn = true
                } else {
                    passTo = players[next]
                }
            }
        }
        let onShow = chains.indices.contains(revealChain)
        // The replay shows one chain at a time, a step at a time.
        let shown: [Shown] = phase == .reveal && onShow
            ? pages(in: revealChain).filter { $0 < revealCount }.map { shownEntry(revealChain, $0, for: seat) }
            : []
        // At the ending: the first words, the last guess, and everything in between to pick from.
        let ending = (phase == .pick || phase == .results) && onShow
        let moments: [Shown] = ending
            ? chains[revealChain].indices.filter { $0 >= 1 && !chains[revealChain][$0].skipped }.map { shownEntry(revealChain, $0, for: seat) }
            : []
        let opener = ending && !chains[revealChain].isEmpty ? shownEntry(revealChain, 0, for: seat) : nil
        let finale = ending && chains[revealChain].count > 1 ? shownEntry(revealChain, chains[revealChain].count - 1, for: seat) : nil
        var best: [Shown] = []
        if phase == .over {
            for chain in chains.indices {
                for entry in (picks[chain] ?? []).sorted() where chains[chain].indices.contains(entry) {
                    best.append(shownEntry(chain, entry, for: seat))
                }
            }
        }
        let stillToPick = phase == .pick ? picksLeft : []
        let hasNext = revealChain + 1 < players.count
        let presenter = phase == .results && hasNext ? presentName(revealChain + 1) : presentName(revealChain)
        let left = deadline.map { max(0, ($0.timeIntervalSince(now()) * 10).rounded(.down) / 10) }
        let hurry = phase == .play && hurryUntil != nil
        return View(
            phase: phase,
            step: step,
            steps: steps,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            hurry: hurry,
            timeLeft: left,
            timeLimit: hurry ? DoodleRules.hurrySeconds : (clockLength ?? 0),
            position: position,
            seat: seat,
            task: task,
            prompt: prompt,
            drawing: drawing,
            done: playing && hasDone(seat),
            from: from,
            passTo: passTo,
            drawsOwn: drawsOwn,
            chain: revealChain,
            chains: chains.count,
            chainOwner: players.indices.contains(revealChain) ? players[revealChain] : "",
            myChain: player && seat == revealChain,
            presenter: presenter,
            nextOwner: hasNext ? players[revealChain + 1] : nil,
            canAdvance: canAdvance(seat),
            shown: shown,
            chainLength: pages(in: revealChain).count,
            opener: opener,
            finale: finale,
            survived: ending && survived(revealChain),
            moments: moments,
            picker: presentName(revealChain),
            canPick: phase == .pick && seat == picker && !stillToPick.isEmpty,
            pickDrawing: stillToPick.contains(true),
            pickGuess: stillToPick.contains(false),
            gains: phase == .results ? gains(in: revealChain) : [],
            best: best,
            scores: PartyScore.ranked(players, scores)
        )
    }

    static let botGuesses = [
        "A very tired horse", "Spaghetti tornado", "My landlord", "A haunted toaster", "Pizza on a rocket",
        "A sad snowman", "Grandma at the gym", "A cat lawyer", "The moon eating cheese", "A shark in a hat",
    ]

    /// A pretend player's drawing: a few loose scribbles.
    static func botDrawing() -> DoodleDrawing {
        var drawing = DoodleDrawing()
        for _ in 0..<Int.random(in: 2...4) {
            var x = Int.random(in: 200...800)
            var y = Int.random(in: 200...800)
            var points: [Int] = []
            for _ in 0..<24 {
                x = min(950, max(50, x + Int.random(in: -60...60)))
                y = min(950, max(50, y + Int.random(in: -60...60)))
                points += [x, y]
            }
            drawing.strokes.append(DoodleStroke(color: Int.random(in: 0..<DoodleDrawing.palette.count), width: 1, points: points))
        }
        return drawing
    }

    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .play:
            guard !view.done, let task = view.task else { return nil }
            switch task {
            case .write: return .write(view.prompt ?? "A cat in a bathtub")
            case .draw: return .draw(botDrawing())
            case .guess: return .write(botGuesses.randomElement() ?? "A blob")
            }
        case .pick:
            guard view.canPick else { return nil }
            let wanted = view.moments.filter { $0.pickable && ($0.drawing != nil ? view.pickDrawing : view.pickGuess) }
            return wanted.randomElement().map { .pick(chain: $0.chain, entry: $0.index) }
        default:
            return nil
        }
    }
}

// MARK: Drawing

/// Draws a doodle into whatever square it is given.
struct DoodleCanvas: View {
    let drawing: DoodleDrawing
    var extra: DoodleStroke?

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 1000
            let pen = size.width / 320
            for stroke in drawing.strokes + (extra.map { [$0] } ?? []) {
                let color = Color(hex: DoodleDrawing.palette[min(stroke.color, DoodleDrawing.palette.count - 1)])
                let width = DoodleDrawing.widths[min(stroke.width, DoodleDrawing.widths.count - 1)] * pen
                let pairs = stroke.points.count / 2
                guard pairs > 0 else { continue }
                let first = CGPoint(x: CGFloat(stroke.points[0]) * scale, y: CGFloat(stroke.points[1]) * scale)
                if pairs == 1 {
                    let dot = CGRect(x: first.x - width / 2, y: first.y - width / 2, width: width, height: width)
                    context.fill(Path(ellipseIn: dot), with: .color(color))
                    continue
                }
                var path = Path()
                path.move(to: first)
                for index in 1..<pairs {
                    path.addLine(to: CGPoint(x: CGFloat(stroke.points[index * 2]) * scale, y: CGFloat(stroke.points[index * 2 + 1]) * scale))
                }
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .background(Theme.paper)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.ink, lineWidth: 3))
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.ink).offset(y: 5))
        .padding(.bottom, 5)
        .accessibilityLabel(L("doodle.drawing"))
    }
}

/// The drawing pad: draw with a finger, pick a color and a pen, undo, clear.
struct DoodlePad: View {
    @Binding var drawing: DoodleDrawing
    /// On a small screen the colors and pens share one row, and undo and clear sit on the pad,
    /// so the pad itself gets the room.
    var compact = false
    @State private var color = 0
    @State private var width = 1
    @State private var current: DoodleStroke?

    var body: some View {
        VStack(spacing: compact ? 8 : 10) {
            GeometryReader { box in
                let side = box.size.width
                DoodleCanvas(drawing: drawing, extra: current)
                    .frame(width: side, height: side)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onChanged { value in
                                add(value.location, side: side)
                            }
                            .onEnded { _ in
                                finish()
                            }
                    )
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityElement()
            .accessibilityLabel(L("doodle.pad"))
            .accessibilityIdentifier("doodle-pad")
            .overlay(alignment: .topTrailing) {
                if compact {
                    HStack(spacing: 6) {
                        undoButton
                        clearButton
                    }
                    .padding(8)
                }
            }
            if compact {
                HStack(spacing: 4) {
                    colorButtons(size: 24)
                    Spacer(minLength: 6)
                    penButtons(size: 28)
                }
            } else {
                HStack(spacing: 6) {
                    colorButtons(size: 30)
                }
                HStack(spacing: 8) {
                    penButtons(size: 40)
                    Spacer(minLength: 0)
                    undoButton
                    clearButton
                }
            }
        }
    }

    /// One round button per color. `size` is the width of each.
    @ViewBuilder
    private func colorButtons(size: CGFloat) -> some View {
        ForEach(DoodleDrawing.palette.indices, id: \.self) { index in
            Button {
                PartyFX.tap()
                color = index
            } label: {
                Circle()
                    .fill(Color(hex: DoodleDrawing.palette[index]))
                    .frame(width: size, height: size)
                    .overlay(Circle().strokeBorder(color == index ? Theme.gold : Theme.ink, lineWidth: color == index ? 4 : 2.5))
                    .scaleEffect(color == index ? 1.15 : 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("doodle.color", ["n": String(index + 1)]))
        }
    }

    /// One button per pen size, each showing a dot that size. `size` is the width of each.
    @ViewBuilder
    private func penButtons(size: CGFloat) -> some View {
        ForEach(DoodleDrawing.widths.indices, id: \.self) { index in
            Button {
                PartyFX.tap()
                width = index
            } label: {
                let dot = (size < 40 ? 4 : 6) + CGFloat(index) * (size < 40 ? 5 : 6)
                Circle()
                    .fill(width == index ? Theme.ink : .white)
                    .frame(width: dot, height: dot)
                    .frame(width: size, height: size < 40 ? size : 36)
                    .background(Capsule().fill(width == index ? Theme.gold : Theme.surface2))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("doodle.pen", ["n": String(index + 1)]))
        }
    }

    private var undoButton: some View {
        Button {
            PartyFX.tap()
            if !drawing.strokes.isEmpty {
                drawing.strokes.removeLast()
            }
        } label: {
            Glyph("undo", size: 18)
                .foregroundStyle(.white)
                .frame(width: compact ? 38 : 44, height: compact ? 32 : 36)
                .background(Capsule().fill(Theme.surface2))
                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: compact ? 2 : 0))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("doodle.undo"))
    }

    private var clearButton: some View {
        Button {
            PartyFX.warn()
            drawing.strokes.removeAll()
        } label: {
            Glyph("trash", size: 18)
                .foregroundStyle(.white)
                .frame(width: compact ? 38 : 44, height: compact ? 32 : 36)
                .background(Capsule().fill(Theme.surface2))
                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: compact ? 2 : 0))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("doodle.clear"))
    }

    private func add(_ location: CGPoint, side: CGFloat) {
        // The stroke still under the finger counts toward the limit too.
        let used = drawing.pointCount + (current?.points.count ?? 0) / 2
        guard side > 0, used < DoodleDrawing.maxPoints else { return }
        let x = Int((location.x / side * 1000).rounded())
        let y = Int((location.y / side * 1000).rounded())
        guard (0...1000).contains(x), (0...1000).contains(y) else { return }
        if current == nil {
            current = DoodleStroke(color: color, width: width, points: [x, y])
            return
        }
        guard var stroke = current else { return }
        let count = stroke.points.count
        let dx = x - stroke.points[count - 2]
        let dy = y - stroke.points[count - 1]
        // Skip points closer than about one percent of the pad, which keeps drawings small.
        guard dx * dx + dy * dy > 64 else { return }
        stroke.points += [x, y]
        current = stroke
    }

    private func finish() {
        if let stroke = current {
            drawing.strokes.append(stroke)
        }
        current = nil
    }
}

// MARK: Screen

struct DoodleScreen: View {
    let view: DoodleRules.View
    let ctx: PartyContext
    @State private var text = ""
    @State private var drawing = DoodleDrawing()
    /// When the clock on this phone runs out: the step's own time, or the few seconds after the host said not to wait.
    @State private var deadline: Date?
    /// The height the page has to fill, to fit the drawing pad on a small screen.
    @State private var pageHeight: CGFloat = 0
    @FocusState private var typing: Bool
    @Environment(\.partyOnTV) private var onTV

    /// Below this height the pad's controls squeeze into one row so the pad can be bigger.
    static let compactHeight: CGFloat = 720

    private func send(_ action: DoodleRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    private var kicker: String {
        switch view.phase {
        case .play: return L("doodle.step", ["n": String(view.step + 1), "of": String(view.steps)])
        case .reveal, .pick, .results: return L("doodle.chainOf", ["n": String(view.chain + 1), "of": String(view.chains)])
        case .over: return L("party.final")
        }
    }

    /// The controls under the newest step of the replay. They carry the number of steps on show
    /// as their id, so the page scrolls to them, and the newest step above them, as each one lands.
    var scrollTarget: Int? {
        view.phase == .reveal && !view.shown.isEmpty ? view.shown.count : nil
    }

    /// A fresh page for each part of the replay, so it starts at the top.
    private var pageKey: String {
        view.phase == .play ? "play" : view.phase.rawValue + String(view.chain)
    }

    /// Changes whenever a new clock starts.
    private var clockKey: String {
        "\(view.phase.rawValue)-\(view.step)-\(view.position)-\(view.hurry)-\(view.timeLeft == nil)"
    }

    /// A drumroll before each book's ending and before its owner's picks come out.
    private var suspenseKey: String? {
        switch view.phase {
        case .pick: return "end\(view.chain)"
        case .results: return "picks\(view.chain)"
        default: return nil
        }
    }

    private var canSendText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        PartyPage(game: .doodle, kicker: kicker, scrolls: !(view.task == .draw && !view.done && ctx.seat >= 0), scrollTarget: scrollTarget) {
            switch view.phase {
            case .play: play
            case .reveal: reveal
            case .pick: picking
            case .results: results
            case .over:
                favorites
                PartyFinal(scores: view.scores, game: .doodle, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(DoodleRules.Action.again))
                }
            }
        }
        .id(pageKey)
        .partySuspense(suspenseKey, game: .doodle, title: L(view.phase == .pick ? "doodle.suspense" : "doodle.suspense.picks", ["name": view.picker]))
        .background {
            GeometryReader { box in
                Color.clear
                    .onAppear {
                        pageHeight = box.size.height
                    }
                    .onChange(of: box.size.height) { _, now in
                        pageHeight = now
                    }
            }
        }
        .onAppear {
            anchorClock()
        }
        .onChange(of: clockKey) { _, _ in
            anchorClock()
        }
        .onChange(of: view.phase) { _, now in
            // A game ended on its first step and played again is step one twice: start it clean.
            if now == .play {
                text = ""
                drawing = DoodleDrawing()
            }
        }
        .onChange(of: view.step) { _, _ in
            text = ""
            drawing = DoodleDrawing()
            if view.task != nil && !view.done && !onTV {
                PartyFX.sound("whoosh")
                PartyFX.tap()
            }
        }
        .onChange(of: view.shown.count) { before, now in
            guard now > before, !onTV else { return }
            if view.shown.last?.match == true {
                PartyFX.play(.land)
            } else {
                PartyFX.sound("flip")
            }
        }
        .partyTask(id: clockKey) {
            await runClock()
        }
    }

    // MARK: Clock

    /// Starts this phone's clock from the seconds the host's phone says are left.
    private func anchorClock() {
        deadline = view.timeLeft.map { PartyClock.now().addingTimeInterval($0) }
    }

    /// The books play back by themselves: the replay is on a beat, not waiting for a tap.
    private var plays: Bool {
        (view.phase == .reveal || view.phase == .results) && view.timeLeft != nil
    }

    /// A tick five seconds out, whatever is on the screen goes in a second before time,
    /// and then the host's phone calls time. In the replay, that turns the page.
    private func runClock() async {
        guard let seconds = view.timeLeft, !PartyClock.shared.held else { return }
        // Counted on the room's clock from when this step's clock started on this phone,
        // so a pause picks up where it stopped.
        let end = PartyClock.shared.end("doodle-" + clockKey, seconds: seconds)
        let left = end.timeIntervalSince(PartyClock.now())
        func wait(until offset: Double) async -> Bool {
            await PartyClock.shared.wait(until: end.addingTimeInterval(offset))
        }
        if view.phase == .play {
            if view.task != nil && ctx.seat >= 0 && !onTV && left > DoodleRules.hurrySeconds + 0.5 {
                guard await wait(until: -DoodleRules.hurrySeconds) else { return }
                PartyFX.play(.tick)
            }
            guard await wait(until: -1) else { return }
            sendWhatIsThere()
        }
        guard ctx.isHost else { return }
        // Half a second for the last drawings to arrive. The replay has nothing to wait for.
        guard await wait(until: plays ? 0 : 0.5) else { return }
        send(.timeUp)
    }

    /// "45" or "1:10".
    static func clockText(_ left: Double) -> String {
        let seconds = max(0, Int(left.rounded(.up)))
        return seconds >= 60 ? String(format: "%ld:%02ld", seconds / 60, seconds % 60) : String(seconds)
    }

    /// The time left on this step or for the picks, as seconds and a bar that runs down.
    @ViewBuilder
    private var clock: some View {
        if let deadline = deadline, view.timeLimit > 0 {
            let limit = view.timeLimit
            let choosing = view.phase == .pick
            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let left = max(0, deadline.timeIntervalSince(PartyClock.shared.time(timeline.date)))
                let share = min(1, left / limit)
                let urgent = left <= DoodleRules.hurrySeconds
                let count = String(max(1, Int(left.rounded(.up))))
                HStack(spacing: 10) {
                    Glyph("timer", size: 18)
                    Text(urgent ? L(choosing ? "doodle.pick.closing" : "doodle.pencilsDown", ["n": count]) : DoodleScreen.clockText(left))
                        .font(Theme.rounded(urgent ? 16 : 18, .black))
                        .foregroundStyle(urgent ? Theme.gold : .white)
                        .monospacedDigit()
                        .lineLimit(1)
                    GeometryReader { box in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.surface2)
                            Capsule()
                                .fill(urgent ? Theme.danger : PartyGame.doodle.accent2)
                                .frame(width: box.size.width * share)
                        }
                    }
                    .frame(height: 12)
                    .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
                }
                .foregroundStyle(.white)
                .frame(height: 24)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("doodle-clock")
        }
    }

    /// A thin bar that runs down to the next page of the replay. No numbers: there is nothing to finish.
    @ViewBuilder
    private var pageBar: some View {
        if plays, let deadline = deadline, view.timeLimit > 0 {
            let limit = view.timeLimit
            TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
                let left = max(0, deadline.timeIntervalSince(PartyClock.shared.time(timeline.date)))
                let share = min(1, left / limit)
                GeometryReader { box in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.surface2)
                        Capsule()
                            .fill(PartyGame.doodle.accent2)
                            .frame(width: box.size.width * share)
                    }
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
        }
    }

    /// Time's up: sends the drawing or the words on this phone, if there are any.
    private func sendWhatIsThere() {
        guard ctx.seat >= 0, let task = view.task, !view.done else { return }
        switch task {
        case .draw:
            if !drawing.isEmpty {
                send(.draw(drawing))
            }
        case .write, .guess:
            if canSendText {
                typing = false
                send(.write(text))
            }
        }
    }

    /// Sends the words typed for a start or a guess. Also what Return on the keyboard should do.
    func sendText() {
        guard canSendText else { return }
        typing = false
        PartyFX.sound("pop")
        send(.write(text))
    }

    // MARK: Playing

    @ViewBuilder
    private var play: some View {
        if let task = view.task, ctx.seat >= 0, !view.done {
            switch task {
            case .write: write
            case .draw: draw
            case .guess: guess
            }
        } else {
            PartyHeadline(L("doodle.waiting"), detail: L("doodle.waiting.detail"))
            clock
            stepDots
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    @ViewBuilder
    private var write: some View {
        let next = view.drawsOwn ? L("doodle.write.own") : L("doodle.write.next", ["name": view.passTo ?? ""])
        PartyHeadline(L("doodle.write.title"), detail: L("doodle.write.detail") + " " + next)
        clock
        PartyField(text: $text, placeholder: L("doodle.write.placeholder"), limit: DoodleRules.maxText, id: "doodle-field", typing: $typing, onReturn: { sendText() })
            .onAppear {
                if text.isEmpty {
                    text = view.prompt ?? ""
                }
            }
        sendButton(L("doodle.write.send"))
    }

    /// A card with words on it: what to draw, or what a chain said when nobody drew it.
    private func wordsCard(_ title: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Theme.rounded(13, .black))
                .opacity(0.7)
            Text(words)
                .font(Theme.rounded(24, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("doodle-prompt")
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .sticker(Theme.gold, radius: 18, depth: 4)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var draw: some View {
        wordsCard(view.from.map { L("doodle.draw.from", ["name": $0]) } ?? L("doodle.draw.own"), view.prompt ?? "")
        clock
        DoodlePad(drawing: $drawing, compact: pageHeight > 0 && pageHeight < DoodleScreen.compactHeight)
        let ready = !drawing.isEmpty
        Button(L("doodle.draw.send")) {
            PartyFX.sound("pop")
            send(.draw(drawing))
        }
        .buttonStyle(ready ? BigButtonStyle.color(PartyGame.doodle.accent) : BigButtonStyle.off)
        .disabled(!ready)
        .accessibilityIdentifier("doodle-send-drawing")
    }

    /// Who drew it, what a right guess is worth, and where the guess goes next.
    private var guessDetail: String {
        guard view.drawing != nil else { return L("doodle.guess.words.detail") }
        let drew = L("doodle.guess.detail", ["name": view.from ?? "", "n": String(DoodleRules.matchPoints)])
        if let next = view.passTo {
            return drew + " " + L("doodle.guess.next", ["name": next])
        }
        return drew + " " + L("doodle.guess.last")
    }

    @ViewBuilder
    private var guess: some View {
        PartyHeadline(L("doodle.guess.title"), detail: guessDetail)
        clock
        if let drawing = view.drawing {
            DoodleCanvas(drawing: drawing)
                .frame(maxWidth: 360)
                .frame(maxWidth: .infinity)
        } else {
            wordsCard(L("doodle.guess.words"), view.prompt ?? "")
        }
        PartyField(text: $text, placeholder: L("doodle.guess.placeholder"), limit: DoodleRules.maxText, id: "doodle-field", typing: $typing, onReturn: { sendText() })
        sendButton(L("doodle.guess.send"))
    }

    private func sendButton(_ title: String) -> some View {
        let ready = canSendText
        return Button(title) {
            sendText()
        }
        .buttonStyle(ready ? BigButtonStyle.color(PartyGame.doodle.accent) : BigButtonStyle.off)
        .disabled(!ready)
        .accessibilityIdentifier("doodle-send")
    }

    /// One dot per step, filled in as the chains move along.
    private var stepDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<view.steps, id: \.self) { index in
                Circle()
                    .fill(index < view.step ? PartyGame.doodle.accent2 : index == view.step ? Theme.gold : Theme.surface2)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: Replay

    /// The host on the newest guess in the replay: it got the drawing, or it went somewhere else.
    private var revealLine: String? {
        guard view.shown.count >= 2, let newest = view.shown.last, newest.drawing == nil, !newest.skipped else { return nil }
        let before = view.shown[view.shown.count - 2]
        guard before.drawing != nil, !before.skipped else { return nil }
        return HostSays(
            newest.match ? "doodle.match" : "doodle.miss",
            ["guesser": newest.author, "drawer": before.author, "guess": newest.text ?? ""],
            salt: String(newest.id)
        )
    }

    private var revealDetail: String {
        if plays {
            return L(view.myChain ? "doodle.chain.auto.yours" : "doodle.chain.auto")
        }
        return L(view.myChain ? "doodle.chain.yours" : "doodle.chain.detail", ["name": view.presenter])
    }

    /// "4 more steps", where a big room's short cut leaves pages out.
    @ViewBuilder
    private func jumpNote(_ entry: DoodleRules.Shown) -> some View {
        if let count = entry.jumped, count > 0 {
            PartyPill(text: L(count == 1 ? "doodle.jump.one" : "doodle.jump", ["n": String(count)]), color: PartyGame.doodle.accent)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var reveal: some View {
        PartyHeadline(L("doodle.chain.title", ["name": view.chainOwner]), detail: revealDetail)
        ForEach(view.shown) { entry in
            jumpNote(entry)
            shownCard(entry)
                .partyPop()
                .id(entry.index)
        }
        VStack(alignment: .leading, spacing: 12) {
            HostLine(text: revealLine, delay: 0.4)
            pageBar
            if view.canAdvance && !onTV {
                let last = view.shown.count + 1 >= view.chainLength
                Button(L(last ? "doodle.finish" : "doodle.next")) {
                    send(.next(view.position))
                }
                .buttonStyle(BigButtonStyle.color(PartyGame.doodle.accent))
                .accessibilityIdentifier("doodle-next")
                if plays {
                    Button(L("doodle.skipBook")) {
                        send(.skipBook(view.position))
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    .accessibilityIdentifier("doodle-show-all")
                } else if view.chainLength - view.shown.count > 2 {
                    Button(L("doodle.showAll")) {
                        send(.showAll(view.position))
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    .accessibilityIdentifier("doodle-show-all")
                }
            } else if !onTV && !plays {
                PartyNote(L("doodle.presenterMoves", ["name": view.presenter]))
            }
        }
        .id(view.shown.count)
    }

    private func byline(_ entry: DoodleRules.Shown) -> String {
        if entry.skipped {
            return entry.author + " " + L("doodle.skipped")
        }
        return L(entry.drawing != nil ? "doodle.drew" : entry.index == 0 ? "doodle.started" : "doodle.guessed", ["name": entry.author])
    }

    /// "Best drawing" or "Best guess", for an owner's pick.
    private func pickTitle(_ entry: DoodleRules.Shown) -> String {
        L(entry.drawing != nil ? "doodle.best.drawing" : "doodle.best.guess")
    }

    /// One page of a book. A guess that got the drawing right says so, with the points.
    /// `showPick` marks the owner's picks with their point; `showOwner` says whose book it came from.
    private func shownCard(_ entry: DoodleRules.Shown, showPick: Bool = false, showOwner: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(byline(entry))
                    .font(Theme.rounded(13, .black))
                    .opacity(0.75)
                Spacer(minLength: 0)
                if showPick && entry.picked {
                    Text(L("doodle.pick.badge", ["n": String(DoodleRules.pickPoints), "what": pickTitle(entry), "name": entry.owner]))
                        .font(Theme.rounded(12, .black))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.trailing)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Theme.gold, in: Capsule())
                }
            }
            if showOwner {
                Text(L("doodle.inBook", ["name": entry.owner]))
                    .font(Theme.rounded(12, .heavy))
                    .opacity(0.65)
            }
            if let drawing = entry.drawing {
                DoodleCanvas(drawing: drawing)
                    .frame(maxWidth: 360)
                    .frame(maxWidth: .infinity)
            } else {
                Text(entry.text ?? "")
                    .font(Theme.rounded(24, .black))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if entry.match, let drawer = entry.drawer {
                matchBadge(guesser: entry.author, drawer: drawer)
            }
        }
        .foregroundStyle(entry.drawing == nil ? Theme.ink : .white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(entry.drawing == nil ? Theme.paper : Theme.surface2, radius: 22, depth: 4)
        .padding(.bottom, 4)
    }

    /// "Nailed it! +2 Mango, +2 Jaz": the guess and the drawing both score.
    private func matchBadge(guesser: String, drawer: String) -> some View {
        HStack(spacing: 6) {
            Glyph("check", size: 15)
            Text(L("doodle.match", ["n": String(DoodleRules.matchPoints), "guesser": guesser, "drawer": drawer]))
                .font(Theme.rounded(14, .black))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .stickerCapsule(Theme.success)
        .partyPop(delay: 0.3, slam: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("doodle-match")
    }

    // MARK: The ending and the owner's picks

    /// What the book started as, next to what it ended as.
    @ViewBuilder
    private var payoff: some View {
        if let opener = view.opener, let finale = view.finale {
            jumpNote(finale)
            HStack(alignment: .top, spacing: 10) {
                endCard(L("doodle.startedAs"), opener.text ?? "", by: opener.author, color: Theme.paper)
                endCard(L("doodle.endedAs"), finale.text ?? "", by: finale.author, color: view.survived ? Theme.gold : PartyGame.doodle.accent2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .partyPop(slam: true)
            if view.survived {
                PartyPill(text: L("doodle.survived", ["n": String(DoodleRules.survivalPoints)]), color: Theme.success)
            }
            if finale.match, let drawer = finale.drawer {
                matchBadge(guesser: finale.author, drawer: drawer)
            }
            HostLine(
                text: HostSays(
                    view.survived ? "doodle.survived" : "doodle.drifted",
                    ["name": view.chainOwner, "start": opener.text ?? "", "end": finale.text ?? ""],
                    salt: view.chainOwner + String(view.chain)
                ),
                delay: 0.7
            )
        }
    }

    private func endCard(_ title: String, _ words: String, by name: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(Theme.rounded(12, .black))
                .opacity(0.7)
            Text(words)
                .font(Theme.rounded(21, .black))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(name)
                .font(Theme.rounded(12, .heavy))
                .opacity(0.7)
                .lineLimit(1)
        }
        .foregroundStyle(Theme.ink)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sticker(color, radius: 20, depth: 5)
        .padding(.bottom, 5)
    }

    /// The owner of the book picks its best drawing and its best guess. Everyone else watches.
    @ViewBuilder
    private var picking: some View {
        payoff
        if view.canPick && !onTV {
            PartyHeadline(
                L(view.pickDrawing ? "doodle.pick.drawing" : "doodle.pick.guess"),
                detail: L("doodle.pick.detail", ["n": String(DoodleRules.pickPoints)])
            )
            clock
            // Drawings first, then guesses, one kind at a time, two to a row. Not lazy, so every tile is
            // there to tap at once.
            let tiles = view.moments.filter { ($0.drawing != nil) == view.pickDrawing }
            VStack(spacing: 10) {
                ForEach(Array(stride(from: 0, to: tiles.count, by: 2)), id: \.self) { start in
                    HStack(alignment: .top, spacing: 10) {
                        pickTile(tiles[start])
                        if start + 1 < tiles.count {
                            pickTile(tiles[start + 1])
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
            }
        } else {
            PartyHeadline(L("doodle.picking", ["name": view.picker]), detail: L("doodle.picking.detail", ["n": String(DoodleRules.pickPoints)]))
            clock
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    /// A drawing or a guess to pick. One tap picks it. The owner's own are there but can't be picked.
    private func pickTile(_ entry: DoodleRules.Shown) -> some View {
        Button {
            guard entry.pickable else { return }
            PartyFX.play(.send)
            send(.pick(chain: entry.chain, entry: entry.index))
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                if let drawing = entry.drawing {
                    DoodleCanvas(drawing: drawing)
                } else {
                    Text(entry.text ?? "")
                        .font(Theme.rounded(17, .black))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 70, alignment: .topLeading)
                }
                Text(entry.pickable ? entry.author : L("doodle.pick.yours"))
                    .font(Theme.rounded(12, .black))
                    .opacity(0.75)
                    .lineLimit(1)
            }
            .foregroundStyle(entry.drawing == nil ? Theme.ink : .white)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .sticker(entry.drawing == nil ? Theme.paper : Theme.surface2, radius: 18, depth: entry.pickable ? 4 : 1)
            .opacity(entry.pickable ? 1 : 0.45)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .disabled(!entry.pickable)
        .accessibilityLabel(byline(entry))
        .accessibilityIdentifier("doodle-pick-\(entry.index)")
    }

    // MARK: After the picks

    /// The host on the owner's picks.
    private func picksLine(_ picked: [DoodleRules.Shown]) -> String? {
        let drawing = picked.first { $0.drawing != nil }?.author
        let guess = picked.first { $0.drawing == nil }?.author
        let salt = view.chainOwner + String(view.chain)
        switch (drawing, guess) {
        case let (.some(drawer), .some(guesser)):
            if drawer == guesser {
                return HostSays("doodle.picks.same", ["owner": view.chainOwner, "name": drawer], salt: salt)
            }
            return HostSays("doodle.picks", ["owner": view.chainOwner, "drawer": drawer, "guesser": guesser], salt: salt)
        case (nil, nil):
            return HostSays("doodle.picks.none", ["owner": view.chainOwner], salt: salt)
        default:
            return HostSays("doodle.picks.one", ["owner": view.chainOwner, "name": drawing ?? guess ?? ""], salt: salt)
        }
    }

    private func gainDetail(_ gain: DoodleRules.Gain) -> String {
        var parts: [String] = []
        if gain.matches > 0 {
            parts.append(L(gain.matches == 1 ? "doodle.gain.match" : "doodle.gain.matches", ["n": String(gain.matches)]))
        }
        if gain.bestDrawing {
            parts.append(L("doodle.best.drawing"))
        }
        if gain.bestGuess {
            parts.append(L("doodle.best.guess"))
        }
        if gain.survived {
            parts.append(L("doodle.gain.around"))
        }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private var results: some View {
        let picked = view.moments.filter(\.picked)
        PartyHeadline(L("doodle.results.title", ["name": view.chainOwner]))
        if !picked.isEmpty {
            PartySection(L("doodle.results.picks", ["name": view.chainOwner]))
            ForEach(picked) { entry in
                shownCard(entry, showPick: true)
                    .partyPop(slam: true)
            }
        }
        HostLine(text: picksLine(picked), delay: 0.6)
        if !view.gains.isEmpty {
            PartySection(L("doodle.results.points"))
            ForEach(view.gains) { gain in
                PartyRow(title: gain.name, detail: gainDetail(gain), value: "+" + String(gain.points), highlight: gain.seat == ctx.seat)
            }
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: PartyGame.doodle.accent)
        pageBar
        if view.canAdvance && !onTV {
            let title: String = {
                guard let next = view.nextOwner else { return L("doodle.toFinal") }
                return ctx.seat == view.chain + 1 ? L("doodle.showMine") : L("doodle.nextChain", ["name": next])
            }()
            Button(title) {
                send(.next(view.position))
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.doodle.accent))
            .accessibilityIdentifier("doodle-next")
        } else if !onTV {
            if plays {
                PartyNote(L(view.nextOwner == nil ? "doodle.auto.final" : "doodle.auto.next", ["name": view.nextOwner ?? ""]))
            } else {
                PartyNote(L(view.nextOwner == nil ? "doodle.presenterMoves" : "doodle.presenterNext", ["name": view.presenter]))
            }
        }
    }

    // MARK: The end

    /// Every owner's picks, and how the points worked, above the final scores.
    @ViewBuilder
    private var favorites: some View {
        if !view.best.isEmpty {
            PartySection(L("doodle.best"))
            ForEach(view.best) { entry in
                shownCard(entry, showPick: true, showOwner: true)
                    .partyPop()
            }
        }
        PartySection(L("doodle.scoring.title"))
        PartyNote(L("doodle.scoring", [
            "match": String(DoodleRules.matchPoints),
            "pick": String(DoodleRules.pickPoints),
            "around": String(DoodleRules.survivalPoints),
        ]))
    }
}
