import Foundation

extension FixtureChats {
    func setOption(_ requested: Int, _ id: String, _ listed: [String: Any], _ request: [String: Any]) -> String {
        let model = lock.withLock { chats[id]?.options["model"] }
        let options = FixtureNewSession.offer(listed["agent"] as? String ?? "claude", model: model)["options"] as? [[String: Any]] ?? []
        guard let option = request["option"] as? String, let value = request["value"] as? String, let offered = options.first(where: { $0["id"] as? String == option }) else {
            return FixtureNewSession.refused(requested, "session.option.unknown", "This agent has no such option")
        }
        guard (offered["values"] as? [[String: Any]] ?? []).contains(where: { $0["id"] as? String == value }) else {
            return FixtureNewSession.refused(requested, "session.option.valueUnknown", "The agent does not offer that value for \(option)")
        }
        lock.withLock { chats[id]?.options[option] = value }
        return FixtureNewSession.line(requested, [String: Any]())
    }

    func switchAgent(_ requested: Int, _ id: String, _ listed: [String: Any], _ agent: String) -> String {
        let state = listed["state"] as? String ?? "idle"
        guard state == "idle" else { return FixtureNewSession.refused(requested, "session.switchAgent.busy", "This session is working; interrupt it or wait, then switch its agent") }
        let harness = agent.hasPrefix("codex") ? "codex" : "claude"
        lock.withLock {
            guard var held = chats[id] else { return }
            held.options = [:]
            chats[id] = held
        }
        update(id, ["agent": agent, "harness": harness])
        return FixtureNewSession.line(requested, ["session": ["id": id, "agent": agent, "harness": harness, "state": "idle"], "options": [Any]()] as [String: Any])
    }

    /// Try again: the failed step runs again, and two seconds on the preparation ends and the agent starts on the first message.
    func retry(_ requested: Int, _ id: String) -> String {
        let started = lock.withLock { () -> Bool in
            guard var held = chats[id], held.preparation == "failed" else { return false }
            held.preparation = "running"
            held.events.append(Self.event(held.events, ["kind": "step", "step": "worktree", "status": "running"]))
            chats[id] = held
            return true
        }
        guard started else { return FixtureNewSession.refused(requested, "session.retry.notFailed", "This session is not in a failed preparation, so there is nothing to try again") }
        update(id, ["preparation": "running"])
        told(id)
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [self] in
            lock.withLock {
                guard var held = chats[id] else { return }
                for step in ["worktree", "agent"] { held.events.append(Self.event(held.events, ["kind": "step", "step": step, "status": "done"])) }
                held.events.append(Self.event(held.events, ["kind": "user", "text": session(id)?["title"] as? String ?? "Session"]))
                held.preparation = nil
                held.turn = true
                chats[id] = held
            }
            update(id, ["preparation": nil, "state": "working", "lastActiveAt": Self.now()])
            told(id)
            endTurn(of: id, after: 3)
        }
        return FixtureNewSession.line(requested, [String: Any]())
    }

    /// Cancel: the session is deleted and the plan it was started with comes back, for the draft.
    func cancel(_ requested: Int, _ id: String, _ listed: [String: Any]) -> String {
        guard lock.withLock({ chats[id]?.preparation }) != nil else { return FixtureNewSession.refused(requested, "session.cancel.notPreparing", "This session is not being prepared, so there is nothing to cancel") }
        lock.withLock { chats[id] = nil }
        delete(id)
        let plan: [String: Any] = [
            "workspace": ["kind": "folder", "folder": listed["folder"] as? String ?? "/"] as [String: Any], "agent": listed["agent"] as? String ?? "claude", "text": listed["title"] as? String ?? "", "options": [String: String](),
        ]
        return FixtureNewSession.line(requested, ["plan": plan])
    }
}
