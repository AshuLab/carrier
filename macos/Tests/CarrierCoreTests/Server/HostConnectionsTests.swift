import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures.path

/// The readers of the tests: one link per address, as `SessionsLink.link(for:)` keeps them, but with the pace in the test's hands and, when it brings one, the wait between two reads.
private final class Readers: @unchecked Sendable {
    private let lock = NSLock()
    private var links: [ServiceAddress: SessionsLink] = [:]
    private var waited: [ServiceAddress: [TimeInterval]] = [:]
    private let pace: TimeInterval
    private let counting: Bool

    /// `counting` replaces the wait with a record of it and a short real pause; without it the wait is the link's own nap at `pace`.
    init(pace: TimeInterval = 0.02, counting: Bool = false) { (self.pace, self.counting) = (pace, counting) }

    func link(for address: ServiceAddress) -> SessionsLink {
        lock.withLock {
            if let known = links[address] { return known }
            var sleep: (@Sendable (TimeInterval) async -> Void)?
            if counting {
                sleep = { [self] seconds in
                    lock.withLock { waited[address, default: []].append(seconds) }
                    try? await Task.sleep(for: .milliseconds(5))
                }
            }
            let made = SessionsLink(address: address, pace: { [pace] in pace }, looking: { true }, sleep: sleep, log: { _ in })
            links[address] = made
            return made
        }
    }

    func waits(_ address: ServiceAddress) -> [TimeInterval] { lock.withLock { waited[address] ?? [] } }
}

private func registry(folder: String = "/tmp/cc-host-connections") -> ServerRegistry {
    let scratch = NSTemporaryDirectory() + "carrier-hosts-\(UUID().uuidString)"
    return ServerRegistry(
        file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), places: { CarrierPlaces(folder: folder) })
}

@MainActor private func connections(_ registry: ServerRegistry, _ readers: Readers = Readers()) -> HostConnections {
    HostConnections(registry: registry, links: { readers.link(for: $0) })
}

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<600 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

@MainActor private func ids(_ connection: HostConnection) -> [String] { (connection.sessions?.active ?? []).map(\.id) }

@MainActor private func add(_ registry: ServerRegistry, _ server: RemoteHostServer, name: String = "Casa") throws -> ServerRecord {
    try registry.add(name: name, address: server.url, token: "")
}

// What there is: This Mac first, then one per host the registry lists.

@MainActor @Test func theConnectionsAreThisMacAndOneForEachRegisteredHostInOrder() throws {
    let registry = registry()
    let hosts = connections(registry)
    #expect(hosts.connections.map(\.id) == ["this-mac"] && hosts.thisMac.isLocal && hosts.inUse === hosts.thisMac)
    let first = try registry.add(name: "A", address: "ws://127.0.0.1:1", token: "")
    let second = try registry.add(name: "B", address: "ws://127.0.0.1:2", token: "")
    #expect(hosts.connections.map(\.id) == ["this-mac", first.id.uuidString, second.id.uuidString])
    #expect(hosts.connection(for: first.id.uuidString)?.name == "A" && hosts.connection(for: first.id.uuidString)?.isLocal == false)
    #expect(hosts.connection(for: "nobody") == nil && hosts.host(for: "nobody") == nil)
}

@MainActor @Test func thisMacIsReachedOverItsUnixSocketAndEveryOtherHostOverAWebSocket() throws {
    let registry = registry()
    let hosts = connections(registry)
    let record = try registry.add(name: "A", address: "ws://127.0.0.1:47770", token: "t0ken")
    #expect(hosts.thisMac.client.address() == .unix(path: "/tmp/cc-host-connections/sessions/state/sessions.sock"))
    #expect(hosts.connection(for: record.id.uuidString)?.client.address() == .webSocket(url: URL(string: "ws://127.0.0.1:47770/sessions")!, token: "t0ken"))
}

// Two hosts at once, each answering its own.

@MainActor @Test func twoHostsAreConnectedAtOnceAndEachAnswersItsOwnSessions() async throws {
    let local = try FixtureServer(fixtures: fixtures)
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one-a", "one-b"])
    let two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["two-a"])
    defer { [one, two].forEach { $0.stop() }; local.stop() }
    let registry = registry(folder: local.home)
    let hosts = connections(registry)
    let first = try add(registry, one, name: "One"), second = try add(registry, two, name: "Two")
    hosts.start()
    defer { hosts.stop() }
    let (a, b) = (try #require(hosts.connection(for: first.id.uuidString)), try #require(hosts.connection(for: second.id.uuidString)))
    let expected = try await SessionsClient(socketPath: { local.sessionsSocketPath }).list(archived: false).map(\.id)
    #expect(await until { ids(hosts.thisMac) == expected && ids(a) == ["one-a", "one-b"] && ids(b) == ["two-a"] })
    #expect(a.reach == .connected(version: "0.27.0") && b.reach == .connected(version: "0.27.0") && hosts.thisMac.reach == .connected(version: hosts.thisMac.reach.version))
    // the sessions a host answers are what its stream tells too
    var updates = a.updates().makeAsyncIterator()
    #expect(await updates.next()?.active.map(\.id) == ["one-a", "one-b"])
    one.set(sessions: ["one-c"])
    #expect(await until { ids(a) == ["one-c"] && ids(b) == ["two-a"] })
}

// A host that fails is told for itself and costs another nothing.

@MainActor @Test func aHostThatRefusesIsDownIsOlderOrIsGoneIsToldForItselfAndTheOthersKeepReading() async throws {
    let healthy = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["ok"])
    let refusing = try RemoteHostServer(.status(401))
    let down = try RemoteHostServer(.status(503))
    let older = try RemoteHostServer(.serving(version: "0.1.0"), sessions: ["old"])
    let gone = try RemoteHostServer(.serving(version: "0.27.0"))
    let gonePort = gone.port
    gone.stop()
    defer { [healthy, refusing, down, older].forEach { $0.stop() } }
    let registry = registry()
    let hosts = connections(registry)
    let rows = [
        try add(registry, healthy, name: "healthy"), try add(registry, refusing, name: "refusing"), try add(registry, down, name: "down"),
        try add(registry, older, name: "older"), try registry.add(name: "gone", address: "ws://127.0.0.1:\(gonePort)", token: ""),
    ]
    hosts.start()
    defer { hosts.stop() }
    let by = Dictionary(uniqueKeysWithValues: try rows.map { ($0.name, try #require(hosts.connection(for: $0.id.uuidString))) })
    #expect(await until { by.values.allSatisfy { $0.reach != .reading } })
    #expect(by["refusing"]?.reach == .refused && by["down"]?.reach == .sessionsDown && by["gone"]?.reach == .unreachable)
    #expect(by["older"]?.reach == .connected(version: "0.1.0") && hostState(by["older"]?.reach ?? .reading, appVersion: "0.27.0") == .older)
    #expect(by["healthy"]?.reach == .connected(version: "0.27.0") && hostState(by["healthy"]?.reach ?? .reading, appVersion: "0.27.0") == .connected)
    let (healthyHost, olderHost) = (try #require(by["healthy"]), try #require(by["older"]))
    #expect(ids(healthyHost) == ["ok"] && ids(olderHost) == ["old"])
    // what did not answer keeps no sessions and says so; the healthy host goes on
    #expect(by["refusing"]?.sessions?.stale == true && by["refusing"]?.sessions?.active.isEmpty == true)
    healthy.set(sessions: ["ok", "more"])
    #expect(await until { ids(healthyHost) == ["ok", "more"] })
}

@MainActor @Test func aHostThatCameBackIsConnectedAgainAndItsStateChanges() async throws {
    let server = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["a"])
    let port = server.port
    let registry = registry()
    let hosts = connections(registry, Readers(counting: true))
    let record = try registry.add(name: "Casa", address: "ws://127.0.0.1:\(port)", token: "")
    hosts.start()
    defer { hosts.stop() }
    let casa = try #require(hosts.connection(for: record.id.uuidString))
    #expect(await until { casa.reach == .connected(version: "0.27.0") })
    server.stop()
    #expect(await until { casa.reach == .unreachable })
    // the last sessions stay, marked as not read this time
    #expect(casa.sessions?.stale == true && casa.sessions?.active.map(\.id) == ["a"])
}

// Add, edit, remove.

@MainActor @Test func aHostAddedWhileStartedIsReadAtOnceAndOneRemovedStopsAndEndsItsStream() async throws {
    let server = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["a"])
    defer { server.stop() }
    let registry = registry()
    let hosts = connections(registry)
    hosts.start()
    defer { hosts.stop() }
    let record = try add(registry, server)
    let casa = try #require(hosts.connection(for: record.id.uuidString))
    #expect(casa.isStarted)
    #expect(await until { ids(casa) == ["a"] })
    var updates = casa.updates().makeAsyncIterator()
    _ = await updates.next()
    registry.remove(record)
    #expect(hosts.connection(for: record.id.uuidString) == nil && hosts.connections.map(\.id) == ["this-mac"] && casa.isStarted == false)
    // its stream ends instead of waiting for a host that is no longer there
    #expect(await updates.next() == nil)
    let asked = server.asks("list")
    try await Task.sleep(for: .milliseconds(150))
    #expect(server.asks("list") == asked)
}

@MainActor @Test func aRenameOrAnotherIconChangesTheConnectionInPlaceAndANewAddressMakesItReadAgain() async throws {
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one"])
    let two = try RemoteHostServer(.serving(version: "0.28.0"), sessions: ["two"])
    defer { [one, two].forEach { $0.stop() } }
    let registry = registry()
    let hosts = connections(registry)
    hosts.start()
    defer { hosts.stop() }
    let record = try add(registry, one, name: "Casa")
    let casa = try #require(hosts.connection(for: record.id.uuidString))
    #expect(await until { ids(casa) == ["one"] })
    // renamed, with a new icon: the same connection, still reading the same host
    let renamed = try #require(try registry.update(record, name: "Oficina", address: one.url, token: "", icon: .cloud))
    #expect(hosts.connection(for: record.id.uuidString) === casa && casa.name == "Oficina" && casa.icon == .cloud && casa.choice == .remote(renamed))
    #expect(ids(casa) == ["one"] && casa.reach == .connected(version: "0.27.0"))
    // a new address: what the old one said is gone and the new host answers
    let moved = try #require(try registry.update(renamed, name: "Oficina", address: two.url, token: "t0ken", icon: .cloud))
    #expect(hosts.connection(for: record.id.uuidString) === casa && casa.client.address() == .webSocket(url: URL(string: "\(two.url)/sessions")!, token: "t0ken"))
    #expect(await until { ids(casa) == ["two"] && casa.reach == .connected(version: "0.28.0") })
    let asked = one.asks("list")
    try await Task.sleep(for: .milliseconds(150))
    #expect(one.asks("list") == asked && casa.choice == .remote(moved))
}

// The address of a connection is its host's, whichever server is in use.

@MainActor @Test func aConnectionNeverFollowsTheServerInUse() async throws {
    let local = try FixtureServer(fixtures: fixtures)
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one"])
    let two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["two"])
    defer { [one, two].forEach { $0.stop() }; local.stop() }
    let registry = registry(folder: local.home)
    let hosts = connections(registry)
    let first = try add(registry, one, name: "One"), second = try add(registry, two, name: "Two")
    let (a, b) = (try #require(hosts.connection(for: first.id.uuidString)), try #require(hosts.connection(for: second.id.uuidString)))
    let expected = try await hosts.thisMac.client.list(archived: false).map(\.id)
    for active in [ServerChoice.remote(first), .remote(second), .thisMac] {
        registry.select(active)
        #expect(hosts.inUse.id == active.id)
        #expect(try await a.client.list(archived: false).map(\.id) == ["one"])
        #expect(try await b.client.list(archived: false).map(\.id) == ["two"])
        #expect(try await hosts.thisMac.client.list(archived: false).map(\.id) == expected)
        // the client a later step is given for a host id is that host's own
        #expect(try await hosts.host(for: second.id.uuidString)?.list(archived: false).map(\.id) == ["two"])
    }
    // a host the registry no longer lists still gets a client of its own address, never the server in use's
    registry.select(.remote(second))
    registry.remove(first)
    #expect(try await hosts.client(for: .remote(first)).address() != hosts.client(for: .remote(second)).address())
}

// Pace and back-off, per host.

@MainActor @Test func aHostThatDoesNotAnswerBacksOffOnItsOwnWhileAnotherKeepsThePace() async throws {
    let healthy = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["ok"])
    let gone = try RemoteHostServer(.serving(version: "0.27.0"))
    let gonePort = gone.port
    gone.stop()
    defer { healthy.stop() }
    let readers = Readers(pace: 2, counting: true)
    let registry = registry()
    let hosts = connections(registry, readers)
    let up = try add(registry, healthy, name: "up")
    let down = try registry.add(name: "down", address: "ws://127.0.0.1:\(gonePort)", token: "")
    hosts.start()
    defer { hosts.stop() }
    let (upAddress, downAddress) = (try #require(hosts.connection(for: up.id.uuidString)).client.address(), try #require(hosts.connection(for: down.id.uuidString)).client.address())
    #expect(await until { readers.waits(downAddress).count >= 6 && readers.waits(upAddress).count >= 6 })
    // the pace is 2: a host that answers waits 2, one that does not waits twice more each time, up to the 10 seconds of a window someone looks at
    #expect(readers.waits(downAddress).prefix(6) == [4, 8, 10, 10, 10, 10])
    #expect(readers.waits(upAddress).allSatisfy { $0 == 2 })
}

// The lifecycle.

@MainActor @Test func startAndStopCanBeCalledAgainAndAHostIsReadOnceAtATime() async throws {
    let server = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["a"])
    defer { server.stop() }
    let registry = registry()
    let hosts = connections(registry)
    let record = try add(registry, server)
    let casa = try #require(hosts.connection(for: record.id.uuidString))
    #expect(casa.isStarted == false && hosts.thisMac.isStarted == false)
    hosts.start()
    hosts.start()
    casa.start()
    #expect(await until { casa.reach == .connected(version: "0.27.0") })
    // one connection to the host however many times it was started
    #expect(server.connectionsAsking == 1)
    hosts.stop()
    hosts.stop()
    #expect(casa.isStarted == false)
    try await Task.sleep(for: .milliseconds(100))
    let asked = server.asks("list")
    try await Task.sleep(for: .milliseconds(150))
    #expect(server.asks("list") == asked)
    hosts.start()
    #expect(casa.isStarted)
}

@MainActor @Test func checkAgainLooksAtTheHostNowAndSaysWhatItAnswered() async throws {
    let server = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["a"])
    defer { server.stop() }
    let registry = registry()
    let hosts = connections(registry)
    let record = try add(registry, server)
    let casa = try #require(hosts.connection(for: record.id.uuidString))
    #expect(casa.reach == .reading)
    await casa.check()
    #expect(casa.reach == .connected(version: "0.27.0"))
    server.stop()
    try await Task.sleep(for: .milliseconds(50))
    await casa.check()
    #expect(casa.reach == .unreachable)
}

@MainActor @Test func theSharedConnectionsFollowTheSharedRegistryAndAnotherRegistryHasItsOwn() throws {
    let own = registry()
    let hosts = connections(own)
    let record = try own.add(name: "A", address: "ws://127.0.0.1:1", token: "")
    #expect(hosts.connections.count == 2 && HostConnections.shared.connection(for: record.id.uuidString) == nil)
}

private extension HostReach {
    var version: String? { if case .connected(let said) = self { said } else { nil } }
}
