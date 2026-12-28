import Foundation
import Testing

@testable import CarrierCore

private func reply(_ accounts: [String] = [], unadded: [String] = [], servers: String = "") throws -> HostProviders {
    let found = unadded.map { "{\"harness\":\"\($0)\",\"path\":\"/bin/\($0)\"}" }
    return try JSONDecoder().decode(HostProviders.self, from: Data("{\"accounts\":[\(accounts.joined(separator: ","))],\"fileExists\":true,\"unadded\":[\(found.joined(separator: ","))],\"servers\":[\(servers)]}".utf8))
}
private func account(_ name: String, _ harness: String, _ state: String, more: String = "") -> String {
    "{\"name\":\"\(name)\",\"harness\":\"\(harness)\",\"found\":\(state != "missing"),\"state\":\"\(state)\"\(more)}"
}

@Suite struct OnboardingAgentsTests {
    @Test func theStepSaysWhatThePersonHasToDo() throws {
        func situation(_ answer: OnboardingAgentsAnswer) -> OnboardingAgents.Situation { OnboardingAgents(answer).situation }
        #expect(situation(.checking) == .looking)
        #expect(situation(.unavailable) == .noAnswer)
        #expect(situation(.reply(try providersReply(problem: true))) == .noAnswer)
        #expect(situation(.reply(try reply([account("claude", "claude", "signedOut"), account("codex", "codex", "ready")]))) == .choose)
        #expect(situation(.reply(try reply([account("claude", "claude", "signedOut")]))) == .signIn)
        #expect(situation(.reply(try reply([account("claude", "claude", "missing")]))) == .install)
    }

    @Test func eachAgentIsInOnePlaceAndOnlyServersWithModelsShow() throws {
        let servers = #"{"kind":"ollama","running":true,"models":["qwen3:8b"]},{"kind":"lmstudio","running":true,"models":[]}"#
        let agents = OnboardingAgents(.reply(try reply([account("claude", "claude", "unknown"), account("codex", "codex", "signedOut")], unadded: ["grok"], servers: servers)))
        #expect(agents.ready.map(\.id) == ["claude", "grok"])
        #expect(agents.signedOut.map(\.id) == ["codex"])
        #expect(agents.others.count == harnesses.count - 4)  // those three and ACP, which is nobody's program
        #expect(agents.servers.map(\.id) == ["ollama"])
        #expect(agents.lead(bundle: spanish.bundle, locale: spanish.locale) == "Los demás también quedan disponibles.")
    }

    @Test func theSignInLineKeepsQuotesOnlyWhereTheyAreNeeded() throws {
        let agents = OnboardingAgents(.reply(try reply([
            account("claude", "claude", "signedOut", more: #","configDir":"/Users/x/My Folder""#), account("codex", "codex", "signedOut", more: #","command":"/opt/codex""#),
        ])))
        #expect(agents.signedOut.map(\.signInLine) == ["CLAUDE_CONFIG_DIR='/Users/x/My Folder' claude /login", "/opt/codex login"])
    }
}

/// A host with a `sessions.json` of its own.
private final class SettingsHost: SessionsHost, @unchecked Sendable {
    var newSession = #"{"agent":"claude","model":"opus","effort":"high","workIn":"newWorktree","access":{"other":"x"}}"#
    var chat: [ChatAgent] = []
    var failure: Error?
    var added: [ProvidersRequest] = []
    var edits: [SessionsSettingChanges] = []

    func sessionsSettings() async throws -> SessionsSettingsRead {
        try JSONDecoder().decode(SessionsSettingsRead.self, from: Data("{\"settings\":{\"newSession\":\(newSession)}}".utf8))
    }
    func editSessionsSettings(_ changes: SessionsSettingChanges) async throws -> SessionsSettingsSaved {
        if let failure { throw failure }
        edits.append(changes)
        return try JSONDecoder().decode(SessionsSettingsSaved.self, from: Data(#"{"saved":{}}"#.utf8))
    }
    func changeProviders(_ request: ProvidersRequest) async throws -> ProvidersSaved {
        added.append(request)
        return try JSONDecoder().decode(ProvidersSaved.self, from: Data(#"{"saved":{"providers":{}},"engine":"applied"}"#.utf8))
    }
    func offers() async throws -> HostOffers { HostOffers(rev: "1", agents: chat) }
    func agents() async throws -> [ChatAgent] { chat }
    func providers() async throws -> HostProviders { throw ControlError.closed }

    func open(plan: SessionPlan) async throws -> String { "" }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived: Bool) async throws -> [SessionRecord] { [] }
    func resume(_ id: String) async throws {}
    func send(_ id: String, _ text: String) async throws {}
    func send(_ id: String, _ text: String, command: String?) async throws {}
    func interrupt(_ id: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: [], cursor: after, options: [], commands: []) }
    func setOption(_ id: String, option: String, value: String) async throws {}
}

@MainActor @Suite struct OnboardingChoicesTests {
    private func choices(_ host: SettingsHost, _ store: SessionsDefaultsStore? = nil) -> OnboardingChoices { OnboardingChoices(host: host, store: store ?? SessionsDefaultsStore(), log: { _ in }) }

    @Test func theAgentIsSavedWithTheOnesFoundAndTheRestOfTheHostsChoiceStays() async throws {
        let (host, store) = (SettingsHost(), SessionsDefaultsStore())
        host.chat = [ChatAgent(name: "helper", harness: "codex", found: true, account: "codex")]
        let agents = OnboardingAgents(.reply(try reply([account("claude", "claude", "ready"), account("codex", "codex", "ready")], unadded: ["grok"])))
        let choices = choices(host, store)
        await choices.load()
        #expect(choices.shown(in: agents) == "claude")
        choices.agent = "codex"
        #expect(await choices.saveAgent(from: agents))
        #expect(host.added == [.setAccounts([DetectedAccount(name: "grok", harness: "grok")])])
        // the model and the effort were Claude's
        #expect(host.edits == [.newSession(NewSessionStart(agent: "helper", access: ["other": "x"]), workIn: .newWorktree)])
        #expect(store.defaults(host: ServerChoice.thisMacID).start.agent == "helper")
    }

    @Test func anAgentThatIsAlreadyTheOneChosenKeepsItsAccountAndModel() async throws {
        let host = SettingsHost()
        host.newSession = #"{"agent":"work","model":"opus"}"#
        let agents = OnboardingAgents(.reply(try reply([account("claude", "claude", "ready"), account("work", "claude", "ready")])))
        #expect(await choices(host).saveAgent(from: agents))
        #expect(host.edits.isEmpty)
    }

    @Test func nothingIsMarkedUntilThePersonChoosesAndTheChoiceIsSavedOverWhatTheHostHas() async throws {
        let host = SettingsHost()
        let choices = choices(host)
        await choices.load()
        #expect(choices.access == nil)
        #expect(await choices.saveAccess() == false)
        #expect(choices.accesses.first == "free" && choices.accesses.contains("auto") == false)
        choices.access = "free"
        #expect(await choices.saveAccess())
        #expect(host.edits == [.newSession(NewSessionStart(agent: "claude", model: "opus", effort: "high", access: ["other": "x", "permissionMode": "free"]), workIn: .newWorktree)])
    }

    @Test func aChoiceThatTheHostAlreadyHasShows() async {
        let host = SettingsHost()
        host.newSession = #"{"access":{"permissionMode":"auto"}}"#
        let choices = choices(host)
        await choices.load()
        #expect(choices.access == "auto" && choices.accesses.contains("auto"))
    }

    @Test func aSaveThatFailsSaysSoOnceAndThenLetsThePersonGoOn() async {
        let host = SettingsHost()
        host.failure = ControlError.closed
        let choices = choices(host)
        choices.access = "plan"
        #expect(await choices.saveAccess() == false)
        #expect(choices.problem != nil && choices.isSaving == false)
        #expect(await choices.saveAccess())
        #expect(choices.problem == nil)
    }
}
