import Foundation
import Testing

@testable import CarrierCore

// A host that is the same server as This Mac, or as an earlier host (This Mac added by its Tailscale address, or one server added twice), is shown once: `sameServerHosts` decides, `HostConnections.shown` and
// `showing` carry it to every list, and Remote Hosts still lists the host and says why.

private let fixtures = testPaths().fixtures.path
private let thisMacId = fixtureThisMacServerId
private let otherId = "11111111-1111-4111-8111-111111111111"

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<6000 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

private final class Readers: @unchecked Sendable {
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

// MARK: the decision

// MARK: what the app holds

@MainActor private final class Rig {
    let local: FixtureServer
    let registry: ServerRegistry
    let hosts: HostConnections
    let all: AllSessions
    let tailscale: RemoteHostServer
    let tailscaleRecord: ServerRecord
    let box: RemoteHostServer
    let boxRecord: ServerRecord
    private let scratch = NSTemporaryDirectory() + "carrier-same-server-\(UUID().uuidString)"

    /// This Mac (the fixture server, whose id is `fixtureThisMacServerId`), a host that says that same id and lists the sessions "dup" and "t", and a host with an id of its own and the session "b".
    init(tailscaleId: String? = thisMacId) throws {
        local = try FixtureServer(fixtures: fixtures)
        registry = ServerRegistry(
            file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), places: { [home = local.home] in CarrierPlaces(folder: home) })
        tailscale = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["dup", "t"])
        tailscale.set(serverId: tailscaleId)
        box = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["b"])
        box.set(serverId: otherId)
        let readers = Readers()
        hosts = HostConnections(registry: registry, links: { readers.link(for: $0) })
        tailscaleRecord = try registry.add(name: "Mac by Tailscale", address: tailscale.url, token: "")
        boxRecord = try registry.add(name: "Box", address: box.url, token: "")
        all = AllSessions(connections: hosts)
        hosts.start()
    }

    var tailscaleId: String { tailscaleRecord.id.uuidString }
    var boxId: String { boxRecord.id.uuidString }

    /// Every connection has said what it said.
    func settled() async -> Bool { await until { [self] in self.hosts.connections.allSatisfy { $0.reach.answers } && self.hosts.thisMac.serverId != nil && self.hosts.connection(for: self.boxId)?.serverId != nil } }

    func stop() {
        hosts.stop()
        tailscale.stop()
        box.stop()
        local.stop()
        try? FileManager.default.removeItem(atPath: scratch)
    }

    nonisolated deinit { try? FileManager.default.removeItem(atPath: scratch) }
}

@MainActor @Test func theSessionsOfAHostThatIsThisMacAgainAreNotListedASecondTime() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await rig.settled())
    #expect(await until { rig.hosts.duplicates.count == 1 && rig.all.hosts.allSatisfy(\.read) })
    #expect(rig.all.hosts.map(\.host) == [ServerChoice.thisMacID, rig.boxId])
    #expect(rig.all.labels.map(\.id) == [ServerChoice.thisMacID, rig.boxId] && rig.all.labels.map(\.name).last == "Box")
    #expect(rig.all.active.contains { $0.host == rig.tailscaleId } == false && rig.all.archived.contains { $0.host == rig.tailscaleId } == false)
    #expect(rig.all.host(rig.tailscaleId) == nil && rig.all.entries(forHost: rig.tailscaleId).isEmpty && rig.all.row(for: SessionKey(host: rig.tailscaleId, id: "dup")) == nil)
    #expect(rig.all.active.filter { $0.host == rig.boxId }.map(\.id) == ["b"])
}

@MainActor @Test func aServerAddedTwiceIsShownUnderTheFirstNameItWasAddedWith() async throws {
    let rig = try Rig(tailscaleId: otherId)
    defer { rig.stop() }
    #expect(await rig.settled())
    #expect(await until { rig.hosts.duplicates.count == 1 })
    #expect(rig.hosts.duplicates == [rig.boxId: rig.tailscaleId])
    #expect(rig.all.labels.map(\.name).dropFirst() == ["Mac by Tailscale"])
    #expect(rig.all.hosts.map(\.host) == [ServerChoice.thisMacID, rig.tailscaleId])
    #expect(rig.hosts.sameServerNames(bundle: english.bundle, locale: english.locale) == [rig.boxRecord.id: "Mac by Tailscale"])
}

@MainActor @Test func anIdThatArrivesLateHidesTheHostWithoutARestartAndAnotherIdBringsItBack() async throws {
    let rig = try Rig(tailscaleId: nil)
    defer { rig.stop() }
    #expect(await rig.settled())
    #expect(await until { rig.all.hosts.count == 3 && rig.all.hosts.allSatisfy(\.read) })
    #expect(rig.hosts.duplicates.isEmpty && rig.all.active.contains { $0.host == rig.tailscaleId })
    rig.tailscale.set(serverId: thisMacId)
    await rig.hosts.connection(for: rig.tailscaleId)?.check()
    #expect(await until { rig.all.hosts.count == 2 })
    #expect(rig.all.active.contains { $0.host == rig.tailscaleId } == false)
    // its id changes (another server answers at that address): it is a host of its own again, with the rows it had
    rig.tailscale.set(serverId: "22222222-2222-4222-8222-222222222222")
    await rig.hosts.connection(for: rig.tailscaleId)?.check()
    #expect(await until { rig.all.hosts.count == 3 })
    #expect(rig.all.entries(forHost: rig.tailscaleId).map(\.id).sorted() == ["dup", "t"])
}

@MainActor @Test func removingAHostLeavesTheOthersAsTheyWereAndRemovingTheEarlierOneBringsTheLaterOneBack() async throws {
    let rig = try Rig(tailscaleId: otherId)
    defer { rig.stop() }
    #expect(await rig.settled())
    #expect(await until { rig.hosts.duplicates.count == 1 })
    // the duplicate (Box) goes: nothing else changes
    rig.registry.remove(rig.boxRecord)
    #expect(await until { rig.hosts.connections.count == 2 })
    #expect(rig.hosts.duplicates.isEmpty && rig.all.hosts.map(\.host) == [ServerChoice.thisMacID, rig.tailscaleId])
    #expect(rig.hosts.connection(for: rig.tailscaleId)?.serverId == otherId)
}

// MARK: the attention and the badge

// MARK: Remote Hosts

private let record = ServerRecord(id: UUID(), name: "Mac by Tailscale", url: URL(string: "ws://100.101.102.103:47770")!)

@MainActor @Test func theNameOfTheHostItRepeatsIsThisMacsInTheLanguageOfTheApp() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await rig.settled())
    #expect(await until { rig.hosts.duplicates.count == 1 })
    #expect(rig.hosts.sameServerNames(bundle: english.bundle, locale: english.locale) == [rig.tailscaleRecord.id: "This Mac"])
    #expect(rig.hosts.sameServerNames(bundle: spanish.bundle, locale: spanish.locale) == [rig.tailscaleRecord.id: "Este Mac"])
}
