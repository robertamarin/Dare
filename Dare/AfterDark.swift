import SwiftUI

// Mafia: some of the players are secretly the Mafia. Every night everyone taps their phone
// at the same time, and everyone confirms, so nobody can tell who is doing what: the Mafia
// picks who gets whacked, the Doctor saves someone, the Detective checks someone, and
// everyone else marks who they suspect. In the day the town talks and votes someone out.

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
        var id: Int { seat }
    }

    struct News: Codable, Equatable {
        var out: String?
        var outRole: Role?
        var saved = false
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
        /// Votes for nobody, once the votes are counted.
        var nobodyVotes: Int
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
    }

    /// One night's investigation.
    private struct Check {
        let day: Int
        let seat: Int
    }

    let game = PartyGame.night
    let players: [String]
    private(set) var roles: [Role] = []
    private(set) var alive: [Bool]
    private(set) var phase = Phase.reveal
    private(set) var day = 1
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

    init?(players: [String]) {
        guard players.count >= PartyGame.night.minPlayers else { return nil }
        self.players = players
        self.alive = Array(repeating: true, count: players.count)
        deal()
    }

    private var seats: Range<Int> { 0..<players.count }
    private var living: [Int] { seats.filter { alive[$0] } }
    private var devils: [Int] { living.filter { roles[$0] == .devil } }

    static func devilCount(for players: Int) -> Int {
        players >= 10 ? 3 : players >= 7 ? 2 : 1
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
        phase = .reveal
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
            votes = [:]
            skipped = []
            phase = .vote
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
        case .again:
            guard host, phase == .over else { return }
            deal()
        }
    }

    private func startNight() {
        picks = [:]
        acked = []
        phase = .night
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
            } else {
                alive[target] = false
                report.out = players[target]
                report.outRole = roles[target]
            }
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
        phase = checkWinner() ? .over : .morning
    }

    private func endVote() {
        var report = News()
        report.byVote = true
        let leaders = PartyTally.leaders(votes)
        let top = leaders.first.map { PartyTally.count(votes, for: $0) } ?? 0
        if leaders.count == 1, top > skipped.count {
            let out = leaders[0]
            alive[out] = false
            report.out = players[out]
            report.outRole = roles[out]
            if roles[out] == .crasher {
                winner = .crasher
                news = report
                phase = .over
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
        phase = checkWinner() ? .over : .verdict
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
                votes: counting && !votes.isEmpty ? PartyTally.count(votes, for: index) : nil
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
            findings = notes.map { check in
                let result = L(roles[check.seat] == .devil ? "night.snoop.devil" : "night.snoop.clean", ["name": players[check.seat]])
                return L("night.finding", ["n": String(check.day), "result": result])
            }
        }
        let mine: Int? = player ? (phase == .night ? picks[seat] : votes[seat]) : nil
        let waiting = seats.filter { isWaiting(for: $0) }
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
            nobodyVotes: counting ? skipped.count : 0,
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
            votedFor: mine.map { players[$0] }
        )
    }

    static func bot(_ view: View) -> Action? {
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
}

struct NightScreen: View {
    let view: NightRules.View
    let ctx: PartyContext
    @Environment(\.partyOnTV) private var onTV
    /// The role card has been turned over.
    @State private var flipped = false

    private func send(_ action: NightRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    private var kicker: String {
        switch view.phase {
        case .reveal: return L("night.kicker.reveal")
        case .over: return L("night.kicker.over")
        case .night: return L("night.kicker.night", ["n": String(view.day)])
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
        .partySuspense(suspense, game: .night, title: L(sunrise ? "night.suspense.morning" : "party.counting"))
        .onChange(of: view.phase) { _, now in
            if now == .reveal {
                flipped = false
            }
        }
    }

    /// The morning news and the vote's result wait behind a drumroll.
    private var suspense: String? {
        switch view.phase {
        case .morning: return "morning\(view.day)"
        case .verdict: return "verdict\(view.day)"
        case .over: return "over\(view.day)"
        default: return nil
        }
    }

    /// The drumroll comes before a morning, including a morning that ends the game.
    private var sunrise: Bool {
        view.phase == .morning || (view.phase == .over && view.news?.byVote == false)
    }

    /// This game's lineup, so everyone knows how many Mafia to hunt.
    private var lineup: String {
        L(view.jester ? "night.lineup.jester" : "night.lineup", ["n": String(view.mafia)])
    }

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
            PartyHeadline(L("night.reveal.title"), detail: L("night.reveal.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
    }

    @ViewBuilder
    private var night: some View {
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
                NightWaiting(left: view.nightLeft, ctx: ctx, skip: { send(.skipWaiting) })
            }
            myRoleStrip
        } else {
            PartyHeadline(L(view.role == nil ? "night.table" : "night.out"), detail: L("night.table.detail"))
            NightWaiting(left: view.nightLeft, ctx: ctx, skip: { send(.skipWaiting) })
            myRoleStrip
        }
    }

    @ViewBuilder
    private var morning: some View {
        if let news = view.news {
            if let out = news.out {
                PartyBanner(
                    title: L("night.morning.out", ["name": out]),
                    detail: news.outRole.map { L("night.wasA", ["role": $0.title]) } ?? "",
                    color: Theme.danger,
                    icon: news.outRole?.icon ?? PartyGame.night.icon
                )
            } else {
                PartyBanner(
                    title: L("night.morning.safe"),
                    detail: L(news.saved ? "night.morning.saved" : "night.morning.quiet"),
                    color: Theme.success,
                    icon: NightRules.Role.angel.icon
                )
            }
            if let suspect = news.suspect {
                PartyPill(text: L("night.suspect", ["name": suspect]), color: Theme.gold)
            }
            HostLine(text: HostSays(
                news.out != nil ? "night.morning.out" : news.saved ? "night.morning.saved" : "night.morning.quiet",
                ["name": news.out ?? ""],
                salt: "morning" + String(view.day) + (news.out ?? "")
            ))
        }
        myRoleStrip
        PartyHeadline(L("night.talk"), detail: L(ctx.pass ? "night.talk.detail.pass" : "night.talk.detail"))
        PartyNote(lineup)
        livingList
        if ctx.isHost {
            Button(L("night.vote.start")) {
                send(.startVote)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.night.accent))
            .accessibilityIdentifier("night-start-vote")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    /// What a phone that is not voting says while the votes come in.
    private var voteDetail: String {
        if view.role == nil {
            return L("night.vote.table")
        }
        if !view.alive {
            return L("night.vote.out")
        }
        return view.votedFor.map { L("night.vote.mine", ["name": $0]) } ?? L("night.vote.secret")
    }

    @ViewBuilder
    private var vote: some View {
        if view.role != nil, view.alive, !view.acted {
            PartyHeadline(L("night.vote.title"), detail: L("night.vote.detail"))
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
            PartyHeadline(L("night.vote.waiting"), detail: voteDetail)
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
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

    @ViewBuilder
    private var verdict: some View {
        if let news = view.news {
            if let out = news.out {
                PartyBanner(
                    title: L("night.verdict.out", ["name": out]),
                    detail: news.outRole.map { L("night.wasA", ["role": $0.title]) } ?? "",
                    color: news.outRole == .devil ? Theme.success : Theme.danger,
                    icon: news.outRole?.icon ?? PartyGame.night.icon
                )
            } else {
                PartyBanner(
                    title: L("night.verdict.none"),
                    detail: L("night.verdict.none.\((news.noneReason ?? .tie).rawValue)"),
                    color: Theme.surface2,
                    icon: PartyGame.night.icon
                )
            }
            HostLine(text: verdictLine(news))
        }
        PartySection(L("night.votes"))
        ForEach(view.seats.filter { ($0.votes ?? 0) > 0 }) { seat in
            PartyRow(title: seat.name, detail: "", value: String(seat.votes ?? 0), highlight: seat.name == view.news?.out)
        }
        if view.nobodyVotes > 0 {
            PartyRow(title: L("night.nobody"), detail: "", value: String(view.nobodyVotes))
        }
        myRoleStrip
        if ctx.isHost {
            Button(L("night.next")) {
                send(.nextNight)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.night.accent))
            .accessibilityIdentifier("night-next")
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    @ViewBuilder
    private var over: some View {
        let winner = view.winner ?? .guests
        // The move that ended the game: a last whacking, or the vote that settled it.
        if let news = view.news, let out = news.out {
            PartyBanner(
                title: L(news.byVote ? "night.verdict.out" : "night.morning.out", ["name": out]),
                detail: news.outRole.map { L("night.wasA", ["role": $0.title]) } ?? "",
                color: news.byVote && news.outRole == .devil ? Theme.success : Theme.danger,
                icon: news.outRole?.icon ?? PartyGame.night.icon
            )
        }
        PartyBanner(
            title: L("night.win.\(winner.rawValue)"),
            detail: L("night.win.\(winner.rawValue).detail"),
            color: winner == .devils ? Theme.danger : winner == .crasher ? Theme.pink : Theme.success,
            icon: winner == .devils ? NightRules.Role.devil.icon : winner == .crasher ? NightRules.Role.crasher.icon : NightRules.Role.angel.icon
        )
        HostLine(text: HostSays(
            "night.over.\(winner.rawValue)",
            ["name": view.seats.filter { $0.role == (winner == .crasher ? NightRules.Role.crasher : NightRules.Role.devil) }.map(\.name).joined(separator: " & ")],
            salt: view.seats.map(\.name).joined() + String(view.day)
        ))
        PartySection(L("night.everyone"))
        ForEach(view.seats) { seat in
            PartyRow(
                title: seat.name,
                detail: (seat.role?.title ?? "") + (seat.alive ? "" : ", " + L("night.wentHome")),
                value: "",
                highlight: seat.role == .devil
            )
        }
        if !onTV {
            NightAwardsButton(result: NightResult.mafia(view))
        }
        if ctx.isHost {
            Button(L("party.playAgain")) {
                send(.again)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.night.accent))
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    // MARK: Pieces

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
                    Text(view.alive ? L("night.stillA", ["role": role.title]) : L("night.youreOut"))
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

    private var livingList: some View {
        FlowLayout(spacing: 8) {
            ForEach(view.seats) { seat in
                Text(seat.name)
                    .font(Theme.rounded(15, .bold))
                    .strikethrough(!seat.alive)
                    .foregroundStyle(seat.alive ? Theme.ink : Color.white.opacity(0.6))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .stickerCapsule(seat.alive ? Theme.paper : Theme.surface)
                    .padding(.bottom, 3)
            }
        }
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
