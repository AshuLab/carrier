import Foundation

extension FixtureServer {
    /// A snapshot for each step of the one epic of `fleet-activity.json`, in order; a step that is null has only a queue.
    public static func fleetActivitySnapshots(_ fixtures: String) throws -> [[String: Any]] {
        func read(_ name: String) throws -> [String: Any] {
            let path = fixtures + "/" + name
            guard let object = try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: Any] else { throw FixtureError.unreadable(path) }
            return object
        }
        let (golden, file) = (try read("snapshot.json"), try read("fleet-activity.json"))
        guard let epic = file["epic"] as? [String: Any], let steps = file["steps"] as? [Any], steps.isEmpty == false else { throw FixtureError.unreadable("\(fixtures)/fleet-activity.json") }
        return steps.map { step in
            var snapshot = golden.merging(["paused": false, "done": [Any](), "finished": [Any](), "sessions": [Any]()]) { $1 }
            snapshot["stopping"] = nil
            snapshot["problem"] = nil
            let step = step as? [String: Any]
            snapshot["epics"] = step.map { [epic.merging($0) { $1 }] } ?? []
            snapshot["queue"] = step == nil ? [epic] : []
            return snapshot
        }
    }

    /// The engine says `snapshot` from now on, its epics having entered their step now, and whoever is subscribed is told.
    public func show(snapshot: [String: Any]) {
        var snapshot = snapshot
        let now = Date().epochMilliseconds
        snapshot["now"] = now
        snapshot["epics"] = (snapshot["epics"] as? [[String: Any]] ?? []).map { $0.merging(["stageSince": now]) { $1 } }
        guard let body = try? JSONSerialization.data(withJSONObject: snapshot, options: .sortedKeys) else { return }
        locked { shownSnapshot = body }
        announceEngine()
    }
}
