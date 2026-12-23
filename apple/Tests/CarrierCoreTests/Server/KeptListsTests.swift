import Foundation
import Testing
@testable import CarrierCore

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<6000 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

/// One link per address, as the app keeps them.
private final class Links: @unchecked Sendable {
    private let lock = NSLock()
    private var links: [ServiceAddress: SessionsLink] = [:]

    func link(for address: ServiceAddress) -> SessionsLink {
        lock.withLock {
            if let known = links[address] { return known }
            let made = SessionsLink(address: address, pace: { 0.02 }, looking: { true }, safety: { _ in 0.02 }, log: { _ in })
            links[address] = made
            return made
        }
    }
}

/// One launch of the app: its own connections and links over a registry and a cache folder that outlive it.
@MainActor private func launch(_ registry: ServerRegistry) -> HostConnections {
    let links = Links()
    return HostConnections(registry: registry, links: { links.link(for: $0) })
}

@MainActor @Suite final class KeptListsTests {
    private let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("kept-lists-\(UUID().uuidString)", isDirectory: true)
    private var root: URL { scratch.appendingPathComponent("cache", isDirectory: true) }

    nonisolated deinit { try? FileManager.default.removeItem(at: scratch) }

    private func registry() -> ServerRegistry {
        ServerRegistry(file: StateFile(fileURL: scratch.appendingPathComponent("servers.json"), label: "servers"), tokens: MemoryTokenStore(), places: { CarrierPlaces(folder: "/tmp/cc-kept-lists") })
    }

    private func lists(_ host: String) -> URL { root.appendingPathComponent("lists/\(host)", isDirectory: true) }

    @Test func aHostThatDoesNotAnswerAtLaunchShowsWhatItSaidLastAsOldRows() async throws {
        let remote = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["a", "b"])
        defer { remote.stop() }
        remote.setOffers(agents: #"[{"name":"claude","harness":"claude","found":true}]"#, accounts: "[]")
        let registry = registry()
        let id = try registry.add(name: "Casa", address: remote.url, token: "").id.uuidString

        let first = launch(registry)
        first.keepLists(in: root)
        first.start()
        let file = lists(id).appendingPathComponent("active.json")
        #expect(await until { FileManager.default.fileExists(atPath: file.path) && FileManager.default.fileExists(atPath: self.lists(id).appendingPathComponent("offers.json").path) })
        first.stop()
        #expect((try FileManager.default.attributesOfItem(atPath: file.path))[.posixPermissions] as? Int == 0o600)
        #expect((try FileManager.default.attributesOfItem(atPath: lists(id).path))[.posixPermissions] as? Int == 0o700)
        #expect(try lists(id).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        remote.stop()

        let second = launch(registry)
        let all = AllSessions(connections: second)
        second.keepLists(in: root)
        // before anything is asked: the rows are there, old, and nothing is said against the host
        #expect(await until { all.host(id)?.read == true })
        let cold = try #require(all.host(id))
        #expect(cold.active.map(\.id) == ["a", "b"] && cold.active.allSatisfy(\.stale))
        #expect(cold.kept && cold.stale && cold.canPrune == false && cold.reach == .reading)
        #expect(all.labels.first { $0.id == id }?.status == .reading)
        #expect(second.offers(of: id)?.agents.map(\.name) == ["claude"])

        second.start()
        #expect(await until { all.labels.first { $0.id == id }?.status == .notAnswering })
        #expect(all.host(id)?.active.map(\.id) == ["a", "b"])
        #expect(all.host(id)?.kept == true && all.host(id)?.answeredAt != nil)
        second.stop()
    }

    @Test func theHostsAnswerTakesThePlaceOfWhatWasKept() async throws {
        let remote = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["new"])
        defer { remote.stop() }
        let registry = registry()
        let id = try registry.add(name: "Casa", address: remote.url, token: "").id.uuidString
        HostListsCache(root: root, host: id)?.save(Data(#"{"id":1,"ok":true,"data":{"sessions":[]}}"#.utf8), as: .active)

        let hosts = launch(registry)
        let all = AllSessions(connections: hosts)
        hosts.keepLists(in: root)
        hosts.start()
        #expect(await until { all.host(id)?.kept == false && all.host(id)?.active.map(\.id) == ["new"] })
        #expect(all.host(id)?.active.first?.stale == false)
        hosts.stop()
    }

    @Test func aRemovedServerTakesItsListsAndAStartDropsThoseOfServersThatAreNotThere() async throws {
        let remote = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["a"])
        defer { remote.stop() }
        let registry = registry()
        let record = try registry.add(name: "Casa", address: remote.url, token: "")
        let id = record.id.uuidString
        HostListsCache(root: root, host: "gone")?.save(Data("{}".utf8), as: .active)

        let hosts = launch(registry)
        let keeper = SessionCacheKeeper(root: root)
        let all = AllSessions(connections: hosts)
        defer { withExtendedLifetime(all) {} }
        keeper.keep(with: hosts, all: all)
        hosts.start()
        #expect(await until { FileManager.default.fileExists(atPath: self.lists(id).path) && FileManager.default.fileExists(atPath: self.lists("gone").path) == false })
        registry.remove(record)
        #expect(await until { FileManager.default.fileExists(atPath: self.lists(id).path) == false })
        hosts.stop()
    }

    @Test func theFirstSweepOfAnAppThatNeverClaimedAFolderDropsThemOnce() async throws {
        let keeper = SessionCacheKeeper(root: root)
        let event = ChatEvent(id: 1, at: 1000, kind: "assistant", text: "one")
        try await SessionCache(root: root, dbId: "before").append([event], to: "a")
        await keeper.sweep(keeping: ["h"])
        #expect(SessionCache.database(of: "a", in: root) == nil)
        try await SessionCache(root: root, dbId: "after").append([event], to: "b")
        await keeper.sweep(keeping: ["h"])
        #expect(SessionCache.database(of: "b", in: root) == "after")
    }

    @Test func overTheLimitTheTranscriptsUsedLongestAgoGoAndTheNewestStays() async throws {
        let store = try SessionCache(root: root, dbId: "db")
        let event = ChatEvent(id: 1, at: 1000, kind: "assistant", text: String(repeating: "x", count: 1000))
        for (age, session) in ["newest", "older", "oldest"].enumerated() {
            try await store.append([event], to: session)
            let used = Date(timeIntervalSinceNow: Double(-age * 60))
            try FileManager.default.setAttributes([.modificationDate: used], ofItemAtPath: root.appendingPathComponent("v\(SessionCache.format)-db/\(session).jsonl").path)
        }
        // opening the oldest one puts it first again
        try await store.touch("oldest")
        let one = await SessionCacheKeeper(root: root).size() / 3
        await SessionCacheKeeper(root: root, limit: { one * 2 }).sweep()
        #expect(SessionCache.database(of: "older", in: root) == nil)
        #expect(SessionCache.database(of: "oldest", in: root) == "db" && SessionCache.database(of: "newest", in: root) == "db")
        await SessionCacheKeeper(root: root, limit: { 1 }).sweep()
        #expect(SessionCache.database(of: "oldest", in: root) == "db" && SessionCache.database(of: "newest", in: root) == nil)
    }

    @Test func clearingDropsEverythingAndTheNextAnswerIsKeptAgain() async throws {
        let remote = try RemoteHostServer(.serving(version: "0.27.0"), sessions: ["a"])
        defer { remote.stop() }
        let registry = registry()
        let id = try registry.add(name: "Casa", address: remote.url, token: "").id.uuidString
        try await SessionCache(root: root, dbId: "db").append([ChatEvent(id: 1, at: 1000, kind: "assistant", text: "one")], to: "a")

        let hosts = launch(registry)
        hosts.keepLists(in: root)
        hosts.start()
        let file = lists(id).appendingPathComponent("active.json")
        #expect(await until { FileManager.default.fileExists(atPath: file.path) })
        let keeper = SessionCacheKeeper(root: root)
        await keeper.clear()
        #expect(SessionCache.database(of: "a", in: root) == nil)
        // the list did not change, and it is written again all the same
        hosts.refreshSessions()
        #expect(await until { FileManager.default.fileExists(atPath: file.path) })
        hosts.stop()
    }

    @Test func thisMacsListsAreOneForEachCarrierFolder() {
        func name(_ folder: String) -> String {
            HostConnections(registry: ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), places: { CarrierPlaces(folder: folder) })).thisMac.listsName
        }
        #expect(name("/tmp/cc-one") == name("/tmp/cc-one") && name("/tmp/cc-one") != name("/tmp/cc-two"))
        #expect((try? SessionCache.check(name("/tmp/cc-one"))) != nil)
    }

    @Test func rowsKeptOnDiskDoNotSayASessionIsGone() {
        let list = SessionsList(actions: SessionActions(hosts: { _ in nil }))
        list.setHosts([HostLabel(id: "h", name: "H")])
        list.adopt(HostSessions(host: "h", read: true, kept: true))
        #expect(list.isGone(SessionKey(host: "h", id: "new")) == false)
        list.adopt(HostSessions(host: "h", read: true))
        #expect(list.isGone(SessionKey(host: "h", id: "new")))
    }
}
