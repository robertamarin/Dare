import Foundation
import Network
import Observation
import SwiftUI
import UIKit

// Be the screen: an iPad or a spare phone on the same Wi-Fi shows the big screen of the phone
// that runs the game, the same picture a TV gets over AirPlay. The phone leading the game is
// the "leader"; it lists itself nearby with Bonjour and sends a ScreenFrame (TVScreen.swift)
// as JSON whenever the picture changes. Party rooms use their own service, so nothing here
// touches them.

enum ScreenNet {
    /// Must match NSBonjourServices in Info.plist.
    static let service = "_darescreen._tcp"
    /// The biggest frame a screen takes in. A table full of Sketchy drawings fits with room to spare.
    static let maxMessage = 16 << 20
    /// How often the leader looks for a change to send.
    static let interval: TimeInterval = 0.25
    /// True while this phone sends its big screen to screens nearby, so a party room keeps
    /// its shared table view up to date the way it does for a TV.
    static var casting = false
    /// Tells this phone apart from another leader with the same first name. The same for the
    /// whole launch, so a screen finds the phone again after Stop and Connect.
    static let code = String(Int.random(in: 1000...9999))

    static func parameters() -> NWParameters {
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let socket = NWProtocolWebSocket.Options()
        socket.autoReplyPing = true
        socket.maximumMessageSize = maxMessage
        parameters.defaultProtocolStack.applicationProtocols.insert(socket, at: 0)
        return parameters
    }

    /// The name screens see in their list: "Sam #4821".
    static func leaderName(_ model: AppModel) -> String {
        let mine = model.prefs.myName.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = mine.isEmpty ? (model.prefs.names.first ?? "Dare Daddy") : mine
        return base + " #" + code
    }
}

/// One WebSocket connection between a leader and a screen. Frames go one way; both sides
/// ping, so a phone that walked away is noticed within a few seconds.
final class ScreenPipe {
    static let beat: TimeInterval = 3
    static let silence: TimeInterval = 10
    static let openTimeout: TimeInterval = 10

    private let connection: NWConnection
    private(set) var isReady = false
    private var closed = false
    private var lastHeard = Date()
    private var lastBeat = Date()
    private var timeout: DispatchWorkItem?
    var onReady: (() -> Void)?
    var onData: ((Data) -> Void)?
    /// The connection dropped. Not called after close().
    var onClose: (() -> Void)?

    init(connection: NWConnection) {
        self.connection = connection
    }

    convenience init(endpoint: NWEndpoint) {
        self.init(connection: NWConnection(to: endpoint, using: ScreenNet.parameters()))
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                guard !self.isReady else { return }
                self.isReady = true
                self.timeout?.cancel()
                self.timeout = nil
                self.lastHeard = Date()
                self.lastBeat = Date()
                self.onReady?()
                self.scheduleBeat()
            case .failed, .cancelled:
                self.finish()
            default:
                break
            }
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, !self.isReady else { return }
            self.finish()
        }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + ScreenPipe.openTimeout, execute: work)
        connection.start(queue: .main)
        receive()
    }

    func send(_ data: Data) {
        guard !closed, isReady else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .binary)
        let context = NWConnection.ContentContext(identifier: "screen", metadata: [metadata])
        connection.send(content: data, contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
    }

    func close() {
        guard !closed else { return }
        closed = true
        timeout?.cancel()
        timeout = nil
        connection.cancel()
    }

    private func scheduleBeat() {
        DispatchQueue.main.asyncAfter(deadline: .now() + ScreenPipe.beat) { [weak self] in
            self?.heartbeat()
        }
    }

    /// Pings the other side, and lets go of it when it has gone quiet for too long.
    private func heartbeat() {
        guard !closed else { return }
        let now = Date()
        if now.timeIntervalSince(lastBeat) > ScreenPipe.beat * 2 {
            // This device was asleep, so the silence was ours. Give the other side a fresh chance.
            lastHeard = now
        }
        lastBeat = now
        guard now.timeIntervalSince(lastHeard) <= ScreenPipe.silence else {
            finish()
            return
        }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .ping)
        metadata.setPongHandler(.main) { [weak self] error in
            guard error == nil, let self = self else { return }
            self.lastHeard = Date()
        }
        let context = NWConnection.ContentContext(identifier: "ping", metadata: [metadata])
        connection.send(content: Data("ping".utf8), contentContext: context, isComplete: true, completion: .idempotent)
        scheduleBeat()
    }

    private func receive() {
        connection.receiveMessage { [weak self] data, context, _, error in
            guard let self = self, !self.closed else { return }
            if error != nil {
                self.finish()
                return
            }
            self.lastHeard = Date()
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            let opcode = metadata?.opcode
            if opcode == .close {
                self.finish()
                return
            }
            if let data = data, !data.isEmpty {
                // Pings and pongs carry a few bytes too. Only real messages are frames.
                if opcode == .binary || opcode == .text {
                    self.onData?(data)
                }
            } else if opcode != .ping && opcode != .pong {
                // Nothing came and it was not a keep-alive: the other side has gone.
                self.finish()
                return
            }
            self.receive()
        }
    }

    private func finish() {
        guard !closed else { return }
        closed = true
        timeout?.cancel()
        timeout = nil
        connection.cancel()
        onClose?()
    }
}

// MARK: The leader

/// The phone running the game: lists itself nearby and keeps every screen showing what its
/// big screen would show. Any number of screens can watch at once.
@Observable
final class ScreenCaster {
    /// Screens showing this phone's game right now.
    private(set) var screens = 0
    /// This phone can't be found nearby: Wi-Fi is off, or Local Network access is turned off.
    private(set) var trouble = false
    /// The name screens see in their list.
    let name: String

    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private let network: Bool
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var pipes: [ScreenPipe] = []
    @ObservationIgnored private var lastFrame: ScreenFrame?
    @ObservationIgnored private var lastData: Data?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var restarts = 0
    @ObservationIgnored private var running = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// How many times in a row the listener is opened again after it fails.
    static let maxRestarts = 5

    /// `network` false keeps it off the network (the UI walkthrough).
    init(model: AppModel, network: Bool = true) {
        self.model = model
        self.network = network
        self.name = ScreenNet.leaderName(model)
    }

    /// What the Connect a screen card says about the screens.
    var status: String {
        if trouble && screens == 0 {
            return L("screen.cast.trouble")
        }
        switch screens {
        case 0: return L("screen.cast.waiting")
        case 1: return L("screen.cast.one")
        default: return L("screen.cast.many", ["n": String(screens)])
        }
    }

    func start() {
        guard !running else { return }
        running = true
        ScreenNet.casting = true
        model?.party?.refreshTV()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.stop()
        })
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.wake()
        })
        if network {
            listen()
        }
    }

    func stop() {
        guard running else { return }
        running = false
        ScreenNet.casting = false
        timer?.invalidate()
        timer = nil
        closeListener()
        let all = pipes
        pipes = []
        for pipe in all {
            pipe.onReady = nil
            pipe.onClose = nil
            pipe.close()
        }
        if screens != 0 {
            screens = 0
        }
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers = []
    }

    /// Back from the background: open the listener again if it gave up meanwhile.
    private func wake() {
        guard running, network, trouble else { return }
        restarts = 0
        listen()
    }

    private func closeListener() {
        guard let listener = listener else { return }
        listener.stateUpdateHandler = nil
        listener.newConnectionHandler = nil
        listener.cancel()
        self.listener = nil
    }

    private func listen() {
        closeListener()
        do {
            let listener = try NWListener(using: ScreenNet.parameters())
            listener.service = NWListener.Service(name: name, type: ScreenNet.service)
            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                guard let self = self else { return }
                switch state {
                case .ready:
                    self.restarts = 0
                    if self.trouble {
                        self.trouble = false
                    }
                case .waiting:
                    if !self.trouble {
                        self.trouble = true
                    }
                case .failed:
                    self.trouble = true
                    // Try again in a moment, a few times, as long as nobody opened a new listener meanwhile.
                    guard self.restarts < ScreenCaster.maxRestarts else { return }
                    self.restarts += 1
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                        guard let self = self, self.running, let listener = listener, self.listener === listener else { return }
                        self.listen()
                    }
                default:
                    break
                }
            }
            self.listener = listener
            listener.start(queue: .main)
        } catch {
            trouble = true
        }
    }

    private func accept(_ connection: NWConnection) {
        guard running else {
            connection.cancel()
            return
        }
        let pipe = ScreenPipe(connection: connection)
        pipe.onReady = { [weak self, weak pipe] in
            guard let self = self, let pipe = pipe else { return }
            self.joined(pipe)
        }
        pipe.onClose = { [weak self, weak pipe] in
            guard let self = self, let pipe = pipe else { return }
            self.left(pipe)
        }
        pipes.append(pipe)
        pipe.start()
    }

    private func joined(_ pipe: ScreenPipe) {
        count()
        // A party room only keeps its table view while something is watching it.
        model?.party?.refreshTV()
        tick(newcomer: pipe)
        startTimer()
    }

    private func left(_ pipe: ScreenPipe) {
        pipes.removeAll { $0 === pipe }
        count()
        if screens == 0 {
            timer?.invalidate()
            timer = nil
        }
    }

    private func count() {
        let ready = pipes.filter { $0.isReady }.count
        if screens != ready {
            screens = ready
        }
    }

    private func startTimer() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: ScreenNet.interval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        // Common modes, so the screens keep up while someone scrolls on this phone.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Sends the big screen to every screen when it changed. A screen that just connected
    /// gets the latest picture straight away either way.
    private func tick(newcomer: ScreenPipe? = nil) {
        guard running, let model = model else { return }
        let frame = ScreenFrame.current(model: model)
        if frame != lastFrame || lastData == nil {
            guard let data = try? JSONEncoder().encode(frame) else { return }
            lastFrame = frame
            lastData = data
            for pipe in pipes where pipe.isReady {
                pipe.send(data)
            }
        } else if let newcomer = newcomer, let data = lastData {
            newcomer.send(data)
        }
    }
}

// MARK: The screen

/// An iPad or a phone being the screen: finds the leaders nearby, shows one of them,
/// and keeps trying when the connection drops.
@Observable
final class ScreenWatcher {
    enum Stage: Equatable {
        /// Listing the leaders nearby.
        case finding
        /// A leader was picked and nothing has arrived yet.
        case connecting
        case showing
        /// The connection dropped. The last picture stays up while it tries again.
        case lost
    }

    private(set) var stage = Stage.finding
    private(set) var leaders: [FoundRoom] = []
    /// The last picture the leader sent.
    private(set) var frame: ScreenFrame?
    /// This device can't look around: Wi-Fi is off, or Local Network access is turned off.
    private(set) var blocked = false
    /// The leader sent something this version can't read.
    private(set) var mismatch = false
    /// The leader's name, without the number.
    private(set) var leaderName = ""

    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var browserRestarts = 0
    @ObservationIgnored private var pipe: ScreenPipe?
    @ObservationIgnored private var chosen: FoundRoom?
    @ObservationIgnored private var retryWork: DispatchWorkItem?
    @ObservationIgnored private var retries = 0
    @ObservationIgnored private var running = false

    /// `network` false never finds anything (the UI walkthrough).
    func start(network: Bool) {
        guard !running else { return }
        running = true
        if network {
            browse()
        }
    }

    func stop() {
        running = false
        retryWork?.cancel()
        retryWork = nil
        closeBrowser()
        drop()
    }

    func connect(_ leader: FoundRoom) {
        chosen = leader
        leaderName = leader.host
        mismatch = false
        retries = 0
        frame = nil
        stage = .connecting
        open()
    }

    /// Leaves this leader and goes back to the list.
    func findAnother() {
        chosen = nil
        retryWork?.cancel()
        retryWork = nil
        drop()
        frame = nil
        mismatch = false
        stage = .finding
    }

    private func drop() {
        guard let pipe = pipe else { return }
        pipe.onReady = nil
        pipe.onData = nil
        pipe.onClose = nil
        pipe.close()
        self.pipe = nil
    }

    private func open() {
        guard running, let chosen = chosen else { return }
        drop()
        // Use the fresh listing when there is one, in case the leader came back on a new address.
        let target = leaders.first { $0.name == chosen.name } ?? chosen
        let pipe = ScreenPipe(endpoint: target.endpoint)
        pipe.onReady = { [weak self] in
            self?.retries = 0
        }
        pipe.onData = { [weak self] data in
            self?.received(data)
        }
        pipe.onClose = { [weak self] in
            self?.lost()
        }
        self.pipe = pipe
        pipe.start()
    }

    private func received(_ data: Data) {
        guard let next = try? JSONDecoder().decode(ScreenFrame.self, from: data) else {
            if !mismatch {
                mismatch = true
            }
            return
        }
        if mismatch {
            mismatch = false
        }
        if frame != next {
            frame = next
        }
        if stage != .showing {
            stage = .showing
        }
    }

    /// The connection dropped: keep the last picture up and try again, sooner at first.
    private func lost() {
        pipe = nil
        guard running, chosen != nil else { return }
        let next: Stage = frame == nil ? .connecting : .lost
        if stage != next {
            stage = next
        }
        retries += 1
        let delay = min(Double(retries), 4)
        let work = DispatchWorkItem { [weak self] in
            self?.open()
        }
        retryWork?.cancel()
        retryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func closeBrowser() {
        guard let browser = browser else { return }
        browser.stateUpdateHandler = nil
        browser.browseResultsChangedHandler = nil
        browser.cancel()
        self.browser = nil
    }

    private func browse() {
        closeBrowser()
        let browser = NWBrowser(for: .bonjour(type: ScreenNet.service, domain: nil), using: ScreenNet.parameters())
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            var found: [FoundRoom] = []
            for result in results {
                if case let .service(name, _, _, _) = result.endpoint {
                    found.append(FoundRoom(name: name, endpoint: result.endpoint))
                }
            }
            self?.leaders = found.sorted { $0.name < $1.name }
        }
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                self.browserRestarts = 0
                if self.blocked {
                    self.blocked = false
                }
            case .waiting:
                // Usually Local Network access is off. The browser carries on by itself once it is allowed.
                if !self.blocked {
                    self.blocked = true
                }
            case .failed:
                self.blocked = true
                guard self.browserRestarts < 5 else { return }
                self.browserRestarts += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                    guard let self = self, self.running, let browser = browser, self.browser === browser else { return }
                    self.browse()
                }
            default:
                break
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }
}

/// Full screen on the device being the screen: pick a game nearby, then show it big.
/// Nothing on it makes a sound or buzzes; the phone running the game does that.
struct ScreenModeView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var watcher = ScreenWatcher()
    @State private var wasAwake = false
    /// Joined the only game nearby by itself once. After Find another, the list stays up.
    @State private var autoJoined = false

    var body: some View {
        ZStack {
            if let frame = watcher.frame {
                ScreenFrameView(frame: frame)
                    .allowsHitTesting(false)
                    .opacity(watcher.stage == .lost ? 0.35 : 1)
                    .animation(.easeInOut(duration: 0.3), value: watcher.stage)
                if watcher.stage == .lost {
                    reconnecting
                        .transition(.opacity)
                }
            } else {
                ScreenBackground()
                finder
            }
        }
        .overlay(alignment: .topTrailing) {
            closeButton
        }
        .environment(\.partyOnTV, true)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            wasAwake = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
            watcher.start(network: !AppModel.isUITest)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = wasAwake
            watcher.stop()
        }
        .onChange(of: watcher.leaders.count) {
            // One game nearby: no need to make anyone tap it.
            guard !autoJoined, watcher.stage == .finding, watcher.leaders.count == 1, let only = watcher.leaders.first else { return }
            autoJoined = true
            watcher.connect(only)
        }
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Glyph("close", size: 15)
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.black.opacity(0.25)))
                .opacity(0.45)
        }
        .buttonStyle(.plain)
        .padding(14)
        .accessibilityLabel(L("screen.close"))
        .accessibilityIdentifier("screen-close")
    }

    /// The list of games nearby, or the wait while one connects.
    private var finder: some View {
        ScrollView {
            VStack(spacing: 16) {
                StickerIcon(name: "Icon-radar", size: 120)
                    .partyPop()
                Text(L("screen.find.title"))
                    .font(Theme.rounded(34, .black))
                    .hardShadow(3)
                    .multilineTextAlignment(.center)
                Text(L("screen.find.detail"))
                    .font(Theme.rounded(17, .bold))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if watcher.blocked {
                    Text(L("screen.find.blocked"))
                        .font(Theme.rounded(15, .heavy))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                        .frame(maxWidth: .infinity)
                        .sticker(Theme.danger, radius: 18, depth: 3, line: 2.5)
                }
                if watcher.stage == .connecting {
                    connecting
                } else if watcher.leaders.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(1.3)
                        Text(L("screen.find.none"))
                            .font(Theme.rounded(16, .heavy))
                            .opacity(0.8)
                    }
                    .padding(.top, 18)
                } else {
                    ForEach(watcher.leaders) { leader in
                        Button {
                            watcher.connect(leader)
                        } label: {
                            leaderRow(leader)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("screen-leader")
                    }
                    .padding(.top, 6)
                }
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 28)
            .padding(.vertical, 40)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func leaderRow(_ leader: FoundRoom) -> some View {
        HStack(spacing: 14) {
            StickerIcon(name: "Icon-phone", size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(leader.host)
                    .font(Theme.rounded(24, .black))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(L("screen.find.pick"))
                    .font(Theme.rounded(14, .bold))
                    .opacity(0.7)
            }
            Spacer(minLength: 0)
            Glyph("chevron", size: 18)
                .opacity(0.6)
        }
        .foregroundStyle(Theme.ink)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(Theme.paper, radius: 22, depth: 5)
        .padding(.bottom, 5)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var connecting: some View {
        VStack(spacing: 14) {
            ProgressView()
                .tint(.white)
                .scaleEffect(1.3)
            Text(L("screen.connecting", ["name": watcher.leaderName]))
                .font(Theme.rounded(20, .black))
                .multilineTextAlignment(.center)
            if watcher.mismatch {
                Text(L("screen.mismatch"))
                    .font(Theme.rounded(15, .bold))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(L("screen.lost.other")) {
                watcher.findAnother()
            }
            .buttonStyle(BigButtonStyle.white)
            .accessibilityIdentifier("screen-find-another")
            .padding(.top, 6)
        }
        .padding(.top, 18)
    }

    /// Over the dimmed last picture while the connection comes back.
    private var reconnecting: some View {
        VStack(spacing: 14) {
            StickerIcon(name: "Icon-unplugged", size: 96)
                .partyPop()
            Text(L("screen.lost.title"))
                .font(Theme.rounded(30, .black))
                .hardShadow(3)
            Text(L("screen.lost.detail", ["name": watcher.leaderName]))
                .font(Theme.rounded(16, .bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(0.85)
            Button(L("screen.lost.other")) {
                watcher.findAnother()
            }
            .buttonStyle(BigButtonStyle.white)
            .accessibilityIdentifier("screen-find-another")
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: 440)
        .sticker(Theme.surface2, radius: 28, depth: 6)
        .padding(30)
    }
}

/// While this phone sends its game to screens nearby: how many are watching, and Stop.
struct ScreenCastBar: View {
    let caster: ScreenCaster
    let onStop: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Glyph("antenna", size: 18)
            Text(caster.status)
                .font(Theme.rounded(14, .heavy))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(action: onStop) {
                Text(L("screen.cast.stop"))
                    .font(Theme.rounded(14, .black))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .stickerCapsule(Theme.paper)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("screen-stop")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(Theme.surface, radius: 16, depth: 3, line: 2)
    }
}
