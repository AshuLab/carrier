import Foundation

// What a fixture host (FixtureHosts) answers for a project's page, from the `page` of the project in its entry of `hosts.json`: the disk figure (`measuredAgo` milliseconds before the host started; Check again measures it anew), the main clone's
// branch and size, the worktrees (`category`, `branch`, `bytes`, `verdict`, and a `session` title for one a session made) and how many `branches` each category holds without a worktree. A project with no `page` has never been measured and holds
// its main clone alone. In memory and small, as `FixtureNewSession`: the point is to look at the page with no server, not to be one.

final class FixtureProjectPages: @unchecked Sendable {
    private let projects: [[String: Any]]
    private let started = Int(Date().timeIntervalSince1970 * 1000)
    private let lock = NSLock()
    /// When each folder was last measured, by folder, once Check again asked.
    private var measured: [String: Int] = [:]

    init(book: [String: Any]) { projects = book["projects"] as? [[String: Any]] ?? [] }

    static let commands: Set<String> = ["listProjectWorktrees", "listProjectDisk", "listProjectRefs", "checkProjectRefs", "findFinishedRefs"]

    private func page(of folder: String) -> [String: Any]? { projects.first { $0["path"] as? String == folder }?["page"] as? [String: Any] }

    private func trees(_ folder: String) -> [[String: Any]] {
        let name = (folder as NSString).lastPathComponent
        let page = page(of: folder)
        return (page?["worktrees"] as? [[String: Any]] ?? []).map { tree in
            let branch = tree["branch"] as? String ?? ""
            let path = "/Users/dev/.carrier/worktrees/\(name)/" + branch.replacingOccurrences(of: "/", with: "-")
            let verdict = tree["verdict"] as? String ?? "pushed"
            var ref: [String: Any] = [
                "id": "w:" + path, "where": "worktree", "category": tree["category"] as? String ?? "other", "feature": NSNull(), "path": path, "branch": branch, "sha": String(repeating: "a", count: 40), "origin": NSNull(),
                "isDefault": false, "sessionBranch": tree["session"] != nil, "open": verdict == "inUse", "locked": false, "at": started - 3_600_000, "verdict": verdict, "dirty": verdict == "unsaved" ? 3 : 0,
                "hidden": false, "onlyHere": 0, "env": [String](), "unread": false, "pullRequest": NSNull(), "bytes": tree["bytes"] ?? 0,
            ]
            ref["session"] = (tree["session"] as? String).map { ["id": "s-" + branch, "title": $0] as [String: Any] } ?? NSNull()
            return ref
        }
    }

    private func main(_ folder: String) -> [String: Any] {
        let main = page(of: folder)?["main"] as? [String: Any]
        return [
            "id": "main", "where": "main", "category": "other", "feature": NSNull(), "path": folder, "branch": main?["branch"] ?? "main", "sha": String(repeating: "a", count: 40), "origin": NSNull(), "isDefault": true,
            "session": NSNull(), "sessionBranch": false, "open": false, "locked": false, "at": started - 3_600_000, "verdict": "pushed", "dirty": 0, "hidden": false, "onlyHere": 0, "env": [String](), "unread": false, "pullRequest": NSNull(),
        ]
    }

    /// What a listing says: with no verdict, dirty, env and the rest, which only a check adds.
    private func listed(_ ref: [String: Any]) -> [String: Any] {
        ref.filter { ["verdict", "dirty", "hidden", "onlyHere", "env", "unread", "pullRequest", "bytes"].contains($0.key) == false }
    }

    private func disk(_ folder: String, refresh: String?) -> [String: Any] {
        guard let page = page(of: folder) else { return ["folder": folder, "bytes": NSNull(), "measuredAt": NSNull(), "parts": [String: Any]()] }
        if refresh == "now" { lock.withLock { measured[folder] = Int(Date().timeIntervalSince1970 * 1000) } }
        let at = lock.withLock { measured[folder] } ?? started - (page["measuredAgo"] as? Int ?? 0)
        var parts: [String: Any] = [folder: (page["main"] as? [String: Any])?["bytes"] ?? 0]
        for tree in trees(folder) { parts[tree["path"] as? String ?? ""] = tree["bytes"] ?? 0 }
        let total = parts.values.reduce(0) { $0 + ($1 as? Int ?? 0) }
        return ["folder": folder, "bytes": total, "measuredAt": at, "parts": parts]
    }

    private func listRefs(_ folder: String, _ request: [String: Any]) -> [String: Any] {
        let trees = trees(folder)
        let branches = page(of: folder)?["branches"] as? [String: Int] ?? [:]
        var counts: [String: Any] = [:]
        var matches: [String: Any] = [:]
        for category in ["sessions", "epics", "other"] {
            let own = trees.filter { $0["category"] as? String == category }
            counts[category] = ["worktrees": own.compactMap { $0["path"] as? String }, "branches": branches[category] ?? 0] as [String: Any]
            matches[category] = own.count + (branches[category] ?? 0)
        }
        let scope = request["scope"] as? String
        let shown = trees.filter { scope == nil || $0["category"] as? String == scope }
        return [
            "defaultBranch": "main", "main": listed(main(folder)), "counts": counts, "matches": matches, "total": shown.count,
            "refs": shown.prefix(request["limit"] as? Int ?? 20).map(listed), "pickable": [String](),
        ]
    }

    /// The reply to a request of the project page, or nil for one that is not of them.
    func reply(_ command: String, id: Int, request: [String: Any]) -> String? {
        switch command {
        case "listProjectWorktrees":
            guard let folders = request["folders"] as? [String] else { return nil }
            return FixtureNewSession.line(id, ["projects": folders.map { ["folder": $0, "main": ["path": $0, "branch": "main", "state": "clean"], "worktrees": [Any]()] as [String: Any] }])
        case "listProjectDisk":
            guard let folders = request["folders"] as? [String] else { return nil }
            return FixtureNewSession.line(id, ["projects": folders.map { disk($0, refresh: request["refresh"] as? String) }, "measuring": [String]()] as [String: Any])
        case "listProjectRefs":
            guard let folder = request["folder"] as? String else { return nil }
            return FixtureNewSession.line(id, listRefs(folder, request))
        case "checkProjectRefs":
            guard let folder = request["folder"] as? String, let ids = request["ids"] as? [String] else { return nil }
            return FixtureNewSession.line(id, ["refs": ([main(folder)] + trees(folder)).filter { ids.contains($0["id"] as? String ?? "") }])
        default:
            guard let folder = request["folder"] as? String else { return nil }
            let scope = request["scope"] as? String
            return FixtureNewSession.line(id, ["refs": trees(folder).filter { $0["verdict"] as? String == "safe" && (scope == nil || $0["category"] as? String == scope) }])
        }
    }
}
