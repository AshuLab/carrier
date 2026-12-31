import Foundation
import Testing

@testable import CarrierCore

// The Fleet of several hosts read through their connections, against the iPhone's fixture hosts, whose engines answer as `carrier server` serves them.

private let phoneFixtures = testPaths().root.appendingPathComponent("ios/Carrier/Fixtures").path

@MainActor private final class Phone {
    let folder = URL(fileURLWithPath: NSTemporaryDirectory() + "hosts-fleet-\(UUID().uuidString)")
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
    let hosts: FixtureHosts
    let connections: HostConnections

    init(_ state: FixtureFleet = .working) throws {
        hosts = try FixtureHosts(plan: FixtureHosts.Plan(fixtures: phoneFixtures, fleet: state), registry: registry, down: false, reading: false)
        connections = HostConnections(registry: registry)
    }

    func fleet() -> HostsFleet {
        let fleet = HostsFleet(connections: connections, folder: folder, configs: EngineConfigStore())
        fleet.sync()
        return fleet
    }

    func end(_ fleet: HostsFleet...) {
        fleet.forEach { $0.foreground(false) }
        connections.foreground(false)
        hosts.stop()
        try? FileManager.default.removeItem(at: folder)
    }

    var files: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted() }
}

@MainActor private func until(_ done: () -> Bool) async -> Bool {
    for _ in 0..<1000 {
        if done() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return false
}

@MainActor @Test func theHostsEpicsAreOneListAndAPauseIsOfOneHost() async throws {
    let phone = try Phone(), fleet = phone.fleet()
    defer { phone.end(fleet) }
    fleet.foreground(true)
    #expect(await until { fleet.hosts.count { $0.value.mode == .running } == 2 })
    let list = fleet.list()
    #expect(list.groups.map(\.section) == [.yourTurn, .ready, .running, .queued, .finished])
    #expect(list.rows(.queued).map(\.id) == ["acme/carrier#418", "acme/web#112"], "the one both queue once")
    #expect(list.rows(.running).contains { $0.id == "acme/carrier#398" } && list.rows(.finished).contains { $0.id == "acme/carrier#398" } == false)
    #expect(list.waiting == 4 && fleet.waiting == 4)

    let studio = try #require(fleet.hosts.first { $0.connection.name == "Mac Studio" })
    #expect(await studio.send(.pause))
    #expect(await until { fleet.list().notices.map(\.title) == [Copy.phoneFleetPausedTitle(name: "Mac Studio")] })
    #expect(await studio.send(.resume))
    #expect(await until { fleet.list().notices.isEmpty })
    #expect(await fleet.checkNow() == [])
}

@MainActor @Test func whatEachHostSaidIsKeptForTheNextLaunchAndGoesWithTheHost() async throws {
    let phone = try Phone(), first = phone.fleet()
    first.foreground(true)
    #expect(await until { first.hosts.count { $0.value.mode == .running } == 2 })
    let ids = first.hosts.filter { $0.value.mode == .running }.map(\.id).sorted()
    #expect(phone.files == ids.map { "\($0).json" })
    for name in phone.files {
        let words = try String(contentsOf: phone.folder.appendingPathComponent(name), encoding: .utf8)
        #expect(words.contains("needsHumanOptions") == false && words.contains("lastError") == false, "no agent's text")
    }
    first.foreground(false)
    phone.hosts.stopAll()

    let next = phone.fleet()
    defer { phone.end(next) }
    #expect(next.hosts.filter { $0.value.kept != nil }.map(\.id).sorted() == ids)
    next.foreground(true)
    #expect(await until { next.hosts.count { $0.value.mode == .away } >= 2 })
    let list = next.list()
    #expect(list.rows(.running).isEmpty == false && list.rows(.running).allSatisfy(\.dimmed) && list.waiting == 0)

    let gone = try #require(phone.registry.choices.compactMap { if case .remote(let record) = $0, record.name == "Mac Studio" { record } else { nil } }.first)
    phone.registry.remove(gone)
    #expect(await until { phone.connections.connections.contains { $0.id == gone.id.uuidString } == false })
    next.sync()
    #expect(phone.files == ids.filter { $0 != gone.id.uuidString }.map { "\($0).json" })
}

@MainActor @Test func hostsWithNoFleetHaveNone() async throws {
    let phone = try Phone(.none), fleet = phone.fleet()
    defer { phone.end(fleet) }
    phone.connections.foreground(true)
    fleet.foreground(true)
    #expect(await until { fleet.hosts.first?.value.setUp == false && fleet.hosts.first?.state == .stopped })
    #expect(fleet.list().groups.isEmpty)
}
