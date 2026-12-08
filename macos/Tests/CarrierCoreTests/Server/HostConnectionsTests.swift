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
    private let safety: TimeInterval

    /// `counting` replaces the wait with a record of it and a short real pause; without it the wait is the link's own nap at `pace`. `safety` is the wait between two reads of a host that pushes.
    init(pace: TimeInterval = 0.02, counting: Bool = false, safety: TimeInterval = 20) { (self.pace, self.counting, self.safety) = (pace, counting, safety) }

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
            let made = SessionsLink(address: address, pace: { [pace] in pace }, looking: { true }, safety: { [safety] _ in safety }, sleep: sleep, log: { _ in })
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

// Hosts that push (capability `liveUpdates`): an idle one costs one safety read per interval and nothing else, and a notice of one host reads that host alone.

@MainActor @Test func severalHostsThatPushCostOneSafetyReadEachPerIntervalWhileNothingChangesAndNoEventsAreAskedForAnyOfThem() async throws {
    let local = try FixtureServer(fixtures: fixtures, announcesLiveUpdates: true)
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one-a"], live: true)
    let two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["two-a"], live: true)
    defer { [one, two].forEach { $0.stop() }; local.stop() }
    let registry = registry(folder: local.home)
    let safety = 0.3
    let hosts = connections(registry, Readers(safety: safety))
    let first = try add(registry, one, name: "One"), second = try add(registry, two, name: "Two")
    hosts.start()
    defer { hosts.stop() }
    let (a, b) = (try #require(hosts.connection(for: first.id.uuidString)), try #require(hosts.connection(for: second.id.uuidString)))
    #expect(await until { ids(a) == ["one-a"] && ids(b) == ["two-a"] && hosts.thisMac.sessions != nil })
    // each host is subscribed to its sessions, once, on its one connection
    #expect(await until { one.subscribed.count == 1 && two.subscribed.count == 1 && local.sessionsRequests["subscribe"] == 1 })
    let before = (one.asks("list"), two.asks("list"), local.sessionsRequests["list"] ?? 0)
    let began = ContinuousClock.now
    try await Task.sleep(for: .seconds(1.5))
    let waited = began.duration(to: .now) / .seconds(1)
    let limit = Int(waited / safety) + 1
    // the safety reads and nothing else: no more than one for each interval, no events, no second connection
    #expect(one.asks("list") - before.0 <= limit && two.asks("list") - before.1 <= limit && (local.sessionsRequests["list"] ?? 0) - before.2 <= limit)
    #expect(one.asks("list") - before.0 >= 3 && two.asks("list") - before.1 >= 3)
    #expect(one.asks("events") == 0 && two.asks("events") == 0 && local.sessionsRequests["events"] == nil)
    #expect(one.connectionsAsking == 1 && two.connectionsAsking == 1 && local.sessionsConnections == 1)
}

@MainActor @Test func anOpenConversationOfAHostThatPushesAddsOneSafetyReadOfEventsPerIntervalAndNoMore() async throws {
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one-a"], live: true)
    defer { one.stop() }
    let registry = registry()
    let safety = 0.3
    let hosts = connections(registry, Readers(safety: safety))
    let record = try add(registry, one)
    hosts.start()
    defer { hosts.stop() }
    let host = try #require(hosts.connection(for: record.id.uuidString))
    let session = UUID().uuidString.lowercased()
    let viewing = Viewing()
    viewing.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: PollPace())
    let conversation = ConversationModel(hosts: { _ in host.client }, key: SessionKey(thisMac: session), safety: { _ in safety }, log: { _ in }, viewing: viewing)
    let running = Task { await conversation.run() }
    #expect(await until { conversation.loaded && one.subscribed.contains { $0.ids == [session] } })
    let before = one.asks("events")
    try await Task.sleep(for: .seconds(1.2))
    // the conversation's slow safety pull remains (here 0.3 seconds), and it is the only read of `events`
    let reads = one.asks("events") - before
    #expect(reads >= 2 && reads <= Int(1.2 / safety) + 1)
    running.cancel()
    await running.value
}

@MainActor @Test func aNoticeOfOneHostReadsThatHostAloneAndAHostThatDiesIsToldAtOnce() async throws {
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one-a"], live: true)
    let two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["two-a"], live: true)
    defer { two.stop() }
    let registry = registry()
    // the safety wait is long: only a notice, or the end of a connection, can make a read
    let hosts = connections(registry, Readers(safety: 20))
    let first = try add(registry, one, name: "One"), second = try add(registry, two, name: "Two")
    hosts.start()
    defer { hosts.stop() }
    let (a, b) = (try #require(hosts.connection(for: first.id.uuidString)), try #require(hosts.connection(for: second.id.uuidString)))
    #expect(await until { ids(a) == ["one-a"] && ids(b) == ["two-a"] && one.subscribed.count == 1 && two.subscribed.count == 1 })
    let othersReads = two.asks("list")
    one.set(sessions: ["one-a", "one-b"])
    one.notifySessions()
    #expect(await until { ids(a) == ["one-a", "one-b"] })
    #expect(two.asks("list") == othersReads && ids(b) == ["two-a"])
    // a host that goes away: its connection closes and the host is shown as not answering without waiting for the safety read
    one.stop()
    #expect(await until { a.reach == .unreachable })
    #expect(b.reach == .connected(version: "0.27.0"))
}

private extension HostReach {
    var version: String? { if case .connected(let said) = self { said } else { nil } }
}

// What each host offers (capability `offers`, docs/adr/server/0079): kept by host, read from the host itself, and dropped host by host.

private func agentsJSON(account: String) -> String { #"[{"name":"claude","harness":"claude","account":"\#(account)","found":true}]"# }
private func accountsJSON(_ name: String, label: String, icon: String, color: String) -> String {
    #"[{"name":"\#(name)","harness":"claude","displayName":"\#(name) account","label":"\#(label)","icon":"\#(icon)","color":"\#(color)"}]"#
}

/// Hosts with a store of their own in a scratch file, so what a host's connection keeps is seen and a launch after it can be played.
@MainActor private func offering(_ registry: ServerRegistry, _ store: AgentOfferStore, safety: TimeInterval = 20) -> HostConnections {
    HostConnections(registry: registry, links: { Readers(safety: safety).link(for: $0) }, offerStore: store, offersSafety: { _ in safety })
}

@MainActor @Test func everyHostSaysItsOwnAccountsAndASessionIsDrawnFromTheOffersOfItsHost() async throws {
    let local = try FixtureServer(fixtures: fixtures, announcesLiveUpdates: true, announcesOffers: true)
    local.changeProviders(["claude": ["harness": "claude", "label": "Mac", "icon": "bolt", "color": "red"]])
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one-a"], live: true, can: ["agentOptions"], offers: true)
    let two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["two-a"], live: true, can: ["agentOptions"], offers: true)
    one.setOffers(agents: agentsJSON(account: "work"), accounts: accountsJSON("work", label: "W", icon: "briefcase", color: "blue"))
    two.setOffers(agents: agentsJSON(account: "home"), accounts: accountsJSON("home", label: "H", icon: "house", color: "green"))
    defer { [one, two].forEach { $0.stop() }; local.stop() }
    let registry = registry(folder: local.home)
    let store = AgentOfferStore()
    let hosts = offering(registry, store)
    let first = try add(registry, one, name: "One"), second = try add(registry, two, name: "Two")
    hosts.start()
    defer { hosts.stop() }
    let (a, b) = (try #require(hosts.connection(for: first.id.uuidString)), try #require(hosts.connection(for: second.id.uuidString)))
    #expect(await until { a.offers != nil && b.offers != nil && hosts.thisMac.offers != nil })
    // the same agent name, three hosts, three accounts: each is the one its own host says
    #expect(hosts.offers(of: a.id)?.identity(of: "claude").label == "W" && hosts.offers(of: a.id)?.account(of: "claude") == "work")
    #expect(hosts.offers(of: b.id)?.identity(of: "claude").label == "H" && hosts.offers(of: b.id)?.account(of: "claude") == "home")
    #expect(hosts.offers(of: hosts.thisMac.id)?.identity(of: "claude").label == "Mac" && hosts.offers(of: hosts.thisMac.id)?.account(of: "claude") == "claude")
    #expect(hosts.offers(of: a.id)?.shortName(of: "claude") == "W" && hosts.offers(of: b.id)?.shortName(of: "claude") == "H")
    #expect(hosts.offers(of: "nobody") == nil)
    // the offers of each host are asked of each host once, on its own connection
    #expect(one.asks("offers") == 1 && two.asks("offers") == 1 && local.sessionsRequests["offers"] == 1)
    #expect(await until { one.offerListening == 1 && two.offerListening == 1 && local.subscriptionsNow.contains { $0.offers } })
    // what each agent offers is kept under its host and warmed from it
    #expect(await until { store.offer("claude", host: a.id) != nil && store.offer("claude", host: b.id) != nil })
}

@MainActor @Test func changingOneHostsAccountsChangesItsRevisionAndDropsItsOffersAloneAndTheOthersAreNotAskedAgain() async throws {
    let local = try FixtureServer(fixtures: fixtures, announcesLiveUpdates: true, announcesOffers: true)
    local.changeProviders(["claude": ["harness": "claude", "label": "Mac"]])
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one-a"], live: true, can: ["agentOptions"], offers: true)
    let two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["two-a"], live: true, can: ["agentOptions"], offers: true)
    one.setOffers(agents: agentsJSON(account: "work"), accounts: accountsJSON("work", label: "W", icon: "briefcase", color: "blue"))
    two.setOffers(agents: agentsJSON(account: "home"), accounts: accountsJSON("home", label: "H", icon: "house", color: "green"))
    defer { [one, two].forEach { $0.stop() }; local.stop() }
    let registry = registry(folder: local.home)
    let store = AgentOfferStore()
    let hosts = offering(registry, store)
    let first = try add(registry, one, name: "One"), second = try add(registry, two, name: "Two")
    hosts.start()
    defer { hosts.stop() }
    let (a, b) = (try #require(hosts.connection(for: first.id.uuidString)), try #require(hosts.connection(for: second.id.uuidString)))
    #expect(await until { store.offer("claude", host: a.id) != nil && store.offer("claude", host: b.id) != nil })
    #expect(await until { one.offerListening == 1 && two.offerListening == 1 })
    let (revA, revB, revMac) = (a.offers?.rev, b.offers?.rev, hosts.thisMac.offers?.rev)
    #expect(revA != nil && revB != nil && revMac != nil && Set([revA, revB, revMac]).count == 3)
    let before = (one.asks("agentOptions"), two.asks("agentOptions"), local.sessionsRequests["agentOptions"] ?? 0, two.asks("offers"), local.sessionsRequests["offers"] ?? 0)
    // host One's account changes: only its revision does, only its offers are dropped (and asked again from it), and nobody else is asked anything
    one.setOffers(agents: agentsJSON(account: "work"), accounts: accountsJSON("work", label: "W2", icon: "star", color: "blue"))
    one.notifyOffers()
    #expect(await until { a.offers?.identity(of: "claude").label == "W2" })
    #expect(a.offers?.rev != revA && a.offers?.rev == one.offersRev && b.offers?.rev == revB && hosts.thisMac.offers?.rev == revMac)
    #expect(await until { one.asks("agentOptions") == before.0 + 1 })
    try await Task.sleep(for: .milliseconds(200))
    #expect(two.asks("agentOptions") == before.1 && (local.sessionsRequests["agentOptions"] ?? 0) == before.2)
    #expect(two.asks("offers") == before.3 && (local.sessionsRequests["offers"] ?? 0) == before.4)
    #expect(hosts.offers(of: b.id)?.identity(of: "claude").label == "H" && hosts.offers(of: hosts.thisMac.id)?.identity(of: "claude").label == "Mac")
    // This Mac's own file changes (the fixture says so as the real service does after an edit through it): its revision changes and the remote ones do not
    local.changeProviders(["claude": ["harness": "claude", "label": "Mac2"]])
    #expect(await until { hosts.thisMac.offers?.identity(of: "claude").label == "Mac2" })
    #expect(hosts.thisMac.offers?.rev != revMac && a.offers?.rev == one.offersRev && b.offers?.rev == revB)
    // a notice for the revision already held reads nothing
    let asked = two.asks("offers")
    two.notifyOffers()
    try await Task.sleep(for: .milliseconds(200))
    #expect(two.asks("offers") == asked)
}

@MainActor @Test func aHostWithNoRevisionIsKnownByItsAgentsAloneKeptInMemoryAndNeverWarmedOrWritten() async throws {
    let old = try RemoteHostServer(.serving(version: "0.26.0"), sessions: ["old-a"], can: ["agentOptions"])
    defer { old.stop() }
    let registry = registry()
    let file = URL(fileURLWithPath: NSTemporaryDirectory() + "carrier-offers-\(UUID().uuidString)/agent-offers.json")
    let store = AgentOfferStore(file: file)
    let hosts = offering(registry, store)
    let record = try add(registry, old, name: "Old")
    hosts.start()
    defer { hosts.stop() }
    let host = try #require(hosts.connection(for: record.id.uuidString))
    #expect(await until { host.offers != nil })
    // the agents as the host lists them, no accounts, no revision: no account identity, and the name of the agent as its short name
    #expect(host.offers?.rev == nil && host.offers?.agents.map(\.name) == ["claude"] && host.offers?.accounts.isEmpty == true)
    #expect(host.offers?.identity(of: "claude") == ProviderIdentity.none && host.offers?.shortName(of: "claude") == "claude" && host.offers?.account(of: "claude") == "claude")
    #expect(old.asks("offers") == 0 && old.asks("agents") >= 1)
    // nothing is warmed (it would be asked again at every launch) and nothing is written
    try await Task.sleep(for: .milliseconds(300))
    #expect(old.asks("agentOptions") == 0 && store.offer("claude", host: host.id) == nil)
    let later = AgentOfferStore(file: file)
    #expect(later.offer("claude", host: host.id) == nil)
    // an answer asked for by a draft is kept for this run
    try await store.refresh("claude", host: host.id, client: host.client)
    #expect(store.offer("claude", host: host.id) != nil && AgentOfferStore(file: file).offer("claude", host: host.id) == nil)
}

@MainActor @Test func aHostAddedAfterOthersAndOneRemovedKeepOffersOnlyForTheHostsThereAre() async throws {
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one-a"], live: true, can: ["agentOptions"], offers: true)
    let two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["two-a"], live: true, can: ["agentOptions"], offers: true)
    one.setOffers(agents: agentsJSON(account: "work"), accounts: accountsJSON("work", label: "W", icon: "briefcase", color: "blue"))
    two.setOffers(agents: agentsJSON(account: "home"), accounts: accountsJSON("home", label: "H", icon: "house", color: "green"))
    defer { [one, two].forEach { $0.stop() } }
    let registry = registry()
    let store = AgentOfferStore()
    let hosts = offering(registry, store)
    hosts.start()
    defer { hosts.stop() }
    let first = try add(registry, one, name: "One")
    let a = try #require(hosts.connection(for: first.id.uuidString))
    #expect(await until { store.offer("claude", host: a.id) != nil })
    let second = try add(registry, two, name: "Two")
    let b = try #require(hosts.connection(for: second.id.uuidString))
    #expect(await until { store.offer("claude", host: b.id) != nil && b.offers?.identity(of: "claude").label == "H" })
    registry.remove(first)
    #expect(await until { hosts.connection(for: first.id.uuidString) == nil })
    #expect(store.offer("claude", host: first.id.uuidString) == nil && store.offer("claude", host: second.id.uuidString) != nil)
    #expect(hosts.offers(of: first.id.uuidString) == nil && hosts.offers(of: second.id.uuidString)?.identity(of: "claude").label == "H")
}

@MainActor @Test func aHostThatOnlyLetsAHandEditBeNoticedIsReadAgainOnTheSafetyRead() async throws {
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one-a"], live: true, can: ["agentOptions"], offers: true)
    one.setOffers(agents: agentsJSON(account: "work"), accounts: accountsJSON("work", label: "W", icon: "briefcase", color: "blue"))
    defer { one.stop() }
    let registry = registry()
    let hosts = offering(registry, AgentOfferStore(), safety: 0.3)
    let record = try add(registry, one, name: "One")
    hosts.start()
    defer { hosts.stop() }
    let host = try #require(hosts.connection(for: record.id.uuidString))
    #expect(await until { host.offers?.identity(of: "claude").label == "W" })
    // the file was edited by hand: the host says nothing, and the next safety read finds it
    one.setOffers(agents: agentsJSON(account: "work"), accounts: accountsJSON("work", label: "Hand", icon: "briefcase", color: "blue"))
    #expect(await until { host.offers?.identity(of: "claude").label == "Hand" })
}

// The models of Antigravity: the host runs its own CLI and says them (docs/adr/server/0079, `harnessModels`); the app runs nothing and keeps them by host.

private func modelsJSON(_ ids: [String]) -> String { "[" + ids.map { #"{"id":"\#($0)","label":"Label of \#($0)"}"# }.joined(separator: ",") + "]" }
private func accountsWithAgy(label: String, agyFound: Bool = true) -> String {
    #"[{"name":"work","harness":"claude","found":true,"label":"\#(label)"},{"name":"antigravity","harness":"agy","found":\#(agyFound)}]"#
}

@MainActor @Test func everyHostListsTheModelsOfItsOwnAgyCLIOnceAndAnOldHostHasNoneAndOneHostsAccountChangeDropsOnlyItsModels() async throws {
    let local = try FixtureServer(fixtures: fixtures, announcesLiveUpdates: true, announcesOffers: true)
    local.changeProviders(["claude": ["harness": "claude"], "antigravity": ["harness": "agy"]])
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["one-a"], live: true, can: ["agentOptions"], offers: true, harnessModels: true)
    let two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["two-a"], live: true, can: ["agentOptions"], offers: true, harnessModels: true)
    let old = try RemoteHostServer(.serving(version: "0.26.0"), sessions: ["old-a"], can: ["agentOptions"])
    one.setOffers(agents: agentsJSON(account: "work"), accounts: accountsWithAgy(label: "One"))
    two.setOffers(agents: agentsJSON(account: "work"), accounts: accountsWithAgy(label: "Two"))
    one.setModels(modelsJSON(["one-low", "one-high"]))
    two.setModels(modelsJSON(["two-medium"]))
    defer { [one, two, old].forEach { $0.stop() }; local.stop() }
    let registry = registry(folder: local.home)
    let file = URL(fileURLWithPath: NSTemporaryDirectory() + "carrier-models-\(UUID().uuidString)/agent-offers.json")
    let store = AgentOfferStore(file: file)
    let hosts = offering(registry, store)
    let first = try add(registry, one, name: "One"), second = try add(registry, two, name: "Two"), third = try add(registry, old, name: "Old")
    hosts.start()
    defer { hosts.stop() }
    let (a, b, c) = (try #require(hosts.connection(for: first.id.uuidString)), try #require(hosts.connection(for: second.id.uuidString)), try #require(hosts.connection(for: third.id.uuidString)))
    #expect(await until { store.harnessModels("agy", host: a.id) != nil && store.harnessModels("agy", host: b.id) != nil && store.harnessModels("agy", host: hosts.thisMac.id) != nil && c.offers != nil })
    // each host says the models of its own CLI: the same harness, other lists
    #expect(store.harnessModels("agy", host: a.id)?.map(\.id) == ["one-low", "one-high"] && store.harnessModels("agy", host: b.id)?.map(\.id) == ["two-medium"])
    // This Mac is a host like the others: its own service says them (the fixture answers from its golden)
    #expect(store.harnessModels("agy", host: hosts.thisMac.id)?.first?.id == "gemini-4-argon-low" && local.sessionsRequests["harnessModels"] == 1)
    // an old host does not list the request: no models, nothing asked of it, and not an error
    try await Task.sleep(for: .milliseconds(200))
    #expect(store.harnessModels("agy", host: c.id) == nil && old.asks("harnessModels") == 0 && c.offers?.rev == nil)
    #expect(one.asks("harnessModels") == 1 && two.asks("harnessModels") == 1)
    // asked again by the picker while they are kept: the host's answer is the same and the host is asked, but nothing is dropped or doubled
    let kept = store.harnessModels("agy", host: a.id)
    #expect(try await store.refreshHarnessModels("agy", host: a.id, client: a.client) == kept)
    // written for the hosts that say a revision, never for the old one, and read by the next launch
    let later = AgentOfferStore(file: file)
    #expect(later.harnessModels("agy", host: a.id) == kept && later.harnessModels("agy", host: b.id)?.map(\.id) == ["two-medium"] && later.harnessModels("agy", host: c.id) == nil)

    // host One's account changes (and its CLI now lists another model): only its models are dropped and asked again, nobody else is asked anything
    let before = (two.asks("harnessModels"), local.sessionsRequests["harnessModels"] ?? 0)
    one.setModels(modelsJSON(["one-new"]))
    one.setOffers(agents: agentsJSON(account: "work"), accounts: accountsWithAgy(label: "One2"))
    one.notifyOffers()
    #expect(await until { store.harnessModels("agy", host: a.id)?.map(\.id) == ["one-new"] })
    try await Task.sleep(for: .milliseconds(200))
    #expect(store.harnessModels("agy", host: b.id)?.map(\.id) == ["two-medium"] && two.asks("harnessModels") == before.0 && (local.sessionsRequests["harnessModels"] ?? 0) == before.1)

    // a host that leaves the registry takes its models with it
    registry.remove(first)
    #expect(await until { hosts.connection(for: first.id.uuidString) == nil })
    #expect(store.harnessModels("agy", host: first.id.uuidString) == nil && store.harnessModels("agy", host: second.id.uuidString) != nil)
}

@MainActor @Test func aHostWithNoAgyAccountFoundIsNotAskedAndOneWhoseCLIFailsIsNotAskedAgainInTheBackgroundUnderTheSameRevision() async throws {
    let missing = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["m-a"], live: true, can: ["agentOptions"], offers: true, harnessModels: true)
    let failing = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["f-a"], live: true, can: ["agentOptions"], offers: true, harnessModels: true)
    missing.setOffers(agents: agentsJSON(account: "work"), accounts: accountsWithAgy(label: "M", agyFound: false))
    failing.setOffers(agents: agentsJSON(account: "work"), accounts: accountsWithAgy(label: "F"))
    failing.setModels("[]", fail: true)
    defer { [missing, failing].forEach { $0.stop() } }
    let registry = registry()
    let store = AgentOfferStore()
    let hosts = offering(registry, store)
    let first = try add(registry, missing, name: "Missing"), second = try add(registry, failing, name: "Failing")
    hosts.start()
    defer { hosts.stop() }
    let (m, f) = (try #require(hosts.connection(for: first.id.uuidString)), try #require(hosts.connection(for: second.id.uuidString)))
    #expect(await until { failing.asks("harnessModels") == 1 && m.offers != nil })
    // the offers are read again (a safety read, a Check again): the revision is the same, so the CLI is not run again by the background
    f.refreshOffers()
    #expect(await until { failing.asks("offers") >= 2 })
    try await Task.sleep(for: .milliseconds(200))
    #expect(failing.asks("harnessModels") == 1 && missing.asks("harnessModels") == 0)
    #expect(store.harnessModels("agy", host: f.id) == nil && store.harnessModels("agy", host: m.id) == nil)
    // a person who opens the picker asks it, and the refusal is theirs to see
    await #expect(throws: ControlError.self) { try await store.refreshHarnessModels("agy", host: f.id, client: f.client) }
    #expect(failing.asks("harnessModels") == 2)
    // the host's CLI works now and its offers change: the new revision is asked once and kept
    failing.setModels(modelsJSON(["fixed"]))
    failing.setOffers(agents: agentsJSON(account: "work"), accounts: accountsWithAgy(label: "F2"))
    failing.notifyOffers()
    #expect(await until { store.harnessModels("agy", host: f.id)?.map(\.id) == ["fixed"] })
}
