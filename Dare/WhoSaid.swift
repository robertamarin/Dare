import SwiftUI

// Who Said That: everyone answers the same question about themselves in secret.
// Then the answers come up one at a time and everyone guesses who wrote each one.
// A right guess scores a point. Every wrong guess scores a point for the writer.

final class WhoSaidRules: PartyRules {
    enum Phase: String, Codable {
        case write, guess, reveal, over
    }

    struct Guess: Codable, Equatable, Identifiable {
        let name: String
        let guessed: String
        let right: Bool
        var id: String { name }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var rounds: Int
        var question: String
        var number: Int
        var total: Int
        var answer: String?
        var author: String?
        var guesses: [Guess]
        var scores: [PartyScore]
        var waitingFor: [String]
        // This seat only.
        var seat: Int
        var answered: Bool
        var isMine: Bool
        var choices: [PartyChoice]
        var myGuess: String?
    }

    enum Action: Codable, Equatable {
        case answer(String)
        case guess(Int)
        case next
        case again
        case skipWaiting
    }

    static let rounds = 2
    static let maxAnswer = 80

    let game = PartyGame.whosaid
    let players: [String]
    private let questions: [String]
    private var used: [Int] = []
    private(set) var phase = Phase.write
    private(set) var round = 0
    private var question = ""
    private(set) var answers: [Int: String] = [:]
    private(set) var order: [Int] = []
    private(set) var current = 0
    private(set) var guesses: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var away: Set<Int> = []

    init?(players: [String], questions: [String]) {
        guard players.count >= PartyGame.whosaid.minPlayers, questions.count >= WhoSaidRules.rounds else { return nil }
        self.players = players
        self.questions = questions
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }
    private var author: Int? { order.indices.contains(current) ? order[current] : nil }

    private func startRound() {
        round += 1
        var choices = Array(questions.indices).filter { !used.contains($0) }
        if choices.isEmpty {
            used = []
            choices = Array(questions.indices)
        }
        let pick = choices.randomElement() ?? 0
        used.append(pick)
        question = questions[pick]
        answers = [:]
        order = []
        current = 0
        guesses = [:]
        phase = .write
    }

    /// Who a seat may guess: everyone who answered, except themselves.
    private func choices(for seat: Int) -> [Int] {
        order.filter { $0 != seat }.sorted()
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .write: return answers[seat] == nil
        case .guess: return seat != author && guesses[seat] == nil && !choices(for: seat).isEmpty
        default: return false
        }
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
            answers[seat] = String(text.prefix(WhoSaidRules.maxAnswer))
            moveOnIfReady()
        case let .guess(target):
            guard phase == .guess, isWaiting(for: seat), choices(for: seat).contains(target) else { return }
            guesses[seat] = target
            moveOnIfReady()
        case .skipWaiting:
            guard host else { return }
            if phase == .write {
                startGuessing()
            } else if phase == .guess {
                reveal()
            }
        case .next:
            guard host, phase == .reveal else { return }
            if current + 1 < order.count {
                current += 1
                guesses = [:]
                phase = .guess
                moveOnIfReady()
            } else if round < WhoSaidRules.rounds {
                startRound()
            } else {
                phase = .over
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            round = 0
            startRound()
        }
    }

    private func moveOnIfReady() {
        let here = seats.filter { !away.contains($0) }
        if phase == .write, here.allSatisfy({ answers[$0] != nil }) {
            startGuessing()
        } else if phase == .guess, here.allSatisfy({ !isWaiting(for: $0) }) {
            reveal()
        }
    }

    private func startGuessing() {
        order = answers.keys.shuffled()
        current = 0
        guesses = [:]
        if order.count < 2 {
            // Not enough answers to guess between.
            phase = round < WhoSaidRules.rounds ? .write : .over
            if phase == .write {
                startRound()
            }
            return
        }
        phase = .guess
        moveOnIfReady()
    }

    private func reveal() {
        guard let author = author else { return }
        for (guesser, target) in guesses {
            if target == author {
                scores[guesser] += 1
            } else {
                scores[author] += 1
            }
        }
        phase = .reveal
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .reveal
        let writer = author
        let lines: [Guess] = open ? guesses.keys.sorted().map { guesser in
            Guess(name: players[guesser], guessed: players[guesses[guesser] ?? 0], right: guesses[guesser] == writer)
        } : []
        let showAnswer = phase == .guess || phase == .reveal
        return View(
            phase: phase,
            round: round,
            rounds: WhoSaidRules.rounds,
            question: question,
            number: current + 1,
            total: order.count,
            answer: showAnswer ? writer.flatMap { answers[$0] } : nil,
            author: open ? writer.map { players[$0] } : nil,
            guesses: lines,
            scores: PartyScore.ranked(players, scores),
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            seat: seat,
            answered: answers[seat] != nil,
            isMine: writer == seat && showAnswer,
            choices: phase == .guess ? choices(for: seat).map { PartyChoice(seat: $0, name: players[$0]) } : [],
            myGuess: guesses[seat].map { players[$0] }
        )
    }

    static let botLines = [
        "I once ate a whole cake by myself", "Karaoke, every time", "My cat runs my life",
        "I still sleep with the hallway light on", "I can name every state in order", "Pancakes for dinner",
    ]

    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .write:
            return view.answered ? nil : .answer(botLines.randomElement() ?? "Something")
        case .guess:
            guard !view.isMine, view.myGuess == nil else { return nil }
            return view.choices.randomElement().map { .guess($0.seat) }
        default:
            return nil
        }
    }
}

// MARK: Screen

struct WhoSaidScreen: View {
    let view: WhoSaidRules.View
    let ctx: PartyContext
    @State private var text = ""
    @FocusState private var typing: Bool

    private func send(_ action: WhoSaidRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    var body: some View {
        PartyPage(game: .whosaid, kicker: L("party.roundOf", ["n": String(view.round), "of": String(view.rounds)])) {
            switch view.phase {
            case .write: write
            case .guess: guess
            case .reveal: reveal
            case .over: PartyFinal(scores: view.scores, game: .whosaid, ctx: ctx) { send(.again) }
            }
        }
        .partySuspense(view.phase == .reveal ? "reveal\(view.round)-\(view.number)" : nil, game: .whosaid, title: L("whosaid.suspense"))
        .onChange(of: view.phase) { _, _ in
            text = ""
        }
    }

    private var questionCard: some View {
        Text(view.question)
            .font(Theme.rounded(23, .black))
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .sticker(Theme.paper, radius: 26, depth: 6)
            .padding(.bottom, 6)
            .accessibilityIdentifier("whosaid-question")
    }

    @ViewBuilder
    private var write: some View {
        questionCard
        if ctx.seat >= 0 && !view.answered {
            TextField("", text: $text, prompt: Text(L("whosaid.placeholder")).foregroundColor(Color.white.opacity(0.45)), axis: .vertical)
                .lineLimit(2...4)
                .font(Theme.rounded(20, .heavy))
                .focused($typing)
                .padding(16)
                .sticker(Theme.surface2, radius: 18, depth: 4)
                .padding(.bottom, 4)
                .accessibilityIdentifier("whosaid-field")
                .onChange(of: text) { _, value in
                    if value.count > WhoSaidRules.maxAnswer {
                        text = String(value.prefix(WhoSaidRules.maxAnswer))
                    }
                }
            let ready = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            Button(L("whosaid.send")) {
                typing = false
                send(.answer(text))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.whosaid.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("whosaid-send")
            PartyNote(L("whosaid.trick"))
        } else {
            PartyHeadline(L("whosaid.writing"), detail: L("whosaid.writing.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    private var answerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("whosaid.count", ["n": String(view.number), "of": String(view.total)]))
                .font(Theme.rounded(12, .black))
                .opacity(0.7)
            Text("\u{201C}" + (view.answer ?? "") + "\u{201D}")
                .font(Theme.rounded(26, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("whosaid-answer")
            Text(view.question)
                .font(Theme.rounded(13, .bold))
                .opacity(0.7)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.gold, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var guess: some View {
        answerCard
        if view.isMine {
            PartyHeadline(L("whosaid.yours"), detail: L("whosaid.yours.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        } else if ctx.seat >= 0 && view.myGuess == nil && !view.choices.isEmpty {
            PartyHeadline(L("whosaid.guess.title"), detail: L("whosaid.guess.detail"))
            PartyPicker(choices: view.choices, accent: PartyGame.whosaid.accent, confirmKey: "whosaid.confirm") { seat in
                send(.guess(seat))
            }
        } else {
            PartyHeadline(L("whosaid.guessing"), detail: view.myGuess.map { L("whosaid.mine", ["name": $0]) } ?? "")
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    /// The host's take: the author fooled everyone, nobody, or some of the room.
    private var hostLine: String? {
        let fooled = view.guesses.filter { !$0.right }.count
        guard !view.guesses.isEmpty else { return nil }
        let moment = fooled == view.guesses.count ? "whosaid.fooledAll" : fooled == 0 ? "whosaid.obvious" : "whosaid.some"
        let author = view.author ?? ""
        return HostSays(moment, ["name": author], salt: author + String(view.round) + String(view.number))
    }

    @ViewBuilder
    private var reveal: some View {
        answerCard
        PartyBanner(
            title: L("whosaid.reveal", ["name": view.author ?? ""]),
            detail: L("whosaid.fooled", ["n": String(view.guesses.filter { !$0.right }.count)]),
            color: PartyGame.whosaid.accent,
            icon: PartyGame.whosaid.icon
        )
        HostLine(text: hostLine)
        ForEach(view.guesses) { line in
            PartyRow(
                title: line.name,
                detail: L("whosaid.guessed", ["name": line.guessed]),
                value: line.right ? "+1" : "",
                highlight: line.right
            )
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: PartyGame.whosaid.accent)
        if ctx.isHost {
            Button(L(view.number >= view.total && view.round >= view.rounds ? "party.seeWinner" : "whosaid.next")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.whosaid.accent))
            .accessibilityIdentifier("whosaid-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}
