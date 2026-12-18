import CarrierCore
import Foundation
import Testing

@Suite final class SessionCacheKeeperTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("session-keeper-\(UUID().uuidString)", isDirectory: true)

    deinit { try? FileManager.default.removeItem(at: root) }

    private func events(_ ids: ClosedRange<Int>) -> [ChatEvent] { ids.map { ChatEvent(id: $0, at: $0 * 1000, kind: "assistant", text: "event \($0)") } }

    private func row(_ id: String, host: String = "h", archived: Bool = false) -> SessionRow {
        SessionRow(id: id, host: host, title: id, workspace: "w", agent: "a", state: .idle, updatedAt: Date(timeIntervalSince1970: 0), archived: archived)
    }

    /// A list the host answered in full, read after the files below were written.
    private func answered(_ active: [String], archived: [String] = [], host: String = "h", stale: Bool = false, authoritative: Bool = true) -> HostSessions {
        HostSessions(
            host: host, reach: .reading, read: true, stale: stale, authoritative: authoritative, active: active.map { row($0, host: host) },
            archived: archived.map { row($0, host: host, archived: true) }, answeredAt: Date().addingTimeInterval(60)
        )
    }

    /// Two sessions of `h` in database `db1`, and one of `g` in `db2`.
    private func filled() async throws -> (SessionCache, SessionCache) {
        let one = try SessionCache(root: root, dbId: "db1"), two = try SessionCache(root: root, dbId: "db2")
        for session in ["a", "b", "c"] { try await one.append(events(1...3), to: session) }
        try await two.append(events(1...3), to: "z")
        return (one, two)
    }

    @Test func theSweepDropsFoldersOfOtherFormatsAndTemporaryFilesAndKeepsTheRest() async throws {
        let (one, _) = try await filled()
        let files = FileManager.default
        for name in ["v0-db1", "v\(SessionCache.format + 1)-db1"] {
            try files.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true)
            files.createFile(atPath: root.appendingPathComponent(name).appendingPathComponent("a.jsonl").path, contents: Data("x\n".utf8))
        }
        let leftover = root.appendingPathComponent("v\(SessionCache.format)-db1/a.jsonl.tmp")
        files.createFile(atPath: leftover.path, contents: Data("x".utf8))
        await SessionCacheKeeper(root: root).sweep()
        #expect(try files.contentsOfDirectory(atPath: root.path).sorted() == ["v\(SessionCache.format)-db1", "v\(SessionCache.format)-db2"])
        #expect(files.fileExists(atPath: leftover.path) == false)
        #expect(try await one.ids(of: "a") == 1...3)
        try? files.removeItem(at: root)
    }

    @Test func aListTheHostAnsweredDeletesWhatItDoesNotHaveAndKeepsArchived() async throws {
        let (one, two) = try await filled()
        let keeper = SessionCacheKeeper(root: root)
        await keeper.reconcile(with: answered(["a"], archived: ["b"]))
        #expect(try await one.ids(of: "a") == 1...3)
        #expect(try await one.ids(of: "b") == 1...3)
        #expect(try await one.ids(of: "c") == nil)
        // the other host's database is not judged by this host's list
        #expect(try await two.ids(of: "z") == 1...3)
        try? FileManager.default.removeItem(at: root)
    }

    @Test func aHostThatDidNotAnswerDeletesNothing() async throws {
        let (one, _) = try await filled()
        let keeper = SessionCacheKeeper(root: root)
        // the first answer marks the folder as the host's
        await keeper.reconcile(with: answered(["a", "b", "c"]))
        await keeper.reconcile(with: answered([], stale: true))
        await keeper.reconcile(with: answered([], authoritative: false))
        await keeper.reconcile(with: HostSessions(host: "h"))
        #expect(try await one.ids(of: "c") == 1...3)
        try? FileManager.default.removeItem(at: root)
    }

    @Test func aFileWrittenAfterTheListWasReadIsNotJudgedByIt() async throws {
        let (one, _) = try await filled()
        let keeper = SessionCacheKeeper(root: root)
        var old = answered(["a"])
        old.answeredAt = Date().addingTimeInterval(-60)
        await keeper.reconcile(with: old)
        #expect(try await one.ids(of: "b") == 1...3)
        try? FileManager.default.removeItem(at: root)
    }

    @Test func aDeletedSessionLosesItsFileAtOnce() async throws {
        let (one, two) = try await filled()
        let keeper = SessionCacheKeeper(root: root)
        await keeper.reconcile(with: answered(["a", "b", "c"]))
        await keeper.reconcile(with: answered(["z"], host: "g"))
        await keeper.deleted(SessionKey(host: "h", id: "b"))
        #expect(try await one.ids(of: "b") == nil)
        #expect(try await one.ids(of: "a") == 1...3)
        // a session of another host is not touched, nor is a name that is not one
        await keeper.deleted(SessionKey(host: "h", id: "z"))
        await keeper.deleted(SessionKey(host: "h", id: "../db2/z"))
        #expect(try await two.ids(of: "z") == 1...3)
        try? FileManager.default.removeItem(at: root)
    }

    @Test func aRemovedHostTakesItsWholeFolder() async throws {
        let (_, two) = try await filled()
        let keeper = SessionCacheKeeper(root: root)
        await keeper.reconcile(with: answered(["a", "b", "c"]))
        await keeper.removed(host: "h")
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["v\(SessionCache.format)-db2"])
        #expect(try await two.ids(of: "z") == 1...3)
        try? FileManager.default.removeItem(at: root)
    }
}
