import Foundation
import Testing
@testable import CarrierCore

// The attention of every host from a live remote host to the Dock badge, with nothing faked but the macOS side: a real loopback host answering `list`, its `HostConnection`, `AllSessions`, `SessionsPipeline` and the real
// `NotificationWatcher`, whose centre records the banners and whose badge records the count. What the app's `watchSessions` runs, minus the three real singletons it connects.

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<600 {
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

private final class Centre: NotificationCentre {
    var banners: [EpicNotification] = []
    func post(_ notifications: [EpicNotification]) { banners += notifications }
    func sendTest() {}
}

/// One live remote host named "Studio", and the app's chain from it to the banners and the badge. The chain holds the rig (it does not hold it `unowned`): its task is only cancelled when a test ends, and may still hear one more change after the rig would be gone, which is a crash and not a failure.
@MainActor private final class Rig {
    let host: RemoteHostServer
    let registry: ServerRegistry
    let record: ServerRecord
    let connections: HostConnections
    let all: AllSessions
    let centre = Centre()
    private(set) var badge = -1
    private var running: Task<Void, Never>?

    init(_ sessions: [String: String]) throws {
        host = try RemoteHostServer(.serving(version: "0.27.0"))
        host.set(sessions: sessions)
        let scratch = NSTemporaryDirectory() + "carrier-attention-\(UUID().uuidString)"
        registry = ServerRegistry(
            file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), places: { CarrierPlaces(folder: scratch) })
        let readers = Readers()
        connections = HostConnections(registry: registry, links: { readers.link(for: $0) })
        record = try registry.add(name: "Studio", address: host.url, token: "")
        all = AllSessions(connections: connections)
        let watcher = NotificationWatcher(centre: centre, setBadge: { [self] in badge = $0 }, bundle: english.bundle, locale: english.locale)
        let pipeline = SessionsPipeline(
            snapshot: { [self] in SessionsPipeline.Snapshot(rows: all.active, labels: all.labels) }, menu: { _, _ in }, keepAwake: { _ in },
            attention: { watcher.react(toSessions: $0, hosts: $1) })
        let changes = all.updates()
        running = Task { @MainActor in await pipeline.run(changes) }
        connections.start()
    }

    var id: String { record.id.uuidString }
    var studio: HostSessions? { all.host(id) }

    func stop() {
        running?.cancel()
        connections.stop()
        host.stop()
    }
}

@MainActor @Test func aRemoteSessionGoingFromWorkingToWaitingPostsOneBannerAndTheBadgeBecomesOne() async throws {
    let rig = try Rig(["s1": "working"])
    defer { rig.stop() }
    #expect(await until { rig.studio?.read == true })
    #expect(rig.centre.banners.isEmpty && rig.badge == 0, "what the host held when the app met it is the seed")
    rig.host.set(sessions: ["s1": "waiting_approval"])
    #expect(await until { rig.badge == 1 })
    #expect(rig.centre.banners.map(\.session) == [SessionKey(host: rig.id, id: "s1")])
    // the host goes on being read; what already waits says nothing again
    try await Task.sleep(for: .milliseconds(300))
    #expect(rig.centre.banners.count == 1 && rig.badge == 1)
}

@MainActor @Test func aHostThatGoesStaleAndComesBackWithFourWaitingPostsOneGroupedBanner() async throws {
    let rig = try Rig(["a": "working", "b": "working", "c": "working", "d": "working"])
    defer { rig.stop() }
    #expect(await until { rig.studio?.read == true })
    rig.host.failList(true)
    #expect(await until { rig.studio?.stale == true })
    try await Task.sleep(for: .milliseconds(100))
    #expect(rig.centre.banners.isEmpty && rig.badge == 0)
    rig.host.set(sessions: ["a": "waiting_approval", "b": "waiting_approval", "c": "waiting_approval", "d": "waiting_approval"])
    #expect(await until { rig.badge == 4 })
    #expect(rig.centre.banners.map(\.title) == ["4 sessions on Studio need attention"])
}

@MainActor @Test func aHostRemovedFromTheRegistryStopsCountingInTheBadgeAtOnce() async throws {
    let rig = try Rig(["a": "waiting_approval", "b": "waiting_approval"])
    defer { rig.stop() }
    #expect(await until { rig.badge == 2 })
    rig.registry.remove(rig.record)
    // no other host is read here (This Mac has no service): only the host's own removal can bring the count down
    #expect(await until { rig.badge == 0 })
}
