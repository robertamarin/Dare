import SwiftUI

// Link Up: two teams, Sun and Moon, and a board of twenty words. Each team's captain sees
// which words belong to whom and gives a one-word clue and a number. Teammates flip words.
// The Gold word flips one of your words for free. The Devil word loses the game on the spot.

final class LinksRules: PartyRules {
    enum Team: Int, Codable {
        case sun = 0, moon = 1
        var other: Team { self == .sun ? .moon : .sun }
    }

    enum Tile: String, Codable {
        case sun, moon, plain, gold, devil

        static func of(_ team: Team) -> Tile {
            team == .sun ? .sun : .moon
        }
    }

    enum Phase: String, Codable {
        case teams, clue, guess, over
    }

    struct Card: Codable, Equatable, Identifiable {
        let index: Int
        let word: String
        /// What the word is. Only filled in once it is flipped, or for a captain.
        var tile: Tile?
        var flipped: Bool
        var id: Int { index }
    }

    struct Member: Codable, Equatable, Identifiable {
        let seat: Int
        let name: String
        let team: Team
        let captain: Bool
        var id: Int { seat }
    }

    struct View: Codable, Equatable {
        var phase: Phase
        var turn: Team
        var members: [Member]
        var cards: [Card]
        /// Words still to find: [Sun, Moon].
        var left: [Int]
        var clue: String?
        var count: Int
        var guessesLeft: Int
        var flippedThisTurn: Int
        var winner: Team?
        var devilHit: Bool
        var lastFlip: String?
        /// The word the Gold word flipped for free, until the next flip.
        var lastFree: String?
        /// One phone: the turn just changed and the table sees why before the phone goes to the captain.
        var handoff: Bool
        /// Players on the team whose turn it is who are here and may flip (everyone but the captain).
        var guessersHere: Int
        var waitingFor: [String]
        var games: [Int]
        // This seat only.
        var seat: Int
        var myTeam: Team?
        var captain: Bool
        var canClue: Bool
        var canGuess: Bool
    }

    enum Action: Codable, Equatable {
        case shuffle
        case start
        case clue(String, Int)
        case pick(Int)
        case endTurn
        case again
        case skipWaiting
        /// One phone: the table has seen how the turn ended. The phone goes to the next captain.
        case ready
    }

    /// Why a clue cannot be sent.
    enum ClueProblem: Equatable {
        case empty
        case long
        /// Too close to this word on the board.
        case close(String)
    }

    static let boardSize = 20
    static let maxClue = 24

    let game = PartyGame.links
    let players: [String]
    /// One phone passed around: turns pause on the table before the phone moves on.
    let onePhone: Bool
    private let words: [String]
    private(set) var teams: [Team]
    /// Index into each team's members of its captain.
    private var captainTurn = [0, 0]
    private(set) var phase = Phase.teams
    private(set) var turn = Team.sun
    private var starter = Team.sun
    private(set) var board: [String] = []
    private(set) var key: [Tile] = []
    private(set) var flipped: [Bool] = []
    private var clue: String?
    private var count = 0
    private(set) var guessesLeft = 0
    private var flippedThisTurn = 0
    private(set) var winner: Team?
    private var devilHit = false
    private var lastFlip: String?
    private var lastFree: String?
    private(set) var handoff = false
    private var wins = [0, 0]
    private var away: Set<Int> = []

    init?(players: [String], words: [String], onePhone: Bool = false) {
        let unique = Array(Set(words.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }))
        guard players.count >= PartyGame.links.minPlayers, unique.count >= LinksRules.boardSize else { return nil }
        self.players = players
        self.onePhone = onePhone
        self.words = unique
        self.teams = players.indices.map { $0 % 2 == 0 ? .sun : .moon }
        deal()
    }

    private var seats: Range<Int> { 0..<players.count }

    func members(of team: Team) -> [Int] {
        seats.filter { teams[$0] == team }
    }

    func captain(of team: Team) -> Int {
        let list = members(of: team)
        guard !list.isEmpty else { return 0 }
        return list[captainTurn[team.rawValue] % list.count]
    }

    /// Teammates of the team on turn who are here and may flip. The captain never flips.
    private var guessersHere: Int {
        members(of: turn).filter { $0 != captain(of: turn) && !away.contains($0) }.count
    }

    /// The team on turn never waits on a captain whose phone has gone: the next teammate takes over.
    private func skipAwayCaptain() {
        var tries = members(of: turn).count
        while tries > 0 && away.contains(captain(of: turn)) {
            captainTurn[turn.rawValue] += 1
            tries -= 1
        }
    }

    private func deal() {
        board = Array(words.shuffled().prefix(LinksRules.boardSize))
        var tiles = Array(repeating: Tile.of(starter), count: 7)
        tiles += Array(repeating: Tile.of(starter.other), count: 6)
        tiles += Array(repeating: Tile.plain, count: 5)
        tiles += [.gold, .devil]
        key = tiles.shuffled()
        flipped = Array(repeating: false, count: board.count)
        turn = starter
        clue = nil
        count = 0
        guessesLeft = 0
        flippedThisTurn = 0
        winner = nil
        devilHit = false
        lastFlip = nil
        lastFree = nil
        handoff = false
    }

    func left(_ team: Team) -> Int {
        key.indices.filter { key[$0] == Tile.of(team) && !flipped[$0] }.count
    }

    func isWaiting(for seat: Int) -> Bool {
        guard seats.contains(seat), !away.contains(seat) else { return false }
        return phase == .clue && !handoff && seat == captain(of: turn)
    }

    func setAway(_ seat: Int, _ isAway: Bool) {
        if isAway {
            away.insert(seat)
            if phase == .clue {
                skipAwayCaptain()
            }
        } else {
            away.remove(seat)
        }
    }

    private func canGuess(_ seat: Int) -> Bool {
        guard phase == .guess else { return false }
        if seat == PartySeat.table { return true }
        return seats.contains(seat) && teams[seat] == turn && seat != captain(of: turn)
    }

    func perform(_ data: Data, from seat: Int) {
        guard let action = PartyCoder.decode(Action.self, data) else { return }
        let host = PartySeat.isHost(seat)
        switch action {
        case .shuffle:
            guard host, phase == .teams else { return }
            // Shuffle while keeping the teams even.
            let order = Array(seats).shuffled()
            for (position, player) in order.enumerated() {
                teams[player] = position % 2 == 0 ? .sun : .moon
            }
            captainTurn = [0, 0]
        case .start:
            guard host, phase == .teams else { return }
            phase = .clue
            skipAwayCaptain()
        case let .clue(raw, number):
            guard phase == .clue, !handoff,
                  seat == captain(of: turn) || (seat == PartySeat.table && away.contains(captain(of: turn))) else { return }
            let word = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard LinksRules.isFair(word, board: board), (1...9).contains(number) else { return }
            clue = String(word.prefix(LinksRules.maxClue))
            count = number
            guessesLeft = number + 1
            flippedThisTurn = 0
            lastFlip = nil
            lastFree = nil
            phase = .guess
        case let .pick(index):
            guard canGuess(seat), board.indices.contains(index), !flipped[index] else { return }
            flip(index)
        case .endTurn:
            // The host may also skip a team that has nobody here to flip.
            guard phase == .guess, host || (canGuess(seat) && flippedThisTurn > 0) else { return }
            lastFlip = nil
            lastFree = nil
            passTurn()
        case .again:
            guard host, phase == .over else { return }
            starter = starter.other
            captainTurn[0] += 1
            captainTurn[1] += 1
            deal()
            // Back to the teams, so the group can shuffle before the next board.
            phase = .teams
        case .skipWaiting:
            // The captain's phone is gone, or they are stuck: the next teammate becomes captain.
            guard host, phase == .clue else { return }
            captainTurn[turn.rawValue] += 1
            skipAwayCaptain()
        case .ready:
            guard host, handoff else { return }
            handoff = false
        }
    }

    /// A clue is one word (or a short phrase) that is not on the board and not too close to a word on it.
    static func isFair(_ word: String, board: [String]) -> Bool {
        problem(with: word, board: board) == nil
    }

    /// What is wrong with a clue, if anything. Japan is fine next to Pan; Sun is not fine next to Sunflower.
    static func problem(with word: String, board: [String]) -> ClueProblem? {
        let cleaned = word.trimmingCharacters(in: .whitespacesAndNewlines)
        let mine = parts(cleaned)
        guard !mine.isEmpty else { return .empty }
        guard cleaned.count <= maxClue else { return .long }
        for tile in board {
            let theirs = parts(tile)
            if mine.contains(where: { part in theirs.contains { tooClose(part, $0) } }) {
                return .close(tile)
            }
        }
        return nil
    }

    /// The words in a clue or a tile, lowercased, split on spaces, hyphens and other marks.
    private static func parts(_ text: String) -> [String] {
        text.lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    /// The same word, a plural of it, or one starting with the other (when the shorter has three letters or more).
    private static func tooClose(_ one: String, _ two: String) -> Bool {
        if one == two || one == two + "s" || one == two + "es" || two == one + "s" || two == one + "es" {
            return true
        }
        return min(one.count, two.count) >= 3 && (one.hasPrefix(two) || two.hasPrefix(one))
    }

    private func flip(_ index: Int) {
        flipped[index] = true
        flippedThisTurn += 1
        lastFlip = board[index]
        lastFree = nil
        let tile = key[index]
        switch tile {
        case .devil:
            devilHit = true
            finish(turn.other)
        case .gold:
            // A free word for the team that found it, and the turn goes on.
            if let free = key.indices.filter({ key[$0] == Tile.of(turn) && !flipped[$0] }).randomElement() {
                flipped[free] = true
                lastFree = board[free]
            }
            if left(turn) == 0 {
                finish(turn)
            }
        case .plain:
            passTurn()
        default:
            if tile == Tile.of(turn) {
                if left(turn) == 0 {
                    finish(turn)
                    return
                }
                guessesLeft -= 1
                if guessesLeft <= 0 {
                    passTurn()
                }
            } else {
                if left(turn.other) == 0 {
                    finish(turn.other)
                } else {
                    passTurn()
                }
            }
        }
    }

    private func passTurn() {
        turn = turn.other
        clue = nil
        count = 0
        guessesLeft = 0
        flippedThisTurn = 0
        phase = .clue
        // On one phone the table sees how the turn ended before the phone goes to the captain.
        handoff = onePhone
        skipAwayCaptain()
    }

    private func finish(_ team: Team) {
        winner = team
        wins[team.rawValue] += 1
        handoff = false
        phase = .over
    }

    func viewData(for seat: Int) -> Data {
        PartyCoder.encode(view(for: seat))
    }

    func view(for seat: Int) -> View {
        let player = seats.contains(seat)
        let myTeam: Team? = player ? teams[seat] : nil
        let isCaptain = player && (seat == captain(of: .sun) || seat == captain(of: .moon))
        let showKey = isCaptain || phase == .over
        let cards = board.indices.map { index in
            Card(index: index, word: board[index], tile: showKey || flipped[index] ? key[index] : nil, flipped: flipped[index])
        }
        let list = seats.map { index in
            Member(seat: index, name: players[index], team: teams[index], captain: index == captain(of: teams[index]))
        }
        return View(
            phase: phase,
            turn: turn,
            members: list,
            cards: cards,
            left: [left(.sun), left(.moon)],
            clue: clue,
            count: count,
            guessesLeft: guessesLeft,
            flippedThisTurn: flippedThisTurn,
            winner: winner,
            devilHit: devilHit,
            lastFlip: lastFlip,
            lastFree: lastFree,
            handoff: handoff,
            guessersHere: guessersHere,
            waitingFor: seats.filter { isWaiting(for: $0) }.map { players[$0] },
            games: wins,
            seat: seat,
            myTeam: myTeam,
            captain: isCaptain,
            canClue: phase == .clue && !handoff && player && seat == captain(of: turn),
            canGuess: canGuess(seat)
        )
    }

    static func bot(_ view: View) -> Action? {
        if view.canClue {
            let options = ["Signal", "Spark", "Orbit", "Velvet", "Thunder", "Puzzle", "Lantern", "Breeze", "Marble"]
            let board = view.cards.map(\.word)
            guard let word = options.first(where: { isFair($0, board: board) }) else { return nil }
            return .clue(word, 2)
        }
        if view.canGuess {
            if view.flippedThisTurn > 0 && Int.random(in: 0..<3) == 0 {
                return .endTurn
            }
            return view.cards.filter { !$0.flipped }.randomElement().map { .pick($0.index) }
        }
        return nil
    }
}

// MARK: Screen

extension LinksRules.Team {
    var title: String { L(self == .sun ? "links.sun" : "links.moon") }
    var color: Color { self == .sun ? Color(hex: "#FF9F1C") : Color(hex: "#5B6CFF") }
    var symbol: String { self == .sun ? "sun" : "moon" }
}

struct LinksScreen: View {
    let view: LinksRules.View
    let ctx: PartyContext
    @Environment(\.partyOnTV) private var onTV
    /// On an iPad the board spreads out: five words to a row, bigger tiles and type.
    @Environment(\.padCanvas) private var pad
    @State private var clue = ""
    @State private var number = 2
    @State private var armed: Int?
    @FocusState private var typing: Bool

    private func send(_ action: LinksRules.Action) {
        ctx.send(PartyCoder.encode(action))
    }

    var body: some View {
        PartyPage(game: .links, kicker: kicker) {
            switch view.phase {
            case .teams: teams
            case .clue, .guess: board
            case .over: over
            }
        }
        .onChange(of: view.phase) { _, _ in
            armed = nil
        }
        .onChange(of: view.cards.filter(\.flipped).count) { before, now in
            guard now > before, let word = view.lastFlip,
                  let card = view.cards.first(where: { $0.word == word }) else { return }
            switch card.tile {
            case .devil: PartyFX.sound("boom"); PartyFX.warn()
            case .gold: PartyFX.sound("reveal"); PartyFX.cheer()
            case .plain: PartyFX.sound("skip")
            default: PartyFX.sound("ding"); PartyFX.tap()
            }
        }
        .partySuspense(view.phase == .over ? "over\(view.games.reduce(0, +))" : nil, game: .links, title: L("links.suspense"))
    }

    private var kicker: String {
        guard view.phase == .clue || view.phase == .guess else { return PartyGame.links.title }
        return L("links.turn", ["team": view.turn.title])
    }

    /// The captain of the team on turn.
    private var captainName: String {
        view.members.first { $0.team == view.turn && $0.captain }?.name ?? ""
    }

    /// Why the last turn ended, or what the Gold word just flipped.
    private var turnNote: String? {
        guard let word = view.lastFlip, let card = view.cards.first(where: { $0.word == word }),
              card.flipped, let tile = card.tile else { return nil }
        if view.phase == .guess {
            guard tile == .gold, let free = view.lastFree else { return nil }
            return L("links.note.gold", ["word": free])
        }
        guard view.phase == .clue else { return nil }
        if tile == .plain {
            return L("links.note.plain", ["word": word])
        }
        if tile == LinksRules.Tile.of(view.turn) {
            return L("links.note.theirs", ["word": word, "team": view.turn.title])
        }
        if tile == LinksRules.Tile.of(view.turn.other) {
            return L("links.note.used", ["word": word])
        }
        return nil
    }

    // MARK: Teams

    @ViewBuilder
    private var teams: some View {
        PartyHeadline(L("links.teams.title"), detail: L("links.teams.detail"))
        teamColumns
        if ctx.isHost {
            Button(L("links.start")) {
                send(.start)
            }
            .buttonStyle(BigButtonStyle.color(PartyGame.links.accent))
            .accessibilityIdentifier("links-start")
            Button(L("links.shuffle")) {
                send(.shuffle)
            }
            .buttonStyle(BigButtonStyle.plain)
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }

    private var teamColumns: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach([LinksRules.Team.sun, LinksRules.Team.moon], id: \.rawValue) { team in
                VStack(alignment: .leading, spacing: 8) {
                    Label(team.title, glyph: team.symbol)
                        .font(Theme.rounded(18, .black))
                    ForEach(view.members.filter { $0.team == team }) { member in
                        HStack(spacing: 6) {
                            Text(member.name)
                                .font(Theme.rounded(15, .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            if member.captain {
                                Text(L("links.captain"))
                                    .font(Theme.rounded(10, .black))
                                    .foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Theme.gold, in: Capsule())
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(14)
                .sticker(team.color, radius: 20, depth: 4)
                .padding(.bottom, 4)
            }
        }
    }

    // MARK: Board

    @ViewBuilder
    private var board: some View {
        scoreStrip
        if view.handoff {
            // One phone: the table sees how the turn ended, then hands the phone to the next captain.
            PartyBanner(
                title: L("links.handoff", ["team": view.turn.title]),
                detail: turnNote ?? "",
                color: view.turn.color,
                icon: PartyGame.links.icon
            )
            if ctx.isHost {
                Button(L("links.passTo", ["name": captainName])) {
                    send(.ready)
                }
                .buttonStyle(BigButtonStyle.color(view.turn.color))
                .accessibilityIdentifier("links-pass")
            }
        } else if let note = turnNote {
            PartyPill(text: note, color: Theme.surface2)
        }
        clueStrip
        if view.captain && view.phase != .over {
            keyLegend
        }
        grid
        if view.canClue {
            clueForm
        } else if view.phase == .clue && !view.handoff {
            let name = view.waitingFor.first ?? captainName
            PartyNote(name.isEmpty ? L("links.waitCaptain", ["team": view.turn.title]) : L("links.waitClue", ["name": name]))
            if ctx.isHost && !ctx.pass {
                // The captain's phone dropped, or they are stuck: someone else on the team gives the clue.
                Button(L("links.newCaptain")) {
                    send(.skipWaiting)
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("links-new-captain")
            }
        }
        if view.canGuess {
            PartyNote(armed == nil ? L("links.tapTwice") : L("links.tapAgain"))
            if view.flippedThisTurn > 0 {
                Button(L("links.endTurn")) {
                    send(.endTurn)
                }
                .buttonStyle(BigButtonStyle.plain)
                .accessibilityIdentifier("links-end-turn")
            }
        } else if view.phase == .guess, view.myTeam != nil {
            PartyNote(view.myTeam == view.turn ? L("links.youGave") : L("links.theirTurn", ["team": view.turn.title]))
        }
        if view.phase == .guess && view.guessersHere == 0 && ctx.isHost && !ctx.pass {
            // Nobody on this team may flip: the captain never flips, and everyone else has gone.
            PartyNote(L("links.nobodyHere", ["team": view.turn.title]))
            Button(L("links.skipTurn", ["team": view.turn.title])) {
                send(.endTurn)
            }
            .buttonStyle(BigButtonStyle.plainCompact)
            .accessibilityIdentifier("links-skip-turn")
        }
    }

    private var scoreStrip: some View {
        HStack(spacing: 10) {
            ForEach([LinksRules.Team.sun, LinksRules.Team.moon], id: \.rawValue) { team in
                HStack(spacing: 8) {
                    Glyph(team.symbol, size: 18)
                    Text(L("links.left", ["n": String(view.left[team.rawValue])]))
                        .font(Theme.rounded(15, .heavy))
                    Spacer(minLength: 0)
                    if view.myTeam == team {
                        Text(L("links.you"))
                            .font(Theme.rounded(10, .black))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white, in: Capsule())
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .sticker(team.color.opacity(view.turn == team ? 1 : 0.35), radius: 16, depth: view.turn == team ? 4 : 1)
                .padding(.bottom, 4)
            }
        }
    }

    @ViewBuilder
    private var clueStrip: some View {
        if let clue = view.clue {
            HStack(spacing: 10) {
                Text(clue.uppercased())
                    .font(Theme.rounded(24, .black))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityIdentifier("links-clue")
                Text(String(view.count))
                    .font(Theme.rounded(22, .black))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 38, height: 38)
                    .background(Theme.gold, in: Circle())
                Spacer(minLength: 0)
                Text(L("links.guessesLeft", ["n": String(view.guessesLeft)]))
                    .font(Theme.rounded(12, .heavy))
                    .opacity(0.8)
            }
            .padding(14)
            .sticker(view.turn.color, radius: 18, depth: 4)
            .padding(.bottom, 4)
        }
    }

    /// The captain's key: what each colored bar means.
    private var keyLegend: some View {
        FlowLayout(spacing: 8) {
            keySwatch(LinksRules.Team.sun.title, color: LinksRules.Team.sun.color)
            keySwatch(LinksRules.Team.moon.title, color: LinksRules.Team.moon.color)
            keySwatch(L("links.key.plain"), color: tileColor(.plain))
            keySwatch(L("links.key.gold"), color: tileColor(.gold), icon: "Icon-links-gold")
            keySwatch(L("links.key.devil"), color: tileColor(.devil), icon: "Icon-daredevil")
        }
    }

    private func keySwatch(_ text: String, color: Color, icon: String? = nil) -> some View {
        HStack(spacing: 6) {
            if let icon = icon {
                StickerIcon(name: icon, size: 16)
            }
            Capsule()
                .fill(color)
                .frame(width: 16, height: 6)
            Text(text)
                .font(Theme.rounded(12, .heavy))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .stickerCapsule(Theme.surface2)
        .padding(.bottom, 3)
    }

    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: pad != nil ? 10 : 7), count: pad != nil ? 5 : 4), spacing: pad != nil ? 12 : 9) {
            ForEach(view.cards) { card in
                tile(card)
            }
        }
    }

    private func tile(_ card: LinksRules.Card) -> some View {
        let isArmed = armed == card.index
        let fill: Color = card.flipped ? tileColor(card.tile) : isArmed ? Theme.gold : Theme.paper
        let keyHint = !card.flipped && card.tile != nil
        return Button {
            guard view.canGuess, !card.flipped else { return }
            if isArmed {
                armed = nil
                send(.pick(card.index))
            } else {
                model_tap()
                armed = card.index
            }
        } label: {
            VStack(spacing: 2) {
                if card.flipped, let tile = card.tile, tile == .gold || tile == .devil {
                    StickerIcon(name: tile == .gold ? "Icon-links-gold" : "Icon-daredevil", size: 22)
                } else if keyHint, let tile = card.tile, tile == .gold || tile == .devil {
                    // The captain's key: the Gold and Devil words get their icon, not just a bar.
                    StickerIcon(name: tile == .gold ? "Icon-links-gold" : "Icon-daredevil", size: 16)
                        .opacity(0.85)
                }
                Text(card.word)
                    .font(Theme.rounded(wordSize(card.word), .heavy))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.center)
                    .strikethrough(card.flipped && card.tile == .plain)
            }
            .foregroundStyle(card.flipped ? Color.white : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: pad != nil ? 76 : 58)
            .padding(.horizontal, 4)
            .background(
                StickerPlate(
                    shape: RoundedRectangle(cornerRadius: 14, style: .continuous),
                    fill: AnyShapeStyle(fill),
                    depth: card.flipped ? 1 : 3,
                    line: 2.5
                )
            )
            .overlay(alignment: .bottom) {
                if keyHint {
                    Capsule()
                        .fill(tileColor(card.tile))
                        .frame(height: 6)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                }
            }
            .padding(.bottom, 3)
            .rotation3DEffect(.degrees(card.flipped ? 360 : 0), axis: (x: 0, y: 1, z: 0))
            .scaleEffect(isArmed ? 1.06 : 1)
            .animation(.spring(response: 0.6, dampingFraction: 0.7), value: card.flipped)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isArmed)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(card.word)
        .accessibilityIdentifier("tile-\(card.index)")
    }

    private func model_tap() {
        PartyFX.tap()
    }

    /// Long words a little smaller, so they still fit their tile.
    private func wordSize(_ word: String) -> CGFloat {
        if pad != nil {
            return word.count > 8 ? 15 : 17
        }
        return word.count > 8 ? 12 : 13.5
    }

    private func tileColor(_ tile: LinksRules.Tile?) -> Color {
        switch tile {
        case .sun: return LinksRules.Team.sun.color
        case .moon: return LinksRules.Team.moon.color
        case .plain: return Color(hex: "#8B8AA8")
        case .gold: return Color(hex: "#E8B100")
        case .devil: return Theme.ink
        case nil: return Theme.paper
        }
    }

    private func sendClue() {
        guard LinksRules.isFair(clue, board: view.cards.map(\.word)) else { return }
        typing = false
        send(.clue(clue, number))
        clue = ""
    }

    private var clueForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("links.yourClue"))
                .font(Theme.rounded(17, .black))
            Text(L("links.yourClue.detail", ["team": view.turn.title]))
                .font(Theme.rounded(13, .semibold))
                .foregroundStyle(Theme.muted)
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { value in
                    Button {
                        number = value
                    } label: {
                        Text(String(value))
                            .font(Theme.rounded(18, .black))
                            .foregroundStyle(number == value ? Theme.ink : .white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .stickerCapsule(number == value ? Theme.gold : Theme.surface2)
                            .padding(.bottom, 3)
                    }
                    .buttonStyle(.plain)
                }
            }
            TextField("", text: $clue, prompt: Text(L("links.clue.placeholder")).foregroundColor(Theme.ink.opacity(0.4)))
                .font(Theme.rounded(20, .heavy))
                .foregroundStyle(Theme.ink)
                .tint(Theme.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.send)
                .onSubmit {
                    sendClue()
                }
                .focused($typing)
                .padding(14)
                .sticker(Theme.paper, radius: 16, depth: 3)
                .accessibilityIdentifier("links-clue-field")
                .onChange(of: clue) { _, value in
                    if value.count > LinksRules.maxClue {
                        clue = String(value.prefix(LinksRules.maxClue))
                    }
                }
            let problem = LinksRules.problem(with: clue, board: view.cards.map(\.word))
            if let problem = problem, problem != .empty {
                Text(clueError(problem))
                    .font(Theme.rounded(13, .bold))
                    .foregroundStyle(Theme.danger)
            }
            Button(L("links.clue.send", ["n": String(number)])) {
                sendClue()
            }
            .buttonStyle(problem == nil ? BigButtonStyle.color(view.turn.color) : BigButtonStyle.off)
            .disabled(problem != nil)
            .accessibilityIdentifier("links-send-clue")
        }
        .padding(16)
        .sticker(Theme.surface2, radius: 22, depth: 4)
        .padding(.bottom, 4)
    }

    private func clueError(_ problem: LinksRules.ClueProblem) -> String {
        switch problem {
        case .empty: return ""
        case .long: return L("links.clue.long", ["n": String(LinksRules.maxClue)])
        case let .close(word): return L("links.clue.close", ["word": word])
        }
    }

    // MARK: Over

    @ViewBuilder
    private var over: some View {
        let winner = view.winner ?? .sun
        PartyBanner(
            title: L("links.win", ["team": winner.title]),
            detail: view.devilHit ? L("links.win.devil", ["word": view.lastFlip ?? ""]) : L("links.win.detail"),
            color: winner.color,
            icon: PartyGame.links.icon
        )
        PartyPill(text: L("links.tally", ["sun": String(view.games[0]), "moon": String(view.games[1])]), color: Theme.surface2)
        grid
        if !onTV {
            NightAwardsButton(result: NightResult.links(view))
        }
        if ctx.isHost {
            PartyAgainButtons(ctx: ctx, accent: PartyGame.links.accent, again: PartyCoder.encode(LinksRules.Action.again))
        } else {
            PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
        }
    }
}
