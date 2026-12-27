import Foundation

extension FixtureServer {
    /// The snapshot's epics become the ones of `timeline-epics.json`, and each keeps its replies under `sessions:<issue>` and `epic:<issue>`.
    static func addTimeline(_ path: String, to data: inout [String: Data]) throws {
        guard let file = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: Any],
            let states = file["epics"] as? [[String: Any]], let base = data["snapshot"],
            var snapshot = try JSONSerialization.jsonObject(with: base) as? [String: Any]
        else { throw FixtureError.unreadable(path) }
        func write(_ value: Any) throws -> Data { try JSONSerialization.data(withJSONObject: value, options: .sortedKeys) }
        snapshot["now"] = file["now"]
        for (list, key) in [("epics", "active"), ("queue", "queued"), ("done", "done"), ("finished", "finished")] { snapshot[list] = states.compactMap { $0[key] } }
        snapshot["sessions"] = states.flatMap { $0["live"] as? [Any] ?? [] }
        data["snapshot"] = try write(snapshot)
        for state in states {
            guard let row = ["active", "queued", "done", "finished"].compactMap({ state[$0] as? [String: Any] }).first, let issue = row["issue"] as? Int else { continue }
            // a state with no `sessions` is a request that fails
            data["sessions:\(issue)"] = try state["sessions"].map { try write(["sessions": $0]) } ?? Data()
            if let reply = state["reply"] { data["epic:\(issue)"] = try write(reply) }
        }
    }
}
