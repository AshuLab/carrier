import CarrierCore
import Foundation
import Testing

@Suite final class SessionCacheTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("session-cache-\(UUID().uuidString)", isDirectory: true)

    deinit { try? FileManager.default.removeItem(at: root) }

    private func events(_ ids: ClosedRange<Int>) -> [ChatEvent] {
        ids.map { ChatEvent(id: $0, at: $0 * 1000, kind: "assistant", text: "event \($0)") }
    }

    private func open(_ db: String = "db1") throws -> SessionCache { try SessionCache(root: root, dbId: db) }

    private func file(_ session: String, db: String = "db1") -> URL {
        root.appendingPathComponent("v\(SessionCache.format)-\(db)").appendingPathComponent(session + ".jsonl")
    }

    @Test func appendsAndAnswersTheTailAndWhatIsBefore() async throws {
        let cache = try open()
        try await cache.append(events(1...5), to: "s")
        try await cache.append(events(6...8), to: "s")
        #expect(try await cache.ids(of: "s") == 1...8)
        #expect(try await cache.tail(of: "s", count: 3).map(\.id) == [6, 7, 8])
        #expect(try await cache.tail(of: "s", count: 50).map(\.id) == Array(1...8))
        #expect(try await cache.before(6, in: "s", count: 3).map(\.id) == [3, 4, 5])
        #expect(try await cache.before(2, in: "s", count: 3).map(\.id) == [1])
        #expect(try await cache.tail(of: "other", count: 3).isEmpty)
        #expect(try await cache.ids(of: "other") == nil)
        try? FileManager.default.removeItem(at: root)
    }

    @Test func idsMaySkipButNeverGoBack() async throws {
        let cache = try open()
        try await cache.append([ChatEvent(id: 3, at: 0, kind: "user"), ChatEvent(id: 9, at: 0, kind: "user")], to: "s")
        try await cache.append([ChatEvent(id: 20, at: 0, kind: "user")], to: "s")
        #expect(try await cache.ids(of: "s") == 3...20)
        try? FileManager.default.removeItem(at: root)
    }

    @Test func prependsOlderEventsAndRefusesGapsAndOverlaps() async throws {
        let cache = try open()
        try await cache.append(events(10...12), to: "s")
        try await cache.prepend(events(7...9), to: "s")
        #expect(try await cache.tail(of: "s", count: 50).map(\.id) == Array(7...12))
        await #expect(throws: SessionCacheError.notContiguous) { try await cache.prepend(events(9...10), to: "s") }
        await #expect(throws: SessionCacheError.notContiguous) { try await cache.append([events(14...14)[0], events(13...13)[0]], to: "s") }
        #expect(try await cache.ids(of: "s") == 7...12)
        #expect(try FileManager.default.contentsOfDirectory(atPath: file("s").deletingLastPathComponent().path) == ["s.jsonl"])
        try? FileManager.default.removeItem(at: root)
    }

    @Test func appendSkipsTheEventsTheFileHoldsAndKeepsTheRest() async throws {
        let cache = try open()
        try await cache.append(events(10...12), to: "s")
        // a conversation and a follower read the same events: what is behind the end is not added twice
        try await cache.append(events(5...6), to: "s")
        try await cache.append(events(11...12), to: "s")
        #expect(try await cache.ids(of: "s") == 10...12)
        try await cache.append(events(12...14), to: "s")
        #expect(try await cache.tail(of: "s", count: 50).map(\.id) == Array(10...14))
        try? FileManager.default.removeItem(at: root)
    }

    @Test func theLastIdIsReadFromTheEndEvenWhenTheLastLineIsLongerThanTheFirstWindow() async throws {
        let cache = try open()
        #expect(try await cache.lastId(of: "s") == nil)
        try await cache.append([ChatEvent(id: 1, at: 0, kind: "user", text: "short")], to: "s")
        #expect(try await cache.lastId(of: "s") == 1)
        // a line of 300 KiB: wider than the first window the end is read in
        try await cache.append([ChatEvent(id: 7, at: 0, kind: "assistant", text: String(repeating: "x", count: 300 * 1024))], to: "s")
        #expect(try await cache.lastId(of: "s") == 7)
        try await cache.append(events(8...9), to: "s")
        #expect(try await cache.lastId(of: "s") == 9)
        #expect(try await cache.tail(of: "s", count: 50).map(\.id) == [1, 7, 8, 9])
        try? FileManager.default.removeItem(at: root)
    }

    @Test func dropsAnUnfinishedLastLineAndStaysUsable() async throws {
        let cache = try open()
        try await cache.append(events(1...3), to: "s")
        let handle = try FileHandle(forWritingTo: file("s"))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(#"{"id":4,"at":4000,"ki"#.utf8))
        try handle.close()
        #expect(try await cache.tail(of: "s", count: 50).map(\.id) == [1, 2, 3])
        #expect(try await cache.ids(of: "s") == 1...3)
        try await cache.append(events(4...5), to: "s")
        #expect(try await cache.tail(of: "s", count: 50).map(\.id) == Array(1...5))
        try? FileManager.default.removeItem(at: root)
    }

    @Test func keepsTheFolderAndFilesPrivateAndOutOfBackups() async throws {
        let cache = try open()
        try await cache.append(events(5...6), to: "s")
        let url = file("s")
        func check() throws {
            #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o600)
            #expect(try FileManager.default.attributesOfItem(atPath: url.deletingLastPathComponent().path)[.posixPermissions] as? Int == 0o700)
            #expect(try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        }
        try check()
        try await cache.append(events(7...7), to: "s")
        try check()
        try await cache.prepend(events(1...4), to: "s")
        try check()
        try? FileManager.default.removeItem(at: root)
    }

    @Test func removesASessionAndADatabase() async throws {
        let cache = try open()
        let other = try open("db2")
        try await cache.append(events(1...2), to: "a")
        try await cache.append(events(1...2), to: "b")
        try await other.append(events(1...2), to: "a")
        try await cache.remove("a")
        #expect(try await cache.ids(of: "a") == nil)
        #expect(try await cache.ids(of: "b") == 1...2)
        try await cache.removeDatabase("db2")
        #expect(try await other.ids(of: "a") == nil)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("v\(SessionCache.format + 1)-db1"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("v0-db1"), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: root)
    }

    @Test func refusesNamesThatWouldLeaveTheFolder() async throws {
        let cache = try open()
        await #expect(throws: SessionCacheError.badName("../x")) { try await cache.append(events(1...1), to: "../x") }
        await #expect(throws: SessionCacheError.badName("")) { try await cache.remove("") }
        #expect(throws: SessionCacheError.badName("a/b")) { try SessionCache(root: root, dbId: "a/b") }
    }

    /// The key paths of every field of an event, as they are written; each format has its own list, so a change of keys fails until the format changes and its list is added.
    @Test func theKeysOfAnEventBelongToTheFormat() throws {
        let params: [String: TextParam] = ["n": 1]
        let reference = try JSONDecoder().decode(
            MessageReference.self, from: Data(#"{"kind":"agent","token":"t","sessionId":"s","agent":"a","model":"m","effort":"e"}"#.utf8))
        var event = ChatEvent(
            id: 1, at: 1, kind: "k", text: "t", callId: "c", tool: "t", arg: "a", output: ["o"], status: "s", approvalId: "a",
            choices: [ChatChoice(id: "i", label: "l", allow: true)], choiceId: "c", outcome: "o", model: "m", usage: ["u": 1], step: "s", detail: "d", action: "a", when: "w",
            questions: [ChatQuestion(question: "q", header: "h", options: [ChatQuestion.Option(label: "l", description: "d", preview: "p")], multiSelect: true)],
            answers: ["q": "a"], parentCallId: "p", taskId: "t", state: "s", agentType: "a", lastTool: "l", tools: 1, tokens: 1, ms: 1, background: true, taskType: "t",
            parentTaskId: "p", switched: ChatEvent.Switched(from: "f", to: "t", fromModel: "fm", toModel: "tm"), reason: "r", resetsAt: 1, resetText: "r", trigger: "t",
            before: 1, after: 1, error: "e", code: "c", params: params, summary: "s",
            references: [reference],
            from: ChatEvent.SentFrom(sessionId: "s", title: "t", serverId: "i"), session: "s", title: "t", run: true, answer: "a", waited: true, page: "p", serverId: "i", host: "h"
        )
        event.providerTurnId = "p"
        event.forkable = true
        event.steered = true
        // A field this event leaves empty would not show in its keys.
        for child in Mirror(reflecting: event).children {
            let value = Mirror(reflecting: child.value)
            #expect(!(value.displayStyle == .optional && value.children.isEmpty), "\(child.label ?? "?") is empty: set it above so its key is listed")
        }
        func paths(_ value: Any, _ prefix: String) -> [String] {
            switch value {
            case let dictionary as [String: Any]: return dictionary.flatMap { [prefix + $0.key] + paths($0.value, prefix + $0.key + ".") }
            case let array as [Any]: return array.flatMap { paths($0, prefix) }
            default: return []
            }
        }
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(event))
        let keys = Set(paths(json, "")).subtracting(["usage.u", "params.n", "answers.q"]).sorted()
        let byFormat: [Int: [String]] = [
            5: [
                "action", "after", "agentType", "answer", "answers", "arg", "approvalId", "at", "background", "before", "callId", "choiceId", "choices", "choices.allow", "choices.id",
                "choices.label", "code", "detail", "error", "forkable", "from", "from.serverId", "from.sessionId", "from.title", "host", "id", "kind", "lastTool", "model", "ms", "outcome", "output", "page",
                "params", "parentCallId", "parentTaskId", "providerTurnId", "questions", "questions.header", "questions.multiSelect", "questions.options",
                "questions.options.description", "questions.options.label", "questions.options.preview", "questions.question", "reason", "references", "references.agent",
                "references.effort", "references.kind", "references.model", "references.sessionId", "references.token", "resetText", "resetsAt", "run", "serverId", "session", "state", "status",
                "steered", "step", "summary", "switched", "switched.from", "switched.fromModel", "switched.to", "switched.toModel", "taskId", "taskType", "text", "tokens", "tool", "tools",
                "title", "trigger", "usage", "waited", "when",
            ].sorted()
        ]
        #expect(byFormat[SessionCache.format] == keys, "the keys of ChatEvent changed: raise SessionCache.format and add this list under the new number")
    }
}
