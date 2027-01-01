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
    /// Runs in `send` before the host answers: a second tap can come while the first send is on its way.
    var beforeSend: (() async -> Void)?
    /// Whether an answer leaves the approval pending in the record, as a round that was already reading when it came does.
    var staleAnswers = false
    /// Runs in `events` after its reply is built and before it is returned: a poll that is already on its way when something else happens.
    var afterReply: (() async -> Void)?

    /// Whether the host advertises `steer: true` in its offers.
    var steers = true
    var heldOffers: HostOffers? { HostOffers(rev: "r", steers: steers) }

    func agents() async throws -> [ChatAgent] { [] }
    func offers() async throws -> HostOffers { HostOffers(rev: "r", steers: steers) }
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
        await beforeSend?()
        if let error = refuse["send"] { throw error }
        record("user", text: text)
        state = .working
        if turn != nil { turn = true }
    }
    func send(_ id: String, _ text: String, command: String?, references: [MessageReference], steer: Bool) async throws {
        guard steer else { return try await send(id, text) }
        calls.append("steer \(text)")
        await beforeSend?()
        if let error = refuse["steer"] ?? refuse["send"] { throw error }
        record("user", text: text)
        state = .working
        if turn != nil { turn = true }
    }
    /// What the person talked over, as each message that was taken said it.
    var unheard: [String?] = []
    func send(_ id: String, _ text: String, command: String?, references: [MessageReference], steer: Bool, unheard: String?) async throws {
        try await send(id, text, command: command, references: references, steer: steer)
        self.unheard.append(unheard)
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
        if staleAnswers { return }
        pending.remove(approval)
        events.append(ChatEvent(id: events.count + 1, at: 0, kind: "approval_answered", approvalId: approval, choiceId: choice))
        state = .working
    }
    func stopTask(_ id: String, task: String) async throws { calls.append("stopTask \(task)") }
    func setOption(_ id: String, option: String, value: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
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

@MainActor @Test func whatThePersonTalkedOverGoesOnceWithTheirWordsAlsoWhenTheyWaitInTheQueue() async {
    let host = FakeChat()
    let chat = model(host)
    await chat.say("go", naming: [], unheard: "It is done.")
    host.refuse["steer"] = ControlError.remote(Refusal(code: "session.notSteerable", text: "cannot steer"))
    await chat.say("wait", naming: [], unheard: "And then")
    #expect(chat.queued == "wait" && host.unheard == ["It is done."])
    host.state = .idle
    await chat.poll()
    #expect(chat.queued == nil && host.unheard == ["It is done.", "And then"])
    host.state = .idle
    await chat.poll()
    await chat.say("thanks", naming: [])
    #expect(host.unheard == ["It is done.", "And then", nil])
}

@MainActor @Test func whatThePersonTalkedOverNeverGoesWithOtherWords() async {
    let host = FakeChat()
    let chat = model(host)
    host.refuse["send"] = ControlError.remote(.words("no"))
    await chat.say("yes", naming: [], unheard: "It is done.")
    host.refuse["send"] = nil
    chat.draft = "typed"
    await chat.submit()
    #expect(host.unheard == [nil])
    host.state = .idle
    await chat.poll()
    await chat.say("yes, go on", naming: [])
    #expect(host.unheard == [nil, nil])
    // one that was on its way when they talked over the next sentence leaves it for its own words
    host.beforeSend = { chat.unheard = ("And then", "wait") }
    await chat.say("first", naming: [])
    #expect(host.unheard.last == .some(nil) && chat.unheard?.sentence == "And then")
}

private final class UnsentBox: @unchecked Sendable { var kept = Unsent(queued: "hold on") }

@MainActor @Test func aQueuedMessageTheHostRefusesComesBackToTheBoxWithTheReason() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "next"
    await chat.submit(whileWorking: .queue)
    host.state = .idle
    host.refuse["send"] = ControlError.remote(.words("This session is closed"))
    await chat.poll()
    #expect(chat.queued == nil && chat.draft == "next" && chat.refusal?.text == "This session is closed")
}

@MainActor @Test func theQueuedMessageCanBeSentNowOrTakenBackIntoTheBox() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "instead"
    await chat.submit(whileWorking: .queue)
    chat.draft = "typing"
    chat.editQueued()
    #expect(chat.queued == nil && chat.draft == "instead\ntyping")
    chat.draft = "instead"
    await chat.submit(whileWorking: .queue)
    await chat.sendQueuedNow()
    #expect(host.calls == ["send first", "steer instead"] && chat.queued == nil)
}

@MainActor @Test func upTakesTheQueuedMessageBackOnlyIntoAnEmptyBox() async {
    let chat = model(FakeChat())
    chat.draft = "first"
    await chat.submit()
    #expect(chat.takeBackQueued() == false)
    let submits = chat.submits
    chat.draft = "instead"
    await chat.submit(whileWorking: .queue)
    #expect(chat.submits == submits)
    chat.draft = "typing"
    #expect(chat.takeBackQueued() == false && chat.queued == "instead")
    chat.draft = ""
    #expect(chat.takeBackQueued() && chat.queued == nil && chat.draft == "instead")
}

@MainActor @Test func aSecondMessageQueuedGoesUnderTheFirstAndBothAreSentOnce() async {
    for now in [false, true] {
        let host = FakeChat()
        let chat = model(host)
        chat.draft = "first"
        await chat.submit()
        chat.draft = "one"
        await chat.submit(whileWorking: .queue)
        chat.draft = "two"
        await chat.submit(whileWorking: now ? .interrupt : .queue)
        if now == false {
            #expect(chat.queued == "one\n\ntwo" && chat.draft == "")
            await chat.sendQueuedNow()
            #expect(host.calls == ["send first", "steer one\n\ntwo"] && chat.queued == nil)
        } else {
            #expect(host.calls == ["send first", "interrupt", "send one\n\ntwo"] && chat.queued == nil)
        }
    }
}

@MainActor @Test func aCommandDoesNotWaitWithAnotherMessageAndStaysInTheBox() async {
    for (held, next) in [("/compact", "also run the tests"), ("fix the bug", "/compact")] {
        let host = FakeChat()
        let chat = model(host)
        chat.rememberedCommands = [ChatCommand(id: "compact", name: "compact", description: "", kind: .command)]
        chat.draft = "first"
        await chat.submit()
        chat.draft = held
        await chat.submit(whileWorking: .queue)
        chat.draft = next
        await chat.submit(whileWorking: .interrupt)
        #expect(chat.queued == held && chat.draft == next && chat.refusal == .commandQueues && host.calls == ["send first"])
    }
}

@MainActor @Test func twoQueuedMessagesTheHostRefusesComeBackToTheBoxTogether() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "one"
    await chat.submit(whileWorking: .queue)
    chat.draft = "two"
    await chat.submit(whileWorking: .queue)
    host.state = .idle
    host.refuse["send"] = ControlError.remote(.words("This session is closed"))
    await chat.poll()
    #expect(chat.queued == nil && chat.draft == "one\n\ntwo")
}

@Test func joinedMessagesKeepOneBlockOfFilesAtTheEnd() {
    let first = "one\n\nAttached files:\n- /w/a.md"
    #expect(joinedMessages(first, "two") == "one\n\ntwo\n\nAttached files:\n- /w/a.md")
    let both = splitAttachments(joinedMessages(first, "Attached files:\n- /w/b/"))
    #expect(both.text == "one" && both.paths == ["/w/a.md", "/w/b/"])
}

@MainActor @Test func stopIsOfferedForAgentWorkWithNoTurnRunning() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let chat = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "9b8c7d6e-5f4a-4b3c-8d2e-1f0a9b8c7d07"))
    #expect(chat.showsStop == false)
    await chat.poll()
    #expect(chat.busy == false && chat.showsStop)
}

// MARK: interrupt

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

@MainActor @Test func interruptOnSendAndSendNowStopNoSubagentAndStopStillDoes() async {
    let host = FakeChat()
    host.events = runningSubagent()
    let chat = model(host)
    await chat.poll()
    chat.draft = "first"
    await chat.submit()
    chat.draft = "instead"
    await chat.submit(whileWorking: .interrupt)
    chat.draft = "again"
    await chat.submit(whileWorking: .queue)
    chat.draft = "and this"
    await chat.submit(whileWorking: .queue)
    await chat.sendQueuedNow()
    #expect(host.calls.contains { $0.hasPrefix("stopTask") } == false && host.calls.filter { $0 == "interrupt" }.count == 1 && host.calls.contains("steer again\n\nand this"))
    await chat.stop()
    #expect(host.calls.contains("stopTask t-a1"))
}

@MainActor @Test func sendNowOnATurnThatJustEndedKeepsTheBackgroundWorkOfTheFixtureHostAndStopEndsIt() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let chat = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "9b8c7d6e-5f4a-4b3c-8d2e-1f0a9b8c7d07"))
    await chat.poll()
    let waited = chat.background
    #expect(waited.isEmpty == false)
    chat.queued = "next"
    await chat.sendQueuedNow()
    await chat.poll()
    #expect(chat.background == waited && chat.queued == nil && server.sessionsRequests["send"] == 1 && server.sessionsSteers == 1 && server.sessionsRequests["interrupt"] == nil && server.sessionsRequests["stopTask"] == nil)
    await chat.stop()
    await chat.poll()
    #expect(chat.background.isEmpty)
}

@Test(arguments: [("request.invalid", 2), ("session.switching", 1)])
func interruptTurnIsSentAgainOnlyWhenTheHostDoesNotKnowTheField(code: String, sent: Int) async throws {
    var interrupts = 0
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":3,\"pid\":1,\"startedAt\":0,\"version\":\"x\"}\n")
        while let line = connection.readLine(), let request = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], let id = request["id"] as? Int {
            if request["cmd"] as? String == "offers" {
                connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"rev\":\"r\",\"keepBackground\":true,\"agents\":[],\"accounts\":[]}}\n")
            } else {
                interrupts += 1
                connection.send("{\"id\":\(id),\"ok\":false,\"error\":\"no\",\"code\":\"\(code)\",\"params\":{}}\n")
            }
        }
    }
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.path })
    _ = try await host.offers()
    await #expect(throws: ControlError.self) { try await host.interruptTurn("9b8c7d6e-5f4a-4b3c-8d2e-1f0a9b8c7d07") }
    #expect(interrupts == sent)
}

@Test(arguments: [(true, true), (false, true), (true, false), (false, false)])
func interruptTurnAsksWhatTheHeldOffersSayAndNothingBefore(takesIt: Bool, offersHeld: Bool) async throws {
    let url = testPaths().fixtures.appendingPathComponent("chat-interrupt.json")
    let golden = try #require((JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])?["request"] as? [String: Any])
    let kept = try #require(golden["keepBackground"] as? Bool)
    var asked: [String] = []
    var interrupts: [Bool?] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":3,\"pid\":1,\"startedAt\":0,\"version\":\"x\"}\n")
        while let line = connection.readLine(), let request = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], let id = request["id"] as? Int {
            let command = request["cmd"] as? String ?? ""
            asked.append(command)
            if command == "interrupt" { interrupts.append(request["keepBackground"] as? Bool) }
            if command == "interrupt", takesIt == false, request["keepBackground"] != nil {
                connection.send("{\"id\":\(id),\"ok\":false,\"error\":\"invalid request\",\"code\":\"request.invalid\",\"params\":{}}\n")
            } else {
                let data = command == "offers" ? "{\"rev\":\"r\",\(takesIt ? "\"keepBackground\":true," : "")\"agents\":[],\"accounts\":[]}" : "{}"
                connection.send("{\"id\":\(id),\"ok\":true,\"data\":\(data)}\n")
            }
        }
    }
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.path })
    if offersHeld { _ = try await host.offers() }
    try await host.interruptTurn(session)
    let sent: [Bool?] = takesIt ? [kept] : (offersHeld ? [nil] : [kept, nil])
    #expect(interrupts == sent)
    #expect(asked.filter { $0 == "offers" }.count == (offersHeld ? 1 : 0))
    try await host.interrupt(session)
    #expect(interrupts == sent + [nil])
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

@MainActor @Test func anApprovalAnsweredStaysAnsweringWhileItIsStillPendingAndNotWhenItIsGoneOrTheAnswerWasRefused() async {
    let host = FakeChat()
    host.events = [asked]
    host.pending = ["p"]
    host.state = .waitingApproval
    let chat = model(host)
    await chat.poll()
    #expect(chat.isAnswering("p") == false)
    // the answer went but the rows still have the card (a round that was running did not read it back)
    host.staleAnswers = true
    await chat.answer("p", choice: "allow")
    #expect(host.calls == ["answer p allow"] && pendingApprovals(chat.rows).count == 1 && chat.isAnswering("p"))
    await chat.answer("p", choice: "deny")
    #expect(host.calls == ["answer p allow"])
    // the host records it: the next round has no card, and nothing is waiting any more
    host.staleAnswers = false
    host.pending = []
    await chat.poll()
    #expect(pendingApprovals(chat.rows).isEmpty && chat.isAnswering("p") == false)
    await chat.answer("p", choice: "deny")
    #expect(host.calls == ["answer p allow"] && chat.refusal == nil)
    // a refused answer leaves the card answerable again
    let again = model(host)
    host.events = [asked]
    host.pending = ["p"]
    await again.poll()
    host.refuse["answer"] = ControlError.remote(.words("not pending"))
    await again.answer("p", choice: "allow")
    #expect(pendingApprovals(again.rows).count == 1 && again.isAnswering("p") == false)
}

@MainActor @Test func twoTapsOnTryAgainSendTheRefusedMessageOnce() async {
    let host = FakeChat()
    let chat = model(host)
    host.refuse["send"] = ControlError.remote(.words("This session is closed"))
    chat.draft = "hello"
    await chat.submit()
    #expect(chat.refusedText == "hello")
    host.refuse["send"] = nil
    host.beforeSend = { try? await Task.sleep(for: .milliseconds(50)) }
    async let first: Void = chat.retry()
    async let second: Void = chat.retry()
    _ = await (first, second)
    #expect(host.calls == ["send hello", "send hello"] && chat.refusal == nil)
    // once it is done a later Try again works as before
    chat.refusedText = "hello"
    await chat.retry()
    #expect(host.calls.count == 3)
}

// MARK: the real client

@Test func theClientSendsTheTextInsideAJSONStringAndResumesAndInterruptsByTheSessionId() async throws {
    var lines: [String] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":3,\"pid\":1,\"startedAt\":0,\"version\":\"x\"}\n")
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


@MainActor @Test func theCardMinimizesAndStaysSoAndTheNextApprovalArrivesOpen() async {
    let host = FakeChat()
    host.events = [asked]
    host.pending = ["p"]
    host.state = .waitingApproval
    let chat = model(host)
    #expect(chat.approvalShown == nil)
    await chat.poll()
    #expect(chat.approvalShown == .open)
    chat.minimizeApproval()
    await chat.poll()
    #expect(chat.approvalShown == .minimized && chat[answerDraft: "p"].minimized)
    #expect(chat[answerDraft: "another"].minimized == false)
    #expect(host.calls == [])
}

// MARK: steering

@MainActor @Test func steerSendsWithoutInterruptingShowsOutgoingUntilRecordedAndKeepsQueuedMessageIntact() async {
    let host = FakeChat()
    host.records = true
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "after turn"
    await chat.submit(whileWorking: .queue)
    #expect(chat.queued == "after turn" && chat.busy)

    // stop auto-recording for the steer so outgoing stays visible until the host records the user event
    host.records = false
    var sawOutgoingDuringSend = false
    host.beforeSend = { [chat] in
        await MainActor.run {
            sawOutgoingDuringSend = chat.rows.contains(.user(id: "outgoing", text: "focus on tests"))
        }
    }
    chat.draft = "focus on tests"
    await chat.steer("focus on tests")
    #expect(sawOutgoingDuringSend)
    #expect(host.calls == ["send first", "steer focus on tests"])
    #expect(chat.draft == "" && chat.queued == "after turn" && chat.refusal == nil && chat.busy)
    #expect(chat.rows.contains(.user(id: "outgoing", text: "focus on tests")))

    // once the host records the user event, the synthetic outgoing row gives way to the host's event
    host.events.append(ChatEvent(id: host.events.count + 1, at: 2, kind: "user", text: "focus on tests"))
    await chat.poll()
    #expect(chat.rows.contains(.user(id: "outgoing", text: "focus on tests")) == false)
    #expect(chat.rows.filter { if case .user(_, let text) = $0 { text == "focus on tests" } else { false } }.count == 1)
    #expect(chat.queued == "after turn")

    // when the turn ends, the previously queued message is delivered
    host.records = true
    host.state = .idle
    await chat.poll()
    #expect(chat.queued == nil && host.calls == ["send first", "steer focus on tests", "send after turn"])
}

@MainActor @Test(arguments: ["session.notSteerable", "request.invalid"])
func steerMovesTextIntoQueuedWithoutErrorBannerWhenHostRefuses(code: String) async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    host.refuse["steer"] = ControlError.remote(Refusal(code: code, text: "cannot steer"))

    chat.draft = "change plan"
    await chat.steer("change plan")
    #expect(chat.queued == "change plan" && chat.draft == "" && chat.outgoing == nil && chat.refusal == nil && chat.refusedText == nil)
    #expect(host.calls == ["send first", "steer change plan"])

    // a second refused steer joins with the already-queued message
    chat.draft = "also check lint"
    await chat.steer("also check lint")
    #expect(chat.queued == "change plan\n\nalso check lint" && chat.draft == "" && chat.refusal == nil)
    #expect(host.calls.contains("interrupt") == false)
}

@MainActor @Test(arguments: ["session.notSteerable", "request.invalid"])
func sendQueuedNowKeepsMessageQueuedWithoutErrorBannerWhenHostRefuses(code: String) async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.draft = "instead"
    await chat.submit(whileWorking: .queue)
    host.refuse["steer"] = ControlError.remote(Refusal(code: code, text: "cannot steer"))

    await chat.sendQueuedNow()
    #expect(chat.queued == "instead" && chat.outgoing == nil && chat.refusal == nil && chat.refusedText == nil)
    #expect(host.calls == ["send first", "steer instead"])
}

@MainActor @Test func canSendQueuedNowRejectsEmptyQueueCommandsOlderHostsAndPendingApprovals() async {
    let host = FakeChat()
    let chat = model(host)
    chat.rememberedCommands = [ChatCommand(id: "compact", name: "compact", description: "", kind: .command)]
    chat.draft = "first"
    await chat.submit()
    #expect(chat.canSendQueuedNow == false)

    // normal queued message on a steerable host
    chat.draft = "focus on tests"
    await chat.submit(whileWorking: .queue)
    #expect(chat.canSendQueuedNow)

    // older host that does not advertise steer
    host.steers = false
    #expect(chat.canSteerHost == false && chat.canSendQueuedNow == false)
    await chat.sendQueuedNow()
    #expect(chat.queued == "focus on tests" && host.calls == ["send first"])
    host.steers = true
    #expect(chat.canSendQueuedNow)

    // queued /command cannot use Send now
    chat.cancelQueued()
    chat.draft = "/compact"
    await chat.submit()
    #expect(chat.queued == "/compact" && chat.canSendQueuedNow == false)
    await chat.sendQueuedNow()
    #expect(chat.queued == "/compact" && host.calls == ["send first"])

    // pending approval disables Send now even for a plain message
    chat.cancelQueued()
    host.events = [asked]
    host.pending = ["p"]
    host.state = .waitingApproval
    await chat.poll()
    chat.queued = "wait a second"
    #expect(chat.canSendQueuedNow == false)
    await chat.sendQueuedNow()
    #expect(chat.queued == "wait a second" && host.calls == ["send first"])
}

@MainActor @Test func conversationModelSteersAndFallsBackAgainstTheFixtureServer() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let chat = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "a1000000-0000-4000-8000-000000000001"), folderExists: { _ in true })
    await chat.poll()
    #expect(host.heldOffers?.steers == true && chat.canSteerHost)

    // start a running turn on the fixture session (`fixtureWorksOnSend: true`)
    chat.draft = "start work"
    await chat.submit()
    #expect(chat.busy && server.sessionsRequests["send"] == 1 && server.sessionsSteers == 0)

    // steer mid-turn: records the user event, stays busy, never calls interrupt
    await chat.steer("focus on tests")
    #expect(chat.busy && server.sessionsSteers == 1 && server.sessionsRequests["interrupt"] == nil && chat.refusal == nil)
    #expect(chat.rows.contains { if case .user(_, let text) = $0 { text == "focus on tests" } else { false } })

    // host refuses steer with session.notSteerable -> moves to queued with no error banner
    server.setSteerRefusal("session.notSteerable")
    await chat.steer("also check docs")
    #expect(chat.queued == "also check docs" && chat.refusal == nil && server.sessionsRequests["interrupt"] == nil)

    // Send now steers the queued message once steering is allowed again
    server.setSteerRefusal(nil)
    #expect(chat.canSendQueuedNow)
    await chat.sendQueuedNow()
    #expect(chat.queued == nil && chat.busy && server.sessionsRequests["interrupt"] == nil)
    #expect(chat.rows.contains { if case .user(_, let text) = $0 { text == "also check docs" } else { false } })

    // Send now keeps the queued message on request.invalid without showing an error banner
    server.setSteerRefusal("request.invalid")
    chat.queued = "one more check"
    await chat.sendQueuedNow()
    #expect(chat.queued == "one more check" && chat.refusal == nil && server.sessionsRequests["interrupt"] == nil)
}

@MainActor @Test func sessionsClientEncodesSteerOnTheWireAndConversationModelHandlesAnOlderHost() async throws {
    let url = testPaths().fixtures.appendingPathComponent("chat-send-steer.json")
    let golden = try #require((JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])?["request"] as? [String: Any])
    var sentRequests: [[String: Any]] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":3,\"pid\":1,\"startedAt\":0,\"version\":\"x\"}\n")
        while let line = connection.readLine(), let request = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], let id = request["id"] as? Int {
            let cmd = request["cmd"] as? String ?? ""
            if cmd == "send" {
                sentRequests.append(request)
                if request["steer"] != nil {
                    connection.send("{\"id\":\(id),\"ok\":false,\"error\":\"invalid request\",\"code\":\"request.invalid\",\"params\":{}}\n")
                } else {
                    connection.send("{\"id\":\(id),\"ok\":true,\"data\":{}}\n")
                }
            } else if cmd == "offers" {
                // older host omits `steer`
                connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"rev\":\"old\",\"agents\":[],\"accounts\":[]}}\n")
            } else if cmd == "events" {
                connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"events\":[],\"cursor\":0,\"streaming\":{\"id\":0,\"from\":0,\"text\":\"\"},\"approvals\":[],\"options\":[],\"session\":{\"state\":\"working\",\"turn\":true,\"agent\":\"claude\",\"live\":true,\"archived\":false}}}\n")
            } else if cmd == "agents" {
                connection.send("{\"id\":\(id),\"ok\":true,\"data\":[]}\n")
            } else {
                connection.send("{\"id\":\(id),\"ok\":true,\"data\":{}}\n")
            }
        }
    }
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.path })
    #expect(host.heldOffers == nil)

    // wire encoding: normal send omits `steer`, steered send carries `steer: true` matching the golden fixture
    try await host.send(session, "plain", command: nil, references: [], steer: false)
    #expect(sentRequests.last?["steer"] == nil)

    let chat = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: session), folderExists: { _ in true })
    // before offers are read, steer tries the wire with `steer: true` and falls back to queued on `request.invalid`
    await chat.steer(golden["text"] as? String ?? "Switch to tests first")
    #expect(sentRequests.last?["cmd"] as? String == golden["cmd"] as? String)
    #expect(sentRequests.last?["steer"] as? Bool == golden["steer"] as? Bool)
    #expect(sentRequests.last?["text"] as? String == golden["text"] as? String)
    #expect(chat.queued == (golden["text"] as? String ?? "Switch to tests first") && chat.refusal == nil)

    // once poll reads offers from the older host, heldOffers.steers is false and Send now is disabled
    await chat.poll()
    #expect(host.heldOffers?.steers == false && chat.canSteerHost == false && chat.canSendQueuedNow == false)
}

@MainActor @Test func submitWithSteerSteersImmediatelyKeepsQueuedIntactAndQueuesCommandsAndOlderHosts() async {
    let host = FakeChat()
    let chat = model(host)
    chat.rememberedCommands = [ChatCommand(id: "compact", name: "compact", description: "", kind: .command)]
    chat.draft = "first"
    await chat.submit()

    // hold a queued /command first (e.g. from an approval or queue mode)
    chat.draft = "/compact"
    await chat.submit(whileWorking: .steer)
    #expect(chat.queued == "/compact" && chat.draft == "" && host.calls == ["send first"])

    // submitting a plain message in steer mode steers immediately while the queued /command stays intact
    let submits = chat.submits
    chat.draft = "focus on tests"
    await chat.submit(whileWorking: .steer)
    #expect(chat.submits == submits + 1 && chat.draft == "" && chat.queued == "/compact" && chat.refusal == nil)
    #expect(host.calls == ["send first", "steer focus on tests"])

    // older host (canSteer == false) falls back to queueing on submit without calling steer
    chat.cancelQueued()
    host.steers = false
    chat.draft = "wait for turn"
    await chat.submit(whileWorking: .steer)
    #expect(chat.queued == "wait for turn" && chat.draft == "" && host.calls == ["send first", "steer focus on tests"])

    // host refusal on submit(.steer) moves the message into queued without an error banner
    host.steers = true
    chat.cancelQueued()
    host.refuse["steer"] = ControlError.remote(Refusal(code: "session.notSteerable", text: "cannot steer"))
    chat.draft = "refused steer"
    await chat.submit(whileWorking: .steer)
    #expect(chat.queued == "refused steer" && chat.draft == "" && chat.refusal == nil)
    #expect(host.calls == ["send first", "steer focus on tests", "steer refused steer"])
}

@MainActor @Test func submitWithSteerAgainstFixtureServerSteersAndFallsBackCleanly() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let chat = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "a1000000-0000-4000-8000-000000000001"), folderExists: { _ in true })
    await chat.poll()

    // start a running turn
    chat.draft = "start work"
    await chat.submit(whileWorking: .steer)
    #expect(chat.busy && server.sessionsRequests["send"] == 1 && server.sessionsSteers == 0)

    // submit with default (.steer) while a message is already queued -> steers immediately and leaves queued untouched
    chat.queued = "after turn"
    let submits = chat.submits
    chat.draft = "focus on tests"
    await chat.submit()
    #expect(chat.submits == submits + 1 && chat.draft == "" && chat.queued == "after turn" && chat.busy && chat.refusal == nil)
    #expect(server.sessionsSteers == 1 && server.sessionsRequests["interrupt"] == nil)
    #expect(chat.rows.contains { if case .user(_, let text) = $0 { text == "focus on tests" } else { false } })

    // submitDraft (iPhone) also steers by default
    chat.draft = "from phone"
    await chat.submitDraft()
    #expect(chat.draft == "" && chat.queued == "after turn" && server.sessionsSteers == 2 && server.sessionsRequests["interrupt"] == nil)

    // submit(.steer) falls back to queued on session.notSteerable and request.invalid without an error banner
    chat.cancelQueued()
    for code in ["session.notSteerable", "request.invalid"] {
        server.setSteerRefusal(code)
        chat.draft = "fallback \(code)"
        await chat.submit(whileWorking: .steer)
        #expect(chat.refusal == nil && chat.draft == "" && server.sessionsRequests["interrupt"] == nil)
    }
    #expect(chat.queued == "fallback session.notSteerable\n\nfallback request.invalid")
}

@MainActor @Test func aMessageWrittenWhileTheSessionIsPreparedWaitsInTheQueueAndSendNowIsNotOffered() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    chat.preparation = .running
    chat.draft = "and this"
    await chat.submit()
    #expect(chat.queued == "and this" && chat.draft == "" && chat.refusal == nil && chat.canSendQueuedNow == false)
    #expect(host.calls == ["send first"])
    chat.preparation = nil
    #expect(chat.canSendQueuedNow)
}

@MainActor @Test func tryAgainOnASteerThatFailedSteersAgainAndAQueuedOneIsHeldOnce() async {
    let host = FakeChat()
    let chat = model(host)
    chat.draft = "first"
    await chat.submit()
    host.refuse["steer"] = ControlError.remote(Refusal(code: "session.deliveryFailed", text: "not delivered"))
    chat.draft = "typed"
    await chat.submit()
    #expect(chat.draft == "typed" && chat.refusedText == "typed" && chat.refusal != nil)
    await chat.retry()
    #expect(chat.draft == "typed" && host.calls == ["send first", "steer typed", "steer typed"])
    host.refuse = [:]
    await chat.retry()
    #expect(chat.draft == "" && chat.refusal == nil && host.calls.last == "steer typed")

    host.refuse["steer"] = ControlError.remote(Refusal(code: "session.deliveryFailed", text: "not delivered"))
    chat.queued = "held"
    await chat.sendQueuedNow()
    #expect(chat.queued == "held" && chat.refusedText == nil && chat.refusal != nil)
    host.refuse = [:]
    await chat.retry()
    #expect(chat.queued == nil && chat.refusal == nil && host.calls.last == "steer held")
}

@MainActor @Test func aRefusedSteerIsNotLostWhenSomethingElseWasTypedAndACommandIsQueued() async {
    let host = FakeChat()
    let chat = model(host)
    chat.rememberedCommands = [ChatCommand(id: "compact", name: "compact", description: "", kind: .command)]
    chat.draft = "first"
    await chat.submit()
    chat.queued = "/compact"
    for code in ["session.notSteerable", "session.deliveryFailed"] {
        host.refuse["steer"] = ControlError.remote(Refusal(code: code, text: "no"))
        host.beforeSend = { @MainActor in chat.draft = "typed since" }
        chat.draft = "the steer"
        await chat.submit()
        #expect(chat.draft == "the steer\ntyped since" && chat.queued == "/compact")
    }
}

@MainActor @Test func aSendThatDidNotReachTheServerGivesTheWordsBackAboveWhatWasTypedSince() async {
    let host = FakeChat()
    let chat = model(host)
    host.refuse["send"] = ControlError.closed
    host.beforeSend = { @MainActor in chat.draft = "typed since" }
    chat.draft = "important"
    await chat.submit()
    chat.giveBackUnsent()
    #expect(chat.draft == "important\ntyped since" && chat.refusal == nil && chat.refusedText == nil)
    // the app's own words are not put in the box
    host.beforeSend = nil
    chat.draft = ""
    await chat.continueTurn()
    chat.giveBackUnsent()
    #expect(chat.draft == "" && chat.refusal == nil)
}
