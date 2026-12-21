import SwiftUI

// Secret Missions
//
// A game for while the party just carries on. Everyone gets a secret mission aimed at somebody
// else in the room, like getting them to say a word or to high five you. Pull it off without them
// noticing, tap "I got them!", and their phone asks them whether it really happened. That is the
// first time they hear about the mission, which is the fun of it. A yes scores and deals a new
// mission on somebody new.
//
// Anyone who smells a mission aimed at them can call Busted! on the sneak. A right call scores and
// burns the sneak's mission; a wrong one locks Busted! for a minute. Every finished or busted
// mission pops up on every phone as it lands.
//
// The host picks how long the game runs. Nobody takes turns and nobody waits, so a room of
// twenty four plays as easily as a room of five. One phone passed around can't keep a secret for
// twenty minutes, so this game is only dealt when everyone has their own phone.

/// The game's file. Every mission has {target} where the target's name goes, and is written for
/// the player doing it: "Get {target} to say the word banana".
struct MissionsFile: Codable {
    let missions: [String]
    /// Cheekier missions, mixed in on a wild night.
    var wild: [String]? = nil
}

final class MissionsRules: PartyRules {
    enum Phase: String, Codable, CaseIterable {
        case setup, play, over
    }

    /// One player's mission: what to do, and to whom.
    struct Job: Codable, Equatable {
        let id: Int
        /// The mission as written in the file, with {target} still in it.
        let line: String
        let target: Int
        /// The target already read it, from a claim they turned down. Busting it would be too easy.
        var known: Bool
    }

    /// "I got them!", waiting for the target to say whether it happened.
    struct Claim: Codable, Equatable {
        let id: Int
        let agent: Int
        let target: Int
        let job: Int
    }

    /// A claim against this seat, as its phone shows it.
    struct Question: Codable, Equatable, Identifiable {
        let id: Int
        let agent: String
        let mission: String
    }

    /// A line in the feed every phone sees, or a mission shown at the end.
    struct Report: Codable, Equatable, Identifiable {
        let id: Int
        /// True for a mission caught out by its target; false for one pulled off.
        let busted: Bool
        /// Who had the mission.
        let agent: String
        /// Who it was aimed at. On a bust, that is also who called it.
        let target: String
        let mission: String
    }

    enum NoteKind: String, Codable {
        /// Your target said yes.
        case yes
        /// Your target said no.
        case no
        /// You called Busted! and were right.
        case caught
        /// You called Busted! and were wrong.
        case missed
        /// Somebody caught your mission.
        case busted
        /// You called Busted! on a mission you had already read, which does not count.
        case known
        /// Your target left, so you have a new mission.
        case gone
    }

    /// The last thing that happened to this seat, for a banner on its phone.
    struct Note: Codable, Equatable {
        let id: Int
        let kind: NoteKind
        let name: String
        var mission: String = ""
    }

    struct View: Codable, Equatable {
        var phase: Phase
        /// Counts the games played on this deal, so each ending gets its own drumroll.
        var game: Int
        /// How long the host said the game runs.
        var minutes: Int
        /// Seconds left in the game when this view was made.
        var left: Int
        /// Which run of the host's game clock this is. Bumped when it has to start again.
        var clock: Int
        var seat: Int
        /// Everyone, for calling Busted!.
        var players: [PartyChoice]
        // This seat only.
        /// The mission with the target's name in it. Nil on the shared screen.
        var mission: String?
        var target: String?
        /// Changes with every new mission, so the card closes again.
        var missionID: Int
        /// Seconds before this seat may claim again after a no.
        var claimWait: Int
        /// The target is being asked right now.
        var claiming: Bool
        /// Seconds before this seat may call Busted! again after a wrong one.
        var bustWait: Int
        /// Claims against this seat, oldest first.
        var questions: [Question]
        var note: Note?
        var myScore: Int
        // Everyone.
        /// The newest first.
        var feed: [Report]
        /// Missions pulled off so far.
        var done: Int
        var scores: [PartyScore]
        // The end.
        /// What everyone was still trying to do when the game ended. At most a dozen.
        var secrets: [Report]
        /// Unfinished missions left off that list.
        var unrevealed: Int
        var topAgent: PartyScore?
        var topSpotter: PartyScore?
    }

    enum Action: Codable, Equatable {
        /// Host: how long the game runs, in minutes.
        case start(minutes: Int)
        case claim
        /// Takes back a claim the target has not answered yet.
        case withdraw
        case answer(claim: Int, yes: Bool)
        case bust(Int)
        /// Host: ends the game now.
        case end
        case again
        /// Host: the game clock ran out.
        case timeUp(clock: Int)
    }

    /// The lengths the host can pick, in minutes.
    static let lengths = [10, 20, 30]
    static let donePoints = 2
    static let bustPoints = 1
    /// After a no, the same mission can be claimed again this much later.
    static let retrySeconds = 30
    /// After a wrong Busted!, this long before the next one.
    static let bustSeconds = 60
    static let minPlayers = 3
    /// A game needs at least this many missions to deal from.
    static let fewest = 20
    /// How many missions to keep that this phone has not dealt lately.
    static let enough = 100
    /// Reports kept for the feed, and how many of them go out to the phones.
    static let feedKept = 40
    static let feedSize = 12
    static let secretsShown = 12
    /// A tap a moment before a wait runs out still counts: phones and the host never agree to the second.
    static let slack: TimeInterval = 1.5
    static let slot = "{target}"

    let game = PartyGame.missions
    private(set) var players: [String]
    private let lines: [String]
    /// The missions dealt this game, by their place in `lines`.
    private var used: Set<Int> = []
    private(set) var phase = Phase.setup
    private(set) var minutes = 0
    /// When the game ends, on the room's clock. Not private, so the tests can run the clock out.
    var deadline: Date?
    private(set) var jobs: [Int: Job] = [:]
    private(set) var claims: [Claim] = []
    private var claimAt: [Int: Date] = [:]
    private var bustAt: [Int: Date] = [:]
    private var notes: [Int: Note] = [:]
    private(set) var feed: [Report] = []
    private(set) var scores: [Int]
    /// Missions each seat pulled off.
    private(set) var done: [Int]
    /// Sneaks each seat caught.
    private(set) var busts: [Int]
    private var away: Set<Int> = []
    /// Which run of the host's game clock this is.
    private(set) var clock = 0
    /// Games started on this deal.
    private(set) var round = 0
    private var serial = 0

    init?(players: [String], file: MissionsFile?, settings: PartySettings) {
        // A passed phone can't hide everyone's mission all game long.
        guard !settings.onePhone, players.count >= MissionsRules.minPlayers, let file = file else { return nil }
        let mixed = WildMix.mix(file.missions, file.wild, share: settings.wild)
        let fresh = PartyMemory.fresh(mixed, .missions, enough: MissionsRules.enough) { $0 }
        let usable = fresh.filter { $0.contains(MissionsRules.slot) }
        guard usable.count >= MissionsRules.fewest else { return nil }
        self.players = players
        self.lines = usable
        self.scores = Array(repeating: 0, count: players.count)
        self.done = Array(repeating: 0, count: players.count)
        self.busts = Array(repeating: 0, count: players.count)
    }

    private var seats: Range<Int> { 0..<players.count }

    private func nextID() -> Int {
        serial += 1
        return serial
    }

    // MARK: Dealing

    private func begin(_ length: Int) {
        minutes = length
        round += 1
        phase = .play
        deadline = PartyClock.now().addingTimeInterval(TimeInterval(length * 60))
        clock += 1
        scores = Array(repeating: 0, count: players.count)
        done = Array(repeating: 0, count: players.count)
        busts = Array(repeating: 0, count: players.count)
        feed = []
        claims = []
        claimAt = [:]
        bustAt = [:]
        notes = [:]
        jobs = [:]
        used = []
        // Around a shuffled circle, so everyone starts with exactly one mission on them.
        let order = Array(seats).shuffled()
        for (place, seat) in order.enumerated() {
            jobs[seat] = makeJob(target: order[(place + 1) % order.count])
        }
        repair(tell: false)
    }

    private func makeJob(target: Int) -> Job {
        Job(id: nextID(), line: drawLine(), target: target, known: false)
    }

    /// A mission nobody has had this game, until they have all been dealt.
    private func drawLine() -> String {
        var free = lines.indices.filter { !used.contains($0) }
        if free.isEmpty {
            used = []
            free = Array(lines.indices)
        }
        let pick = free.randomElement() ?? 0
        used.insert(pick)
        PartyMemory.remember(.missions, lines[pick])
        return lines[pick]
    }

    /// Whoever has the fewest missions on them right now, never this seat and, when anyone else
    /// is free, not the target it just had. That way nobody ends up with the whole room after them.
    private func pickTarget(for seat: Int, not previous: Int?) -> Int? {
        let options = seats.filter { $0 != seat && !away.contains($0) }
        guard !options.isEmpty else { return nil }
        var aimed: [Int: Int] = [:]
        for (agent, job) in jobs where agent != seat {
            aimed[job.target, default: 0] += 1
        }
        func fewest(_ from: [Int]) -> Int? {
            let low = from.map { aimed[$0] ?? 0 }.min() ?? 0
            return from.filter { (aimed[$0] ?? 0) == low }.randomElement()
        }
        let fresh = options.filter { $0 != previous }
        guard let pick = fewest(fresh) else { return fewest(options) }
        // In a tiny room a new target can mean everyone is after one person. Then the same
        // target again, with a new mission, is the fairer deal.
        if let previous = previous, options.contains(previous),
           (aimed[pick] ?? 0) + 1 >= options.count, (aimed[previous] ?? 0) + 1 < options.count {
            return previous
        }
        return pick
    }

    /// A new mission for this seat, on somebody new. Any claim it had waiting goes with the old one.
    private func redraw(_ seat: Int) {
        let previous = jobs[seat]?.target
        jobs[seat] = nil
        claims.removeAll { $0.agent == seat }
        claimAt[seat] = nil
        if let target = pickTarget(for: seat, not: previous) {
            jobs[seat] = makeJob(target: target)
        }
    }

    /// Everyone here has a mission on somebody who is here too.
    private func repair(tell: Bool) {
        guard phase == .play else { return }
        for seat in seats where !away.contains(seat) {
            if let job = jobs[seat], !away.contains(job.target) { continue }
            let gone = jobs[seat]?.target
            redraw(seat)
            if tell, let gone = gone, seats.contains(gone) {
                note(seat, .gone, name: players[gone])
            }
        }
    }

    private func filled(_ job: Job) -> String {
        let name = seats.contains(job.target) ? players[job.target] : ""
        return job.line.replacingOccurrences(of: MissionsRules.slot, with: name)
    }

    private func note(_ seat: Int, _ kind: NoteKind, name: String, mission: String = "") {
        notes[seat] = Note(id: nextID(), kind: kind, name: name, mission: mission)
    }

    private func report(busted: Bool, agent: Int, target: Int, mission: String) {
        feed.insert(Report(id: nextID(), busted: busted, agent: players[agent], target: players[target], mission: mission), at: 0)
        if feed.count > MissionsRules.feedKept {
            feed.removeLast(feed.count - MissionsRules.feedKept)
        }
    }

    // MARK: Playing

    func isWaiting(for seat: Int) -> Bool {
        guard phase == .play, seats.contains(seat), !away.contains(seat) else { return false }
        return claims.contains { $0.target == seat }
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        guard seats.contains(seat) else { return }
        if isAway {
            away.insert(seat)
            // Nobody is left to answer these. The sneaks get new missions instead of waiting.
            claims.removeAll { $0.target == seat }
        } else {
            away.remove(seat)
        }
        repair(tell: true)
    }

    /// A phone that walks in mid game gets a mission at once, and is fair game from then on.
    func admit(_ name: String) -> Bool {
        guard phase != .over, players.count < game.maxPlayers else { return false }
        let seat = players.count
        players.append(name)
        scores.append(0)
        done.append(0)
        busts.append(0)
        if phase == .play, let target = pickTarget(for: seat, not: nil) {
            jobs[seat] = makeJob(target: target)
        }
        return true
    }

    private func ready(_ at: Date?, _ now: Date) -> Bool {
        guard let at = at else { return true }
        return now >= at.addingTimeInterval(-MissionsRules.slack)
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        let now = PartyClock.now()
        // Time is up even if the host's phone has not said so yet.
        if phase == .play, let deadline = deadline, now >= deadline {
            close()
        }
        switch action {
        case let .start(length):
            guard host, phase == .setup, MissionsRules.lengths.contains(length) else { return }
            begin(length)
        case .claim:
            guard phase == .play, seats.contains(seat), let job = jobs[seat],
                  !claims.contains(where: { $0.agent == seat }), ready(claimAt[seat], now) else { return }
            claims.append(Claim(id: nextID(), agent: seat, target: job.target, job: job.id))
        case .withdraw:
            guard phase == .play else { return }
            claims.removeAll { $0.agent == seat }
        case let .answer(id, yes):
            guard phase == .play, let index = claims.firstIndex(where: { $0.id == id }), claims[index].target == seat else { return }
            let claim = claims.remove(at: index)
            guard let job = jobs[claim.agent], job.id == claim.job, seats.contains(claim.agent) else { return }
            let text = filled(job)
            if yes {
                scores[claim.agent] += MissionsRules.donePoints
                done[claim.agent] += 1
                report(busted: false, agent: claim.agent, target: seat, mission: text)
                note(claim.agent, .yes, name: players[seat], mission: text)
                redraw(claim.agent)
            } else {
                jobs[claim.agent]?.known = true
                claimAt[claim.agent] = now.addingTimeInterval(TimeInterval(MissionsRules.retrySeconds))
                note(claim.agent, .no, name: players[seat], mission: text)
            }
        case let .bust(suspect):
            // Somebody with a claim to answer answers it first: they have just read the mission.
            guard phase == .play, seats.contains(seat), seats.contains(suspect), suspect != seat,
                  !claims.contains(where: { $0.target == seat }), ready(bustAt[seat], now) else { return }
            if let job = jobs[suspect], job.target == seat {
                let text = filled(job)
                if job.known {
                    note(seat, .known, name: players[suspect])
                    return
                }
                scores[seat] += MissionsRules.bustPoints
                busts[seat] += 1
                report(busted: true, agent: suspect, target: seat, mission: text)
                note(seat, .caught, name: players[suspect], mission: text)
                note(suspect, .busted, name: players[seat], mission: text)
                redraw(suspect)
            } else {
                bustAt[seat] = now.addingTimeInterval(TimeInterval(MissionsRules.bustSeconds))
                note(seat, .missed, name: players[suspect])
            }
        case .end:
            guard host else { return }
            finishNow()
        case .again:
            guard host, phase == .over else { return }
            phase = .setup
            deadline = nil
            minutes = 0
            jobs = [:]
            claims = []
            notes = [:]
            feed = []
        case let .timeUp(which):
            guard host, phase == .play, which == clock, let deadline = deadline else { return }
            if now >= deadline.addingTimeInterval(-MissionsRules.slack) {
                close()
            } else {
                // Called early, after a pause or a slow start: the host's clock runs again for what is left.
                clock += 1
            }
        }
    }

    /// The host can end the game while it is on.
    var canFinish: Bool {
        phase == .play
    }

    /// Ends the game now. Claims nobody answered score nothing.
    func finishNow() {
        guard canFinish else { return }
        close()
    }

    private func close() {
        phase = .over
        claims = []
    }

    // MARK: Views

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let mine = seats.contains(seat)
        let now = PartyClock.now()
        let live = phase == .play
        let job = mine && live ? jobs[seat] : nil
        var left = 0
        if live, let deadline = deadline {
            left = max(0, Int(deadline.timeIntervalSince(now).rounded(.up)))
        }
        func wait(_ at: Date?) -> Int {
            guard let at = at else { return 0 }
            return max(0, Int(at.timeIntervalSince(now).rounded(.up)))
        }
        var questions: [Question] = []
        if mine && live {
            for claim in claims where claim.target == seat && seats.contains(claim.agent) {
                guard let asked = jobs[claim.agent], asked.id == claim.job else { continue }
                questions.append(Question(id: claim.id, agent: players[claim.agent], mission: filled(asked)))
            }
        }
        var secrets: [Report] = []
        if phase == .over {
            for agent in seats {
                guard let unfinished = jobs[agent], seats.contains(unfinished.target) else { continue }
                secrets.append(Report(id: agent, busted: false, agent: players[agent], target: players[unfinished.target], mission: filled(unfinished)))
            }
        }
        let over = phase == .over
        let agents = PartyScore.ranked(players, done).first(where: { $0.score > 0 })
        let spotters = PartyScore.ranked(players, busts).first(where: { $0.score > 0 })
        return View(
            phase: phase,
            game: round,
            minutes: minutes,
            left: left,
            clock: clock,
            seat: seat,
            players: seats.map { PartyChoice(seat: $0, name: players[$0]) },
            mission: job.map { filled($0) },
            target: job.flatMap { held -> String? in seats.contains(held.target) ? players[held.target] : nil },
            missionID: job?.id ?? 0,
            claimWait: mine && live ? wait(claimAt[seat]) : 0,
            claiming: mine && live && claims.contains(where: { $0.agent == seat }),
            bustWait: mine && live ? wait(bustAt[seat]) : 0,
            questions: questions,
            note: mine && live ? notes[seat] : nil,
            myScore: mine && seat < scores.count ? scores[seat] : 0,
            feed: Array(feed.prefix(MissionsRules.feedSize)),
            done: done.reduce(0, +),
            scores: PartyScore.ranked(players, scores),
            secrets: Array(secrets.prefix(MissionsRules.secretsShown)),
            unrevealed: max(0, secrets.count - MissionsRules.secretsShown),
            topAgent: over ? agents : nil,
            topSpotter: over ? spotters : nil
        )
    }

    /// The pretend players answer for themselves, mostly owning up, and claim their missions
    /// every so often. Now and then one calls Busted! on a hunch. A bot only thinks again when
    /// its view changes, so the odds stay low enough that a room of bots doesn't snowball.
    static func bot(_ view: View) -> Action? {
        guard view.phase == .play, view.seat >= 0 else { return nil }
        if let question = view.questions.first {
            return .answer(claim: question.id, yes: Int.random(in: 0..<100) < 80)
        }
        if view.mission != nil, !view.claiming, view.claimWait == 0, Int.random(in: 0..<100) < 10 {
            return .claim
        }
        if view.bustWait == 0, Int.random(in: 0..<100) < 5 {
            let others = view.players.filter { $0.seat != view.seat }
            if let hunch = others.randomElement() {
                return .bust(hunch.seat)
            }
        }
        return nil
    }
}

// MARK: Screen

struct MissionsScreen: View {
    let view: MissionsRules.View
    let ctx: PartyContext
    /// When the game ends, when the next claim is allowed and when the next Busted! is, on this
    /// phone's room clock. Each phone works them out from the seconds left in its own view.
    @State private var gameEnd = PartyClock.now()
    @State private var claimReady = PartyClock.now()
    @State private var bustReady = PartyClock.now()
    @State private var busting = false
    @State private var confirmEnd = false
    /// The last note that has been on screen long enough.
    @State private var hiddenNote = -1
    @Environment(\.partyOnTV) private var onTV

    private var accent: Color { PartyGame.missions.accent }
    private var accent2: Color { PartyGame.missions.accent2 }

    private func send(_ action: MissionsRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    /// The shared screen: a TV or an iPad. It never shows a mission that is still secret.
    private var onTable: Bool {
        ctx.seat < 0
    }

    /// From this many players the lists are cut short so the page stays easy to read.
    private var crowd: Bool {
        view.players.count >= 8
    }

    private var kicker: String {
        switch view.phase {
        case .setup: return L("missions.kicker.setup")
        case .play: return L("missions.kicker.play", ["n": String(view.minutes)])
        case .over: return L("party.final")
        }
    }

    private var clockKey: String {
        "missions-" + String(view.clock)
    }

    /// Only the host's phone calls time, and the UI walkthrough never runs out of it.
    private var hostSeconds: Int {
        ctx.isHost && !onTable && !onTV && !AppModel.isUITest && view.phase == .play ? view.left : 0
    }

    var body: some View {
        PartyPage(game: .missions, kicker: kicker) {
            switch view.phase {
            case .setup:
                setup
            case .play:
                if onTable {
                    table
                } else {
                    playing
                }
            case .over:
                ending
            }
        }
        .partySuspense(
            view.phase == .over ? "missions-over" + String(view.game) : nil,
            game: .missions,
            title: L("missions.suspense"),
            climb: climb
        )
        .onChange(of: view.left, initial: true) { _, left in
            gameEnd = PartyClock.now().addingTimeInterval(Double(left))
        }
        .onChange(of: view.claimWait, initial: true) { _, wait in
            claimReady = PartyClock.now().addingTimeInterval(Double(wait))
        }
        .onChange(of: view.bustWait, initial: true) { _, wait in
            bustReady = PartyClock.now().addingTimeInterval(Double(wait))
        }
        .onChange(of: view.note?.id) { _, id in
            guard id != nil, !onTV, let note = view.note else { return }
            PartyFX.play(MissionsScreen.good(note.kind) ? .reveal : .twist)
        }
        .onChange(of: view.questions.first?.id) { _, id in
            // Somebody says they got you: the phone buzzes so it gets looked at.
            guard id != nil, !onTV else { return }
            PartyFX.play(.strike)
        }
        .onChange(of: view.feed.first?.id) { _, id in
            guard id != nil, !onTV else { return }
            PartyFX.play(.pick)
        }
        .partyClock(key: clockKey, seconds: hostSeconds) {
            send(.timeUp(clock: view.clock))
        }
        .confirmationDialog(L("missions.end.confirm"), isPresented: $confirmEnd, titleVisibility: .visible) {
            Button(L("missions.end.yes"), role: .destructive) {
                send(.end)
            }
            Button(L("party.exit.cancel"), role: .cancel) {}
        }
    }

    // MARK: Before the game

    @ViewBuilder
    private var setup: some View {
        if ctx.isHost && !onTable {
            PartyHeadline(L("missions.setup.title"), detail: L("missions.setup.detail"))
            ForEach(MissionsRules.lengths, id: \.self) { length in
                Button(L("missions.length", ["n": String(length)])) {
                    PartyFX.play(.send)
                    send(.start(minutes: length))
                }
                .buttonStyle(length == 20 ? BigButtonStyle.color(accent2) : BigButtonStyle.plain)
                .accessibilityIdentifier("missions-length-" + String(length))
            }
        } else {
            PartyHeadline(L("missions.setup.wait", ["name": ctx.hostName]), detail: L("missions.setup.wait.detail"))
        }
        PartySection(L("missions.how"))
        ForEach(["party.missions.how1", "party.missions.how2", "party.missions.how3"], id: \.self) { key in
            PartyNote(L(key))
        }
    }

    // MARK: The game

    @ViewBuilder
    private var playing: some View {
        clockRow
        if let question = view.questions.first {
            questionCard(question)
        }
        noteBanner
        MissionCard(mission: view.mission, target: view.target, missionID: view.missionID)
        claimArea
        if view.questions.isEmpty {
            bustArea
        }
        feedArea
        PartySection(L("party.scores"))
        PartyScores(scores: shownScores, color: accent2)
        if crowd && view.scores.count > shownScores.count {
            PartyNote(L("missions.scores.more", ["n": String(view.scores.count - shownScores.count)]))
        }
        hostEnd
    }

    private var clockRow: some View {
        HStack(spacing: 10) {
            MissionsClock(end: gameEnd, total: max(1, view.minutes * 60))
            if ctx.seat >= 0 {
                PartyPill(text: L("missions.score", ["n": String(view.myScore)]), color: accent2)
            }
        }
    }

    /// Somebody says they pulled off their mission on this phone's player. This is the moment
    /// the target finds out what was going on.
    private func questionCard(_ question: MissionsRules.Question) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("missions.ask.title", ["name": question.agent]))
                .font(Theme.rounded(24, .black))
                .hardShadow(2)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("missions.ask.lead").uppercased())
                .font(Theme.rounded(12, .black))
                .opacity(0.75)
            Text(question.mission)
                .font(Theme.rounded(20, .black))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .sticker(Theme.paper, radius: 18, depth: 4)
                .accessibilityIdentifier("missions-question")
            Text(L("missions.ask.q"))
                .font(Theme.rounded(16, .heavy))
            HStack(spacing: 10) {
                Button(L("missions.no")) {
                    PartyFX.play(.send)
                    send(.answer(claim: question.id, yes: false))
                }
                .buttonStyle(BigButtonStyle.plain)
                .accessibilityIdentifier("missions-no")
                Button(L("missions.yes")) {
                    PartyFX.play(.send)
                    send(.answer(claim: question.id, yes: true))
                }
                .buttonStyle(BigButtonStyle.color(accent2))
                .accessibilityIdentifier("missions-yes")
            }
            if view.questions.count > 1 {
                Text(L("missions.ask.more", ["n": String(view.questions.count - 1)]))
                    .font(Theme.rounded(13, .bold))
                    .opacity(0.75)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(accent, radius: 24, depth: 5)
        .padding(.bottom, 4)
        .partyPop(slam: true)
        .id(question.id)
    }

    /// What just happened to this player, for a few seconds.
    @ViewBuilder
    private var noteBanner: some View {
        if let note = view.note, note.id != hiddenNote {
            PartyBanner(
                title: MissionsScreen.title(note),
                detail: note.mission,
                color: MissionsScreen.good(note.kind) ? accent2 : Theme.surface2,
                icon: MissionsScreen.icon(note.kind)
            )
            .id(note.id)
            .task(id: note.id) {
                try? await Task.sleep(nanoseconds: 9_000_000_000)
                if !Task.isCancelled {
                    hiddenNote = note.id
                }
            }
        }
    }

    @ViewBuilder
    private var claimArea: some View {
        if view.mission == nil {
            PartyNote(L("missions.card.none"))
        } else if view.claiming {
            PartyHeadline(L("missions.claiming", ["name": view.target ?? ""]), detail: L("missions.claiming.detail"))
            Button(L("missions.withdraw")) {
                send(.withdraw)
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("missions-withdraw")
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                let wait = MissionsScreen.secondsLeft(until: claimReady, at: timeline.date)
                Button(wait > 0 ? L("missions.claim.wait", ["time": MissionsScreen.clockText(wait)]) : L("missions.claim")) {
                    PartyFX.play(.send)
                    send(.claim)
                }
                .buttonStyle(wait > 0 ? BigButtonStyle.off : BigButtonStyle.color(accent2))
                .disabled(wait > 0)
                .accessibilityIdentifier("missions-claim")
            }
        }
    }

    private var others: [PartyChoice] {
        view.players.filter { $0.seat != view.seat }
    }

    @ViewBuilder
    private var bustArea: some View {
        if busting {
            PartySection(L("missions.bust.pick"))
            PartyPicker(choices: others, accent: accent2, confirmKey: "missions.bust.confirm") { seat in
                busting = false
                send(.bust(seat))
            }
            Button(L("missions.bust.cancel")) {
                busting = false
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("missions-bust-cancel")
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                let wait = MissionsScreen.secondsLeft(until: bustReady, at: timeline.date)
                Button(wait > 0 ? L("missions.bust.wait", ["time": MissionsScreen.clockText(wait)]) : L("missions.bust")) {
                    PartyFX.play(.pick)
                    busting = true
                }
                .buttonStyle(wait > 0 ? BigButtonStyle.off : BigButtonStyle.plain)
                .disabled(wait > 0)
                .accessibilityIdentifier("missions-bust")
            }
            PartyNote(L("missions.bust.detail"))
        }
    }

    /// The live feed: every mission pulled off or busted, the newest on top.
    @ViewBuilder
    private var feedArea: some View {
        PartySection(L("missions.feed"))
        if view.done > 0 {
            PartyNote(doneText)
        }
        if view.feed.isEmpty {
            PartyNote(L("missions.feed.empty"))
        }
        ForEach(Array(view.feed.prefix(crowd ? 6 : 10))) { report in
            ReportRow(report: report)
                .partyPop(slam: report.id == view.feed.first?.id)
        }
    }

    private var doneText: String {
        view.done == 1 ? L("missions.done.one") : L("missions.done.count", ["n": String(view.done)])
    }

    private var shownScores: [PartyScore] {
        crowd ? Array(view.scores.prefix(8)) : view.scores
    }

    /// The host can call the game early, after a check, since a stray tap would end it for everyone.
    @ViewBuilder
    private var hostEnd: some View {
        if ctx.isHost && !onTable && !onTV {
            Button(L("missions.end")) {
                confirmEnd = true
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .padding(.top, 8)
            .accessibilityIdentifier("missions-end")
        }
    }

    /// The big screen: the clock, the feed and the scores, and no secrets.
    @ViewBuilder
    private var table: some View {
        PartyHeadline(L("missions.table.title"), detail: L("missions.table.detail"))
        MissionsClock(end: gameEnd, total: max(1, view.minutes * 60))
        feedArea
        PartySection(L("party.scores"))
        PartyScores(scores: Array(view.scores.prefix(10)), color: accent2)
    }

    // MARK: The end

    @ViewBuilder
    private var ending: some View {
        PartyBanner(
            title: view.done == 0 ? L("missions.over.none") : doneText,
            detail: "",
            color: accent2,
            icon: PartyGame.missions.icon
        )
        if let agent = view.topAgent {
            PartyRow(title: agent.name, detail: L("missions.topAgent", ["n": String(agent.score)]), value: "", highlight: true)
                .partyPop(delay: 0.2)
        }
        if let spotter = view.topSpotter {
            PartyRow(title: spotter.name, detail: L("missions.topSpotter", ["n": String(spotter.score)]), value: "")
                .partyPop(delay: 0.35)
        }
        PartyFinal(scores: view.scores, game: .missions, ctx: ctx) {
            ctx.playAgain(PartyCoder.encode(MissionsRules.Action.again))
        }
        if !view.secrets.isEmpty {
            PartySection(L("missions.secrets"))
            ForEach(view.secrets) { secret in
                PartyRow(title: L("missions.secret.row", ["agent": secret.agent, "target": secret.target]), detail: secret.mission, value: "")
            }
            if view.unrevealed > 0 {
                PartyNote(L("missions.secrets.more", ["n": String(view.unrevealed)]))
            }
        }
    }

    /// Everyone but the winner, lowest first, called out under the drumroll.
    private var climb: [String] {
        let top = view.scores.first?.score ?? 0
        return view.scores
            .filter { $0.score < top }
            .sorted { $0.score < $1.score }
            .suffix(4)
            .map { L("missions.climb", ["name": $0.name, "n": String($0.score)]) }
    }

    // MARK: Helpers

    static func clockText(_ seconds: Int) -> String {
        let safe = max(0, seconds)
        return String(format: "%d:%02d", safe / 60, safe % 60)
    }

    /// Whole seconds until `end` on the room's clock, as seen at the wall time `wall`.
    static func secondsLeft(until end: Date, at wall: Date) -> Int {
        max(0, Int(end.timeIntervalSince(PartyClock.shared.time(wall)).rounded(.up)))
    }

    static func good(_ kind: MissionsRules.NoteKind) -> Bool {
        kind == .yes || kind == .caught
    }

    static func icon(_ kind: MissionsRules.NoteKind) -> String {
        switch kind {
        case .yes: return "Icon-check-seal"
        case .no: return "Icon-hourglass"
        case .caught: return "Icon-radar"
        case .missed: return "Icon-question"
        case .busted: return "Icon-stamp-strike"
        case .known: return "Icon-eye"
        case .gone: return "Icon-door"
        }
    }

    static func title(_ note: MissionsRules.Note) -> String {
        switch note.kind {
        case .yes: return L("missions.note.yes", ["name": note.name, "n": String(MissionsRules.donePoints)])
        case .no: return L("missions.note.no", ["name": note.name, "n": String(MissionsRules.retrySeconds)])
        case .caught: return L("missions.note.caught", ["name": note.name, "n": String(MissionsRules.bustPoints)])
        case .missed: return L("missions.note.missed", ["name": note.name])
        case .busted: return L("missions.note.busted", ["name": note.name])
        case .known: return L("missions.note.known", ["name": note.name])
        case .gone: return L("missions.note.gone", ["name": note.name])
        }
    }
}

/// The secret mission, covered until a finger is held on it, so nobody reads it over a shoulder.
private struct MissionCard: View {
    let mission: String?
    let target: String?
    let missionID: Int
    @State private var peeking = false
    /// Left open by VoiceOver or the screenshot walkthrough, neither of which can hold a finger down.
    @State private var pinned = false

    private var showing: Bool {
        (peeking || pinned) && mission != nil
    }

    var body: some View {
        ZStack {
            if showing {
                face
            } else {
                cover
            }
        }
        .frame(maxWidth: .infinity, minHeight: 190)
        .padding(.bottom, 6)
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .onLongPressGesture(minimumDuration: 60, maximumDistance: 40, perform: {}, onPressingChanged: { down in
            if down && !peeking {
                PartyFX.tap()
            }
            peeking = down
        })
        .modifier(WalkthroughTap { pinned.toggle() })
        .onChange(of: missionID) { _, _ in
            pinned = false
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showing ? (mission ?? "") : L("missions.card.hold"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            pinned.toggle()
        }
        .accessibilityIdentifier("missions-card")
    }

    private var cover: some View {
        VStack(spacing: 12) {
            StickerIcon(name: "Icon-eye-closed", size: 76)
            Text(L("missions.card.hold"))
                .font(Theme.rounded(22, .black))
                .hardShadow(2)
                .multilineTextAlignment(.center)
            Text(L("missions.card.hold.detail"))
                .font(Theme.rounded(14, .bold))
                .opacity(0.85)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 190)
        .background(
            LinearGradient(colors: [PartyGame.missions.accent, PartyGame.missions.accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Theme.ink, lineWidth: 3))
        .sticker(Theme.ink, radius: 26, depth: 5)
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                StickerIcon(name: "Icon-target", size: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("missions.card.target").uppercased())
                        .font(Theme.rounded(12, .black))
                        .opacity(0.6)
                    Text(target ?? "")
                        .font(Theme.rounded(24, .black))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
            }
            Text(mission ?? "")
                .font(Theme.rounded(22, .black))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("missions-text")
        }
        .foregroundStyle(Theme.ink)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
        .sticker(Theme.paper, radius: 26, depth: 5)
    }
}

/// In the screenshot walkthrough a tap opens and closes the card, since it can't hold and
/// photograph at once. Everywhere else the card only opens while held.
private struct WalkthroughTap: ViewModifier {
    let action: () -> Void

    func body(content: Content) -> some View {
        if AppModel.isUITest {
            content.onTapGesture(perform: action)
        } else {
            content
        }
    }
}

/// The game clock, in minutes and seconds.
private struct MissionsClock: View {
    let end: Date
    let total: Int

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let left = MissionsScreen.secondsLeft(until: end, at: timeline.date)
            let share = min(1, Double(left) / Double(max(1, total)))
            HStack(spacing: 10) {
                Glyph("timer", size: 19)
                Text(L("missions.clock", ["time": MissionsScreen.clockText(left)]))
                    .font(Theme.rounded(17, .black))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                GeometryReader { box in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.surface2)
                        Capsule()
                            .fill(left < 60 ? Theme.danger : PartyGame.missions.accent2)
                            .frame(width: box.size.width * share)
                    }
                }
                .frame(height: 14)
                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
            }
        }
        .foregroundStyle(.white)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("missions-clock")
    }
}

/// One line of the feed: who got whom, or who busted whom, and the mission itself.
private struct ReportRow: View {
    let report: MissionsRules.Report

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            StickerIcon(name: report.busted ? "Icon-stamp-strike" : "Icon-check-seal", size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(L(report.busted ? "missions.feed.busted" : "missions.feed.done", ["agent": report.agent, "target": report.target]))
                    .font(Theme.rounded(16, .black))
                    .fixedSize(horizontal: false, vertical: true)
                Text(report.mission)
                    .font(Theme.rounded(14, .bold))
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(12)
        .sticker(report.busted ? Theme.surface2 : PartyGame.missions.accent, radius: 18, depth: 3, line: 2.5)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("missions-report")
    }
}
