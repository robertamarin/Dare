import SwiftUI

// Letter Blitz
//
// Every round deals a letter and six categories. Everyone fills in one answer per category,
// each starting with that letter, against the clock. All at once, so a room of twenty four is
// as quick as a room of three.
//
// Then the room looks over the answers one category at a time. Anyone can give an answer a
// thumbs down, and one that half the other players turn down is struck. An answer only scores
// when nobody else wrote it too: two people with the same word both get nothing, a Clash.
//
// On one phone passed around, each player gets the phone in turn to write with no clock, then
// the table goes over the answers together and strikes what it doesn't like.

/// The content file: the categories, the letters a round can draw, and words the pretend players know.
struct BlitzFile: Codable {
    let categories: [String]
    /// Grown up categories, mixed in on a wild night.
    var wild: [String]? = nil
    /// The letters a round can be dealt. The hard ones are left out.
    var letters: [String]? = nil
    /// Common words by their first letter, lowercase, for the pretend players.
    var bank: [String: [String]]? = nil
    /// The host's lines at the scores, by moment, with {placeholders}.
    var host: [String: [String]]? = nil
}

final class BlitzRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case write, challenge, reveal, over
    }

    /// What became of one answer, once the round is scored.
    enum Mark: String, Codable {
        case scored, clash, struck, offLetter, blank
    }

    /// One answer on a challenge page. Everyone who wrote the same thing shares one.
    struct Answer: Codable, Equatable, Identifiable {
        /// The answer boiled down, the same for everyone who wrote it.
        let id: String
        /// As the first of them typed it.
        let text: String
        let names: [String]
        /// More than one person wrote it, so nobody scores it.
        let clash: Bool
        /// It does not start with the round's letter, so it never scores.
        let offLetter: Bool
        /// Thumbs down so far, from everyone but its writers.
        let downs: Int
        let struck: Bool
        /// This seat wrote it.
        let mine: Bool
        /// This seat gave it a thumbs down.
        let downed: Bool
    }

    /// One category of the challenge step, with every answer written for it.
    struct Page: Codable, Equatable {
        /// Which of the round's categories, counting from zero.
        var category: Int
        /// Where the page is among the pages, counting from zero. Categories nobody answered are skipped.
        var number: Int
        var of: Int
        var title: String
        var answers: [Answer]
        /// Who wrote nothing here.
        var blank: [String]
    }

    /// One of this seat's answers at the scores.
    struct Cell: Codable, Equatable {
        let category: String
        let text: String
        let mark: Mark
    }

    /// One player's round at the scores.
    struct Line: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let gain: Int
        /// The answers that scored.
        let words: [String]
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        var letter: String
        var categories: [String]
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Skips and clocks sent for an earlier step are ignored.
        var step: Int
        /// Seconds on the clock for this step, and which clock it is.
        var timeLimit: Int
        var clock: Int
        // This seat only.
        var seat: Int
        /// This seat has sent its answers.
        var sent: Bool
        /// This seat's own answers, once sent. Never anybody else's while the round is being written.
        var mine: [String]
        // The challenge.
        var page: Page?
        // The scores.
        /// This seat's answers and what became of them.
        var cells: [Cell]
        /// Everyone's round, most words first.
        var lines: [Line]
        /// Who found the most words this round, and how many. Empty when nobody scored.
        var best: [String]
        var bestCount: Int
        var hostLine: String?
        /// What this seat scored this round.
        var gain: Int
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        /// The seat's answers, one per category, blank where they had nothing.
        case send([String])
        /// A thumbs down on an answer, or taking one back. From the table on one phone it strikes the answer outright.
        case down(category: Int, key: String)
        /// Host: on to the next category, or to the scores after the last one.
        case nextPage(step: Int)
        case next
        case again
        case skipWaiting(step: Int)
        /// Host: the clock for this step ran out.
        case timeUp(step: Int, clock: Int)
    }

    /// Categories in a round.
    static let perRound = 6
    /// The writing clock. The clock is the game, so it runs even when the host picked no timer.
    static let writeSeconds = 90
    static let maxAnswer = 40
    /// From this many players a round takes longer to look over, so the game plays one fewer.
    static let bigGroup = 13
    /// The letters to use when the content file has none: every letter with plenty of words.
    static let fairLetters = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "R", "S", "T", "W"]
    /// Little words dropped from the front of an answer, so "The Moon" and "moon" are the same.
    static let articles: Set<String> = ["a", "an", "the"]

    static func rounds(players: Int) -> Int {
        players >= bigGroup ? 3 : 4
    }

    /// Long enough to read every answer on a page. A bigger room writes more of them.
    static func pageSeconds(players: Int) -> Int {
        min(30, 15 + players / 2)
    }

    let game = PartyGame.blitz
    private(set) var players: [String]
    /// One phone passed around: nobody plays against a clock.
    let onePhone: Bool
    private let pool: [String]
    private var usedCategories: Set<Int> = []
    private let letterPool: [String]
    private var usedLetters: Set<String> = []
    private let hostLines: [String: [String]]
    private(set) var phase = Phase.write
    private(set) var round = 0
    private(set) var rounds: Int
    private(set) var letter = ""
    private(set) var categories: [String] = []
    /// Each seat's answers this round, one per category.
    private(set) var answers: [Int: [String]] = [:]
    /// Thumbs down: by category, then by answer, the seats that gave one.
    private var downs: [Int: [String: Set<Int>]] = [:]
    /// One phone: the answers the table struck together, by category.
    private var tableStrikes: [Int: Set<String>] = [:]
    /// The categories the challenge goes through, in order. Ones nobody answered are left out.
    private var pages: [Int] = []
    private(set) var page = 0
    private var marks: [Int: [Mark]] = [:]
    private var gains: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var away: Set<Int> = []
    /// Which clock is running for this step. Bumped on every new step, so every screen restarts it.
    private(set) var clock = 0
    private var hostLine: String?

    init?(players: [String], file: BlitzFile?, settings: PartySettings) {
        guard players.count >= PartyGame.blitz.minPlayers, let file = file else { return nil }
        let mixed = WildMix.mix(file.categories, file.wild, share: settings.wild)
        let fresh = PartyMemory.fresh(mixed, .blitz, enough: BlitzRules.perRound * 8) { $0 }
        // Each category once, however the lists overlap.
        var seen = Set<String>()
        let unique = fresh.filter { seen.insert($0).inserted }
        guard unique.count >= BlitzRules.perRound * 2 else { return nil }
        let letters = (file.letters ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { $0.count == 1 }
        self.players = players
        self.onePhone = settings.onePhone
        self.pool = unique
        self.letterPool = letters.count >= 6 ? letters : BlitzRules.fairLetters
        self.hostLines = file.host ?? [:]
        self.rounds = BlitzRules.rounds(players: players.count)
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }

    /// The seats with a phone in the game right now.
    private var here: [Int] {
        seats.filter { !away.contains($0) }
    }

    /// Where the game is: the round, the phase, and the page of the challenge.
    var step: Int {
        round * 1000 + (Phase.allCases.firstIndex(of: phase) ?? 0) * 100 + (phase == .challenge ? page : 0)
    }

    /// Seconds on the clock right now. None when one phone is passed around.
    var timeLimit: Int {
        guard !onePhone else { return 0 }
        switch phase {
        case .write: return PartyTimer.always(BlitzRules.writeSeconds)
        case .challenge: return PartyTimer.seconds(BlitzRules.pageSeconds(players: players.count))
        default: return 0
        }
    }

    /// The host may stop the writing early once there are answers to compare.
    var canSkip: Bool {
        guard phase == .write else { return false }
        return answers.count >= min(2, max(1, here.count))
    }

    private func startRound() {
        round += 1
        var letters = letterPool.filter { !usedLetters.contains($0) }
        if letters.isEmpty {
            usedLetters = []
            letters = letterPool
        }
        letter = letters.randomElement() ?? "S"
        usedLetters.insert(letter)
        var open = Array(pool.indices).filter { !usedCategories.contains($0) }
        if open.count < BlitzRules.perRound {
            usedCategories = []
            open = Array(pool.indices)
        }
        let picked = Array(open.shuffled().prefix(BlitzRules.perRound))
        usedCategories.formUnion(picked)
        categories = picked.map { pool[$0] }
        PartyMemory.remember(.blitz, categories)
        answers = [:]
        downs = [:]
        tableStrikes = [:]
        pages = []
        page = 0
        marks = [:]
        gains = [:]
        hostLine = nil
        phase = .write
        clock += 1
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        return phase == .write && answers[seat] == nil
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        phase == .write ? L("blitz.step", ["letter": letter]) : ""
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
        } else {
            away.remove(seat)
        }
        moveOnIfReady()
    }

    /// A phone that walks in mid game takes the next seat. It writes if the round is still being
    /// written, and can judge answers from the challenge on.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        players.append(name)
        scores.append(0)
        return true
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .send(list):
            guard phase == .write, seats.contains(seat), answers[seat] == nil else { return }
            answers[seat] = BlitzRules.cleaned(list, count: categories.count)
            moveOnIfReady()
        case let .down(category, key):
            guard phase == .challenge, pages.indices.contains(page), pages[page] == category else { return }
            let authors = writers(of: key, in: category)
            guard !authors.isEmpty else { return }
            if seat == PartySeat.table {
                // One phone: the table talks it over, and one tap strikes the answer for everyone.
                guard onePhone else { return }
                var struck = tableStrikes[category] ?? []
                if struck.contains(key) {
                    struck.remove(key)
                } else {
                    struck.insert(key)
                }
                tableStrikes[category] = struck
            } else {
                guard seats.contains(seat), !authors.contains(seat) else { return }
                var byKey = downs[category] ?? [:]
                var who = byKey[key] ?? []
                if who.contains(seat) {
                    who.remove(seat)
                } else {
                    who.insert(seat)
                }
                byKey[key] = who
                downs[category] = byKey
            }
        case let .nextPage(at):
            guard host, at == step, phase == .challenge else { return }
            turnPage()
        case .next:
            guard host, phase == .reveal else { return }
            if round >= rounds {
                phase = .over
                clock += 1
            } else {
                startRound()
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            rounds = BlitzRules.rounds(players: players.count)
            round = 0
            // The letters and categories already played stay used, so a second game deals new ones.
            startRound()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            startChallenge()
        case let .timeUp(at, which):
            guard host, !onePhone, at == step, which == clock else { return }
            if phase == .write {
                // The clock is the game: whatever is in is the round.
                startChallenge()
            } else if phase == .challenge {
                turnPage()
            }
        }
    }

    /// The host can end the game whenever it is under way and not already on the final scores.
    var canFinish: Bool {
        phase != .over
    }

    /// Ends the game now. A round still being written or judged is dropped, so nobody gets half a
    /// round. A round already on its scores counts.
    func finishNow() {
        guard canFinish else { return }
        if phase != .reveal {
            answers = [:]
            downs = [:]
            tableStrikes = [:]
            pages = []
        }
        phase = .over
        // Stops every clock still running, so a late time up is ignored.
        clock += 1
    }

    private func moveOnIfReady() {
        guard phase == .write, !answers.isEmpty else { return }
        if here.allSatisfy({ answers[$0] != nil }) {
            startChallenge()
        }
    }

    /// Time is up: on to the answers, one category at a time.
    private func startChallenge() {
        guard phase == .write else { return }
        pages = categories.indices.filter { category in
            answers.keys.contains { !BlitzRules.key(text($0, category)).isEmpty }
        }
        page = 0
        clock += 1
        if pages.isEmpty {
            // Nobody wrote a thing. Straight to the scores, such as they are.
            score()
        } else {
            phase = .challenge
        }
    }

    private func turnPage() {
        guard phase == .challenge else { return }
        if page + 1 < pages.count {
            page += 1
            clock += 1
        } else {
            score()
        }
    }

    // MARK: Answers

    /// One seat's answer in one category, as sent. Empty for none.
    private func text(_ seat: Int, _ category: Int) -> String {
        guard let list = answers[seat], list.indices.contains(category) else { return "" }
        return list[category]
    }

    /// The answers in a category, the same ones together, in the order the seats sit.
    private func groups(in category: Int) -> [(key: String, seats: [Int])] {
        var order: [String] = []
        var bySeat: [String: [Int]] = [:]
        for seat in answers.keys.sorted() {
            let key = BlitzRules.key(text(seat, category))
            guard !key.isEmpty else { continue }
            if bySeat[key] == nil {
                order.append(key)
            }
            bySeat[key, default: []].append(seat)
        }
        return order.map { (key: $0, seats: bySeat[$0] ?? []) }
    }

    /// Everyone who wrote this answer in this category.
    private func writers(of key: String, in category: Int) -> [Int] {
        guard !key.isEmpty else { return [] }
        return answers.keys.sorted().filter { BlitzRules.key(text($0, category)) == key }
    }

    /// Struck by the table, or turned down by at least half of the other players here.
    private func isStruck(_ key: String, in category: Int) -> Bool {
        if tableStrikes[category]?.contains(key) == true { return true }
        let authors = Set(writers(of: key, in: category))
        let judges = here.filter { !authors.contains($0) }
        guard !judges.isEmpty else { return false }
        let given = downs[category]?[key] ?? []
        let against = given.filter { judges.contains($0) }.count
        return against > 0 && against * 2 >= judges.count
    }

    private func mark(_ seat: Int, _ category: Int) -> Mark {
        let typed = text(seat, category)
        let key = BlitzRules.key(typed)
        guard !key.isEmpty else { return .blank }
        guard BlitzRules.fits(typed, letter: letter) else { return .offLetter }
        if writers(of: key, in: category).count > 1 { return .clash }
        return isStruck(key, in: category) ? .struck : .scored
    }

    private func score() {
        var newMarks: [Int: [Mark]] = [:]
        var newGains: [Int: Int] = [:]
        for seat in seats {
            let row = categories.indices.map { mark(seat, $0) }
            newMarks[seat] = row
            let gain = row.filter { $0 == .scored }.count
            newGains[seat] = gain
            scores[seat] += gain
        }
        marks = newMarks
        gains = newGains
        hostLine = pickHostLine()
        phase = .reveal
        // Stops every clock still running for the challenge.
        clock += 1
    }

    /// The answers that scored for a seat this round.
    private func scoredWords(_ seat: Int) -> [String] {
        guard let row = marks[seat] else { return [] }
        return categories.indices.filter { row.indices.contains($0) && row[$0] == .scored }.map { text(seat, $0) }
    }

    /// The host's word on the round: the best, a tie, a big Clash, or nobody at all.
    private func pickHostLine() -> String? {
        let best = seats.map { gains[$0] ?? 0 }.max() ?? 0
        if best == 0 {
            return hostSays("nobody", [:])
        }
        var biggest: (text: String, count: Int)? = nil
        for category in categories.indices {
            for group in groups(in: category) where group.seats.count >= 3 && group.seats.count > (biggest?.count ?? 0) {
                let first = group.seats.first ?? 0
                if BlitzRules.fits(text(first, category), letter: letter) {
                    biggest = (text: text(first, category), count: group.seats.count)
                }
            }
        }
        if let biggest = biggest, Bool.random() {
            return hostSays("clash", ["word": biggest.text, "n": String(biggest.count)])
        }
        let top = seats.filter { (gains[$0] ?? 0) == best }.map { players[$0] }
        if top.count == 1 {
            return hostSays("best", ["name": top[0], "n": String(best)])
        }
        return hostSays("tie", ["names": PartyNames.list(top), "n": String(best)])
    }

    private func hostSays(_ moment: String, _ values: [String: String]) -> String? {
        guard var line = hostLines[moment]?.randomElement() else { return nil }
        for (name, value) in values {
            line = line.replacingOccurrences(of: "{\(name)}", with: value)
        }
        return line
    }

    // MARK: Matching

    /// One line per category, trimmed and cut to size, blank where there was nothing.
    static func cleaned(_ list: [String], count: Int) -> [String] {
        (0..<count).map { (index: Int) -> String in
            guard list.indices.contains(index) else { return "" }
            let flat = list[index].split(whereSeparator: \.isNewline).joined(separator: " ")
            return String(flat.trimmingCharacters(in: .whitespacesAndNewlines).prefix(BlitzRules.maxAnswer))
        }
    }

    /// An answer boiled down to lowercase words: no accents, no punctuation, and no "a", "an" or
    /// "the" in front. "The Banana!" becomes "banana".
    static func normalized(_ raw: String) -> String {
        let folded = raw.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        let space: Character = " "
        let plain = String(folded.map { ($0.isLetter || $0.isNumber) ? $0 : space })
        var words = plain.split(separator: space).map { String($0) }
        if words.count > 1, let first = words.first, BlitzRules.articles.contains(first) {
            words.removeFirst()
        }
        return words.joined(separator: " ")
    }

    /// What two answers must share to be the same answer: the words run together, and a plural
    /// counts as the single, so "ice cream" meets "icecream" and "apples" meets "apple".
    static func key(_ raw: String) -> String {
        var key = normalized(raw).replacingOccurrences(of: " ", with: "")
        if key.count > 3 && key.hasSuffix("s") {
            key.removeLast()
        }
        return key
    }

    /// The answer starts with the round's letter.
    static func fits(_ raw: String, letter: String) -> Bool {
        guard let first = normalized(raw).first, let wanted = letter.lowercased().first else { return false }
        return first == wanted
    }

    // MARK: Views

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    private func makePage(_ category: Int, number: Int, for seat: Int) -> Page {
        var list: [Answer] = []
        for group in groups(in: category) {
            let first = group.seats.first ?? 0
            let typed = text(first, category)
            let given = downs[category]?[group.key] ?? []
            list.append(Answer(
                id: group.key,
                text: typed,
                names: group.seats.filter { seats.contains($0) }.map { players[$0] },
                clash: group.seats.count > 1,
                offLetter: !BlitzRules.fits(typed, letter: letter),
                downs: given.filter { !group.seats.contains($0) }.count,
                struck: isStruck(group.key, in: category),
                mine: group.seats.contains(seat),
                downed: given.contains(seat)
            ))
        }
        // The answers that can still score first, then the Clashes, then the wrong letters.
        func rank(_ answer: Answer) -> Int {
            answer.offLetter ? 2 : (answer.clash ? 1 : 0)
        }
        list.sort { first, second in
            rank(first) != rank(second) ? rank(first) < rank(second) : first.text.lowercased() < second.text.lowercased()
        }
        let blank = here.filter { BlitzRules.key(text($0, category)).isEmpty }.map { players[$0] }
        return Page(
            category: category,
            number: number,
            of: pages.count,
            title: categories.indices.contains(category) ? categories[category] : "",
            answers: list,
            blank: blank
        )
    }

    func view(for seat: Int) -> View {
        var shownPage: Page? = nil
        if phase == .challenge, pages.indices.contains(page) {
            shownPage = makePage(pages[page], number: page, for: seat)
        }
        let open = phase == .reveal
        var cells: [Cell] = []
        var lines: [Line] = []
        var best = 0
        if open {
            if let row = marks[seat] {
                cells = categories.indices.map { category in
                    Cell(
                        category: categories[category],
                        text: text(seat, category),
                        mark: row.indices.contains(category) ? row[category] : .blank
                    )
                }
            }
            lines = seats
                .map { Line(seat: $0, name: players[$0], gain: gains[$0] ?? 0, words: scoredWords($0)) }
                .sorted { $0.gain != $1.gain ? $0.gain > $1.gain : $0.seat < $1.seat }
            best = lines.first?.gain ?? 0
        }
        let writing = phase == .write || phase == .challenge
        return View(
            phase: phase,
            round: round,
            rounds: rounds,
            letter: letter,
            categories: categories,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            timeLimit: timeLimit,
            clock: clock,
            seat: seat,
            sent: answers[seat] != nil,
            mine: writing ? (answers[seat] ?? []) : [],
            page: shownPage,
            cells: cells,
            lines: lines,
            best: best > 0 ? lines.filter { $0.gain == best }.map(\.name) : [],
            bestCount: best,
            hostLine: open ? hostLine : nil,
            gain: open ? (gains[seat] ?? 0) : 0,
            scores: PartyScore.ranked(players, scores)
        )
    }

    // MARK: Bots

    /// The words the pretend players know, by first letter.
    private static let botBank: [String: [String]] = ContentStore.shared.partyFile("blitz", as: BlitzFile.self)?.bank ?? [:]

    /// The pretend players fill in most categories from a bank of everyday words, and leave the
    /// rest blank. Now and then one turns down the first answer on a page.
    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .write:
            guard view.seat >= 0, !view.sent else { return nil }
            let words = botBank[view.letter.lowercased()] ?? []
            let list = view.categories.indices.map { _ -> String in
                guard !words.isEmpty, Int.random(in: 0..<10) < 6 else { return "" }
                return words.randomElement() ?? ""
            }
            return .send(list)
        case .challenge:
            guard view.seat >= 0, let page = view.page else { return nil }
            guard !page.answers.contains(where: { $0.downed }) else { return nil }
            guard (view.seat + page.number + view.round) % 3 == 0 else { return nil }
            guard let target = page.answers.first(where: { !$0.mine && !$0.struck && !$0.offLetter && !$0.clash }) else { return nil }
            return .down(category: page.category, key: target.id)
        default:
            return nil
        }
    }
}

// MARK: Screen

struct BlitzScreen: View {
    let view: BlitzRules.View
    let ctx: PartyContext
    @State private var texts: [String] = []
    @State private var startedAt = PartyClock.now()
    @FocusState private var focus: Int?
    @Environment(\.partyOnTV) private var onTV

    private var accent: Color { PartyGame.blitz.accent }
    private var accent2: Color { PartyGame.blitz.accent2 }

    private func send(_ action: BlitzRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The screen the whole room watches: a TV, or the phone lying on the table when it's passed around.
    private var big: Bool {
        ctx.seat == PartySeat.table
    }

    private var kicker: String {
        view.phase == .over ? L("party.final") : L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])
    }

    /// From this many players the host's button sits above the long lists, so it is never a scroll away.
    private var crowd: Bool {
        view.scores.count >= 8
    }

    /// Which clock is running. A new step starts it again.
    private var clockKey: String {
        "blitz-" + String(view.step) + "-" + String(view.clock)
    }

    /// Everyone on their own phone plays against the clock. One phone passed around does not.
    private var clockShown: Bool {
        !ctx.pass && view.timeLimit > 0 && (view.phase == .write || view.phase == .challenge)
    }

    /// Only phones act when time runs out: the big screen just shows the clock, and the
    /// UI walkthrough never runs out of time.
    private var clockFires: Bool {
        clockShown && !onTV && !AppModel.isUITest
    }

    var body: some View {
        PartyPage(game: .blitz, kicker: kicker) {
            switch view.phase {
            case .write:
                write
            case .challenge:
                challenge
            case .reveal:
                reveal
            case .over:
                PartyFinal(scores: view.scores, game: .blitz, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(BlitzRules.Action.again))
                }
            }
        }
        .partySuspense(
            view.phase == .reveal ? "blitz\(view.round)" : nil,
            game: .blitz,
            title: L("blitz.suspense"),
            climb: climb
        )
        .onChange(of: clockKey, initial: true) { _, _ in
            startedAt = PartyClock.now()
        }
        .onChange(of: view.round, initial: true) { _, _ in
            resetTexts()
        }
        .onChange(of: view.seat) { _, _ in
            // One phone handed on: the next player starts with empty boxes.
            resetTexts()
        }
        .partyTask(id: clockKey) {
            await runClock()
        }
    }

    private func resetTexts() {
        texts = Array(repeating: "", count: view.categories.count)
        focus = nil
    }

    /// When the clock runs out: send whatever is typed, then the host moves the game on.
    private func runClock() async {
        guard clockFires else { return }
        let step = view.step
        let clock = view.clock
        let phase = view.phase
        let end = PartyClock.shared.end(clockKey, seconds: Double(view.timeLimit))
        guard await PartyClock.shared.wait(until: end) else { return }
        if phase == .write && ctx.seat >= 0 && !view.sent {
            focus = nil
            send(.send(texts))
        }
        // A moment for the last answers to arrive before the host calls time.
        let grace = phase == .write ? 1.5 : 0
        guard await PartyClock.shared.wait(until: end.addingTimeInterval(grace)), ctx.isHost else { return }
        send(.timeUp(step: step, clock: clock))
    }

    /// The host's "Don't wait" for this step. The rules ignore it until there is enough to go on.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    // MARK: The letter

    private var letterCard: some View {
        HStack(spacing: 16) {
            letterTile(size: big ? 120 : 96)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("blitz.letter.kicker").uppercased())
                    .font(Theme.rounded(12, .black))
                    .foregroundStyle(Theme.muted)
                Text(L("blitz.letter.title", ["letter": view.letter]))
                    .font(Theme.rounded(big ? 26 : 21, .black))
                    .hardShadow(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 4)
    }

    private func letterTile(size: CGFloat) -> some View {
        Text(view.letter)
            .font(Theme.rounded(size * 0.66, .black))
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            .sticker(accent2, radius: size * 0.24, depth: size > 60 ? 6 : 3)
            .rotationEffect(.degrees(-4))
            .partyPop(slam: true)
            .accessibilityLabel(L("blitz.letter.label", ["letter": view.letter]))
            .accessibilityIdentifier("blitz-letter")
    }

    // MARK: Writing

    @ViewBuilder
    private var write: some View {
        letterCard
        if clockShown {
            PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: accent2)
        }
        if ctx.seat >= 0 && !view.sent {
            VStack(spacing: 12) {
                ForEach(Array(view.categories.enumerated()), id: \.offset) { item in
                    field(item.offset, item.element)
                }
            }
            let filled = texts.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
            Button(L("blitz.send", ["n": String(filled), "of": String(view.categories.count)])) {
                focus = nil
                PartyFX.play(.send)
                send(.send(texts))
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("blitz-send")
            PartyNote(L(ctx.pass ? "blitz.write.pass" : "blitz.write.note"))
        } else if ctx.seat >= 0 {
            PartyHeadline(L("blitz.sent"), detail: L("blitz.sent.detail"))
            ForEach(Array(view.categories.enumerated()), id: \.offset) { item in
                let mine = view.mine.indices.contains(item.offset) ? view.mine[item.offset] : ""
                PartyRow(title: mine.isEmpty ? L("blitz.blank") : mine, detail: item.element, value: "")
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        } else {
            PartyHeadline(L("blitz.table.write"), detail: L("blitz.table.write.detail"))
            ForEach(Array(view.categories.enumerated()), id: \.offset) { item in
                PartyRow(title: item.element, detail: "", value: String(item.offset + 1))
            }
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    private func binding(_ index: Int) -> Binding<String> {
        Binding(
            get: { texts.indices.contains(index) ? texts[index] : "" },
            set: { value in
                var list = texts
                while list.count <= index {
                    list.append("")
                }
                list[index] = String(value.prefix(BlitzRules.maxAnswer))
                texts = list
            }
        )
    }

    /// One category and its box. Next on the keyboard goes straight to the box below.
    private func field(_ index: Int, _ category: String) -> some View {
        let value = texts.indices.contains(index) ? texts[index] : ""
        let last = index >= view.categories.count - 1
        let typed = !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let off = typed && !BlitzRules.fits(value, letter: view.letter)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(category)
                    .font(Theme.rounded(15, .heavy))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if off {
                    Text(L("blitz.hint", ["letter": view.letter]))
                        .font(Theme.rounded(12, .black))
                        .foregroundStyle(Theme.gold)
                }
            }
            TextField("", text: binding(index), prompt: Text(L("blitz.placeholder", ["letter": view.letter])).foregroundColor(Color.white.opacity(0.4)))
                .font(Theme.rounded(20, .heavy))
                .foregroundStyle(.white)
                .focused($focus, equals: index)
                .submitLabel(last ? .done : .next)
                .onSubmit {
                    if last {
                        focus = nil
                    } else {
                        focus = index + 1
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .sticker(focus == index ? Theme.surface : Theme.surface2, radius: 16, depth: 3, line: 2.5)
                .accessibilityIdentifier("blitz-field-\(index)")
        }
    }

    // MARK: The challenge

    @ViewBuilder
    private var challenge: some View {
        if let page = view.page {
            HStack(spacing: 14) {
                letterTile(size: big ? 70 : 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("blitz.page.of", ["n": String(page.number + 1), "of": String(page.of)]).uppercased())
                        .font(Theme.rounded(12, .black))
                        .opacity(0.6)
                    Text(page.title)
                        .font(Theme.rounded(big ? 30 : 23, .black))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("blitz-category")
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.ink)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sticker(Theme.paper, radius: 24, depth: 5)
            .padding(.bottom, 4)
            if clockShown {
                PartyClockBar(limit: view.timeLimit, startedAt: startedAt, color: accent2)
            }
            PartyNote(L(big ? (ctx.pass ? "blitz.challenge.table" : "blitz.challenge.tv") : "blitz.challenge.note"))
            if crowd {
                pageNext(page)
            }
            answersGrid(page)
                .id(page.number)
            if !page.blank.isEmpty {
                PartyNote(L("blitz.blank.names", ["names": BlitzScreen.short(page.blank)]))
            }
            if !crowd {
                pageNext(page)
            }
        }
    }

    /// The answers that can still score in a grid, two or three to a row so twenty four fit on a
    /// screen, then each Clash on a line of its own with everyone who wrote it.
    @ViewBuilder
    private func answersGrid(_ page: BlitzRules.Page) -> some View {
        let singles = page.answers.filter { !$0.clash }
        let clashes = page.answers.filter { $0.clash }
        if !singles.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: big ? 210 : 140), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(Array(singles.enumerated()), id: \.element.id) { item in
                    chip(item.element, page: page, index: item.offset)
                }
            }
        }
        if !clashes.isEmpty {
            PartySection(L("blitz.clashes"))
            ForEach(Array(clashes.enumerated()), id: \.element.id) { item in
                chip(item.element, page: page, index: singles.count + item.offset)
            }
        }
    }

    /// Whether this screen can turn down this answer: a player's own phone, or the table on one phone.
    private func canTurnDown(_ answer: BlitzRules.Answer) -> Bool {
        guard !onTV, !answer.mine, !answer.clash, !answer.offLetter else { return false }
        return big ? ctx.pass : ctx.seat >= 0
    }

    private func chip(_ answer: BlitzRules.Answer, page: BlitzRules.Page, index: Int) -> some View {
        let tappable = canTurnDown(answer)
        let out = answer.struck || answer.offLetter
        let fill: Color = answer.mine ? Theme.gold : (answer.clash ? Theme.danger : (out ? Theme.surface : Theme.surface2))
        let ink: Color = answer.mine ? Theme.ink : .white
        return Button {
            guard tappable else { return }
            PartyFX.play(answer.downed ? .pick : .strike)
            send(.down(category: page.category, key: answer.id))
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(answer.text)
                    .font(Theme.rounded(big ? 22 : 17, .heavy))
                    .strikethrough(out, color: ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    if answer.clash {
                        badge(L("blitz.clash"), on: ink)
                    } else if answer.offLetter {
                        badge(L("blitz.offLetter"), on: ink)
                    } else if answer.struck {
                        badge(L("blitz.struck"), on: ink)
                    }
                    Text(answer.names.joined(separator: ", "))
                        .font(Theme.rounded(big ? 15 : 12, .bold))
                        .opacity(0.8)
                        .lineLimit(answer.clash ? 3 : 1)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if tappable || answer.downs > 0 {
                        thumb(answer, on: ink)
                    }
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sticker(fill, radius: 16, depth: answer.downed ? 1 : 3, line: 2.5)
            .opacity(out ? 0.75 : 1)
            .padding(.bottom, 3)
        }
        .buttonStyle(.plain)
        // Not `disabled`, which would fade the answers for everyone who is only reading them.
        .allowsHitTesting(tappable)
        .accessibilityLabel(answer.text + ", " + answer.names.joined(separator: ", "))
        .accessibilityIdentifier("blitz-answer-\(index)")
        .partyPop(delay: PartyFX.slow ? min(1.2, Double(index) * 0.05) : 0)
    }

    /// The thumbs down: gold once this phone has given one, with the count so far.
    private func thumb(_ answer: BlitzRules.Answer, on ink: Color) -> some View {
        HStack(spacing: 3) {
            Glyph("thumbsup", size: 13)
                .rotationEffect(.degrees(180))
            if answer.downs > 0 {
                Text(String(answer.downs))
                    .font(Theme.rounded(12, .black))
                    .monospacedDigit()
            }
        }
        .foregroundStyle(answer.downed ? Theme.ink : ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(answer.downed ? Theme.gold : Color.white.opacity(0.16), in: Capsule())
        .accessibilityHidden(true)
    }

    private func badge(_ text: String, on ink: Color) -> some View {
        Text(text)
            .font(Theme.rounded(big ? 13 : 11, .black))
            .foregroundStyle(ink == .white ? Theme.ink : Theme.gold)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(ink == .white ? Theme.gold : Theme.ink, in: Capsule())
            .lineLimit(1)
            .fixedSize()
    }

    /// The host's way to the next category, or a word on who has it.
    @ViewBuilder
    private func pageNext(_ page: BlitzRules.Page) -> some View {
        if ctx.isHost {
            let last = page.number + 1 >= page.of
            Button(L(last ? "blitz.page.scores" : "blitz.page.next")) {
                PartyFX.play(.send)
                send(.nextPage(step: view.step))
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("blitz-next-page")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// A long list of names, cut short so it stays one readable line.
    static func short(_ names: [String]) -> String {
        if names.count <= 6 { return PartyNames.list(names) }
        return names.prefix(5).joined(separator: ", ") + " " + L("blitz.more", ["n": String(names.count - 5)])
    }

    // MARK: The scores

    @ViewBuilder
    private var reveal: some View {
        PartyBanner(title: bannerTitle, detail: bannerDetail, color: accent, icon: PartyGame.blitz.icon)
            .partyPop(delay: 0.1, slam: true)
            .accessibilityIdentifier("blitz-best")
        HostLine(text: view.hostLine, delay: 0.5)
        if ctx.seat >= 0 {
            PartyPill(text: myLine, color: view.gain > 0 ? accent : Theme.surface2)
            ForEach(Array(view.cells.enumerated()), id: \.offset) { item in
                PartyRow(
                    title: item.element.text.isEmpty ? L("blitz.blank") : item.element.text,
                    detail: item.element.category,
                    value: markText(item.element.mark),
                    highlight: item.element.mark == .scored
                )
            }
        }
        if crowd {
            hostNext
        }
        PartySection(L("blitz.round.words"))
        ForEach(Array(shownLines.enumerated()), id: \.element.id) { item in
            PartyRow(
                title: item.element.name,
                detail: item.element.words.joined(separator: ", "),
                value: "+" + String(item.element.gain),
                highlight: view.bestCount > 0 && item.element.gain == view.bestCount
            )
            .partyPop(delay: lineDelay(item.offset))
        }
        if !restLines.isEmpty {
            PartyNote(L("blitz.rest", ["names": restText]))
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: accent)
        if !crowd {
            hostNext
        }
    }

    @ViewBuilder
    private var hostNext: some View {
        if ctx.isHost {
            Button(L(view.round >= view.rounds ? "party.seeWinner" : "party.nextRound")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("blitz-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// The rows worth showing in full. A big room shows the top eight and sums up the rest.
    private var shownLines: [BlitzRules.Line] {
        view.lines.count <= 10 ? view.lines : Array(view.lines.prefix(8))
    }

    private var restLines: [BlitzRules.Line] {
        view.lines.count <= 10 ? [] : Array(view.lines.dropFirst(8))
    }

    private var restText: String {
        restLines.map { L("blitz.rest.one", ["name": $0.name, "n": String($0.gain)]) }.joined(separator: ", ")
    }

    /// The rows fill in from the bottom up, so the best of the round lands last.
    private func lineDelay(_ index: Int) -> Double {
        guard PartyFX.slow else { return 0 }
        let count = shownLines.count
        let gap = max(0.15, min(0.45, 3.0 / Double(max(count, 1))))
        return 0.6 + gap * Double(max(count - 1 - index, 0))
    }

    /// Under the drumroll: the runners up, fewest words first.
    private var climb: [String] {
        view.lines
            .filter { !(view.bestCount > 0 && $0.gain == view.bestCount) }
            .sorted { $0.gain < $1.gain }
            .suffix(4)
            .map { L("blitz.climb", ["name": $0.name, "n": String($0.gain)]) }
    }

    private var bannerTitle: String {
        if view.best.isEmpty { return L("blitz.banner.none") }
        if view.best.count <= 3 { return PartyNames.list(view.best) }
        return L("blitz.banner.many", ["n": String(view.best.count)])
    }

    private var bannerDetail: String {
        if view.best.isEmpty { return L("blitz.banner.none.detail") }
        let key = view.bestCount == 1 ? "blitz.banner.one" : "blitz.banner.detail"
        return L(key, ["n": String(view.bestCount)])
    }

    private var myLine: String {
        switch view.gain {
        case 0: return L("blitz.you.none")
        case 1: return L("blitz.you.one")
        default: return L("blitz.you", ["n": String(view.gain)])
        }
    }

    private func markText(_ mark: BlitzRules.Mark) -> String {
        switch mark {
        case .scored: return "+1"
        case .clash: return L("blitz.clash")
        case .struck: return L("blitz.struck")
        case .offLetter: return L("blitz.offLetter")
        case .blank: return ""
        }
    }
}
