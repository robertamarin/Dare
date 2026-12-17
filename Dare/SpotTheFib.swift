import SwiftUI

// Spot the Fib: everyone secretly writes three things about themselves, two true and one
// made up. Then each person's three come up in turn, and the room votes on which one is
// the fib. Finding it scores a point. Every fooled voter scores a point for the writer,
// and fooling the whole room earns a Poker Face bonus.
// On one passed phone, everyone picks the lie in every set in a single turn instead.

final class FibRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case write, vote, voteAll, reveal, over
    }

    /// One writer's three, on a passed phone where everyone votes on them all at once.
    struct Shown: Codable, Equatable, Identifiable {
        /// Where this writer sits in the reveal order.
        let id: Int
        let writer: String
        let statements: [String]
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var number: Int
        var total: Int
        var writer: String
        var statements: [String]
        var waitingFor: [String]
        /// The host may move on without the stragglers.
        var canSkip: Bool
        /// Where the game is. Votes and skips sent for an earlier step are ignored.
        var step: Int
        // This seat only.
        var seat: Int
        var wrote: Bool
        var isMine: Bool
        var myVote: Int?
        var ideas: [String]
        /// One phone: everyone else's three, to vote on in one go.
        var sets: [Shown]
        var lockedIn: Bool
        // The reveal.
        var lie: Int?
        var counts: [Int]
        var finders: [String]
        var pokerFace: Bool
        /// How many voters the writer fooled, and what the writer scored for it.
        var fooled: Int
        var writerPoints: Int
        var scores: [PartyScore]
    }

    enum Action: Codable, Equatable {
        case write([String], lie: Int)
        case vote(Int, step: Int)
        /// One phone: a pick for every writer, in reveal order. The voter's own three are ignored.
        case voteAll([Int], step: Int)
        case next
        case again
        case skipWaiting(step: Int)
    }

    static let maxStatement = 90
    static let pokerFaceBonus = 2

    let game = PartyGame.fib
    let players: [String]
    /// One phone passed around: everyone votes on every set in one turn.
    let onePhone: Bool
    private let ideas: [String]
    private(set) var phase = Phase.write
    private var statements: [Int: [String]] = [:]
    private var lies: [Int: Int] = [:]
    /// The order each writer's three are shown in.
    private var shuffles: [Int: [Int]] = [:]
    private(set) var order: [Int] = []
    private(set) var current = 0
    private(set) var votes: [Int: Int] = [:]
    private(set) var scores: [Int]
    private var seatIdeas: [Int: [String]] = [:]
    private var away: Set<Int> = []
    /// One phone: each voter's picks, one per writer in reveal order.
    private var allVotes: [Int: [Int]] = [:]

    init?(players: [String], ideas: [String], onePhone: Bool = false) {
        guard players.count >= PartyGame.fib.minPlayers, ideas.count >= 3 else { return nil }
        self.players = players
        self.ideas = ideas
        self.onePhone = onePhone
        self.scores = Array(repeating: 0, count: players.count)
        start()
    }

    private var seats: Range<Int> { 0..<players.count }
    private var writer: Int? { order.indices.contains(current) ? order[current] : nil }

    /// Where the game is: the writer on screen and the phase.
    var step: Int {
        current * 10 + (Phase.allCases.firstIndex(of: phase) ?? 0)
    }

    /// The host may skip the stragglers: while writing only once two people have written.
    var canSkip: Bool {
        switch phase {
        case .write: return statements.count >= 2
        case .vote, .voteAll: return true
        default: return false
        }
    }

    private func start() {
        phase = .write
        statements = [:]
        lies = [:]
        shuffles = [:]
        order = []
        current = 0
        votes = [:]
        allVotes = [:]
        seatIdeas = [:]
        for seat in seats {
            seatIdeas[seat] = Array(ideas.shuffled().prefix(3))
        }
    }

    /// Where the fib sits in the order the current writer's three are shown.
    var lieShown: Int? {
        guard let writer = writer, let lie = lies[writer], let shuffle = shuffles[writer] else { return nil }
        return shuffle.firstIndex(of: lie)
    }

    private func canVote(_ seat: Int) -> Bool {
        seats.contains(seat) && seat != writer
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        switch phase {
        case .write: return statements[seat] == nil
        case .vote: return canVote(seat) && votes[seat] == nil
        case .voteAll: return allVotes[seat] == nil && order.contains { $0 != seat }
        default: return false
        }
    }

    /// What a passed phone is for right now, said on the curtain.
    func stepTitle(for seat: Int) -> String {
        switch phase {
        case .write: return L("fib.step.write")
        case .vote, .voteAll: return L("fib.step.vote")
        default: return ""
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

    static func clean(_ raw: String) -> String {
        let text = raw.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(text.prefix(maxStatement))
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case let .write(raw, lie):
            let lines = raw.map(FibRules.clean)
            guard phase == .write, seats.contains(seat), statements[seat] == nil,
                  lines.count == 3, lines.allSatisfy({ !$0.isEmpty }), (0..<3).contains(lie) else { return }
            statements[seat] = lines
            lies[seat] = lie
            shuffles[seat] = [0, 1, 2].shuffled()
            moveOnIfReady()
        case let .vote(index, at):
            guard phase == .vote, at == step, canVote(seat), votes[seat] == nil, (0..<3).contains(index) else { return }
            votes[seat] = index
            moveOnIfReady()
        case let .voteAll(picks, at):
            guard phase == .voteAll, at == step, isWaiting(for: seat), picks.count == order.count else { return }
            for (index, pick) in picks.enumerated() where order[index] != seat {
                guard (0..<3).contains(pick) else { return }
            }
            allVotes[seat] = picks
            moveOnIfReady()
        case .next:
            guard host, phase == .reveal else { return }
            if current + 1 < order.count {
                current += 1
                if onePhone {
                    // Everyone already voted: the table walks through the reveals.
                    loadVotes()
                    reveal()
                } else {
                    votes = [:]
                    phase = .vote
                    moveOnIfReady()
                }
            } else {
                phase = .over
            }
        case .again:
            guard host, phase == .over else { return }
            scores = Array(repeating: 0, count: players.count)
            start()
        case let .skipWaiting(at):
            guard host, at == step, canSkip else { return }
            switch phase {
            case .write: startVoting()
            case .vote: reveal()
            case .voteAll: startReveals()
            default: break
            }
        }
    }

    private func moveOnIfReady() {
        let here = seats.filter { !away.contains($0) }
        if phase == .write, here.allSatisfy({ statements[$0] != nil }) {
            startVoting()
        } else if phase == .vote, here.allSatisfy({ !isWaiting(for: $0) }) {
            reveal()
        } else if phase == .voteAll, here.allSatisfy({ !isWaiting(for: $0) }) {
            startReveals()
        }
    }

    private func startVoting() {
        order = statements.keys.shuffled()
        current = 0
        votes = [:]
        allVotes = [:]
        guard order.count >= 2 else {
            // Not enough people wrote three things to play.
            phase = .over
            return
        }
        phase = onePhone ? .voteAll : .vote
        moveOnIfReady()
    }

    /// One phone: everyone is in, so start revealing from the first writer.
    private func startReveals() {
        current = 0
        loadVotes()
        reveal()
    }

    /// One phone: the votes for the writer on screen, out of everyone's picks.
    private func loadVotes() {
        votes = [:]
        guard let writer = writer else { return }
        for (voter, picks) in allVotes where voter != writer && picks.indices.contains(current) {
            votes[voter] = picks[current]
        }
    }

    private func reveal() {
        guard let writer = writer, let lie = lieShown else { return }
        var fooled = 0
        for (voter, pick) in votes {
            if pick == lie {
                scores[voter] += 1
            } else {
                fooled += 1
            }
        }
        scores[writer] += fooled
        if votes.count >= 2 && fooled == votes.count {
            scores[writer] += FibRules.pokerFaceBonus
        }
        phase = .reveal
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let open = phase == .reveal
        let shownLines: [String]
        if let writer = writer, phase == .vote || phase == .reveal,
           let lines = statements[writer], let shuffle = shuffles[writer] {
            shownLines = shuffle.map { lines[$0] }
        } else {
            shownLines = []
        }
        var sets: [Shown] = []
        if phase == .voteAll && seats.contains(seat) {
            for index in order.indices where order[index] != seat {
                let who = order[index]
                guard let lines = statements[who], let shuffle = shuffles[who] else { continue }
                sets.append(Shown(id: index, writer: players[who], statements: shuffle.map { lines[$0] }))
            }
        }
        let lie = open ? lieShown : nil
        let counts = open ? (0..<3).map { index in votes.values.filter { $0 == index }.count } : []
        let finders = open ? votes.filter { $0.value == lie }.keys.sorted().map { players[$0] } : []
        let pokerFace = open && votes.count >= 2 && finders.isEmpty
        let fooled = open ? votes.count - finders.count : 0
        return View(
            phase: phase,
            number: current + 1,
            total: order.count,
            writer: writer.map { players[$0] } ?? "",
            statements: shownLines,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            canSkip: canSkip,
            step: step,
            seat: seat,
            wrote: statements[seat] != nil,
            isMine: writer == seat && seats.contains(seat) && phase != .voteAll,
            myVote: votes[seat],
            ideas: seatIdeas[seat] ?? [],
            sets: sets,
            lockedIn: allVotes[seat] != nil,
            lie: lie,
            counts: counts,
            finders: finders,
            pokerFace: pokerFace,
            fooled: fooled,
            writerPoints: fooled + (pokerFace ? FibRules.pokerFaceBonus : 0),
            scores: PartyScore.ranked(players, scores)
        )
    }

    static let botFacts = [
        "I have been on TV once", "I can't whistle", "I have broken my arm twice", "I met a famous chef",
        "I've never seen the ocean", "I can solve a puzzle cube", "I was a spelling bee champion",
        "I'm scared of butterflies", "I once got lost at an airport for six hours", "I have a twin",
    ]

    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .write:
            guard !view.wrote, view.seat >= 0 else { return nil }
            return .write(Array(botFacts.shuffled().prefix(3)), lie: Int.random(in: 0..<3))
        case .vote:
            guard !view.isMine, view.myVote == nil, view.seat >= 0 else { return nil }
            return .vote(Int.random(in: 0..<3), step: view.step)
        case .voteAll:
            guard !view.lockedIn, !view.sets.isEmpty, view.seat >= 0 else { return nil }
            var picks = Array(repeating: -1, count: view.total)
            for shown in view.sets where picks.indices.contains(shown.id) {
                picks[shown.id] = Int.random(in: 0..<3)
            }
            return .voteAll(picks, step: view.step)
        default:
            return nil
        }
    }
}

// MARK: Screen

struct FibScreen: View {
    let view: FibRules.View
    let ctx: PartyContext
    @State private var lines = ["", "", ""]
    @State private var lie: Int?
    @State private var picked: Int?
    /// One phone: the pick for each writer, by their place in the reveal order.
    @State private var picks: [Int: Int] = [:]
    /// Which of the three boxes has the keyboard. Return moves on to the next one.
    @FocusState private var focus: Int?

    private func send(_ action: FibRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The host's "Don't wait" for this step. The rules ignore it until there is enough to go on.
    private var skip: () -> Void {
        let step = view.step
        return { send(.skipWaiting(step: step)) }
    }

    private var kicker: String {
        switch view.phase {
        case .write: return L("fib.kicker.write")
        case .voteAll: return L("fib.kicker.all")
        case .vote, .reveal: return L("fib.kicker.vote", ["n": String(view.number), "of": String(view.total)])
        case .over: return L("party.final")
        }
    }

    var body: some View {
        PartyPage(game: .fib, kicker: kicker) {
            switch view.phase {
            case .write: write
            case .vote: vote
            case .voteAll: voteAll
            case .reveal: reveal
            case .over:
                PartyFinal(scores: view.scores, game: .fib, ctx: ctx) {
                    ctx.playAgain(PartyCoder.encode(FibRules.Action.again))
                }
            }
        }
        .partySuspense(view.phase == .reveal ? "reveal\(view.number)" : nil, game: .fib, title: L("fib.suspense"))
        .onChange(of: view.number) { _, _ in
            picked = nil
        }
        .onChange(of: view.phase) { _, now in
            picks = [:]
            if now == .write {
                lines = ["", "", ""]
                lie = nil
            }
        }
    }

    // MARK: Writing

    @ViewBuilder
    private var write: some View {
        if ctx.seat >= 0 && !view.wrote {
            PartyHeadline(L("fib.write.title"), detail: L("fib.write.detail"))
            if !view.ideas.isEmpty {
                PartySection(L("fib.ideas"))
                FlowLayout(spacing: 6) {
                    ForEach(view.ideas, id: \.self) { idea in
                        Text(idea)
                            .font(Theme.rounded(12.5, .heavy))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .stickerCapsule(Theme.paper, depth: 2, line: 2)
                    }
                }
            }
            ForEach(0..<3, id: \.self) { index in
                statementField(index)
            }
            let ready = lines.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } && lie != nil
            Button(lie == nil ? L("fib.pickLie") : L("fib.send")) {
                focus = nil
                PartyFX.sound("pop")
                send(.write(lines, lie: lie ?? 0))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.fib.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("fib-send")
        } else {
            PartyHeadline(L("fib.writing"), detail: L("fib.writing.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    private func statementField(_ index: Int) -> some View {
        let isLie = lie == index
        return VStack(alignment: .leading, spacing: 6) {
            TextField("", text: $lines[index], prompt: Text(L("fib.placeholder", ["n": String(index + 1)])).foregroundColor(Color.white.opacity(0.45)), axis: .vertical)
                .lineLimit(1...2)
                .font(Theme.rounded(20, .heavy))
                .focused($focus, equals: index)
                .submitLabel(index < 2 ? .next : .done)
                .padding(16)
                .sticker(Theme.surface2, radius: 18, depth: 4)
                .padding(.bottom, 4)
                .accessibilityIdentifier("fib-field-\(index)")
                .onChange(of: lines[index]) { _, value in
                    // Return jumps to the next box, or puts the keyboard away after the last one.
                    if value.contains(where: \.isNewline) {
                        lines[index] = String(value.filter { !$0.isNewline }.prefix(FibRules.maxStatement))
                        focus = index < 2 ? index + 1 : nil
                    } else if value.count > FibRules.maxStatement {
                        lines[index] = String(value.prefix(FibRules.maxStatement))
                    }
                }
            Button {
                PartyFX.tap()
                lie = index
            } label: {
                Label(L(isLie ? "fib.isLie" : "fib.markLie"), glyph: "masks")
                    .font(Theme.rounded(13, .black))
                    .foregroundStyle(isLie ? .white : Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .stickerCapsule(isLie ? Theme.danger : Theme.paper, depth: 2, line: 2)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("fib-lie-\(index)")
        }
        .padding(.bottom, 4)
    }

    // MARK: Voting

    @ViewBuilder
    private var vote: some View {
        PartyHeadline(L("fib.vote.title", ["name": view.writer]), detail: view.isMine ? L("fib.vote.yours") : L("fib.vote.detail"))
        ForEach(view.statements.indices, id: \.self) { index in
            statementCard(index)
        }
        if ctx.seat >= 0 && !view.isMine && view.myVote == nil {
            Button(picked == nil ? L("fib.vote.pick") : L("fib.vote.send")) {
                if let picked = picked {
                    PartyFX.sound("pop")
                    send(.vote(picked, step: view.step))
                }
            }
            .buttonStyle(picked == nil ? BigButtonStyle.off : BigButtonStyle.color(PartyGame.fib.accent))
            .disabled(picked == nil)
            .accessibilityIdentifier("fib-vote")
        } else {
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    // MARK: One phone: every set in one turn

    @ViewBuilder
    private var voteAll: some View {
        if ctx.seat >= 0 && !view.lockedIn && !view.sets.isEmpty {
            PartyHeadline(L("fib.all.title"), detail: L("fib.all.detail"))
            ForEach(view.sets) { shown in
                PartySection(L("fib.all.set", ["name": shown.writer]))
                ForEach(shown.statements.indices, id: \.self) { index in
                    pickCard(shown, index)
                }
            }
            let ready = view.sets.allSatisfy { picks[$0.id] != nil }
            Button(ready ? L("fib.all.send") : L("fib.all.pick")) {
                PartyFX.sound("pop")
                let all = (0..<view.total).map { picks[$0] ?? -1 }
                send(.voteAll(all, step: view.step))
            }
            .buttonStyle(ready ? BigButtonStyle.color(PartyGame.fib.accent) : BigButtonStyle.off)
            .disabled(!ready)
            .accessibilityIdentifier("fib-vote-all")
        } else {
            PartyHeadline(L("fib.all.voting"), detail: L("fib.all.voting.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: view.canSkip ? skip : nil)
        }
    }

    private func pickCard(_ shown: FibRules.Shown, _ index: Int) -> some View {
        let chosen = picks[shown.id] == index
        return Button {
            PartyFX.tap()
            picks[shown.id] = index
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(String(index + 1))
                    .font(Theme.rounded(16, .black))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.ink.opacity(0.12)))
                Text(shown.statements[index])
                    .font(Theme.rounded(17, .heavy))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.ink)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sticker(chosen ? Theme.gold : Theme.paper, radius: 18, depth: chosen ? 2 : 4)
            .offset(y: chosen ? 2 : 0)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("fib-all-\(shown.id)-\(index)")
    }

    // MARK: Reveal

    private var noVotes: Bool {
        view.counts.reduce(0, +) == 0
    }

    /// The host's take: nobody found the fib, everybody did, or the room split. Quiet when nobody voted.
    private var hostLine: String? {
        let votes = view.counts.reduce(0, +)
        guard votes > 0 else { return nil }
        let moment = view.finders.isEmpty ? "fib.nobody" : view.finders.count >= votes ? "fib.everyone" : "fib.some"
        return HostSays(moment, ["name": view.writer, "finder": view.finders.first ?? ""], salt: view.writer + String(view.number))
    }

    private func voteCount(_ index: Int) -> String {
        let count = view.counts.indices.contains(index) ? view.counts[index] : 0
        return count == 1 ? L("fib.vote.one") : L("fib.votes", ["n": String(count)])
    }

    private func statementCard(_ index: Int) -> some View {
        let canPick = ctx.seat >= 0 && !view.isMine && view.myVote == nil && view.phase == .vote
        let chosen = picked == index || view.myVote == index
        let isLie = view.lie == index
        let fill: Color = view.phase == .reveal ? (isLie ? Theme.danger : Theme.success) : chosen ? Theme.gold : Theme.paper
        return Button {
            guard canPick else { return }
            PartyFX.tap()
            picked = index
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(String(index + 1))
                    .font(Theme.rounded(16, .black))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.ink.opacity(0.12)))
                VStack(alignment: .leading, spacing: 4) {
                    Text(view.statements[index])
                        .font(Theme.rounded(18, .heavy))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if view.phase == .reveal {
                        Text(L(isLie ? "fib.thelie" : "fib.true") + "  " + voteCount(index))
                            .font(Theme.rounded(12.5, .black))
                            .opacity(0.85)
                    }
                }
                Spacer(minLength: 0)
                if view.phase == .reveal && isLie {
                    Glyph("masks", size: 25)
                }
            }
            .foregroundStyle(view.phase == .reveal ? .white : Theme.ink)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sticker(fill, radius: 18, depth: chosen && view.phase == .vote ? 2 : 4)
            .offset(y: chosen && view.phase == .vote ? 2 : 0)
            .scaleEffect(view.phase == .reveal && isLie ? 1.03 : 1)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("fib-statement-\(index)")
    }

    private var bannerTitle: String {
        if view.pokerFace {
            return L("fib.pokerFace", ["name": view.writer])
        }
        return noVotes ? L("fib.noVotes") : L("fib.found", ["n": String(view.finders.count)])
    }

    private var bannerDetail: String {
        if noVotes {
            return L("fib.noVotes.detail", ["name": view.writer])
        }
        return view.finders.isEmpty ? L("fib.nobody") : view.finders.joined(separator: ", ")
    }

    @ViewBuilder
    private var reveal: some View {
        PartyBanner(
            title: bannerTitle,
            detail: bannerDetail,
            color: view.pokerFace ? Theme.danger : PartyGame.fib.accent,
            icon: PartyGame.fib.icon
        )
        HostLine(text: hostLine)
        ForEach(view.statements.indices, id: \.self) { index in
            statementCard(index)
        }
        if !noVotes {
            PartySection(L("fib.points"))
            PartyRow(
                title: view.writer,
                detail: view.pokerFace ? L("fib.points.poker") : L("fib.points.fooled", ["n": String(view.fooled)]),
                value: view.writerPoints > 0 ? "+" + String(view.writerPoints) : "",
                highlight: view.pokerFace
            )
            ForEach(view.finders, id: \.self) { name in
                PartyRow(title: name, detail: L("fib.points.found"), value: "+1", highlight: true)
            }
        }
        PartySection(L("party.scores"))
        PartyScores(scores: view.scores, color: PartyGame.fib.accent)
        if ctx.isHost {
            Button(L(view.number >= view.total ? "party.seeWinner" : "fib.next")) {
                send(.next)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.fib.accent))
            .accessibilityIdentifier("fib-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}
