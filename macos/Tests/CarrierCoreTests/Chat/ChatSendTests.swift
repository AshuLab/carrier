import Foundation
import Testing
@testable import CarrierCore

// The box of a conversation, driven by a fake sessions service: send, resume before send, the queue, Stop and the refusals shown.

private let session = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

private func listed(live: Bool) -> SessionRecord {
    let json = """
    {"id":"\(session)","agent":"claude","harness":"claude","folder":"/w","state":"idle","createdAt":0,"lastActiveAt":0,"archived":false,"live":\(live)}
    """
    return try! JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
}

private final class FakeChat: SessionsHost, @unchecked Sendable {
    var live = true
    var state: SessionRecord.State = .idle
    /// Whether the host says a turn is open (it does once set); nil is an older host, whose `working` is the turn.
    var turn: Bool?
    var calls: [String] = []
    var refuse: [String: Error] = [:]
    var events: [ChatEvent] = []
    var pending: Set<String> = []
    /// Whether send and interrupt leave their events in the record, as the host does.
    var records = false
    /// Runs when the host has answered an interrupt.
    var afterInterrupt: (() -> Void)?
    /// Runs in `events` after its reply is built and before it is returned: a poll that is already on its way when something else happens.
    var afterReply: (() async -> Void)?

    func agents() async throws -> [ChatAgent] { [] }
    func open(plan: SessionPlan) async throws -> String { "" }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived: Bool) async throws -> [SessionRecord] { [listed(live: live)] }
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents {
        let page = events.filter { $0.id > after }
        let reply = ChatEvents(events: page, cursor: page.last?.id ?? after, state: state, turn: turn, pending: pending)
        await afterReply?()
        return reply
    }
    private func record(_ kind: String, text: String? = nil, outcome: String? = nil) {
        if records { events.append(ChatEvent(id: events.count + 1, at: events.count, kind: kind, text: text, outcome: outcome)) }
    }
    func resume(_ id: String) async throws {
        calls.append("resume")
        if let error = refuse["resume"] { throw error }
        live = true
    }
    func send(_ id: String, _ text: String) async throws {
        calls.append("send \(text)")
        if let error = refuse["send"] { throw error }
        record("user", text: text)
        state = .working
        if turn != nil { turn = true }
    }
    func interrupt(_ id: String) async throws {
        calls.append("interrupt")
        if let error = refuse["interrupt"] { throw error }
        record("turn_end", outcome: "interrupted")
        state = .idle
        if turn != nil { turn = false }
        afterInterrupt?()
    }
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {
        calls.append("answer \(approval) \(choice)")
        if let error = refuse["answer"] { throw error }
        pending.remove(approval)
        events.append(ChatEvent(id: events.count + 1, at: 0, kind: "approval_answered", approvalId: approval, choiceId: choice))
        state = .working
    }
    func setOption(_ id: String, option: String, value: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func capabilities() async throws -> Set<Capability> { [] }
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
}

@MainActor private func model(_ host: FakeChat, log: @escaping (String) -> Void = { _ in }) -> ConversationModel {
    ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: session), log: log, folderExists: { _ in true })
}

@MainActor @Test func enterSendsTheTrimmedDraftAndEmptiesTheBox() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "  hello\nthere \n"
    await chat.submit()
    #expect(host.calls == ["send hello\nthere"] && chat.draft == "" && chat.busy && chat.refusal == nil)
    chat.draft = "   "
    await chat.submit()
    #expect(host.calls.count == 1)
}

@MainActor @Test func aClosedSessionIsResumedBeforeTheMessageIsSent() async {
    let host = FakeChat()
    host.live = false
    let chat = model(host)
    chat.draft = "pick up"
    await chat.submit()
    #expect(host.calls == ["resume", "send pick up"])
    // a live one is not resumed
    chat.draft = "again"
    host.state = .idle
    await chat.poll()
    await chat.submit()
    #expect(host.calls == ["resume", "send pick up", "send again"])
}

@MainActor @Test func aRefusedResumeIsShownAndTheMessageIsNotSentAndStaysInTheBox() async {
    let host = FakeChat()
    host.live = false
    host.refuse["resume"] = ControlError.remote(.words("The agent's folder is gone"))
    var logged: [String] = []
    let chat = model(host, log: { logged.append($0) })
    chat.draft = "hi"
    await chat.submit()
    #expect(host.calls == ["resume"] && chat.refusal?.text == "The agent's folder is gone" && chat.draft == "hi" && logged.isEmpty)
}

@MainActor @Test func aRefusedSendShowsTheReasonAndKeepsTheText() async {
    let host = FakeChat()
    host.refuse["send"] = ControlError.remote(.words("That message has 70000 characters; the most a message can have is 64000"))
    let chat = model(host)
    chat.draft = "too long"
    await chat.submit()
    #expect(chat.refusal?.text.hasPrefix("That message has 70000") == true && chat.draft == "too long" && chat.busy == false)
    // the next send that works clears it
    host.refuse["send"] = nil
    await chat.submit()
    #expect(chat.refusal == nil && chat.draft == "")
}

@MainActor @Test func aHostThatGoesAwayIsSaidAndLogged() async {
    let host = FakeChat()
    host.refuse["send"] = ControlError.closed
    var logged: [String] = []
    let chat = model(host, log: { logged.append($0) })
    chat.draft = "hi"
    await chat.submit()
    #expect(chat.refusal?.text == "The sessions service is not answering" && chat.draft == "hi" && logged.count == 1)
}

@MainActor @Test func whatIsTypedWhileTheAgentAnswersIsHeldAsOneMessageAndReplacedByTheNext() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    #expect(chat.busy)
    chat.draft = "second"
    await chat.submit()
    #expect(chat.queued == "second" && chat.draft == "")
    chat.draft = "third"
    await chat.submit()
    #expect(chat.queued == "third" && host.calls == ["send first"])
}

private final class UnsentBox: @unchecked Sendable { var kept = Unsent(queued: "hold on") }

@MainActor @Test func aHeldMessageRecoveredFromMemoryIsSentOnceByTheModelThatLoadedIt() async {
    let box = UnsentBox()
    let memory = OptionsMemory(load: { _ in [] }, save: { _, _ in }, loadUnsent: { _ in box.kept }, saveUnsent: { _, new in box.kept = new })
    let host = FakeChat()
    let chat = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: session), log: { _ in }, memory: memory, folderExists: { _ in true })
    #expect(chat.queued == "hold on")
    // the round of a view that went away ends after the new view's model was made: it leaves the message to that model
    let gone = Task { @MainActor in await chat.poll() }
    gone.cancel()
    await gone.value
    #expect(host.calls.isEmpty && chat.queued == "hold on" && box.kept.queued == "hold on")
    await chat.poll()
    #expect(host.calls == ["send hold on"] && chat.queued == nil && box.kept.queued == nil)
}

@MainActor @Test func theQueuedMessageIsSentWhenTheTurnEndsAndNotBefore() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "next"
    await chat.submit()
    await chat.poll()
    #expect(host.calls == ["send first"] && chat.queued == "next")
    host.state = .idle
    await chat.poll()
    #expect(host.calls == ["send first", "send next"] && chat.queued == nil && chat.busy)
}

@MainActor @Test func aQueuedMessageCanBeCancelled() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "never"
    await chat.submit()
    chat.cancelQueued()
    host.state = .idle
    await chat.poll()
    #expect(chat.queued == nil && host.calls == ["send first"])
}

@MainActor @Test func aQueuedMessageTheHostRefusesComesBackToTheBoxWithTheReason() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "next"
    await chat.submit()
    host.state = .idle
    host.refuse["send"] = ControlError.remote(.words("This session is closed"))
    await chat.poll()
    #expect(chat.queued == nil && chat.draft == "next" && chat.refusal?.text == "This session is closed")
}

@MainActor @Test func aWaitingForApprovalSessionIsBusyToo() async {
    let host = FakeChat()
    host.state = .waitingApproval
    let chat = model(host)
    await chat.poll()
    chat.draft = "hold on"
    await chat.submit()
    #expect(chat.busy && chat.queued == "hold on" && host.calls.isEmpty)
}

@MainActor @Test func stopInterruptsAndTheQueuedMessageGoesOnceTheAgentIsIdle() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "instead"
    await chat.submit()
    await chat.stop()
    #expect(host.calls == ["send first", "interrupt"] && chat.refusal == nil)
    await chat.poll()
    #expect(host.calls == ["send first", "interrupt", "send instead"])
}

@MainActor @Test func theQueuedMessageCanBeSentNowOrTakenBackIntoTheBox() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "instead"
    await chat.submit()
    chat.draft = "typing"
    chat.editQueued()
    #expect(chat.queued == nil && chat.draft == "instead\ntyping")
    chat.draft = "instead"
    await chat.submit()
    await chat.sendQueuedNow()
    #expect(host.calls == ["send first", "interrupt", "send instead"] && chat.queued == nil)
}

// MARK: interrupt

@MainActor @Test func withInterruptSendingWhileTheAgentAnswersStopsTheTurnAndThenDeliversTheMessage() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "instead"
    await chat.submit(whileWorking: .interrupt)
    #expect(host.calls == ["send first", "interrupt", "send instead"])
    #expect(chat.queued == nil && chat.draft == "" && chat.busy && chat.refusal == nil)
}

@MainActor @Test func withInterruptAndNothingRunningTheMessageJustGoes() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit(whileWorking: .interrupt)
    #expect(host.calls == ["send first"])
}

@MainActor @Test func withQueueTheMessageIsHeldAndTheTurnIsNotStopped() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit(whileWorking: .queue)
    chat.draft = "later"
    await chat.submit(whileWorking: .queue)
    #expect(host.calls == ["send first"] && chat.queued == "later")
}

@MainActor @Test func theMessageWaitsForTheHostToReportIdleAfterTheStop() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    // the host answered the stop but its list still says working
    host.afterInterrupt = { host.state = .working }
    chat.draft = "instead"
    await chat.submit(whileWorking: .interrupt)
    #expect(host.calls == ["send first", "interrupt"] && chat.queued == "instead")
    host.state = .idle
    await chat.poll()
    #expect(host.calls == ["send first", "interrupt", "send instead"] && chat.queued == nil)
}

@MainActor @Test func aRefusedStopWithInterruptKeepsTheMessageHeldAndSaysWhy() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    host.refuse["interrupt"] = ControlError.remote(.words("This session is closed"))
    chat.draft = "instead"
    await chat.submit(whileWorking: .interrupt)
    #expect(chat.queued == "instead" && chat.refusal?.text == "This session is closed" && host.calls == ["send first", "interrupt"])
}

@MainActor @Test func aLateEndOfTheStoppedTurnDoesNotEndTheNewTurn() async {
    let host = FakeChat()
    host.records = true
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "instead"
    await chat.submit(whileWorking: .interrupt)
    #expect(chat.busy)
    // a poll that left before the new turn started: it read the stopped turn's idle and its turn_end, and answers now
    host.state = .idle
    host.afterReply = { [unowned host] in
        host.afterReply = nil
        host.state = .working
        chat.draft = "and then"
        await chat.submit(whileWorking: .interrupt)
    }
    await chat.poll()
    #expect(chat.busy && chat.queued == nil)
    host.state = .working
    await chat.poll()
    #expect(chat.busy)
    #expect(host.calls.filter { $0.hasPrefix("send") } == ["send first", "send instead", "send and then"])
}

@MainActor @Test func theConversationShowsTheStoppedTurnAndThenTheNewMessage() async {
    let host = FakeChat()
    host.records = true
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "instead"
    await chat.submit(whileWorking: .interrupt)
    await chat.poll()
    #expect(chat.rows.map(\.id) == ["e1", "e2", "e2-stopped", "e3"])
    if case .stopped = chat.rows[2], case .user(_, let text) = chat.rows[3] { #expect(text == "instead") } else { Issue.record("rows: \(chat.rows)") }
}

@MainActor @Test func aRefusedStopIsShown() async {
    let host = FakeChat()
    host.refuse["interrupt"] = ControlError.remote(.words("This session is closed"))
    let chat = model(host)
    await chat.stop()
    #expect(chat.refusal?.text == "This session is closed")
}

@MainActor @Test func aSecondMessageRightAfterASendIsQueuedWithoutWaitingForAPoll() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "go"
    await chat.submit()
    chat.draft = "also"
    await chat.submit()
    #expect(chat.queued == "also" && host.calls == ["send go"])
}

// MARK: approvals

private let asked = ChatEvent(
    id: 1, at: 0, kind: "approval", tool: "Bash", arg: "pnpm test webhook", approvalId: "p",
    choices: [.init(id: "allow", label: "Allow", allow: true), .init(id: "deny", label: "Decline", allow: false)]
)

@MainActor @Test func anApprovalPendingWhenTheSessionOpensIsACardAndChoosingItSendsTheAnswerAndTurnsItIntoALine() async {
    let host = FakeChat()
    host.events = [asked]
    host.pending = ["p"]
    host.state = .waitingApproval
    let chat = model(host)
    await chat.poll()
    guard case .approval(_, let card)? = chat.rows.last else {
        Issue.record("not a card")
        return
    }
    #expect(card.approvalId == "p" && chat.busy)
    await chat.answer("p", choice: "deny")
    #expect(host.calls == ["answer p deny"] && chat.refusal == nil)
    #expect(chat.rows == [.decided(id: "e1", text: "Declined Bash pnpm test webhook · Decline · by you", allow: false)])
}

@MainActor @Test func aRefusedAnswerIsShownInWordsAndTheCardStaysUntilTheHostSaysOtherwise() async {
    let host = FakeChat()
    host.events = [asked]
    host.pending = ["p"]
    let chat = model(host)
    await chat.poll()
    host.refuse["answer"] = ControlError.remote(.words("That approval is not pending: it is unknown or was already answered"))
    await chat.answer("p", choice: "allow")
    #expect(chat.refusal?.text == "That approval is not pending: it is unknown or was already answered")
    guard case .approval? = chat.rows.last else {
        Issue.record("the card went")
        return
    }
    // a later answer that works clears the words
    host.refuse["answer"] = nil
    await chat.answer("p", choice: "allow")
    #expect(chat.refusal == nil)
}

@MainActor @Test func anApprovalThatStopsBeingPendingWithoutAnAnswerLeavesTheCardOnTheNextPoll() async {
    let host = FakeChat()
    host.events = [asked]
    host.pending = ["p"]
    let chat = model(host)
    await chat.poll()
    host.pending = []
    await chat.poll()
    #expect(chat.rows == [.line(id: "e1", text: "Bash pnpm test webhook · no longer waiting for an answer")])
}

// MARK: the real client

@Test func theClientSendsTheTextInsideAJSONStringAndResumesAndInterruptsByTheSessionId() async throws {
    var lines: [String] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":1,\"pid\":1,\"startedAt\":0,\"version\":\"x\",\"capabilities\":[\"resume\",\"send\",\"interrupt\",\"answer\"]}\n")
        guard let line = connection.readLine(), let id = (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["id"] as? Int else { return }
        lines.append(line)
        connection.send("{\"id\":\(id),\"ok\":true,\"data\":{}}\n")
    }
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.path })
    try await host.send(session, "say \"hi\"\n\"},\"cmd\":\"stop")
    let sent = try #require(lines.first.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] })
    #expect(sent["cmd"] as? String == "send" && sent["sessionId"] as? String == session && sent["text"] as? String == "say \"hi\"\n\"},\"cmd\":\"stop")
    try await host.resume(session)
    try await host.interrupt(session)
    try await host.answer(session, approval: "a\"1", choice: "allow\n")
    try await host.answer(session, approval: "q1", choice: "allow", answers: ["Which \"one\"?": "A, B"])
    let all = lines.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    #expect(all.map { $0["cmd"] as? String } == ["send", "resume", "interrupt", "answer", "answer"])
    #expect(all[3]["sessionId"] as? String == session && all[3]["approvalId"] as? String == "a\"1" && all[3]["choiceId"] as? String == "allow\n")
    // `answers` goes on the wire only when there are some
    #expect(all[3]["answers"] == nil && all[4]["answers"] as? [String: String] == ["Which \"one\"?": "A, B"])
    await #expect(throws: ControlError.remote(.sessionIdInvalid)) { try await host.send("../x", "hi") }
}

// MARK: subagents running with no turn open

private func runningSubagent() -> [ChatEvent] {
    [
        ChatEvent(id: 1, at: 1, kind: "user", text: "go"),
        ChatEvent(id: 2, at: 2, kind: "tool_start", callId: "a1", tool: "Agent", arg: "{}"),
        ChatEvent(id: 3, at: 3, kind: "task", text: "Check tests", callId: "a1", taskId: "t-a1", state: "started", agentType: "Explore"),
        ChatEvent(id: 4, at: 4, kind: "assistant", text: "Waiting on it."),
        ChatEvent(id: 5, at: 5, kind: "turn_end", outcome: "ok"),
    ]
}

@MainActor @Test func aMessageWhileOnlySubagentsRunIsDeliveredAtOnceAndNotQueued() async {
    let host = FakeChat()
    (host.state, host.turn, host.events) = (.working, false, runningSubagent())
    let chat = model(host)
    await chat.poll()
    #expect(chat.busy == false && chat.working)
    chat.draft = "meanwhile"
    await chat.submit()
    #expect(host.calls == ["send meanwhile"] && chat.queued == nil && chat.draft == "" && chat.busy)
    // the host opened the turn: the next message waits for it
    await chat.poll()
    chat.draft = "later"
    await chat.submit()
    #expect(host.calls == ["send meanwhile"] && chat.queued == "later")
}

@MainActor @Test func whileATurnIsOpenAMessageIsQueuedEvenIfSubagentsRun() async {
    let host = FakeChat()
    (host.state, host.turn, host.events) = (.working, true, runningSubagent())
    let chat = model(host)
    await chat.poll()
    chat.draft = "wait"
    await chat.submit()
    #expect(chat.busy && chat.queued == "wait" && host.calls.isEmpty)
    // the turn ends while the subagent goes on: the held message goes at once
    host.turn = false
    await chat.poll()
    #expect(host.calls == ["send wait"] && chat.queued == nil)
}

@MainActor @Test func interruptingAnOpenTurnStillStopsItBeforeTheMessageGoesWhenTheHostSaysTurn() async {
    let host = FakeChat()
    host.turn = false
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "instead"
    await chat.submit(whileWorking: .interrupt)
    #expect(host.calls == ["send first", "interrupt", "send instead"] && chat.queued == nil && chat.busy)
}

@MainActor @Test func aSubagentStaysRunningWhileNoTurnIsOpen() async {
    let host = FakeChat()
    (host.state, host.turn, host.events) = (.working, false, runningSubagent())
    let chat = model(host)
    await chat.poll()
    #expect(chat.busy == false && chat.subagents.counts == BackgroundCounts(running: 1, finished: 0))
    // with the session idle the same subagent is shown stopped
    host.state = .idle
    host.turn = false
    await chat.poll()
    #expect(chat.working == false && chat.subagents.counts == BackgroundCounts(running: 0, finished: 1))
}

@MainActor @Test func anOlderHostThatDoesNotSayTurnKeepsWorkingAsBusy() async {
    let host = FakeChat()
    (host.state, host.events) = (.working, runningSubagent())
    let chat = model(host)
    await chat.poll()
    #expect(chat.busy && chat.working)
    chat.draft = "hold on"
    await chat.submit()
    #expect(chat.queued == "hold on" && host.calls.isEmpty)
}

@MainActor @Test func aSessionWaitingForAnApprovalIsBusyWhateverTurnSays() async {
    let host = FakeChat()
    (host.state, host.turn) = (.waitingApproval, false)
    let chat = model(host)
    await chat.poll()
    #expect(chat.busy && chat.working)
}
