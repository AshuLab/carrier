import Foundation
import Network

/// The front door of a fixture host that plays `carrier server`'s gateway (src/connection/remote/gateway.ts): a plain TCP listener that answers `GET /info` itself and turns a request with no accepted token away with a 401,
/// and hands a WebSocket upgrade to the fixture host behind it, byte for byte. With a `token`, only `Authorization: Bearer <token>` gets in; without one, any caller does (an own device of the owner's Tailscale account).
final class FixtureGate: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "fixture-gate")
    private let lock = NSLock()
    private var open: [NWConnection] = []
    private var stopped = false
    private var infoReads = 0
    private let behind: NWEndpoint.Port
    private var engine: FixtureEngine?
    private let token: String?
    private let info: Data
    var port: UInt16 { listener.port?.rawValue ?? 0 }
    /// How many `GET /info` were answered: the tests of a screen that must not look at it.
    var infoAsked: Int { lock.withLock { infoReads } }

    /// `protocolVersion`, `serverId` and `version` are what `/info` answers; `behind` is the port of the fixture host's own WebSocket, and `engine` what `/engine` goes to.
    init(behind: UInt16, engine: FixtureEngine? = nil, token: String?, protocolVersion: Int = 3, serverId: String, version: String = "fixture") throws {
        guard let port = NWEndpoint.Port(rawValue: behind) else { throw ControlError.badLine }
        self.behind = port
        self.token = token
        self.engine = engine
        info = try JSONSerialization.data(withJSONObject: ["protocol": protocolVersion, "serverId": serverId, "version": version, "services": ["engine": engine != nil, "sessions": true]] as [String: Any])
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { [self] connection in
            guard lock.withLock({ if stopped == false { open.append(connection) }; return stopped == false }) else { return connection.cancel() }
            connection.start(queue: queue)
            readHead(connection, head: Data())
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success else { throw ControlError.timeout }
    }

    func stop() {
        let connections = lock.withLock { () -> [NWConnection] in
            stopped = true
            return open
        }
        listener.cancel()
        connections.forEach { $0.cancel() }
        stopEngine()
    }

    /// Fleet is stopped on that host, which goes on answering.
    func stopEngine() { lock.withLock { defer { engine = nil }; return engine }?.stop() }

    /// Reads until the request's head is whole (a request is a few hundred bytes; a head that does not end in 16 KB is no request).
    private func readHead(_ connection: NWConnection, head: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [self] data, _, _, error in
            guard error == nil, let data else { return connection.cancel() }
            let head = head + data
            guard let end = head.range(of: Data("\r\n\r\n".utf8)) else {
                return head.count < 16384 ? readHead(connection, head: head) : connection.cancel()
            }
            answer(connection, request: String(decoding: head[..<end.lowerBound], as: UTF8.self), head: head)
        }
    }

    private func answer(_ connection: NWConnection, request: String, head: Data) {
        let lines = request.components(separatedBy: "\r\n")
        let authorization = lines.dropFirst().compactMap { line -> String? in
            guard let colon = line.firstIndex(of: ":"), line[..<colon].lowercased() == "authorization" else { return nil }
            return line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }.first
        if let token, authorization != "Bearer \(token)" { return finish(connection, status: "401 Unauthorized") }
        if lines.first?.hasPrefix("GET /info ") == true {
            lock.withLock { infoReads += 1 }
            return finish(connection, status: "200 OK", body: info)
        }
        guard lines.first?.hasPrefix("GET /engine ") == true else { return pipe(connection, to: behind, head: head) }
        guard let port = lock.withLock({ engine?.port }).flatMap(NWEndpoint.Port.init(rawValue:)) else { return finish(connection, status: "503 Service Unavailable") }
        pipe(connection, to: port, head: head)
    }

    private func finish(_ connection: NWConnection, status: String, body: Data = Data()) {
        let type = body.isEmpty ? "" : "Content-Type: application/json\r\n"
        let reply = Data("HTTP/1.1 \(status)\r\n\(type)Content-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8) + body
        connection.send(content: reply, completion: .contentProcessed { _ in connection.cancel() })
    }

    /// The upgrade goes to the host behind with the head already read, and what each side says after goes to the other.
    private func pipe(_ connection: NWConnection, to port: NWEndpoint.Port, head: Data) {
        let upstream = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        guard lock.withLock({ if stopped == false { open.append(upstream) }; return stopped == false }) else { return connection.cancel() }
        upstream.start(queue: queue)
        upstream.send(content: head, completion: .contentProcessed { _ in })
        forward(from: connection, to: upstream)
        forward(from: upstream, to: connection)
    }

    private func forward(from source: NWConnection, to target: NWConnection) {
        source.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [self] data, _, complete, error in
            if let data, data.isEmpty == false { target.send(content: data, completion: .contentProcessed { _ in }) }
            guard error == nil, complete == false else {
                source.cancel()
                return target.cancel()
            }
            forward(from: source, to: target)
        }
    }
}
