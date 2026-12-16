import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures.path

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<6000 {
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

private func makeHostsRegistry(scratchRoot: String, folder: String = "/tmp/cc-all-sessions") -> ServerRegistry {
    let scratch = scratchRoot + "/\(UUID().uuidString)"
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

    init(one oneSessions: [String] = ["dup", "a"], two twoSessions: [String] = ["dup", "b"], servers: ServerRegistry) throws {
        one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: oneSessions)
        two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: twoSessions)
        self.servers = servers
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

@MainActor @Suite final class AllSessionsTests {
private let scratchRoot = NSTemporaryDirectory() + "carrier-all-sessions-\(UUID().uuidString)"

nonisolated deinit { try? FileManager.default.removeItem(atPath: scratchRoot) }

private func hostsRegistry(folder: String = "/tmp/cc-all-sessions") -> ServerRegistry {
    makeHostsRegistry(scratchRoot: scratchRoot, folder: folder)
}

// Rows per host, each with its host.

@MainActor @Test func everyHostsRowsCarryTheirHostAndTwoHostsWithTheSameSessionIdStayDistinct() async throws {
    let rig = try Rig(servers: hostsRegistry())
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

// What is told: the stream says each read as it was, so a listener can tell a read in full from the rest.

// Routing: the client of a session's host.

@MainActor @Test func aSessionKeyFindsItsHostsClientAndNoOtherAndNilWhenTheHostIsGone() throws {
    let registry = hostsRegistry()
    let hosts = hostsConnections(registry)
    let record = try registry.add(name: "A", address: "ws://127.0.0.1:47770", token: "t0ken")
    let remote = SessionKey(host: record.id.uuidString, id: "same"), mine = SessionKey(thisMac: "same")
    #expect(hosts.client(for: remote)?.address() == .webSocket(url: URL(string: "ws://127.0.0.1:47770/sessions")!, token: "t0ken"))
    #expect(hosts.client(for: mine)?.address() == hosts.thisMac.client.address(), "the same id on This Mac is This Mac's client")
    #expect(hosts.client(for: remote)?.address() != hosts.client(for: mine)?.address())
    // a session of This Mac is always This Mac's, whatever else is registered
    registry.remove(record)
    #expect(hosts.client(for: remote) == nil && hosts.client(for: SessionKey(host: "nobody", id: "x")) == nil)
    #expect(hosts.client(for: mine) != nil)
    #expect(hosts.thisMac.key(for: "s") == SessionKey(thisMac: "s"))
}

@MainActor @Test func aHostGivenANewAddressStartsItsListOverAndSaysWhichAddressTheRowsWereReadAt() async throws {
    let rig = try Rig(servers: hostsRegistry())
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

@MainActor @Test func aHostGivenANewAddressIsToldToTheListenersWithItsNewEpochAndNoListWhateverItAnswersAtTheNewOne() async throws {
    let rig = try Rig(servers: hostsRegistry())
    defer { rig.stop() }
    #expect(await until { rig.all.host(rig.oneId)?.read == true })
    let heard = Heard(rig.all.updates())
    // no server answers at the new address, so nothing is read there: the listeners hear the new epoch and no rows (from the change itself or from the first failed read, whichever is first)
    let nowhere = try RemoteHostServer(.serving(version: "0.27.0"), sessions: [])
    nowhere.stop()
    _ = try #require(try rig.servers.update(rig.first, name: "One", address: nowhere.url, token: "", icon: .cloud))
    #expect(await until { heard.changes.contains { $0.host == rig.oneId && $0.epoch == 1 && $0.read == false && $0.rows.isEmpty } })
}
}
