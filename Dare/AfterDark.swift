import SwiftUI

// After Dark: a house party after midnight, and some of the guests are secretly Devils.
// Every night everyone taps their phone at the same time, so nobody can tell who is doing what:
// the Devils pick who goes home, the Angel protects someone, the Snoop checks someone,
// and everyone else marks who they suspect. In the day the group talks and votes someone out.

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

    struct Seat: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        var alive: Bool
        /// Shown when the player is out, at the end, or to a fellow Devil.
        var role: Role?
        var votes: Int?
        var id: Int { seat }
    }

    struct News: Codable, Equatable {
        var out: String?
        var outRole: Role?
        var saved = false
        var suspect: String?
        var tie = false
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var day: Int
        var seats: [Seat]
        var waitingFor: [String]
        var news: News?
        var winner: Winner?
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
            guard alive[seat] else { return false }
            if picks[seat] == nil { return true }
            return roles[seat] == .snoop && !acked.contains(seat)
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
        // The Devils' pick: most votes among them, a coin flip on a tie.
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
        } else {
            report.tie = true
        }
        news = report
        phase = checkWinner() ? .over : .verdict
    }

    /// Ends the game when the Devils are all out, or when they match everyone else.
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
        if myRole == .snoop, phase == .night, let pick = picks[seat] {
            snooped = players[pick]
            snoopedDevil = roles[pick] == .devil
        }
        let mine: Int? = player ? (phase == .night ? picks[seat] : votes[seat]) : nil
        return View(
            phase: phase,
            day: day,
            seats: list,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            news: phase == .morning || phase == .verdict || phase == .over ? news : nil,
            winner: winner,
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
            votedFor: mine.map { players[$0] }
        )
    }

    static func bot(_ view: View) -> Action? {
        switch view.phase {
        case .reveal:
            return view.seen ? nil : .seen
        case .night:
            guard view.alive else { return nil }
            if view.votedFor == nil {
                return view.choices.randomElement().map { .pick($0) }
            }
            return view.role == .snoop && !view.acted ? .ack : nil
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
        .partySuspense(suspense, game: .night, title: L(view.phase == .morning ? "night.suspense.morning" : "party.counting"))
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
            } else if let snooped = view.snooped, !view.acted {
                PartyBanner(
                    title: L(view.snoopedDevil == true ? "night.snoop.devil" : "night.snoop.clean", ["name": snooped]),
                    detail: L("night.snoop.keep"),
                    color: view.snoopedDevil == true ? Theme.danger : Theme.success,
                    icon: NightRules.Role.snoop.icon
                )
                Button(L("night.snoop.ack")) {
                    send(.ack)
                }
                .buttonStyle(BigButtonStyle.white)
            } else {
                PartyHeadline(L("night.done"), detail: L("night.done.detail"))
                PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
            }
        } else {
            PartyHeadline(L(view.role == nil ? "night.table" : "night.out"), detail: L("night.table.detail"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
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
        PartyHeadline(L("night.talk"), detail: L("night.talk.detail"))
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
            PartyHeadline(L("night.vote.waiting"), detail: view.votedFor.map { L("night.vote.mine", ["name": $0]) } ?? L("night.vote.secret"))
            PartyWaiting(names: view.waitingFor, ctx: ctx, skip: { send(.skipWaiting) })
        }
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
                PartyBanner(title: L("night.verdict.none"), detail: L("night.verdict.none.detail"), color: Theme.surface2, icon: PartyGame.night.icon)
            }
            HostLine(text: HostSays(
                news.out == nil ? "night.verdict.none" : news.outRole == .devil ? "night.verdict.devil" : "night.verdict.wrong",
                ["name": news.out ?? ""],
                salt: "verdict" + String(view.day) + (news.out ?? "")
            ))
        }
        PartySection(L("night.votes"))
        ForEach(view.seats.filter { ($0.votes ?? 0) > 0 }) { seat in
            PartyRow(title: seat.name, detail: "", value: String(seat.votes ?? 0), highlight: seat.name == view.news?.out)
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
                detail: (seat.role?.title ?? "") + (seat.alive ? "" : "  " + L("night.wentHome")),
                value: "",
                highlight: seat.role == .devil
            )
        }
        if ctx.isHost {
            Button(L("party.playAgain")) {
                send(.again)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.night.accent))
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
        }
        .foregroundStyle(Theme.ink)
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 300)
        .sticker(Theme.paper, radius: 28, depth: 6)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var myRoleStrip: some View {
        if let role = view.role {
            HStack(spacing: 10) {
                StickerIcon(name: role.icon, size: 34)
                Text(view.alive ? L("night.stillA", ["role": role.title]) : L("night.youreOut"))
                    .font(Theme.rounded(14, .heavy))
                Spacer(minLength: 0)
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
