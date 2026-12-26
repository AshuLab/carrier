import CoreGraphics
import Foundation

extension FixtureServer {
    /// What a new session opens with, in a `newSession` object: each field with the values the host's schema takes (`src/sessions/config.ts`); a wrong one is nil. `access` is an object of text.
    private static func newSessionFields(_ object: [String: Any]) -> (valid: [String: Any], wrong: [String]) {
        var valid: [String: Any] = [:], wrong: [String] = []
        for (key, value) in object {
            switch key {
            case "agent", "model", "effort":
                if let text = value as? String, (1...200).contains(text.count) { valid[key] = text } else { wrong.append(key) }
            case "access":
                if let access = value as? [String: String], access.allSatisfy({ (1...200).contains($0.key.count) && (1...200).contains($0.value.count) }) { valid[key] = access } else { wrong.append(key) }
            case "workIn":
                if let text = value as? String, ["baseFolder", "newWorktree"].contains(text) { valid[key] = text } else { wrong.append(key) }
            default: wrong.append(key)
            }
        }
        return (valid, wrong.sorted())
    }

    /// `getSessionsSettings` as the host answers it: the scratch `sessions.json` as the host reads it, the defaults in; a wrong value of `newSession` is its built-in default and a file that is not a JSON object is refused.
    func getSessionsSettings(_ id: Int) -> Data {
        var file: [String: Any] = [:]
        if let data = try? Data(contentsOf: URL(fileURLWithPath: CarrierPlaces(folder: home).sessionsConfig)) {
            guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                return Self.refused(id, "config.problem", "sessions.json is not a JSON object", ["path": "(file)", "problem": "invalid"])
            }
            file = object
        }
        func age(_ key: String, _ fallback: Int) -> Any { (file[key] as? Int).flatMap { $0 > 0 ? $0 : nil } ?? (file[key] as? String == "never" ? "never" : fallback) }
        let given = (file["newSession"] as? [String: Any]).map(Self.newSessionFields) ?? (valid: [:], wrong: [])
        // an object with a field the schema does not know is all defaults
        let known = given.wrong.contains { ["agent", "model", "effort", "access", "workIn"].contains($0) == false } ? [:] : given.valid
        var newSession: [String: Any] = ["agent": "", "model": "", "effort": "", "access": [String: String](), "workIn": "baseFolder"]
        for (key, value) in known { newSession[key] = value }
        return Self.answer(id, ["settings": [
            "archiveAfterDays": age("archiveAfterDays", 15), "deleteAfterDays": age("deleteAfterDays", 30),
            "scratchArchiveAfterDays": age("scratchArchiveAfterDays", 3), "scratchDeleteAfterDays": age("scratchDeleteAfterDays", 7), "callDeleteAfterDays": age("callDeleteAfterDays", 30),
            "worktreeStart": ["remote", "local"].contains(file["worktreeStart"] as? String ?? "") ? file["worktreeStart"]! : "remote",
            "idleCloseMinutes": [10, 30, 60].contains(file["idleCloseMinutes"] as? Int ?? 0) ? file["idleCloseMinutes"]! : 10, "newSession": newSession, "instructions": file["instructions"] as? String ?? "",
        ]])
    }

    /// `editSessionsSettings` as the host answers it: the scratch `sessions.json` read again, each key set (null removes it), the four keys checked as the host's schema does, and written only when
    /// all hold; the reply is the keys as the file now has them. A file that is not a JSON object is refused and left as it was.
    func editSessionsSettings(_ id: Int, _ changes: [String: Any]) -> Data {
        let url = URL(fileURLWithPath: CarrierPlaces(folder: home).sessionsConfig)
        var file: [String: Any] = [:]
        if let data = try? Data(contentsOf: url) {
            guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                return Self.refused(id, "config.problem", "sessions.json is not a JSON object, so it was not changed", ["path": "(file)", "problem": "notAnObject"])
            }
            file = object
        }
        for (key, value) in changes { file[key] = value is NSNull ? nil : value }
        func refusal(_ path: String, _ problem: String, _ words: String) -> Data {
            Self.refused(id, "config.problem", "\(path): \(words)", ["path": .string(path), "problem": .string(problem)])
        }
        /// the days of an age: nil for "never" or a key that is not there, and whether the value is one the schema takes
        func age(_ key: String) -> (days: Int?, valid: Bool) {
            guard let value = file[key], value as? String != "never" else { return (nil, true) }
            guard let days = value as? Int, days > 0 else { return (nil, false) }
            return (days, true)
        }
        let (archive, delete) = (age("archiveAfterDays"), age("deleteAfterDays"))
        let (scratchArchive, scratchDelete) = (age("scratchArchiveAfterDays"), age("scratchDeleteAfterDays"))
        for (key, value) in [("archiveAfterDays", archive), ("deleteAfterDays", delete), ("scratchArchiveAfterDays", scratchArchive), ("scratchDeleteAfterDays", scratchDelete), ("callDeleteAfterDays", age("callDeleteAfterDays"))] where value.valid == false {
            return refusal(key, "too_small", "Too small: expected number to be >0")
        }
        // an edit of `newSession` is checked field by field, as the host does, though a read only ignores a wrong one
        if let new = changes["newSession"] as? [String: Any], let wrong = Self.newSessionFields(new).wrong.first {
            return refusal("newSession" + (["agent", "model", "effort", "access", "workIn"].contains(wrong) ? ".\(wrong)" : ""), "invalid_value", "Invalid value")
        }
        if let own = file["instructions"], (own as? String).map({ sessionInstructionsLength($0) <= sessionInstructionsLimit }) != true { return refusal("instructions", "too_big", "must be \(sessionInstructionsLimit) characters at most") }
        if let start = file["worktreeStart"], ["remote", "local"].contains(start as? String ?? "") == false { return refusal("worktreeStart", "invalid_value", "Invalid option: expected one of \"remote\"|\"local\"") }
        if let idle = file["idleCloseMinutes"], [10, 30, 60].contains(idle as? Int ?? 0) == false { return refusal("idleCloseMinutes", "invalid_union", "must be 10, 30 or 60 (minutes)") }
        if let archive = archive.days, let delete = delete.days, delete <= archive { return refusal("deleteAfterDays", "custom", "must be greater than archiveAfterDays") }
        if let archive = scratchArchive.days, let delete = scratchDelete.days, delete <= archive { return refusal("scratchDeleteAfterDays", "custom", "must be greater than scratchArchiveAfterDays") }
        guard let data = try? JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]), (try? data.write(to: url, options: .atomic)) != nil else {
            return Self.refused(id, "request.internal", "internal error")
        }
        return Self.answer(id, ["saved": changes.keys.reduce(into: [String: Any]()) { $0[$1] = file[$1] }])
    }

    /// The golden check of a worktree name: free unless `chat-names.json` says why not.
    func nameCheck(_ name: String) -> [String: Any] {
        (chatNames["checks"] as? [String: [String: Any]])?[name] ?? chatNames["free"] as? [String: Any] ?? ["valid": true, "free": true]
    }

    func interrupt(_ session: String, keepBackground: Bool) {
        locked {
            guard let at = chatSessions.firstIndex(where: { $0["id"] as? String == session }) else { return }
            if keepBackground == false { chatSessions[at]["background"] = [] as [[String: Any]] }
            guard chatSessions[at]["fixtureWorksOnSend"] as? Bool == true, chatSessions[at]["state"] as? String == "working" else { return }
            chatSessions[at]["state"] = "idle"
            var events = chatConversations[session]?.events ?? []
            events.append(["id": (events.last?["id"] as? Int ?? 0) + 1, "at": Int(Date().timeIntervalSince1970 * 1000), "kind": "turn_end", "outcome": "interrupted"])
            chatConversations[session, default: ([], "")].events = events
        }
    }

    /// `open`: a session in memory, in a worktree of the folder when asked; refused as the host does. A plan opens the same session with its
    /// text already sent and every step done at once.
    func openPlan(_ id: Int, _ plan: [String: Any]) -> Data {
        let place = plan["workspace"] as? [String: Any]
        // a scratch plan is a folder of its own the host makes under its Carrier folder, as `sessions/scratch/<uuid>`, and the row carries `scratch`
        let scratch = place?["kind"] as? String == "scratch"
        // a repository is cloned by the host under its projects folder, which the fixture only names
        let folder = scratch ? "/Users/dev/.carrier/sessions/scratch/\(UUID().uuidString.lowercased())" : place?["folder"] as? String ?? (place?["repo"] as? String).map { "/Users/dev/projects/\($0)" }
        guard let folder, let text = plan["text"] as? String else { return Self.refused(id, "request.invalid", "invalid request") }
        var request: [String: Any] = ["agent": plan["agent"] as Any, "folder": folder]
        if scratch { request["scratch"] = true }
        if var from = plan["branch"] as? String {
            // as the host does: a remote start of a branch the repository lists as `origin/<name>` is cut from that ref
            let listed = (chatWorkspaces[folder]?["branches"] as? [[String: Any]])?.compactMap { $0["name"] as? String } ?? []
            if (plan["worktree"] as? [String: Any])?["startFrom"] as? String == "remote", from.hasPrefix("origin/") == false, listed.contains("origin/\(from)") { from = "origin/\(from)" }
            request["worktree"] = ["from": from, "name": (plan["worktree"] as? [String: Any])?["name"] as Any].compactMapValues { $0 is NSNull ? nil : $0 }
        }
        let opened = open(id, request)
        guard let reply = (try? JSONSerialization.jsonObject(with: opened.dropLast())) as? [String: Any], reply["ok"] as? Bool == true,
            let session = (reply["data"] as? [String: Any])?["session"] as? [String: Any], let sessionId = session["id"] as? String else { return opened }
        let now = Int(Date().timeIntervalSince1970 * 1000)
        locked {
            chatConversations[sessionId, default: ([], "")].events = ["agent", "message"].enumerated().map { at, step in
                ["id": at + 1, "at": now, "kind": "step", "step": step, "status": "done"]
            } + [["id": 3, "at": now, "kind": "user", "text": text]]
        }
        return opened
    }

    /// As the host does: an idle session takes another listed agent and gets the notice of the switch; a working or waiting one, the agent it has and one that is not listed are refused.
    func switchAgent(_ id: Int, _ session: String, to agent: String) -> Data {
        guard let chosen = ((try? JSONSerialization.jsonObject(with: chatAgents)) as? [[String: Any]])?.first(where: { $0["name"] as? String == agent }) else {
            return Self.refused(id, "agent.unknown", "There is no chat agent named \"\(agent)\"", ["agent": .string(agent)])
        }
        // a real switch can take long (a worktree coming back, an agent starting): this one takes as long as the run asks, to look at the feed meanwhile
        if let seconds = ProcessInfo.processInfo.environment["CARRIER_FIXTURE_SWITCH_SECONDS"].flatMap(Double.init) { Thread.sleep(forTimeInterval: seconds) }
        return locked {
            guard let at = chatSessions.firstIndex(where: { $0["id"] as? String == session }) else { return Self.refused(id, "session.unknown", "There is no such session") }
            let from = chatSessions[at]["agent"] as? String ?? ""
            let state = chatSessions[at]["state"] as? String
            if state != "idle" { return Self.refused(id, "session.switchAgent.busy", "This session is \(state == "working" ? "working" : "waiting for an approval"); interrupt it or wait, then switch its agent", ["state": .string(state ?? "")]) }
            if from == agent { return Self.refused(id, "session.switchAgent.same", "This session already has the agent \"\(agent)\"", ["agent": .string(agent)]) }
            if chosen["found"] as? Bool == false { return Self.refused(id, "agent.notFound", "The agent \"\(agent)\" is not found on this machine", ["agent": .string(agent)]) }
            chatSessions[at]["agent"] = agent
            chatSessions[at]["harness"] = chosen["harness"] as? String ?? agent
            chatSessions[at]["live"] = true
            let events = chatConversations[session]?.events ?? []
            let notice: [String: Any] = ["id": (events.last?["id"] as? Int ?? 0) + 1, "at": Int(Date().timeIntervalSince1970 * 1000), "kind": "notice", "text": "The agent changed from \(from) to \(agent).", "switched": ["from": from, "to": agent]]
            chatConversations[session, default: ([], "")].events = events + [notice]
            var summary = chatSessions[at]
            for key in ["live", "kept", "deleteAt", "lastMessage", "turns", "model"] { summary[key] = nil }
            return Self.answer(id, ["session": summary, "options": [Any]()])
        }
    }

    /// `fork` as the host answers it: refused for a source that is not idle and a turn not marked `forkable`; otherwise a new session that stays preparing, with the
    /// notice of the fork and its steps up to the restore.
    func fork(_ id: Int, _ session: String, at eventId: Int) -> Data {
        locked {
            guard let source = chatSessions.first(where: { $0["id"] as? String == session }) else { return Self.refused(id, "session.unknown", "There is no such session") }
            if source["preparation"] != nil { return Self.refused(id, "session.fork.preparing", "This session is being prepared; wait for it to finish, then fork it") }
            if source["state"] as? String != "idle" { return Self.refused(id, "session.fork.busy", "This session is working or waiting for an approval; interrupt it or wait, then fork it") }
            let ends = (chatConversations[session]?.events ?? []).filter { $0["kind"] as? String == "turn_end" }
            guard let turn = ends.firstIndex(where: { $0["id"] as? Int == eventId }) else { return Self.refused(id, "session.fork.unknownTurn", "This session has no such turn") }
            guard ends[turn]["forkable"] as? Bool == true else { return Self.refused(id, "session.fork.notForkable", "This session cannot be forked at that turn") }
            let title = source["title"] as? String ?? ""
            let now = Int(Date().timeIntervalSince1970 * 1000)
            var fork: [String: Any] = [
                "id": UUID().uuidString.lowercased(), "title": "Fork: \(title)", "state": "preparing", "preparation": "running", "createdAt": now, "lastActiveAt": now,
                "archived": false, "live": false, "forkedFrom": ["id": session, "title": title],
            ]
            for key in ["agent", "harness", "folder", "workspace"] { fork[key] = source[key] }
            chatSessions.insert(fork, at: 0)
            let notice: [String: Any] = ["kind": "notice", "text": "Forked from \"\(title)\" at the end of its turn \(turn + 1).", "code": "session.notice.forked", "params": ["title": title, "turn": turn + 1] as [String: Any]]
            let steps = [("worktree", "done"), ("restore", "running")].map { ["kind": "step", "step": $0.0, "status": $0.1] as [String: Any] }
            chatConversations[fork["id"] as? String ?? ""] = (([notice] + steps).enumerated().map { at, event in event.merging(["id": at + 1, "at": now]) { $1 } }, "")
            return Self.answer(id, ["session": fork])
        }
    }

    /// `cancelPreparation` of a fork, the only preparation the fixture cancels: the session is deleted and there is no draft to answer.
    func cancelFork(_ id: Int, _ session: String) -> Data {
        locked {
            guard let at = chatSessions.firstIndex(where: { $0["id"] as? String == session && $0["forkedFrom"] != nil && $0["state"] as? String == "preparing" }) else {
                return Self.refused(id, "session.cancel.notPreparing", "This session is not being prepared, so there is nothing to cancel")
            }
            chatSessions.remove(at: at)
            return Self.answer(id, ["plan": NSNull()])
        }
    }

    func open(_ id: Int, _ request: [String: Any]) -> Data {
        guard let agent = request["agent"] as? String, let folder = request["folder"] as? String else { return Self.refused(id, "request.invalid", "invalid request") }
        guard let chosen = ((try? JSONSerialization.jsonObject(with: chatAgents)) as? [[String: Any]])?.first(where: { $0["name"] as? String == agent }) else {
            return Self.refused(id, "agent.unknown", "There is no chat agent named \"\(agent)\"", ["agent": .string(agent)])
        }
        var session: [String: Any] = [
            "id": UUID().uuidString.lowercased(), "agent": agent, "harness": chosen["harness"] as? String ?? agent, "folder": folder, "workspace": ["kind": "folder"],
            "state": "idle", "createdAt": Int(Date().timeIntervalSince1970 * 1000), "lastActiveAt": Int(Date().timeIntervalSince1970 * 1000), "archived": false, "live": true,
        ]
        if request["scratch"] as? Bool == true { session["scratch"] = true }
        if let worktree = request["worktree"] as? [String: Any] {
            guard let info = chatWorkspaces[folder], info["git"] as? Bool == true, info["bare"] as? Bool != true else { return Self.refused(id, "worktree.notGit", "Worktrees need a git repository") }
            let from = worktree["from"] as? String ?? ""
            guard (info["branches"] as? [[String: Any]])?.contains(where: { $0["name"] as? String == from }) == true else {
                return Self.refused(id, "worktree.startNotListed", "The branch to start from is not one this repository lists")
            }
            let names = chatNames["suggestions"] as? [String] ?? []
            let name = worktree["name"] as? String ?? names.first ?? "worktree"
            let check = nameCheck(name)
            guard check["valid"] as? Bool == true, check["free"] as? Bool == true else { return Self.refused(id, check["code"] as? String ?? "request.invalid", check["reason"] as? String ?? "That name cannot be used") }
            let path = "/Users/dev/.carrier/sessions/worktrees/local/\(URL(fileURLWithPath: folder).lastPathComponent)/\(name)"
            session["folder"] = path
            session["workspace"] = ["kind": "worktree", "branch": "carrier/\(name)", "from": from, "base": folder, "path": path]
        }
        locked { chatSessions.insert(session, at: 0) }
        return Self.answer(id, ["session": session, "options": [Any]()])
    }

    /// The golden `providers` reply as `<home>/providers.json` leaves it, so an Add, an edit or a Remove made in the app shows in the page as it
    /// would against a real host: an account of the file is listed (what the golden reply knows of its name, else what this Mac has of its
    /// harness) with the file's display name, binary, folder; a harness the file gives no account is "found, not added".
    func providersReply() -> [String: Any] {
        var reply = chatProviders
        let whole = fileObject(CarrierPlaces(folder: home).providers)
        reply["fileExists"] = whole != nil
        let uses = accountUses()
        let file = whole?["providers"] as? [String: [String: Any]] ?? [:]
        // the generator in use, as the host reads it: the entry `textGenerator` names
        reply["textGenerator"] = (whole?["textGenerator"] as? String).flatMap { name in
            (whole?["textGenerators"] as? [String: [String: Any]])?[name].map { ["name": name].merging($0) { $1 } }
        }
        let golden = reply["accounts"] as? [[String: Any]] ?? []
        let unadded = reply["unadded"] as? [[String: Any]] ?? []
        // what this Mac has of each harness
        var seen: [String: [String: Any]] = [:]
        for entry in golden + unadded {
            guard let harness = entry["harness"] as? String, seen[harness] == nil else { continue }
            seen[harness] = ["path": entry["path"] ?? "", "version": entry["version"] as Any]
        }
        // the golden reply's accounts keep their order, those the app added follow by name
        let goldenNames = golden.compactMap { $0["name"] as? String }
        let order = goldenNames.filter { file[$0] != nil } + file.keys.filter { goldenNames.contains($0) == false }.sorted()
        reply["accounts"] = order.compactMap { name -> [String: Any]? in
            guard let account = file[name], let harness = account["harness"] as? String else { return nil }
            var entry = golden.first { $0["name"] as? String == name }
                ?? ["name": name, "harness": harness, "found": seen[harness] != nil, "path": seen[harness]?["path"] ?? "", "state": "unknown"]
            if entry["version"] == nil, let version = seen[harness]?["version"] as? String { entry["version"] = version }
            for key in ["displayName", "command", "configDir", "label", "icon", "color", "model", "provider", "autoCompact", "launchArgs", "idleCompaction"] { entry[key] = account[key] }
            entry["uses"] = uses[name] ?? []
            return entry
        }
        let taken = Set(file.values.compactMap { $0["harness"] as? String })
        reply["unadded"] = seen.keys.sorted().filter { taken.contains($0) == false }.map { harness in
            var entry: [String: Any] = ["harness": harness, "path": seen[harness]?["path"] ?? ""]
            if let version = seen[harness]?["version"] as? String { entry["version"] = version }
            return entry
        }
        return reply
    }

    func archiveOrDelete(_ id: Int, verb: String, session: String, archived: Bool) -> Data {
        let refusal: String? = locked {
            guard let at = chatSessions.firstIndex(where: { $0["id"] as? String == session }) else { return "unknown session" }
            // as the host does: a session that is working or waiting for an approval is not archived or deleted
            let state = chatSessions[at]["state"] as? String
            if verb == "delete" || archived, state != "idle" {
                return "This session is \(state == "working" ? "working" : "waiting for an approval"); interrupt or close it first, then \(verb) it"
            }
            if verb == "delete" { chatSessions.remove(at: at) } else { chatSessions[at]["archived"] = archived }
            return nil
        }
        if let refusal { return Self.line("{\"id\":\(id),\"ok\":false,\"error\":\"\(refusal)\"}") }
        return Self.line("{\"id\":\(id),\"ok\":true,\"data\":{}}")
    }

    func deletePreviewReply(_ id: Int, asked: [String]) -> Data {
        let listed = locked { Set(chatSessions.compactMap { $0["id"] as? String }) }
        // as the host does: one unknown id refuses the whole request
        guard asked.allSatisfy(listed.contains) else { return Self.line("{\"id\":\(id),\"ok\":false,\"error\":\"There is no such session\"}") }
        let sessions = asked.map { ["sessionId": $0, "worktree": sessionsWorktrees[$0] ?? NSNull()] as [String: Any] }
        guard let body = try? JSONSerialization.data(withJSONObject: ["sessions": sessions], options: .sortedKeys) else {
            return Self.line("{\"id\":\(id),\"ok\":false,\"error\":\"unknown request\"}")
        }
        return Self.line("{\"id\":\(id),\"ok\":true,\"data\":" + String(decoding: body, as: UTF8.self) + "}")
    }
}
