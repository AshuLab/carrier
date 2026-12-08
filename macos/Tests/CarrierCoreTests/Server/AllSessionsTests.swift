import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures.path

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<600 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

/// One reader per address, at the pace of the tests: what `HostConnections` is given in place of the app's shared readers.
private final class PacedReaders: @unchecked Sendable {
    private let lock = NSLock()
    private var links: [ServiceAddress: SessionsLink] = [:]

    func link(for address: ServiceAddress) -> SessionsLink {
        lock.withLock {
            if let known = links[address] { return known }
            let made = SessionsLink(address: address, pace: { 0.02 }, looking: { true }, safety: { _ in 20 }, log: { _ in })
            links[address] = made
            return made
        }
    }
}

private func hostsRegistry(folder: String = "/tmp/cc-all-sessions") -> ServerRegistry {
    let scratch = NSTemporaryDirectory() + "carrier-all-sessions-\(UUID().uuidString)"
    return ServerRegistry(
        file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), places: { CarrierPlaces(folder: folder) })
}

@MainActor private func hostsConnections(_ registry: ServerRegistry) -> HostConnections {
    let readers = PacedReaders()
    return HostConnections(registry: registry, links: { readers.link(for: $0) })
}

@MainActor private func hostsAdd(_ registry: ServerRegistry, _ server: RemoteHostServer, name: String) throws -> ServerRecord {
    try registry.add(name: name, address: server.url, token: "")
}

@MainActor private func ids(_ rows: [SessionRow]) -> [String] { rows.map(\.id) }

/// Two live remote hosts that list a session with the same id, and the sessions of every host as the app holds them.
@MainActor private struct Rig {
    let one: RemoteHostServer
    let two: RemoteHostServer
    let servers: ServerRegistry
    let hosts: HostConnections
    let all: AllSessions
    let first: ServerRecord
    let second: ServerRecord

    init(one oneSessions: [String] = ["dup", "a"], two twoSessions: [String] = ["dup", "b"]) throws {
        one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: oneSessions)
        two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: twoSessions)
        servers = hostsRegistry()
        hosts = hostsConnections(servers)
        first = try hostsAdd(servers, one, name: "One")
        second = try hostsAdd(servers, two, name: "Two")
        all = AllSessions(connections: hosts)
        hosts.start()
    }

    var oneId: String { first.id.uuidString }
    var twoId: String { second.id.uuidString }
    func stop() {
        hosts.stop()
        one.stop()
        two.stop()
    }
}

// Rows per host, each with its host.

@MainActor @Test func everyHostsRowsCarryTheirHostAndTwoHostsWithTheSameSessionIdStayDistinct() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.all.host(rig.oneId)?.read == true && rig.all.host(rig.twoId)?.read == true })
    #expect(ids(rig.all.entries(forHost: rig.oneId)) == ["dup", "a"] && ids(rig.all.entries(forHost: rig.twoId)) == ["dup", "b"])
    #expect(rig.all.entries(forHost: rig.oneId).allSatisfy { $0.host == rig.oneId } && rig.all.entries(forHost: rig.twoId).allSatisfy { $0.host == rig.twoId })
    // the same id, two sessions: found by key, never mixed
    let mine = try #require(rig.all.row(for: SessionKey(host: rig.oneId, id: "dup"))), theirs = try #require(rig.all.row(for: SessionKey(host: rig.twoId, id: "dup")))
    #expect(mine.key != theirs.key && mine.host == rig.oneId && theirs.host == rig.twoId)
    #expect(rig.all.row(for: SessionKey(host: rig.oneId, id: "b")) == nil && rig.all.row(for: SessionKey(host: "nobody", id: "dup")) == nil)
    // the merged list has both, and the keys are unique where the ids are not
    let merged = rig.all.active
    #expect(merged.count == 4 && Set(merged.map(\.key)).count == 4 && Set(merged.map(\.id)).count == 3)
}

@MainActor @Test func theMergedListIsNewestFirstAndAHostThatListedFirstWinsATie() async throws {
    let local = try FixtureServer(fixtures: fixtures)
    defer { local.stop() }
    let one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["x", "y"])
    let two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["z"])
    defer { [one, two].forEach { $0.stop() } }
    let registry = hostsRegistry(folder: local.home)
    let hosts = hostsConnections(registry)
    let first = try hostsAdd(registry, one, name: "One"), second = try hostsAdd(registry, two, name: "Two")
    let all = AllSessions(connections: hosts)
    hosts.start()
    defer { hosts.stop() }
    #expect(await until { all.hosts.count == 3 && all.hosts.allSatisfy(\.read) })
    let merged = all.active
    #expect(merged.map(\.sortedAt) == merged.map(\.sortedAt).sorted(by: >), "newest first")
    #expect(merged.contains { $0.host == ServerChoice.thisMacID } && merged.count == all.hosts.map { $0.active.count }.reduce(0, +))
    // the remote rows all have the same time: their order is the order of the hosts, then the host's own
    let remote = merged.filter { $0.host != ServerChoice.thisMacID }
    #expect(remote.map { "\($0.host == first.id.uuidString ? "one" : "two"):\($0.id)" } == ["one:x", "one:y", "two:z"])
    #expect(second.id.uuidString == all.hosts.last?.host && all.hosts.first?.host == ServerChoice.thisMacID)
}

// A host that fails, a host that goes.

@MainActor @Test func aHostThatStopsAnsweringKeepsItsLastRowsMarkedStaleAndTheOtherHostIsNotTouched() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    // both hosts read in full, not stale and connected, seen at one same moment: a read that is slow under load can mark a host stale between two looks
    let settled = { (id: String) in rig.all.host(id).map { $0.canPrune && $0.stale == false && $0.reach == .connected(version: "0.27.0") } ?? false }
    #expect(await until { settled(rig.oneId) && settled(rig.twoId) })
    rig.one.stop()
    #expect(await until { rig.all.host(rig.oneId)?.stale == true })
    let gone = try #require(rig.all.host(rig.oneId))
    #expect(gone.reach == .unreachable && ids(gone.rows) == ["dup", "a"], "its last good rows are still there")
    #expect(gone.read && gone.authoritative == false && gone.canPrune == false, "and say nothing of what is gone")
    #expect(gone.rows.allSatisfy(\.stale) && gone.answeredAt != nil, "each is flagged stale, and the host knows when it last answered")
    let label = try #require(rig.all.labels.first { $0.id == rig.oneId })
    #expect(label.status == .notAnswering && label.answeredAt == gone.answeredAt)
    #expect(rig.all.labels.first { $0.id == rig.twoId }?.status == .connected && rig.all.host(rig.twoId)?.rows.allSatisfy { $0.stale == false } == true)
    // the other host went on: its rows, its reach, and a change on it arrives
    let other = try #require(rig.all.host(rig.twoId))
    #expect(other.stale == false && other.reach == .connected(version: "0.27.0") && ids(other.rows) == ["dup", "b"])
    rig.two.set(sessions: ["dup", "b", "c"])
    #expect(await until { ids(rig.all.entries(forHost: rig.twoId)) == ["dup", "b", "c"] })
    #expect(ids(rig.all.entries(forHost: rig.oneId)) == ["dup", "a"])
}

@MainActor @Test func aHostThatWasNeverReadHasNoRowsAndIsNotReadNorPrunable() async throws {
    let down = try RemoteHostServer(.status(503))
    defer { down.stop() }
    let registry = hostsRegistry()
    let hosts = hostsConnections(registry)
    let record = try hostsAdd(registry, down, name: "Down")
    let all = AllSessions(connections: hosts)
    hosts.start()
    defer { hosts.stop() }
    #expect(await until { all.host(record.id.uuidString)?.reach == .sessionsDown })
    let host = try #require(all.host(record.id.uuidString))
    #expect(host.read == false && host.rows.isEmpty && host.canPrune == false)
}

@MainActor @Test func aHostThatIsRemovedTakesItsEntriesWithIt() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.all.host(rig.oneId)?.read == true && rig.all.host(rig.twoId)?.read == true })
    rig.servers.remove(rig.first)
    #expect(await until { rig.all.host(rig.oneId) == nil })
    #expect(rig.all.entries(forHost: rig.oneId).isEmpty && rig.all.row(for: SessionKey(host: rig.oneId, id: "a")) == nil)
    #expect(rig.all.hosts.map(\.host) == [ServerChoice.thisMacID, rig.twoId] && rig.all.active.allSatisfy { $0.host != rig.oneId })
    #expect(ids(rig.all.entries(forHost: rig.twoId)) == ["dup", "b"])
}

@MainActor @Test func aHostAddedLaterIsFollowedWithItsOwnRows() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    let three = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["dup", "late"])
    defer { three.stop() }
    let third = try hostsAdd(rig.servers, three, name: "Three")
    #expect(await until { ids(rig.all.entries(forHost: third.id.uuidString)) == ["dup", "late"] })
    #expect(rig.all.hosts.count == 4 && rig.all.active.filter { $0.id == "dup" }.count == 3)
}

// The host in use.

@MainActor @Test func theInUseViewFollowsTheHostTheRegistrySelects() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.all.host(rig.oneId)?.read == true && rig.all.host(rig.twoId)?.read == true })
    #expect(rig.all.inUse.host == ServerChoice.thisMacID)
    rig.servers.select(.remote(rig.second))
    #expect(await until { rig.all.inUse.host == rig.twoId })
    #expect(ids(rig.all.inUse.rows) == ["dup", "b"] && rig.all.inUse.rows.allSatisfy { $0.host == rig.twoId })
    rig.servers.select(.remote(rig.first))
    #expect(await until { rig.all.inUse.host == rig.oneId })
    #expect(ids(rig.all.inUse.rows) == ["dup", "a"])
}

// What is told: the stream says each read as it was, so a listener can tell a read in full from the rest.

@MainActor @Test func theStreamTellsTheHostsAlreadyReadNotAuthoritativeAndThenEachReadAsItHappened() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.all.host(rig.oneId)?.read == true })
    var changes = rig.all.updates().makeAsyncIterator()
    // what is held now comes first, as a copy nobody read for the listener
    var replayed: [HostSessions] = []
    while replayed.contains(where: { $0.host == rig.oneId }) == false, let next = await changes.next() { replayed.append(next) }
    #expect(replayed.filter { $0.host == rig.oneId }.allSatisfy { $0.authoritative == false && $0.read })
    // then a read of the host: its rows as the host said them, from that host
    rig.one.set(sessions: ["dup", "a", "new"])
    var told: HostSessions?
    while told == nil, let next = await changes.next() { if next.host == rig.oneId, ids(next.rows).contains("new") { told = next } }
    #expect(ids(told?.rows ?? []) == ["dup", "a", "new"] && told?.stale == false)
}

// Routing: the client of a session's host.

@MainActor @Test func aSessionKeyFindsItsHostsClientAndNoOtherAndNilWhenTheHostIsGone() throws {
    let registry = hostsRegistry()
    let hosts = hostsConnections(registry)
    let record = try registry.add(name: "A", address: "ws://127.0.0.1:47770", token: "t0ken")
    let remote = SessionKey(host: record.id.uuidString, id: "same"), mine = SessionKey(thisMac: "same")
    #expect(hosts.client(for: remote)?.address() == .webSocket(url: URL(string: "ws://127.0.0.1:47770/sessions")!, token: "t0ken"))
    #expect(hosts.client(for: mine)?.address() == hosts.thisMac.client.address(), "the same id on This Mac is This Mac's client")
    #expect(hosts.client(for: remote)?.address() != hosts.client(for: mine)?.address())
    // never the server in use: choosing This Mac or the other one changes nothing
    registry.select(.remote(record))
    #expect(hosts.client(for: mine)?.address() == hosts.thisMac.client.address())
    registry.remove(record)
    #expect(hosts.client(for: remote) == nil && hosts.client(for: SessionKey(host: "nobody", id: "x")) == nil)
    #expect(hosts.client(for: mine) != nil)
    #expect(hosts.thisMac.key(for: "s") == SessionKey(thisMac: "s"))
}

@MainActor @Test func aHostGivenANewAddressStartsItsListOverAndSaysWhichAddressTheRowsWereReadAt() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.all.host(rig.oneId)?.read == true })
    #expect(rig.all.host(rig.oneId)?.epoch == 0)
    _ = try #require(try rig.servers.update(rig.first, name: "One", address: rig.two.url, token: "", icon: .cloud))
    #expect(await until { rig.all.host(rig.oneId).map { $0.read && ids($0.rows) == ["dup", "b"] } ?? false })
    #expect(rig.all.host(rig.oneId)?.epoch == 1, "what was read at the old address is not this list")
    #expect(rig.all.host(rig.twoId)?.epoch == 0, "and no other host is told")
}

// What a host stops being is told as it happens, not at the next read of some host: the notification watcher forgets its memory then.

/// Every change the stream tells, collected as it comes.
@MainActor private final class Heard {
    var changes: [HostSessions] = []
    private var task: Task<Void, Never>?

    init(_ stream: AsyncStream<HostSessions>) {
        task = Task { @MainActor [weak self] in for await change in stream { self?.changes.append(change) } }
    }

    deinit { task?.cancel() }
}

@MainActor @Test func aHostThatIsRemovedIsToldToTheListenersAtOnceAsAChangeWithNoList() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.all.host(rig.oneId)?.read == true && rig.all.host(rig.twoId)?.read == true })
    let heard = Heard(rig.all.updates())
    rig.servers.remove(rig.first)
    #expect(await until { heard.changes.contains { $0.host == rig.oneId && $0.read == false } })
    let gone = try #require(heard.changes.last { $0.host == rig.oneId })
    #expect(gone.read == false && gone.rows.isEmpty && gone.canPrune == false)
}

@MainActor @Test func aHostGivenANewAddressIsToldToTheListenersWithItsNewEpochAndNoListWhateverItAnswersAtTheNewOne() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.all.host(rig.oneId)?.read == true })
    let heard = Heard(rig.all.updates())
    // no server answers at the new address, so nothing is read there: the listeners hear the new epoch and no rows (from the change itself or from the first failed read, whichever is first)
    let nowhere = try RemoteHostServer(.serving(version: "0.27.0"), sessions: [])
    nowhere.stop()
    _ = try #require(try rig.servers.update(rig.first, name: "One", address: nowhere.url, token: "", icon: .cloud))
    #expect(await until { heard.changes.contains { $0.host == rig.oneId && $0.epoch == 1 && $0.read == false && $0.rows.isEmpty } })
}
