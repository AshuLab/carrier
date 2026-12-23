import CoreGraphics
import Foundation

extension FixtureServer {
    /// `cloneProject`: a repository the golden branches or the listing know starts cloning and stays at git's progress line, as a long clone would; one it does not know is refused
    /// like a repository the login cannot see; one already cloning is shared; one that is a project of the fixture home is refused as the host does.
    func cloneProject(_ id: Int, _ repo: String, parent: String?) -> Data {
        let key = repo.lowercased()
        let folder = (parent ?? currentProjectsFolderOfFixture) + "/" + repo
        if let running = locked({ chatClones.first { ($0["repo"] as? String)?.lowercased() == key && $0["state"] as? String == "cloning" } }) { return Self.answer(id, running) }
        let listed = chatGithubRepos.values.flatMap { ($0["repos"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String } }
        guard (Array(chatBranches.keys) + listed).contains(where: { $0.lowercased() == key }) else { return Self.refused(id, "github.repoNotFound", "\(repo) was not found, or your GitHub login cannot see it", ["repo": .string(repo)]) }
        let clone: [String: Any] = ["repo": repo, "folder": folder, "state": "cloning", "progress": "Receiving objects: 45%"]
        locked {
            chatClones.removeAll { ($0["repo"] as? String)?.lowercased() == key }
            chatClones.append(clone)
        }
        return Self.answer(id, clone)
    }

    /// `newProject`: the folder and the entry, as the host makes them, without git; refused as the host refuses.
    func newProject(_ id: Int, _ name: String, parent: String?) -> Data {
        if let refusal = projectNameProblem(name) { return Self.refused(id, "project.nameInvalid", refusal.text, ["name": .string(name)]) }
        let folder = (parent ?? currentProjectsFolderOfFixture) + "/local/" + name
        guard FileManager.default.fileExists(atPath: folder) == false else { return Self.refused(id, "project.nameTaken", "\(name) is already a project; choose another name", ["name": .string(name)]) }
        do {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            try fixtureEditProjects(home: home) { $0.append(["path": folder, "name": (folder as NSString).lastPathComponent, "origin": "created"]) }
        } catch {
            return Self.refused(id, "project.initFailed", "git could not start the project \(name)", ["name": .string(name)])
        }
        return Self.answer(id, ["folder": folder])
    }

    private var currentProjectsFolderOfFixture: String { CarrierPlaces(folder: home).projectsFolder }

    /// `longChatGrows`: a message of the agent each second, with the next id, until the fixture stops.
    func growLongChat() {
        while true {
            Thread.sleep(forTimeInterval: 1)
            let more: Bool = locked {
                guard stopped == false, let last = longChat?.last?["id"] as? Int else { return false }
                longChat?.append(["id": last + 1, "at": Int(Date().timeIntervalSince1970 * 1000), "kind": "assistant", "text": "One more message while the session is used."])
                return true
            }
            if more == false { return }
        }
    }

    /// `longChatStreams`: the message of the agent grows a word each 100 ms; at 3,000 characters it is stored as an event and the next one begins.
    func streamLongChat() {
        var words = 0
        while true {
            Thread.sleep(forTimeInterval: 0.1)
            let more: Bool = locked {
                guard stopped == false, let last = longChat?.last?["id"] as? Int else { return false }
                words += 1
                longChatStream += "word\(words) "
                if longChatStream.count > 3_000 {
                    longChat?.append(["id": last + 1, "at": Int(Date().timeIntervalSince1970 * 1000), "kind": "assistant", "text": longChatStream])
                    longChatStream = ""
                }
                return true
            }
            if more == false { return }
            // as the service does, the sessions that are followed are told of each change
            for session in locked({ chatSessions.compactMap { $0["id"] as? String } }) { announceEvents(of: session) }
        }
    }

    func sessionsReply(to line: Data, on fd: Int32) -> Data {
        let request = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
        if let cmd = request?["cmd"] as? String { locked { sessionsAsked[cmd, default: 0] += 1 } }
        guard let id = request?["id"] as? Int else { return Self.refused(nil, "request.invalid", "invalid request") }
        switch request?["cmd"] as? String {
        case "subscribe":
            return subscribeReply(id, request ?? [:], on: fd)
        case "setWatchedRepos", "editBehavior":
            if let answer = engineConfigReply(id, request ?? [:]) { return answer }
        // the roles, the skills and the extra reviewers (`engineConfig`, `skills`, `extraReviewers`), and the requests that follow the new reviewer's Add: the ones that point at one by its key
        case "editRole", "editRepoRole", "editPersona", "editFailover", "setLeadReviewer", "setOrchestratorProfile", "editSkills", "addExtraReviewer", "removeExtraReviewer", "setRepoExtraReviewers":
            if let answer = engineRolesReply(id, request ?? [:]) { return answer }
        case "listSkills":
            if let answer = skillListReply(id, request ?? [:]) { return answer }
        case "createSkill":
            if let answer = skillCreateReply(id, request ?? [:]) { return answer }
        case "offers":
            return Self.answer(id, offersReply())
        case "harnessModels":
            // as the real host: an account of the harness with its program found runs the CLI and lists its models; none refuses with a code
            guard request?["harness"] as? String == "agy", (offersReply()["accounts"] as? [[String: Any]] ?? []).contains(where: { $0["harness"] as? String == "agy" }) else {
                return Self.refused(id, "models.noAccount", "No account of agy on this host has its program", ["harness": .string("agy")])
            }
            return Self.answer(id, harnessModelsGolden)
        case "agentOptions":
            return Self.answer(id, Self.agentOffer(request?["agent"] as? String ?? ""))
        case "agents":
            return Self.line("{\"id\":\(id),\"ok\":true,\"data\":" + String(decoding: chatAgents, as: UTF8.self) + "}")
        case "list":
            let archived = request?["archived"] as? Bool ?? false
            let sessions = locked { chatSessions.filter { ($0["archived"] as? Bool) == archived } }
            guard let body = try? JSONSerialization.data(withJSONObject: ["sessions": sessions], options: .sortedKeys) else { break }
            return Self.line("{\"id\":\(id),\"ok\":true,\"data\":" + String(decoding: body, as: UTF8.self) + "}")
        case "events":
            guard let session = request?["sessionId"] as? String, locked({ listedOrChild(session) }) != nil else {
                return Self.refused(id, "session.unknown", "unknown session")
            }
            if request?["after"] != nil, request?["before"] != nil {
                return Self.refused(id, "events.rangeConflict", "Ask for the events after an id or before one, not both")
            }
            let after = request?["after"] as? Int ?? 0
            let limit = min(max(request?["limit"] as? Int ?? 200, 1), 200)
            lock.lock()
            let conversation = longChat.map { ($0, longChatStream) } ?? chatConversations[session] ?? ([], "")
            lock.unlock()
            // as the service: `before` is an id or "end", the page is the newest `limit` events before it, oldest first, and `more` says whether older ones exist
            let eventId = { (event: [String: Any]) in event["id"] as? Int ?? 0 }
            let page: [[String: Any]]
            let older: Bool
            if let before = request?["before"] {
                let upTo = before as? Int ?? Int.max
                page = Array(conversation.0.filter { eventId($0) < upTo }.suffix(limit))
                older = page.first.map { first in conversation.0.contains { eventId($0) < eventId(first) } } ?? false
            } else {
                page = Array(conversation.0.filter { eventId($0) > after }.prefix(limit))
                older = conversation.0.contains { eventId($0) < (page.first.map(eventId) ?? after + 1) }
            }
            let reply: [String: Any] = [
                "events": page, "cursor": page.last?["id"] as? Int ?? after, "more": older, "dbId": "fixture-db", "streaming": ["id": 1, "from": 0, "text": conversation.1] as [String: Any],
                "approvals": Self.pending(conversation.0), "options": chatOptions[session] ?? [], "commands": Self.sampleCommands,
                "session": locked {
                    let listed = listedOrChild(session)
                    var summary: [String: Any] = ["state": listed?["state"] as? String ?? "idle"]
                    if let preparation = listed?["preparation"] as? String { summary["preparation"] = preparation }
                    // what the real host adds to the summary of `events`, from the row its list gives
                    for key in ["agent", "archived", "live", "background", "parentSessionId", "title"] { if let value = listed?[key] { summary[key] = value } }
                    if listed?["fixtureFolderGone"] as? Bool == true { summary["folder"] = listed?["folder"] }
                    // a turn is open while the session works, unless its row says only subagents run (`turn: false`)
                    summary["turn"] = listed?["turn"] as? Bool ?? (summary["state"] as? String != "idle")
                    return summary
                },
            ]
            var shown = reply
            // git's or an action's progress line while a preparation runs, as the host adds it to the reply
            if let progress = locked({ chatSessions.first { $0["id"] as? String == session }?["fixtureProgress"] as? String }) { shown["progress"] = progress }
            guard let body = try? JSONSerialization.data(withJSONObject: shown, options: .sortedKeys) else { break }
            return Self.line("{\"id\":\(id),\"ok\":true,\"data\":" + String(decoding: body, as: UTF8.self) + "}")
        case "workspace", "fetch":
            guard let folder = request?["folder"] as? String else { break }
            if request?["cmd"] as? String == "workspace" {
                return Self.answer(id, chatWorkspaces[folder] ?? ["folder": folder, "git": false, "bare": false, "linkedWorktree": false, "repo": NSNull(), "branch": NSNull(), "defaultBranch": NSNull(), "dirty": 0, "branches": [], "fetchedAt": NSNull()])
            }
            if let fetched = chatFetches[folder] { return Self.answer(id, fetched) }
            // a project of the worktrees and branches golden file fetches fine, so its Check again works
            let project = URL(fileURLWithPath: folder).lastPathComponent
            if chatProjectRefs[project] != nil {
                return Self.answer(id, ["folder": folder, "git": true, "bare": false, "linkedWorktree": false, "repo": NSNull(), "branch": "main", "defaultBranch": "main", "dirty": 0, "branches": [], "fetchedAt": NSNull()])
            }
            let git = chatWorkspaces[folder]?["git"] as? Bool ?? false
            return git ? Self.refused(id, "workspace.fetchFailed", "The fetch of origin failed") : Self.refused(id, "workspace.notGit", "That folder is not a git repository")
        case "githubRepos":
            guard let page = request?["page"] as? Int else { break }
            return chatGithubRepos[String(page)].map { Self.answer(id, $0) } ?? Self.refused(id, "github.noAnswer", "GitHub did not answer; check \"gh auth status\"")
        case "repoBranches":
            guard let repo = request?["repo"] as? String else { break }
            return chatBranches[repo].map { Self.answer(id, $0) } ?? Self.refused(id, "github.repoNotFound", "\(repo) was not found, or your GitHub login cannot see it", ["repo": .string(repo)])
        case "cloneProject":
            guard let repo = request?["repo"] as? String else { break }
            return cloneProject(id, repo, parent: request?["parent"] as? String)
        case "newProject":
            guard let name = request?["name"] as? String else { break }
            return newProject(id, name, parent: request?["parent"] as? String)
        case "listProjectClones":
            return Self.answer(id, ["clones": locked { chatClones }])
        case "hostInfo":
            return hostInfo(id)
        case "listProjects":
            return listProjects(id)
        case "listDirectory":
            guard let path = request?["path"] as? String, path.isEmpty == false, path.count <= 4096 else { break }
            return listDirectory(id, path)
        case "sessionRoot", "sessionFolder", "sessionFile", "sessionChanges", "sessionDiff", "sessionLinks", "sessionSearch":
            return explorerReply(id, request ?? [:])
        case "listProjectWorktrees", "listProjectDisk", "listProjectRefs", "checkProjectRefs", "findFinishedRefs", "removeProjectRefs", "setProjectIconImage", "getProjectIconImage", "listWatchedRepos", "watchProject", "unwatchProject":
            if let answer = projectsHostReply(id, request ?? [:]) { return answer }
        case "beginAttachment", "putAttachmentChunk", "finishAttachment", "discardAttachment":
            if let answer = attachmentReply(id, request ?? [:]) { return answer }
        case "dismissClone":
            guard let repo = request?["repo"] as? String else { break }
            return Self.answer(id, ["clones": locked {
                chatClones.removeAll { ($0["repo"] as? String)?.lowercased() == repo.lowercased() && $0["state"] as? String == "failed" }
                return chatClones
            }])
        case "providers":
            return Self.answer(id, providersReply())
        case "usage":
            return Self.answer(id, request?["days"] as? Int == 1 ? Self.hourly(chatUsage) : chatUsage)
        case "usageOverride":
            guard let model = request?["model"] as? String, let action = request?["action"] as? String else { break }
            return Self.answer(id, ["model": model, "action": action])
        case "suggestName":
            let names = chatNames["suggestions"] as? [String] ?? []
            guard request?["folder"] is String, names.isEmpty == false else { break }
            return Self.answer(id, ["name": locked { defer { suggested += 1 }; return names[suggested % names.count] }])
        case "checkName":
            guard request?["folder"] is String, let name = request?["name"] as? String else { break }
            return Self.answer(id, nameCheck(name))
        case "open":
            if let plan = request?["plan"] as? [String: Any] { return openPlan(id, plan) }
            return open(id, request ?? [:])
        case "resume":
            // a closed session wakes: the next list says it is live
            guard let session = request?["sessionId"] as? String else { break }
            let found = locked { () -> Bool in
                guard let at = chatSessions.firstIndex(where: { $0["id"] as? String == session }) else { return false }
                chatSessions[at]["live"] = true
                return true
            }
            return found ? Self.answer(id, [String: Any]()) : Self.refused(id, "session.unknown", "unknown session")
        case "switchAgent":
            guard let session = request?["sessionId"] as? String, let agent = request?["agent"] as? String else { break }
            return switchAgent(id, session, to: agent)
        case "fork":
            guard let session = request?["sessionId"] as? String, let event = request?["eventId"] as? Int else { break }
            return fork(id, session, at: event)
        case "cancelPreparation":
            guard let session = request?["sessionId"] as? String else { break }
            return cancelFork(id, session)
        case "send":
            guard let session = request?["sessionId"] as? String, let text = request?["text"] as? String else { break }
            if let raw = request?["steer"], !(raw is Bool) { return Self.refused(id, "request.invalid", "invalid request") }
            let steer = request?["steer"] as? Bool == true
            if steer { locked { sessionsSteered += 1 } }
            // a session whose list entry says `fixtureRefuseSend` refuses every send with those words (a provider that is not signed in)
            if let refusal = locked({ chatSessions.first { $0["id"] as? String == session }?["fixtureRefuseSend"] as? String }) { return Self.refused(id, "agent.notLoggedIn", refusal) }
            enum SendOutcome { case ok, unknown, notSteerable, invalid }
            let outcome: SendOutcome = locked {
                guard let at = chatSessions.firstIndex(where: { $0["id"] as? String == session }) else { return .unknown }
                let listed = chatSessions[at]
                var events = chatConversations[session]?.events ?? []
                if steer {
                    if let code = fixtureSteerRefusal { return code == "request.invalid" ? .invalid : .notSteerable }
                    if request?["command"] != nil || listed["state"] as? String == "waiting_approval" || Self.pending(events).isEmpty == false || listed["fixtureNotSteerable"] as? Bool == true {
                        return .notSteerable
                    }
                }
                // a list entry's `fixtureReplies` says what comes after a message of those words (a stop, an error, a compaction), to see it arrive
                let replies = (listed["fixtureReplies"] as? [String: [[String: Any]]])?[text] ?? []
                var said: [String: Any] = ["kind": "user", "text": text]
                // the tags the message carried, as the host stores them
                if let references = request?["references"] { said["references"] = references }
                for var event in [said] + replies {
                    event["id"] = (events.last?["id"] as? Int ?? 0) + 1
                    event["at"] = Int(Date().timeIntervalSince1970 * 1000)
                    event["ago"] = nil
                    events.append(event)
                }
                chatConversations[session, default: ([], "")].events = events
                // `fixtureWorksOnSend`: the session is left working, to see what the conversation shows while the agent has not answered
                if listed["fixtureWorksOnSend"] as? Bool == true { chatSessions[at]["state"] = "working" }
                return .ok
            }
            switch outcome {
            case .ok: return Self.answer(id, [String: Any]())
            case .unknown: return Self.refused(id, "session.unknown", "unknown session")
            case .notSteerable: return Self.refused(id, "session.notSteerable", "This turn cannot be steered right now")
            case .invalid: return Self.refused(id, "request.invalid", "invalid request")
            }
        case "answer":
            guard let session = request?["sessionId"] as? String, let approval = request?["approvalId"] as? String, let choice = request?["choiceId"] as? String else { break }
            lock.lock()
            defer { lock.unlock() }
            var events = chatConversations[session]?.events ?? []
            guard let asked = Self.pending(events).first(where: { $0["approvalId"] as? String == approval }) else {
                return Self.refused(id, "session.approval.notPending", "That approval is not pending: it is unknown or was already answered")
            }
            guard (asked["choices"] as? [[String: Any]] ?? []).contains(where: { $0["id"] as? String == choice }) else {
                return Self.refused(id, "session.approval.choiceUnknown", "That is not one of the choices")
            }
            var answered: [String: Any] = ["id": (events.last?["id"] as? Int ?? 0) + 1, "at": Int(Date().timeIntervalSince1970 * 1000), "kind": "approval_answered", "approvalId": approval, "choiceId": choice]
            if let answers = request?["answers"] as? [String: String] { answered["answers"] = answers }
            events.append(answered)
            chatConversations[session]?.events = events
            return Self.line("{\"id\":\(id),\"ok\":true,\"data\":{}}")
        case "setOption":
            guard let session = request?["sessionId"] as? String, let option = request?["option"] as? String, let value = request?["value"] as? String,
                let at = chatOptions[session]?.firstIndex(where: { $0["id"] as? String == option })
            else { return Self.refused(id, "session.option.unknown", "This agent has no such option", ["option": .string(request?["option"] as? String ?? "")]) }
            if let refusal = locked({ chatSessions.first { $0["id"] as? String == session }?["fixtureRefuseOption"] as? String }) { return Self.refused(id, "session.option.valueUnknown", refusal) }
            let listed = (chatOptions[session]?[at]["values"] as? [[String: Any]])?.contains { $0["id"] as? String == value } ?? false
            guard listed else { return Self.refused(id, "session.option.valueUnknown", "The agent does not offer that value for \(option)", ["option": .string(option), "value": .string(value)]) }
            chatOptions[session]?[at]["current"] = value
            return Self.line("{\"id\":\(id),\"ok\":true,\"data\":{}}")
        case "stopTask":
            guard let session = request?["sessionId"] as? String, let task = request?["taskId"] as? String else { break }
            lock.lock()
            defer { lock.unlock() }
            // a task the session waits for in the background: as the host does, it is gone from the session's row
            if let at = chatSessions.firstIndex(where: { $0["id"] as? String == session }), var tasks = chatSessions[at]["background"] as? [[String: Any]],
                let found = tasks.firstIndex(where: { $0["id"] as? String == task }) {
                let gone = tasks.remove(at: found)
                chatSessions[at]["background"] = tasks
                // a process that was stopped leaves its `process` event, as the host stores it
                if gone["agentWork"] as? Bool == false {
                    var events = chatConversations[session]?.events ?? []
                    let nowMs = Int(Date().timeIntervalSince1970 * 1000)
                    var ended: [String: Any] = [
                        "id": (events.last?["id"] as? Int ?? 0) + 1, "at": nowMs, "kind": "process", "taskId": task, "state": "stopped",
                        "taskType": gone["kind"] as? String ?? "local_bash", "text": gone["description"] as? String ?? "", "ms": nowMs - (gone["startedAt"] as? Int ?? nowMs),
                    ]
                    if let parent = gone["parentTaskId"] { ended["parentTaskId"] = parent }
                    events.append(ended)
                    chatConversations[session]?.events = events
                }
                return Self.line("{\"id\":\(id),\"ok\":true,\"data\":{}}")
            }
            // else a running subagent: the host answers at once and the agent says the task stopped, here the event comes with the answer
            var events = chatConversations[session]?.events ?? []
            let own = events.filter { $0["kind"] as? String == "task" && $0["taskId"] as? String == task }
            let ended = own.contains { ["completed", "failed", "stopped"].contains($0["state"] as? String ?? "") }
            guard let started = own.first(where: { $0["state"] as? String == "started" }), ended == false else {
                return Self.refused(id, "session.task.notRunning", "That task is not running")
            }
            events.append(["id": (events.last?["id"] as? Int ?? 0) + 1, "at": Int(Date().timeIntervalSince1970 * 1000), "kind": "task", "callId": started["callId"] as Any, "taskId": task, "state": "stopped"])
            chatConversations[session]?.events = events
            return Self.line("{\"id\":\(id),\"ok\":true,\"data\":{}}")
        case "interrupt":
            guard let session = request?["sessionId"] as? String else { break }
            interrupt(session, keepBackground: request?["keepBackground"] as? Bool == true)
            return Self.line("{\"id\":\(id),\"ok\":true,\"data\":{}}")
        case "regenerateTitle":
            guard let session = request?["sessionId"] as? String else { break }
            // a session whose list entry says `fixtureRefuseTitle` refuses with those words (no text generator chosen); any other gets a made-up title
            return locked {
                guard let at = chatSessions.firstIndex(where: { $0["id"] as? String == session }) else { return Self.refused(id, "session.unknown", "There is no such session") }
                if let refusal = chatSessions[at]["fixtureRefuseTitle"] as? String { return Self.refused(id, "title.noGenerator", refusal) }
                regeneratedSessionIds.insert(session)
                chatSessions[at]["title"] = "Regenerated title"
                return Self.answer(id, ["title": "Regenerated title"])
            }
        case "regenerateTitles":
            let whole = fileObject(CarrierPlaces(folder: home).providers)
            let chosen = whole?["textGenerator"] as? String
            let declared = (whole?["textGenerators"] as? [String: Any])?[chosen ?? ""] != nil
            guard chosen != nil, declared else {
                return Self.refused(id, "title.noGenerator", "Could not write titles: no text generator is chosen; choose one in Providers")
            }
            return locked {
                var started = 0
                for index in chatSessions.indices {
                    guard chatSessions[index]["parentSessionId"] as? String == nil,
                        chatSessions[index]["fixtureRefuseTitle"] == nil,
                        let sessionId = chatSessions[index]["id"] as? String,
                        regeneratedSessionIds.contains(sessionId) == false
                    else { continue }
                    regeneratedSessionIds.insert(sessionId)
                    chatSessions[index]["title"] = "Regenerated title"
                    started += 1
                }
                return Self.answer(id, ["started": started])
            }
        case "getSessionsSettings":
            return getSessionsSettings(id)
        case "getEngineConfig":
            return getEngineConfig(id)
        case "listForgeAgents":
            return listForgeAgents(id)
        case "getEngineSetup":
            return getEngineSetup(id)
        case "createEngineConfig":
            return createEngineConfig(id, request ?? [:])
        case "editSessionsSettings":
            guard let changes = request?["changes"] as? [String: Any] else { break }
            return editSessionsSettings(id, changes)
        case "setAccounts", "addAccount", "editAccount", "removeAccount", "setTextGenerator":
            switch fixtureProvidersChange(request ?? [:], home: home, uses: accountUses()) {
            case .data(let data): return Self.answer(id, data)
            case .refused(let reason): return Self.refused(id, reason.code ?? "request.invalid", reason.text, reason.params)
            }
        case "addProject", "removeProject", "updateProject", "moveProject", "updateProjectIcon", "updateProjectDefaults", "updateProjectTags", "updateProjectActions", "setProjectsFolder":
            guard let cmd = request?["cmd"] as? String, let request, let change = ProjectsChange(cmd: cmd, request: request) else { break }
            let (data, refusal) = applyProjectsChange(change, home: home)
            if let refusal { return Self.refused(id, refusal.code ?? "request.internal", refusal.text, refusal.params) }
            return Self.answer(id, data ?? [:])
        case "archive", "delete":
            let verb = request?["cmd"] as? String ?? ""
            guard let session = request?["sessionId"] as? String, let archived = verb == "delete" ? false : request?["archived"] as? Bool else { break }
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
        case "pin", "snooze", "seen":
            guard let session = request?["sessionId"] as? String, let request else { break }
            return markReply(id, session, request)
        case "deletePreview":
            guard let asked = request?["sessionIds"] as? [String] else { break }
            let listed = locked { Set(chatSessions.compactMap { $0["id"] as? String }) }
            // as the host does: one unknown id refuses the whole request
            guard asked.allSatisfy(listed.contains) else { return Self.line("{\"id\":\(id),\"ok\":false,\"error\":\"There is no such session\"}") }
            let sessions = asked.map { ["sessionId": $0, "worktree": sessionsWorktrees[$0] ?? NSNull()] as [String: Any] }
            guard let body = try? JSONSerialization.data(withJSONObject: ["sessions": sessions], options: .sortedKeys) else { break }
            return Self.line("{\"id\":\(id),\"ok\":true,\"data\":" + String(decoding: body, as: UTF8.self) + "}")
        default: break
        }
        return Self.line("{\"id\":\(id),\"ok\":false,\"error\":\"unknown request\"}")
    }
}
