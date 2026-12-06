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
    var port: UInt16 { listener.port?.rawValue ?? 0 }
    var url: String { "ws://127.0.0.1:\(port)" }

    init(_ answer: RemoteHostAnswer, sessions: [String] = []) throws {
        activeIds = sessions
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
                say(connection, #"{"event":"hello","protocol":1,"version":"\#(version)","capabilities":["agents","list","events"]}"#)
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
                lock.withLock { asked[command, default: 0] += 1; askers.insert(ObjectIdentifier(connection)) }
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
