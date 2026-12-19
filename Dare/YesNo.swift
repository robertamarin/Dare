import SwiftUI

// Yes or No: twenty questions for two on one phone. One player takes the phone and is given a
// secret. The other asks questions out loud, and the answer is only ever yes, no or sort of.
// Twenty questions, then one last guess. Then they swap, and whoever needed fewer questions wins.

// MARK: The rules

/// What a secret can be about. Each kind draws from one of the word decks the app already has,
/// apart from the last: the keeper thinks of something and the phone never knows what.
enum YesNoKind: String, CaseIterable, Identifiable {
    case animals, food, places, jobs, random, own

    var id: String { rawValue }

    /// The deck the words come from. Nil when the keeper makes the secret up.
    var deck: String? {
        switch self {
        case .animals: return "peek-zoo"
        case .food: return "peek-food"
        case .places: return "peek-world"
        case .jobs: return "peek-jobs"
        case .random: return "peek-mix"
        case .own: return nil
        }
    }

    var title: String { L("yesno.kind.\(rawValue)") }
    /// The one thing the asker is told for free, like "It is an animal".
    var hint: String { L("yesno.hint.\(rawValue)") }

    /// Used when a deck is missing, so the game can always be played.
    var spares: [String] {
        switch self {
        case .animals: return ["Elephant", "Penguin", "Shark", "Owl", "Kangaroo", "Hedgehog"]
        case .food: return ["Pizza", "Pancakes", "Popcorn", "Sushi", "Ice cream", "Burrito"]
        case .places: return ["The beach", "The moon", "A library", "An airport", "A castle", "The desert"]
        case .jobs: return ["Firefighter", "Dentist", "Pilot", "Chef", "Lifeguard", "Magician"]
        case .random: return ["Umbrella", "Toothbrush", "Skateboard", "Candle", "Mirror", "Ladder"]
        case .own: return []
        }
    }
}

/// One player's turn at guessing.
struct YesNoRound: Equatable {
    static let questions = 20

    enum Answer: String, CaseIterable {
        case yes, no, sortOf
    }

    let secret: String
    private(set) var answers: [Answer] = []
    /// True once they guessed it, false once they missed or gave up, nil while it is going.
    private(set) var solved: Bool?

    init(secret: String) {
        self.secret = secret
    }

    var left: Int { YesNoRound.questions - answers.count }
    var isOver: Bool { solved != nil }
    /// Out of questions: one guess left, right or wrong.
    var lastGuess: Bool { solved == nil && left <= 0 }

    func count(_ answer: Answer) -> Int {
        answers.filter { $0 == answer }.count
    }

    /// The question they got it on. The guess that lands counts as a question, and the guess
    /// after all twenty counts as one more. Nil when they never got it.
    var solvedOn: Int? {
        solved == true ? answers.count + 1 : nil
    }

    mutating func answer(_ answer: Answer) {
        guard solved == nil, left > 0 else { return }
        answers.append(answer)
    }

    /// Takes back the last answer, for a slip of the thumb.
    mutating func undo() {
        guard solved == nil, !answers.isEmpty else { return }
        answers.removeLast()
    }

    mutating func gotIt() {
        guard solved == nil else { return }
        solved = true
    }

    /// The last guess was wrong, or the asker gave up.
    mutating func missed() {
        guard solved == nil else { return }
        solved = false
    }
}

// MARK: The game on screen

@Observable
final class YesNoGame {
    enum Phase: Equatable {
        /// The phone goes to the keeper, who picks what the secret is about.
        case handoff
        /// The keeper reads the secret.
        case secret
        case asking
        /// The secret is out: how it went.
        case result
        case over
    }

    /// How one player's turn at guessing ended.
    struct Outcome: Equatable {
        let secret: String
        /// The question they got it on, or nil when they never did.
        let solvedOn: Int?
    }

    let names: [String]
    private(set) var phase = Phase.handoff
    /// Who holds the phone and the secret this round. The other one asks.
    private(set) var keeper = 0
    private(set) var kind: YesNoKind?
    private(set) var round = YesNoRound(secret: "")
    /// How each player did as the asker. Nil until they have had their turn.
    private(set) var outcomes: [Outcome?] = [nil, nil]

    @ObservationIgnored private var used: Set<String> = []
    @ObservationIgnored private var firstKeeper = 0
    private let words: (YesNoKind) -> [String]

    init(names: [String], words: ((YesNoKind) -> [String])? = nil) {
        self.names = names
        self.words = words ?? { kind in
            guard let deck = kind.deck else { return [] }
            let list = ContentStore.shared.deck(deck)?.cards.map { $0.text } ?? []
            return list.isEmpty ? kind.spares : list
        }
    }

    var asker: Int { 1 - keeper }

    /// A word of this kind that has not come up yet tonight. Empty when the keeper makes it up.
    private func draw(_ kind: YesNoKind) -> String {
        guard kind != .own else { return "" }
        var list = words(kind)
        if list.isEmpty { list = kind.spares }
        let fresh = list.filter { !used.contains($0) }
        let pick = (fresh.isEmpty ? list : fresh).randomElement() ?? kind.title
        used.insert(pick)
        return pick
    }

    /// The keeper picks what the secret is about and is shown one.
    func choose(_ kind: YesNoKind) {
        guard phase == .handoff else { return }
        self.kind = kind
        round = YesNoRound(secret: draw(kind))
        phase = .secret
    }

    /// The keeper wants a different secret of the same kind.
    func another() {
        guard phase == .secret, let kind = kind, kind != .own else { return }
        round = YesNoRound(secret: draw(kind))
    }

    /// The keeper has it. The screen is safe to show, and the questions start.
    func hide() {
        guard phase == .secret else { return }
        phase = .asking
    }

    func answer(_ answer: YesNoRound.Answer) {
        guard phase == .asking else { return }
        round.answer(answer)
    }

    func undo() {
        guard phase == .asking else { return }
        round.undo()
    }

    func gotIt() {
        guard phase == .asking else { return }
        round.gotIt()
        finishRound()
    }

    /// The last guess was wrong, or the asker gave up.
    func missed() {
        guard phase == .asking else { return }
        round.missed()
        finishRound()
    }

    private func finishRound() {
        guard round.isOver else { return }
        outcomes[asker] = Outcome(secret: round.secret, solvedOn: round.solvedOn)
        phase = .result
    }

    /// True when both players have had their turn at guessing.
    var bothPlayed: Bool {
        outcomes.allSatisfy { $0 != nil }
    }

    /// On from a result: the other player's turn to guess, or the end.
    func next() {
        guard phase == .result else { return }
        if bothPlayed {
            phase = .over
        } else {
            keeper = 1 - keeper
            kind = nil
            phase = .handoff
        }
    }

    /// Whoever needed fewer questions. Nil until both have played, and nil when it is level.
    var winner: Int? {
        guard let first = outcomes[0], let second = outcomes[1] else { return nil }
        switch (first.solvedOn, second.solvedOn) {
        case let (a?, b?): return a == b ? nil : (a < b ? 0 : 1)
        case (_?, nil): return 0
        case (nil, _?): return 1
        case (nil, nil): return nil
        }
    }

    var loser: Int? { winner.map { 1 - $0 } }

    func rematch() {
        outcomes = [nil, nil]
        firstKeeper = 1 - firstKeeper
        keeper = firstKeeper
        kind = nil
        phase = .handoff
    }

    /// Leaving the game. Nothing here runs on a timer, so there is nothing to stop.
    func stop() {}

    var nightResult: NightResult? {
        guard let winner = winner, let loser = loser else { return nil }
        return NightResult(game: "yesno", players: names, winners: [names[winner]], losers: [names[loser]])
    }

    /// "7 questions", or what to call the guess after all twenty.
    static func tally(_ solvedOn: Int) -> String {
        if solvedOn > YesNoRound.questions { return L("yesno.count.all") }
        return L(solvedOn == 1 ? "yesno.count.one" : "yesno.count", ["n": String(solvedOn)])
    }
}

// MARK: Screen

struct YesNoView: View {
    @Environment(AppModel.self) private var model
    let game: YesNoGame
    @State private var asking = false
    @State private var givingUp = false
    /// The keeper is holding the peek button.
    @State private var peeking = false

    private var accent: Color { HomeGame.yesno.accent }
    private var keeper: String { game.names[game.keeper] }
    private var asker: String { game.names[game.asker] }

    var body: some View {
        Group {
            if game.phase == .over {
                over
            } else {
                VStack(spacing: 14) {
                    topBar
                    switch game.phase {
                    case .handoff: handoff
                    case .secret: secret
                    case .asking: questions
                    case .result: result
                    case .over: EmptyView()
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: 620)
        .animation(.easeInOut(duration: 0.2), value: game.phase)
        .onAppear {
            Feedback.keepAwake(true)
        }
        .onDisappear {
            Feedback.keepAwake(false)
        }
        .onChange(of: game.phase) { _, _ in
            peeking = false
        }
        .confirmationDialog(L("duo.quit.title"), isPresented: $asking, titleVisibility: .visible) {
            Button(L("faceoff.quit.yes"), role: .destructive) {
                model.endDuo()
            }
            Button(L("faceoff.quit.no"), role: .cancel) {}
        }
        .confirmationDialog(L("yesno.giveup.title"), isPresented: $givingUp, titleVisibility: .visible) {
            Button(L("yesno.giveup.yes"), role: .destructive) {
                game.missed()
            }
            Button(L("yesno.giveup.no"), role: .cancel) {}
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                asking = true
            } label: {
                Glyph("close", size: 18)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Theme.surface2, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("duo.quit.title"))
            .accessibilityIdentifier("yesno-quit")
            StickerIcon(name: HomeGame.yesno.icon, size: 44)
            Text(HomeGame.yesno.title)
                .font(Theme.rounded(22, .black))
                .hardShadow(2)
            Spacer(minLength: 0)
        }
    }

    private func headline(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(Theme.rounded(28, .black))
                .multilineTextAlignment(.center)
                .hardShadow(2)
                .fixedSize(horizontal: false, vertical: true)
            if !detail.isEmpty {
                Text(detail)
                    .font(Theme.rounded(15, .bold))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    // MARK: The phone goes to the keeper

    @ViewBuilder
    private var handoff: some View {
        headline(
            L("yesno.handoff.title", ["name": keeper]),
            L("yesno.handoff.detail", ["name": keeper, "asker": asker])
        )
        VStack(spacing: 10) {
            ForEach(YesNoKind.allCases) { kind in
                Button(kind.title) {
                    model.tap()
                    game.choose(kind)
                }
                .buttonStyle(BigButtonStyle.plain)
                .accessibilityIdentifier("yesno-kind-\(kind.rawValue)")
            }
        }
        .padding(.top, 6)
    }

    // MARK: The keeper reads the secret

    private func secretCard(_ kicker: String, _ word: String) -> some View {
        VStack(spacing: 8) {
            Text(kicker.uppercased())
                .font(Theme.rounded(13, .black))
                .foregroundStyle(Theme.ink.opacity(0.55))
            Text(word)
                .font(Theme.rounded(38, .black))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 18)
        .padding(.vertical, 26)
        .sticker(Theme.paper, radius: 24, depth: 6)
    }

    @ViewBuilder
    private var secret: some View {
        headline(
            L(game.kind == .own ? "yesno.own.title" : "yesno.secret.title", ["name": keeper]),
            L("yesno.secret.detail", ["asker": asker])
        )
        if game.kind == .own {
            secretCard(L("yesno.kind.own"), L("yesno.own.think"))
                .accessibilityIdentifier("yesno-secret")
            Button(L("yesno.own.ready")) {
                model.tap()
                game.hide()
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("yesno-hide")
        } else {
            secretCard(game.kind?.title ?? "", game.round.secret)
                .accessibilityIdentifier("yesno-secret")
            Button(L("yesno.secret.hide")) {
                model.tap()
                game.hide()
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("yesno-hide")
            Button(L("yesno.secret.another")) {
                model.tap()
                game.another()
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("yesno-another")
        }
    }

    // MARK: The questions

    @ViewBuilder
    private var questions: some View {
        headline(L("yesno.ask.title", ["name": keeper, "asker": asker]), game.kind?.hint ?? "")
        counter
        if game.round.lastGuess {
            HStack(spacing: 10) {
                Button(L("yesno.last.got")) {
                    model.tap()
                    game.gotIt()
                }
                .buttonStyle(BigButtonStyle.color(Theme.success))
                .accessibilityIdentifier("yesno-got")
                Button(L("yesno.last.missed")) {
                    model.tap()
                    game.missed()
                }
                .buttonStyle(BigButtonStyle.danger)
                .accessibilityIdentifier("yesno-missed")
            }
        } else {
            HStack(spacing: 10) {
                answerButton(.yes, Theme.success)
                answerButton(.no, Theme.danger)
                answerButton(.sortOf, Color(hex: "#F59E0B"))
            }
            Button(L("yesno.got", ["asker": asker])) {
                model.tap()
                game.gotIt()
            }
            .buttonStyle(BigButtonStyle.white)
            .accessibilityIdentifier("yesno-got")
        }
        Text(L("yesno.tally", [
            "yes": String(game.round.count(.yes)),
            "no": String(game.round.count(.no)),
            "sortof": String(game.round.count(.sortOf))
        ]))
        .font(Theme.rounded(14, .bold))
        .foregroundStyle(Theme.muted)
        .monospacedDigit()
        HStack(spacing: 10) {
            if !game.round.secret.isEmpty {
                peekButton
            }
            if !game.round.answers.isEmpty {
                Button(L("yesno.undo")) {
                    model.tap()
                    game.undo()
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("yesno-undo")
            }
        }
        if !game.round.lastGuess {
            Button(L("yesno.giveup", ["asker": asker])) {
                givingUp = true
            }
            .font(Theme.rounded(14, .heavy))
            .foregroundStyle(Theme.muted)
            .buttonStyle(.plain)
            .padding(.top, 2)
            .accessibilityIdentifier("yesno-giveup")
        }
    }

    private var counter: some View {
        VStack(spacing: 0) {
            if game.round.lastGuess {
                Text(L("yesno.last"))
                    .font(Theme.rounded(44, .black))
                    .foregroundStyle(Theme.gold)
                    .hardShadow(4)
                Text(L("yesno.last.detail", ["asker": asker]))
                    .font(Theme.rounded(15, .heavy))
                    .multilineTextAlignment(.center)
            } else {
                Text(String(game.round.left))
                    .font(Theme.rounded(92, .black))
                    .monospacedDigit()
                    .hardShadow(5)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("yesno-left")
                Text(L(game.round.left == 1 ? "yesno.left.one" : "yesno.left"))
                    .font(Theme.rounded(16, .heavy))
                    .foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .sticker(Theme.surface, radius: 24, depth: 5)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: game.round.left)
    }

    private func answerButton(_ answer: YesNoRound.Answer, _ color: Color) -> some View {
        Button(L("yesno.answer.\(answer.rawValue)")) {
            model.tap()
            game.answer(answer)
        }
        .buttonStyle(BigButtonStyle.color(color))
        .accessibilityIdentifier("yesno-\(answer.rawValue)")
    }

    /// The keeper forgot the word: it shows only while a finger is held down.
    private var peekButton: some View {
        Text(peeking ? game.round.secret : L("yesno.peek"))
            .font(Theme.rounded(17, .heavy))
            .foregroundStyle(peeking ? Theme.ink : .white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .padding(.horizontal, 12)
            .sticker(peeking ? Theme.paper : Theme.surface2, radius: 16, depth: peeking ? 1 : 3, line: 2.5)
            .onLongPressGesture(minimumDuration: 30, maximumDistance: 60, perform: {}, onPressingChanged: { down in
                peeking = down
            })
            .accessibilityIdentifier("yesno-peek")
    }

    // MARK: The secret is out

    @ViewBuilder
    private var result: some View {
        let outcome = game.outcomes[game.asker]
        headline(resultTitle(outcome), "")
        secretCard(L("yesno.result.kicker"), shown(outcome?.secret ?? game.round.secret))
            .accessibilityIdentifier("yesno-result")
        Button(game.bothPlayed ? L("yesno.next.over") : L("yesno.next.swap", ["name": asker])) {
            model.tap()
            game.next()
        }
        .buttonStyle(BigButtonStyle.color(accent))
        .accessibilityIdentifier("yesno-next")
    }

    /// A made up secret was never typed in, so the card says whose idea it was.
    private func shown(_ secret: String) -> String {
        secret.isEmpty ? L("yesno.own.result", ["name": keeper]) : secret
    }

    private func resultTitle(_ outcome: YesNoGame.Outcome?) -> String {
        if let on = outcome?.solvedOn {
            return L("yesno.result.solved", ["asker": asker, "a": YesNoGame.tally(on)])
        }
        return L("yesno.result.missed", ["asker": asker])
    }

    // MARK: The end

    @ViewBuilder
    private var over: some View {
        if let winner = game.winner, let loser = game.loser, let best = game.outcomes[winner]?.solvedOn {
            let other = game.outcomes[loser]?.solvedOn
            DuoOver(
                game: .yesno,
                title: L("yesno.over.title", ["name": game.names[winner]]),
                detail: other.map {
                    L("yesno.over.detail", ["name": game.names[winner], "a": YesNoGame.tally(best), "loser": game.names[loser], "b": YesNoGame.tally($0)])
                } ?? L("yesno.over.detail.missed", ["name": game.names[winner], "a": YesNoGame.tally(best), "loser": game.names[loser]]),
                loser: game.names[loser],
                night: game.nightResult,
                again: { game.rematch() }
            )
        } else {
            DuoOver(
                game: .yesno,
                title: L("yesno.over.draw"),
                detail: L("yesno.over.draw.detail"),
                loser: nil,
                night: nil,
                again: { game.rematch() }
            )
        }
    }
}
