import SwiftUI

// The screens around the party games: the room, joining one, the pass-the-phone curtain,
// and the pieces every game screen is built from.

extension PartyGame {
    var accent: Color {
        switch self {
        case .blend: return Color(hex: "#0D9488")
        case .night: return Color(hex: "#6D28D9")
        case .links: return Color(hex: "#EA580C")
        case .punch: return Color(hex: "#DB2777")
        case .whosaid: return Color(hex: "#0284C7")
        case .doodle: return Color(hex: "#C026D3")
        case .vibe: return Color(hex: "#16A34A")
        case .buzz: return Color(hex: "#D97706")
        case .fib: return Color(hex: "#4F46E5")
        case .fishbowl: return Color(hex: "#0891B2")
        }
    }

    var accent2: Color {
        switch self {
        case .blend: return Color(hex: "#A3E635")
        case .night: return Color(hex: "#F43F5E")
        case .links: return Color(hex: "#6366F1")
        case .punch: return Color(hex: "#FBBF24")
        case .whosaid: return Color(hex: "#F472B6")
        case .doodle: return Color(hex: "#FDE047")
        case .vibe: return Color(hex: "#F0ABFC")
        case .buzz: return Color(hex: "#38BDF8")
        case .fib: return Color(hex: "#FB7185")
        case .fishbowl: return Color(hex: "#FB923C")
        }
    }

    var players: String {
        L("party.players", ["min": String(minPlayers), "max": String(PartyGame.maxPlayers)])
    }
}

/// What a game screen needs to know about the phone it is on.
struct PartyContext {
    /// The seat this screen belongs to, or `PartySeat.table` for the shared screen.
    let seat: Int
    /// Shows the buttons that move the game on.
    let isHost: Bool
    /// One phone passed around.
    let pass: Bool
    let hostName: String
    /// What the loser has to do, if the group set it before the game.
    var stakes = ""
    let send: (Data) -> Void
}

/// A name to pick, in votes and night moves.
struct PartyChoice: Codable, Equatable, Identifiable {
    let seat: Int
    let name: String
    var id: Int { seat }
}

// MARK: Root

/// Everything while a room is open: the lobby, the game, the curtain, or a guest's status.
struct PartyRootView: View {
    @Environment(AppModel.self) private var model
    let room: PartyRoom
    /// Pass mode: the seat the phone was handed to.
    @State private var handed: Int?
    /// Pass mode: everyone has had their turn with the phone and it should go back in the middle.
    @State private var handBack = false
    @State private var confirmExit = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
        }
        .background {
            PartyBackdrop(game: room.game)
                .animation(.easeInOut(duration: 0.6), value: room.game)
        }
        .animation(.easeInOut(duration: 0.2), value: room.stage)
        .animation(.easeInOut(duration: 0.2), value: handed)
        .onAppear {
            Feedback.keepAwake(true)
        }
        .onDisappear {
            Feedback.keepAwake(false)
        }
        .onChange(of: room.waiting) { _, now in
            guard room.mode == .pass, let seat = handed, now.first != seat else { return }
            handed = nil
            if now.isEmpty {
                handBack = true
            }
        }
        .confirmationDialog(L("party.exit.title"), isPresented: $confirmExit, titleVisibility: .visible) {
            exitButtons
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                confirmExit = true
            } label: {
                Glyph("close", size: 18)
                    .frame(width: 40, height: 40)
                    .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(Theme.surface2), depth: 3, line: 2.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("party.exit"))
            .accessibilityIdentifier("party-exit")
            Spacer(minLength: 0)
            // Small and tidy: the stakes are a flame you tap to read, the room is just a head count.
            if !room.stakes.isEmpty {
                StakesBadge(text: room.stakes)
            }
            if room.mode != .pass && !room.roomName.isEmpty {
                let count = room.players.filter(\.connected).count
                HStack(spacing: 5) {
                    Glyph("people", size: 16)
                    Text(String(count))
                        .font(Theme.rounded(15, .black))
                        .monospacedDigit()
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .stickerCapsule(Theme.surface2)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("party.roomCount", ["n": String(count)]))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var exitButtons: some View {
        switch room.mode {
        case .pass:
            Button(L("party.exit.end"), role: .destructive) {
                model.endParty()
            }
        case .host:
            if room.isPlaying {
                Button(L("party.exit.lobby")) {
                    room.backToLobby()
                }
            }
            Button(L("party.exit.close"), role: .destructive) {
                model.endParty()
            }
        case .guest:
            Button(L("party.exit.leave"), role: .destructive) {
                model.endParty()
            }
        }
        Button(L("party.exit.cancel"), role: .cancel) {}
    }

    @ViewBuilder
    private var content: some View {
        switch room.mode {
        case .pass:
            passContent
        case .host:
            if room.stage == .lobby {
                PartyLobby(room: room)
            } else {
                gameView(seat: 0, host: true)
            }
        case .guest:
            guestContent
        }
    }

    @ViewBuilder
    private var passContent: some View {
        if let seat = room.waiting.first {
            if handed == seat {
                gameView(seat: seat, host: false)
            } else {
                PartyCurtain(
                    name: room.name(seat),
                    game: room.game,
                    step: room.stepTitle(for: seat),
                    onAway: { room.sitOut(seat) }
                ) {
                    model.tap()
                    model.playSound("whoosh")
                    handBack = false
                    handed = seat
                }
            }
        } else if handBack {
            PartyHandBack(game: room.game) {
                model.tap()
                handBack = false
            }
        } else {
            gameView(seat: PartySeat.table, host: true)
        }
    }

    @ViewBuilder
    private var guestContent: some View {
        switch room.stage {
        case .finding:
            PartyJoin(room: room)
        case .connecting:
            PartyStatus(icon: "Icon-radar", title: L("party.connecting"), detail: room.roomName, busy: true)
        case .lobby:
            PartyLobby(room: room)
        case .playing:
            gameView(seat: room.mySeat, host: false)
        case .watching:
            PartyStatus(icon: "Icon-hourglass", title: L("party.watching"), detail: L("party.watching.detail", ["game": room.game.title]), busy: true)
        case .lost:
            PartyStatus(icon: "Icon-unplugged", title: L("party.lost"), detail: L("party.lost.detail")) {
                Button(L("party.lost.retry")) {
                    room.rejoin()
                }
                .buttonStyle(BigButtonStyle.white)
                Button(L("party.lost.other")) {
                    room.findAgain()
                }
                .buttonStyle(BigButtonStyle.plain)
            }
        case .closed:
            PartyStatus(icon: "Icon-door", title: L("party.closed"), detail: L("party.closed.detail")) {
                Button(L("party.home")) {
                    model.endParty()
                }
                .buttonStyle(BigButtonStyle.white)
            }
        case .refused:
            PartyStatus(icon: "Icon-lock", title: L("party.refused"), detail: L(room.refusal == "full" ? "party.refused.full" : "party.refused.version")) {
                Button(L("party.home")) {
                    model.endParty()
                }
                .buttonStyle(BigButtonStyle.white)
            }
        }
    }

    @ViewBuilder
    private func gameView(seat: Int, host: Bool) -> some View {
        if let data = room.views[seat] {
            let context = PartyContext(
                seat: seat,
                isHost: host,
                pass: room.mode == .pass,
                hostName: room.mode == .pass ? L("party.group") : room.name(0),
                stakes: room.stakes
            ) { action in
                room.send(action, seat: seat)
            }
            PartyGameView(game: room.game, data: data, ctx: context)
                .id(room.game.rawValue + String(seat))
        } else {
            PartyStatus(icon: "Icon-hourglass", title: L("party.loading"), detail: "", busy: true)
        }
    }
}

/// Picks the right screen for the game and reads its view.
struct PartyGameView: View {
    let game: PartyGame
    let data: Data
    let ctx: PartyContext

    var body: some View {
        switch game {
        case .blend:
            if let view = PartyCoder.decode(BlendRules.View.self, data) {
                BlendScreen(view: view, ctx: ctx)
            }
        case .night:
            if let view = PartyCoder.decode(NightRules.View.self, data) {
                NightScreen(view: view, ctx: ctx)
            }
        case .links:
            if let view = PartyCoder.decode(LinksRules.View.self, data) {
                LinksScreen(view: view, ctx: ctx)
            }
        case .punch:
            if let view = PartyCoder.decode(PunchRules.View.self, data) {
                PunchScreen(view: view, ctx: ctx)
            }
        case .whosaid:
            if let view = PartyCoder.decode(WhoSaidRules.View.self, data) {
                WhoSaidScreen(view: view, ctx: ctx)
            }
        case .doodle:
            if let view = PartyCoder.decode(DoodleRules.View.self, data) {
                DoodleScreen(view: view, ctx: ctx)
            }
        case .vibe:
            if let view = PartyCoder.decode(VibeRules.View.self, data) {
                VibeScreen(view: view, ctx: ctx)
            }
        case .buzz:
            if let view = PartyCoder.decode(BuzzRules.View.self, data) {
                BuzzScreen(view: view, ctx: ctx)
            }
        case .fib:
            if let view = PartyCoder.decode(FibRules.View.self, data) {
                FibScreen(view: view, ctx: ctx)
            }
        case .fishbowl:
            if let view = PartyCoder.decode(FishbowlRules.View.self, data) {
                FishbowlScreen(view: view, ctx: ctx)
            }
        }
    }
}

// MARK: Pass the phone

struct PartyCurtain: View {
    let name: String
    let game: PartyGame
    /// What they're being handed the phone for, like "to guess who wrote it". Empty to say nothing.
    var step = ""
    /// Shown as a small "isn't here" button, so a game can go on without someone who left.
    var onAway: (() -> Void)? = nil
    let onReady: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 10)
            StickerIcon(name: game.icon, size: 120)
                .phaseAnimator([false, true]) { content, up in
                    content
                        .offset(y: up ? -8 : 4)
                        .rotationEffect(.degrees(up ? 5 : -4))
                } animation: { _ in
                    .easeInOut(duration: 1.4)
                }
            Text(L("party.pass.to"))
                .font(Theme.rounded(18, .heavy))
                .opacity(0.75)
            Text(name)
                .font(Theme.rounded(48, .black))
                .hardShadow(4)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if !step.isEmpty {
                Text(step)
                    .font(Theme.rounded(20, .heavy))
                    .foregroundStyle(Theme.gold)
                    .multilineTextAlignment(.center)
            }
            Text(L("party.pass.detail"))
                .font(Theme.rounded(15, .bold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Spacer(minLength: 10)
            Button(L("party.pass.ready", ["name": name])) {
                onReady()
            }
            .buttonStyle(BigButtonStyle.color(game.accent))
            .accessibilityIdentifier("curtain-ready")
            if let onAway = onAway {
                Button(L("party.pass.away", ["name": name])) {
                    onAway()
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("curtain-away")
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
    }
}

struct PartyHandBack: View {
    let game: PartyGame
    let onShow: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 10)
            StickerIcon(name: "Icon-thumbs-up", size: 120)
                .partyPop()
            // In Code Words only the captain had a turn, so "everyone's done" would be wrong.
            Text(L(game == .links ? "links.handBack" : "party.handBack"))
                .font(Theme.rounded(34, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
            Text(L(game == .links ? "links.handBack.detail" : "party.handBack.detail"))
                .font(Theme.rounded(16, .bold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Spacer(minLength: 10)
            Button(L("party.handBack.show")) {
                onShow()
            }
            .buttonStyle(BigButtonStyle.color(game.accent))
            .accessibilityIdentifier("show-table")
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
    }
}

// MARK: Room

struct PartyLobby: View {
    @Environment(AppModel.self) private var model
    let room: PartyRoom
    @State private var askAge = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                roomCard
                PartySection(L("party.inRoom", ["n": String(room.players.count)]))
                FlowLayout(spacing: 8) {
                    ForEach(room.players) { player in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(player.connected ? Theme.success : Theme.danger)
                                .frame(width: 9, height: 9)
                            Text(player.name)
                                .font(Theme.rounded(16, .bold))
                            if player.id == 0 {
                                Text(L("party.hostTag"))
                                    .font(Theme.rounded(10, .black))
                                    .opacity(0.6)
                            }
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .stickerCapsule(player.id == room.mySeat ? Theme.gold : Theme.paper)
                        .padding(.bottom, 3)
                    }
                }
                if room.isHost {
                    PartySection(L("party.pickGame"))
                    ForEach(PartyGame.allCases) { game in
                        gameRow(game)
                        if game == .blend && room.game == .blend {
                            UndercoverSwitch(on: Binding(
                                get: { room.settings.undercover },
                                set: { value in
                                    room.settings.undercover = value
                                    model.prefs.undercover = value
                                }
                            ))
                        }
                    }
                    PartySection(L("home.heat"))
                    HeatPicker(heat: model.prefs.heat) { heat in
                        if model.setHeat(heat) == .needsAgeCheck {
                            askAge = true
                        } else {
                            model.tap()
                        }
                    }
                    StakesCard(text: Binding(
                        get: { model.stakes },
                        set: { model.stakes = $0 }
                    ))
                    .padding(.top, 6)
                    TVButton()
                        .padding(.top, 6)
                } else {
                    PartySection(L("party.upNext"))
                    gameRow(room.game)
                    if !room.stakes.isEmpty {
                        PartySection(L("stakes.title"))
                        PartyPill(text: room.stakes, color: Theme.danger)
                    }
                    PartyNote(L("party.waitHost", ["name": room.name(0)]))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if room.isHost {
                startBar
            }
        }
        .alert(L("age.title"), isPresented: $askAge) {
            Button(L("age.confirm")) {
                model.confirmAdult()
                _ = model.setHeat(.wild)
            }
            Button(L("age.cancel"), role: .cancel) {}
        } message: {
            Text(L("age.body.heat"))
        }
    }

    @ViewBuilder
    private var roomCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if room.isHost {
                Text(L("party.open"))
                    .font(Theme.rounded(26, .black))
                Text(L("party.open.detail", ["name": room.name(0)]))
                    .font(Theme.rounded(15, .bold))
                    .fixedSize(horizontal: false, vertical: true)
                if room.hidden {
                    Text(L("party.hidden"))
                        .font(Theme.rounded(13, .heavy))
                        .foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(L("party.joined", ["name": room.name(0)]))
                    .font(Theme.rounded(26, .black))
                Text(L("party.joined.detail"))
                    .font(Theme.rounded(15, .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let code = room.roomName.components(separatedBy: " #").last, room.roomName.contains(" #") {
                Text(L("party.code", ["code": code]))
                    .font(Theme.rounded(14, .black))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.ink.opacity(0.12), in: Capsule())
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    private func gameRow(_ game: PartyGame) -> some View {
        let picked = room.game == game
        return Button {
            guard room.isHost else { return }
            model.tap()
            room.pick(game)
        } label: {
            HStack(spacing: 12) {
                StickerIcon(name: game.icon, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(game.title)
                        .font(Theme.rounded(18, .black))
                    Text(game.tagline)
                        .font(Theme.rounded(13, .semibold))
                        .opacity(0.85)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(game.players)
                        .font(Theme.rounded(11, .heavy))
                        .opacity(0.7)
                }
                Spacer(minLength: 0)
                if picked {
                    Glyph("check", size: 27)
                }
            }
            .foregroundStyle(.white)
            .padding(12)
            .sticker(picked ? game.accent : Theme.surface2, radius: 20, depth: picked ? 2 : 4)
            .offset(y: picked ? 2 : 0)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pick-" + game.rawValue)
    }

    private var startBar: some View {
        let missing = max(0, room.game.minPlayers - room.players.filter(\.connected).count)
        return Button {
            model.tap()
            model.playSound("Start")
            room.start()
        } label: {
            Text(missing > 0 ? L("party.needMore", ["n": String(missing)]) : L("party.start", ["game": room.game.title]))
        }
        .buttonStyle(room.canStart ? BigButtonStyle.color(room.game.accent) : BigButtonStyle.off)
        .disabled(!room.canStart)
        .accessibilityIdentifier("party-start")
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Theme.backgroundDeep.opacity(0.9).ignoresSafeArea())
    }
}

struct PartyJoin: View {
    @Environment(AppModel.self) private var model
    let room: PartyRoom
    @State private var name = ""
    @FocusState private var typing: Bool

    private var trimmed: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PartyHeadline(L("join.title"), detail: L("join.detail"))
                TextField("", text: $name, prompt: Text(L("join.name")).foregroundColor(Theme.ink.opacity(0.4)))
                    .font(Theme.rounded(20, .heavy))
                    .foregroundStyle(Theme.ink)
                    .tint(Theme.ink)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.words)
                    .focused($typing)
                    .padding(16)
                    .sticker(Theme.paper, radius: 18, depth: 4)
                    .padding(.bottom, 4)
                    .accessibilityIdentifier("join-name")
                    .onChange(of: name) { _, value in
                        if value.count > AppModel.maxNameLength {
                            name = String(value.prefix(AppModel.maxNameLength))
                        }
                    }
                PartySection(L("join.nearby"))
                if room.found.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                            .tint(.white)
                        Text(L("join.looking"))
                            .font(Theme.rounded(16, .heavy))
                    }
                    .padding(.vertical, 6)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(["join.tip1", "join.tip2", "join.tip3"], id: \.self) { key in
                            Label(L(key), glyph: "check")
                                .font(Theme.rounded(14, .semibold))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                } else {
                    ForEach(room.found) { found in
                        Button {
                            guard !trimmed.isEmpty else {
                                typing = true
                                return
                            }
                            model.tap()
                            model.prefs.myName = trimmed
                            room.join(found, as: trimmed)
                        } label: {
                            HStack(spacing: 12) {
                                Glyph("people", size: 23)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("join.room", ["name": found.host]))
                                        .font(Theme.rounded(18, .black))
                                    Text(L("party.code", ["code": found.code]))
                                        .font(Theme.rounded(12, .heavy))
                                        .opacity(0.7)
                                }
                                Spacer(minLength: 0)
                                Text(L("join.go"))
                                    .font(Theme.rounded(15, .black))
                                    .foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .stickerCapsule(trimmed.isEmpty ? Theme.muted : Theme.gold)
                            }
                            .foregroundStyle(.white)
                            .padding(14)
                            .sticker(Theme.surface2, radius: 20, depth: 4)
                            .padding(.bottom, 4)
                        }
                        .buttonStyle(.plain)
                    }
                    if trimmed.isEmpty {
                        PartyNote(L("join.needName"))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            name = model.prefs.myName
        }
    }
}

struct PartyStatus<Actions: View>: View {
    let icon: String
    let title: String
    let detail: String
    var busy = false
    let actions: Actions

    init(icon: String, title: String, detail: String, busy: Bool = false, @ViewBuilder actions: () -> Actions) {
        self.icon = icon
        self.title = title
        self.detail = detail
        self.busy = busy
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 10)
            // `icon` is one of our stickers. It bobs gently so a waiting screen never looks frozen.
            StickerIcon(name: icon, size: 120)
                .phaseAnimator([false, true]) { content, up in
                    content
                        .offset(y: up ? -5 : 3)
                        .rotationEffect(.degrees(up ? -4 : 4))
                } animation: { _ in
                    .easeInOut(duration: 1.1)
                }
            Text(title)
                .font(Theme.rounded(30, .black))
                .hardShadow(3)
                .multilineTextAlignment(.center)
            if !detail.isEmpty {
                Text(detail)
                    .font(Theme.rounded(16, .bold))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
            if busy {
                ProgressView()
                    .tint(.white)
                    .padding(.top, 6)
            }
            Spacer(minLength: 10)
            actions
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
    }
}

extension PartyStatus where Actions == EmptyView {
    init(icon: String, title: String, detail: String, busy: Bool = false) {
        self.init(icon: icon, title: title, detail: detail, busy: busy) {
            EmptyView()
        }
    }
}

// MARK: Pieces

/// A game screen: the game's name and the round on top, then the content.
struct PartyPage<Content: View>: View {
    let game: PartyGame
    let kicker: String
    var dark = false
    /// Off while drawing, so a finger on the pad never scrolls the page.
    var scrolls = true
    let content: Content

    init(game: PartyGame, kicker: String, dark: Bool = false, scrolls: Bool = true, @ViewBuilder content: () -> Content) {
        self.game = game
        self.kicker = kicker
        self.dark = dark
        self.scrolls = scrolls
        self.content = content()
    }

    var body: some View {
        Group {
            if scrolls {
                ScrollView {
                    page
                }
                .scrollDismissesKeyboard(.interactively)
            } else {
                page
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .background {
            if dark {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
            }
        }
    }

    private var page: some View {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    StickerIcon(name: game.icon, size: 44)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(game.title)
                            .font(Theme.rounded(20, .black))
                            .hardShadow(2)
                        Text(kicker)
                            .font(Theme.rounded(13, .heavy))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 4)
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, scrolls ? 30 : 12)
            // On an iPad the page stays a comfortable width in the middle.
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
    }
}

/// A text box for the games where everyone types.
struct PartyField: View {
    @Binding var text: String
    let placeholder: String
    let limit: Int
    let id: String
    var lines = 2
    var typing: FocusState<Bool>.Binding

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundColor(Color.white.opacity(0.45)), axis: .vertical)
            .lineLimit(1...max(1, lines))
            .font(Theme.rounded(20, .heavy))
            .focused(typing)
            .submitLabel(.done)
            .padding(16)
            .sticker(Theme.surface2, radius: 18, depth: 4)
            .padding(.bottom, 4)
            .accessibilityIdentifier(id)
            .onChange(of: text) { _, value in
                // Return means "done", not a new line: put the keyboard away so Send shows.
                if value.contains(where: \.isNewline) {
                    text = value.filter { !$0.isNewline }
                    typing.wrappedValue = false
                    return
                }
                if value.count > limit {
                    text = String(value.prefix(limit))
                }
            }
    }
}

struct PartyHeadline: View {
    let title: String
    let detail: String

    init(_ title: String, detail: String = "") {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(Theme.rounded(28, .black))
                .hardShadow(3)
                .fixedSize(horizontal: false, vertical: true)
            if !detail.isEmpty {
                Text(detail)
                    .font(Theme.rounded(16, .bold))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PartySection: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title.uppercased())
            .font(Theme.rounded(13, .black))
            .foregroundStyle(Theme.muted)
            .padding(.top, 8)
    }
}

struct PartyNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(Theme.rounded(14, .semibold))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct PartyPill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(Theme.rounded(15, .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .stickerCapsule(color)
            .padding(.bottom, 3)
    }
}

/// Who the game is waiting for. The host may move on without them.
struct PartyWaiting: View {
    let names: [String]
    let ctx: PartyContext
    /// Nil while the game can't move on yet, for example with only one answer in.
    let skip: (() -> Void)?

    var body: some View {
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(.white)
                    Text(L("party.waitingFor", ["names": names.joined(separator: ", ")]))
                        .font(Theme.rounded(15, .heavy))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if ctx.isHost && !ctx.pass, let skip = skip {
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

/// A grid of names. Tapping one selects it; the button underneath locks it in.
struct PartyPicker: View {
    let choices: [PartyChoice]
    let accent: Color
    var confirmKey = "party.confirm"
    let onPick: (Int) -> Void
    @State private var selected: Int?

    var body: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
                ForEach(choices) { choice in
                    Button {
                        Feedback.tap()
                        selected = choice.seat
                    } label: {
                        Text(choice.name)
                            .font(Theme.rounded(17, .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(selected == choice.seat ? Theme.ink : .white)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .sticker(selected == choice.seat ? Theme.gold : Theme.surface2, radius: 16, depth: selected == choice.seat ? 1 : 4)
                            .offset(y: selected == choice.seat ? 3 : 0)
                            .padding(.bottom, 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("choice-\(choice.seat)")
                }
            }
            let name = choices.first { $0.seat == selected }?.name ?? ""
            Button(selected == nil ? L("party.pickOne") : L(confirmKey, ["name": name])) {
                if let selected = selected {
                    PartyFX.sound("pop")
                    onPick(selected)
                }
            }
            .buttonStyle(selected == nil ? BigButtonStyle.off : BigButtonStyle.color(accent))
            .disabled(selected == nil)
            .accessibilityIdentifier("choice-confirm")
        }
    }
}

struct PartyBanner: View {
    let title: String
    let detail: String
    let color: Color
    let icon: String

    var body: some View {
        HStack(spacing: 14) {
            StickerIcon(name: icon, size: 70)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Theme.rounded(24, .black))
                    .hardShadow(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !detail.isEmpty {
                    Text(detail)
                        .font(Theme.rounded(15, .bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(16)
        .sticker(color, radius: 24, depth: 5)
        .padding(.bottom, 5)
        .partyPop()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("party-banner")
    }
}

struct PartyRow: View {
    let title: String
    let detail: String
    let value: String
    var highlight = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(Theme.rounded(16, .heavy))
                if !detail.isEmpty {
                    Text(detail)
                        .font(Theme.rounded(12.5, .semibold))
                        .opacity(0.75)
                }
            }
            Spacer(minLength: 0)
            if !value.isEmpty {
                Text(value)
                    .font(Theme.rounded(20, .black))
            }
        }
        .foregroundStyle(highlight ? Theme.ink : .white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .sticker(highlight ? Theme.gold : Theme.surface2, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 3)
    }
}

/// The scoreboard. Bars grow and numbers count up the first time it shows.
struct PartyScores: View {
    let scores: [PartyScore]
    var color = Color(hex: "#7C5CFF")
    /// At the end of a game the places come in one at a time, last place first.
    var podium = false
    @State private var grown = !PartyFX.slow

    /// How long the podium takes to bring every place in.
    static func podiumTime(_ count: Int) -> Double {
        PartyFX.slow ? Double(count) * 0.45 : 0
    }

    var body: some View {
        let top = scores.map(\.score).max() ?? 0
        VStack(spacing: 6) {
            ForEach(Array(scores.enumerated()), id: \.element.id) { item in
                let bar = PartyScoreBar(
                    rank: rank(of: item.offset),
                    name: item.element.name,
                    score: item.element.score,
                    top: top,
                    color: color,
                    grown: grown
                )
                if podium {
                    bar.partyPop(delay: Double(scores.count - 1 - item.offset) * 0.45)
                } else {
                    bar
                }
            }
        }
        .onAppear {
            withAnimation(.spring(response: 1.1, dampingFraction: 0.85).delay(0.25)) {
                grown = true
            }
        }
    }

    /// Tied players share a place.
    private func rank(of index: Int) -> Int {
        let score = scores[index].score
        return (scores.firstIndex { $0.score == score } ?? index) + 1
    }
}

/// Blend In's Undercover switch, in the room and on the game's page.
struct UndercoverSwitch: View {
    @Binding var on: Bool

    var body: some View {
        Toggle(isOn: $on) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("blend.mode.undercover"))
                    .font(Theme.rounded(16, .heavy))
                Text(L("blend.mode.undercover.detail"))
                    .font(Theme.rounded(12.5, .semibold))
                    .opacity(0.75)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(PartyGame.blend.accent2)
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .sticker(Theme.surface, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 4)
        .accessibilityIdentifier("undercover-switch")
    }
}

/// The last screen of a scored game.
struct PartyFinal: View {
    let scores: [PartyScore]
    let game: PartyGame
    let ctx: PartyContext
    let again: () -> Void
    /// For games where the scores are teams, not people: who really won and lost tonight.
    var night: NightResult? = nil
    @Environment(\.partyOnTV) private var onTV

    /// The host on how the game finished: a tie, a blowout or a photo finish.
    private var winnerLine: String? {
        guard scores.count > 1 else { return nil }
        let top = scores[0].score
        let second = scores[1].score
        let names = scores.filter { $0.score == top }.map(\.name)
        let moment: String
        if names.count > 1 {
            moment = "final.tie"
        } else if top - second >= max(3, top / 2) {
            moment = "final.blowout"
        } else {
            moment = "final.close"
        }
        return HostSays(moment, ["name": names.joined(separator: " & "), "second": scores[1].name], salt: game.rawValue + scores.map(\.name).joined())
    }

    /// Whoever came last, tied ones together. Nil when everyone tied.
    private var losers: String? {
        guard scores.count > 1, let last = scores.last, last.score < scores[0].score else { return nil }
        return scores.filter { $0.score == last.score }.map(\.name).joined(separator: " & ")
    }

    /// The host, gently, about whoever came last.
    private var lastLine: String? {
        guard scores.count > 2, let last = scores.last, last.score < scores[0].score else { return nil }
        let lasts = scores.filter { $0.score == last.score }
        guard lasts.count == 1 else { return nil }
        return HostSays("final.last", ["name": last.name], salt: game.rawValue + last.name)
    }

    var body: some View {
        let top = scores.first?.score ?? 0
        let winners = scores.filter { $0.score == top }.map(\.name)
        let wait = PartyScores.podiumTime(scores.count)
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 10) {
                StickerIcon(name: "Icon-fearless", size: 120)
                    .partyPop()
                    .phaseAnimator([false, true]) { content, up in
                        content
                            .offset(y: up ? -6 : 2)
                            .rotationEffect(.degrees(up ? -5 : 5))
                    } animation: { _ in
                        .easeInOut(duration: 0.9)
                    }
                Text(L("party.final.kicker"))
                    .font(Theme.rounded(15, .black))
                    .foregroundStyle(Theme.gold)
                Text(winners.count == 1 ? L("party.wins", ["name": winners[0]]) : L("party.tie", ["names": winners.joined(separator: " & ")]))
                    .font(Theme.rounded(34, .black))
                    .hardShadow(3)
                    .multilineTextAlignment(.center)
                    .partyPop(delay: wait + 0.2)
                    .accessibilityIdentifier("party-winner")
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .overlay(alignment: .top) {
                ConfettiBurst(colors: [game.accent, game.accent2, Theme.gold, Theme.pink, .white])
                    .frame(height: 620)
                    .offset(y: -80)
            }
            HostLine(text: winnerLine, delay: wait + 0.6)
            PartyScores(scores: scores, color: game.accent, podium: true)
            HostLine(text: lastLine, delay: wait + 1.2)
            if let losers = losers {
                PunishmentCard(loser: losers, stakes: ctx.stakes, game: game.title, canRecord: !onTV)
                    .partyPop(delay: wait + 1.5)
            }
            // Showing the button is what counts this game toward tonight's awards, on every phone but the TV.
            if !onTV {
                NightAwardsButton(result: night ?? NightResult.party(game, scores: scores))
                    .partyPop(delay: wait + 1.7)
            }
            if ctx.isHost {
                Button(L("party.playAgain")) {
                    again()
                }
                .buttonStyle(BigButtonStyle.color(game.accent))
                .accessibilityIdentifier("party-again")
            } else if !ctx.pass && !onTV {
                PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
            }
        }
        .onAppear {
            guard !onTV else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                PartyFX.sound("fanfare")
                PartyFX.cheer()
            }
        }
    }
}
