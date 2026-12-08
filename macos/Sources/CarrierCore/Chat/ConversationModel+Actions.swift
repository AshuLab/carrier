import Foundation
import Observation

extension ConversationModel {
    /// Enter or the send button: sends what is typed, or holds it as the queued message while a turn is open (replacing
    /// the one that was held); with only subagents running in the background the host takes it at once. With `.interrupt` the turn is stopped as well: the host answers the stop once the turn has ended, and the
    /// poll that sees the session idle delivers the held message.
    public func submit(whileWorking: WhileWorking = .queue) async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isEmpty == false else { return }
        if busy {
            queued = text
            draft = ""
            clearRefusal()
            if whileWorking == .interrupt {
                await stop()
                await poll()
            }
        } else {
            await deliver(text)
        }
    }

    /// A button of an approval card: passes the choice to the host and polls, so the card becomes the line once the host recorded the
    /// answer. A refusal (not pending any more, not one of the choices) is shown in words; the next poll draws what the host says.
    public func answer(_ approvalId: String, choice: String, answers: [String: String]? = nil) async {
        do {
            try await host.answer(sessionId, approval: approvalId, choice: choice, answers: answers)
        } catch {
            refusedText = nil
            refusal = report(error, "answer the approval")
            return
        }
        clearRefusal()
        await poll()
    }

    /// Chooses a value in the options panel: asks the host and reads the session again, so the pill shows what the host says. A
    /// refusal is kept in words for the panel and nothing changes here.
    public func setOption(_ option: String, _ value: String) async {
        // an agent only picked has not taken over: the choice waits for the switch, and the host still runs the old agent
        if pendingAgent != nil {
            guard switching == false, pendingOffer.contains(where: { $0.id == option && $0.values.contains { $0.id == value } }) else { return }
            pendingOptions[option] = value
            optionRefusal = nil
            return
        }
        // a closed session cannot change anything: the choice waits for the message that wakes it
        if options.isEmpty, loaded, remembered.contains(where: { $0.id == option && $0.values.contains { $0.id == value } }) {
            wakeOptions[option] = value
            optionRefusal = nil
            return
        }
        do {
            try await host.setOption(sessionId, option: option, value: value)
        } catch {
            optionRefusal = report(error, "change the option").text
            return
        }
        optionRefusal = nil
        await poll()
    }

    /// Whether the panel offers the other agents: the host can, nothing is answering or being switched, and the session is not archived. The host
    /// says the rest in words (waiting for an approval, preparing, a child).
    public var canSwitchNow: Bool { canSwitchAgent && busy == false && switching == false && archived == false }

    /// Picks the agent the session changes to with the next message, or the session's own again: nothing is asked of the host here (what was chosen for the
    /// old agent is let go). The host keeps the transcript and folder, and the new agent goes on from a selection of the messages and can read the rest.
    public func chooseAgent(_ name: String) {
        guard canSwitchNow else { return }
        pendingAgent = name == agent ? nil : name
        wakeOptions = [:]
        pendingOptions = [:]
        optionRefusal = nil
        pendingRefresh?.cancel()
        pendingRefresh = nil
        guard let target = pendingAgent else { return pendingOffer = [] }
        // what the app kept of the agent shows at once; the host is asked meanwhile, since the accounts may offer other models by now
        pendingOffer = offers.offer(target)?.options ?? []
        pendingRefresh = Task {
            do {
                let fresh = try await offers.refresh(target, host: host)
                if pendingAgent == target { pendingOffer = fresh.options }
            } catch is CancellationError {
            } catch {
                log("session \(sessionId): could not list what \(target) offers: \(Self.refusal(error).text)")
            }
        }
    }

    /// The switch a picked agent asks for, before its message: a refusal stops the message and says why in words, and the agent stays picked.
    func switchToPendingAgent(message text: String) async throws {
        guard let target = pendingAgent else { return }
        switching = true
        defer { switching = false }
        outgoing = Outgoing(
            text: text, afterId: events.last?.id ?? 0,
            switched: .init(from: agent, to: target, fromModel: options.first { $0.id == "model" }?.current, toModel: pendingModel)
        )
        rows = feed()
        do {
            _ = try await host.switchAgent(sessionId, to: target)
        } catch {
            // nothing happened: the message and the switch leave the feed, and the text goes back to the box (`deliver`)
            outgoing = nil
            rows = feed()
            throw error
        }
        let chosen = pendingOptions
        pendingAgent = nil
        pendingOffer = []
        pendingOptions = [:]
        wakeOptions = [:]
        // the model first, as the others may depend on it; the switch is done and the message goes on: a choice the new agent refuses is said in the panel and does not stop it
        for (option, value) in chosen.sorted(by: { ($0.key == "model" ? "" : $0.key) < ($1.key == "model" ? "" : $1.key) }) {
            do {
                try await host.setOption(sessionId, option: option, value: value)
            } catch {
                optionRefusal = report(error, "change the option").text
                break
            }
        }
        if chosen.isEmpty == false { await poll() }
    }

    /// Continue on the mark of a stopped turn.
    public func continueTurn() async { await deliver("Continue", refill: false) }

    /// Fork under an answer: the host makes the new session and the app opens it; this one stays as it was. A refusal is said in words.
    public func fork(at eventId: Int) async {
        // a second click while the first is being asked would make a second fork
        guard forking == false else { return }
        forking = true
        defer { forking = false }
        do {
            let id = try await host.fork(sessionId, at: eventId)
            clearRefusal()
            onForked?(id)
        } catch {
            refusedText = nil
            refusal = report(error, "fork the session")
        }
    }

    /// Whether the preparation on screen is a fork's: it sends no first message, and Cancel deletes the session with no draft to go back to.
    public var preparingFork: Bool { preparation != nil && restoring == false && events.contains(where: isForkNotice) }

    /// Try again on a failed preparation: the host repeats the steps that did not finish and the list fills in again.
    public func retryPreparation() async {
        do {
            try await host.retryPreparation(sessionId)
        } catch {
            preparationRefusal = report(error, "try the preparation again").text
            return
        }
        preparationRefusal = nil
        await poll()
    }

    /// Cancel while preparing: the host stops the running step and deletes the session, and answers the plan for the draft to take back; nil
    /// when it refused, which is said in words (`preparationRefusal`) and leaves the session as it was, or when the session stays (a worktree
    /// coming back: only its running action stops, and there is no draft to refill), which says nothing. A fork's is deleted and answers nil too.
    public func cancelPreparation() async -> SessionPlan? {
        let fork = preparingFork
        do {
            let plan = try await host.cancelPreparation(sessionId)
            preparationRefusal = nil
            // a cancelled fork is gone: reading it again would only say so
            if plan == nil, fork == false { await poll() }
            return plan
        } catch {
            preparationRefusal = report(error, "cancel the preparation").text
            return nil
        }
    }

    /// Try again on a banner: the refused message again, or the person's last message when the turn failed.
    public func retry() async {
        if let text = refusedText ?? lastUserText { await deliver(text, refill: false) }
    }

    /// The first message the draft sent with the plan of this session: it shows as the person's message until the host records it.
    public func show(firstMessage text: String) {
        firstMessage = text
        rows = feed()
    }

    func feed() -> [FeedRow] {
        let signpost = Signposts.feed.beginInterval("chat feed")
        defer { Signposts.feed.endInterval("chat feed", signpost, "\(self.events.count) events") }
        feedWork += events.count
        let rows = showing(outgoing, in: chatFeed(events, streaming: streaming, pending: pending, working: working))
        guard let firstMessage, events.contains(where: { $0.kind == "user" }) == false else { return rows }
        return [.user(id: "first-message", text: firstMessage)] + rows
    }

    /// The message of a switch and the switch itself in the feed: before the host records them they are drawn from what the person did; once it does, its own
    /// rows take the same ids, so nothing is drawn twice and nothing moves, and the divider's spinner turns back into its arrow where it stands.
    private func showing(_ outgoing: Outgoing?, in rows: [FeedRow]) -> [FeedRow] {
        guard let outgoing else { return rows }
        let recordedSwitch = events.first { $0.id > outgoing.afterId && $0.switched != nil }
        let recordedMessage = events.first { $0.id > outgoing.afterId && $0.kind == "user" }
        var shown = rows.map { row -> FeedRow in
            switch row {
            case .switched(let id, let switched) where id == recordedSwitch.map({ "e\($0.id)" }): .switched(id: "outgoing-switch", switched)
            case .user(let id, let text) where id == recordedMessage.map({ "e\($0.id)" }): .user(id: "outgoing", text: text)
            default: row
            }
        }
        if recordedSwitch == nil { shown.append(.switching(id: "outgoing-switch", outgoing.switched)) }
        if recordedMessage == nil { shown.append(.user(id: "outgoing", text: outgoing.text)) }
        return shown
    }

    /// The model the picked agent will run: what the panel shows for it, the choice made there or what it offers.
    private var pendingModel: String? { shownOptions.first { $0.id == "model" }?.current }

    /// The subagent view the person opened (the call that launched it), nil for the conversation itself.
    public func show(subagent call: String?) {
        openCall = call
        openSubagent = call.flatMap(work)
        rebuildSubagents()
    }

    /// The subagents of the open view: the main agent's in the conversation, those the open subagent launched in its view, less what Clear hid.
    func rebuildSubagents() {
        var list = scopeKnown ? subagentsList(in: events, working: working, scope: scopeTask).hiding(cleared) : .empty
        list.hostStops = hostStops == true
        subagents = list
    }

    /// Clear in the Subagents list: hides the subagents that ended from this view; they come back when the conversation is opened again.
    public func clearFinishedSubagents() {
        cleared.formUnion(subagents.finished.map(\.id))
        rebuildSubagents()
    }

    /// Clear in the Processes list: the same for the processes that ended.
    public func clearEndedProcesses() {
        cleared.formUnion(processesCard?.ended.map(\.id) ?? [])
    }

    /// The subagent's view from the events, its header saying whether the host can stop it.
    func work(_ call: String) -> SubagentWork? {
        var work = subagentWork(in: events, call: call, working: working)
        work?.header.hostStops = hostStops == true
        return work
    }

    /// Stop in the subagent's header: asks the host to stop the open subagent and nothing else. The view shows it stopped when the host's
    /// `stopped` event arrives, not before; a refusal (it ended meanwhile) needs no word, the next poll says how it stands.
    public func stopOpenSubagent() async {
        guard let header = openSubagent?.header, header.canStop, let task = header.taskId else { return }
        do {
            try await host.stopTask(sessionId, task: task)
        } catch {
            _ = report(error, "stop the subagent")
        }
    }

    /// Drops the queued message.
    public func cancelQueued() { queued = nil }

    /// Takes the queued message back into the box to be edited; what is already typed there stays under it.
    public func editQueued() {
        guard let held = queued else { return }
        queued = nil
        draft = draft.isEmpty ? held : held + "\n" + draft
    }

    /// Send now on the queued message: stops the turn, and the poll that sees the agent idle delivers it.
    public func sendQueuedNow() async {
        guard queued != nil else { return }
        await stop()
        await poll()
    }

    /// Stops one of the tasks the agent waits for in the background; the host refuses one that has already ended.
    public func stopTask(_ taskId: String) async {
        do {
            try await host.stopTask(sessionId, task: taskId)
            clearRefusal()
        } catch {
            refusedText = nil
            refusal = report(error, "stop the task")
        }
    }

    /// The Stop all of the Subagents list: each subagent that runs in the view, through `stopTask`, as the header's Stop does one; a refusal means it ended meanwhile.
    public func stopSubagents() async {
        guard hostStops == true else { return }
        for task in subagents.running.compactMap(\.taskId) {
            do {
                try await host.stopTask(sessionId, task: task)
            } catch {
                _ = report(error, "stop the subagent")
            }
        }
    }

    /// The Stop of the processes card's line: each process through `stopTask`, one at a time, and never `interrupt`, which with no turn running would stop
    /// the agent work as well. A refusal is said by `stopTask`, and the first one stays up when a later process stops cleanly; the rest are still asked.
    public func stopProcesses() async {
        var first: Refusal?
        for process in processesCard?.running ?? [] {
            await stopTask(process.id)
            first = first ?? refusal
        }
        if let first {
            refusedText = nil
            refusal = first
        }
    }

    /// The Stop button: ends the turn (with none running, the host stops what the agent waits for in the background), then stops each subagent
    /// still running (only a host that lists `stopTask` can; a refusal means it ended meanwhile); the queued message, if any, goes when the poll
    /// sees the agent idle.
    public func stop() async {
        do {
            try await host.interrupt(sessionId)
            clearRefusal()
        } catch {
            refusedText = nil
            refusal = report(error, "stop the turn")
        }
        guard hostStops == true else { return }
        for task in runningTasks(in: events) {
            do {
                try await host.stopTask(sessionId, task: task)
            } catch {
                _ = report(error, "stop the subagent")
            }
        }
    }
}
