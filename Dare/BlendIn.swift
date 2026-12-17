import SwiftUI

// Blend In, the imposter game: everyone gets the same secret word except the Imposter, who
// only knows the topic. Everyone says one word about it, then the group votes. A caught
// Imposter can still steal the round by guessing the word. Groups of seven or more get two
// Imposters, and in Undercover mode the Imposters get a near-miss word and don't know it.

struct BlendTopic: Codable {
    let name: String
    let words: [String]
}

struct BlendFile: Codable {
    let topics: [BlendTopic]
    /// Grown-up topics, mixed in on a wild night.
    var wild: [BlendTopic]? = nil
}

final class BlendRules: PartyRules {
    enum Phase: String, Codable {
        case reveal, clues, vote, guess, result, over
    }

    struct Voter: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        var voted: Bool
        /// Only filled in once the votes are counted.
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
        /// How many Imposters this round, and whether they were handed a near-miss word.
        var imposters: Int
        var undercover: Bool
        // This seat only.
        var seat: Int
        /// The word on this phone. In Undercover mode an Imposter sees a near-miss word here.
        var word: String?
        /// True once this phone knows it is an Imposter.
        var isFaker: Bool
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

    /// Groups this big get two Imposters.
    static let twoImpostersFrom = 7

    let game = PartyGame.blend
    let players: [String]
    let undercover: Bool
    private let topics: [BlendTopic]
    private var recent: [Int] = []
    private(set) var phase = Phase.reveal
    private(set) var round = 0
    private var topic = 0
    private(set) var secret = ""
    private(set) var decoy = ""
    private(set) var fakers: [Int] = []
    private var starter = 0
    private var lap = 1
    private var seen: Set<Int> = []
    private(set) var votes: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var away: Set<Int> = []
    private var options: [String] = []
    /// The Imposter the group voted out, if the vote found one.
    private(set) var caughtSeat: Int?
    private var fakerGuess: String?

    init?(players: [String], topics: [BlendTopic], undercover: Bool = false) {
        let usable = topics.filter { $0.words.count >= 9 }
        guard players.count >= PartyGame.blend.minPlayers, !usable.isEmpty else { return nil }
        self.players = players
        self.topics = usable
        self.undercover = undercover
        self.scores = Array(repeating: 0, count: players.count)
        startRound()
    }

    /// The first Imposter. Most rounds have only one.
    var faker: Int { fakers.first ?? 0 }
    private var caught: Bool { caughtSeat != nil }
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
        let words = topics[topic].words.shuffled()
        secret = words[0]
        decoy = words[1]
        let count = players.count >= BlendRules.twoImpostersFrom ? 2 : 1
        fakers = Array(Array(seats).shuffled().prefix(count)).sorted()
        // An Imposter never has to go first.
        starter = seats.filter { !fakers.contains($0) }.randomElement() ?? 0
        lap = 1
        seen = []
        votes = [:]
        options = []
        caughtSeat = nil
        fakerGuess = nil
        phase = .reveal
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .reveal: return !seen.contains(seat)
        case .vote: return votes[seat] == nil
        case .guess: return seat == caughtSeat && fakerGuess == nil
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
            guard phase == .guess, seat == caughtSeat else { return }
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
            if let seat = caughtSeat, away.contains(seat) {
                fakerGuess = ""
                finishRound()
            }
        default:
            break
        }
    }

    private func countVotes() {
        let leaders = PartyTally.leaders(votes)
        if leaders.count == 1, fakers.contains(leaders[0]) {
            caughtSeat = leaders[0]
        }
        if let seat = caughtSeat, !away.contains(seat) {
            // The caught Imposter's own word is never one of the options in Undercover mode.
            var pool = topics[topic].words.filter { $0 != secret && !(undercover && $0 == decoy) }.shuffled()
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
        for (voter, target) in votes where !fakers.contains(voter) && fakers.contains(target) {
            scores[voter] += 1
        }
        for seat in fakers {
            if seat != caughtSeat {
                scores[seat] += 2
            } else if guessedRight {
                scores[seat] += 1
            }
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
        let imposter = player && fakers.contains(seat)
        // In Undercover mode an Imposter only finds out when caught, or when the round ends.
        let knows = imposter && (!undercover || phase == .guess || open)
        let word: String? = !player ? nil : imposter ? (undercover ? decoy : nil) : secret
        let escaped = fakers.filter { $0 != caughtSeat }.map { players[$0] }
        return View(
            phase: phase,
            round: round,
            topic: topics[topic].name,
            starter: players[starter],
            lap: lap,
            voters: voters,
            scores: PartyScore.ranked(players, scores),
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            imposters: fakers.count,
            undercover: undercover,
            seat: seat,
            word: word,
            isFaker: knows,
            seen: seen.contains(seat),
            myVote: votes[seat],
            options: player && seat == caughtSeat && phase == .guess ? options : [],
            fakerName: open ? fakers.map { players[$0] }.joined(separator: " & ") : nil,
            fakerSeats: open ? fakers : [],
            caughtName: open || phase == .guess ? caughtSeat.map { players[$0] } : nil,
            escapedName: open && !escaped.isEmpty ? escaped.joined(separator: " & ") : nil,
            secret: open ? secret : nil,
            decoy: open && undercover ? decoy : nil,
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
        .partySuspense(view.phase == .result ? "round\(view.round)" : nil, game: .blend)
        .onChange(of: view.round) { _, _ in
            // The card starts face down again next round.
            flipped = false
        }
    }

    // MARK: Phases

    @ViewBuilder
    private var reveal: some View {
        if ctx.seat >= 0 && !view.seen {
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
        } else {
            PartyHeadline(L("blend.reveal.title"), detail: L("blend.reveal.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    @ViewBuilder
    private var clues: some View {
        PartyHeadline(L("blend.clues.title"), detail: L("blend.clues.detail", ["name": view.starter]))
        FlowLayout(spacing: 8) {
            PartyPill(text: L("blend.topic", ["topic": view.topic]), color: PartyGame.blend.accent)
            if view.imposters > 1 {
                PartyPill(text: L("blend.two"), color: Theme.danger)
            }
            if view.undercover {
                PartyPill(text: L("blend.undercover"), color: Theme.surface2)
            }
        }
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
        let faker = view.caughtName ?? ""
        if !view.options.isEmpty {
            PartyHeadline(
                L("blend.guess.title"),
                detail: view.undercover
                    ? L("blend.guess.undercover", ["word": view.word ?? ""])
                    : L("blend.guess.detail", ["topic": view.topic])
            )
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
        let caught = view.caughtName ?? ""
        let stole = view.caught && (view.fakerGuess ?? "").caseInsensitiveCompare(view.secret ?? "") == .orderedSame
        PartyBanner(
            title: !view.caught
                ? L("blend.result.escaped", ["name": view.fakerName ?? ""])
                : stole ? L("blend.result.stole", ["name": caught]) : L("blend.result.caught", ["name": caught]),
            detail: L("blend.result.word", ["word": view.secret ?? ""]),
            color: view.caught && !stole ? Theme.success : Theme.danger,
            icon: PartyGame.blend.icon
        )
        HostLine(text: HostSays(
            !view.caught ? "blend.escaped" : stole ? "blend.stole" : "blend.caught",
            ["name": view.caught ? caught : (view.fakerName ?? ""), "word": view.secret ?? ""],
            salt: (view.secret ?? "") + caught
        ))
        if view.caught, let guess = view.fakerGuess, !guess.isEmpty {
            PartyNote(L("blend.result.guessed", ["name": caught, "word": guess]))
        }
        if view.caught, let escaped = view.escapedName {
            PartyNote(L("blend.result.escapedToo", ["name": escaped]))
        }
        if let decoy = view.decoy {
            PartyNote(L("blend.result.decoy", ["word": decoy]))
        }
        PartySection(L("blend.result.votes"))
        ForEach(view.voters) { voter in
            PartyRow(
                title: voter.name,
                detail: voter.votedFor.map { L("blend.votedFor", ["name": $0]) } ?? L("blend.noVote"),
                value: String(voter.votes ?? 0),
                highlight: view.fakerSeats.contains(voter.seat)
            )
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: PartyGame.blend.accent)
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
                if view.imposters > 1 {
                    Text(L("blend.two.detail"))
                        .font(Theme.rounded(14, .heavy))
                        .opacity(0.7)
                        .multilineTextAlignment(.center)
                }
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
        .frame(maxWidth: .infinity, minHeight: 300)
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
