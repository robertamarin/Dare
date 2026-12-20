import Foundation
import Network
import UIKit

// Phones in the same room find each other with Bonjour and talk over a local WebSocket.
// No server and no accounts: it works best on the same Wi-Fi. With no Wi-Fi around, phones
// can still reach each other directly as long as Wi-Fi is switched on, because peer to peer is on.

enum PartyNet {
    /// Must match NSBonjourServices in Info.plist.
    static let service = "_dareparty._tcp"
    /// The biggest message a phone takes in. A view full of Sketchy drawings fits with room to spare.
    static let maxMessage = 4 << 20

    static func parameters() -> NWParameters {
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let socket = NWProtocolWebSocket.Options()
        socket.autoReplyPing = true
        socket.maximumMessageSize = maxMessage
        parameters.defaultProtocolStack.applicationProtocols.insert(socket, at: 0)
        return parameters
    }

    /// The id that lets this phone get its seat back after a dropped connection. The vendor id
    /// belongs to this phone and never moves to another one in a backup, unlike a saved setting.
    /// The saved id is only used when the system has no vendor id to give.
    static func deviceID(fallback: String) -> String {
        UIDevice.current.identifierForVendor?.uuidString ?? fallback
    }
}

/// Keeps the host's room going for a little while after the phone locks or the app is switched away,
/// so a quick look at a text doesn't end the party.
enum PartyBackground {
    private static var task = UIBackgroundTaskIdentifier.invalid

    static func begin() {
        guard task == .invalid else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: "PartyRoom") {
            PartyBackground.end()
        }
    }

    static func end() {
        guard task != .invalid else { return }
        let ending = task
        task = .invalid
        UIApplication.shared.endBackgroundTask(ending)
    }
}

/// A room someone has opened nearby.
struct FoundRoom: Identifiable, Equatable {
    /// The Bonjour name, "Sam #4821".
    let name: String
    let endpoint: NWEndpoint

    var id: String { name }

    /// The host's name, without the room number.
    var host: String {
        guard let mark = name.range(of: " #", options: .backwards) else { return name }
        return String(name[..<mark.lowerBound])
    }

    /// The four digit room number.
    var code: String {
        guard let mark = name.range(of: " #", options: .backwards) else { return "" }
        return String(name[mark.upperBound...])
    }
}

/// One connection to another phone.
final class NetLink: PartyLink {
    /// Each side pings the other this often...
    static let beat: TimeInterval = 3
    /// ...and gives up on a phone that has said nothing for this long. Short, because getting
    /// back in is quick and keeps the seat, while a dead line that looks alive loses taps.
    static let silence: TimeInterval = 9
    /// How long the other phone gets to answer when this one asks "still there?".
    static let probeTimeout: TimeInterval = 2
    /// How long a new connection may take to open at all.
    static let openTimeout: TimeInterval = 12
    /// How long it may sit waiting for a way through to the other phone.
    static let waitTimeout: TimeInterval = 8

    private let connection: NWConnection
    private var closed = false
    private var ready = false
    private var waited = false
    private var lastHeard = Date()
    private var lastBeat = Date()
    /// When this phone last asked "still there?" and is still waiting for the answer.
    private var probeAsked: Date?
    private var timeout: DispatchWorkItem?
    var onMessage: ((PartyMessage) -> Void)?
    var onClose: (() -> Void)?
    var onReady: (() -> Void)?
    /// For the tests: the line goes dead without either side being told, the way Wi-Fi does it.
    /// Nothing goes out and nothing that comes in is heard.
    var muted = false

    init(connection: NWConnection) {
        self.connection = connection
    }

    convenience init(endpoint: NWEndpoint) {
        self.init(connection: NWConnection(to: endpoint, using: PartyNet.parameters()))
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                guard !self.ready else { return }
                self.ready = true
                self.timeout?.cancel()
                self.timeout = nil
                self.lastHeard = Date()
                self.lastBeat = Date()
                self.onReady?()
                self.scheduleBeat()
            case .waiting:
                // No way through to the other phone yet. Give it a few seconds, not forever.
                if !self.ready && !self.waited {
                    self.waited = true
                    self.giveUp(after: NetLink.waitTimeout)
                }
            case .failed, .cancelled:
                self.finish()
            default:
                break
            }
        }
        giveUp(after: NetLink.openTimeout)
        connection.start(queue: .main)
        receive()
    }

    /// For the tests: the connection breaks right now, as if the other phone vanished.
    func drop() {
        finish()
    }

    func send(_ message: PartyMessage) {
        guard !closed, !muted, let data = try? JSONEncoder().encode(message) else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .binary)
        let context = NWConnection.ContentContext(identifier: "party", metadata: [metadata])
        connection.send(content: data, contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
    }

    /// Sends one last message, then closes once it has gone out, or after half a second at most.
    func sendAndClose(_ message: PartyMessage) {
        guard !closed else { return }
        closed = true
        timeout?.cancel()
        timeout = nil
        let connection = self.connection
        guard let data = try? JSONEncoder().encode(message) else {
            connection.cancel()
            return
        }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .binary)
        let context = NWConnection.ContentContext(identifier: "party", metadata: [metadata])
        connection.send(content: data, contentContext: context, isComplete: true, completion: .contentProcessed { _ in
            connection.cancel()
        })
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            connection.cancel()
        }
    }

    func close() {
        guard !closed else { return }
        closed = true
        timeout?.cancel()
        timeout = nil
        connection.cancel()
    }

    /// Closes the connection if it has not opened within `seconds`.
    private func giveUp(after seconds: TimeInterval) {
        timeout?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, !self.ready else { return }
            self.finish()
        }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func scheduleBeat() {
        DispatchQueue.main.asyncAfter(deadline: .now() + NetLink.beat) { [weak self] in
            self?.heartbeat()
        }
    }

    /// Pings the other phone, and lets go of it when it has gone quiet for too long.
    private func heartbeat() {
        guard !closed else { return }
        let now = Date()
        if probeAsked != nil {
            // A direct question is out. Its answer decides, not how long this phone was asleep.
            lastBeat = now
            ping()
            scheduleBeat()
            return
        }
        if now.timeIntervalSince(lastBeat) > NetLink.beat * 2 {
            // This phone was asleep, so the silence was ours. Give the other phone a fresh chance to answer.
            lastHeard = now
        }
        lastBeat = now
        guard now.timeIntervalSince(lastHeard) <= NetLink.silence else {
            finish()
            return
        }
        ping()
        scheduleBeat()
    }

    private func ping() {
        guard !muted else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .ping)
        metadata.setPongHandler(.main) { [weak self] error in
            guard error == nil, let self = self else { return }
            self.lastHeard = Date()
        }
        let context = NWConnection.ContentContext(identifier: "ping", metadata: [metadata])
        connection.send(content: Data("ping".utf8), contentContext: context, isComplete: true, completion: .idempotent)
    }

    /// Asks the other phone "still there?" right now and lets go if no answer comes in a few
    /// seconds. Used when the app comes back on screen: a line that died while the phone was
    /// asleep can look alive for a long time otherwise.
    func probe() {
        guard !closed, ready else { return }
        let asked = Date()
        probeAsked = asked
        ping()
        DispatchQueue.main.asyncAfter(deadline: .now() + NetLink.probeTimeout) { [weak self] in
            guard let self = self, !self.closed else { return }
            if self.probeAsked == asked {
                self.probeAsked = nil
            }
            guard self.lastHeard < asked else { return }
            self.finish()
        }
    }

    private func receive() {
        connection.receiveMessage { [weak self] data, context, _, error in
            guard let self = self, !self.closed else { return }
            if error != nil {
                self.finish()
                return
            }
            if self.muted {
                self.receive()
                return
            }
            self.lastHeard = Date()
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            if metadata?.opcode == .close {
                self.finish()
                return
            }
            if let data = data, !data.isEmpty {
                // Pings and pongs carry a few bytes too; they simply don't read as a message.
                if let message = try? JSONDecoder().decode(PartyMessage.self, from: data) {
                    self.onMessage?(message)
                }
            } else if metadata?.opcode != .ping && metadata?.opcode != .pong {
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

/// The host's side: makes the room visible nearby and takes in new phones.
final class PartyServer {
    private var listener: NWListener?
    /// True while the room is listed nearby.
    private(set) var ready = false
    var onLink: ((PartyLink) -> Void)?
    var onReady: (() -> Void)?
    /// The network isn't there yet; the listener keeps trying by itself.
    var onWaiting: (() -> Void)?
    /// The listener stopped for good. Start a new one to open the room again.
    var onFailed: (() -> Void)?

    func start(name: String) {
        stop()
        do {
            let listener = try NWListener(using: PartyNet.parameters())
            listener.service = NWListener.Service(name: name, type: PartyNet.service)
            listener.newConnectionHandler = { [weak self] connection in
                let link = NetLink(connection: connection)
                self?.onLink?(link)
                link.start()
            }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self = self else { return }
                switch state {
                case .ready:
                    self.ready = true
                    self.onReady?()
                case .waiting:
                    self.ready = false
                    self.onWaiting?()
                case .failed:
                    self.ready = false
                    self.onFailed?()
                default:
                    break
                }
            }
            self.listener = listener
            listener.start(queue: .main)
        } catch {
            onFailed?()
        }
    }

    func stop() {
        ready = false
        guard let listener = listener else { return }
        listener.stateUpdateHandler = nil
        listener.newConnectionHandler = nil
        listener.cancel()
        self.listener = nil
    }
}

/// The guest's side: lists the rooms open nearby.
final class PartyFinder {
    private var browser: NWBrowser?
    private var restarts = 0
    var onRooms: (([FoundRoom]) -> Void)?
    /// True when this phone can't look for rooms at all: Wi-Fi is off, or Local Network access is turned off.
    var onBlocked: ((Bool) -> Void)?
    /// The browser stopped for good and needs starting again.
    private(set) var failed = false

    func start() {
        stop()
        failed = false
        let browser = NWBrowser(for: .bonjour(type: PartyNet.service, domain: nil), using: PartyNet.parameters())
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            var rooms: [FoundRoom] = []
            for result in results {
                if case let .service(name, _, _, _) = result.endpoint {
                    rooms.append(FoundRoom(name: name, endpoint: result.endpoint))
                }
            }
            self?.onRooms?(rooms.sorted { $0.name < $1.name })
        }
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                self.restarts = 0
                self.onBlocked?(false)
            case .waiting:
                // Usually Local Network access is off. The browser carries on by itself once it is allowed.
                self.onRooms?([])
                self.onBlocked?(true)
            case .failed:
                self.failed = true
                self.onRooms?([])
                self.onBlocked?(true)
                // Try again in a moment, a few times, as long as nobody started a new browser meanwhile.
                guard self.restarts < 5 else { return }
                self.restarts += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                    guard let self = self, let browser = browser, self.browser === browser else { return }
                    self.start()
                }
            default:
                break
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    /// Starts looking again if the last browser gave up.
    func wake() {
        guard failed else { return }
        restarts = 0
        start()
    }

    func stop() {
        guard let browser = browser else { return }
        browser.stateUpdateHandler = nil
        browser.browseResultsChangedHandler = nil
        browser.cancel()
        self.browser = nil
    }
}
