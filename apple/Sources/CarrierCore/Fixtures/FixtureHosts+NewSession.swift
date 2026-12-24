import Foundation

// What a fixture host (FixtureHosts) answers for a new session, from its entry of `hosts.json`: `projects` (each a project entry with its `path`, `name` and `repo`, and `isGit`; one with `refuseOpen` refuses
// the session with those words), `folders` (the folders `listDirectory` lists, by path), and `workspaces` (what the host says a folder is, by path; one that is not there is a folder that is not a git repository). The agents are the entry's `offers`. In memory and small:
// the point is to walk the phone's flow with no server, not to be one.

enum FixtureNewSession {
    static var commands: [[String: Any]] {
        [
            ["id": "solve:ship", "name": "solve:ship", "description": "Take a ticket and carry it to done", "argumentHint": "<ticket>", "kind": "skill"],
            ["id": "compact", "name": "compact", "description": "Summarize the conversation to free up context", "kind": "command"],
        ]
    }

    private static let names = ["brave-marine-aiur", "keen-ghost-char", "swift-zealot-tarsonis"]

    static func line(_ id: Int, _ data: Any) -> String {
        let body = (try? JSONSerialization.data(withJSONObject: ["id": id, "ok": true, "data": data] as [String: Any], options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) }
        return body ?? #"{"id":\#(id),"ok":false,"error":"internal error","code":"request.internal","params":{}}"#
    }

    static func refused(_ id: Int, _ code: String, _ words: String) -> String {
        let body = (try? JSONSerialization.data(withJSONObject: ["id": id, "ok": false, "error": words, "code": code, "params": [String: String]()] as [String: Any], options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) }
        return body ?? #"{"id":\#(id),"ok":false,"error":"internal error","code":"request.internal","params":{}}"#
    }

    /// The offer of an agent: the models it lists (each with the reasoning levels it takes), the reasoning, what it may do without asking (from the careful to the free) and its switches.
    /// With a `model` (an open session lists what the model it runs takes) the reasoning is that model's own, a model with none lists no reasoning, and Opus alone has the switches; without one (a draft's first read) the agent lists the whole of it.
    static func offer(_ agent: String, model: String? = nil) -> [String: Any] {
        func values(_ pairs: [(String, String)]) -> [[String: Any]] { pairs.map { ["id": $0.0, "label": $0.1] } }
        func reasoning(_ models: [[String: Any]], all: [String], current: String) -> [[String: Any]] {
            guard let model else { return [["id": "effort", "label": "Effort", "values": values(all.map { ($0, $0) }), "current": current]] }
            let picked = models.first { $0["id"] as? String == model }
            let levels = picked?["efforts"] as? [String] ?? all
            return levels.isEmpty ? [] : [["id": "effort", "label": "Effort", "values": values(levels.map { ($0, $0) }), "current": picked?["defaultEffort"] as? String ?? levels[0]]]
        }
        func switches(_ pairs: [(String, String)]) -> [[String: Any]] {
            pairs.map { ["id": $0.0, "label": $0.1, "values": values([("off", "Off"), ("on", "On")]), "current": "off"] }
        }
        if agent.hasPrefix("antigravity") {
            let models: [[String: Any]] = [
                ["id": "gemini-pro", "label": "Gemini 3 Pro", "detail": "Most capable", "efforts": [String]()],
                ["id": "gemini-flash", "label": "Gemini 3 Flash", "detail": "Fast", "efforts": [String]()],
            ]
            return ["options": [
                ["id": "model", "label": "Model", "values": models, "current": model ?? "gemini-pro"],
                ["id": "permissionMode", "label": "Permissions", "values": values([("default", "Ask"), ("acceptEdits", "Accept edits"), ("dontAsk", "Don't ask")]), "current": "default"],
            ] as [[String: Any]], "commands": FixtureNewSession.commands]
        }
        guard agent.hasPrefix("codex") else {
            let models: [[String: Any]] = [
                ["id": "opus", "label": "Opus 5.5", "detail": "Most capable", "efforts": ["low", "medium", "high", "max"], "defaultEffort": "high"],
                ["id": "sonnet", "label": "Sonnet 5.5", "detail": "Fast", "efforts": ["low", "medium", "high"], "defaultEffort": "medium"],
                ["id": "haiku", "label": "Haiku 5.5", "detail": "Cheap", "efforts": [String]()],
                ["id": "opus-4.1", "label": "Opus 4.1", "detail": "Previous", "efforts": ["low", "medium", "high"], "defaultEffort": "medium"],
            ]
            let access = values([("default", "Ask"), ("acceptEdits", "Accept edits"), ("plan", "Plan"), ("dontAsk", "Don't ask")])
            return ["options": [["id": "model", "label": "Model", "values": models, "current": model ?? "opus"]]
                + reasoning(models, all: ["low", "medium", "high", "max"], current: "high")
                + [["id": "permissionMode", "label": "Permissions", "values": access, "current": "default"]]
                + (model == nil || model == "opus" ? switches([("ultracode", "Ultracode"), ("fastMode", "Fast Mode")]) : []) as [[String: Any]], "commands": FixtureNewSession.commands]
        }
        let models: [[String: Any]] = [
            ["id": "gpt-5.5-codex", "label": "GPT-5.5 Codex", "detail": "Coding", "efforts": ["low", "medium", "high"], "defaultEffort": "medium"],
            ["id": "gpt-5.5", "label": "GPT-5.5", "detail": "General", "efforts": ["low", "medium", "high"], "defaultEffort": "medium"],
            ["id": "gpt-5.5-mini", "label": "GPT-5.5 mini", "detail": "Fast", "efforts": [String]()],
        ]
        return ["options": [["id": "model", "label": "Model", "values": models, "current": model ?? "gpt-5.5-codex"]]
            + reasoning(models, all: ["low", "medium", "high"], current: "medium")
            + [
                ["id": "approvalPolicy", "label": "Approvals", "values": values([("untrusted", "Untrusted"), ("on-request", "On request"), ("never", "Never")]), "current": "untrusted"],
                ["id": "sandbox", "label": "Sandbox", "values": values([("read-only", "Read only"), ("workspace-write", "Workspace write"), ("danger-full-access", "Full access")]), "current": "workspace-write"],
            ] as [[String: Any]], "commands": FixtureNewSession.commands]
    }

    /// The reply to a read of a new session's draft; `suggested` is how many names were asked for before.
    static func reply(_ command: String, id: Int, request: [String: Any], book: [String: Any], agents: [[String: Any]], suggested: Int) -> String {
        let workspaces = book["workspaces"] as? [String: [String: Any]] ?? [:]
        switch command {
        case "agents":
            return line(id, agents)
        case "agentOptions":
            return line(id, offer(request["agent"] as? String ?? ""))
        case "listProjects":
            let projects = (book["projects"] as? [[String: Any]] ?? []).map { project -> [String: Any] in
                var listed = project
                listed["refuseOpen"] = nil
                listed["page"] = nil
                listed["origin"] = project["origin"] ?? "cloned"
                listed["status"] = "ok"
                listed["isGit"] = project["isGit"] ?? true
                listed["repo"] = project["repo"] ?? NSNull()
                return listed
            }
            return line(id, ["rev": "fixture-\(projects.count)", "projects": projects])
        case "listDirectory":
            return listing(id, request["path"] as? String ?? "", book: book)
        case "workspace", "fetch":
            guard let folder = request["folder"] as? String else { return refused(id, "request.invalid", "invalid request") }
            // `fetchedAgo` is how long before now the host fetched, so "Fetched 3 minutes ago" stays true whenever the fixture runs
            var known = workspaces[folder]
            if let ago = known?["fetchedAgo"] as? Int { known?["fetchedAgo"] = nil; known?["fetchedAt"] = Int(Date().timeIntervalSince1970 * 1000) - ago }
            return line(id, known ?? ["folder": folder, "git": false, "bare": false, "linkedWorktree": false, "repo": NSNull(), "branch": NSNull(), "defaultBranch": NSNull(), "dirty": 0, "branches": [Any](), "fetchedAt": NSNull()])
        case "suggestName":
            return line(id, ["name": names[suggested % names.count]])
        default:
            let name = request["name"] as? String ?? ""
            return line(id, name.isEmpty ? ["valid": false, "free": false, "reason": "The name is empty"] : ["valid": true, "free": true])
        }
    }

    /// `listDirectory` over the entry's `folders` (each a list of `name` and `git`); one of those lists is an empty folder, and any other path is one that is not there.
    private static func listing(_ id: Int, _ asked: String, book: [String: Any]) -> String {
        let home = book["home"] as? String ?? "/Users/demo"
        let path = asked == "~" ? home : asked.hasPrefix("~/") ? home + asked.dropFirst() : asked
        guard let folders = book["folders"] as? [String: [[String: Any]]], let listed = folders[path] else { return refused(id, "folder.missing", "That folder does not exist") }
        let entries = listed.map { entry -> [String: Any] in
            let name = entry["name"] as? String ?? ""
            return ["name": name, "path": path + "/" + name, "git": entry["git"] as? Bool ?? false, "hidden": name.hasPrefix(".")]
        }
        return line(id, ["path": path, "parent": (path as NSString).deletingLastPathComponent, "truncated": false, "entries": entries])
    }

    /// The session a plan opens, started and working with its first message; refused as the host does for an agent it does not list or cannot run, and for a project that says it cannot be opened.
    static func session(for plan: [String: Any], book: [String: Any], agents: [[String: Any]], id requested: Int) -> (session: [String: Any]?, refusal: String) {
        let place = plan["workspace"] as? [String: Any]
        // a new project is a folder the server makes under its projects folder
        let made = (place?["kind"] as? String == "project" ? place?["name"] as? String : nil).map { "\(book["home"] as? String ?? "/Users/demo")/projects/local/\($0)" }
        guard let folder = made ?? place?["folder"] as? String, let agent = plan["agent"] as? String, let text = plan["text"] as? String else { return (nil, refused(requested, "request.invalid", "invalid request")) }
        guard let chosen = agents.first(where: { $0["name"] as? String == agent }) else { return (nil, refused(requested, "agent.unknown", "There is no chat agent named \"\(agent)\"")) }
        guard chosen["found"] as? Bool == true else { return (nil, refused(requested, "agent.notFound", "The agent \"\(agent)\" is not found on this machine")) }
        if let why = (book["projects"] as? [[String: Any]])?.first(where: { $0["path"] as? String == folder })?["refuseOpen"] as? String { return (nil, refused(requested, "folder.unreadable", why)) }
        let now = Int(Date().timeIntervalSince1970 * 1000)
        var session: [String: Any] = [
            "id": UUID().uuidString.lowercased(), "agent": agent, "harness": chosen["harness"] as? String ?? agent, "folder": folder, "workspace": ["kind": "folder"],
            "title": String(text.prefix(48)), "nativeId": "n-\(now)", "state": "working", "createdAt": now, "lastActiveAt": now, "archived": false, "live": true,
        ]
        // a worktree is cut from the plan's `branch`, and `worktree` carries its name
        if let worktree = plan["worktree"] as? [String: Any], let from = plan["branch"] as? String {
            let name = worktree["name"] as? String ?? names[0]
            let path = "/Users/dev/.carrier/worktrees/\((folder as NSString).lastPathComponent)/\(name)"
            session["folder"] = path
            session["workspace"] = ["kind": "worktree", "base": folder, "branch": "carrier/\(name)", "from": from, "path": path]
        }
        return (session, "")
    }
}
