import SwiftUI

// Short Fuse: a word game for two on one phone. A secret word is spelled out in blank tiles.
// Take turns picking a letter. A right letter scores and earns another go. A wrong one burns
// the fuse and passes the turn. Finish the word for a bonus, or burn the fuse out and hand
// the bonus to the other player.

// MARK: The rules

struct FuseRound: Equatable {
    /// How many wrong letters a word can take.
    static let fuse = 6
    /// For finishing the word, or for the other player when the fuse runs out.
    static let bonus = 3

    let word: String
    /// What the word is, like "Animals". Shown above the tiles.
    let kind: String
    /// Every letter picked so far, in order.
    private(set) var tried: [Character] = []
    private(set) var misses = 0

    init(word: String, kind: String) {
        self.word = word
        self.kind = kind
    }

    /// The word as tiles, in capitals. Spaces are kept so it can be split into words.
    var letters: [Character] {
        Array(word.uppercased())
    }

    func isShown(_ tile: Character) -> Bool {
        !tile.isLetter || tried.contains(tile)
    }

    var isSolved: Bool {
        letters.allSatisfy { isShown($0) }
    }

    var isBurned: Bool { misses >= FuseRound.fuse }
    var isOver: Bool { isSolved || isBurned }
    var left: Int { max(0, FuseRound.fuse - misses) }

    func count(_ letter: Character) -> Int {
        letters.filter { $0 == letter }.count
    }

    /// The capital for a key, or nil for anything that is not a plain letter.
    static func key(_ letter: Character) -> Character? {
        guard letter.isASCII, letter.isLetter else { return nil }
        return Character(String(letter).uppercased())
    }

    /// Picks a letter. Returns how many tiles it turned over (none is a miss), or nil if it
    /// was already picked or the word is finished.
    @discardableResult
    mutating func guess(_ letter: Character) -> Int? {
        guard !isOver, let key = FuseRound.key(letter), !tried.contains(key) else { return nil }
        tried.append(key)
        let found = count(key)
        if found == 0 {
            misses += 1
        }
        return found
    }

    /// A word that fits on the tiles: plain letters, at most three words of ten letters each.
    static func isPlayable(_ word: String) -> Bool {
        let parts = word.split(separator: " ")
        guard !parts.isEmpty, parts.count <= 3 else { return false }
        guard parts.allSatisfy({ $0.count <= 10 }) else { return false }
        guard word.allSatisfy({ $0 == " " || ($0.isASCII && $0.isLetter) }) else { return false }
        let letters = word.filter { $0.isLetter }
        return letters.count >= 4 && letters.count <= 18 && Set(letters.uppercased()).count >= 3
    }
}

// MARK: The game on screen

@Observable
final class FuseGame {
    enum Phase: Equatable {
        case playing
        /// A word just ended: how it went, and a button for the next one.
        case between
        case over
    }

    /// The last letter picked.
    struct Pick: Equatable {
        let letter: Character
        let found: Int
        let by: Int
    }

    /// The walkthrough always gets the same words.
    static let quickWords = ["Zebra", "Taco", "Pilot", "Lemon", "Castle"]

    let names: [String]
    /// How many words make a game. A level score plays one more.
    let rounds: Int
    private(set) var round: FuseRound
    private(set) var number = 1
    private(set) var scores = [0, 0]
    private(set) var turn = 0
    private(set) var phase = Phase.playing
    private(set) var last: Pick?
    /// Who got the bonus for the word that just ended.
    private(set) var bonusTo: Int?
    @ObservationIgnored private var starter = 0
    @ObservationIgnored private let next: () -> FuseRound

    init(names: [String], quick: Bool = AppModel.isUITest, words: (() -> FuseRound)? = nil) {
        self.names = names
        rounds = quick ? 2 : 3
        let source = words ?? FuseGame.source(quick: quick)
        next = source
        round = source()
    }

    /// Where the words come from: the app's word decks, never the same word twice in a night.
    private static func source(quick: Bool) -> () -> FuseRound {
        var used: Set<String> = []
        var dealt = 0
        return {
            if quick {
                let word = FuseGame.quickWords[dealt % FuseGame.quickWords.count]
                dealt += 1
                return FuseRound(word: word, kind: YesNoKind.random.title)
            }
            let kinds = YesNoKind.allCases.filter { $0.deck != nil }
            let kind = kinds.randomElement() ?? .animals
            var list: [String] = []
            if let deck = kind.deck {
                list = ContentStore.shared.deck(deck)?.cards.map { $0.text } ?? []
            }
            list = (list + kind.spares).filter { FuseRound.isPlayable($0) }
            let fresh = list.filter { !used.contains($0) }
            let word = (fresh.isEmpty ? list : fresh).randomElement() ?? "Elephant"
            used.insert(word)
            return FuseRound(word: word, kind: kind.title)
        }
    }

    /// True once the planned words are done and the score was level.
    var isTiebreak: Bool { number > rounds }

    var winner: Int? {
        guard phase == .over, scores[0] != scores[1] else { return nil }
        return scores[0] > scores[1] ? 0 : 1
    }

    var loser: Int? { winner.map { 1 - $0 } }

    /// True when the button after this word ends the game.
    var isLastWord: Bool {
        number >= rounds && scores[0] != scores[1]
    }

    func guess(_ letter: Character) {
        guard phase == .playing, let key = FuseRound.key(letter), let found = round.guess(key) else { return }
        let by = turn
        last = Pick(letter: key, found: found, by: by)
        scores[by] += found
        if round.isSolved {
            scores[by] += FuseRound.bonus
            bonusTo = by
            phase = .between
            PartyFX.play(.reveal)
        } else if round.isBurned {
            scores[1 - by] += FuseRound.bonus
            bonusTo = 1 - by
            phase = .between
            PartyFX.play(.lose)
        } else if found == 0 {
            turn = 1 - turn
            PartyFX.play(.twist)
        } else {
            PartyFX.play(.strike)
        }
    }

    /// On from a finished word: the next one, or the end.
    func advance() {
        guard phase == .between else { return }
        if isLastWord {
            phase = .over
            PartyFX.play(.win)
            return
        }
        number += 1
        starter = 1 - starter
        turn = starter
        round = next()
        last = nil
        bonusTo = nil
        phase = .playing
    }

    func rematch() {
        scores = [0, 0]
        number = 1
        starter = loser ?? (1 - starter)
        turn = starter
        round = next()
        last = nil
        bonusTo = nil
        phase = .playing
    }

    /// Leaving the game. Nothing here runs on a timer, so there is nothing to stop.
    func stop() {}

    var nightResult: NightResult? {
        guard let winner = winner, let loser = loser else { return nil }
        return NightResult(game: "fuse", players: names, winners: [names[winner]], losers: [names[loser]])
    }
}

// MARK: Screen

struct ShortFuseView: View {
    @Environment(AppModel.self) private var model
    let game: FuseGame
    @State private var asking = false

    private static let keys = ["ABCDEFG", "HIJKLMN", "OPQRSTU", "VWXYZ"]

    var body: some View {
        Group {
            if game.phase == .over, let winner = game.winner, let loser = game.loser {
                DuoOver(
                    game: .fuse,
                    title: L("fuse.over.title", ["name": game.names[winner]]),
                    detail: L("fuse.over.detail", [
                        "a": String(game.scores[winner]),
                        "b": String(game.scores[loser]),
                        "name": game.names[loser]
                    ]),
                    loser: game.names[loser],
                    night: game.nightResult,
                    again: { game.rematch() }
                )
            } else {
                table
            }
        }
        .duoStage()
        .onAppear {
            Feedback.keepAwake(true)
        }
        .onDisappear {
            Feedback.keepAwake(false)
        }
        .confirmationDialog(L("duo.quit.title"), isPresented: $asking, titleVisibility: .visible) {
            Button(L("faceoff.quit.yes"), role: .destructive) {
                model.endDuo()
            }
            Button(L("faceoff.quit.no"), role: .cancel) {}
        }
    }

    private var table: some View {
        VStack(spacing: 12) {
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
                .accessibilityIdentifier("fuse-quit")
                StickerIcon(name: HomeGame.fuse.icon, size: 44)
                Text(HomeGame.fuse.title)
                    .font(Theme.rounded(22, .black))
                    .hardShadow(2)
                Spacer(minLength: 0)
                Text(game.isTiebreak ? L("fuse.tiebreak") : L("fuse.round", ["n": String(game.number), "total": String(game.rounds)]))
                    .font(Theme.rounded(13, .heavy))
                    .foregroundStyle(Theme.muted)
            }
            HStack(spacing: 10) {
                chip(0)
                chip(1)
            }
            Text(status)
                .font(Theme.rounded(20, .black))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .hardShadow(2)
                .frame(maxWidth: .infinity, minHeight: 30)
                .accessibilityIdentifier("fuse-status")
            fuse
            tiles
            if game.phase == .between {
                Button(nextLabel) {
                    model.tap()
                    game.advance()
                }
                .buttonStyle(BigButtonStyle.color(HomeGame.fuse.accent))
                .accessibilityIdentifier("fuse-next")
                .padding(.top, 6)
            } else {
                keyboard
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .animation(.easeInOut(duration: 0.2), value: game.phase)
    }

    private var nextLabel: String {
        if game.isLastWord { return L("fuse.finish") }
        if game.number >= game.rounds { return L("fuse.next.tie") }
        return L("fuse.next")
    }

    private var status: String {
        if game.phase == .between, let to = game.bonusTo {
            let key = game.round.isSolved ? "fuse.solved" : "fuse.burned"
            return L(key, ["name": game.names[to], "n": String(FuseRound.bonus)])
        }
        let name = game.names[game.turn]
        guard let pick = game.last else { return L("fuse.turn", ["name": name]) }
        if pick.found == 0 { return L("fuse.miss", ["letter": String(pick.letter), "name": name]) }
        if pick.found == 1 { return L("fuse.hit.one", ["name": name]) }
        return L("fuse.hit", ["n": String(pick.found), "name": name])
    }

    /// A player's name, color and points. The one whose turn it is lights up.
    private func chip(_ side: Int) -> some View {
        let active = game.turn == side && game.phase == .playing
        return HStack(spacing: 8) {
            Circle()
                .fill(FaceOffLook.colors[side])
                .frame(width: 22, height: 22)
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2.5))
            Text(game.names[side])
                .font(Theme.rounded(17, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(String(game.scores[side]))
                .font(Theme.rounded(17, .black))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(minWidth: 30, minHeight: 28)
                .background(Theme.ink.opacity(0.75), in: Capsule())
                .accessibilityIdentifier("fuse-score-\(side)")
        }
        .foregroundStyle(active ? Theme.ink : .white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
        .sticker(active ? Theme.gold : Theme.surface2, radius: 16, depth: active ? 4 : 2, line: 2.5)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: active)
    }

    /// The fuse: one length for every miss the word can still take, burning down toward the bomb.
    private var fuse: some View {
        HStack(spacing: 6) {
            ForEach(0..<FuseRound.fuse, id: \.self) { index in
                let burned = index < game.round.misses
                Capsule()
                    .fill(burned ? Theme.ink.opacity(0.6) : Theme.gold)
                    .frame(height: 10)
                    .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
            }
            StickerIcon(name: game.round.isBurned ? "Icon-flame" : "Icon-chaos", size: 40)
        }
        .padding(.horizontal, 4)
        .animation(.easeInOut(duration: 0.25), value: game.round.misses)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L(game.round.left == 1 ? "fuse.left.one" : "fuse.left", ["n": String(game.round.left)]))
    }

    /// The word, one line for each word in it. Blank until a letter is found.
    private var tiles: some View {
        let words = game.round.letters.split(separator: " ").map { Array($0) }
        let longest = max(4, words.map { $0.count }.max() ?? 4)
        let size = min(38, ((300 - 4 * CGFloat(longest - 1)) / CGFloat(longest)).rounded(.down))
        return VStack(spacing: 8) {
            Text(game.round.kind.uppercased())
                .font(Theme.rounded(13, .black))
                .foregroundStyle(Theme.muted)
            ForEach(0..<words.count, id: \.self) { line in
                HStack(spacing: 4) {
                    ForEach(0..<words[line].count, id: \.self) { index in
                        tile(words[line][index], size: size)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .sticker(Theme.surface, radius: 22, depth: 5)
        .padding(.bottom, 5)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("fuse-word")
        .accessibilityLabel(spoken)
    }

    /// The word as it stands, for VoiceOver and the tests: found letters, blanks for the rest.
    private var spoken: String {
        let over = game.phase != .playing
        return String(game.round.letters.map { over || game.round.isShown($0) ? $0 : "_" })
    }

    private func tile(_ letter: Character, size: CGFloat) -> some View {
        let shown = game.round.isShown(letter)
        // Once the word is over the letters nobody found are filled in, in red.
        let given = !shown && game.phase != .playing
        return Text(shown || given ? String(letter) : " ")
            .font(Theme.rounded(size * 0.62, .black))
            .foregroundStyle(given ? Theme.danger : Theme.ink)
            .frame(width: size, height: size * 1.18)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(shown || given ? Theme.paper : Color.white.opacity(0.18))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Theme.ink, lineWidth: 2)
            )
    }

    private var keyboard: some View {
        VStack(spacing: 7) {
            ForEach(ShortFuseView.keys, id: \.self) { row in
                HStack(spacing: 7) {
                    ForEach(Array(row), id: \.self) { letter in
                        key(letter)
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    private func key(_ letter: Character) -> some View {
        let tried = game.round.tried.contains(letter)
        let hit = tried && game.round.count(letter) > 0
        let fill: Color = tried ? (hit ? Theme.success.opacity(0.55) : Theme.danger.opacity(0.45)) : Theme.surface2
        return Button {
            game.guess(letter)
        } label: {
            Text(String(letter))
                .font(Theme.rounded(19, .black))
                .foregroundStyle(tried ? Color.white.opacity(0.55) : .white)
                .frame(maxWidth: 46)
                .frame(height: 44)
                .sticker(fill, radius: 11, depth: tried ? 1 : 3, line: 2)
                .padding(.bottom, 3)
        }
        .buttonStyle(.plain)
        .disabled(tried)
        .accessibilityIdentifier("fuse-key-\(letter)")
    }
}
