import Foundation

extension FixtureHosts.Plan {
    /// A host's `usage` of `hosts.json` with its times as of now, so a reset is ahead and the last day is today: a window's `resetsIn` (milliseconds from now) and a day's `daysAgo`.
    static func relativeUsage(_ usage: [String: Any], nowMs: Int) -> [String: Any] {
        var usage = usage
        let day = DateFormatter()
        (day.locale, day.dateFormat) = (Locale(identifier: "en_US_POSIX"), "yyyy-MM-dd")
        if let quotas = usage["quotas"] as? [[String: Any]] {
            usage["quotas"] = quotas.map { quota in
                var quota = quota
                quota["windows"] = (quota["windows"] as? [[String: Any]])?.map { window in
                    var window = window
                    if let ms = window.removeValue(forKey: "resetsIn") as? Int { window["resetsAt"] = nowMs + ms }
                    return window
                } ?? []
                return quota
            }
        }
        if let daily = usage["daily"] as? [[String: Any]] {
            usage["daily"] = daily.map { entry in
                var entry = entry
                if let ago = entry.removeValue(forKey: "daysAgo") as? Int { entry["date"] = day.string(from: Date(timeIntervalSince1970: Double(nowMs) / 1000 - Double(ago) * 86_400)) }
                return entry
            }
        }
        return usage
    }

    /// `count` sessions of a host, in a dozen projects, with a mix of states, agents, branches, pins, unread ones and archived ones, each with an id and a time of its own.
    static func generate(_ count: Int, host: String) -> [[String: Any]] {
        let projects = ["api-core", "carrier", "scheduler", "web", "docs", "billing", "mobile", "infra", "search", "analytics", "auth-service", "design-system"]
        let verbs = ["Fix", "Refactor", "Index", "Migrate", "Document", "Profile", "Review", "Port", "Trim", "Cache"]
        let things = ["the login redirect", "the build pipeline", "large repos", "retry logic", "the settings page", "a flaky test", "the queue worker", "date handling", "the release notes", "error pages"]
        return (0..<count).map { index in
            let project = projects[index % projects.count]
            let state = ["idle", "idle", "idle", "idle", "idle", "idle", "idle", "working", "waiting_approval"][index % 9]
            var session: [String: Any] = [
                "id": String(format: "c4%06x-0000-4000-8000-%012x", index, host.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0xffffff }),
                "agent": index % 3 == 0 ? "codex" : "claude", "harness": index % 3 == 0 ? "codex" : "claude",
                "folder": "/Users/dev/\(project)", "workspace": ["kind": "folder"], "title": "\(verbs[index % verbs.count]) \(things[(index / 3) % things.count]) \(index)",
                "nativeId": "g-\(index)", "state": state, "createdAgo": 86_400_000 * 3, "lastActiveAgo": 120_000 + index * 420_000, "archived": index % 11 == 5, "live": index % 4 != 0,
            ]
            if index % 7 == 3 { session["pinned"] = true }
            if index % 10 == 4 { session["snoozedIn"] = 3_600_000 + index * 60_000 }
            if state == "idle" && index % 5 == 1 { session["seenAgo"] = 86_400_000 }
            if index % 6 == 2 { session["workspace"] = ["kind": "worktree", "base": "/Users/dev/\(project)", "branch": "feat/\(project)-\(index)", "from": "main"] }
            return session
        }
    }
}
