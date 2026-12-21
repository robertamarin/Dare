import SwiftUI

// The end of a night in a room: tonight's points on the lobby's board, and the ending the host
// starts when everyone is done. Hidden bonus awards come first, one drumroll each, and they can
// change who wins. Then the podium, third place up, on every phone at the same moment.

/// One player's line on tonight's board.
struct NightLine: Codable, Equatable, Identifiable {
    let name: String
    let points: Int
    let won: Int
    let played: Int
    var id: String { name }
}

extension NightStats {
    /// A win is worth this much.
    static let winPoints = 3
    /// Finishing without coming last still earns something, so everyone stays in it.
    static let stayPoints = 1

    static func points(_ player: NightPlayer) -> Int {
        player.won * winPoints + max(0, player.played - player.won - player.lost) * stayPoints
    }

    /// Tonight's board, best first. Ties go to more wins, then to whoever showed up first.
    var standings: [NightLine] {
        players
            .map { NightLine(name: $0.name, points: NightStats.points($0), won: $0.won, played: $0.played) }
            .enumerated()
            .sorted { first, second in
                if first.element.points != second.element.points { return first.element.points > second.element.points }
                if first.element.won != second.element.won { return first.element.won > second.element.won }
                return first.offset < second.offset
            }
            .map(\.element)
    }
}

/// Everything the ending shows. The host makes it once and sends the same one to every phone.
struct NightFinale: Codable, Equatable {
    /// A hidden award that comes out at the end and is worth points.
    struct Bonus: Codable, Equatable, Identifiable {
        let kind: String
        let name: String
        let title: String
        let unit: String
        let line: String
        var id: String { kind + "|" + name }
        var icon: String { NightAward.Kind(rawValue: kind)?.icon ?? "Icon-trophy" }
    }

    struct Place: Codable, Equatable, Identifiable {
        /// 1 for the winner. Tied players share a place.
        let place: Int
        let name: String
        /// Points from the games.
        let points: Int
        /// Points from the bonus awards.
        let bonus: Int
        var total: Int { points + bonus }
        var id: String { name }
    }

    let bonuses: [Bonus]
    let places: [Place]
    let games: Int
    let date: Date
    /// True for a phone that came in after it started: straight to who won.
    var ready = false

    static let bonusPoints = 3
    /// The most bonus awards in one ending. More and it drags.
    static let most = 3

    var winners: [String] { places.filter { $0.place == 1 }.map(\.name) }

    /// The bonus awards changed who is on top.
    var flipped: Bool {
        let best = places.map(\.points).max() ?? 0
        let before = Set(places.filter { $0.points == best }.map(\.name))
        return Set(winners).isDisjoint(with: before)
    }

    /// Nil until somebody has finished a game together.
    static func make(_ night: NightStats, filmed: [String: Int] = [:]) -> NightFinale? {
        guard night.games > 0, night.players.count > 1 else { return nil }
        let bonuses = draw(night, filmed: filmed)
        var extra: [String: Int] = [:]
        for bonus in bonuses {
            extra[bonus.name, default: 0] += bonusPoints
        }
        let totals = night.standings
            .map { (line: $0, total: $0.points + (extra[$0.name] ?? 0)) }
            .enumerated()
            .sorted { $0.element.total != $1.element.total ? $0.element.total > $1.element.total : $0.offset < $1.offset }
            .map(\.element)
        let places = totals.map { item in
            Place(
                place: 1 + totals.filter { $0.total > item.total }.count,
                name: item.line.name,
                points: item.line.points,
                bonus: extra[item.line.name] ?? 0
            )
        }
        return NightFinale(bonuses: bonuses, places: places, games: night.games, date: night.started)
    }

    /// Picks the bonus awards: things that really happened tonight, a different person each.
    /// Nights with little to go on fill up with the awards anybody can win.
    private static func draw(_ night: NightStats, filmed: [String: Int]) -> [Bonus] {
        var bonuses: [Bonus] = []
        var had = Set<String>()
        var lines = Set<String>()

        func give(_ kind: NightAward.Kind, _ player: NightPlayer) {
            let shown = NightAwards.score(kind, player, filmed: filmed[player.name] ?? 0).shown
            let award = NightAwards.award(kind, name: player.name, count: shown, avoiding: lines)
            bonuses.append(Bonus(kind: kind.rawValue, name: award.name, title: award.title, unit: award.unit, line: award.line))
            had.insert(player.name)
            lines.insert(award.line)
        }

        // Most wins already has its points, so it is never a bonus.
        let earned = NightAward.Kind.allCases.filter { $0 != .mvp && !$0.isFallback }.shuffled()
        for kind in earned where bonuses.count < most {
            let ranks = night.players.map { NightAwards.score(kind, $0, filmed: filmed[$0.name] ?? 0).rank }
            guard let top = ranks.max(), top > 0 else { continue }
            let leaders = night.players.indices.filter { ranks[$0] == top }.map { night.players[$0] }
            guard let pick = leaders.filter({ !had.contains($0.name) }).randomElement() else { continue }
            give(kind, pick)
        }
        for kind in NightAward.Kind.fallbacks.shuffled() where bonuses.count < 2 {
            guard let pick = night.players.filter({ !had.contains($0.name) }).randomElement() else { break }
            give(kind, pick)
        }
        return bonuses
    }
}

// MARK: The lobby

/// Tonight's points in the room, on every phone's lobby. The host ends the night from here.
struct TonightCard: View {
    @Environment(AppModel.self) private var model
    let room: PartyRoom
    /// Everyone, not just the top of the board.
    @State private var all = false
    @State private var confirm = false

    private static let short = 5

    var body: some View {
        let me = room.name(room.mode == .host ? 0 : room.mySeat)
        let lines = room.tonight
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                StickerIcon(name: "Icon-trophy", size: 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("tonight.title"))
                        .font(Theme.rounded(20, .black))
                    Text(L("tonight.detail", ["win": String(NightStats.winPoints)]))
                        .font(Theme.rounded(12.5, .semibold))
                        .opacity(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            ForEach(Array(lines.enumerated()), id: \.element.id) { item in
                if all || item.offset < TonightCard.short || item.element.name == me {
                    line(item.element, place: 1 + lines.filter { $0.points > item.element.points }.count, mine: item.element.name == me)
                }
            }
            if lines.count > TonightCard.short {
                Button {
                    model.tap()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        all.toggle()
                    }
                } label: {
                    Text(L(all ? "tonight.less" : "tonight.all", ["n": String(lines.count)]))
                        .font(Theme.rounded(14, .black))
                        .foregroundStyle(Theme.gold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tonight-all")
            }
            if room.mode == .host {
                Button {
                    model.tap()
                    confirm = true
                } label: {
                    Label(L("tonight.end"), glyph: "trophy")
                }
                .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.gold), foreground: Theme.ink))
                .accessibilityIdentifier("end-night")
            } else {
                PartyNote(L("tonight.guest", ["name": room.name(0)]))
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(Theme.surface, radius: 24, depth: 5)
        .padding(.bottom, 5)
        .confirmationDialog(L("tonight.confirm"), isPresented: $confirm, titleVisibility: .visible) {
            Button(L("tonight.confirm.yes")) {
                model.endNight()
            }
            Button(L("tonight.confirm.no"), role: .cancel) {}
        }
    }

    private func line(_ line: NightLine, place: Int, mine: Bool) -> some View {
        HStack(spacing: 10) {
            Text(String(place))
                .font(Theme.rounded(15, .black))
                .monospacedDigit()
                .frame(minWidth: 22)
                .opacity(0.7)
            Text(line.name)
                .font(Theme.rounded(16, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 6)
            Text(String(line.points))
                .font(Theme.rounded(18, .black))
                .monospacedDigit()
        }
        .foregroundStyle(mine ? Theme.ink : .white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(mine ? Theme.gold : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: The ending

/// The ceremony. It runs by itself, so every phone (and the TV) shows the same thing at once.
struct NightFinaleView: View {
    @Environment(\.partyOnTV) private var onTV
    let finale: NightFinale
    /// The name on this phone, to say how it did. Empty on the TV.
    var me = ""
    var isHost = false
    var onHype: (() -> Void)?
    var onDone: (() -> Void)?

    enum Step: Equatable {
        case intro
        case bonus(Int)
        /// The podium with this many of its places still covered, from the winner down.
        case podium(Int)
    }

    @State private var step: Step = .intro
    @State private var fired = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                switch step {
                case .intro:
                    intro
                case let .bonus(index):
                    if finale.bonuses.indices.contains(index) {
                        BonusReveal(bonus: finale.bonuses[index], number: index + 1, of: finale.bonuses.count, quiet: onTV)
                            .id(index)
                            .transition(.asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .leading).combined(with: .opacity)
                            ))
                    }
                case let .podium(covered):
                    podium(covered: covered)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !onTV, let onHype = onHype {
                HypeButton(action: onHype)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Theme.backgroundDeep.opacity(0.9).ignoresSafeArea())
            }
        }
        .task(id: finale) {
            await run()
        }
    }

    // MARK: Running it

    private var openPlaces: Int { min(3, finale.places.count) }

    @MainActor
    private func run() async {
        fired = false
        if finale.ready {
            step = .podium(0)
            return
        }
        step = .intro
        play(.reveal)
        guard await rest(3.4, quick: 1.2) else { return }
        for index in finale.bonuses.indices {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                step = .bonus(index)
            }
            guard await rest(BonusReveal.hush + 3.6, quick: 1.6) else { return }
        }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            step = .podium(openPlaces)
        }
        guard await rest(1.4, quick: 0.3) else { return }
        for covered in stride(from: openPlaces - 1, through: 0, by: -1) {
            if covered == 0 {
                // One last drumroll before the winner.
                if !onTV { PartyFX.sound("drumroll") }
                await rumble(1.9)
                if Task.isCancelled { return }
            }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) {
                step = .podium(covered)
            }
            if covered == 0 {
                fired = true
                play(.win)
                if !onTV { PartyFX.sound("applause") }
            } else {
                play(.land)
                guard await rest(1.8, quick: 0.3) else { return }
            }
        }
    }

    /// Waits, and says whether the ending is still on screen.
    private func rest(_ seconds: Double, quick: Double) async -> Bool {
        try? await Task.sleep(nanoseconds: UInt64((PartyFX.slow ? seconds : quick) * 1_000_000_000))
        return !Task.isCancelled
    }

    /// The phone shakes harder and harder under a drumroll.
    private func rumble(_ seconds: Double) async {
        if onTV {
            _ = await rest(seconds, quick: 0.2)
        } else {
            await PartyFX.rumble(seconds)
        }
    }

    private func play(_ moment: PartyFX.Moment) {
        if !onTV {
            PartyFX.play(moment)
        }
    }

    // MARK: Screens

    private var intro: some View {
        VStack(spacing: 16) {
            StickerIcon(name: "Icon-trophy", size: 150)
                .partyPop()
            Text(L("finale.kicker", ["n": String(finale.games)]))
                .font(Theme.rounded(15, .black))
                .foregroundStyle(Theme.gold)
            Text(L("finale.title"))
                .font(Theme.rounded(42, .black))
                .hardShadow(4)
                .multilineTextAlignment(.center)
                .partyPop(delay: 0.3, slam: true)
            if !finale.bonuses.isEmpty {
                Text(L("finale.tease", ["n": String(finale.bonuses.count), "points": String(NightFinale.bonusPoints)]))
                    .font(Theme.rounded(18, .heavy))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .partyPop(delay: 1.1)
            }
        }
        .padding(.top, 60)
        .accessibilityIdentifier("finale-intro")
    }

    @ViewBuilder
    private func podium(covered: Int) -> some View {
        let done = covered == 0
        VStack(spacing: 6) {
            Text(L(done ? "finale.winner.kicker" : "finale.podium"))
                .font(Theme.rounded(15, .black))
                .foregroundStyle(Theme.gold)
            Text(done ? headline : " ")
                .font(Theme.rounded(36, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .scaleEffect(done ? 1 : 0.4)
                .opacity(done ? 1 : 0)
                .accessibilityIdentifier("finale-winner")
            if done && finale.flipped {
                Text(L("finale.flipped"))
                    .font(Theme.rounded(14, .black))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .stickerCapsule(Theme.gold)
                    .partyPop(delay: 0.5)
            }
        }
        .padding(.top, 24)
        .overlay(alignment: .top) {
            if fired {
                ConfettiBurst(colors: [Theme.gold, Theme.pink, Theme.success, .white], count: 140)
                    .frame(height: 640)
                    .offset(y: -80)
            }
        }
        FinalePodium(places: Array(finale.places.prefix(3)), covered: covered)
        if done {
            results
                .transition(.opacity)
        }
    }

    private var headline: String {
        let names = finale.winners
        if names.count == 1 { return L("finale.winner", ["name": names[0]]) }
        if names.count > 3 { return L("finale.tie.many", ["n": String(names.count)]) }
        return L("finale.tie", ["names": PartyNames.list(names)])
    }

    @ViewBuilder
    private var results: some View {
        if let mine = finale.places.first(where: { $0.name == me }) {
            PartyPill(
                text: L("finale.you", ["place": String(mine.place), "n": String(finale.places.count), "points": String(mine.total)]),
                color: mine.place == 1 ? Theme.success : Theme.surface2
            )
        }
        if !finale.bonuses.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                PartySection(L("finale.bonuses"))
                ForEach(finale.bonuses) { bonus in
                    HStack(spacing: 10) {
                        StickerIcon(name: bonus.icon, size: 38)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(bonus.title)
                                .font(Theme.rounded(12.5, .black))
                                .foregroundStyle(Theme.gold)
                            Text(bonus.name)
                                .font(Theme.rounded(17, .black))
                        }
                        Spacer(minLength: 0)
                        Text("+" + String(NightFinale.bonusPoints))
                            .font(Theme.rounded(18, .black))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .sticker(Theme.surface2, radius: 16, depth: 3)
                    .padding(.bottom, 3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        VStack(alignment: .leading, spacing: 6) {
            PartySection(L("finale.everyone"))
            ForEach(finale.places) { place in
                PartyRow(
                    title: String(place.place) + ". " + place.name,
                    detail: place.bonus > 0 ? L("finale.withBonus", ["n": String(place.bonus)]) : "",
                    value: String(place.total),
                    highlight: place.name == me
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if !onTV {
            FinaleShare(finale: finale)
            if let onDone = onDone {
                Button(L(isHost ? "finale.done.host" : "finale.done")) {
                    PartyFX.tap()
                    onDone()
                }
                .buttonStyle(BigButtonStyle.plain)
                .accessibilityIdentifier("finale-done")
            }
        }
    }
}

/// One bonus award: what it is for, a drumroll, then whose it is.
private struct BonusReveal: View {
    let bonus: NightFinale.Bonus
    let number: Int
    let of: Int
    let quiet: Bool
    @State private var open = false

    /// How long the name stays hidden.
    static let hush = 2.4

    var body: some View {
        VStack(spacing: 14) {
            Text(L("finale.bonus", ["n": String(number), "of": String(of)]))
                .font(Theme.rounded(15, .black))
                .foregroundStyle(Theme.gold)
            StickerIcon(name: bonus.icon, size: 130)
                .partyPop()
            Text(bonus.title)
                .font(Theme.rounded(30, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !bonus.unit.isEmpty {
                Text(bonus.unit)
                    .font(Theme.rounded(14, .heavy))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .stickerCapsule(Theme.paper)
            }
            VStack(spacing: 8) {
                if open {
                    Text(bonus.name)
                        .font(Theme.rounded(40, .black))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(bonus.line)
                        .font(Theme.rounded(16, .bold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(L("finale.plus", ["n": String(NightFinale.bonusPoints)]))
                        .font(Theme.rounded(22, .black))
                } else {
                    Text("?")
                        .font(Theme.rounded(64, .black))
                        .phaseAnimator([false, true]) { content, up in
                            content.scaleEffect(up ? 1.15 : 0.95)
                        } animation: { _ in
                            .easeInOut(duration: 0.22)
                        }
                }
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 150)
            .padding(18)
            .sticker(open ? Theme.gold : Theme.paper, radius: 28, depth: 6)
            .padding(.bottom, 6)
        }
        .padding(.top, 30)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finale-bonus")
        .task {
            if quiet {
                try? await Task.sleep(nanoseconds: UInt64(BonusReveal.hush * 1_000_000_000))
            } else {
                PartyFX.sound("drumroll")
                await PartyFX.rumble(BonusReveal.hush)
            }
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) {
                open = true
            }
            if !quiet {
                PartyFX.play(.reveal)
            }
        }
    }
}

/// Second, first and third on their blocks. The first `covered` places are still a question mark.
private struct FinalePodium: View {
    let places: [NightFinale.Place]
    let covered: Int
    /// Drawn for a picture: smaller.
    var small = false

    /// Left to right: second, first, third.
    private var order: [Int] {
        [1, 0, 2].filter { places.indices.contains($0) }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: small ? 8 : 10) {
            ForEach(order, id: \.self) { index in
                block(index)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func block(_ index: Int) -> some View {
        let place = places[index]
        let shown = index >= covered
        let heights: [CGFloat] = small ? [92, 66, 48] : [150, 108, 78]
        let fills: [Color] = [Theme.gold, Theme.paper, Theme.pink]
        return VStack(spacing: 6) {
            if index == 0 {
                Glyph("crown", size: small ? 22 : 32)
                    .foregroundStyle(Theme.gold)
                    .opacity(shown ? 1 : 0)
            }
            Text(shown ? place.name : "?")
                .font(Theme.rounded(small ? 15 : 19, .black))
                .hardShadow(2)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .scaleEffect(shown ? 1 : 0.8)
            VStack(spacing: 0) {
                Text(String(place.place))
                    .font(Theme.rounded(small ? 28 : 40, .black))
                Text(shown ? L("finale.points", ["n": String(place.total)]) : " ")
                    .font(Theme.rounded(small ? 10 : 13, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .frame(height: heights[index])
            .sticker(fills[index], radius: small ? 14 : 18, depth: small ? 3 : 5)
        }
        .frame(maxWidth: small ? 100 : 130)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Hype

/// The button everyone mashes in the big moments. Every tap counts on every phone's meter.
struct HypeButton: View {
    let action: () -> Void
    @State private var bump = 0

    var body: some View {
        Button {
            bump += 1
            PartyFX.play(.strike)
            action()
        } label: {
            HStack(spacing: 10) {
                Glyph("flame", size: 22)
                Text(L("hype.button"))
                    .font(Theme.rounded(20, .black))
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .sticker(Theme.gold, radius: 20, depth: 5)
            .padding(.bottom, 5)
        }
        .buttonStyle(.plain)
        .phaseAnimator([1.0, 1.05, 1.0], trigger: bump) { content, size in
            content.scaleEffect(size)
        } animation: { _ in
            .spring(response: 0.12, dampingFraction: 0.5)
        }
        .accessibilityIdentifier("hype")
    }
}

/// The meter that fills while the room mashes, and the moment it tips over.
struct HypeLayer: View {
    let level: Int
    let bursts: Int
    /// The TV leaves the noise to the phones.
    var quiet = false
    @State private var wild = false
    @State private var shown = 0

    var body: some View {
        ZStack(alignment: .top) {
            if level > 0 && !wild {
                VStack(spacing: 4) {
                    Text(L("hype.meter"))
                        .font(Theme.rounded(12, .black))
                        .foregroundStyle(.white)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.ink.opacity(0.7))
                        Capsule()
                            .fill(LinearGradient(colors: [Theme.gold, Theme.pink], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 200 * CGFloat(level) / 100)
                    }
                    .frame(width: 200, height: 16)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Theme.ink, lineWidth: 2.5))
                }
                .padding(.top, 58)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            if wild {
                ConfettiBurst(colors: [Theme.gold, Theme.pink, Theme.success, .white], count: 150)
                    .frame(maxHeight: .infinity)
                Text(L("hype.full"))
                    .font(Theme.rounded(44, .black))
                    .foregroundStyle(.white)
                    .hardShadow(4)
                    .multilineTextAlignment(.center)
                    .rotationEffect(.degrees(-5))
                    .partyPop(slam: true)
                    .padding(.top, 180)
                    .padding(.horizontal, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: level)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            shown = bursts
        }
        .onChange(of: bursts) { _, now in
            guard now != shown else { return }
            shown = now
            wild = true
            if !quiet {
                PartyFX.play(.win)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
                guard shown == now else { return }
                withAnimation(.easeOut(duration: 0.3)) {
                    wild = false
                }
            }
        }
    }
}

// MARK: The picture

/// The picture of the night: the podium and the bonus awards, shaped for a story.
struct FinaleCard: View {
    let finale: NightFinale

    @MainActor
    static func render(_ finale: NightFinale) -> UIImage? {
        let renderer = ImageRenderer(content: FinaleCard(finale: finale))
        renderer.scale = 3
        return renderer.uiImage
    }

    var body: some View {
        VStack(spacing: 0) {
            Image("DareDaddy")
                .resizable()
                .scaledToFit()
                .frame(height: 40)
            Text(L("finale.card"))
                .font(Theme.rounded(28, .black))
                .hardShadow(3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 4)
            Text(finale.date.formatted(date: .long, time: .omitted))
                .font(Theme.rounded(12, .heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .stickerCapsule(Theme.gold, depth: 2, line: 2)
                .rotationEffect(.degrees(-3))
                .padding(.top, 4)
            Spacer(minLength: 8)
            FinalePodium(places: Array(finale.places.prefix(3)), covered: 0, small: true)
            Spacer(minLength: 10)
            VStack(spacing: 7) {
                ForEach(finale.bonuses) { bonus in
                    HStack(spacing: 10) {
                        StickerIcon(name: bonus.icon, size: 40)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(bonus.title.uppercased())
                                .font(Theme.rounded(10.5, .black))
                                .foregroundStyle(Theme.gold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(bonus.name)
                                .font(Theme.rounded(18, .black))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text(bonus.line)
                                .font(Theme.rounded(10.5, .semibold))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(2)
                                .minimumScaleFactor(0.75)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .sticker(Theme.surface2, radius: 15, depth: 3, line: 2.5)
                }
            }
            Spacer(minLength: 8)
            Text(L("awards.footer"))
                .font(Theme.rounded(12, .heavy))
                .foregroundStyle(Theme.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 20)
        .frame(width: NightAwardsCard.size.width, height: NightAwardsCard.size.height)
        .background(NightAwardsBackdrop())
        .clipped()
    }
}

/// The picture and the ways to keep it.
private struct FinaleShare: View {
    let finale: NightFinale
    @State private var image: UIImage?
    @State private var saver = PhotoSaver()
    /// Nil until Save is tapped, then whether it worked.
    @State private var saved: Bool?

    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    var body: some View {
        VStack(spacing: 12) {
            if let image = image {
                let picture = Image(uiImage: image)
                picture
                    .resizable()
                    .scaledToFit()
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Theme.ink, lineWidth: 3))
                    .frame(maxHeight: 380)
                    .accessibilityLabel(L("finale.card"))
                    .accessibilityIdentifier("finale-card")
                ShareLink(
                    item: picture,
                    subject: Text(L("finale.card")),
                    message: Text(L("finale.shareText")),
                    preview: SharePreview(L("finale.card"), image: picture)
                ) {
                    Label(L("finale.share"), glyph: "share")
                }
                .buttonStyle(BigButtonStyle(background: AnyShapeStyle(Theme.gold), foreground: Theme.ink))
                .accessibilityIdentifier("finale-share")
                Button {
                    PartyFX.tap()
                    saver.save(image) { worked in
                        saved = worked
                    }
                } label: {
                    Label(L(saved == true ? "awards.saved" : "awards.save"), glyph: saved == true ? "check" : "save")
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .disabled(saved == true)
                if saved == false {
                    PartyNote(L("awards.saveFailed"))
                }
            }
        }
        .padding(.top, 8)
        .onAppear {
            if image == nil {
                image = FinaleCard.render(finale)
            }
        }
    }
}
