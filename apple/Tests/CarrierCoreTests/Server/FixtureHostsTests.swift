import Foundation
import Testing

@testable import CarrierCore

// `--fixture-hosts`: This Mac, Mac Studio and build-box as the app shows them under `--fixture` (docs/adr/server/0078), read through the same connections the app holds.

private let appFixture = testPaths().root.appendingPathComponent("macos/AppFixture").path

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

@MainActor private final class Rig {
    let local: FixtureServer
    let fixtureHosts: FixtureHosts
    let hosts: HostConnections
    let all: AllSessions
    private let scratch = NSTemporaryDirectory() + "carrier-fixture-hosts-\(UUID().uuidString)"

    init(down: Bool = false, reading: Bool = false) throws {
        let plan = try FixtureHosts.Plan(fixtures: appFixture)
        local = try FixtureServer(fixtures: testPaths().fixtures.path, thisMacSessions: plan.thisMac)
        do {
            let registry = ServerRegistry(
                file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), places: { [home = local.home] in CarrierPlaces(folder: home) })
            fixtureHosts = try FixtureHosts(plan: plan, registry: registry, down: down, reading: reading)
            let readers = Readers()
            hosts = HostConnections(registry: registry, links: { readers.link(for: $0) })
            all = AllSessions(connections: hosts)
            hosts.start()
        } catch {
            local.stop()
            try? FileManager.default.removeItem(atPath: scratch)
            throw error
        }
    }

    func stop() {
        hosts.stop()
        fixtureHosts.stop()
        local.stop()
        try? FileManager.default.removeItem(atPath: scratch)
    }

    nonisolated deinit { try? FileManager.default.removeItem(atPath: scratch) }
}

@MainActor @Test func theFixtureShowsThisMacMacStudioAndBuildBoxEachWithItsSessions() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.all.hosts.count == 3 && rig.all.hosts.allSatisfy(\.read) })
    let labels = rig.all.labels
    #expect(labels.map(\.name).dropFirst() == ["Mac Studio", "build-box"] && labels.first?.isLocal == true)
    #expect(labels.map(\.icon).dropFirst() == [.desktop, .server] && labels.allSatisfy { $0.status == .connected })
    let rows = rig.all.active
    for label in labels { #expect(rows.contains { $0.host == label.id }, "\(label.name) has sessions") }
    // the same project on two hosts, a waiting session, a pinned, a done and a snoozed one, and a long title
    #expect(Set(rows.filter { $0.workspace == "carrier" }.map(\.host)).count >= 2)
    #expect(rows.contains { $0.state == .waiting })
    // the marks come from the hosts' own sessions: pinned and unread on the remote hosts, pinned, snoozed and unread on This Mac
    #expect(rows.contains { $0.pinned && $0.host != ServerChoice.thisMacID } && rows.contains { $0.unread && $0.host != ServerChoice.thisMacID })
    #expect(rows.contains { $0.pinned && $0.host == ServerChoice.thisMacID } && rows.contains { $0.snoozedUntil != nil && $0.host == ServerChoice.thisMacID })
    #expect(rows.contains { $0.title.count > 50 })
    // a list with these labels is By host, with a section for each
    let shown = sidebarSessions(rows, hosts: labels, by: .host, bundle: english.bundle, locale: english.locale)
    #expect(shown.hosts.map(\.host.name) == labels.map(\.name))
}

@MainActor @Test func aFixtureHostThatGoesQuietKeepsItsLastRowsAsNotAnswering() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.all.hosts.count == 3 && rig.all.hosts.allSatisfy(\.read) })
    let studio = try #require(rig.all.labels.first { $0.name == "Mac Studio" })
    rig.fixtureHosts.stopFirst()
    #expect(await until { rig.all.labels.first { $0.id == studio.id }?.status == .notAnswering })
    #expect(rig.all.entries(forHost: studio.id).isEmpty == false && rig.all.entries(forHost: studio.id).allSatisfy(\.stale))
    #expect(rig.all.labels.filter { $0.status == .connected }.count == 2)
}

@MainActor @Test func eachFixtureHostAnswersItsOwnUsageSoARemoteSessionsButtonDiffersFromThisMacs() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.all.hosts.count == 3 && rig.all.hosts.allSatisfy(\.read) })
    let (studio, box) = (try #require(rig.hosts.connections.first { $0.name == "Mac Studio" }), try #require(rig.hosts.connections.first { $0.name == "build-box" }))
    for connection in [rig.hosts.thisMac, studio, box] { await connection.usage.load() }
    func five(_ connection: HostConnection, _ account: String) -> Double? { accountUsage(account, in: connection.usage.quotas, now: 0)?.five?.used }
    // This Mac's `claude` is at 42 %, the account behind Mac Studio's claude agent is its own, and build-box's `claude` is another number again
    #expect(five(rig.hosts.thisMac, "claude") == 0.42 && five(studio, "studio-work") == 0.12 && five(box, "claude") == 0.96)
    #expect(five(studio, "claude") == nil && five(box, "gemini") == nil && rig.hosts.thisMac.usage.quotas.contains { $0.account == "studio-work" } == false)
}

@MainActor @Test func theFixtureHostThatSaysThisMacsServerIdIsConnectedButShownOnlyInRemoteHosts() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    #expect(await until { rig.hosts.duplicates.count == 1 && rig.all.hosts.count == 3 && rig.all.hosts.allSatisfy(\.read) })
    let copy = try #require(rig.hosts.connections.first { $0.name == "Mac (Tailscale)" })
    #expect(copy.reach.answers && copy.serverId == fixtureThisMacServerId && rig.hosts.thisMac.serverId == fixtureThisMacServerId)
    #expect(rig.hosts.duplicates == [copy.id: ServerChoice.thisMacID])
    // not in the sidebar's hosts, rows or choices, and Remote Hosts says whose copy it is
    #expect(rig.all.labels.map(\.name).dropFirst() == ["Mac Studio", "build-box"] && rig.all.active.allSatisfy { $0.host != copy.id })
    #expect(rig.hosts.shown.count == 3 && rig.hosts.showing(rig.hosts.connections.map(\.choice)).contains { $0.id == copy.id } == false)
    guard case .remote(let record) = copy.choice else { Issue.record("a remote host"); return }
    #expect(remoteHostRows(records: [record], reach: [record.id: copy.reach], sameAs: rig.hosts.sameServerNames(bundle: english.bundle, locale: english.locale), bundle: english.bundle, locale: english.locale)[0].sameServer == "Same server as This Mac")
}
