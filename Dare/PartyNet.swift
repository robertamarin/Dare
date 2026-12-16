import Foundation
import Network

// Phones in the same room find each other with Bonjour and talk over a local WebSocket.
// No server and no accounts: it works on the same Wi-Fi, or phone to phone when Wi-Fi is off,
// because peer to peer is switched on.

enum PartyNet {
    /// Must match NSBonjourServices in Info.plist.
    static let service = "_dareparty._tcp"

    static func parameters() -> NWParameters {
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let socket = NWProtocolWebSocket.Options()
        socket.autoReplyPing = true
        parameters.defaultProtocolStack.applicationProtocols.insert(socket, at: 0)
        return parameters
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
    private let connection: NWConnection
    private var closed = false
    var onMessage: ((PartyMessage) -> Void)?
    var onClose: (() -> Void)?
    var onReady: (() -> Void)?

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
                self.onReady?()
            case .failed, .cancelled:
                self.finish()
            default:
                break
            }
        }
        connection.start(queue: .main)
        receive()
    }

    func send(_ message: PartyMessage) {
        guard !closed, let data = try? JSONEncoder().encode(message) else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .binary)
        let context = NWConnection.ContentContext(identifier: "party", metadata: [metadata])
        connection.send(content: data, contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
    }

    func close() {
        guard !closed else { return }
        closed = true
        connection.cancel()
    }

    private func receive() {
        connection.receiveMessage { [weak self] data, context, _, error in
            guard let self = self, !self.closed else { return }
            if error != nil {
                self.finish()
                return
            }
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            if metadata?.opcode == .close {
                self.finish()
                return
            }
            if let data = data, !data.isEmpty {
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
        connection.cancel()
        onClose?()
    }
}

/// The host's side: makes the room visible nearby and takes in new phones.
final class PartyServer {
    private var listener: NWListener?
    var onLink: ((PartyLink) -> Void)?
    var onFailed: (() -> Void)?

    func start(name: String) {
        do {
            let listener = try NWListener(using: PartyNet.parameters())
            listener.service = NWListener.Service(name: name, type: PartyNet.service)
            listener.newConnectionHandler = { [weak self] connection in
                let link = NetLink(connection: connection)
                self?.onLink?(link)
                link.start()
            }
            listener.stateUpdateHandler = { [weak self] state in
                if case .failed = state {
                    self?.onFailed?()
                }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            onFailed?()
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }
}

/// The guest's side: lists the rooms open nearby.
final class PartyFinder {
    private var browser: NWBrowser?
    var onRooms: (([FoundRoom]) -> Void)?

    func start() {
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
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }
}
