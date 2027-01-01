import Foundation
import Network
import Testing

@testable import CarrierCore

// The engine of a remote host, read over its WebSocket: `FixtureServer`'s engine behind a door that carries the lines, as `carrier server` does.

/// A WebSocket on loopback in front of a Unix socket.
private final class Door: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "engine-door")
    private let path: String
    private let lock = NSLock()
    private var open: [NWConnection] = []
    var url: URL { URL(string: "ws://127.0.0.1:\(listener.port?.rawValue ?? 0)/sessions")! }
    /// The connections there are now.
    var connections: Int { lock.withLock { open.count } }

    init(to path: String) throws {
        self.path = path
        let options = NWProtocolWebSocket.Options()
        options.autoReplyPing = true
        let parameters = NWParameters.tcp
        parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { [self] in serve($0) }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success else { throw ControlError.timeout }
    }

    func stop() {
        listener.cancel()
        cut()
    }

    /// The network drops every connection; new ones are taken.
    func cut() { lock.withLock { open }.forEach { $0.cancel() } }

    private func serve(_ connection: NWConnection) {
        guard let engine = try? UnixTransport.connect(path: path) else { return connection.cancel() }
        lock.withLock { open.append(connection) }
        connection.stateUpdateHandler = { [self] state in
            switch state {
            case .cancelled, .failed:
                engine.close()
                lock.withLock { open.removeAll { $0 === connection } }
            default: break
            }
        }
        connection.start(queue: queue)
        Task {
            for try await line in engine.messages {
                let context = NWConnection.ContentContext(identifier: "text", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
                connection.send(content: line, contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
            }
            connection.cancel()
        }
        receive(connection, engine)
    }

    private func receive(_ connection: NWConnection, _ engine: UnixTransport) {
        connection.receiveMessage { [self] data, _, _, error in
            guard error == nil, let data, data.isEmpty == false else { return connection.cancel() }
            Task {
                try? await engine.send(data)
                receive(connection, engine)
            }
        }
    }
}

private func until(_ done: @escaping () -> Bool) async -> Bool {
    for _ in 0..<1000 {
        if done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

/// What a listener of the link was told, in order.
private final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var states: [ConnectionState] = []
    private var task: Task<Void, Never>?
    private var over = false
    var all: [ConnectionState] { lock.withLock { states } }
    var running: Int { all.filter { if case .running = $0 { true } else { false } }.count }
    var ended: Bool { lock.withLock { over } }

    init(_ link: EngineLink) {
        let stream = link.states()
        task = Task {
            for await state in stream { lock.withLock { states.append(state) } }
            lock.withLock { over = true }
        }
    }

    func leave() { task?.cancel() }
}

private func link(_ url: URL, pace: TimeInterval = 0, safety: TimeInterval = 3600) -> EngineLink {
    let address = ServiceAddress.webSocket(url: url, token: "t0ken")
    return EngineLink(address: { address.sibling(.engine) }, pace: { pace }, retry: 0.02, safety: { safety }, log: { _ in })
}

private func engine(old: Bool = false) throws -> FixtureServer { try FixtureServer(fixtures: testPaths().fixtures.path, oldEngine: old) }

@Test func aRemoteEngineIsReadWhenItSaysSomethingChangedAndNotBefore() async throws {
    let server = try engine()
    defer { server.stop() }
    let door = try Door(to: server.socketPath)
    defer { door.stop() }
    let heard = Heard(link(door.url))
    #expect(await until { heard.running == 1 })
    try await Task.sleep(for: .milliseconds(150))
    #expect(server.engineRequests["snapshot"] == 1 && server.engineRequests["subscribe"] == 1)
    server.announceEngine()
    #expect(await until { server.engineRequests["snapshot"] == 2 })
    #expect(heard.all.allSatisfy { if case .running = $0 { true } else { false } })
}

@Test func anEngineOfThisMacIsReadOnItsNoticesToo() async throws {
    let server = try engine()
    defer { server.stop() }
    let link = EngineLink(address: { .unix(path: server.socketPath) }, pace: { 0 }, retry: 0.02, safety: { 3600 }, log: { _ in })
    let heard = Heard(link)
    #expect(await until { heard.running == 1 })
    server.announceEngine()
    #expect(await until { server.engineRequests["snapshot"] == 2 })
    link.refresh()
    #expect(await until { server.engineRequests["snapshot"] == 3 })
}

@Test func aBurstOfNoticesIsReadNoMoreOftenThanThePaceAndTheSafetyReadComesWithNone() async throws {
    let server = try engine()
    defer { server.stop() }
    let slow = EngineLink(address: { .unix(path: server.socketPath) }, pace: { 0.3 }, retry: 0.02, safety: { 3600 }, log: { _ in })
    let first = Heard(slow)
    #expect(await until { first.running == 1 })
    let start = Date()
    for _ in 0..<20 {
        server.announceEngine()
        try await Task.sleep(for: .milliseconds(10))
    }
    try await Task.sleep(for: .milliseconds(500))
    let reads = server.engineRequests["snapshot"] ?? 0
    #expect(reads >= 2 && Double(reads) <= 2 + Date().timeIntervalSince(start) / 0.3)
    first.leave()

    let safe = Heard(EngineLink(address: { .unix(path: server.socketPath) }, pace: { 0 }, retry: 0.02, safety: { 0.05 }, log: { _ in }))
    #expect(await until { safe.running >= 1 && (server.engineRequests["snapshot"] ?? 0) >= reads + 4 })
}

@Test(arguments: [true, false]) func aReadThatIsAskedForIsNotLostBehindANotice(asked: Bool) throws {
    let server = try engine()
    defer { server.stop() }
    let stop = StopFlag()
    var waits: [TimeInterval] = []
    ControlMonitor(
        address: { .unix(path: server.socketPath) }, pollEvery: { 1000 },
        wait: { seconds in
            waits.append(seconds)
            guard waits.count == 1 else { return false }
            // both come before the thread that waits has gone on
            server.announceEngine()
            Thread.sleep(forTimeInterval: 0.1)
            if asked { stop.hurry() } else { stop.wake() }
            return stop.wait(seconds)
        }, wake: stop.wake, hurried: stop.takeHurry, safety: { 3600 }, log: { _ in }, onChange: { _ in }
    ).run()
    #expect(server.engineRequests["snapshot"] == (asked ? 2 : 1), "a notice alone waits for the pace")
    #expect(waits.count == 2 && (waits[1] == 3600) == asked)
}

@Test func anEngineThatSaysNothingIsReadAtThePace() async throws {
    let server = try engine(old: true)
    defer { server.stop() }
    let door = try Door(to: server.socketPath)
    defer { door.stop() }
    let link = link(door.url, pace: 0.01)
    let heard = Heard(link)
    #expect(await until { (server.engineRequests["snapshot"] ?? 0) >= 4 })
    #expect(server.engineRequests["subscribe"] == nil)
    // out of sight it waits `unwatchedSeconds`, and coming back reads at once
    link.watch(false)
    try await Task.sleep(for: .milliseconds(100))
    let before = server.engineRequests["snapshot"]
    try await Task.sleep(for: .milliseconds(150))
    #expect(server.engineRequests["snapshot"] == before)
    link.watch(true)
    #expect(await until { (server.engineRequests["snapshot"] ?? 0) > (before ?? 0) + 2 })
    heard.leave()
}

@Test func theOpenEpicAndAnActionGoOverTheRemoteConnection() async throws {
    let server = try engine()
    defer { server.stop() }
    let door = try Door(to: server.socketPath)
    defer { door.stop() }
    let link = link(door.url)
    let got = LockedBox<EpicReply?>(nil)
    let poller = EpicPoller(arrivals: { 0 }, onUpdate: { _, data in if let reply = data.epic { got.set(reply) } })
    poller.onShow = { link.wakeTick() }
    link.setTick { try poller.poll($0) }
    let snapshot = try decodeSnapshot(Data(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot.json")))
    let epic = try #require(snapshot.epics.first)
    poller.show(EpicFocus(epic: EpicRef(repo: epic.repo, issue: epic.issue), epicRunning: true))
    #expect(await until { got.get() != nil })
    let asked = server.engineRequests["epic"] ?? 0
    server.announceEngine()
    #expect(await until { (server.engineRequests["epic"] ?? 0) > asked })
    let remote = ServiceAddress.webSocket(url: door.url, token: "").sibling(.engine)
    await Task.detached {
        let client = ControlClient.connect(remote)
        #expect(throws: Never.self) {
            _ = try client?.supportedHello()
            _ = try client?.request("pause")
        }
    }.value
    #expect(server.engineRequests["pause"] == 1)
    link.setTick(nil)
    #expect(await until { door.connections == 0 })
}

@Test func aRemoteConnectionNobodyUsesStaysOpen() async throws {
    let server = try engine()
    defer { server.stop() }
    let door = try Door(to: server.socketPath)
    defer { door.stop() }
    let client = try #require(ControlClient.connect(.webSocket(url: door.url, token: "t0ken"), timeout: 0.2, remoteTimeout: 0.2))
    defer { client.close() }
    // a busy machine may take longer than the limit to say hello
    #expect(await until { (try? client.hello()) != nil })
    try await Task.sleep(for: .milliseconds(600))
    #expect(!client.peerClosed && door.connections == 1)
}

@Test func aHostWithNoEngineReadsAsStoppedAndOneThatDoesNotAnswerAsUnreachable() async throws {
    let down = try RemoteHostServer(.status(503))
    defer { down.stop() }
    let stopped = Heard(link(try #require(URL(string: down.url))))
    #expect(await until { stopped.all.first == .stopped })
    let nobody = Heard(link(URL(string: "ws://127.0.0.1:1/sessions")!))
    #expect(await until { nobody.all.first == .unreachable })
}

@Test func aConnectionThatBreaksIsOpenedAgainAndLeavingClosesIt() async throws {
    let server = try engine()
    defer { server.stop() }
    let door = try Door(to: server.socketPath)
    defer { door.stop() }
    let link = link(door.url)
    let heard = Heard(link)
    #expect(await until { heard.running == 1 })
    door.cut()
    #expect(await until { heard.running == 2 })
    // the network's break is no news of the engine
    #expect(heard.all.count == 2)
    link.reconnect()
    #expect(await until { heard.running == 3 && door.connections == 1 })
    heard.leave()
    #expect(await until { door.connections == 0 })
    let again = Heard(link)
    #expect(await until { again.running == 1 })
    link.finish()
    #expect(await until { again.ended && door.connections == 0 })
}

@Test func aLineThatComesAsTheWaitEndsIsNoCrash() async throws {
    var pair: [Int32] = [0, 0]
    try #require(socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0)
    defer { Darwin.close(pair[1]) }
    let client = ControlClient(fd: pair[0])
    defer { client.close() }
    // there is always something to read, so the source fires while it is let go
    try #require(Darwin.write(pair[1], "x", 1) == 1)
    for _ in 0..<150_000 {
        try #require(client.onLine {}).cancel()
        // each holds a descriptor until its cancel is done, and the other tests need some
        let limit = Date().addingTimeInterval(60)
        while true {
            let next = dup(pair[1])
            if next >= 0 { Darwin.close(next) }
            if (0...200).contains(next) { break }
            try #require(Date() < limit)
            // not a block: the tests that hold them need the thread to end
            try await Task.sleep(for: .milliseconds(1))
        }
    }
}

@Test func aDescriptorThatCannotBeDuplicatedIsNotListenedOnAndIsNoCrash() {
    #expect(ControlClient(fd: -1).onLine {} == nil)
}
