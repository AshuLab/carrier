import Foundation

extension FixtureServer {
    /// The snapshot's epics become the ones of `timeline-epics.json`, and each keeps its replies under `sessions:<issue>` and `epic:<issue>`.
    /// Each of their sessions has its events under `events:<execution id>`, from `timeline-transcripts.json` by the id or else by its stage.
    static func addTimeline(_ path: String, to data: inout [String: Data]) throws {
        guard let file = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: Any],
            let states = (file["epics"] as? [[String: Any]])?.map({ withUUIDs($0) as? [String: Any] ?? $0 }), let base = data["snapshot"],
            var snapshot = try JSONSerialization.jsonObject(with: base) as? [String: Any]
        else { throw FixtureError.unreadable(path) }
        func write(_ value: Any) throws -> Data { try JSONSerialization.data(withJSONObject: value, options: .sortedKeys) }
        snapshot["now"] = file["now"]
        for (list, key) in [("epics", "active"), ("queue", "queued"), ("done", "done"), ("finished", "finished")] { snapshot[list] = states.compactMap { $0[key] } }
        snapshot["sessions"] = states.flatMap { $0["live"] as? [Any] ?? [] }
        data["snapshot"] = try write(snapshot)
        try addTranscripts((path as NSString).deletingLastPathComponent, of: states, to: &data)
        for state in states {
            guard let row = ["active", "queued", "done", "finished"].compactMap({ state[$0] as? [String: Any] }).first, let issue = row["issue"] as? Int else { continue }
            // a state with no `sessions` is a request that fails
            data["sessions:\(issue)"] = try state["sessions"].map { try write(["sessions": $0]) } ?? Data()
            if let reply = state["reply"] { data["epic:\(issue)"] = try write(reply) }
        }
    }

    static func addOldEngine(_ fixtures: String, to data: inout [String: Data]) throws {
        let file = fixtures + "/snapshot-old-engine.json"
        guard var snapshot = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: file))) as? [String: Any],
            var reply = try JSONSerialization.jsonObject(with: data["epic"] ?? Data()) as? [String: Any]
        else { throw FixtureError.unreadable(file) }
        // the app opens `--fixture-epic` in acme/web, so the stuck epic of the golden file is served there too
        snapshot["epics"] = (snapshot["epics"] as? [[String: Any]])?.map { $0.merging(["repo": "acme/web"]) { $1 } }
        reply["answers"] = nil
        data["snapshot"] = try JSONSerialization.data(withJSONObject: snapshot, options: .sortedKeys)
        data["epic"] = try JSONSerialization.data(withJSONObject: reply, options: .sortedKeys)
    }

    /// The short execution ids of `timeline-epics.json` as the UUIDs the app asks for events with: the id's bytes in the last group.
    public static func timelineExecutionId(_ short: String) -> String {
        let hex = short.utf8.map { String(format: "%02x", $0) }.joined()
        return "00000000-0000-4000-8000-" + String(repeating: "0", count: max(0, 12 - hex.count)) + hex
    }

    private static func withUUIDs(_ value: Any, key: String = "") -> Any {
        if let object = value as? [String: Any] { return Dictionary(uniqueKeysWithValues: object.map { ($0.key, withUUIDs($0.value, key: $0.key)) }) }
        if let list = value as? [Any] { return list.map { withUUIDs($0, key: key) } }
        if let id = value as? String, key == "executionId" || key == "executionIds" { return timelineExecutionId(id) }
        return value
    }

    private static func addTranscripts(_ fixtures: String, of states: [[String: Any]], to data: inout [String: Data]) throws {
        func read(_ name: String) throws -> [String: Any]? { try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: fixtures + "/" + name))) as? [String: Any] }
        guard let transcripts = try read("timeline-transcripts.json"), let golden = try read("reply-events.json") else { return }
        let sessions = states.flatMap { $0["sessions"] as? [[String: Any]] ?? [] }
        for (index, session) in sessions.enumerated() {
            guard let id = session["executionId"] as? String, let stage = session["stage"] as? String else { continue }
            // `t1` is the golden reply, the one with subagents
            let own = transcripts.first { timelineExecutionId($0.key) == id }?.value
            let events = id == timelineExecutionId("t1") ? golden["events"] as? [[String: Any]] ?? [] : own as? [[String: Any]] ?? transcripts[stage] as? [[String: Any]] ?? []
            // the engine's event ids are unique across sessions
            let numbered = events.map { event in event.merging(["id": (index + 1) * 1000 + (event["id"] as? Int ?? 0)]) { $1 } }
            let reply: [String: Any] = ["events": numbered, "next": (index + 2) * 1000, "running": session["status"] as? String == "running", "structured": true]
            data["events:\(id)"] = try JSONSerialization.data(withJSONObject: reply, options: .sortedKeys)
        }
    }
}
