import Foundation
import Testing

@testable import CarrierCore

// A host that is the same server as This Mac, or as an earlier host (This Mac added by its Tailscale address, or one server added twice), is shown once: `sameServerHosts` decides, `HostConnections.shown` and
// `showing` carry it to every list, and Remote Hosts still lists the host and says why.

private let fixtures = testPaths().fixtures.path
private let thisMacId = fixtureThisMacServerId
private let otherId = "11111111-1111-4111-8111-111111111111"

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<800 {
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

@Test func aHostThatIsTheSameServerAsAnEarlierOneIsLeftOutAndTheEarlierOneStays() {
    #expect(sameServerHosts([]).isEmpty)
    // order decides: This Mac first, then the order they were added
    #expect(sameServerHosts([("mac", "x"), ("tailscale", "x")]) == ["tailscale": "mac"])
    #expect(sameServerHosts([("a", "x"), ("mac", "x")]) == ["mac": "a"])
    // three hosts, two of them one server: the third is the repeat, the first stays alone
    #expect(sameServerHosts([("mac", "m"), ("b", "s"), ("c", "s")]) == ["c": "b"])
    // the same server added three times: every later one repeats the first, not the one before it
    #expect(sameServerHosts([("mac", "m"), ("a", "m"), ("b", "m")]) == ["a": "mac", "b": "mac"])
}

@Test func aHostThatDoesNotSayItsIdIsNeverTheSameAsAnother() {
    #expect(sameServerHosts([("mac", nil), ("a", nil), ("b", "")]).isEmpty)
    #expect(sameServerHosts([("mac", nil), ("a", "x"), ("b", nil), ("c", "x"), ("d", "")]) == ["c": "a"])
    #expect(sameServerHosts([("mac", "m"), ("a", nil)]).isEmpty)
}

// MARK: what the app holds

@MainActor private struct Rig {
    let local: FixtureServer
    let registry: ServerRegistry
    let hosts: HostConnections
    let all: AllSessions
    let tailscale: RemoteHostServer
    let tailscaleRecord: ServerRecord
    let box: RemoteHostServer
    let boxRecord: ServerRecord

    /// This Mac (the fixture server, whose id is `fixtureThisMacServerId`), a host that says that same id and lists the sessions "dup" and "t", and a host with an id of its own and the session "b".
    init(tailscaleId: String? = thisMacId) throws {
        local = try FixtureServer(fixtures: fixtures)
        let scratch = NSTemporaryDirectory() + "carrier-same-server-\(UUID().uuidString)"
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
    func settled() async -> Bool { await until { hosts.connections.allSatisfy { $0.reach.answers } && hosts.thisMac.serverId != nil && hosts.connection(for: boxId)?.serverId != nil } }

    func stop() {
        hosts.stop()
        tailscale.stop()
        box.stop()
        local.stop()
    }
}

@MainActor @Test func thisMacLearnsItsOwnServerIdThroughHostInfoAndARemoteHostThatSaysTheSameOneIsADuplicate() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await rig.settled())
    #expect(await until { rig.hosts.connection(for: rig.tailscaleId)?.serverId == thisMacId })
    #expect(rig.hosts.thisMac.serverId == thisMacId)
    #expect(rig.hosts.duplicates == [rig.tailscaleId: ServerChoice.thisMacID])
    #expect(rig.hosts.shown.map(\.id) == [ServerChoice.thisMacID, rig.boxId])
    // the duplicate stays connected: only what draws and counts leaves it out
    #expect(rig.hosts.connections.count == 3 && rig.hosts.connection(for: rig.tailscaleId)?.reach.answers == true)
    #expect(rig.hosts.showing(rig.registry.choices).map(\.id) == [ServerChoice.thisMacID, rig.boxId])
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

@MainActor @Test func removingTheEarlierHostMakesTheLaterOneTheOneThatStays() async throws {
    let rig = try Rig(tailscaleId: otherId)
    defer { rig.stop() }
    #expect(await rig.settled())
    #expect(await until { rig.hosts.duplicates.count == 1 && rig.all.hosts.allSatisfy(\.read) })
    rig.registry.remove(rig.tailscaleRecord)
    #expect(await until { rig.all.hosts.map(\.host) == [ServerChoice.thisMacID, rig.boxId] })
    #expect(rig.all.entries(forHost: rig.boxId).map(\.id) == ["b"] && rig.hosts.duplicates.isEmpty)
}

// MARK: the attention and the badge

private final class Centre: NotificationCentre {
    var banners: [EpicNotification] = []
    func post(_ notifications: [EpicNotification]) { banners += notifications }
    func sendTest() {}
}

@MainActor @Test func aDuplicateHostsWaitingSessionsAreNeitherABannerNorAGhostInTheBadge() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    let centre = Centre()
    var badge = -1
    let watcher = NotificationWatcher(centre: centre, setBadge: { badge = $0 }, bundle: english.bundle, locale: english.locale)
    let pipeline = SessionsPipeline(
        snapshot: { SessionsPipeline.Snapshot(rows: rig.all.active, labels: rig.all.labels) }, menu: { _, _ in }, keepAwake: { _ in }, attention: { watcher.react(toSessions: $0, hosts: $1) })
    let changes = rig.all.updates()
    let running = Task { @MainActor in await pipeline.run(changes) }
    defer { running.cancel() }
    #expect(await rig.settled())
    #expect(await until { rig.hosts.duplicates.count == 1 && rig.all.hosts.allSatisfy(\.read) })
    // This Mac's own fixture sessions may wait too: what the badge holds now is the base
    let base = badge
    #expect(base >= 0)
    // two sessions wait on the host that is This Mac again, and one on Box
    rig.tailscale.set(sessions: ["dup": "waiting_approval", "t": "waiting_approval"])
    rig.box.set(sessions: ["b": "waiting_approval"])
    #expect(await until { badge == base + 1 })
    try await Task.sleep(for: .milliseconds(300))
    #expect(badge == base + 1 && centre.banners.allSatisfy { $0.session?.host != rig.tailscaleId })
}

// MARK: Remote Hosts

private let record = ServerRecord(id: UUID(), name: "Mac by Tailscale", url: URL(string: "ws://100.101.102.103:47770")!)

@Test func theRemoteHostsRowOfADuplicateSaysWhichServerItIsInBothLanguages() {
    let reach: [UUID: HostReach] = [record.id: .connected(version: "0.27.0")]
    let plain = remoteHostRows(records: [record], reach: reach, appVersion: "0.27.0", bundle: english.bundle, locale: english.locale)[0]
    #expect(plain.sameServer == nil && plain.detail == "Connected · ws://100.101.102.103:47770 · 0.27.0")
    let thisMac = remoteHostRows(records: [record], reach: reach, appVersion: "0.27.0", sameAs: [record.id: "This Mac"], bundle: english.bundle, locale: english.locale)[0]
    #expect(thisMac.sameServer == "Same server as This Mac" && thisMac.detail == "Same server as This Mac · Connected · ws://100.101.102.103:47770 · 0.27.0")
    let named = remoteHostRows(records: [record], reach: reach, appVersion: "0.27.0", sameAs: [record.id: "Studio"], bundle: spanish.bundle, locale: spanish.locale)[0]
    #expect(named.sameServer == "El mismo servidor que Studio" && named.detail.hasPrefix("El mismo servidor que Studio · Conectado"))
}

@MainActor @Test func theNameOfTheHostItRepeatsIsThisMacsInTheLanguageOfTheApp() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await rig.settled())
    #expect(await until { rig.hosts.duplicates.count == 1 })
    #expect(rig.hosts.sameServerNames(bundle: english.bundle, locale: english.locale) == [rig.tailscaleRecord.id: "This Mac"])
    #expect(rig.hosts.sameServerNames(bundle: spanish.bundle, locale: spanish.locale) == [rig.tailscaleRecord.id: "Esta Mac"])
}
