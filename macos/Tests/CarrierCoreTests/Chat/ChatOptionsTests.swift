import Foundation
import Testing
@testable import CarrierCore

// The options pill and its panel: the pill's text and the panel's rows as pure functions over what the provider lists (Claude's
// three, Codex's four, none), and the change of an option through a fake host, with its refusal.

private func option(_ id: String, _ label: String, _ values: [(String, String)], current: String) -> ChatOption {
    ChatOption(id: id, label: label, values: values.map { .init(id: $0.0, label: $0.1) }, current: current)
}

private let claude = [
    option("model", "Model", [("sonnet", "Sonnet"), ("opus", "Opus")], current: "sonnet"),
    option("effort", "Effort", [("medium", "Medium"), ("high", "High")], current: "high"),
    option("permissionMode", "Permissions", [("default", "Ask first"), ("acceptEdits", "Accept edits")], current: "default"),
]

private let codex = [
    option("model", "Model", [("gpt-5", "GPT-5")], current: "gpt-5"),
    option("reasoning", "Reasoning", [("medium", "Medium"), ("high", "High")], current: "medium"),
    option("approval", "Approvals", [("on-request", "On request"), ("never", "Never")], current: "on-request"),
    option("sandbox", "Sandbox", [("workspace-write", "Workspace write"), ("read-only", "Read only")], current: "workspace-write"),
]

@Test func thePillJoinsTheCurrentValuesInTheProvidersOrder() {
    #expect(optionsPill(claude) == "Sonnet · High · Ask first")
    #expect(optionsPill(codex) == "GPT-5 · Medium · On request · Workspace write")
}

@Test func thePillIsAbsentWhenTheProviderListsNoOptions() {
    #expect(optionsPill([]) == nil)
}

@Test func aCurrentValueTheProviderDoesNotListShowsAsItIs() {
    #expect(optionsPill([option("model", "Model", [("sonnet", "Sonnet")], current: "claude-x")]) == "claude-x")
}

@Test func thePanelHasARowPerOptionWithTheCurrentValueTicked() {
    let rows = optionRows(claude, bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.label) == ["Model", "Effort", "Permissions"])
    #expect(rows[1].choices.map(\.label) == ["Medium", "High"])
    #expect(rows[1].choices.map(\.ticked) == [false, true])
    #expect(optionRows(codex, bundle: english.bundle, locale: english.locale).count == 4)
    #expect(optionRows([], bundle: english.bundle, locale: english.locale).isEmpty)
}

@Test func theEventsReplyCarriesTheOptions() throws {
    let json = """
    {"events":[],"cursor":0,"streaming":"","approvals":[],"options":[{"id":"model","label":"Model","values":[{"id":"sonnet","label":"Sonnet"}],"current":"sonnet"}]}
    """
    #expect(try JSONDecoder().decode(ChatEvents.self, from: Data(json.utf8)).options == [option("model", "Model", [("sonnet", "Sonnet")], current: "sonnet")])
    // a host that says nothing of options lists none
    #expect(try JSONDecoder().decode(ChatEvents.self, from: Data(#"{"events":[],"cursor":0,"streaming":""}"#.utf8)).options.isEmpty)
}

// MARK: through a fake host

private final class OptionsHost: SessionsHost, @unchecked Sendable {
    var options = claude
    var refuse: Error?
    var changes: [String] = []
    var commands: [ChatCommand] = []
    var sent: [(text: String, command: String?)] = []

    /// What the hello lists, the agents the panel offers, what each offers before a session and what a switch does: for the panel of a session that changes agent.
    var listed: Set<Capability> = []
    var targets: [ChatAgent] = []
    var offers: [String: [ChatOption]] = [:]
    var refuseSwitch: Error?
    var switched: [String] = []
    var asked: [String] = []
    /// Runs when a switch begins, before the host answers; and the events the host has recorded.
    var beforeSwitch: (@MainActor () -> Void)?
    var recorded: [ChatEvent] = []

    func agents() async throws -> [ChatAgent] { targets }
    func agentOptions(_ agent: String) async throws -> AgentOffer {
        asked.append(agent)
        return AgentOffer(options: offers[agent] ?? [])
    }
    func switchAgent(_ id: String, to agent: String) async throws -> AgentSwitch {
        await beforeSwitch?()
        if let refuseSwitch { throw refuseSwitch }
        switched.append(agent)
        options = offers[agent] ?? []
        let reply = #"{"session":{"id":"s","agent":"\#(agent)","harness":"codex","state":"idle"},"options":[]}"#
        return try JSONDecoder().decode(AgentSwitch.self, from: Data(reply.utf8))
    }
    func open(plan: SessionPlan) async throws -> String { "" }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    var sessions: [SessionRecord] = []
    func list(archived: Bool) async throws -> [SessionRecord] { archived ? [] : sessions }
    func resume(_ id: String) async throws {}
    func send(_ id: String, _ text: String) async throws { sent.append((text, nil)) }
    func send(_ id: String, _ text: String, command: String?) async throws { sent.append((text, command)) }
    func interrupt(_ id: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func capabilities() async throws -> Set<Capability> { listed }
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: recorded.filter { $0.id > after }, cursor: max(after, recorded.last?.id ?? after), options: options, commands: commands) }
    func setOption(_ id: String, option: String, value: String) async throws {
        changes.append("\(option)=\(value)")
        if let refuse { throw refuse }
        options = options.map { $0.id == option ? ChatOption(id: $0.id, label: $0.label, values: $0.values, current: value) : $0 }
    }
}

@MainActor @Test func theOptionsComeFromTheEventsReplyAndAClosedSessionHasNone() async {
    let host = OptionsHost()
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    #expect(model.options.isEmpty)
    await model.poll()
    #expect(optionsPill(model.options) == "Sonnet · High · Ask first")
    host.options = []
    await model.poll()
    #expect(optionsPill(model.options) == nil)
}

@MainActor @Test func choosingAValueSendsSetOptionAndThePillFollowsTheHostsReply() async {
    let host = OptionsHost()
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    await model.setOption("effort", "medium")
    #expect(host.changes == ["effort=medium"])
    #expect(optionsPill(model.options) == "Sonnet · Medium · Ask first" && model.optionRefusal == nil)
}

@MainActor @Test func aRefusalIsSaidInWordsAndNothingChanges() async {
    let host = OptionsHost()
    host.refuse = ControlError.remote(.words("The reasoning effort can only change between turns"))
    var logged: [String] = []
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { logged.append($0) })
    await model.poll()
    await model.setOption("effort", "medium")
    #expect(model.optionRefusal == "The reasoning effort can only change between turns")
    #expect(optionsPill(model.options) == "Sonnet · High · Ask first" && logged.isEmpty)
    // the next choice that works clears the words
    host.refuse = nil
    await model.setOption("effort", "medium")
    #expect(model.optionRefusal == nil && optionsPill(model.options) == "Sonnet · Medium · Ask first")
}

@MainActor @Test func aHostThatIsNotAnsweringIsLoggedAndShown() async {
    let host = OptionsHost()
    host.refuse = ControlError.closed
    var logged: [String] = []
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { logged.append($0) })
    await model.setOption("model", "opus")
    #expect(model.optionRefusal == "The sessions service is not answering" && logged.count == 1)
}

// MARK: a closed session

private final class MemoryBox: @unchecked Sendable { var stored: [SessionKey: [ChatOption]] = [:] }

@MainActor @Test func aClosedSessionListsWhatItOfferedAndAChoiceWaitsForTheMessageThatWakesIt() async {
    let box = MemoryBox()
    let memory = OptionsMemory(load: { box.stored[$0] ?? [] }, save: { box.stored[$0] = $1 })
    let host = OptionsHost()
    let running = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
    await running.poll()
    #expect(box.stored[SessionKey(thisMac: "s")] == claude)

    // the session closes, and the app starts again: the host lists nothing, the memory has what it offered
    host.options = []
    let closed = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
    // what it offered is there from the first frame, so the selects do not appear after the view does
    #expect(optionsPill(closed.shownOptions) == "Sonnet · High · Ask first")
    await closed.poll()
    #expect(closed.options.isEmpty && optionsPill(closed.shownOptions) == "Sonnet · High · Ask first")

    // choosing changes the box and asks the host nothing
    await closed.setOption("effort", "medium")
    #expect(host.changes.isEmpty && optionsPill(closed.shownOptions) == "Sonnet · Medium · Ask first" && closed.wakeOptions == ["effort": "medium"])
    // a value the session never offered is not taken
    await closed.setOption("model", "gpt-5")
    #expect(closed.wakeOptions == ["effort": "medium"])
}

@MainActor @Test func theChoicesMadeWhileClosedAreAppliedAfterTheResumeAndBeforeTheMessage() async {
    let box = MemoryBox()
    box.stored[SessionKey(thisMac: "s")] = claude
    let host = OptionsHost()
    host.options = []
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: OptionsMemory(load: { box.stored[$0] ?? [] }, save: { box.stored[$0] = $1 }))
    await model.poll()
    await model.setOption("effort", "medium")
    await model.setOption("model", "opus")
    model.draft = "hello"
    await model.submit()
    // the model first: the reasoning levels depend on it
    #expect(host.changes == ["model=opus", "effort=medium"] && model.wakeOptions.isEmpty)
}

// MARK: commands

private final class CommandsBox: @unchecked Sendable { var stored: [SessionKey: [ChatCommand]] = [:] }

@MainActor @Test func aMessageThatStartsWithTheNameOfACommandTheSessionListsInvokesItAndAClosedSessionRemembersTheList() async {
    let box = CommandsBox()
    let memory = OptionsMemory(
        load: { _ in [] }, save: { _, _ in }, loadCommands: { box.stored[$0] ?? [] }, saveCommands: { box.stored[$0] = $1 }
    )
    let host = OptionsHost()
    host.commands = [ChatCommand(id: "review", name: "review", description: "Review", argumentHint: "<pr>")]
    let running = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
    await running.poll()
    #expect(running.shownCommands.map(\.name) == ["review"] && box.stored[SessionKey(thisMac: "s")]?.count == 1)
    // each message on a session that is idle: the agent answers one at a time, and a second would wait in the queue
    for text in ["/review 42", "/review", "/compact now"] {  // the last one is not listed: a message
        let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
        await model.poll()
        model.draft = text
        await model.submit()
    }
    #expect(host.sent.map(\.command) == ["review", "review", nil] && host.sent.map(\.text) == ["42", "", "/compact now"])

    // closed: the host lists none, the memory has what it listed
    host.commands = []
    let closed = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
    await closed.poll()
    #expect(closed.commands.isEmpty && closed.shownCommands.map(\.name) == ["review"])
}

private final class AgentBox: @unchecked Sendable {
    var stored: [SessionKey: String] = [:]
    var writes = 0
}

@MainActor @Test func aSessionTheAppSawKeepsItsProviderFromTheFirstFrame() async {
    let box = AgentBox()
    let memory = OptionsMemory(load: { _ in [] }, save: { _, _ in }, loadAgent: { box.stored[$0] ?? "" }, saveAgent: { box.stored[$0] = $1 })
    let host = OptionsHost()
    let json = #"{"id":"s","agent":"claude","harness":"claude","folder":"/x","state":"idle","createdAt":1,"lastActiveAt":1,"archived":false,"live":true}"#
    host.sessions = [try! JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))]
    let first = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
    #expect(first.agent.isEmpty)  // never seen: nothing to show yet
    await first.poll()
    #expect(box.stored[SessionKey(thisMac: "s")] == first.agent && first.agent.isEmpty == false)
    #expect(ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory).agent == first.agent)
}

@MainActor @Test func theAgentIsWrittenOnlyWhenItChanges() async {
    let box = AgentBox()
    let memory = OptionsMemory(
        load: { _ in [] }, save: { _, _ in }, loadAgent: { box.stored[$0] ?? "" }, saveAgent: { box.writes += 1; box.stored[$0] = $1 }
    )
    func session(_ agent: String) -> SessionRecord {
        let json = #"{"id":"s","agent":"\#(agent)","harness":"claude","folder":"/x","state":"idle","createdAt":1,"lastActiveAt":1,"archived":false,"live":true}"#
        return try! JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
    }
    let host = OptionsHost()
    host.sessions = [session("claude")]
    // a write to the defaults wakes every observer of them, and the poll runs four times a second
    let first = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
    for _ in 0..<3 { await first.poll() }
    #expect(box.writes == 1)
    // a model for a session the app already saw starts from what was written, so it writes nothing new
    let second = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
    for _ in 0..<2 { await second.poll() }
    #expect(box.writes == 1)
    // the host says another agent: that is written
    host.sessions = [session("codex")]
    await second.poll()
    #expect(box.writes == 2 && box.stored[SessionKey(thisMac: "s")] == "codex")
}

@MainActor @Test func whatIsTypedInTheBoxIsStillThereWhenThePersonComesBackToTheSession() {
    let box = AgentBox()
    let memory = OptionsMemory(load: { _ in [] }, save: { _, _ in }, loadDraft: { box.stored[$0] ?? "" }, saveDraft: { box.stored[$0] = $1 })
    let first = ConversationModel(hosts: { _ in OptionsHost() }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
    first.draft = "half a thought"
    // the view is gone (the person went to the terminal or to another session) and comes back with a new model
    #expect(ConversationModel(hosts: { _ in OptionsHost() }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory).draft == "half a thought")
    #expect(ConversationModel(hosts: { _ in OptionsHost() }, key: SessionKey(thisMac: "other"), log: { _ in }, memory: memory).draft.isEmpty)
    first.draft = ""
    #expect(ConversationModel(hosts: { _ in OptionsHost() }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory).draft.isEmpty)
}

@MainActor @Test func theFilesThePastesAndTheHeldMessageAreStillThereWhenThePersonComesBackToTheSession() {
    let box = UnsentBox()
    let memory = OptionsMemory(load: { _ in [] }, save: { _, _ in }, loadUnsent: { box.stored[$0] ?? Unsent() }, saveUnsent: { box.stored[$0] = $1 })
    let first = ConversationModel(hosts: { _ in OptionsHost() }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
    first.files = [AttachedFile(path: "/c/pending/1/shot.png", kind: .image, size: 10)]
    first.pastes = [PastedEntry(text: "a long log")]
    first.queued = "hold on"
    let back = ConversationModel(hosts: { _ in OptionsHost() }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory)
    #expect(back.files.map(\.path) == ["/c/pending/1/shot.png"] && back.pastes.map(\.text) == ["a long log"] && back.queued == "hold on")
    #expect(ConversationModel(hosts: { _ in OptionsHost() }, key: SessionKey(thisMac: "other"), log: { _ in }, memory: memory).files.isEmpty)
    // sent or taken out of the box: nothing comes back
    first.files = []
    first.pastes = []
    first.cancelQueued()
    #expect(ConversationModel(hosts: { _ in OptionsHost() }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: memory).queued == nil && box.stored[SessionKey(thisMac: "s")] == Unsent())
}

private final class UnsentBox: @unchecked Sendable { var stored: [SessionKey: Unsent] = [:] }

// MARK: forgetting a deleted session

private func keptKeys(_ defaults: UserDefaults, for session: SessionKey) -> Set<String> {
    Set(defaults.dictionaryRepresentation().keys.filter { $0.hasSuffix(".\(session.stored)") || $0.hasSuffix(".\(session.id)") && session.host == ServerChoice.thisMacID })
}

@Test func forgettingASessionRemovesEveryKeyItHasAndNoOtherSessions() throws {
    let suite = "carrier.tests.forget.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    let memory = OptionsMemory.stored(in: defaults)
    let ids = [SessionKey(thisMac: "s1"), SessionKey(thisMac: "s10")]  // one id is a prefix of the other
    defer {
        defaults.removePersistentDomain(forName: suite)
        for id in ids { memory.saveDraft(id, "") }  // the drafts are process-global
    }
    let command = ChatCommand(id: "review", name: "review", description: "Review", argumentHint: nil)
    let unsent = Unsent(pastes: ["a long log"], files: [AttachedFile(path: "/c/pending/1/shot.png", kind: .image, size: 10)], queued: "hold on")
    defer { for id in ids { memory.saveUnsent(id, Unsent()) } }
    for id in ids {
        memory.saveUnsent(id, unsent)
        memory.save(id, claude)
        memory.saveCommands(id, [command])
        memory.saveAgent(id, "claude")
        memory.saveDraft(id, "half a thought")
    }
    #expect(keptKeys(defaults, for: ids[0]) == Set(SessionMemoryKind.allCases.map { $0.key(ids[0]) }))

    memory.forget(ids[0])

    #expect(keptKeys(defaults, for: ids[0]).isEmpty)
    #expect(memory.load(ids[0]).isEmpty && memory.loadCommands(ids[0]).isEmpty && memory.loadAgent(ids[0]) == "" && memory.loadDraft(ids[0]) == "")
    #expect(memory.loadUnsent(ids[0]) == Unsent() && memory.loadUnsent(ids[1]) == unsent)
    #expect(memory.load(ids[1]).count == claude.count && memory.loadCommands(ids[1]).count == 1)
    #expect(memory.loadAgent(ids[1]) == "claude" && memory.loadDraft(ids[1]) == "half a thought")
}

@MainActor @Test func theAppWiringForgetsADeletedSessionAndKeepsAnArchivedOne() async throws {
    let suite = "carrier.tests.wiring.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let memory = OptionsMemory.stored(in: defaults)
    let actions = SessionActions(hosts: { _ in OptionsHost() }, log: { _ in })
    actions.forgetDeletedSessions(in: memory)
    let archived = SessionKey(thisMac: "archived"), deleted = SessionKey(thisMac: "deleted")
    for key in [archived, deleted] { memory.saveAgent(key, "claude") }

    _ = await actions.archive(archived)
    #expect(memory.loadAgent(archived) == "claude")
    _ = await actions.delete(deleted)
    #expect(memory.loadAgent(deleted) == "")
    #expect(memory.loadAgent(archived) == "claude")
}

// MARK: the panel of a session that changes agent

@MainActor private func switching(_ host: OptionsHost, kept: [String] = []) async throws -> (ConversationModel, AgentOfferStore) {
    host.listed = [.switchAgent]
    host.targets = [ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: true)]
    host.offers = ["claude": claude, "codex": codex]
    let store = AgentOfferStore()
    for agent in kept { try await store.refresh(agent, host: ServerChoice.thisMacID, client: host) }
    host.asked = []
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, offers: store)
    await model.poll()
    return (model, store)
}

@MainActor @Test func aPickedAgentShowsItsOwnOptionsAtOnceFromWhatWasKeptAndAsksTheHostMeanwhile() async throws {
    let host = OptionsHost()
    let (model, _) = try await switching(host, kept: ["codex"])
    model.agent = "claude"
    model.chooseAgent("codex")
    #expect(model.shownOptions == codex)
    await model.pendingRefresh?.value
    #expect(host.asked == ["codex"] && model.shownOptions == codex)
    // back to the session's own: its options, not the other's
    model.chooseAgent("claude")
    #expect(model.pendingAgent == nil && model.shownOptions == claude)
}

@MainActor @Test func aPickedAgentWithNothingKeptListsItsOptionsWhenTheHostAnswers() async throws {
    let host = OptionsHost()
    let (model, _) = try await switching(host)
    model.chooseAgent("codex")
    #expect(model.shownOptions.isEmpty)
    await model.pendingRefresh?.value
    #expect(model.shownOptions == codex)
}

@MainActor @Test func anAnswerForAnAgentThePersonLeftIsNotShown() async throws {
    let host = OptionsHost()
    let (model, _) = try await switching(host)
    model.chooseAgent("codex")
    let late = model.pendingRefresh
    model.chooseAgent("claude")
    await late?.value
    #expect(model.shownOptions == claude)
}

@MainActor @Test func aChoiceInThePanelOfAPickedAgentWaitsForTheSwitchAndIsAppliedAfterIt() async throws {
    let host = OptionsHost()
    let (model, _) = try await switching(host, kept: ["codex"])
    model.chooseAgent("codex")
    await model.setOption("reasoning", "high")
    // nothing is asked of the host that still runs the old agent; the panel shows the choice
    #expect(host.changes.isEmpty && model.optionRefusal == nil)
    #expect(model.shownOptions.first { $0.id == "reasoning" }?.current == "high")
    // a value the target does not list is no choice
    await model.setOption("reasoning", "ultra")
    #expect(model.shownOptions.first { $0.id == "reasoning" }?.current == "high")
    model.draft = "go on"
    await model.submit()
    #expect(host.switched == ["codex"] && host.changes == ["reasoning=high"] && host.sent.map(\.text) == ["go on"])
    #expect(model.pendingAgent == nil && model.optionRefusal == nil)
}

@MainActor @Test func aRefusedSwitchLeavesTheTargetsOptionsInThePanel() async throws {
    let host = OptionsHost()
    host.refuseSwitch = ControlError.timeout
    let (model, _) = try await switching(host, kept: ["codex"])
    model.chooseAgent("codex")
    model.draft = "go on"
    await model.submit()
    #expect(model.pendingAgent == "codex" && model.draft == "go on" && model.shownOptions == codex)
}

// MARK: the feed while a switch is under way

@MainActor @Test func theMessageShowsAtOnceAndTheSwitchUnderItBeforeTheHostAnswers() async throws {
    let host = OptionsHost()
    let (model, _) = try await switching(host, kept: ["codex"])
    model.agent = "claude"
    model.chooseAgent("codex")
    model.draft = "go on"
    // the host holds the switch: what the feed shows meanwhile is read from inside it
    var meanwhile: [FeedRow] = []
    host.beforeSwitch = { meanwhile = model.rows }
    await model.submit()
    #expect(meanwhile.suffix(2) == [
        .switching(id: "outgoing-switch", .init(from: "claude", to: "codex", fromModel: "sonnet", toModel: "gpt-5")),
        .user(id: "outgoing", text: "go on"),
    ])
}

@MainActor @Test func theSwitchRowAndTheMessageKeepTheirPlaceWhenTheHostRecordsThem() async throws {
    let host = OptionsHost()
    let (model, _) = try await switching(host, kept: ["codex"])
    model.agent = "claude"
    model.chooseAgent("codex")
    model.draft = "go on"
    await model.submit()
    // recorded by the host as a notice and the person's message: the same rows, not new ones
    host.recorded = [
        ChatEvent(id: 1, at: 1, kind: "notice", text: "changed", switched: .init(from: "claude", to: "codex", toModel: "gpt-5")),
        ChatEvent(id: 2, at: 2, kind: "user", text: "go on"),
    ]
    await model.poll()
    #expect(model.rows.map(\.id) == ["outgoing-switch", "outgoing"])
    if case .switched = model.rows.first {} else { Issue.record("the switch row is not the recorded one") }
}

@MainActor @Test func aRefusedSwitchTakesTheMessageAndTheSwitchRowBackOutOfTheFeed() async throws {
    let host = OptionsHost()
    host.refuseSwitch = ControlError.timeout
    let (model, _) = try await switching(host, kept: ["codex"])
    model.agent = "claude"
    model.chooseAgent("codex")
    model.draft = "go on"
    await model.submit()
    #expect(model.rows.isEmpty && model.draft == "go on" && model.pendingAgent == "codex")
}
