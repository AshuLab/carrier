import Foundation
import Network
import Testing
@testable import CarrierCore

/// A WebSocket server on loopback, built on Network.framework, that plays a service: it says `hello` (with the Authorization header it was given, so the test can
/// see it) and answers each request with `{"n": id}`.
private final class WebSocketServer: @unchecked Sendable {
    let listener: NWListener
    private let authorization = LockedBox("")
    private let queue = DispatchQueue(label: "ws-test-server")
    private let lock = NSLock()
    private var connections: [NWConnection] = []
    var port: UInt16 { listener.port?.rawValue ?? 0 }

    /// Without `pongs` it takes a ping and answers nothing, as a socket that died unseen.
    init(pongs: Bool = true) throws {
        let options = NWProtocolWebSocket.Options()
        options.autoReplyPing = pongs
        let authorization = authorization
        options.setClientRequestHandler(queue) { _, headers in
            authorization.set(headers.first { $0.name.lowercased() == "authorization" }?.value ?? "")
            return NWProtocolWebSocket.Response(status: .accept, subprotocol: nil)
        }
        let parameters = NWParameters.tcp
        parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { [self] connection in
            lock.withLock { connections.append(connection) }
            connection.start(queue: queue)
            say(connection, #"{"event":"hello","protocol":3}"#)
            receive(connection)
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success else { throw ControlError.timeout }
    }

    func stop() {
        listener.cancel()
        lock.withLock { connections.forEach { $0.cancel() } }
    }

    /// Says `text` to everyone connected, unasked.
    func broadcast(_ text: String) { lock.withLock { connections }.forEach { say($0, text) } }

    private func say(_ connection: NWConnection, _ text: String) {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "text", metadata: [metadata])
        connection.send(content: Data(text.utf8), contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
    }

    private func receive(_ connection: NWConnection) {
        connection.receiveMessage { [self] data, _, _, error in
            guard error == nil, let data else { return }
            if let id = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["id"] as? Int { say(connection, ok(id, #"{"n":\#(id),"authorization":"\#(authorization.get())"}"#)) }
            receive(connection)
        }
    }
}

@Test func aConnectionOverTheWebSocketTransportAsksAndIsAnsweredWithTheTokenAsABearer() async throws {
    let server = try WebSocketServer()
    defer { server.stop() }
    let url = try #require(URL(string: "ws://127.0.0.1:\(server.port)/sessions"))
    let transport = WebSocketTransport(url: url, token: "t0ken")
    let connection = try await ServiceConnection.open(transport)
    let first: Counted = try await connection.request("count", Ask(name: "x"))
    let second: Counted = try await connection.request("count", Ask(name: "x"))
    #expect(first.n == 1)
    #expect(second.n == 2)
    await connection.close()
}

@Test func theTokenTravelsInTheAuthorizationHeader() async throws {
    let server = try WebSocketServer()
    defer { server.stop() }
    let transport = WebSocketTransport(url: try #require(URL(string: "ws://127.0.0.1:\(server.port)/sessions")), token: "t0ken")
    defer { transport.close() }
    var replies = transport.messages.makeAsyncIterator()
    _ = try await replies.next()
    try await transport.send(Data(#"{"id":5,"cmd":"x"}"#.utf8))
    let reply = try #require(try await replies.next())
    let data = (try? JSONSerialization.jsonObject(with: reply) as? [String: Any])?["data"] as? [String: Any]
    #expect(data?["authorization"] as? String == "Bearer t0ken")
}

@Test func nobodyListeningIsAClosedConnection() async throws {
    let transport = WebSocketTransport(url: try #require(URL(string: "ws://127.0.0.1:1/sessions")), token: "t")
    await #expect(throws: ControlError.closed) { for try await _ in transport.messages {} }
}

// Liveness.

private func transport(to server: WebSocketServer, idle: Duration, patience: Duration) throws -> WebSocketTransport {
    WebSocketTransport(url: try #require(URL(string: "ws://127.0.0.1:\(server.port)/sessions")), token: "", idle: idle, patience: patience)
}

@Test func aServerThatStopsAnsweringPingsEndsTheTransport() async throws {
    let server = try WebSocketServer(pongs: false)
    defer { server.stop() }
    let transport = try transport(to: server, idle: .milliseconds(100), patience: .milliseconds(200))
    defer { transport.close() }
    await #expect(throws: ControlError.closed) { for try await _ in transport.messages {} }
    #expect(transport.isOpen == false)
}

@Test func aServerThatAnswersPingsKeepsTheTransportPastSeveralIntervals() async throws {
    let server = try WebSocketServer()
    defer { server.stop() }
    let transport = try transport(to: server, idle: .milliseconds(50), patience: .seconds(1))
    defer { transport.close() }
    try await Task.sleep(for: .milliseconds(2500))
    #expect(transport.isOpen)
}

@Test func aMessageCountsAsProofOfLife() async throws {
    let server = try WebSocketServer(pongs: false)
    defer { server.stop() }
    let transport = try transport(to: server, idle: .seconds(60), patience: .seconds(60))
    defer { transport.close() }
    var messages = transport.messages.makeAsyncIterator()
    _ = try await messages.next()
    let probe = Task { await transport.probe(within: .seconds(10)) }
    try await Task.sleep(for: .milliseconds(100))
    server.broadcast(#"{"event":"changed"}"#)
    await probe.value
    #expect(transport.isOpen)
}
