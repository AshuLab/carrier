import Foundation
import Observation

extension ConversationModel {
    public func submit(whileWorking: WhileWorking = .steer) async {
        guard takesMessages else { return }
        var text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isEmpty == false else { return }
        // the project's folder was deleted: nothing is sent, and the quote and the text stay in the box as they are
        if quote != nil, folderGone {
            refusal = .folderGone
            return
        }
        // a message still on its way to the host is as good as a turn that is open
        let waits = busy || waking
        let action = sendButton(sendTurn(whileWorking: whileWorking), written: true).action
        let steers = waits && action == .steer
        let interrupts = waits && action == .interrupt
        if waits, steers == false, let queued, [queued, text].contains(where: { invokedCommand(in: $0, among: shownCommands) != nil }) {
            refusedText = nil
            refusal = .commandQueues
            return
        }
        if waits == false || interrupts || steers { submits += 1 }
        // a reply carries its quote at the start of the message; the line in the box is done with
        if quote != nil {
            text = replyMessage(quote: quote, text: text, among: shownCommands)
            draft = text
            quote = nil
        }
        if steers {
            await steer(text)
        } else if waits {
            queued = queued.map { joinedMessages($0, text) } ?? text
            draft = ""
            clearRefusal()
            if interrupts {
                await stopTurn()
                await poll()
            }
        } else {
            await deliver(text)
        }
    }

    /// A button of an approval card: passes the choice to the host and polls, so the card becomes the line once the host recorded the
    /// answer. A refusal (not pending any more, not one of the choices) is shown in words; the next poll draws what the host says.
    public func answer(_ approvalId: String, choice: String, answers: [String: String]? = nil) async {
        guard pendingApprovals(rows).contains(where: { $0.approvalId == approvalId }), answeringApprovals.insert(approvalId).inserted else { return }
        do {
            try await owner().answer(sessionId, approval: approvalId, choice: choice, answers: answers)
        } catch {
            answeringApprovals.remove(approvalId)
            refusedText = nil
            refusal = report(error, "answer the approval")
            return
        }
        clearRefusal()
        await poll()
    }

    /// Whether the approval was answered and is still among the pending ones: the card waits for the round that reads the answer back (one that was running when the answer went may not have it), and takes no second answer.
    /// It is false once the approval is gone, and when the answer was refused (the card is answerable again), so it never holds a card for good.
    public func isAnswering(_ approvalId: String) -> Bool {
        answeringApprovals.contains(approvalId) && pendingApprovals(rows).contains { $0.approvalId == approvalId }
    }

    public var approvalShown: ApprovalShown? {
        pendingApprovals(rows).first.map { self[answerDraft: $0.approvalId].minimized ? .minimized : .open }
    }

    public func minimizeApproval() {
        guard let card = pendingApprovals(rows).first else { return }
        self[answerDraft: card.approvalId].minimized = true
    }

    public subscript(answerDraft approval: String) -> ApprovalAnswer {
        get { answerDrafts[approval] ?? ApprovalAnswer() }
        set { answerDrafts[approval] = newValue }
    }

    /// Whether another device deleted the session: the host says so (`gone`), or the server's list, read, does not have it any more. A provider run is never in that list, so the list judges only a session the host has answered for and
    /// that is not a run (`parentId` comes with the first answer, and the cache does not hold it): until then a run would read as deleted.
    public func deleted(in list: SessionsList, awaited: Bool = false) -> Bool { gone || (awaited == false && answered && parentId == nil && list.isGone(key)) }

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
        // a closed session cannot change anything: the choice waits for the message that wakes it; before the host has answered the options are not known yet (the cache draws first)
        if options.isEmpty, answered, remembered.contains(where: { $0.id == option && $0.values.contains { $0.id == value } }) {
            wakeOptions[option] = value
            optionRefusal = nil
            return
        }
        do {
            try await owner().setOption(sessionId, option: option, value: value)
        } catch {
            optionRefusal = report(error, "change the option").text
            return
        }
        optionRefusal = nil
        await poll()
    }

    /// Whether the panel offers the other agents: the host can, nothing is answering or being switched, and the session is not archived. The host
    /// says the rest in words (waiting for an approval, preparing, a child).
    public var canSwitchNow: Bool { switchTargets.isEmpty == false && busy == false && switching == false && archived == false }

    /// The session's agent is running and at rest, so an empty list is all it has and not one still on its way.
    public var listsNothing: Bool { answered && live && busy == false }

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
        pendingOfferRefusal = nil
        pendingOfferLoading = pendingAgent != nil
        guard let target = pendingAgent else { return pendingOffer = [] }
        // what the app kept of the agent shows at once; the host is asked meanwhile, since the accounts may offer other models by now
        pendingOffer = offers.offer(target, host: key.host)?.options ?? []
        pendingRefresh = Task {
            do {
                let fresh = try await offers.refresh(target, host: key.host, client: owner())
                if pendingAgent == target { (pendingOffer, pendingOfferLoading) = (fresh.options, false) }
            } catch is CancellationError {
            } catch {
                log("session \(sessionId): could not list what \(target) offers: \(Self.refusal(error).text)")
                if pendingAgent == target { (pendingOfferRefusal, pendingOfferLoading) = (Self.refusal(error).text, false) }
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
        await remake()
        do {
            _ = try await owner().switchAgent(sessionId, to: target)
        } catch {
            // nothing happened: the message and the switch leave the feed, and the text goes back to the box (`deliver`)
            outgoing = nil
            await remake()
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
                try await owner().setOption(sessionId, option: option, value: value)
            } catch {
                optionRefusal = report(error, "change the option").text
                break
            }
        }
        if chosen.isEmpty == false { await poll() }
    }

    /// Continue on the mark of a stopped turn.
    public func continueTurn() async { await deliver("Continue", refill: false, typed: false) }

    /// Fork under an answer: the host makes the new session and the app opens it; this one stays as it was. A refusal is said in words.
    public func fork(at eventId: Int) async {
        // a second click while the first is being asked would make a second fork
        guard forking == false else { return }
        forking = true
        defer { forking = false }
        do {
            let id = try await owner().fork(sessionId, at: eventId)
            clearRefusal()
            onForked?(id)
        } catch {
            refusedText = nil
            refusal = report(error, "fork the session")
        }
    }

    /// The groups again from the events held and what the host said last (`preparationGroups`).
    func remakeGroups() {
        assign(\.groups, preparationGroups(events, preparation: preparation, progress: progress, restoring: restoring, complete: hasOlder == false))
    }

    /// Whether the preparation on screen is a fork's: it sends no first message, and Cancel deletes the session with no draft to go back to.
    public var preparingFork: Bool { preparation != nil && restoring == false && events.contains(where: isForkNotice) }

    /// Try again on a failed preparation: the host repeats the steps that did not finish and the list fills in again.
    public func retryPreparation() async {
        do {
            try await owner().retryPreparation(sessionId)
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
            let plan = try await owner().cancelPreparation(sessionId)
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
        // two taps on Try again are one send
        guard holds.retrying == false else { return }
        holds.retrying = true
        defer { holds.retrying = false }
        // a steer that failed is steered again while its turn runs: the queued one from the queue, where it stayed
        if busy, refusedText == nil, canSendQueuedNow {
            await sendQueuedNow()
        } else if busy, let refusedText, canSteerTurn {
            await steer(refusedText)
        } else if let text = refusedText ?? lastUserText {
            await deliver(text, refill: false, typed: refusedText == nil || refusedTyped)
        }
    }

    /// The first message the draft sent with the plan of this session: it shows as the person's message until the host records it.
    public func show(firstMessage text: String) {
        firstMessage = text
        remakeNow()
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
        assign(\.subagents, scopeKnown ? subagentsList(launched: launched, scope: scopeTask).hiding(cleared) : .empty)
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

    /// The subagent's view from the events.
    func work(_ call: String) -> SubagentWork? {
        let work = subagentWork(in: events, call: call, working: working)
        return work
    }

    /// Stop in the subagent's header: asks the host to stop the open subagent and nothing else. The view shows it stopped when the host's
    /// `stopped` event arrives, not before; a refusal (it ended meanwhile) needs no word, the next poll says how it stands.
    public func stopOpenSubagent() async {
        guard let header = openSubagent?.header, header.canStop, let task = header.taskId else { return }
        do {
            try await owner().stopTask(sessionId, task: task)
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
        putBack(held)
    }

    public var boxIsEmpty: Bool { draft.isEmpty && files.isEmpty && quote == nil }

    public func takeBackQueued() -> Bool {
        guard queued != nil, boxIsEmpty else { return false }
        editQueued()
        return true
    }

    /// Whether Send now on the queued bar can steer the queued message into the running turn:
    /// false when nothing is queued, when the queued message invokes a `/command`, when the host cannot steer, while the session is being prepared, or while an approval waits.
    public var canSendQueuedNow: Bool {
        guard takesMessages, let queued else { return false }
        guard canSteerTurn else { return false }
        guard pendingApprovals(rows).isEmpty else { return false }
        return invokedCommand(in: queued, among: shownCommands) == nil
    }

    /// Steers the running turn with `text` without interrupting it, keeping any already-queued message intact for the end of the turn.
    /// If the host refuses with `session.notSteerable` or `request.invalid`, moves `text` cleanly into `queued` without an error banner.
    @discardableResult
    public func steer(_ text: String) async -> Bool {
        await steer(text, fromQueue: false)
    }

    /// Send now on the queued message: steers a queued non-command message into the running turn without calling `interruptTurn`.
    /// Keeps the message queued without an error banner if the host refuses with `session.notSteerable` or `request.invalid`.
    public func sendQueuedNow() async {
        guard canSendQueuedNow, let held = queued else { return }
        queued = nil
        submits += 1
        await steer(held, fromQueue: true)
    }
}

extension ConversationModel {
    /// Reply on `words` (a selection, or the start of a message): they become the line over the box. With an agent, its tag goes first in the text, so the message hands the words to that agent
    /// (the session's own agent runs it as a provider run, ADR 0089/0099) and what is typed after the tag says what to do with them.
    public func reply(to words: String, asking agent: ChatAgent? = nil) {
        quote = cutQuote(words)
        guard let agent else { return }
        let reference = MessageReference.agent(agent.name, token: referenceToken(name: agent.name, target: agent.name, among: picked))
        picked = picked.filter { $0.token != reference.token } + [reference]
        if holdsChip(reference.token, in: draft) == false { draft = reference.token + " " + draft }
        Task { await ReferenceCatalog.of(key.host).loadOffer(agent.name) }
    }

    /// A click on the quote of a reply: finds the row it was taken from before `rowId`, takes the view there and lights the quoted words up for a moment. Nothing happens when no row before holds them.
    public func jumpToQuote(_ quote: String, from rowId: String) {
        guard let source = quoteSource(of: quote, before: rowId, in: rows) else { return }
        let state = state(ofRow: source)
        let flash = QuoteFlash(quote: quote)
        jumpRow = source
        jumps += 1
        flashing?.cancel()
        flashing = Task {
            // the words are pointed out once the feed has gone there (its glide takes about 0.6 s)
            try? await Task.sleep(for: .milliseconds(650))
            state.flash = flash
            try? await Task.sleep(for: .seconds(3))
            // a later click on the same row has its own flash: this one is only cleared if it is still the one
            if state.flash == flash { state.flash = nil }
        }
    }

    /// The agents Reply offers to ask: those of the session's host that can take a delegation, other than the one the session runs.
    public var agentsToAsk: [ChatAgent] { agentChoices(ReferenceCatalog.of(key.host).agents, query: "").filter { $0.name != agent } }

    /// A message that comes back to the box (the queued one taken back to be edited, one the host refused): its quote is the line over the box again and the text is what is typed.
    /// What is typed already stays under it.
    func putBack(_ message: String) {
        let split = splitQuote(message)
        // a quote already in the box stays; the one that comes back is then left as the message was, its lines in the text
        if quote == nil, let words = split.quote, split.rest.isEmpty == false {
            quote = words
            draft = draft.isEmpty ? split.rest : split.rest + "\n" + draft
        } else {
            draft = draft.isEmpty ? message : message + "\n" + draft
        }
    }
}
