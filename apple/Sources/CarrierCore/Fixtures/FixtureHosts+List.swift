import Foundation

enum FixtureSessionsList {
    /// What `list` says: a session with a `parentSessionId` is a provider run and the list leaves it out, as the real host's does; its parent says it in `children`, which wait for the person while the run waits for its answer.
    static func listed(_ sessions: [[String: Any]], archived: Bool) -> [[String: Any]] {
        sessions.filter { ($0["archived"] as? Bool ?? false) == archived && $0["parentSessionId"] == nil }.map { parent in
            let runs = sessions.filter { $0["parentSessionId"] as? String == parent["id"] as? String }
            guard runs.isEmpty == false else { return parent }
            var listed = parent
            listed["children"] = runs.map { run in
                ["id": run["id"] ?? "", "agent": run["agent"] ?? "claude", "harness": run["harness"] ?? "claude", "state": run["state"] ?? "idle", "title": run["title"] ?? "", "needsPerson": run["state"] as? String == "waiting_approval"] as [String: Any]
            }
            return listed
        }
    }
}
