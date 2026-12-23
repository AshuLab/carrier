import Foundation

// What a fixture host (FixtureHosts) answers for a session's conversation, so the phone's chat frame can be walked with no server: `events`, `send`, `interrupt`, `answer`, `setOption`, `switchAgent`, `retryPreparation` and `cancelPreparation`. In memory and small: the
// point is to see a turn open and end, a message held and sent, a preparation that runs, fails and is tried again, and a session another device deletes.
// A session of `hosts.json` says what its chat does with the fields of its entry: `state` `working` is a turn that ends after `fixtureTurn` seconds (3 by default) from the first read of it; `preparation` `running` or `failed` is a session being prepared, the failed one
// at its worktree step; `fixtureApproval` is a session that waits for the person's answer (`FixtureApprovals`: `permission`, `question`, `plan` or `subagent`, a provider run: it is not in the list but in its parent's `children`) and goes on when `answer` gets it; `fixtureDeleteAfter` is how many seconds after the first read another device deletes it; `fixtureLong` is how many events a long idle conversation has (`FixtureConversation.long`; with `fixtureApproval` the approval arrives `fixtureApprovalAfter` seconds after it is read), `fixtureTour` (`rich`, `stopped`, `failed` or `cuts`) a short conversation for the UI tests (`FixtureConversation.tour`) and `fixtureStream` the milliseconds between the steps of a long answer written live (`FixtureConversation.streamed`).

final class FixtureChats: @unchecked Sendable {
    private struct Chat {
        var events: [[String: Any]]
        var preparation: String?
        var turn: Bool
        var progress: String?
        var options: [String: String] = [:]
        /// The approval the session waits for, until `answer` records the choice.
        var pending: String?
        /// The answer being written live (`fixtureStream`): what it holds so far.
        var stream: String?
    }

    private let lock = NSLock()
    private var chats: [String: Chat] = [:]
    /// The session's entry in the host's list, as it is now.
    private let session: (String) -> [String: Any]?
    /// Changes fields of the session's entry (a `nil` value takes the field away) and tells whoever follows the list.
    private let update: (String, [String: Any?]) -> Void
    /// Takes the session out of the list and tells whoever follows it.
    private let delete: (String) -> Void
    /// Tells the connections that follow the session (`subscribe` with its id) that it changed, with the id of its last event.
    private let announce: (String, Int) -> Void

    init(session: @escaping (String) -> [String: Any]?, update: @escaping (String, [String: Any?]) -> Void, delete: @escaping (String) -> Void, announce: @escaping (String, Int) -> Void) {
        self.session = session
        self.update = update
        self.delete = delete
        self.announce = announce
    }

    /// The id of the last event of a session's conversation, 0 for one with none yet: what a subscriber is answered with.
    func cursor(of id: String) -> Int { lock.withLock { chats[id]?.events.last?["id"] as? Int ?? 0 } }

    private func told(_ id: String) { announce(id, cursor(of: id)) }

    /// A number of seconds from the entry of `hosts.json`, whether it was written as a whole number or not.
    private static func seconds(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }

    private static func now() -> Int { Int(Date().timeIntervalSince1970 * 1000) }

    private static func event(_ events: [[String: Any]], _ fields: [String: Any]) -> [String: Any] {
        var made = fields
        made["id"] = (events.last?["id"] as? Int ?? 0) + 1
        made["at"] = now()
        return made
    }

    /// The conversation of a session as its entry sets it up, made the first time it is read.
    private func chat(of id: String, _ listed: [String: Any]) -> Chat {
        let title = listed["title"] as? String ?? "Session"
        var chat = Chat(events: [], preparation: listed["preparation"] as? String, turn: false)
        switch chat.preparation {
        case "failed":
            chat.events = [
                Self.event([], ["kind": "step", "step": "fetch", "status": "done"]),
            ]
            chat.events.append(Self.event(chat.events, ["kind": "step", "step": "worktree", "status": "failed", "detail": "The \(title.lowercased().replacingOccurrences(of: " ", with: "-")) branch already exists in another worktree. Pick another name or delete that worktree."]))
        case "running":
            chat.events = [Self.event([], ["kind": "step", "step": "fetch", "status": "done"])]
            chat.events.append(Self.event(chat.events, ["kind": "step", "step": "worktree", "status": "running"]))
            chat.progress = "Receiving objects:  63% (1234/1960)"
        default:
            chat.events = [Self.event([], ["kind": "user", "text": title])]
            let long = (listed["fixtureLong"] as? NSNumber)?.intValue
            if let long {
                // a long conversation, whose last turn is the session's title
                chat.events = FixtureConversation.long(events: max(long, 1), now: Self.now())
            }
            if let tour = listed["fixtureTour"] as? String { chat.events = FixtureConversation.tour(tour, now: Self.now()) }
            if let step = (listed["fixtureStream"] as? NSNumber)?.intValue {
                // an answer written live, after the history there is
                chat.turn = true
                chat.stream = ""
                stream(of: id, every: max(step, 10))
            } else if long != nil, let kind = listed["fixtureApproval"] as? String {
                // idle, and a moment after it is read the agent asks (`fixtureApprovalAfter` seconds, 2 by default): the approval of a long conversation arrives while it is open
                askLater(of: id, kind, after: Self.seconds(listed["fixtureApprovalAfter"]) ?? 2)
            } else if let work = listed["fixtureWork"] as? String, work.hasPrefix("bg") {
                // the background work (`FixtureConversation.background`): subagents that run are the work of an open turn, and the turn stays open while the session works
                chat.events = FixtureConversation.background(work, now: Self.now())
                chat.turn = listed["state"] as? String == "working"
            } else if let work = listed["fixtureWork"] as? String {
                // the agent's work (`FixtureConversation.work`); `live` goes on in front of whoever reads it
                chat.events = FixtureConversation.work(work, now: Self.now())
                if work == "live" || work == "detaillive" {
                    chat.turn = true
                    play(of: id, work == "live" ? FixtureConversation.live : FixtureConversation.detailLive)
                }
            } else if long != nil || listed["fixtureTour"] != nil {
                // idle
            } else if let kind = listed["fixtureApproval"] as? String {
                chat.turn = true
                chat.pending = FixtureApprovals.id
                chat.events.append(Self.event(chat.events, ["kind": "assistant", "text": "I need your answer before I go on."]))
                chat.events.append(Self.event(chat.events, FixtureApprovals.event(kind)))
            } else if listed["state"] as? String == "working" {
                chat.turn = true
                chat.events.append(Self.event(chat.events, ["kind": "assistant", "text": "I am reading the code first."]))
                endTurn(of: id, after: Self.seconds(listed["fixtureTurn"]) ?? 3)
            } else {
                chat.events.append(Self.event(chat.events, ["kind": "assistant", "text": "Done. Nothing else is open."]))
            }
        }
        if let after = Self.seconds(listed["fixtureDeleteAfter"]) {
            DispatchQueue.global().asyncAfter(deadline: .now() + after) { [self] in
                delete(id)
                told(id)
            }
        }
        return chat
    }

    /// The agent asks `seconds` from now: its words, then the approval of `kind`, and the session waits for the answer.
    private func askLater(of id: String, _ kind: String, after seconds: Double) {
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { [self] in
            let asked = lock.withLock { () -> Bool in
                guard var held = chats[id], held.turn == false else { return false }
                held.events.append(Self.event(held.events, ["kind": "assistant", "text": "I need your answer before I go on."]))
                held.events.append(Self.event(held.events, FixtureApprovals.event(kind)))
                held.turn = true
                held.pending = FixtureApprovals.id
                chats[id] = held
                return true
            }
            if asked {
                update(id, ["state": "waiting_approval", "lastActiveAt": Self.now()])
                told(id)
            }
        }
    }

    /// The answer of a session of `fixtureStream` is written a few characters each `step` ms, and when it is whole it is the agent's message and the turn ends.
    private func stream(of id: String, every step: Int) {
        let text = Array(FixtureConversation.streamed.utf16)
        let chunk = 48
        func tick(_ shown: Int) {
            DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(shown == 0 ? 1_000 : step)) { [self] in
                let next = min(shown + chunk, text.count)
                let done = lock.withLock { () -> Bool in
                    guard var held = chats[id], held.turn else { return true }
                    if next < text.count {
                        held.stream = String(decoding: text[..<next], as: UTF16.self)
                    } else {
                        held.stream = nil
                        held.events.append(Self.event(held.events, ["kind": "assistant", "text": FixtureConversation.streamed]))
                        held.events.append(Self.event(held.events, ["kind": "turn_end", "outcome": "ok", "model": "claude-sonnet-5-5", "usage": ["input_tokens": 1_800, "output_tokens": 900]]))
                        held.turn = false
                    }
                    chats[id] = held
                    return next >= text.count
                }
                if done { update(id, ["state": "idle", "lastActiveAt": Self.now()]) }
                told(id)
                if done == false { tick(next) }
            }
        }
        tick(0)
    }

    /// The steps of a turn come one after the other, each after the time it says; the last one ends the turn.
    private func play(of id: String, _ script: [(after: Double, fields: [String: Any])]) {
        var delay = 1.0
        for (index, step) in script.enumerated() {
            delay += step.after
            DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [self] in
                let live = lock.withLock { () -> Bool in
                    guard var held = chats[id], held.turn else { return false }
                    held.events.append(Self.event(held.events, step.fields))
                    if index == script.count - 1 { held.turn = false }
                    chats[id] = held
                    return true
                }
                if live, index == script.count - 1 { update(id, ["state": "idle", "lastActiveAt": Self.now()]) }
                if live { told(id) }
            }
        }
    }

    /// The turn closes `seconds` from now: the agent answers and the session is idle.
    private func endTurn(of id: String, after seconds: Double, reply: String = "Done. This is the answer of the fixture.") {
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { [self] in
            let ended = lock.withLock { () -> Bool in
                guard var held = chats[id], held.turn else { return false }
                held.events.append(Self.event(held.events, ["kind": "assistant", "text": reply]))
                held.turn = false
                chats[id] = held
                return true
            }
            if ended {
                update(id, ["state": "idle", "lastActiveAt": Self.now()])
                told(id)
            }
        }
    }

    /// The reply to a request of a conversation; nil for any other request.
    func reply(_ command: String, id requested: Int, request: [String: Any]) -> String? {
        guard ["events", "send", "interrupt", "answer", "setOption", "switchAgent", "retryPreparation", "cancelPreparation", "stopTask"].contains(command) else { return nil }
        guard let id = request["sessionId"] as? String, let listed = session(id) else { return FixtureNewSession.refused(requested, "session.unknown", "There is no such session") }
        switch command {
        case "events": return events(requested, id, listed, request)
        case "send": return send(requested, id, listed, request)
        case "stopTask": return stopTask(requested, id, listed, request["taskId"] as? String ?? "")
        case "interrupt":
            let was = lock.withLock { () -> Bool in
                guard var held = chats[id], held.turn else { return false }
                held.turn = false
                held.pending = nil
                chats[id] = held
                return true
            }
            if was {
                update(id, ["state": "idle", "lastActiveAt": Self.now()])
                told(id)
            }
            return FixtureNewSession.line(requested, [String: Any]())
        case "answer": return answer(requested, id, listed, request)
        case "setOption": return setOption(requested, id, listed, request)
        case "switchAgent": return switchAgent(requested, id, listed, request["agent"] as? String ?? "")
        case "retryPreparation": return retry(requested, id)
        default: return cancel(requested, id, listed)
        }
    }

    private func events(_ requested: Int, _ id: String, _ listed: [String: Any], _ request: [String: Any]) -> String {
        let after = request["after"] as? Int ?? 0
        // the 200-step run comes whole in the first read: it is the one to open and scroll, not to page
        let limit = listed["fixtureWork"] as? String == "many" ? Int.max : min(max(request["limit"] as? Int ?? 200, 1), 200)
        let held = lock.withLock { () -> Chat in
            if let held = chats[id] { return held }
            let made = chat(of: id, listed)
            chats[id] = made
            return made
        }
        let eventId = { (event: [String: Any]) in event["id"] as? Int ?? 0 }
        let page: [[String: Any]]
        var more = false
        if let before = request["before"] {
            let older = held.events.filter { eventId($0) < (before as? Int ?? Int.max) }
            page = Array(older.suffix(limit))
            more = older.count > page.count
        } else {
            page = Array(held.events.filter { eventId($0) > after }.prefix(limit))
        }
        let agent = listed["agent"] as? String ?? "claude"
        // what the agent lists depends on the model it runs now, as the host's own list does
        var options = FixtureNewSession.offer(agent, model: held.options["model"])["options"] as? [[String: Any]] ?? []
        for at in options.indices {
            let kept = (options[at]["values"] as? [[String: Any]] ?? []).contains { $0["id"] as? String == held.options[options[at]["id"] as? String ?? ""] }
            if kept, let value = held.options[options[at]["id"] as? String ?? ""] { options[at]["current"] = value }
        }
        var summary: [String: Any] = ["state": listed["state"] as? String ?? "idle", "turn": held.turn || held.preparation != nil, "agent": agent, "live": listed["live"] as? Bool ?? true, "archived": listed["archived"] as? Bool ?? false, "title": listed["title"] as? String ?? ""]
        if let folder = listed["folder"] as? String { summary["folder"] = folder }
        if let parent = listed["parentSessionId"] as? String { summary["parentSessionId"] = parent }
        if let background = listed["background"] { summary["background"] = background }
        if let preparation = held.preparation { summary["preparation"] = preparation }
        var reply: [String: Any] = [
            "events": page, "cursor": page.last.map(eventId) ?? after, "more": more, "dbId": "fixture-db", "streaming": ["id": 1, "from": 0, "text": held.stream ?? ""] as [String: Any],
            "approvals": held.pending.map { [["approvalId": $0]] } ?? [[String: String]](), "options": options, "commands": [Any](), "session": summary,
        ]
        if let progress = held.progress, held.preparation == "running" { reply["progress"] = progress }
        return FixtureNewSession.line(requested, reply)
    }

    /// `stopTask`: a process the session waits for goes from its row and leaves its `process` event, stopped; a subagent that runs says `stopped` in a `task` event; anything else is not running.
    private func stopTask(_ requested: Int, _ id: String, _ listed: [String: Any], _ task: String) -> String {
        let tasks = listed["background"] as? [[String: Any]] ?? []
        if let process = tasks.first(where: { $0["id"] as? String == task }) {
            update(id, ["background": tasks.filter { $0["id"] as? String != task }])
            lock.withLock {
                guard var held = chats[id] else { return }
                let started = process["startedAt"] as? Int ?? Self.now()
                held.events.append(Self.event(held.events, ["kind": "process", "taskId": task, "state": "stopped", "taskType": process["kind"] as? String ?? "local_bash", "text": process["description"] as? String ?? "", "ms": Self.now() - started]))
                chats[id] = held
            }
            told(id)
            return FixtureNewSession.line(requested, [String: Any]())
        }
        let stopped = lock.withLock { () -> Bool in
            guard var held = chats[id], let start = held.events.first(where: { $0["kind"] as? String == "task" && $0["taskId"] as? String == task && $0["state"] as? String == "started" }),
                held.events.contains(where: { $0["kind"] as? String == "task" && $0["taskId"] as? String == task && ["completed", "failed", "stopped"].contains($0["state"] as? String ?? "") }) == false
            else { return false }
            held.events.append(Self.event(held.events, ["kind": "task", "callId": start["callId"] as Any, "taskId": task, "state": "stopped"]))
            chats[id] = held
            return true
        }
        guard stopped else { return FixtureNewSession.refused(requested, "session.task.notRunning", "That task is not running") }
        told(id)
        return FixtureNewSession.line(requested, [String: Any]())
    }

    private func send(_ requested: Int, _ id: String, _ listed: [String: Any], _ request: [String: Any]) -> String {
        let text = request["text"] as? String ?? ""
        if let raw = request["steer"], !(raw is Bool) { return FixtureNewSession.refused(requested, "request.invalid", "invalid request") }
        let steer = request["steer"] as? Bool == true
        if steer {
            if request["command"] != nil { return FixtureNewSession.refused(requested, "session.notSteerable", "This turn cannot be steered right now") }
            enum SteerOutcome { case steered, started, notSteerable }
            let outcome: SteerOutcome = lock.withLock {
                var held = chats[id] ?? chat(of: id, listed)
                guard held.preparation == nil, held.pending == nil, listed["fixtureNotSteerable"] as? Bool != true else { return .notSteerable }
                held.events.append(Self.event(held.events, ["kind": "user", "text": text]))
                if held.turn {
                    chats[id] = held
                    return .steered
                }
                held.turn = true
                chats[id] = held
                return .started
            }
            switch outcome {
            case .notSteerable:
                return FixtureNewSession.refused(requested, "session.notSteerable", "This turn cannot be steered right now")
            case .steered:
                update(id, ["lastActiveAt": Self.now()])
                told(id)
                return FixtureNewSession.line(requested, [String: Any]())
            case .started:
                update(id, ["state": "working", "lastActiveAt": Self.now()])
                told(id)
                endTurn(of: id, after: Self.seconds(listed["fixtureTurn"]) ?? 3)
                return FixtureNewSession.line(requested, [String: Any]())
            }
        }
        let sent = lock.withLock { () -> Bool in
            guard var held = chats[id], held.turn == false, held.preparation == nil else { return false }
            held.events.append(Self.event(held.events, ["kind": "user", "text": text]))
            held.turn = true
            chats[id] = held
            return true
        }
        guard sent else { return FixtureNewSession.refused(requested, "session.busy", "The agent is still answering") }
        update(id, ["state": "working", "lastActiveAt": Self.now()])
        told(id)
        endTurn(of: id, after: Self.seconds(listed["fixtureTurn"]) ?? 3)
        return FixtureNewSession.line(requested, [String: Any]())
    }

    /// The person's choice: the approval is answered, the session works again and its turn ends a moment later. A choice that is not one of the approval's, or an approval that is not waiting, is refused.
    private func answer(_ requested: Int, _ id: String, _ listed: [String: Any], _ request: [String: Any]) -> String {
        let answered = lock.withLock { () -> Bool in
            guard var held = chats[id], let pending = held.pending, request["approvalId"] as? String == pending, let choice = request["choiceId"] as? String,
                let asked = held.events.last(where: { $0["kind"] as? String == "approval" }), (asked["choices"] as? [[String: Any]] ?? []).contains(where: { $0["id"] as? String == choice })
            else { return false }
            var event: [String: Any] = ["kind": "approval_answered", "approvalId": pending, "choiceId": choice]
            if let answers = request["answers"] as? [String: String] { event["answers"] = answers }
            held.events.append(Self.event(held.events, event))
            held.pending = nil
            chats[id] = held
            return true
        }
        guard answered else { return FixtureNewSession.refused(requested, "approval.notPending", "That approval is not waiting any more") }
        update(id, ["state": "working", "lastActiveAt": Self.now()])
        told(id)
        endTurn(of: id, after: 2, reply: "Thanks, I have your answer and I am going on.")
        return FixtureNewSession.line(requested, [String: Any]())
    }

    private func setOption(_ requested: Int, _ id: String, _ listed: [String: Any], _ request: [String: Any]) -> String {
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

    private func switchAgent(_ requested: Int, _ id: String, _ listed: [String: Any], _ agent: String) -> String {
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
    private func retry(_ requested: Int, _ id: String) -> String {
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
    private func cancel(_ requested: Int, _ id: String, _ listed: [String: Any]) -> String {
        guard lock.withLock({ chats[id]?.preparation }) != nil else { return FixtureNewSession.refused(requested, "session.cancel.notPreparing", "This session is not being prepared, so there is nothing to cancel") }
        lock.withLock { chats[id] = nil }
        delete(id)
        let plan: [String: Any] = [
            "workspace": ["kind": "folder", "folder": listed["folder"] as? String ?? "/"] as [String: Any], "agent": listed["agent"] as? String ?? "claude", "text": listed["title"] as? String ?? "", "options": [String: String](),
        ]
        return FixtureNewSession.line(requested, ["plan": plan])
    }
}
