import Foundation
import Testing

@testable import CarrierCore

// The follower of the sessions that work in the background (ADR 0094): a scripted host that pushes notices, a temporary cache folder and no view mounted.

/// A host whose sessions hold events a test adds, that pushes a notice per session when told to and takes at most 50 subscriptions, as a connection does.
private final class FollowHost: SessionsHost, @unchecked Sendable {
    private let lock = NSLock()
    private var held: [String: [ChatEvent]] = [:]
    private var notices: [String: AsyncStream<Int>.Continuation] = [:]
    private var reads: [(after: Int?, session: String)] = []

    var subscribed: Set<String> { lock.withLock { Set(notices.keys) } }
    var asked: [(after: Int?, session: String)] { lock.withLock { reads } }

    func add(_ session: String, _ ids: ClosedRange<Int>) {
        lock.withLock { held[session, default: []] += ids.map { ChatEvent(id: $0, at: $0, kind: "assistant", text: "m\($0)") } }
    }

    func notify(_ session: String) {
        let continuation = lock.withLock { notices[session] }
        continuation?.yield(lock.withLock { held[session]?.last?.id ?? 0 })
    }

    func liveEvents(of id: String) async -> AsyncStream<Int>? {
        let (stream, continuation) = AsyncStream.makeStream(of: Int.self, bufferingPolicy: .bufferingNewest(1))
        let taken = lock.withLock { notices[id] != nil || notices.count < maxSubscribedSessions ? { notices[id] = continuation; return true }() : false }
        guard taken else { return nil }
        continuation.onTermination = { [weak self] _ in self?.lock.withLock { self?.notices[id] = nil } }
        return stream
    }

    /// An empty page after a cursor answers that cursor, or the newest event the session has when that is below it, as the service does.
    private func reply(_ events: [ChatEvent], more: Bool = false, after: Int = 0, newest: Int = .max) -> ChatEvents {
        ChatEvents(events: events, cursor: events.last?.id ?? min(after, newest), facts: SessionFacts(live: true), more: more, dbId: "db1")
    }

    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents {
        lock.withLock { reads.append((after, id)) }
        let all = lock.withLock { held[id] ?? [] }
        return reply(Array(all.filter { $0.id > after }.prefix(limit)), after: after, newest: all.last?.id ?? 0)
    }

    func eventsBefore(_ id: String, before: Int?, limit: Int) async throws -> ChatEvents {
        lock.withLock { reads.append((nil, id)) }
        let all = lock.withLock { held[id] ?? [] }.filter { $0.id < (before ?? .max) }
        return reply(Array(all.suffix(limit)), more: all.count > limit)
    }

    func agents() async throws -> [ChatAgent] { [] }
    func open(plan: SessionPlan) async throws -> String { "" }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived: Bool) async throws -> [SessionRecord] { [] }
    func resume(_ id: String) async throws {}
    func send(_ id: String, _ text: String) async throws {}
    func interrupt(_ id: String) async throws {}
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func setOption(_ id: String, option: String, value: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
}

@Suite struct SessionCacheFollowerTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("session-follower-\(UUID().uuidString)", isDirectory: true)
    private let host = FollowHost()

    private func follower() -> SessionCacheFollower {
        let host = host
        return SessionCacheFollower(root: root, hosts: { _ in host }, pause: .milliseconds(1), log: { Issue.record("\($0)") })
    }

    private func row(_ id: String, _ state: SessionState) -> SessionRow {
        SessionRow(id: id, host: "h", title: id, workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 0), archived: false)
    }

    private func list(_ rows: [SessionRow]) -> HostSessions {
        HostSessions(host: "h", reach: .reading, read: true, authoritative: true, active: rows, answeredAt: Date())
    }

    private func ids(_ session: String) async throws -> ClosedRange<Int>? {
        guard let db = SessionCache.database(of: session, in: root) else { return nil }
        return try await SessionCache.shared(root: root, dbId: db).ids(of: session)
    }

    /// Waits for what a background task does; a few seconds is the failure.
    private func eventually(_ what: String = "", _ done: () async throws -> Bool) async throws {
        for _ in 0..<500 {
            if try await done() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("not reached in time: \(what)")
    }

    @Test func aWorkingSessionKeepsItsNewEventsInTheCacheWithNoViewOpen() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        host.add("a", 1...5)
        let follower = follower()
        await follower.adopt(list([row("a", .working)]))
        try await eventually("its tail is kept") { try await ids("a") == 1...5 }
        host.add("a", 6...8)
        host.notify("a")
        try await eventually("its new events are kept") { try await ids("a") == 1...8 }
        // from then on the notice brings only what came after the last event of the file
        #expect(host.asked.filter { $0.session == "a" }.compactMap(\.after).last == 5)
    }

    @Test func aFileWithALineThatDoesNotDecodeIsDroppedAndReadAgainFromTheHost() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try SessionCache.shared(root: root, dbId: "db1")
        try await store.append((1...3).map { ChatEvent(id: $0, at: $0, kind: "assistant", text: "m\($0)") }, to: "a")
        let handle = try FileHandle(forWritingTo: root.appendingPathComponent("v\(SessionCache.format)-db1/a.jsonl"))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("not json\n".utf8))
        try handle.close()
        host.add("a", 1...5)
        let host = host
        let follower = SessionCacheFollower(root: root, hosts: { _ in host }, pause: .milliseconds(1), log: { _ in })
        await follower.adopt(list([row("a", .working)]))
        try await eventually("followed") { host.subscribed == ["a"] }
        // the first read found the line and dropped the file; the notice that follows brings the tail
        host.notify("a")
        try await eventually("the file is rebuilt") { (try? await ids("a")) == 1...5 }
    }

    @Test func aFileAheadOfTheSameDatabaseRestoredFromABackupIsDroppedAndReadAgainFromTheHost() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        // the file holds 1 to 8 of the database "db1" and the host's "db1" holds 1 to 5: the host says its newest is below the file's last event
        try await SessionCache.shared(root: root, dbId: "db1").append((1...8).map { ChatEvent(id: $0, at: $0, kind: "assistant", text: "old\($0)") }, to: "a")
        host.add("a", 1...5)
        let follower = follower()
        await follower.adopt(list([row("a", .working)]))
        try await eventually("the file is the host's") { (try? await ids("a")) == 1...5 }
    }

    @Test func aSessionThatWaitsForAnApprovalIsFollowedAndAnIdleOneIsNot() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for session in ["w", "p", "i", "d"] { host.add(session, 1...2) }
        let follower = follower()
        await follower.adopt(list([row("w", .working), row("p", .waiting), row("i", .idle), row("d", .done)]))
        try await eventually("the two that are active are kept") { let kept = try await (ids("w"), ids("p")); return kept.0 == 1...2 && kept.1 == 1...2 }
        #expect(host.subscribed == ["w", "p"])
        let idle = try await (ids("i"), ids("d"))
        #expect(idle.0 == nil && idle.1 == nil)
        #expect(host.asked.allSatisfy { ["w", "p"].contains($0.session) })
    }

    @Test func aSessionThatStopsIsReadOnceMoreAndLetGo() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        host.add("a", 1...3)
        let follower = follower()
        await follower.adopt(list([row("a", .working)]))
        try await eventually("followed") { let kept = try await ids("a"); return kept == 1...3 && host.subscribed == ["a"] }
        // its last events come with no notice that was read: the end is what the read after it brings
        host.add("a", 4...9)
        await follower.adopt(list([row("a", .idle)]))
        try await eventually("its end is kept") { try await ids("a") == 1...9 }
        try await eventually("it is let go") { host.subscribed.isEmpty }
        // and an idle session brings nothing more
        host.add("a", 10...11)
        await follower.adopt(list([row("a", .idle)]))
        try await Task.sleep(for: .milliseconds(50))
        #expect(try await ids("a") == 1...9)
    }

    @Test func aHostWithMoreThanFiftyWorkingSessionsLeavesASlotForTheOpenOneAndNeverExceedsTheLimit() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let names = (1...60).map { "s\($0)" }
        for name in names { host.add(name, 1...2) }
        let follower = follower()
        await follower.adopt(list(names.map { row($0, .working) }))
        try await eventually("the slots are taken") { host.subscribed.count == 49 }
        // the one the person opens is not among those followed, and still finds its slot
        let open = try #require(names.first { host.subscribed.contains($0) == false })
        let stream = await host.liveEvents(of: open)
        #expect(stream != nil && host.subscribed.count == 50)
        // a list that puts others first does not make the followed let go and be read again
        let before = host.subscribed
        await follower.adopt(list(names.reversed().map { row($0, .working) }))
        try await Task.sleep(for: .milliseconds(50))
        #expect(host.subscribed == before.union([open]))
    }

    @MainActor @Test func aSessionOpenedAfterItWasFollowedDrawsCompleteFromTheCacheAndAsksOnlyForWhatCameAfter() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        host.add("a", 1...150)
        let follower = follower()
        await follower.adopt(list([row("a", .working)]))
        try await eventually("followed") { try await ids("a") == 51...150 }
        host.add("a", 151...160)
        host.notify("a")
        try await eventually("kept") { try await ids("a") == 51...160 }
        await follower.stop(host: "h")
        let seen = host.asked.count
        let host = host
        let model = ConversationModel(hosts: { _ in host }, key: SessionKey(host: "h", id: "a"), log: { _ in }, cacheRoot: root)
        await model.poll()
        #expect(model.events.map(\.id) == Array(101...160) && model.cursor == 160)
        // the host was asked for nothing but what is after the last event of the file, and that brought nothing
        let asked = host.asked.dropFirst(seen)
        #expect(asked.map { $0.after } == [160])
        #expect(try await ids("a") == 51...160)
    }
}
