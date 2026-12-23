import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures.path

private let hello = "{\"event\":\"hello\",\"protocol\":3,\"pid\":42,\"startedAt\":1000,\"version\":\"x\"}\n"

private func row(_ id: String, archived: Bool = false) -> String {
    "{\"id\":\"\(id)\",\"agent\":\"claude\",\"harness\":\"claude\",\"folder\":\"/w\",\"title\":\"t\",\"state\":\"idle\",\"createdAt\":1,\"lastActiveAt\":2,\"archived\":\(archived),\"live\":true}"
}

/// A sessions service that answers `list` from what the test sets and counts what it is asked, by connection and by request.
private final class ScriptHost: @unchecked Sendable {
    private let lock = NSLock()
    private var connected = 0
    private var asked: [String: Int] = [:]
    private var activeIds: [String] = []
    private var archivedIds: [String] = []
    private var gate: DispatchSemaphore?
    private var dropping = 0
    private var refusing = false
    private var onDrop: @Sendable () -> Void = {}
    private var muted: DispatchSemaphore?
    private var open: [ServerConnection] = []
    private(set) var server: TestServer!

    init(path: String? = nil) {
        server = TestServer(path: path) { [self] connection in
            let mute = locked { () -> DispatchSemaphore? in
                connected += 1
                open.append(connection)
                defer { muted = nil }
                return muted
            }
            // what is shut down later must still be open: the server closes the descriptor after this returns, and another test may be given its number
            defer { locked { open.removeAll { $0.fd == connection.fd } } }
            mute?.wait()
            connection.send(hello)
            while let line = connection.readLine() {
                let request = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
                guard let id = request?["id"] as? Int, let command = request?["cmd"] as? String else { return }
                let wait = locked { () -> DispatchSemaphore? in
                    asked[command, default: 0] += 1
                    return command == "list" ? gate : nil
                }
                if command == "stall" { continue }
                if command == "list", locked({ () -> Bool in defer { dropping -= 1 }; return dropping > 0 }) { return locked { onDrop }() }
                if command == "list", locked({ refusing }) {
                    connection.send("{\"id\":\(id),\"ok\":false,\"error\":\"no\",\"code\":\"list.failed\"}\n")
                    continue
                }
                if command == "subscribe" {
                    connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"rev\":1,\"cursors\":{}}}\n")
                    continue
                }
                // the answer is what the host held when it was asked, however long it is held
                let wanted = request?["archived"] as? Bool ?? false
                let rows = locked { (wanted ? archivedIds : activeIds).map { row($0, archived: wanted) }.joined(separator: ",") }
                wait?.wait()
                connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"sessions\":[\(rows)]}}\n")
            }
        }
    }

    var path: String { server.path }
    var connections: Int { locked { connected } }
    func asks(_ command: String) -> Int { locked { asked[command, default: 0] } }
    func set(active: [String], archived: [String] = []) { locked { (activeIds, archivedIds) = (active, archived) } }
    /// Holds the answers of `list` until `release`.
    func hold() { locked { gate = DispatchSemaphore(value: 0) } }
    func release() {
        let held = locked { () -> DispatchSemaphore? in
            defer { gate = nil }
            return gate
        }
        held?.signal()
    }
    /// The next `count` asks for a list end their connection with no answer.
    func drop(_ count: Int, then: @escaping @Sendable () -> Void = {}) { locked { (dropping, onDrop) = (count, then) } }
    /// The next connection says no hello until `release`.
    func holdHello() -> DispatchSemaphore {
        let held = DispatchSemaphore(value: 0)
        locked { muted = held }
        return held
    }
    /// `list` is refused from now on.
    func refuse() { locked { refusing = true } }
    /// What is connected is closed; the host still takes a connection.
    func closeConnections() { locked { open.forEach { _ = Darwin.shutdown($0.fd, SHUT_RDWR) } } }

    /// The host goes away: it closes what is connected and no longer takes a connection.
    func stop() {
        server.stop()
        locked { open.forEach { _ = Darwin.shutdown($0.fd, SHUT_RDWR) } }
    }

    private func locked<Value>(_ body: () -> Value) -> Value { lock.lock(); defer { lock.unlock() }; return body() }
}

/// What a test needs to let the link's reads go one by one: the wait between two reads parks here until the test releases it.
private actor Ticker {
    private(set) var waits: [TimeInterval] = []
    private var permits = 0
    private var parked: CheckedContinuation<Void, Never>?

    func park(_ seconds: TimeInterval) async {
        waits.append(seconds)
        if permits > 0 {
            permits -= 1
            return
        }
        await withCheckedContinuation { parked = $0 }
    }

    func release() {
        if let parked {
            self.parked = nil
            parked.resume()
        } else {
            permits += 1
        }
    }
}

private final class LinkClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.lock(); defer { lock.unlock() }; return current }
    func advance(_ seconds: TimeInterval) { lock.lock(); current.addTimeInterval(seconds); lock.unlock() }
}

private func until(_ done: @escaping () async -> Bool) async -> Bool {
    for _ in 0..<6000 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

private func ids(_ update: SessionsUpdate) -> [String] { (update.active + update.archived).map(\.id) }

// What is asked of the host: one connection, one hello.

@Test func twentyReadsAreMadeOnOneConnectionWithOneHello() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let link = SessionsLink(address: .unix(path: server.sessionsSocketPath))
    for _ in 0..<20 { _ = try await link.list(archived: false) }
    #expect(server.sessionsConnections == 1)
    #expect(server.sessionsRequests["list"] == 20)
}

@Test func theSocketHostReadsListAndEventsOnOneConnectionAndAnActionKeepsItsOwn() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let session = try #require(try await host.list(archived: false).first).id
    for _ in 0..<5 { _ = try await host.events(session, after: 0, limit: 50) }
    _ = try await host.list(archived: true)
    #expect(server.sessionsConnections == 1 && server.sessionsRequests["events"] == 5)
    // an action is one connection of its own: the kept one is not held up by it
    _ = try await host.agents()
    #expect(server.sessionsConnections == 2)
    _ = try await host.list(archived: false)
    #expect(server.sessionsConnections == 2)
}

@Test func twoListsAtTheSameTimeShareOneRequestAndTheNextIsAnother() async throws {
    let host = ScriptHost()
    defer { host.stop() }
    host.set(active: ["a"])
    host.hold()
    let link = SessionsLink(address: .unix(path: host.path))
    let first = Task { try await link.list(archived: false) }
    #expect(await until { host.asks("list") == 1 })
    let second = Task { try await link.list(archived: false) }
    // the same ask made while the first is under way is not another request: give it a moment to have been wrong
    try await Task.sleep(for: .milliseconds(50))
    host.release()
    let one = try await first.value.map(\.id), two = try await second.value.map(\.id)
    #expect(one == ["a"] && two == ["a"] && host.asks("list") == 1)
    // the archived list is another request, and an ask after the answer is a new one
    _ = try await link.list(archived: true)
    _ = try await link.list(archived: false)
    #expect(host.asks("list") == 3)
}

// The sessions every listener shares.

private struct Rig {
    let host: ScriptHost
    let link: SessionsLink
    let ticker = Ticker()
    let clock = LinkClock()

    init(path: String? = nil, archivedEvery: TimeInterval = 60, pace: TimeInterval = 2, looking: Bool = false, log: @escaping @Sendable (String) -> Void = { _ in }) {
        host = ScriptHost(path: path)
        let ticker = ticker
        let clock = clock
        link = SessionsLink(address: .unix(path: host.path), archivedEvery: archivedEvery, now: { clock.now }, pace: { pace }, looking: { looking }, sleep: { await ticker.park($0) }, log: log)
    }
}

@Test func aNewListenerGetsTheLastUpdateAtOnceAsAReplayAndAskTheHostNothing() async throws {
    let rig = Rig()
    defer { rig.host.stop() }
    rig.host.set(active: ["a"], archived: ["x"])
    var first = await rig.link.sessions().makeAsyncIterator()
    let update = try #require(await first.next())
    #expect(ids(update) == ["a", "x"] && update.authoritative && update.replayed == false && update.stale == false)
    let asked = rig.host.asks("list")
    var second = await rig.link.sessions().makeAsyncIterator()
    let replay = try #require(await second.next())
    #expect(ids(replay) == ["a", "x"] && replay.replayed && replay.authoritative == false)
    #expect(rig.host.asks("list") == asked && rig.host.connections == 1)
}

@Test func anArchiveOfTheAppReadsTheArchivedListInTheNextCycleAndASessionThatLeavesTheActiveListToo() async throws {
    let rig = Rig()
    defer { rig.host.stop() }
    rig.host.set(active: ["a", "b"])
    var updates = await rig.link.sessions().makeAsyncIterator()
    _ = await updates.next()
    #expect(rig.host.asks("list") == 2)
    // the app archived `b`
    rig.host.set(active: ["a"], archived: ["b"])
    rig.link.refresh(archived: true)
    await rig.ticker.release()
    var update = try #require(await updates.next())
    #expect(rig.host.asks("list") == 4 && ids(update) == ["a", "b"] && update.authoritative)
    // something else archived `a`: it left the active list and the archived list is read in the same cycle
    rig.host.set(active: [], archived: ["a", "b"])
    await rig.ticker.release()
    update = try #require(await updates.next())
    #expect(rig.host.asks("list") == 6 && ids(update) == ["a", "b"])
}

/// Every update a listener was given.
private final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [SessionsUpdate] = []
    func add(_ update: SessionsUpdate) { lock.lock(); all.append(update); lock.unlock() }
    var updates: [SessionsUpdate] { lock.lock(); defer { lock.unlock() }; return all }
}

@Test func whileSomeoneLooksTheWaitAfterAMissNeverPassesTenSeconds() async throws {
    let rig = Rig(looking: true)
    rig.host.set(active: ["a"])
    let listening = Task { for await _ in await rig.link.sessions() {} }
    defer { listening.cancel() }
    #expect(await until { await rig.ticker.waits.count == 1 })
    rig.host.stop()
    for count in 2...7 {
        await rig.ticker.release()
        #expect(await until { await rig.ticker.waits.count == count })
    }
    // a host restarted by hand is seen within 10 seconds, as the window's own poll did
    #expect(await rig.ticker.waits == [PollPace.safetyLookingSeconds, 0.25, 4, 8, 10, 10, 10])
}

// A miss, and what is not one yet.

@Test func theFirstFailureIsReadAgainAtOnceAndQuietly() async throws {
    let rig = Rig()
    defer { rig.host.stop() }
    rig.host.set(active: ["a"])
    var updates = await rig.link.sessions().makeAsyncIterator()
    _ = await updates.next()
    // the read and the one made again on a new connection both find it closed
    rig.host.drop(2)
    await rig.ticker.release()
    #expect(await until { await rig.ticker.waits.last == 0.25 })
    rig.host.set(active: ["b"])
    await rig.ticker.release()
    let update = try #require(await updates.next())
    #expect(update.stale == false && ids(update) == ["b"])
}

@Test func theSecondFailureInARowIsToldAsAMiss() async throws {
    let rig = Rig()
    defer { rig.host.stop() }
    rig.host.set(active: ["a"])
    var updates = await rig.link.sessions().makeAsyncIterator()
    _ = await updates.next()
    rig.host.drop(4)
    await rig.ticker.release()
    await rig.ticker.release()
    let update = try #require(await updates.next())
    #expect(update.stale && ids(update) == ["a"])
    #expect(await until { await rig.ticker.waits.count == 3 })
    #expect(await rig.ticker.waits.suffix(2) == [0.25, 4])
}

@Test func aFailureThatTookTenSecondsIsToldAtOnce() async throws {
    let rig = Rig()
    defer { rig.host.stop() }
    rig.host.set(active: ["a"])
    var updates = await rig.link.sessions().makeAsyncIterator()
    _ = await updates.next()
    let clock = rig.clock
    rig.host.drop(2) { clock.advance(5) }
    await rig.ticker.release()
    let update = try #require(await updates.next())
    #expect(update.stale)
    #expect(await rig.ticker.waits.contains(0.25) == false)
}

@Test func aRefusalIsToldAtOnce() async throws {
    let rig = Rig()
    defer { rig.host.stop() }
    rig.host.set(active: ["a"])
    var updates = await rig.link.sessions().makeAsyncIterator()
    _ = await updates.next()
    rig.host.refuse()
    await rig.ticker.release()
    let update = try #require(await updates.next())
    #expect(update.stale)
    #expect(await rig.ticker.waits.contains(0.25) == false)
}

// The kept connection after a timeout.

private func stall(_ link: SessionsLink) async {
    await #expect(throws: ControlError.timeout) { let _: SessionsListReply = try await link.read("stall", timeout: 0.2) }
}

@Test func aRemoteConnectionIsKeptAfterOneTimeoutAndDroppedAfterTwo() async throws {
    let server = try RemoteHostServer(.serving(version: "x"))
    defer { server.stop() }
    let link = SessionsLink(address: .webSocket(url: try #require(URL(string: server.url)), token: ""))
    _ = try await link.list(archived: false)
    await stall(link)
    _ = try await link.list(archived: false)
    #expect(server.accepted == 1)
    // the answer in between started the count again
    await stall(link)
    _ = try await link.list(archived: false)
    #expect(server.accepted == 1)
    await stall(link)
    await stall(link)
    _ = try await link.list(archived: false)
    #expect(server.accepted == 2)
}

@Test func twoRequestsThatRunOutInTheSameStallAreOneTimeout() async throws {
    let server = try RemoteHostServer(.serving(version: "x"))
    defer { server.stop() }
    let link = SessionsLink(address: .webSocket(url: try #require(URL(string: server.url)), token: ""))
    _ = try await link.list(archived: false)
    async let first: Void = stall(link)
    async let second: Void = stall(link)
    _ = await (first, second)
    _ = try await link.list(archived: false)
    #expect(server.accepted == 1)
}

@Test func aResetWhileAConnectionOpensLeavesTheNextRequestANewOne() async throws {
    let host = ScriptHost()
    defer { host.stop() }
    let hello = host.holdHello()
    let link = SessionsLink(address: .unix(path: host.path))
    let waiting = Task { try await link.list(archived: false) }
    #expect(await until { host.connections == 1 })
    await link.recover(replacing: true)
    // another list than the one that waits, which would be shared
    _ = try await link.list(archived: true)
    #expect(host.connections == 2)
    hello.signal()
    // it is answered on the connection it waited for or told that one closed, and either way it ends
    _ = await waiting.result
    _ = try await link.list(archived: false)
    #expect(host.connections == 2)
}

@Test func theSocketConnectionIsDroppedAtTheFirstTimeout() async throws {
    let host = ScriptHost()
    defer { host.stop() }
    let link = SessionsLink(address: .unix(path: host.path))
    _ = try await link.list(archived: false)
    await stall(link)
    _ = try await link.list(archived: false)
    #expect(host.connections == 2)
}

// What a recovery resets.

/// A link that waits as it does in the app: the nap `recover` cuts.
private func napping(path: String) -> SessionsLink { SessionsLink(address: .unix(path: path), pace: { 30 }, looking: { false }, log: { _ in }) }

@Test func recoverCutsTheBackOffShort() async throws {
    let host = ScriptHost()
    host.set(active: ["a"])
    let path = host.path
    let link = napping(path: path)
    var updates = await link.sessions().makeAsyncIterator()
    _ = await updates.next()
    host.stop()
    let miss = try #require(await updates.next())
    #expect(miss.stale)
    let back = ScriptHost(path: path)
    defer { back.stop() }
    back.set(active: ["b"])
    let started = ContinuousClock.now
    await link.recover(replacing: false)
    let update = try #require(await updates.next())
    // the wait it cut was 30 seconds
    #expect(ids(update) == ["b"] && ContinuousClock.now - started < .seconds(15))
}

@Test func recoverWithReplacingOpensANewConnectionAndWithoutItKeepsTheOneThatAnswers() async throws {
    let host = ScriptHost()
    defer { host.stop() }
    let link = SessionsLink(address: .unix(path: host.path))
    _ = try await link.list(archived: false)
    await link.recover(replacing: false)
    _ = try await link.list(archived: false)
    #expect(host.connections == 1)
    await link.recover(replacing: true)
    _ = try await link.list(archived: false)
    #expect(host.connections == 2)
}
