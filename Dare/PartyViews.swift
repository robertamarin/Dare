import CoreImage
import SwiftUI
import UIKit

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
        case .kings: return Color(hex: "#B91C1C")
        case .spoons: return Color(hex: "#2563EB")
        case .derby: return Color(hex: "#9A3412")
        case .bus: return Color(hex: "#EAB308")
        case .cheat: return Color(hex: "#0F172A")
        case .sync: return Color(hex: "#0D9488")
        case .mostly: return Color(hex: "#E11D48")
        case .greatminds: return Color(hex: "#7C3AED")
        case .lineup: return Color(hex: "#0EA5E9")
        case .ballpark: return Color(hex: "#15803D")
        case .blitz: return Color(hex: "#EA580C")
        case .missions: return Color(hex: "#1E293B")
        case .oneclue: return Color(hex: "#0F766E")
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
        case .kings: return Color(hex: "#FACC15")
        case .spoons: return Color(hex: "#F9A8D4")
        case .derby: return Color(hex: "#A7F3D0")
        case .bus: return Color(hex: "#1D4ED8")
        case .cheat: return Color(hex: "#22D3EE")
        case .sync: return Color(hex: "#DB2777")
        case .mostly: return Color(hex: "#FDE047")
        case .greatminds: return Color(hex: "#F9A8D4")
        case .lineup: return Color(hex: "#FDE047")
        case .ballpark: return Color(hex: "#FBBF24")
        case .blitz: return Color(hex: "#FACC15")
        case .missions: return Color(hex: "#F43F5E")
        case .oneclue: return Color(hex: "#A3E635")
        }
    }

    var players: String {
        L("party.players", ["min": String(minPlayers), "max": String(maxPlayers)])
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
    /// The punishment drawn at the end of a game with no stakes, the same on every phone. Empty until drawn.
    var forfeit = ""
    /// Host or pass mode: draws the punishment for every phone. Nil on phones that wait for the host.
    var setForfeit: ((String) -> Void)?
    /// Host or pass mode: the same game again, given the game's own encoded Play again action.
    var again: ((Data) -> Void)?
    /// Host: back to the room to pick another game.
    var toLobby: (() -> Void)?
    /// Host: buzzes the phone of somebody everyone is waiting for. False when it was just buzzed.
    var nudge: ((String) -> Bool)?
    let send: (Data) -> Void

    init(
        seat: Int,
        isHost: Bool,
        pass: Bool,
        hostName: String,
        stakes: String = "",
        forfeit: String = "",
        setForfeit: ((String) -> Void)? = nil,
        again: ((Data) -> Void)? = nil,
        toLobby: (() -> Void)? = nil,
        nudge: ((String) -> Bool)? = nil,
        send: @escaping (Data) -> Void
    ) {
        self.seat = seat
        self.isHost = isHost
        self.pass = pass
        self.hostName = hostName
        self.stakes = stakes
        self.forfeit = forfeit
        self.setForfeit = setForfeit
        self.again = again
        self.toLobby = toLobby
        self.nudge = nudge
        self.send = send
    }

    /// Plays the same game again. `action` is the game's own encoded Play again action.
    /// The room deals again for everyone if players came or went; without a room it goes straight to the game.
    func playAgain(_ action: Data) {
        if let again = again {
            again(action)
        } else {
            send(action)
        }
    }
}

/// A name to pick, in votes and night moves.
struct PartyChoice: Codable, Equatable, Identifiable {
    let seat: Int
    let name: String
    var id: Int { seat }
}

// MARK: Reactions

/// One reaction, as a word on a sticker. No pictures: the word is the joke.
struct ReactionSticker: View {
    let kind: String
    var size: CGFloat = 16

    var body: some View {
        Text(L("react." + kind))
            .font(Theme.rounded(size, .black))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, size * 0.8)
            .padding(.vertical, size * 0.42)
            .stickerCapsule(ReactionSticker.color(kind))
            .padding(.bottom, 3)
    }

    static func color(_ kind: String) -> Color {
        switch kind {
        case "haha", "yes", "legend": return Theme.gold
        case "sus", "boo", "liar": return Theme.pink
        case "noway", "oof": return Theme.paper
        default: return Theme.success
        }
    }
}

/// The reactions people threw, floating up over the game. Touches go straight through.
struct ReactionLayer: View {
    let reactions: [PartyReaction]

    var body: some View {
        GeometryReader { box in
            ZStack {
                ForEach(reactions) { item in
                    FloatingReaction(item: item, rise: min(box.size.height * 0.5, 380))
                        .position(x: box.size.width * ReactionLayer.lane(item.id), y: box.size.height - 110)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Where across the screen each one comes up, so two in a row do not sit on each other.
    static func lane(_ id: Int) -> CGFloat {
        let lanes: [CGFloat] = [0.24, 0.66, 0.42, 0.8, 0.3, 0.72, 0.52]
        return lanes[abs(id) % lanes.count]
    }
}

private struct FloatingReaction: View {
    let item: PartyReaction
    let rise: CGFloat
    @State private var popped = false
    @State private var risen = false
    @State private var gone = false

    var body: some View {
        VStack(spacing: 4) {
            ReactionSticker(kind: item.kind, size: 24)
                .rotationEffect(.degrees(item.id % 2 == 0 ? -7 : 7))
            Text(item.name)
                .font(Theme.rounded(12, .heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Theme.ink.opacity(0.65), in: Capsule())
        }
        .scaleEffect(popped ? 1 : 0.3)
        .offset(y: risen ? -rise : 0)
        .opacity(gone ? 0 : 1)
        .onAppear {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.55)) {
                popped = true
            }
            withAnimation(.easeOut(duration: PartyReaction.life)) {
                risen = true
            }
            withAnimation(.easeIn(duration: 0.5).delay(PartyReaction.life - 0.6)) {
                gone = true
            }
        }
    }
}

// MARK: Getting the app

/// The way to the app for a friend who does not have it yet.
enum AppLink {
    /// The app's page on the App Store.
    static let store = "https://apps.apple.com/app/id6742521615"
    /// That address as a code a phone camera can read. Made once.
    static let storeCode: UIImage? = code(store)

    static func code(_ text: String) -> UIImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let small = filter.outputImage else { return nil }
        let big = small.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        guard let made = CIContext().createCGImage(big, from: big.extent) else { return nil }
        return UIImage(cgImage: made)
    }
}

/// The code on a white card, with a line saying what it is for.
struct GetAppCode: View {
    var size: CGFloat = 150
    var caption: String

    var body: some View {
        if let code = AppLink.storeCode {
            HStack(spacing: 14) {
                Image(uiImage: code)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .padding(8)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel(L("party.getApp"))
                Text(caption)
                    .font(Theme.rounded(max(14, size * 0.1), .heavy))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: Root

/// Everything while a room is open: the lobby, the game, the curtain, or a guest's status.
struct PartyRootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    let room: PartyRoom
    /// Pass mode: the seat the phone was handed to.
    @State private var handed: Int?
    /// Pass mode: everyone has had their turn with the phone and it should go back in the middle.
    @State private var handBack = false
    @State private var confirmExit = false
    /// The list of who's in the room, opened from the head count.
    @State private var showPeople = false
    /// The row of reactions under the top bar.
    @State private var showReactions = false
    /// The host just buzzed this phone: the room is waiting for it.
    @State private var nudged = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padColumn(PartyPageWidth.wide)
            content
                .padColumn(PartyPageWidth.wide)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
                .overlay {
                    if room.held && room.isPlaying {
                        PartyHoldCover(room: room)
                            .transition(.opacity)
                    }
                }
        }
        .overlay(alignment: .top) {
            if showReactions && canReact {
                reactionTray
                    .padColumn(PartyPageWidth.wide)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay {
            HypeLayer(level: room.hype, bursts: room.hypeBursts)
        }
        .overlay {
            ReactionLayer(reactions: room.reactions)
        }
        .overlay(alignment: .top) {
            if nudged {
                nudgeBanner
                    .padColumn(PartyPageWidth.wide)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: nudged)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: showReactions)
        // On an iPad the room is laid out at phone size and scaled up; the backdrop stays outside
        // so it still fills the display.
        .padCanvas()
        .background {
            PartyBackdrop(game: room.game)
                .animation(.easeInOut(duration: 0.6), value: room.game)
        }
        .animation(.easeInOut(duration: 0.2), value: room.stage)
        .animation(.easeInOut(duration: 0.2), value: handed)
        .animation(.easeInOut(duration: 0.25), value: room.held)
        .onAppear {
            Feedback.keepAwake(true)
        }
        .onDisappear {
            Feedback.keepAwake(false)
        }
        .onChange(of: room.promoted) { _, picked in
            guard picked != nil else { return }
            model.takeOverRoom(from: room)
        }
        .onChange(of: room.handedTo) { _, name in
            guard let name = name else { return }
            model.followRoom(to: name)
        }
        .onChange(of: room.nudges) { _, count in
            nudged = true
            PartyFX.sound("ding")
            Task { @MainActor in
                await PartyFX.rumble(0.9)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
                if room.nudges == count {
                    nudged = false
                }
            }
        }
        .onChange(of: room.waiting) { _, now in
            guard room.mode == .pass, let seat = handed, now.first != seat else { return }
            handed = nil
            if now.isEmpty {
                handBack = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                room.resume()
            case .background:
                room.pause()
            default:
                break
            }
        }
        .confirmationDialog(L("party.exit.title"), isPresented: $confirmExit, titleVisibility: .visible) {
            exitButtons
        }
        .sheet(isPresented: $showPeople) {
            PartyPeopleSheet(room: room)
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
            if room.mode == .host && room.isPlaying {
                // The host can stop every clock in the room, and start them again.
                Button {
                    model.tap()
                    room.hold(!room.held)
                } label: {
                    Glyph(room.held ? "play" : "pause", size: 16)
                        .foregroundStyle(room.held ? Theme.ink : .white)
                        .frame(width: 44, height: 40)
                        .stickerCapsule(room.held ? Theme.gold : Theme.surface2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L(room.held ? "party.hold.resume" : "party.hold"))
                .accessibilityIdentifier("party-pause")
            }
            Spacer(minLength: 0)
            // Small and tidy: the stakes are a flame you tap to read, the room is just a head count.
            if room.lagging && room.stage == .playing {
                // A tap is on its way and the host has not answered yet.
                HStack(spacing: 6) {
                    ProgressView()
                        .tint(Theme.ink)
                        .scaleEffect(0.8)
                    Text(L("party.sending"))
                        .font(Theme.rounded(13, .black))
                        .foregroundStyle(Theme.ink)
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .stickerCapsule(Theme.gold)
                .transition(.opacity)
                .accessibilityIdentifier("party-sending")
            }
            if !room.stakes.isEmpty {
                StakesBadge(text: room.stakes)
            }
            if canReact {
                // Something for everyone to do while it is somebody else's turn.
                Button {
                    model.tap()
                    showReactions.toggle()
                } label: {
                    Glyph("thumbsup", size: 17)
                        .foregroundStyle(showReactions ? Theme.ink : .white)
                        .frame(width: 44, height: 40)
                        .stickerCapsule(showReactions ? Theme.gold : Theme.surface2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("party.react"))
                .accessibilityIdentifier("party-react")
            }
            if room.mode != .pass && !room.roomName.isEmpty {
                let count = room.players.filter(\.connected).count
                // Tap the head count to see who's in, and who dropped out.
                Button {
                    model.tap()
                    showPeople = true
                } label: {
                    HStack(spacing: 5) {
                        Glyph("people", size: 16)
                        Text(String(count))
                            .font(Theme.rounded(15, .black))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .stickerCapsule(Theme.surface2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("party.roomCount", ["n": String(count)]))
                .accessibilityIdentifier("party-people")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    /// Phones in a room can throw reactions, in the lobby and during a game.
    private var canReact: Bool {
        guard room.mode != .pass else { return false }
        let seat = room.mode == .host ? 0 : room.mySeat
        return room.players.indices.contains(seat) && (room.stage == .lobby || room.stage == .playing || room.stage == .watching)
    }

    /// "Everyone's waiting for you!", over whatever this phone was showing.
    private var nudgeBanner: some View {
        HStack(spacing: 12) {
            StickerIcon(name: "Icon-megaphone", size: 46)
            Text(L("party.nudged"))
                .font(Theme.rounded(20, .black))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .sticker(Theme.gold, radius: 22, depth: 5)
        .padding(.horizontal, 20)
        .padding(.top, 54)
        .allowsHitTesting(false)
        .accessibilityIdentifier("party-nudged")
    }

    private var reactionTray: some View {
        VStack(alignment: .leading, spacing: 10) {
            FlowLayout(spacing: 8) {
                ForEach(PartyReaction.kinds, id: \.self) { kind in
                    Button {
                        PartyFX.play(.pick)
                        room.react(kind)
                    } label: {
                        ReactionSticker(kind: kind, size: 15)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("react-" + kind)
                }
            }
            Text(L("react.sounds"))
                .font(Theme.rounded(12, .black))
                .foregroundStyle(Theme.muted)
            FlowLayout(spacing: 8) {
                ForEach(PartyReaction.sounds, id: \.self) { kind in
                    Button {
                        PartyFX.play(.pick)
                        room.react(kind)
                    } label: {
                        ReactionSticker(kind: kind, size: 15)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("react-" + kind)
                }
            }
            HypeButton {
                room.cheer()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(Theme.surface, radius: 20, depth: 4)
        .padding(.horizontal, 20)
        .padding(.top, 54)
    }

    @ViewBuilder
    private var exitButtons: some View {
        switch room.mode {
        case .pass:
            if room.canFinish {
                Button(L("party.exit.finish")) {
                    room.finishNow()
                }
            }
            Button(L("party.exit.end"), role: .destructive) {
                model.endParty()
            }
        case .host:
            if room.canFinish {
                Button(L("party.exit.finish")) {
                    room.finishNow()
                }
            }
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
            if room.stage == .lobby, let finale = room.finale {
                ending(finale)
            } else if room.stage == .lobby {
                PartyLobby(room: room)
            } else {
                VStack(spacing: 0) {
                    if room.hidden {
                        hiddenBanner
                    }
                    gameView(seat: 0, host: true)
                }
            }
        case .guest:
            guestContent
        }
    }

    /// The end of the night, the same on every phone.
    private func ending(_ finale: NightFinale) -> some View {
        NightFinaleView(
            finale: finale,
            me: room.name(room.mode == .host ? 0 : room.mySeat),
            isHost: room.mode == .host,
            onHype: { room.cheer() },
            onDone: { room.closeFinale() }
        )
    }

    /// Host: other phones can't see the room right now, so nobody can get back in.
    private var hiddenBanner: some View {
        Text(L("party.hidden"))
            .font(Theme.rounded(12.5, .heavy))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .sticker(Theme.danger, radius: 14, depth: 3, line: 2.5)
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
            .accessibilityIdentifier("party-hidden")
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

    /// Guest: the game is on this phone, or was until the connection dropped a moment ago.
    private var guestHasGame: Bool {
        switch room.stage {
        case .playing, .connecting, .lost:
            return room.views[room.mySeat] != nil
        default:
            return false
        }
    }

    @ViewBuilder
    private var guestContent: some View {
        if guestHasGame {
            // One place for the game whether or not the connection is up, so a short drop
            // keeps a half-done drawing or answer on screen.
            let dropped = room.stage != .playing
            ZStack(alignment: .bottom) {
                gameView(seat: room.mySeat, host: false)
                    .opacity(dropped ? 0.45 : 1)
                    .allowsHitTesting(!dropped)
                if dropped {
                    reconnectingCard
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        } else {
            guestStatus
        }
    }

    @ViewBuilder
    private var guestStatus: some View {
        switch room.stage {
        case .finding:
            if let host = room.following {
                PartyStatus(icon: "Icon-radar", title: L("party.moving", ["name": host]), detail: L("party.moving.detail"), busy: true) {
                    Button(L("party.lost.other")) {
                        room.findAgain()
                    }
                    .buttonStyle(BigButtonStyle.plain)
                }
            } else {
                PartyJoin(room: room)
            }
        case .connecting:
            PartyStatus(icon: "Icon-radar", title: L("party.connecting"), detail: room.roomName, busy: true) {
                Button(L("party.lost.other")) {
                    room.findAgain()
                }
                .buttonStyle(BigButtonStyle.plain)
                .accessibilityIdentifier("party-find-other")
            }
        case .lobby:
            if let finale = room.finale {
                ending(finale)
            } else {
                PartyLobby(room: room)
            }
        case .playing:
            gameView(seat: room.mySeat, host: false)
        case .watching:
            PartyStatus(icon: "Icon-hourglass", title: L("party.watching"), detail: L("party.watching.detail", ["game": room.game.title]), busy: true)
        case .lost:
            PartyStatus(icon: "Icon-unplugged", title: L("party.lost"), detail: L("party.lost.detail"), busy: true) {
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
            PartyStatus(icon: "Icon-lock", title: L("party.refused"), detail: L(refusalKey)) {
                Button(L("party.home")) {
                    model.endParty()
                }
                .buttonStyle(BigButtonStyle.white)
            }
        }
    }

    private var refusalKey: String {
        switch room.refusal {
        case "full": return "party.refused.full"
        case "removed": return "party.refused.removed"
        default: return "party.refused.version"
        }
    }

    /// Guest: the connection dropped in the middle of a game. It sits over the game while the phone gets back in.
    private var reconnectingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ProgressView()
                    .tint(Theme.ink)
                Text(L("party.reconnecting"))
                    .font(Theme.rounded(18, .black))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button(L("party.lost.retry")) {
                    room.rejoin()
                }
                .buttonStyle(BigButtonStyle(background: AnyShapeStyle(room.game.accent), compact: true))
                .accessibilityIdentifier("party-retry")
                Button(L("party.lost.other")) {
                    room.findAgain()
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("party-find-other")
            }
        }
        .padding(16)
        .sticker(Theme.paper, radius: 22, depth: 5)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private func gameView(seat: Int, host: Bool) -> some View {
        if let data = room.views[seat] {
            let runsGame = room.isHost
            let setForfeit: ((String) -> Void)? = runsGame ? { text in room.setForfeit(text) } : nil
            let again: ((Data) -> Void)? = runsGame ? { action in room.playAgain(action) } : nil
            let toLobby: (() -> Void)? = room.mode == .host ? { room.backToLobby() } : nil
            let nudge: ((String) -> Bool)? = room.mode == .host ? { name in room.nudge(name) } : nil
            let context = PartyContext(
                seat: seat,
                isHost: host,
                pass: room.mode == .pass,
                hostName: room.mode == .pass ? L("party.group") : room.name(0),
                stakes: room.stakes,
                forfeit: room.forfeit,
                setForfeit: setForfeit,
                again: again,
                toLobby: toLobby,
                nudge: nudge,
                send: { action in
                    room.send(action, seat: seat)
                }
            )
            PartyGameView(game: room.game, data: data, ctx: context)
                .id(room.game.rawValue + String(seat))
                .overlay {
                    PartyIntro(game: room.game)
                }
        } else {
            PartyStatus(icon: "Icon-hourglass", title: L("party.loading"), detail: "", busy: true)
        }
    }
}

/// The Host opens each game in two lines instead of a page of rules. Once per game per launch,
/// so Play again goes straight in. Tap anywhere, or it gets out of the way after a few seconds.
struct PartyIntro: View {
    let game: PartyGame
    /// True on the big screen, which gets its own intro even when it runs on the host's device.
    var onScreen = false
    /// Games the Host has already introduced since the app opened.
    private static var introduced: Set<String> = []
    @State private var showing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The big screen gets its own opening line when the game has one ("intro.<game>.screen").
    private var introLine: String? {
        let salt = game.rawValue + String(Int.random(in: 0...9))
        if onScreen, let line = HostSays("intro." + game.rawValue + ".screen", [:], salt: salt) {
            return line
        }
        return HostSays("intro." + game.rawValue, [:], salt: salt)
    }

    var body: some View {
        ZStack {
            if showing {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .transition(.opacity)
                VStack(spacing: 14) {
                    StickerIcon(name: game.icon, size: 96)
                        .bob()
                    Text(L("party.intro.kicker"))
                        .font(Theme.rounded(13, .black))
                        .tracking(1.2)
                        .foregroundStyle(Theme.gold)
                    Text(game.title)
                        .font(Theme.rounded(40, .black))
                        .foregroundStyle(.white)
                        .hardShadow(3)
                        .multilineTextAlignment(.center)
                    HostLine(text: introLine, delay: 0.25)
                    Button(L("party.intro.go")) {
                        close()
                    }
                    .buttonStyle(BigButtonStyle.color(game.accent))
                    .accessibilityIdentifier("party-intro-go")
                }
                .padding(22)
                .frame(maxWidth: 460)
                .background(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(LinearGradient(colors: [Theme.surface, Theme.ink], startPoint: .top, endPoint: .bottom))
                )
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(game.accent, lineWidth: 3))
                .padding(24)
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .contentShape(Rectangle())
        .allowsHitTesting(showing)
        .onTapGesture {
            close()
        }
        .onAppear {
            let key = game.rawValue + (onScreen ? ".screen" : "")
            guard !AppModel.isUITest, !PartyIntro.introduced.contains(key) else { return }
            PartyIntro.introduced.insert(key)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                showing = true
            }
            if !onScreen {
                PartyFX.play(.reveal)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + (onScreen ? 10 : 8)) {
                close()
            }
        }
    }

    private func close() {
        guard showing else { return }
        withAnimation(.easeOut(duration: 0.25)) {
            showing = false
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
            } else {
                mismatch
            }
        case .night:
            if let view = PartyCoder.decode(NightRules.View.self, data) {
                NightScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .links:
            if let view = PartyCoder.decode(LinksRules.View.self, data) {
                LinksScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .punch:
            if let view = PartyCoder.decode(PunchRules.View.self, data) {
                PunchScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .whosaid:
            if let view = PartyCoder.decode(WhoSaidRules.View.self, data) {
                WhoSaidScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .doodle:
            if let view = PartyCoder.decode(DoodleRules.View.self, data) {
                DoodleScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .vibe:
            if let view = PartyCoder.decode(VibeRules.View.self, data) {
                VibeScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .buzz:
            if let view = PartyCoder.decode(BuzzRules.View.self, data) {
                BuzzScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .fib:
            if let view = PartyCoder.decode(FibRules.View.self, data) {
                FibScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .fishbowl:
            if let view = PartyCoder.decode(FishbowlRules.View.self, data) {
                FishbowlScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .kings:
            if let view = PartyCoder.decode(KingsRules.View.self, data) {
                KingsScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .spoons:
            if let view = PartyCoder.decode(SpoonsRules.View.self, data) {
                SpoonsScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .derby:
            if let view = PartyCoder.decode(DerbyRules.View.self, data) {
                DerbyScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .bus:
            if let view = PartyCoder.decode(BusRules.View.self, data) {
                BusScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .cheat:
            if let view = PartyCoder.decode(CheatRules.View.self, data) {
                CheatScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .sync:
            if let view = PartyCoder.decode(SyncRules.View.self, data) {
                SyncScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .mostly:
            if let view = PartyCoder.decode(MostlyRules.View.self, data) {
                MostlyScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .greatminds:
            if let view = PartyCoder.decode(GreatMindsRules.View.self, data) {
                GreatMindsScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .lineup:
            if let view = PartyCoder.decode(LineUpRules.View.self, data) {
                LineUpScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .ballpark:
            if let view = PartyCoder.decode(BallparkRules.View.self, data) {
                BallparkScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .blitz:
            if let view = PartyCoder.decode(BlitzRules.View.self, data) {
                BlitzScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .missions:
            if let view = PartyCoder.decode(MissionsRules.View.self, data) {
                MissionsScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        case .oneclue:
            if let view = PartyCoder.decode(OneClueRules.View.self, data) {
                OneClueScreen(view: view, ctx: ctx)
            } else {
                mismatch
            }
        }
    }

    /// The view came in a shape this phone can't read, most likely from a different version of the app.
    private var mismatch: some View {
        PartyStatus(icon: "Icon-unplugged", title: L("party.refused"), detail: L("party.mismatch"))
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
    @State private var askAway = false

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
                // Asked twice: it sits right under the big button, and it takes them out of the game.
                Button(L("party.pass.away", ["name": name])) {
                    askAway = true
                }
                .buttonStyle(BigButtonStyle.plainCompact)
                .accessibilityIdentifier("curtain-away")
                .confirmationDialog(L("party.pass.away.title", ["name": name]), isPresented: $askAway, titleVisibility: .visible) {
                    Button(L("party.pass.away.yes", ["name": name]), role: .destructive) {
                        onAway()
                    }
                    Button(L("party.pass.away.no", ["name": name]), role: .cancel) {}
                }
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
            // In Code Words and the turn-based card games only one player had a turn, so "everyone's done" would be wrong.
            Text(L(game == .links ? "links.handBack" : (game.isTurnBased ? "party.handBack.turn" : "party.handBack")))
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
    @Environment(\.padCanvas) private var pad
    let room: PartyRoom
    @State private var askAge = false
    /// The code that takes a friend to the app, opened from the room card.
    @State private var showGetApp = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                roomCard
                // The Host says hello, and notices when the room fills up.
                HostLine(
                    text: HostSays(
                        room.players.count < 3 ? "lobby.welcome" : "lobby.full",
                        ["name": room.name(0), "n": String(room.players.count)],
                        salt: room.roomName + String(min(room.players.count, 3))
                    ),
                    delay: 0.3
                )
                if !room.tonight.isEmpty {
                    TonightCard(room: room)
                }
                PartySection(L("party.inRoom", ["n": String(room.players.count)]))
                FlowLayout(spacing: 8) {
                    ForEach(room.players) { player in
                        if room.mode == .host && player.id != 0 {
                            // Host: press and hold a name to take that phone out of the room.
                            playerChip(player)
                                .contextMenu {
                                    if player.connected {
                                        Button(L("party.makeHost", ["name": player.name])) {
                                            model.tap()
                                            room.handOff(to: player.id)
                                        }
                                    }
                                    Button(L("party.remove", ["name": player.name]), role: .destructive) {
                                        model.tap()
                                        room.remove(seat: player.id)
                                    }
                                }
                        } else {
                            playerChip(player)
                        }
                    }
                }
                if room.isHost && room.players.count > 1 {
                    Text(L("party.handHint"))
                        .font(Theme.rounded(12.5, .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                }
                if room.isHost {
                    if !room.mostWanted.isEmpty {
                        PartySection(L("vote.host"))
                        wantedPicks
                    }
                    PartySection(L("party.pickGame"))
                    if pad != nil {
                        // On an iPad the games sit two to a row, the switch under them.
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 6) {
                            ForEach(offered) { game in
                                gameRow(game, even: true)
                            }
                        }
                        if room.game == .blend {
                            undercoverSwitch
                        }
                    } else {
                        ForEach(offered) { game in
                            gameRow(game)
                            if game == .blend && room.game == .blend {
                                undercoverSwitch
                            }
                        }
                    }
                    if PartyTimer.hasClock(room.game) {
                        PartySection(L("party.timer"))
                        timerPicker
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
                    PartySection(L("vote.title"))
                    PartyNote(L("vote.detail", ["name": room.name(0)]))
                    ForEach(offered) { game in
                        voteRow(game)
                    }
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

    private func playerChip(_ player: PartyPlayer) -> some View {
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
            // For the friend who turns up without the app.
            Button {
                model.tap()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    showGetApp.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Glyph("phone", size: 15)
                    Text(L("party.getApp"))
                        .font(Theme.rounded(14, .black))
                    Glyph(showGetApp ? "up" : "down", size: 12)
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("party-get-app")
            if showGetApp {
                GetAppCode(size: 132, caption: L("party.getApp.detail"))
                    .transition(.opacity)
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .sticker(Theme.paper, radius: 26, depth: 6)
        .padding(.bottom, 6)
    }

    private var undercoverSwitch: some View {
        UndercoverSwitch(on: Binding(
            get: { room.settings.undercover },
            set: { value in
                room.settings.undercover = value
                model.prefs.undercover = value
            }
        ))
    }

    /// How long the clocks run in the game picked, or no clock at all. A game whose clock is
    /// the game (Fishbowl, Cheat) can run longer but never without one.
    private var timerPicker: some View {
        let needsClock = PartyTimer.needsClock(room.game)
        let choices = PartyTimer.choices.filter { $0 > 0 || !needsClock }
        let current = needsClock && room.settings.timer <= 0 ? 1 : room.settings.timer
        let note: String
        if needsClock {
            note = L("party.timer.note.needs")
        } else if current <= 0 {
            note = L("party.timer.note.off")
        } else if current < 1.25 {
            note = L("party.timer.note.normal")
        } else if current < 1.75 {
            note = L("party.timer.note.longer")
        } else {
            note = L("party.timer.note.longest")
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(choices, id: \.self) { pace in
                    let on = abs(current - pace) < 0.01
                    Button {
                        model.tap()
                        room.settings.timer = pace
                        model.prefs.timer = pace
                    } label: {
                        Text(PartyTimer.title(pace))
                            .font(Theme.rounded(14, .black))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(on ? Theme.ink : .white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .stickerCapsule(on ? Theme.gold : Theme.surface2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("timer-" + String(Int(pace * 10)))
                }
            }
            Text(note)
                .font(Theme.rounded(13, .semibold))
                .foregroundStyle(.white)
                .opacity(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 4)
    }

    /// `even` gives every row the same height, for the iPad's grid of games.
    private func gameRow(_ game: PartyGame, even: Bool = false) -> some View {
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
                if room.isHost, let votes = room.gameVotes[game.rawValue], votes > 0 {
                    votesBadge(votes)
                }
                if picked {
                    Glyph("check", size: 27)
                }
            }
            .frame(minHeight: even ? 74 : nil)
            .foregroundStyle(.white)
            .padding(12)
            .sticker(picked ? game.accent : Theme.surface2, radius: 20, depth: picked ? 2 : 4)
            .offset(y: picked ? 2 : 0)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pick-" + game.rawValue)
    }

    /// The games this room is offered. The picked one always shows, so the room never looks empty handed.
    /// The ones that are best with this many people come first.
    private var offered: [PartyGame] {
        let games = PartyGame.allCases.filter { ($0.suits(room.players.count) && !$0.isShelved) || $0 == room.game }
        return games.filter { $0.shines(room.players.count) } + games.filter { !$0.shines(room.players.count) }
    }

    /// Host: the games the room asked for. One tap picks one.
    private var wantedPicks: some View {
        FlowLayout(spacing: 8) {
            ForEach(Array(room.mostWanted.prefix(3))) { game in
                let picked = room.game == game
                Button {
                    model.tap()
                    room.pick(game)
                } label: {
                    HStack(spacing: 8) {
                        StickerIcon(name: game.icon, size: 34)
                        Text(game.title)
                            .font(Theme.rounded(16, .black))
                        votesBadge(room.gameVotes[game.rawValue] ?? 0)
                    }
                    .foregroundStyle(.white)
                    .padding(.leading, 8)
                    .padding(.trailing, 12)
                    .padding(.vertical, 6)
                    .stickerCapsule(picked ? game.accent : Theme.surface2)
                    .padding(.bottom, 3)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wanted-" + game.rawValue)
            }
        }
    }

    private func votesBadge(_ count: Int) -> some View {
        Text(String(count))
            .font(Theme.rounded(14, .black))
            .monospacedDigit()
            .foregroundStyle(Theme.ink)
            .frame(minWidth: 26, minHeight: 26)
            .background(Theme.gold, in: Circle())
            .overlay(Circle().stroke(Theme.ink, lineWidth: 2))
            .accessibilityLabel(L(count == 1 ? "vote.one" : "vote.many", ["n": String(count)]))
    }

    /// Guest: a game to ask the host for. Tap again to take it back.
    private func voteRow(_ game: PartyGame) -> some View {
        let mine = room.myVote == game
        let count = room.gameVotes[game.rawValue] ?? 0
        return Button {
            PartyFX.play(.pick)
            room.vote(for: game)
        } label: {
            HStack(spacing: 10) {
                StickerIcon(name: game.icon, size: 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text(game.title)
                        .font(Theme.rounded(17, .black))
                    Text(mine ? L("vote.mine") : game.players)
                        .font(Theme.rounded(12, .bold))
                        .opacity(0.75)
                }
                Spacer(minLength: 0)
                if count > 0 {
                    votesBadge(count)
                }
                Glyph("thumbsup", size: 20)
                    .opacity(mine ? 1 : 0.45)
            }
            .foregroundStyle(mine ? Theme.ink : .white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .sticker(mine ? Theme.gold : Theme.surface2, radius: 18, depth: mine ? 2 : 4)
            .offset(y: mine ? 2 : 0)
            .padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(mine ? .isSelected : [])
        .accessibilityIdentifier("vote-" + game.rawValue)
    }

    private var startBar: some View {
        let missing = max(0, room.game.minPlayers - room.players.filter(\.connected).count)
        return VStack(spacing: 8) {
            if room.tooManyForGame && missing == 0 {
                Text(L("party.crowdWatch", ["max": String(room.game.maxPlayers), "n": String(room.sittingOut)]))
                    .font(Theme.rounded(13, .bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("party-sit-out")
            }
            startButton(missing: missing)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Theme.backgroundDeep.opacity(0.97).ignoresSafeArea())
    }

    private func startButton(missing: Int) -> some View {
        Button {
            model.tap()
            model.playSound("Start")
            // A game picked in the room counts as played too, for Play again and the Scoreboard.
            if room.canStart, let played = HomeGame(rawValue: room.game.rawValue), model.prefs.recent.first != played.rawValue {
                model.notePlayed(played)
            }
            room.start()
        } label: {
            Text(missing > 0 ? L("party.needMore", ["n": String(missing)]) : L("party.start", ["game": room.game.title]))
        }
        .buttonStyle(room.canStart ? BigButtonStyle.color(room.game.accent) : BigButtonStyle.off)
        .disabled(!room.canStart)
        .accessibilityIdentifier("party-start")
    }
}

/// What every phone shows while the host has the game paused. The game stays put behind it,
/// and every clock stands still until the host picks it back up.
struct PartyHoldCover: View {
    @Environment(AppModel.self) private var model
    let room: PartyRoom

    var body: some View {
        ZStack {
            Theme.backgroundDeep.opacity(0.95)
                .ignoresSafeArea()
            VStack(spacing: 16) {
                Glyph("pause", size: 50)
                    .foregroundStyle(Theme.ink)
                    .frame(width: 104, height: 104)
                    .background(StickerPlate(shape: Circle(), fill: AnyShapeStyle(Theme.gold), depth: 5, line: 3))
                    .partyPop()
                Text(L("party.hold.title"))
                    .font(Theme.rounded(34, .black))
                Text(room.isHost ? L("party.hold.host") : L("party.hold.guest", ["name": room.name(0)]))
                    .font(Theme.rounded(17, .bold))
                    .multilineTextAlignment(.center)
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                if room.isHost {
                    Button {
                        model.tap()
                        room.hold(false)
                    } label: {
                        Label(L("party.hold.resume"), glyph: "play")
                    }
                    .buttonStyle(BigButtonStyle.color(room.game.accent))
                    .accessibilityIdentifier("party-resume")
                    .padding(.top, 8)
                }
            }
            .foregroundStyle(.white)
            .padding(28)
        }
        // Taps stop here: nothing in the game moves while it is paused.
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("party-paused")
    }
}

/// Who's in the room, opened from the head count at the top. Phones that dropped out show in red.
/// During a game the host can let someone sit the rest of it out.
struct PartyPeopleSheet: View {
    let room: PartyRoom

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(L("party.inRoom", ["n": String(room.players.count)]))
                    .font(Theme.rounded(28, .black))
                    .hardShadow(3)
                    .padding(.bottom, 4)
                ForEach(room.players) { player in
                    row(player)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .padSheet()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.surface)
        .preferredColorScheme(.dark)
    }

    private func row(_ player: PartyPlayer) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(player.connected ? Theme.success : Theme.danger)
                .frame(width: 10, height: 10)
            Text(player.name)
                .font(Theme.rounded(17, .heavy))
                .foregroundStyle(player.connected ? Color.white : Theme.danger)
                .lineLimit(1)
            if player.id == 0 {
                Text(L("party.hostTag"))
                    .font(Theme.rounded(10, .black))
                    .opacity(0.6)
            }
            Spacer(minLength: 0)
            if room.mode == .host && room.isPlaying && player.id != 0 && player.connected {
                Button {
                    PartyFX.tap()
                    room.remove(seat: player.id)
                } label: {
                    Text(L("party.sitOut"))
                        .font(Theme.rounded(13, .heavy))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .stickerCapsule(Theme.paper, depth: 2, line: 2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("party.sitOut") + ", " + player.name)
                .accessibilityIdentifier("sit-out-\(player.id)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .sticker(Theme.surface2, radius: 16, depth: 3, line: 2.5)
        .padding(.bottom, 3)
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

    /// People type the room number into the name box. A name that is only digits is almost always that.
    private var looksLikeCode: Bool {
        !trimmed.isEmpty && trimmed.allSatisfy { $0.isNumber || $0 == "#" || $0 == " " }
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
                if looksLikeCode {
                    Text(L("join.name.digits"))
                        .font(Theme.rounded(14, .heavy))
                        .foregroundStyle(Theme.gold)
                        .fixedSize(horizontal: false, vertical: true)
                }
                PartySection(L("join.nearby"))
                if room.blocked {
                    blockedCard
                }
                if room.found.isEmpty && !room.blocked {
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
                } else if !room.found.isEmpty {
                    ForEach(room.found) { found in
                        Button {
                            guard !trimmed.isEmpty, !looksLikeCode else {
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
                                    .stickerCapsule(trimmed.isEmpty || looksLikeCode ? Theme.muted : Theme.gold)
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
                // Nobody has a room yet: open one here. The game is picked once everyone is in.
                PartySection(L("join.host"))
                Button {
                    model.tap()
                    if !trimmed.isEmpty && !looksLikeCode {
                        model.prefs.myName = trimmed
                    }
                    model.openRoom()
                } label: {
                    HStack(spacing: 12) {
                        Glyph("antenna", size: 23)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("join.host.title"))
                                .font(Theme.rounded(18, .black))
                            Text(L("join.host.detail"))
                                .font(Theme.rounded(12.5, .heavy))
                                .opacity(0.75)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Glyph("chevron", size: 14)
                            .opacity(0.7)
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(14)
                    .sticker(Theme.gold, radius: 20, depth: 4)
                    .padding(.bottom, 4)
                }
                .buttonStyle(.press)
                .accessibilityIdentifier("join-host")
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

    /// Wi-Fi is off or Local Network access is turned off, so no room can ever show up.
    private var blockedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Glyph("wifi-off", size: 22)
                Text(L("party.blocked"))
                    .font(Theme.rounded(15, .heavy))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(L("party.settings")) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(BigButtonStyle.white)
            .accessibilityIdentifier("party-settings")
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sticker(Theme.danger, radius: 20, depth: 4)
        .padding(.bottom, 4)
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
    /// The id of a view in the content to scroll to whenever it changes, like the newest step of a replay.
    var scrollTarget: Int? = nil
    let content: Content
    @Environment(\.padCanvas) private var pad

    init(game: PartyGame, kicker: String, dark: Bool = false, scrolls: Bool = true, scrollTarget: Int? = nil, @ViewBuilder content: () -> Content) {
        self.game = game
        self.kicker = kicker
        self.dark = dark
        self.scrolls = scrolls
        self.scrollTarget = scrollTarget
        self.content = content()
    }

    var body: some View {
        Group {
            if scrolls {
                ScrollViewReader { proxy in
                    scroller
                        .scrollDismissesKeyboard(.interactively)
                        .onChange(of: scrollTarget) { _, target in
                            guard let target = target else { return }
                            // A moment later, once the new view is laid out.
                            DispatchQueue.main.async {
                                withAnimation(.easeInOut(duration: 0.4)) {
                                    proxy.scrollTo(target, anchor: .bottom)
                                }
                            }
                        }
                }
            } else {
                page
                    .frame(maxHeight: .infinity, alignment: pad != nil ? .center : .top)
            }
        }
        .background {
            if dark {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
            }
        }
    }

    /// On an iPad a short page sits in the middle of the screen instead of hugging the top.
    @ViewBuilder
    private var scroller: some View {
        if pad != nil {
            GeometryReader { box in
                ScrollView {
                    page
                        .frame(minHeight: box.size.height, alignment: .center)
                }
            }
        } else {
            ScrollView {
                page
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
            // On an iPad the page stays a comfortable width in the middle, a little wider on its side.
            .frame(maxWidth: pad?.wide == true ? PartyPageWidth.wide : PartyPageWidth.narrow)
            .frame(maxWidth: .infinity)
    }
}

/// How wide a party page gets on an iPad, in canvas points.
enum PartyPageWidth {
    static let narrow: CGFloat = 640
    static let wide: CGFloat = 800
}

/// A text box for the games where everyone types.
struct PartyField: View {
    @Binding var text: String
    let placeholder: String
    let limit: Int
    let id: String
    var lines = 2
    var typing: FocusState<Bool>.Binding
    /// What Return on the keyboard does after putting the keyboard away, like sending the answer.
    var onReturn: (() -> Void)? = nil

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
                    onReturn?()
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

/// Who the game is waiting for, as a row of name chips. A chip turns gold with a check
/// the moment that person finishes, so the room watches itself fill up.
/// The host may move on without them.
struct PartyWaiting: View {
    let names: [String]
    let ctx: PartyContext
    /// Nil while the game can't move on yet, for example with only one answer in.
    let skip: (() -> Void)?
    /// Everyone this screen has waited on, in the order they first showed up. Those no longer
    /// in `names` are done.
    @State private var seen: [String] = []
    /// The last name the host buzzed.
    @State private var buzzed: String?
    @Environment(\.partyOnTV) private var onTV
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The host's own name: there is no phone to buzz but this one.
    private var myName: String { ctx.isHost ? ctx.hostName : "" }

    /// The chips to show: everyone seen so far, plus anyone new to the list.
    private var chips: [String] {
        seen + names.filter { !seen.contains($0) }
    }

    private var chipAnimation: Animation {
        if AppModel.isUITest { return .easeOut(duration: 0.1) }
        return reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.55)
    }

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
                FlowLayout(spacing: 8) {
                    ForEach(chips, id: \.self) { name in
                        let done = !names.contains(name)
                        if !done, name != myName, let nudge = ctx.nudge {
                            // The host can buzz a phone that everyone is waiting for.
                            Button {
                                if nudge(name) {
                                    PartyFX.play(.strike)
                                    buzzed = name
                                }
                            } label: {
                                WaitingChip(name: buzzed == name ? L("party.nudge.sent", ["name": name]) : name, done: false, calm: reduceMotion)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L("party.nudge", ["name": name]))
                            .accessibilityIdentifier("nudge-" + name)
                        } else {
                            WaitingChip(name: name, done: done, calm: reduceMotion)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                                .accessibilityHidden(true)
                        }
                    }
                }
                .animation(chipAnimation, value: names)
                if ctx.nudge != nil && names.contains(where: { $0 != myName }) {
                    PartyNote(L("party.nudge.hint"))
                }
                if ctx.isHost && !ctx.pass, let skip = skip {
                    Button(L("party.dontWait")) {
                        skip()
                    }
                    .buttonStyle(BigButtonStyle.plainCompact)
                }
            }
            .padding(.top, 4)
            .onAppear {
                seen = names
            }
            .onChange(of: names) { old, new in
                // Someone who was done is waited on again: this is a new step, so start over.
                let doneBefore = seen.filter { !old.contains($0) }
                if new.contains(where: { doneBefore.contains($0) }) {
                    seen = new
                    return
                }
                seen = chips
                let finished = old.contains { !new.contains($0) }
                // A small tick on the phone the room is watching, never on the TV.
                if finished && !onTV && (ctx.isHost || ctx.pass) {
                    PartyFX.play(.pick)
                }
            }
        }
    }
}

/// One name on the waiting screen: dashed while they're still going, gold with a check once done.
private struct WaitingChip: View {
    let name: String
    let done: Bool
    let calm: Bool

    var body: some View {
        HStack(spacing: 5) {
            if done {
                Glyph("check", size: 13)
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
            }
            Text(name)
                .font(Theme.rounded(14, .heavy))
                .lineLimit(1)
        }
        .foregroundStyle(done ? Theme.ink : Color.white.opacity(0.85))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background {
            if done {
                StickerPlate(shape: Capsule(), fill: AnyShapeStyle(Theme.gold), depth: 3, line: 2.5)
            } else {
                Capsule()
                    .strokeBorder(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
            }
        }
        .scaleEffect(done && !calm ? 1.06 : 1)
        .rotationEffect(.degrees(done && !calm ? -3 : 0))
        .padding(.bottom, 3)
    }
}

/// A grid of names. Tapping one selects it; the button underneath locks it in.
struct PartyPicker: View {
    let choices: [PartyChoice]
    let accent: Color
    var confirmKey = "party.confirm"
    let onPick: (Int) -> Void
    @State private var selected: Int?
    @Environment(\.padCanvas) private var pad

    /// Two names to a row; three on an iPad when there are plenty of them.
    private var columnCount: Int {
        (pad != nil && choices.count > 4) || choices.count > 16 ? 3 : 2
    }

    var body: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columnCount), spacing: 12) {
                ForEach(choices) { choice in
                    Button {
                        PartyFX.play(.pick)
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
                    PartyFX.play(.send)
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
        PartyFX.slow ? Double(count) * podiumStep(count) : 0
    }

    /// The gap between two places on the podium. A full house comes in quicker, so the
    /// winner is never more than a few seconds away.
    static func podiumStep(_ count: Int) -> Double {
        min(0.45, 5.0 / Double(max(count, 1)))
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
                    bar.partyPop(delay: Double(scores.count - 1 - item.offset) * PartyScores.podiumStep(scores.count))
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

/// Names for the end of a game: "Jaz", "Jaz and Sara", "Jaz, Sara and Mango".
enum PartyNames {
    static func list(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " " + L("party.and") + " " + last
    }

    /// The big line on the final screen.
    static func headline(_ winners: [String], everyone: Int, top: Int) -> String {
        if top == 0 { return L("party.final.none") }
        if winners.count == 1 { return L("party.wins", ["name": winners[0]]) }
        if winners.count == everyone && everyone > 2 { return L("party.tie.everyone") }
        return L("party.tie", ["names": list(winners)])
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
    @Environment(AppModel.self) private var model
    @Environment(\.partyOnTV) private var onTV
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Set when the winner's name lands: confetti and the fanfare go off together.
    @State private var fired = false

    /// The host on how the game finished: a tie, a blowout or a photo finish.
    private var winnerLine: String? {
        guard scores.count > 1 else { return nil }
        let top = scores[0].score
        let second = scores[1].score
        let names = scores.filter { $0.score == top }.map(\.name)
        let moment: String
        if top == 0 {
            moment = "final.nobody"
        } else if names.count == scores.count {
            moment = "final.everyone"
        } else if names.count > 1 {
            moment = "final.tie"
        } else if top - second >= max(3, top / 2) {
            moment = "final.blowout"
        } else {
            moment = "final.close"
        }
        return HostSays(moment, ["name": PartyNames.list(names), "second": scores[1].name], salt: game.rawValue + scores.map(\.name).joined())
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
        let calm = reduceMotion
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 10) {
                StickerIcon(name: "Icon-trophy", size: 120)
                    .partyPop()
                    .phaseAnimator([false, true]) { content, up in
                        content
                            .offset(y: calm ? 0 : (up ? -6 : 2))
                            .rotationEffect(.degrees(calm ? 0 : (up ? -5 : 5)))
                    } animation: { _ in
                        .easeInOut(duration: 0.9)
                    }
                Text(L(top == 0 ? "party.final.kicker.none" : "party.final.kicker"))
                    .font(Theme.rounded(15, .black))
                    .foregroundStyle(Theme.gold)
                Text(PartyNames.headline(winners, everyone: scores.count, top: top))
                    .font(Theme.rounded(34, .black))
                    .hardShadow(3)
                    .multilineTextAlignment(.center)
                    .partyPop(delay: wait + 0.2, slam: true)
                    .accessibilityIdentifier("party-winner")
            }
            .frame(maxWidth: .infinity)
            // Room above the trophy, so the top bar never crops it.
            .padding(.top, 24)
            .padding(.vertical, 8)
            .overlay(alignment: .top) {
                if fired {
                    ConfettiBurst(colors: [game.accent, game.accent2, Theme.gold, Theme.pink, .white])
                        .frame(height: 620)
                        .offset(y: -80)
                }
            }
            HostLine(text: winnerLine, delay: wait + 0.6)
            PartyScores(scores: scores, color: game.accent, podium: true)
            HostLine(text: lastLine, delay: wait + 1.2)
            if let losers = losers {
                PunishmentCard(
                    loser: losers,
                    stakes: ctx.stakes,
                    game: game.title,
                    canRecord: !onTV,
                    shared: ctx.forfeit,
                    draw: ctx.setForfeit,
                    drawer: ctx.hostName
                )
                .partyPop(delay: wait + 1.5)
            }
            // Showing the button is what counts this game toward tonight's awards, on every phone but the TV.
            if !onTV {
                NightAwardsButton(result: night ?? NightResult.party(game, scores: scores))
                    .partyPop(delay: wait + 1.7)
            }
            if ctx.isHost {
                Button(L("party.playAgain")) {
                    model.nightMovesOn()
                    again()
                }
                .buttonStyle(BigButtonStyle.color(game.accent))
                .accessibilityIdentifier("party-again")
                if let toLobby = ctx.toLobby {
                    Button(L("party.pickAnother")) {
                        toLobby()
                    }
                    .buttonStyle(BigButtonStyle.plain)
                    .accessibilityIdentifier("party-pick-another")
                }
            } else if !ctx.pass && !onTV {
                PartyNote(L("party.hostMovesOn", ["name": ctx.hostName]))
            }
        }
        .onAppear {
            // After the podium, on the beat the winner's name lands.
            let quiet = onTV
            DispatchQueue.main.asyncAfter(deadline: .now() + wait + (PartyFX.slow ? 0.35 : 0.2)) {
                // Nobody scored: no confetti and no fanfare for a winner who doesn't exist.
                guard top > 0 else { return }
                fired = true
                if !quiet {
                    PartyFX.play(.win)
                }
            }
        }
    }
}

/// The host's buttons at the end of a game with its own end screen: the same game again,
/// or back to the room to pick another one.
struct PartyAgainButtons: View {
    let ctx: PartyContext
    let accent: Color
    /// The game's own Play again action, encoded.
    let again: Data

    var body: some View {
        VStack(spacing: 12) {
            Button(L("party.playAgain")) {
                ctx.playAgain(again)
            }
            .buttonStyle(BigButtonStyle.color(accent))
            .accessibilityIdentifier("party-again")
            if let toLobby = ctx.toLobby {
                Button(L("party.pickAnother")) {
                    toLobby()
                }
                .buttonStyle(BigButtonStyle.plain)
                .accessibilityIdentifier("party-pick-another")
            }
        }
    }
}
