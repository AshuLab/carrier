import Foundation
import Testing

@testable import CarrierCore

// What the iPhone keeps and reads: its servers on the device with each token in the Keychain's store, connections with no This Mac, the foreground, and the fixture hosts it opens in the simulator (story 5 and the fixture mode).

private let phoneFixtures = testPaths().root.appendingPathComponent("ios/Carrier/Fixtures").path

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

/// The first server a registry lists, which is a remote one.
private func firstRemote(_ registry: ServerRegistry) throws -> ServerRecord {
    guard case .remote(let record)? = registry.choices.first else { throw ControlError.badLine }
    return record
}

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<6000 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

@Suite final class PhoneServersTests {
private let scratch = NSTemporaryDirectory() + "carrier-phone-\(UUID().uuidString)"

deinit { try? FileManager.default.removeItem(atPath: scratch) }

private func file() -> StateFile<ServersState> { StateFile(fileURL: URL(fileURLWithPath: scratch + "/Carrier/servers.json"), label: "servers") }

@Test func theServersAreKeptOnTheDeviceWithTheirDetailsAndTheTokenIsInTheStoreNeverInTheFile() throws {
    let tokens = MemoryTokenStore()
    let registry = ServerRegistry(file: file(), tokens: tokens, thisMac: false)
    let added = try registry.add(name: "Casa", address: "100.101.102.103", token: "s3cret-t0ken", icon: .home, color: .teal, serverId: "5e1f-aaaa")
    // another launch of the app reads them back
    let later = ServerRegistry(file: file(), tokens: tokens, thisMac: false)
    #expect(later.choices == [.remote(added)])
    let record = try firstRemote(later)
    #expect(record.name == "Casa" && record.icon == .home && record.color == .teal && record.serverId == "5e1f-aaaa" && record.url.absoluteString == "ws://100.101.102.103:47770")
    #expect(later.address(of: record, for: .sessions) == .webSocket(url: URL(string: "ws://100.101.102.103:47770/sessions")!, token: "s3cret-t0ken"))
    let written = try String(contentsOfFile: scratch + "/Carrier/servers.json", encoding: .utf8)
    #expect(written.contains("s3cret-t0ken") == false && written.contains("5e1f-aaaa"))
    later.remove(record)
    #expect(tokens.token(for: record.id) == nil && ServerRegistry(file: file(), tokens: tokens, thisMac: false).choices.isEmpty)
}

@Test func aServerKeptByTheMacBeforeColorAndIdReadsWithNone() throws {
    let id = UUID()
    let old = #"{"schemaVersion":1,"servers":[{"id":"\#(id.uuidString)","name":"Casa","url":"ws:\/\/100.101.102.103:47770","icon":"home"}]}"#
    try FileManager.default.createDirectory(atPath: scratch + "/Carrier", withIntermediateDirectories: true)
    try Data(old.utf8).write(to: URL(fileURLWithPath: scratch + "/Carrier/servers.json"))
    let record = try firstRemote(ServerRegistry(file: file(), tokens: MemoryTokenStore(), thisMac: false))
    #expect(record.id == id && record.color == nil && record.serverId == nil)
}

@Test func theColorAndTheIdOfAServerCanBeSetAndAreKept() throws {
    let registry = ServerRegistry(file: file(), tokens: MemoryTokenStore(), thisMac: false)
    let added = try registry.add(name: "Casa", address: "100.101.102.103", token: "")
    registry.setColor(.purple, for: added)
    registry.setServerId("5e1f-bbbb", for: added)
    let record = try firstRemote(ServerRegistry(file: file(), tokens: MemoryTokenStore(), thisMac: false))
    #expect(record.color == .purple && record.serverId == "5e1f-bbbb")
    registry.setColor(nil, for: added)
    #expect(try firstRemote(ServerRegistry(file: file(), tokens: MemoryTokenStore(), thisMac: false)).color == nil)
}

@Test func aRegistryWithNoThisMacListsOnlyTheServersAdded() throws {
    let registry = ServerRegistry(file: file(), tokens: MemoryTokenStore(), thisMac: false)
    #expect(registry.choices.isEmpty)
    let added = try registry.add(name: "Casa", address: "100.101.102.103", token: "")
    #expect(registry.choices == [.remote(added)])
}

@MainActor @Test func theConnectionsOfThePhoneAreTheServersAddedAndNoThisMac() async throws {
    let one = try RemoteHostServer(.serving(version: "0.30.0"), sessions: ["a", "b"])
    defer { one.stop() }
    let registry = ServerRegistry(file: file(), tokens: MemoryTokenStore(), thisMac: false)
    let readers = Readers()
    let hosts = HostConnections(registry: registry, links: { readers.link(for: $0) })
    #expect(hosts.connections.isEmpty)
    let record = try registry.add(name: "One", address: one.url, token: "")
    #expect(hosts.connections.map(\.id) == [record.id.uuidString] && hosts.shown.map(\.id) == [record.id.uuidString])
    hosts.start()
    defer { hosts.stop() }
    let connection = try #require(hosts.connection(for: record.id.uuidString))
    #expect(await until { connection.reach == .connected(version: "0.30.0") && connection.sessions?.active.map(\.id) == ["a", "b"] })
    // This Mac's own connection is never read: its socket is not looked at
    #expect(hosts.thisMac.isStarted == false)
}

@MainActor @Test func leavingTheForegroundLetsEveryHostGoAndComingBackReadsThemAgain() async throws {
    let one = try RemoteHostServer(.serving(version: "0.30.0"), sessions: ["a"])
    defer { one.stop() }
    let registry = ServerRegistry(file: file(), tokens: MemoryTokenStore(), thisMac: false)
    let readers = Readers()
    let hosts = HostConnections(registry: registry, links: { readers.link(for: $0) })
    let record = try registry.add(name: "One", address: one.url, token: "")
    let connection = try #require(hosts.connection(for: record.id.uuidString))
    hosts.foreground(true)
    #expect(await until { connection.reach == .connected(version: "0.30.0") })
    hosts.foreground(false)
    #expect(connection.isStarted == false)
    // what changed while the app was away is read when it is back, and the change notices keep the state fresh after
    one.set(sessions: ["a", "b"])
    hosts.foreground(true)
    #expect(connection.isStarted)
    #expect(await until { connection.sessions?.active.map(\.id) == ["a", "b"] })
    one.set(sessions: ["c"])
    #expect(await until { connection.sessions?.active.map(\.id) == ["c"] })
    hosts.foreground(false)
}

@MainActor @Test func theFixtureHostsOfThePhoneAreOneAnsweringOneNotAnsweringAndOneAskingForATokenThatOpensItOnceGiven() async throws {
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
    let fixtureHosts = try FixtureHosts(plan: FixtureHosts.Plan(fixtures: phoneFixtures), registry: registry, down: false, reading: false)
    defer { fixtureHosts.stop() }
    let readers = Readers()
    let hosts = HostConnections(registry: registry, links: { readers.link(for: $0) })
    #expect(hosts.connections.map(\.name) == ["Mac Studio", "Work Mac", "build-box", "Home server"])
    hosts.start()
    defer { hosts.stop() }
    func reach(_ name: String) -> HostReach? { hosts.connections.first { $0.name == name }?.reach }
    #expect(await until { reach("Mac Studio")?.answers == true && reach("Work Mac")?.answers == true && reach("build-box") == .unreachable && reach("Home server") == .refused })
    let studio = try #require(hosts.connections.first { $0.name == "Mac Studio" })
    #expect(await until { studio.serverId == "5e1f0000-0000-4000-8000-0000000000a1" && studio.sessions?.active.count == 22 })
    // the token the fixture asks for opens it
    guard case .remote(let home)? = registry.choices.last else { throw ControlError.badLine }
    try registry.update(home, name: home.name, address: home.url.absoluteString, token: FixtureHosts.token, icon: home.icon)
    #expect(await until { reach("Home server")?.answers == true && hosts.connections.last?.sessions?.active.count == 1 })
}

// The simulator's test host has no Keychain entitlement (errSecMissingEntitlement), so this one runs on the Mac only; the iPhone app, which has one, is looked at in the simulator.
#if os(macOS)
@Test func theKeychainStoreKeepsReplacesAndForgetsATokenUnderItsOwnService() throws {
    let store = KeychainTokenStore(service: "dev.ashulab.carrier.tests.\(UUID().uuidString)")
    let id = UUID()
    defer { store.remove(id) }
    #expect(store.token(for: id) == nil)
    try store.set("one", for: id)
    #expect(store.token(for: id) == "one")
    try store.set("two", for: id)
    #expect(store.token(for: id) == "two")
    store.remove(id)
    #expect(store.token(for: id) == nil)
}
#endif
}
