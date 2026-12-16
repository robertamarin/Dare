import SwiftUI

// Blend In: everyone gets the same secret word except the Faker, who only knows the topic.
// Everyone says one word about it, then the group votes. A caught Faker can still steal
// the round by guessing the word.

struct BlendTopic: Codable {
    let name: String
    let words: [String]
}

struct BlendFile: Codable {
    let topics: [BlendTopic]
}

final class BlendRules: PartyRules {
    enum Phase: String, Codable {
        case reveal, clues, vote, guess, result, over
    }

    struct Voter: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        var voted: Bool
        /// Shown once the votes are in.
        var votes: Int?
        var votedFor: String?
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var round: Int
        var topic: String
        var starter: String
        var lap: Int
        var voters: [Voter]
        var scores: [PartyScore]
        var waitingFor: [String]
        // This seat only.
        var seat: Int
        var word: String?
        var isFaker: Bool
        var seen: Bool
        var myVote: Int?
        var options: [String]
        // Once the round is over.
        var fakerName: String?
        var secret: String?
        var caught: Bool
        var fakerGuess: String?
    }

    enum Action: Codable, Equatable {
        case seen
        case vote(Int)
        case guess(String)
        case anotherLap
        case startVote
        case next
        case end
        case again
        case skipWaiting
    }

    let game = PartyGame.blend
    let players: [String]
    private let topics: [BlendTopic]
    private var recent: [Int] = []
    private(set) var phase = Phase.reveal
    private(set) var round = 0
    private var topic = 0
    private(set) var secret = ""
    private(set) var faker = 0
    private var starter = 0
    private var lap = 1
    private var seen: Set<Int> = []
    private(set) var votes: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var away: Set<Int> = []
    private var options: [String] = []
    private var caught = false
    private var fakerGuess: String?

    init?(players: [String], topics: [BlendTopic]) {
        let usable = topics.filter { $0.words.count >= 8 }
        guard players.count >= PartyGame.blend.minPlayers, !usable.isEmpty else { return nil }
        self.players = players
        self.topics = usable
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    private var seats: Range<Int> { 0..<players.count }
    private var present: [Int] { seats.filter { !away.contains($0) } }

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
        if recent.count > min(6, topics.count - 1) {
            recent.removeFirst()
        }
        secret = topics[topic].words.randomElement() ?? ""
        faker = Int.random(in: seats)
        // The Faker never has to go first.
        starter = seats.filter { $0 != faker }.randomElement() ?? 0
        lap = 1
        seen = []
        votes = [:]
        options = []
        caught = false
        fakerGuess = nil
        phase = .reveal
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .reveal: return !seen.contains(seat)
        case .vote: return votes[seat] == nil
        case .guess: return seat == faker && fakerGuess == nil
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
        case .seen:
            guard phase == .reveal, seats.contains(seat) else { return }
            seen.insert(seat)
            moveOnIfReady()
        case let .vote(target):
            guard phase == .vote, seats.contains(seat), seats.contains(target), target != seat else { return }
            votes[seat] = target
            moveOnIfReady()
        case let .guess(word):
            guard phase == .guess, seat == faker else { return }
            fakerGuess = word
            finishRound()
        case .anotherLap:
            guard host, phase == .clues else { return }
            lap += 1
        case .startVote:
            guard host, phase == .clues else { return }
            phase = .vote
            moveOnIfReady()
        case .skipWaiting:
            guard host else { return }
            switch phase {
            case .reveal: phase = .clues
            case .vote: countVotes()
            case .guess:
                fakerGuess = ""
                finishRound()
            default: break
            }
        case .next:
            guard host, phase == .result else { return }
            startRound()
        case .end:
            guard host, phase == .result else { return }
            phase = .over
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            round = 0
            startRound()
        }
    }

    private func moveOnIfReady() {
        switch phase {
        case .reveal:
            if present.allSatisfy({ seen.contains($0) }) {
                phase = .clues
            }
        case .vote:
            if present.allSatisfy({ votes[$0] != nil }) {
                countVotes()
            }
        case .guess:
            if away.contains(faker) {
                fakerGuess = ""
                finishRound()
            }
        default:
            break
        }
    }

    private func countVotes() {
        caught = PartyTally.leaders(votes) == [faker]
        if caught && !away.contains(faker) {
            var pool = topics[topic].words.filter { $0 != secret }.shuffled()
            pool = Array(pool.prefix(7))
            options = (pool + [secret]).shuffled()
            phase = .guess
        } else {
            finishRound()
        }
    }

    private var guessedRight: Bool {
        guard let guess = fakerGuess else { return false }
        return guess.caseInsensitiveCompare(secret) == .orderedSame
    }

    private func finishRound() {
        for (voter, target) in votes where voter != faker && target == faker {
            scores[voter] += 1
        }
        if !caught {
            scores[faker] += 2
        } else if guessedRight {
            scores[faker] += 1
        }
        phase = .result
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .result || phase == .over
        let voters = seats.map { index -> Voter in
            Voter(
                seat: index,
                name: players[index],
                voted: votes[index] != nil,
                votes: open || phase == .guess ? PartyTally.count(votes, for: index) : nil,
                votedFor: open ? votes[index].map { players[$0] } : nil
            )
        }
        let player = seats.contains(seat)
        return View(
            phase: phase,
            round: round,
            topic: topics[topic].name,
            starter: players[starter],
            lap: lap,
            voters: voters,
            scores: PartyScore.ranked(players, scores),
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            seat: seat,
            word: player && seat != faker ? secret : nil,
            isFaker: player && seat == faker,
            seen: seen.contains(seat),
            myVote: votes[seat],
            options: player && seat == faker && phase == .guess ? options : [],
            fakerName: open || phase == .guess ? players[faker] : nil,
            secret: open ? secret : nil,
            caught: caught,
            fakerGuess: open ? fakerGuess : nil
        )
    }

    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .reveal:
            return view.seen ? nil : .seen
        case .vote:
            guard view.myVote == nil else { return nil }
            return view.voters.map(\.seat).filter { $0 != view.seat }.randomElement().map { .vote($0) }
        case .guess:
            return view.isFaker ? view.options.randomElement().map { .guess($0) } : nil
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

    private func send(_ action: BlendRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    var body: some View {
        PartyPage(game: .blend, kicker: L("party.round", ["n": String(view.round)])) {
            switch view.phase {
            case .reveal: reveal
            case .clues: clues
            case .vote: vote
            case .guess: guess
            case .result: result
            case .over: over
            }
        }
    }

    // MARK: Phases

    @ViewBuilder
    private var reveal: some View {
        if ctx.seat >= 0 && !view.seen {
            secretCard
            Button(L("blend.hide")) {
                send(.seen)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.blend.accent))
            .accessibilityIdentifier("blend-seen")
        } else {
            PartyHeadline(L("blend.reveal.title"), detail: L("blend.reveal.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    @ViewBuilder
    private var clues: some View {
        PartyHeadline(L("blend.clues.title"), detail: L("blend.clues.detail", ["name": view.starter]))
        PartyPill(text: L("blend.topic", ["topic": view.topic]), color: PartyGame.blend.accent)
        if view.lap > 1 {
            PartyPill(text: L("blend.lap", ["n": String(view.lap)]), color: Theme.surface2)
        }
        if ctx.seat >= 0 {
            peekCard
        }
        if ctx.isHost {
            Button(L("blend.vote.start")) {
                send(.startVote)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.blend.accent))
            Button(L("blend.lap.again")) {
                send(.anotherLap)
            }
            .buttonStyle(BigButtonStyle.plain)
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    @ViewBuilder
    private var vote: some View {
        if ctx.seat >= 0 && view.myVote == nil {
            PartyHeadline(L("blend.vote.title"), detail: L(view.isFaker ? "blend.vote.faker" : "blend.vote.detail"))
            PartyPicker(
                choices: view.voters.filter { $0.seat != view.seat }.map { PartyChoice(seat: $0.seat, name: $0.name) },
                accent: PartyGame.blend.accent
            ) { seat in
                send(.vote(seat))
            }
        } else {
            PartyHeadline(L("blend.vote.waiting"), detail: L("blend.vote.secret"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    @ViewBuilder
    private var guess: some View {
        let faker = view.fakerName ?? ""
        if view.isFaker {
            PartyHeadline(L("blend.guess.title"), detail: L("blend.guess.detail", ["topic": view.topic]))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
                ForEach(view.options, id: \.self) { word in
                    Button(word) {
                        send(.guess(word))
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                    .accessibilityIdentifier("blend-option")
                }
            }
        } else {
            PartyHeadline(L("blend.caught", ["name": faker]), detail: L("blend.guess.wait", ["name": faker]))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    @ViewBuilder
    private var result: some View {
        let faker = view.fakerName ?? ""
        let stole = view.caught && (view.fakerGuess ?? "").caseInsensitiveCompare(view.secret ?? "") == .orderedSame
        PartyBanner(
            title: !view.caught ? L("blend.result.escaped", ["name": faker]) : stole ? L("blend.result.stole", ["name": faker]) : L("blend.result.caught", ["name": faker]),
            detail: L("blend.result.word", ["word": view.secret ?? ""]),
            color: view.caught && !stole ? Theme.success : Theme.danger,
            icon: PartyGame.blend.icon
        )
        if view.caught, let guess = view.fakerGuess, !guess.isEmpty {
            PartyNote(L("blend.result.guessed", ["name": faker, "word": guess]))
        }
        PartySection(L("blend.result.votes"))
        ForEach(view.voters) { voter in
            PartyRow(
                title: voter.name,
                detail: voter.votedFor.map { L("blend.votedFor", ["name": $0]) } ?? L("blend.noVote"),
                value: String(voter.votes ?? 0),
                highlight: voter.name == faker
            )
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores)
        if ctx.isHost {
            Button(L("party.nextRound")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.blend.accent))
            .accessibilityIdentifier("blend-next")
            Button(L("party.finish")) {
                send(.end)
            }
            .buttonStyle(BigButtonStyle.plain)
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    @ViewBuilder
    private var over: some View {
        PartyFinal(scores: view.scores, game: .blend, ctx: ctx) {
            send(.again)
        }
    }

    // MARK: Pieces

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
            } else {
                Text(L("blend.you.word"))
                    .font(Theme.rounded(15, .heavy))
                    .opacity(0.7)
                Text(view.word ?? "")
                    .font(Theme.rounded(40, .black))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
                    .accessibilityIdentifier("blend-word")
                Text(L("blend.topic", ["topic": view.topic]))
                    .font(Theme.rounded(16, .bold))
                    .opacity(0.7)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(24)
        .frame(maxWidth: .infinity)
        .sticker(Theme.paper, radius: 28, depth: 6)
        .padding(.bottom, 6)
    }

    /// The secret stays covered until it is held down, so nobody reads it over a shoulder.
    private var peekCard: some View {
        HStack(spacing: 12) {
            Image(systemName: peek ? "eye.fill" : "eye.slash.fill")
                .font(.system(size: 18, weight: .heavy))
            Text(peek ? (view.isFaker ? L("blend.you.faker") : (view.word ?? "")) : L("blend.peek"))
                .font(Theme.rounded(18, .heavy))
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
}
