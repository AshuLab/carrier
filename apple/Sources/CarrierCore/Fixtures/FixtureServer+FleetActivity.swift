import Foundation

extension FixtureServer {
    /// A snapshot for each step of the one epic of `fleet-activity.json`, in order; a step that is null has only a queue, and one with `done` has the epic ready for test.
    /// `several`: for each of its moments with several epics instead.
    public static func fleetActivitySnapshots(_ fixtures: String, several: Bool = false) throws -> [[String: Any]] {
        func read(_ name: String) throws -> [String: Any] {
            let path = fixtures + "/" + name
            guard let object = try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: Any] else { throw FixtureError.unreadable(path) }
            return object
        }
        let (golden, file) = (try read("snapshot.json"), try read("fleet-activity.json"))
        guard let epic = file["epic"] as? [String: Any], let steps = file["steps"] as? [Any], steps.isEmpty == false else { throw FixtureError.unreadable("\(fixtures)/fleet-activity.json") }
        var base = golden.merging(["paused": false, "done": [Any](), "finished": [Any](), "sessions": [Any](), "queue": [Any]()]) { $1 }
        base["stopping"] = nil
        base["problem"] = nil
        if several {
            guard let moments = file["several"] as? [[[String: Any]]] else { throw FixtureError.unreadable("\(fixtures)/fleet-activity.json") }
            return moments.map { epics in base.merging(["epics": epics.map { epic.merging($0) { $1 } }]) { $1 } }
        }
        return steps.map { step in
            var snapshot = base
            let step = step as? [String: Any]
            let isDone = step?["done"] as? Bool == true
            snapshot["epics"] = isDone ? [] : step.map { [epic.merging($0) { $1 }] } ?? []
            if isDone { snapshot["done"] = [epic.merging(step!) { $1 }] }
            snapshot["queue"] = step == nil ? [epic] : []
            return snapshot
        }
    }

    /// `snapshot` as if its epics had entered their step, stopped or ended at `now` (ms); the time a quota comes back counts from there in the file.
    public static func moved(_ snapshot: [String: Any], to now: Int) -> [String: Any] {
        var snapshot = snapshot
        snapshot["now"] = now
        snapshot["epics"] = (snapshot["epics"] as? [[String: Any]] ?? []).map { epic in
            var epic = epic.merging(["stageSince": now]) { $1 }
            if epic["status"] as? String == "needs_human" { epic["finishedAt"] = now }
            if let wait = epic["resumeAt"] as? Int { epic["resumeAt"] = now + wait }
            return epic
        }
        snapshot["done"] = (snapshot["done"] as? [[String: Any]] ?? []).map { $0.merging(["finishedAt": now]) { $1 } }
        return snapshot
    }

    /// The engine says `snapshot` from now on, moved to this moment, and whoever is subscribed is told.
    public func show(snapshot: [String: Any]) {
        guard let body = try? JSONSerialization.data(withJSONObject: Self.moved(snapshot, to: Date().epochMilliseconds), options: .sortedKeys) else { return }
        locked { shownSnapshot = body }
        announceEngine()
    }
}
