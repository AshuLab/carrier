import Foundation
import Network
@testable import CarrierCore

/// What a remote host did when the app opened its sessions service: it served it (saying `version`) or the gateway in front of it refused with an HTTP status
/// (401 for a token it did not accept, 503 for a sessions service that is not running).
enum RemoteHostAnswer {
    case serving(version: String)
    case status(Int)
}

/// A remote host on loopback for the tests of the host connections: a WebSocket that says hello and answers `list` with the sessions the test sets, or a plain TCP port that answers every
/// request with an HTTP status, as `carrier server`'s gateway does when it refuses. It counts what it was asked.
final class RemoteHostServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "remote-host-test-server")
    private let lock = NSLock()
    private var connections: [NWConnection] = []
    private var activeIds: [String] = []
    private var asked: [String: Int] = [:]
    private var askers: Set<ObjectIdentifier> = []
    private var subscriptions: [ObjectIdentifier: (sessions: Bool, ids: [String])] = [:]
    private var revision = 1
    private var received: [(cmd: String, ids: [String])] = []
    private let live: Bool
    private let can: [String]
    var port: UInt16 { listener.port?.rawValue ?? 0 }
    var url: String { "ws://127.0.0.1:\(port)" }

    /// `live`: the hello lists `liveUpdates`, `subscribe` is answered (what each connection subscribed to is kept) and `notifySessions` pushes; `events` answers a session with nothing yet.
    /// `can`: more requests the hello lists (`archive`, `send`...); each is answered with an empty reply, and `deletePreview` with no previews. `requests` says what was asked of the session ids.
    init(_ answer: RemoteHostAnswer, sessions: [String] = [], live: Bool = false, can: [String] = []) throws {
        activeIds = sessions
        self.live = live
        self.can = can
        let parameters: NWParameters
        switch answer {
        case .serving:
            let options = NWProtocolWebSocket.Options()
            options.autoReplyPing = true
            parameters = NWParameters.tcp
            parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
        case .status:
            parameters = NWParameters.tcp
        }
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { [self] connection in
            lock.withLock { connections.append(connection) }
            connection.start(queue: queue)
            switch answer {
            case .serving(let version):
                say(connection, #"{"event":"hello","protocol":1,"version":"\#(version)","capabilities":["agents","list","events"\#(live ? ",\"liveUpdates\"" : "")\#(can.map { ",\"\($0)\"" }.joined())]}"#)
                receive(connection)
            case .status(let code):
                connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { _, _, _, _ in
                    let head = "HTTP/1.1 \(code) Refused\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                    connection.send(content: Data(head.utf8), completion: .contentProcessed { _ in connection.cancel() })
                }
            }
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success else { throw ControlError.timeout }
    }

    func set(sessions: [String]) { lock.withLock { activeIds = sessions } }
    /// What each connection last subscribed to, as `(sessions, ids)`.
    var subscribed: [(sessions: Bool, ids: [String])] { lock.withLock { Array(subscriptions.values) } }

    /// The list changed: a notice to each connection that subscribed to it.
    func notifySessions() {
        let (rev, targets) = lock.withLock { () -> (Int, [NWConnection]) in
            revision += 1
            return (revision, connections.filter { subscriptions[ObjectIdentifier($0)]?.sessions == true })
        }
        targets.forEach { say($0, #"{"event":"changed","topic":"sessions","rev":\#(rev)}"#) }
    }
    /// The requests that named sessions, in order: the command and the session ids it carried.
    var requests: [(cmd: String, ids: [String])] { lock.withLock { received } }
    /// The session ids `command` was asked of.
    func ids(of command: String) -> [String] { lock.withLock { received.filter { $0.cmd == command }.flatMap(\.ids) } }
    func asks(_ command: String) -> Int { lock.withLock { asked[command, default: 0] } }
    /// How many connections have asked something: the `GET /info` the app makes to read the server's id is not one.
    var connectionsAsking: Int { lock.withLock { askers.count } }

    func stop() {
        listener.cancel()
        lock.withLock { connections.forEach { $0.cancel() } }
    }

    private func say(_ connection: NWConnection, _ text: String) {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "text", metadata: [metadata])
        connection.send(content: Data(text.utf8), contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
    }

    private func receive(_ connection: NWConnection) {
        connection.receiveMessage { [self] data, _, _, error in
            guard error == nil, let data else { return }
            if let request = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let id = request["id"] as? Int, let command = request["cmd"] as? String {
                let named = (request["sessionId"] as? String).map { [$0] } ?? request["sessionIds"] as? [String] ?? []
                lock.withLock {
                    asked[command, default: 0] += 1
                    askers.insert(ObjectIdentifier(connection))
                    if named.isEmpty == false, command != "subscribe" { received.append((command, named)) }
                }
                if command == "subscribe" {
                    lock.withLock { subscriptions[ObjectIdentifier(connection)] = (request["sessions"] as? Bool ?? false, request["sessionIds"] as? [String] ?? []) }
                    say(connection, ok(id, #"{"rev":1,"cursors":{}}"#))
                    receive(connection)
                    return
                }
                if command == "deletePreview" {
                    say(connection, ok(id, #"{"sessions":[]}"#))
                    receive(connection)
                    return
                }
                if command == "events" {
                    say(connection, ok(id, #"{"events":[],"cursor":0,"streaming":"","session":{"state":"idle","live":true,"agent":"claude","archived":false}}"#))
                    receive(connection)
                    return
                }
                let archived = request["archived"] as? Bool ?? false
                let rows = lock.withLock { archived ? [] : activeIds }.map {
                    #"{"id":"\#($0)","agent":"claude","harness":"claude","folder":"/w","title":"t","state":"idle","createdAt":1,"lastActiveAt":2,"archived":false,"live":true}"#
                }.joined(separator: ",")
                say(connection, ok(id, #"{"sessions":[\#(rows)]}"#))
            }
            receive(connection)
        }
    }
}
