import Foundation
import Testing
@testable import CarrierCore

// The draft of a new session, driven by a fake sessions service: the agent chip's availability, open then send,
// a refused open, a failed send and the sentence's text.

private let opened = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

private func session(_ id: String, folder: String, base: String? = nil, at: Int, archived: Bool = false) -> SessionRecord {
    let workspace = base.map { ",\"workspace\":{\"kind\":\"worktree\",\"base\":\"\($0)\",\"branch\":\"carrier/x\",\"from\":\"main\",\"path\":\"\(folder)\"}" } ?? ""
    let json = """
    {"id":"\(id)","agent":"claude","harness":"claude","folder":"\(folder)","state":"idle","createdAt":0,"lastActiveAt":\(at),"archived":\(archived),"live":true\(workspace)}
    """
    return try! JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
}

private final class FakeChat: SessionsHost, @unchecked Sendable {
    var agents: [ChatAgent] = [ChatAgent(name: "codex", harness: "codex", found: false), ChatAgent(name: "claude", harness: "claude", found: true)]
    var active: [SessionRecord] = []
    var archived: [SessionRecord] = []
    var calls: [String] = []
    var refuse: [String: Error] = [:]
    /// What `workspace` says of each folder; one not listed is a clean git folder on main.
    var workspaces: [String: WorkspaceInfo] = [:]
    var fetched: WorkspaceInfo?
    /// The projects folder `hostInfo` says: where the host clones and makes projects.
    var projectsFolder = "/nowhere"
    func hostInfo() async throws -> HostInfo { HostInfo(home: "/Users/x", projectsFolder: projectsFolder, carrierFolder: "/Users/x/.carrier", hostname: "mac") }
    /// Each `fetch` asked: the folder and whether it asked for the freshness window; `fetchGate` holds the answer until the test lets it go.
    var fetches: [(folder: String, ifStale: Bool)] = []
    var fetchGate: (() async -> Void)?
    var names = ["brave-marine-aiur", "keen-ghost-char"]
    /// Holds the answer of `suggestName` until the test lets it go.
    var suggestGate: (() async -> Void)?
    var taken: [String: NameCheck] = [:]
    /// The plan of each `open`.
    var plans: [SessionPlan] = []
    /// What `agentOptions` lists for each agent (one not listed fails) and how often it was asked.
    var offered: [String: [ChatOption]] = [:]
    var optionAsks: [String] = []
    /// What `agentOptions` lists to invoke.
    var commandsOffered: [String: [ChatCommand]] = [:]
    var capabilities: Set<Capability> = [.repoBranches, .projects, .githubRepos, .plan]
    /// What `health` answers, and the `refresh` flags it was asked with.
    var healthReply = HostHealth(git: .ready, gh: .ready, agents: [])
    var healthAsks: [Bool] = []
    /// What `githubRepos` answers by page (one not listed is an empty last page) and the pages it was asked for.
    var repoPages: [Int: GithubReposPage] = [:]
    var repoCalls: [Int] = []
    /// What `repoBranches` answers by repository (one not listed is refused as for a repository the login cannot see) and what it was asked for.
    var branchesOf: [String: RepoBranches] = [:]
    var branchCalls: [String] = []
    /// The projects folder the draft reads; a test points it at the config's projects folder.
    var projects: () -> String = { "/projects" }

    func agents() async throws -> [ChatAgent] { agents }
    func list(archived wanted: Bool) async throws -> [SessionRecord] { wanted ? archived : active }
    /// What a test gives `sessionUpdates` by hand, in place of the list every few milliseconds.
    var given: AsyncStream<SessionsUpdate>?
    /// The list again every few milliseconds, as the host's link gives it every few seconds.
    func sessionUpdates() async -> AsyncStream<SessionsUpdate> {
        if let given = given { return given }
        return AsyncStream { continuation in
            let task = Task {
                while Task.isCancelled == false {
                    let listed = await MainActor.run { self.active }
                    continuation.yield(SessionsUpdate(active: listed, archived: []))
                    try? await Task.sleep(for: .milliseconds(5))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
    /// The asks are recorded under a lock: a draft and the model picker may ask while the app's warm-up does.
    private let asksLock = NSLock()
    /// How many asks were waiting for their answer at once, at most.
    private var asksOpen = 0
    private(set) var mostAsksOpen = 0
    func agentOptions(_ agent: String) async throws -> AgentOffer {
        asksLock.withLock { optionAsks.append(agent); asksOpen += 1; mostAsksOpen = max(mostAsksOpen, asksOpen) }
        defer { asksLock.withLock { asksOpen -= 1 } }
        try await Task.sleep(for: .milliseconds(20)) // an answer takes time: asks that overlap show
        guard let listed = offered[agent] else { throw ControlError.remote(.hostLacks("agentOptions")) }
        return AgentOffer(options: listed, commands: commandsOffered[agent] ?? [])
    }
    func open(plan: SessionPlan) async throws -> String {
        calls.append("open \(plan.agent) \(plan.folder ?? "")")
        plans.append(plan)
        if let error = refuse["open"] { throw error }
        return opened
    }
    func workspace(_ folder: String) async throws -> WorkspaceInfo {
        if let error = refuse["workspace"] { throw error }
        if let listed = workspaces[folder] { return listed }
        // a repository that was not cloned is not in the projects folder, which the host says as it does for any folder that is not there
        if folder.hasPrefix(projectsFolder + "/") { throw ControlError.remote(Refusal(code: "folder.missing", text: "That folder does not exist")) }
        return cleanRepo(folder)
    }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo {
        fetches.append((folder, ifStale))
        await fetchGate?()
        if let error = refuse["fetch"] { throw error }
        return fetched ?? cleanRepo(folder)
    }
    func suggestName(_ folder: String) async throws -> String {
        await suggestGate?()
        if let error = refuse["suggestName"] { throw error }
        return names.removeFirst()
    }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck {
        calls.append("checkName \(name)")
        if let error = refuse["checkName"] { throw error }
        return taken[name] ?? NameCheck(valid: true, free: true)
    }
    func send(_ id: String, _ text: String) async throws {
        calls.append("send \(id) \(text)")
        if let error = refuse["send"] { throw error }
    }
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: [], cursor: after) }
    func resume(_ id: String) async throws {}
    func interrupt(_ id: String) async throws {}
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func setOption(_ id: String, option: String, value: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func capabilities() async throws -> Set<Capability> { capabilities }
    func repoBranches(_ repo: String) async throws -> RepoBranches {
        branchCalls.append(repo)
        if let error = refuse["repoBranches"] { throw error }
        guard let listed = branchesOf[repo] else { throw ControlError.remote(.words("\(repo) was not found, or your GitHub login cannot see it")) }
        return listed
    }
    func githubRepos(page: Int) async throws -> GithubReposPage {
        repoCalls.append(page)
        if let error = refuse["githubRepos"] { throw error }
        return repoPages[page] ?? GithubReposPage(repos: [], hasMore: false)
    }
    func cloneProject(_ repo: String, into parent: String?) async throws -> ProjectClone {
        calls.append("cloneProject \(repo)")
        throw ControlError.remote(.words("a draft never clones"))
    }
    func newProject(_ name: String, into parent: String?) async throws -> String {
        calls.append("newProject \(name)")
        throw ControlError.remote(.words("a draft never makes a project"))
    }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
    func health(refresh: Bool) async throws -> HostHealth {
        healthAsks.append(refresh)
        if let error = refuse["health"] { throw error }
        return healthReply
    }
}

private func cleanRepo(_ folder: String) -> WorkspaceInfo {
    WorkspaceInfo(
        folder: folder, branch: "main", defaultBranch: "main",
        branches: [.init(name: "main", remote: false), .init(name: "origin/main", remote: true)]
    )
}

@MainActor private func draft(
    _ host: FakeChat, hostStarts: Bool = true, offers: AgentOfferStore? = nil, log: @escaping (String) -> Void = { _ in }
) async -> NewSessionModel {
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, offers: offers, ensureHost: { hostStarts }, log: log, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    return model
}

@MainActor @Test func anAgentWithNoBinaryIsListedDisabledAndNotInstalledAndTheFirstFoundOneIsChosen() async {
    let model = await draft(FakeChat())
    #expect(model.agents == [AgentChoice(name: "codex", harness: "codex", state: .missing), AgentChoice(name: "claude", harness: "claude", state: .ready)])
    #expect(model.agents.map { $0.note(bundle: english.bundle, locale: english.locale) } == ["not installed", nil])
    #expect(model.agent == "claude")
}

@MainActor @Test func theSentenceSaysWhereItWorksAndUntilThenToChooseAWorkspace() async {
    let model = await draft(FakeChat())
    #expect(model.sentence == "Work in Choose a workspace… on the base folder")
    await model.choose(folder: "/w/api")
    #expect(model.sentence == "Work in api on the base folder (main)")
}

@MainActor @Test func aWorkspacePlusOpensTheDraftWithThatFolderChosenAndEveryLoadAfterItIsBlank() async {
    let model = await draft(FakeChat())
    model.start(in: "/w/api", host: ServerChoice.thisMacID)
    #expect(model.starts == 1)
    await model.load()
    #expect(model.folder == "/w/api")
    await model.load()
    #expect(model.folder == nil)
}

@MainActor @Test func whatWasWrittenInTheDraftStaysWhenItOpensAgainUntilItIsSent() async {
    let model = await draft(FakeChat())
    await model.choose(folder: "/w/api")
    model.text = "half a thought"
    model.pastes = [PastedEntry(text: "a long log")]
    model.files = [AttachedFile(path: "/c/pending/1/shot.png", kind: .image, size: 10)]
    // the person goes to another session and comes back, or asks for New session again: the place starts over, what was written does not
    await model.load()
    model.reopen()
    #expect(model.folder == nil && model.text == "half a thought" && model.pastes.map(\.text) == ["a long log"] && model.files.count == 1)
    await model.choose(folder: "/w/api")
    #expect(await model.send() == opened)
    #expect(model.text == "" && model.pastes.isEmpty && model.files.isEmpty)
}

@MainActor @Test func aRestoredPlanGoesBeforeADraftAlreadyInProgressAndDoesNotReplaceIt() async {
    let model = await draft(FakeChat())
    model.text = "a new idea"
    model.pastes = [PastedEntry(text: "a long log")]
    model.restore(SessionPlan(agent: "claude", folder: "/w/api", text: "build the thing"))
    await model.load()
    #expect(model.text == "build the thing\na new idea" && model.pastes.map(\.text) == ["a long log"])
}

@MainActor @Test func aSessionsNewSessionOnItsBranchOpensTheDraftWithAWorktreeCutFromThatBranch() async {
    let host = FakeChat()
    host.workspaces["/w/api"] = WorkspaceInfo(
        folder: "/w/api", branch: "main", defaultBranch: "main",
        branches: [.init(name: "main", remote: false), .init(name: "carrier/fix-x", remote: false), .init(name: "origin/carrier/only-remote", remote: true)])
    let model = await draft(host)
    model.start(in: "/w/api", host: ServerChoice.thisMacID, branch: "carrier/fix-x")
    await model.load()
    #expect(model.folder == "/w/api" && model.worktree && model.startBranch == "carrier/fix-x" && model.startTab == .local)
    // a branch only the remote has is cut from the remote side
    model.start(in: "/w/api", host: ServerChoice.thisMacID, branch: "carrier/only-remote")
    await model.load()
    #expect(model.worktree && model.startBranch == "carrier/only-remote" && model.startTab == .remote)
    // a branch the folder no longer has leaves the draft as the project sets it, and the next load is blank
    model.start(in: "/w/api", host: ServerChoice.thisMacID, branch: "gone")
    await model.load()
    #expect(model.folder == "/w/api" && model.worktree == false && model.startBranch == "main")
    await model.load()
    #expect(model.folder == nil)
}

@MainActor @Test func theBoxCannotSendWithoutAWorkspaceAnAgentAndAMessage() async {
    let host = FakeChat()
    let model = await draft(host)
    model.text = "hello"
    #expect(model.canSend == false)
    #expect(await model.send() == nil && host.calls.isEmpty)
    await model.choose(folder: "/w/api")
    #expect(model.canSend)
    model.text = "  \n"
    #expect(model.canSend == false)
    model.text = "hello"
    model.agent = nil
    #expect(model.canSend == false)
}

@MainActor @Test func sendingMakesOneOpenWithThePlanAndNothingElse() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    model.text = " fix the bug \n"
    let id = await model.send()
    #expect(id == opened)
    #expect(host.calls == ["open claude /w/api"])
    #expect(host.plans == [SessionPlan(agent: "claude", folder: "/w/api", text: "fix the bug")])
    #expect(model.text == "" && model.refusal == nil && model.sending == false)
    // the message goes to the conversation that shows the session, once
    #expect(model.takeFirstMessage(of: opened) == "fix the bug" && model.takeFirstMessage(of: opened) == nil)
}

@MainActor @Test func aRefusedOpenIsSaidInTheDraftAndKeepsTheMessage() async {
    let host = FakeChat()
    host.refuse["open"] = ControlError.remote(Refusal(code: "agent.notLoggedIn", params: ["agent": "claude"], text: "claude is not logged in; run claude once to log in"))
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    model.text = "hello"
    #expect(await model.send() == nil)
    #expect(model.refusal?.text == "claude is not logged in; run claude once to log in" && model.text == "hello")
    #expect(host.calls == ["open claude /w/api"])
    #expect(signInLine(refusal: model.refusal ?? .words(""), bundle: english.bundle, locale: english.locale) != nil)
}

@MainActor @Test func aHostThatDoesNotListPlanIsSaidToBeOlderAndSendsNothing() async {
    let host = FakeChat()
    host.capabilities = [.githubRepos]
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    model.text = "hello"
    #expect(model.hostOlder && model.canSend == false && model.olderHostNotice.contains("Restart"))
    #expect(await model.send() == nil)
    #expect(host.calls.isEmpty && model.text == "hello")
}

@MainActor @Test func theSendAsksTheHostForPlanAgainSoAHostReplacedByAnOlderOneIsFoundOut() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    model.text = "hello"
    #expect(model.hostOlder == false && model.canSend)
    host.capabilities = []
    #expect(await model.send() == nil)
    #expect(model.hostOlder && host.calls.isEmpty && model.text == "hello")
}

@MainActor @Test func aHostThatCannotStartStopsTheSendBeforeOpen() async {
    let host = FakeChat()
    let model = await draft(host, hostStarts: false)
    await model.choose(folder: "/w/api")
    model.text = "hello"
    #expect(await model.send() == nil)
    #expect(model.refusal == .hostNotRunning && host.calls.isEmpty && model.text == "hello")
}

@MainActor @Test func aHostThatGoesAwayIsLoggedAndSaidInWords() async {
    let host = FakeChat()
    host.refuse["open"] = ControlError.closed
    var logged: [String] = []
    let model = await draft(host, log: { logged.append($0) })
    await model.choose(folder: "/w/api")
    model.text = "hello"
    #expect(await model.send() == nil)
    #expect(model.refusal == .hostNotAnswering && logged.count == 1)
}

@Test func theClientOpensWithThePlanInsideJSONStringsAndReadsTheNewId() async throws {
    var lines: [String] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":1,\"pid\":1,\"startedAt\":0,\"version\":\"x\",\"capabilities\":[\"plan\"]}\n")
        guard let line = connection.readLine(), let id = (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["id"] as? Int else { return }
        lines.append(line)
        connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"session\":{\"id\":\"\(opened)\",\"agent\":\"claude\"},\"options\":[]}}\n")
    }
    defer { server.stop() }
    let plan = SessionPlan(agent: "claude", folder: "/w/\"odd\"\n/dir", options: ["model": "haiku"], text: "say \"hi\"\nthen stop")
    let id = try await SessionsClient(socketPath: { server.path }).open(plan: plan)
    #expect(id == opened)
    let sent = try #require(lines.first.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] })
    #expect(sent["cmd"] as? String == "open" && sent.keys.sorted() == ["cmd", "id", "plan"])
    let wired = try #require(sent["plan"] as? [String: Any])
    #expect(wired["agent"] as? String == "claude" && wired["text"] as? String == "say \"hi\"\nthen stop" && wired["options"] as? [String: String] == ["model": "haiku"])
    #expect(wired["workspace"] as? [String: String] == ["kind": "folder", "folder": "/w/\"odd\"\n/dir"] && wired["branch"] == nil && wired["worktree"] == nil)
}

@Test func aProjectPlanGoesOnTheWireWithItsNameAndNoBranchNorWorktree() async throws {
    var lines: [String] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":1,\"pid\":1,\"startedAt\":0,\"version\":\"x\",\"capabilities\":[\"plan\"]}\n")
        guard let line = connection.readLine(), let id = (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["id"] as? Int else { return }
        lines.append(line)
        connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"session\":{\"id\":\"\(opened)\",\"agent\":\"claude\"},\"options\":[]}}\n")
    }
    defer { server.stop() }
    _ = try await SessionsClient(socketPath: { server.path }).open(plan: SessionPlan(agent: "claude", workspace: .newProject("my-app"), text: "hi"))
    let sent = try #require(lines.first.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] })
    let wired = try #require(sent["plan"] as? [String: Any])
    #expect(wired["workspace"] as? [String: String] == ["kind": "project", "name": "my-app"] && wired["branch"] == nil && wired["worktree"] == nil)
}

// MARK: the worktree half

@MainActor @Test func choosingAFolderAsksTheHostWhatItIsAndTheSentenceAndWarningFollow() async {
    let host = FakeChat()
    host.workspaces["/w/dirty"] = WorkspaceInfo(folder: "/w/dirty", branch: "feat/x", defaultBranch: "main", dirty: 2, branches: [.init(name: "feat/x", remote: false)])
    host.workspaces["/w/plain"] = WorkspaceInfo(folder: "/w/plain", git: false)
    let model = await draft(host)
    await model.choose(folder: "/w/dirty")
    #expect(model.sentence == "Work in dirty on the base folder (feat/x)" && model.offersWorktree)
    #expect(model.warning == "2 uncommitted files in the folder. A worktree keeps them out of the agent's way.")
    await model.choose(folder: "/w/plain")
    #expect(model.sentence == "Work in plain in the folder (not a git repository: no worktree)" && model.offersWorktree == false && model.warning == nil)
    // no worktree to switch to
    await model.useWorktree(true)
    #expect(model.worktree == false)
}

@MainActor @Test func aFolderTheHostWillNotReadIsSaidInWordsAndTheDraftStillWorksInIt() async {
    let host = FakeChat()
    host.refuse["workspace"] = ControlError.remote(.words("That folder is inside Carrier's own folders"))
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    #expect(model.workspaceProblem == "That folder is inside Carrier's own folders" && model.workspace == nil)
    #expect(model.sentence == "Work in api on the base folder" && model.offersWorktree == false)
}

@MainActor @Test func switchingToAWorktreeTakesTheHostsSuggestedNameAndTheCheckedOutBranch() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    #expect(model.worktree && model.worktreeName == "brave-marine-aiur" && model.nameState == .free && model.startBranch == "main")
    // the setting says Remote when the file says nothing, so the branch is cut from its copy on origin
    #expect(model.sentence == "Work in api in a new worktree carrier/brave-marine-aiur from origin/main")
    // the uncommitted files are kept out of the way by the worktree: no warning in this mode
    #expect(model.warning == nil)
    // back to the base folder and again: the name stays
    await model.useWorktree(false)
    await model.useWorktree(true)
    #expect(model.worktreeName == "brave-marine-aiur")
}

@MainActor @Test func theRollAsksForAnotherNameAndAFailureIsSaidAsTheNamesState() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    await model.rollName()
    #expect(model.worktreeName == "keen-ghost-char" && model.nameState == .free)
    host.refuse["suggestName"] = ControlError.remote(.words("Every name that was tried (50) is already taken; type one instead"))
    await model.rollName()
    #expect(model.nameState == .problem("Every name that was tried (50) is already taken; type one instead") && model.canSend == false)
}

@MainActor @Test func aTypedNameIsCheckedAfterAPauseAndATakenOneShowsTheHostsReason() async {
    let host = FakeChat()
    host.taken["fix-login"] = NameCheck(valid: true, free: false, reason: "A branch called carrier/fix-login already exists")
    var waits: [Duration] = []
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, sleep: { waits.append($0) }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    // the suggestion is the host's own: it is not asked about again
    await model.verifyName()
    #expect(host.calls.contains("checkName brave-marine-aiur") == false && waits.isEmpty)
    model.worktreeName = "fix-login"
    await model.verifyName()
    #expect(waits == [.milliseconds(400)] && host.calls.last == "checkName fix-login")
    #expect(model.nameState == .problem("A branch called carrier/fix-login already exists"))
    model.text = "hi"
    #expect(model.canSend == false)
    model.worktreeName = "fix-logout"
    await model.verifyName()
    #expect(model.nameState == .free && model.canSend)
}

@MainActor @Test func aNameTypedOverWhileItWasBeingCheckedDropsTheOlderAnswer() async {
    let host = FakeChat()
    host.taken["one"] = NameCheck(valid: true, free: false, reason: "taken")
    var typeOver: (() -> Void)?
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, sleep: { _ in typeOver?() }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    typeOver = { model.worktreeName = "two" }
    model.worktreeName = "one"
    // the person types "two" during the pause: the answer about "one" is not shown, and "two" is checked when the view asks again
    await model.verifyName()
    #expect(model.nameState == .checking)
    typeOver = nil
    await model.verifyName()
    #expect(model.nameState == .free)
}

@MainActor @Test func theHostCannotBeAskedToCheckANameIsSaidInWords() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.worktreeName = "typed"
    host.refuse["checkName"] = ControlError.closed
    await model.verifyName()
    #expect(model.nameState == .problem("The sessions service is not answering"))
}

@MainActor @Test func theBranchToStartFromCanBePickedAndFetchNowRefreshesTheLists() async {
    let host = FakeChat()
    host.fetched = WorkspaceInfo(
        folder: "/w/api", branch: "main", defaultBranch: "main", branches: [.init(name: "main", remote: false), .init(name: "origin/main", remote: true), .init(name: "origin/new", remote: true)],
        fetchedAt: 1_792_007_200_000)
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    #expect(model.picker(query: "")?.remote.map(\.name) == ["origin/main"] && model.picker(query: "")?.fetched == "Never fetched")
    model.choose(startBranch: "origin/main")
    #expect(model.startBranch == "origin/main" && model.sentence.hasSuffix("from origin/main"))
    await model.fetchNow()
    #expect(model.picker(query: "")?.remote.map(\.name) == ["origin/main", "origin/new"] && model.fetchProblem == nil)
    #expect(model.startBranch == "origin/main", "a pick survives the fetch")
    host.refuse["fetch"] = ControlError.remote(.words("The fetch of origin failed"))
    await model.fetchNow()
    #expect(model.fetchProblem == "The fetch of origin failed" && model.fetching == false)
}

@MainActor @Test func aDetachedFolderWithNoDefaultBranchAsksForTheBranchBeforeSending() async {
    let host = FakeChat()
    host.workspaces["/w/api"] = WorkspaceInfo(folder: "/w/api", branches: [.init(name: "x", remote: false)])
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.text = "hi"
    #expect(model.startBranch == nil && model.canSend == false && model.sentence.hasSuffix("from …"))
    model.choose(startBranch: "x")
    #expect(model.canSend)
}

@MainActor @Test func sendingInAWorktreeOpensWithTheWorktreeRequestAndTheBaseFolderWithNone() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    model.text = "one"
    #expect(await model.send() == opened)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.choose(startBranch: "origin/main")
    model.worktreeName = "my-fix"
    model.text = "two"
    #expect(await model.send() == opened)
    #expect(host.plans.map(\.worktree) == [nil, WorktreeRequest(from: "origin/main", name: "my-fix")] && host.plans.map(\.text) == ["one", "two"])
    #expect(host.calls == ["open claude /w/api", "open claude /w/api"])
}

@MainActor @Test func pickingAnotherBranchSaysTheFolderBranchWillChangeAndSendsItInThePlan() async {
    let host = FakeChat()
    host.workspaces["/w/clean"] = WorkspaceInfo(folder: "/w/clean", branch: "main", dirty: 0, branches: [.init(name: "main", remote: false), .init(name: "feat/x", remote: false)])
    let model = await draft(host)
    await model.choose(folder: "/w/clean")
    // nothing picked, or the checked-out branch picked: the folder keeps its branch and says nothing
    #expect(branchStep(model) == nil && model.branchChange == nil)
    model.choose(startBranch: "main")
    #expect(branchStep(model) == nil)
    model.choose(startBranch: "feat/x")
    #expect(branchStep(model)?.parts == [.text("Switches the folder from "), .code("main"), .text(" to "), .code("feat/x"), .text(" when you send.")])
    #expect(model.warning == nil)
    model.text = "go"
    #expect(await model.send() == opened)
    #expect(host.plans.map(\.branch) == ["feat/x"] && host.plans.map(\.worktree) == [nil])
}

/// The step that says the folder's branch will be switched, nil when it will not.
@MainActor private func branchStep(_ model: NewSessionModel) -> SendStep? { model.sendSteps.first { $0.title == "Change the folder's branch" } }

@MainActor @Test func aFolderWithUncommittedChangesWarnsThatTheBranchChangeWillFailAndSendingIsStillAllowed() async {
    let host = FakeChat()
    host.workspaces["/w/dirty"] = WorkspaceInfo(folder: "/w/dirty", branch: "main", dirty: 2, branches: [.init(name: "main", remote: false), .init(name: "feat/x", remote: false)])
    let model = await draft(host)
    await model.choose(folder: "/w/dirty")
    // no change picked: the worktree way out is offered
    #expect(model.warning == "2 uncommitted files in the folder. A worktree keeps them out of the agent's way.")
    model.choose(startBranch: "feat/x")
    #expect(branchStep(model)?.parts == [.text("Switches the folder from "), .code("main"), .text(" to "), .code("feat/x"), .text(" when you send.")])
    #expect(model.warning == "2 uncommitted files in the folder, so changing its branch will fail and it keeps the branch it is on. Save the work first, or use a worktree.")
    model.text = "go"
    #expect(model.canSend)
    // a worktree is cut from the pick and changes no folder: no branch change, and the pick is the worktree's start
    await model.useWorktree(true)
    #expect(branchStep(model) == nil && model.warning == nil)
    model.worktreeName = "my-fix"
    #expect(await model.send() == opened)
    #expect(host.plans.map(\.branch) == [nil] && host.plans.map(\.worktree) == [WorktreeRequest(from: "feat/x", name: "my-fix")])
}

@Test func thePlanPutsTheBranchOnTheWireWithNoWorktree() async throws {
    var lines: [String] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":1,\"pid\":1,\"startedAt\":0,\"version\":\"x\",\"capabilities\":[\"plan\"]}\n")
        guard let line = connection.readLine(), let id = (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["id"] as? Int else { return }
        lines.append(line)
        connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"session\":{\"id\":\"\(opened)\"},\"options\":[]}}\n")
    }
    defer { server.stop() }
    _ = try await SessionsClient(socketPath: { server.path }).open(plan: SessionPlan(agent: "claude", folder: "/w/api", branch: "feat/x", text: "hi"))
    let sent = try #require(lines.first.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] })
    let wired = try #require(sent["plan"] as? [String: Any])
    #expect(wired["branch"] as? String == "feat/x" && wired["worktree"] == nil)
}

@MainActor @Test func aRefusedWorktreeIsSaidInTheDraftAndKeepsTheMessageAndTheChoice() async {
    let host = FakeChat()
    host.refuse["open"] = ControlError.remote(.words("A folder for that worktree already exists"))
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.text = "hello"
    #expect(await model.send() == nil)
    #expect(model.refusal?.text == "A folder for that worktree already exists" && model.text == "hello" && model.worktree && model.worktreeName == "brave-marine-aiur")
}

@MainActor @Test func choosingAnotherFolderStartsTheWorktreeChoiceOver() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.choose(startBranch: "origin/main")
    await model.choose(folder: "/w/web")
    #expect(model.worktree == false && model.worktreeName.isEmpty && model.startBranch == "main" && model.nameState == .suggesting)
}

@MainActor @Test func theWorkspaceIsBlankAfterLoadWhateverWasChosenBeforeAndTheTextStays() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.choose(startBranch: "origin/main")
    model.text = "half a thought"
    await model.load()
    #expect(model.folder == nil && model.workspace == nil && model.worktree == false && model.worktreeName.isEmpty && model.picked == nil && model.text == "half a thought")
    #expect(model.sentence == "Work in Choose a workspace… on the base folder")
}

@MainActor @Test func theClearButtonDropsTheWorkspaceAndWhatDependsOnItButKeepsTheText() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.choose(startBranch: "origin/main")
    model.text = "hello"
    model.clearWorkspace()
    #expect(model.folder == nil && model.workspace == nil && model.worktree == false && model.worktreeName.isEmpty && model.picked == nil && model.canSend == false)
    #expect(model.text == "hello")
}

@MainActor @Test func afterASendTheDraftIsBlankSoTheNextSendDoesNotCarryTheOldWorkspaceOrWorktree() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.text = "first"
    #expect(await model.send() == opened)
    #expect(model.folder == nil && model.worktree == false && model.worktreeName.isEmpty && model.text.isEmpty)
    model.text = "second"
    #expect(model.canSend == false)
    #expect(await model.send() == nil)
    #expect(host.calls.filter { $0.hasPrefix("open") }.count == 1)
}

// MARK: the client

@Test func theFixtureHostAnswersTheWorktreeRequestsFromTheGoldenFiles() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let git = try await host.workspace("/Users/dev/carrier")
    #expect(git.git && git.dirty == 3 && git.branch == "main")
    #expect(try await host.workspace("/Users/dev/web").branch == nil)
    #expect(try await host.workspace("/Users/dev/notes").git == false)
    #expect(try await host.workspace("/somewhere/else").git == false)
    #expect(try await host.fetch("/Users/dev/carrier", ifStale: false).fetchedAt == 1_792_007_200_000)
    #expect(try await host.fetch("/Users/dev/carrier", ifStale: true).branches.first?.behind == 12, "the fixture host takes ifStale and answers as a current one")
    await #expect(throws: ControlError.remote(Refusal(code: "workspace.notGit", text: "That folder is not a git repository"))) { try await host.fetch("/Users/dev/notes", ifStale: true) }
    await #expect(throws: ControlError.remote(Refusal(code: "workspace.fetchFailed", text: "The fetch of origin failed"))) { try await host.fetch("/Users/dev/work/web", ifStale: true) }
    #expect(try await host.suggestName("/Users/dev/carrier") == "brave-marine-aiur")
    #expect(try await host.suggestName("/Users/dev/carrier") == "keen-ghost-char")
    #expect(try await host.checkName("/Users/dev/carrier", "fix-login") == NameCheck(valid: true, free: false, reason: "A branch called carrier/fix-login already exists"))
    #expect(try await host.checkName("/Users/dev/carrier", "free-name") == NameCheck(valid: true, free: true))
}

@Test func openingInAWorktreeThroughTheFixtureHostMakesASessionThatIsListedWithItsBranch() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    func plan(_ folder: String, _ worktree: WorktreeRequest?) -> SessionPlan { SessionPlan(agent: "claude", folder: folder, worktree: worktree, text: "hello") }
    let id = try await host.open(plan: plan("/Users/dev/carrier", WorktreeRequest(from: "origin/main", name: "my-fix")))
    let made = try #require(try await host.list(archived: false).first { $0.id == id })
    #expect(made.workspace == SessionRecord.Workspace(base: "/Users/dev/carrier", branch: "carrier/my-fix", from: "origin/main") && made.folder.hasSuffix("/my-fix"))
    #expect(try await host.events(id, after: 0, limit: 10).events.map(\.kind) == ["step", "step", "user"])
    // refused as the host does
    await #expect(throws: ControlError.remote(Refusal(code: "worktree.startNotListed", text: "The branch to start from is not one this repository lists"))) {
        try await host.open(plan: plan("/Users/dev/carrier", WorktreeRequest(from: "nope", name: "x")))
    }
    await #expect(throws: ControlError.remote(Refusal(code: "worktree.name.branchExists", text: "A branch called carrier/fix-login already exists"))) {
        try await host.open(plan: plan("/Users/dev/carrier", WorktreeRequest(from: "main", name: "fix-login")))
    }
    await #expect(throws: ControlError.remote(Refusal(code: "worktree.notGit", text: "Worktrees need a git repository"))) {
        try await host.open(plan: plan("/Users/dev/notes", WorktreeRequest(from: "main")))
    }
}

@Test func theClientPutsTheWorktreeRequestOnTheWireInsideJSONStrings() async throws {
    var lines: [String] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":1,\"pid\":1,\"startedAt\":0,\"version\":\"x\",\"capabilities\":[\"plan\"]}\n")
        guard let line = connection.readLine(), let id = (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["id"] as? Int else { return }
        lines.append(line)
        connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"session\":{\"id\":\"\(opened)\"},\"options\":[]}}\n")
    }
    defer { server.stop() }
    _ = try await SessionsClient(socketPath: { server.path }).open(plan: SessionPlan(agent: "claude", folder: "/w/api", worktree: WorktreeRequest(from: "origin/feat\"x\"", name: "my-fix"), text: "hi"))
    let sent = try #require(lines.first.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] })
    let wired = try #require(sent["plan"] as? [String: Any])
    #expect(wired["branch"] as? String == "origin/feat\"x\"" && wired["worktree"] as? [String: String] == ["name": "my-fix"])
}

@Test func aSessionInTheBaseFolderIsListedByTheRealHostAsKindFolderAndDecodesWithNoWorkspace() throws {
    let json = """
    {"id":"a","agent":"claude","harness":"claude","folder":"/w/api","workspace":{"kind":"folder"},"title":null,"state":"idle","createdAt":1,"lastActiveAt":2,"archived":false,"live":false}
    """
    #expect(try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8)).workspace == nil)
}

// The sheet New session opens: what choosing fills, the repository chosen and the clone when the message is sent.

private func projectsRoot(_ names: [String]) throws -> String {
    let root = NSTemporaryDirectory() + "chooser-\(UUID().uuidString)"
    for name in names { try FileManager.default.createDirectory(atPath: root + "/" + name, withIntermediateDirectories: true) }
    return root
}

@MainActor private func chosenDraft(_ host: FakeChat, projects: String = "/nowhere") async -> NewSessionModel {
    host.projectsFolder = projects
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.openPicker()
    return model
}

/// Waits (briefly) for something a task started in the background to happen.
@MainActor private func settle(_ done: () -> Bool) async {
    for _ in 0..<500 where done() == false { try? await Task.sleep(for: .milliseconds(2)) }
}

/// What the sheet New session opens lists for `query`, as the app draws it, with the projects the test gives and the person's repositories.
@MainActor private func sheet(_ model: NewSessionModel, _ query: String = "", projects: [ProjectRow] = [], repos: [String] = []) -> ProjectSheetState {
    var github = ProjectSheetGithub(defaultParent: model.projectsPath)
    github.repos = repos.map { AvailableRepo(name: $0, isPrivate: false) }
    return projectSheetState(mode: .newSession, query: query, projects: projects, github: github, home: "/Users/nobody")
}

@MainActor @Test func theSheetListsTheProjectsThatAreNotHiddenFirstThenTheRepositoriesThatAreNotProjects() async {
    let host = FakeChat()
    let model = await chosenDraft(host)
    await model.openPicker()
    let projects = [
        ProjectRow(path: "/w/api", name: "API", repo: "acme/api"),
        ProjectRow(path: "/w/old", name: "Old", repo: nil, hidden: true),
    ]
    let state = sheet(model, projects: projects, repos: ["acme/web", "vemec/encaja"])
    #expect(state.sections.map(\.title) == ["Projects", "Your repositories"])
    // the project shows with its tile, its repository and folder; the hidden one is not offered, and no folder used lately is suggested
    #expect(state.sections[0].items.map(\.title) == ["API"] && state.sections[0].items.map(\.detail) == ["acme/api · /w/api"])
    #expect(state.sections[0].items[0].tile == projects[0].tile)
    // the repository that is a project is among the projects only
    #expect(state.sections[1].items.map(\.title) == ["acme/web", "vemec/encaja"])
    #expect(state.items.map(\.actionTitle) == ["Use", "Use", "Use"])
}

@MainActor @Test func choosingFromTheSheetOnlyFillsThePlanAndNothingIsClonedMadeOrWrittenBeforeTheFirstMessage() async throws {
    let root = try projectsRoot([])
    defer { try? FileManager.default.removeItem(atPath: root) }
    let host = FakeChat()
    host.branchesOf["acme/web"] = RepoBranches(defaultBranch: "main", branches: ["main"])
    let model = await chosenDraft(host, projects: root)
    await model.openPicker()
    let project = ProjectRow(path: "/w/api", name: "API", repo: "acme/api")

    // a project and a typed folder fill the plan with a folder
    await model.choose(try #require(sheet(model, projects: [project]).sections.first?.items.first))
    #expect(model.folder == "/w/api" && model.repo == nil && model.newProject == nil)
    await model.choose(try #require(sheet(model, "/Users/nobody/elsewhere").firstResult))
    #expect(model.folder == "/Users/nobody/elsewhere" && model.repo == nil)

    // a repository to clone fills it with a repository and says when it is cloned: the destination is the projects folder, and Choose… is not offered
    let repo = try #require(sheet(model, "acme/web").firstResult)
    #expect(repo.destination?.line == "Cloned into \(root)/acme/web when you send the first message" && repo.destination?.canChoose == false)
    await model.choose(repo)
    #expect(model.repo == "acme/web" && model.toClone && model.folder == root + "/acme/web")

    // a new project fills it with a new project
    model.choose(newProject: "my-idea")
    #expect(model.newProject == "my-idea" && model.folder == root + "/local/my-idea" && model.repo == nil)

    // nothing was asked of the host but what the draft shows, nothing was cloned or made, and nothing was written
    #expect(host.calls.isEmpty)
    #expect(FileManager.default.fileExists(atPath: root + "/acme") == false && FileManager.default.fileExists(atPath: root + "/local") == false)
    #expect(host.plans.isEmpty)

    // the first message is what sends the plan
    model.text = "hello"
    #expect(await model.send() == opened)
    #expect(host.plans == [SessionPlan(agent: "claude", workspace: .newProject("my-idea"), text: "hello")])
}

@MainActor @Test func aFolderThatIsNotAProjectOnlyFillsThePlanAndWritesNothingUntilTheFirstMessage() async throws {
    let carrier = NSTemporaryDirectory() + "carrier-" + UUID().uuidString
    let folder = NSTemporaryDirectory() + "plain-" + UUID().uuidString
    try FileManager.default.createDirectory(atPath: carrier, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: folder)
    }
    let file = ProjectsFile(folder: carrier)
    let host = FakeChat()
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, projects: projectsModel(CloneHost(writing: carrier), repo: { _ in nil }), bundle: english.bundle, locale: english.locale)
    await model.choose(folder: folder)
    // the folder is the plan's: no entry yet (the host writes it when the first message is prepared), and nothing to press to add it
    #expect(model.folder == folder && model.workspaceProblem == nil)
    #expect(try file.read().isEmpty)
}

@MainActor @Test func aFolderThatIsACloneOfAProjectsRepositoryChoosesThatProjectAndWritesNothing() async throws {
    let carrier = NSTemporaryDirectory() + "carrier-" + UUID().uuidString
    let work = NSTemporaryDirectory() + "work-" + UUID().uuidString
    try FileManager.default.createDirectory(atPath: carrier, withIntermediateDirectories: true)
    for name in ["mine", "copy"] { try FileManager.default.createDirectory(atPath: work + "/" + name, withIntermediateDirectories: true) }
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    let file = ProjectsFile(folder: carrier)
    try Data(#"{"projects":[{"path":"\#(work)/mine","origin":"added"}]}"#.utf8).write(to: file.url)
    let remote: (String) -> String? = { $0.hasSuffix("/mine") || $0.hasSuffix("/copy") ? "acme/web" : nil }
    let before = try Data(contentsOf: file.url)
    let host = FakeChat()
    host.workspaces[work + "/copy"] = WorkspaceInfo(folder: work + "/copy", repo: .init(owner: "acme", name: "web"))
    let projects = projectsModel(CloneHost(writing: carrier), repo: remote)
    await projects.refresh()
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, projects: projects, bundle: english.bundle, locale: english.locale)
    await model.choose(folder: work + "/copy")
    #expect(model.folder == work + "/mine" && model.workspaceProblem == nil)
    #expect(try Data(contentsOf: file.url) == before)
}

@MainActor @Test func aFolderWhoseWorktreeFolderIsAnotherProjectsIsRefusedWithTheReasonAndNothingIsChosen() async throws {
    let carrier = NSTemporaryDirectory() + "carrier-" + UUID().uuidString
    let work = NSTemporaryDirectory() + "work-" + UUID().uuidString
    try FileManager.default.createDirectory(atPath: carrier, withIntermediateDirectories: true)
    for name in ["a/app", "b/app", "c/other"] { try FileManager.default.createDirectory(atPath: work + "/" + name, withIntermediateDirectories: true) }
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    let file = ProjectsFile(folder: carrier)
    try Data(#"{"projects":[{"path":"\#(work)/a/app","origin":"added"}]}"#.utf8).write(to: file.url)
    let projects = projectsModel(CloneHost(writing: carrier), repo: { _ in nil })
    await projects.refresh()
    let model = NewSessionModel(host: FakeChat(), hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, projects: projects, bundle: english.bundle, locale: english.locale)
    await model.choose(folder: work + "/b/app")
    #expect(model.workspaceProblem == "The worktrees of app already use the folder local/app; two projects cannot share it" && model.workspace == nil)
    // a folder that is a project already is used as it is, and another with a free name is chosen
    await model.choose(folder: work + "/a/app")
    #expect(model.workspaceProblem == nil && model.folder == work + "/a/app")
    await model.choose(folder: work + "/c/other")
    #expect(model.workspaceProblem == nil && model.folder == work + "/c/other")
}

@MainActor @Test func choosingARepositoryToCloneOnlyFillsThePlanWithGitHubsBranchesAndTouchesNothing() async {
    let host = FakeChat()
    host.branchesOf["AshuLab/carrier"] = RepoBranches(defaultBranch: "main", branches: ["main", "feat/x"])
    let model = await chosenDraft(host)
    await model.choose(folder: "/w/api")
    await model.choose(repo: "AshuLab/carrier")
    // nothing was cloned, nothing was written, and nothing was asked of the folder, which is not there
    #expect(host.branchCalls == ["AshuLab/carrier"])
    #expect(model.repo == "AshuLab/carrier" && model.toClone && model.folder == "/nowhere/AshuLab/carrier")
    #expect(model.workspace?.branches.map(\.name) == ["main", "feat/x"] && model.workspace?.branch == "main" && model.startBranch == "main")
    #expect(model.picker(query: "")?.local.map(\.name) == ["main", "feat/x"])
    #expect(model.sentence == "Work in carrier on the base folder (main)" && model.offersWorktree && model.canSend == false)
    #expect(model.sendSteps == [SendStep(
        icon: .download, title: "Download the repository", parts: [.text("When you send, Carrier downloads "), .code("AshuLab/carrier"), .text(" from GitHub into "), .code(model.projectsPath), .text(". Only this first time: later sessions reuse that copy.")], help: "/nowhere/AshuLab/carrier")])
    // a fresh clone has no uncommitted changes, and nothing is said of the folder's branch
    #expect(model.warning == nil && branchStep(model) == nil)
    model.choose(startBranch: "feat/x")
    #expect(branchStep(model) == nil && model.warning == nil)
}

@MainActor @Test func aWorktreeForARepositoryToCloneGetsAGeneratedNameAtOnceAndTheHostIsNotAskedForOne() async {
    let host = FakeChat()
    host.branchesOf["AshuLab/carrier"] = RepoBranches(defaultBranch: "main", branches: ["main", "feat/x"])
    let model = await chosenDraft(host)
    await model.choose(repo: "AshuLab/carrier")
    await model.useWorktree(true)
    #expect(model.worktree && model.nameState == .free && host.names.count == 2)
    #expect(model.worktreeName.split(separator: "-").count == 3)
    model.choose(startBranch: "feat/x")
    model.text = "hello"
    #expect(model.canSend)
    await model.verifyName()
    await model.fetchNow()
    #expect(host.calls.isEmpty && model.fetchProblem == nil)
    #expect(model.worktreeRequest == WorktreeRequest(from: "feat/x", name: model.worktreeName))
    // ↻ makes another one here, with no folder to ask the host about
    await model.rollName()
    #expect(model.worktreeName.split(separator: "-").count == 3 && host.calls.isEmpty)
    // a typed name is the host's to check when it makes the worktree
    model.worktreeName = "my-fix"
    #expect(model.worktreeRequest == WorktreeRequest(from: "feat/x", name: "my-fix"))
}

@MainActor @Test func sendingARepositoryPlanCarriesTheRepoTheBranchAndAWorktreeWithItsGeneratedName() async {
    let host = FakeChat()
    host.branchesOf["AshuLab/carrier"] = RepoBranches(defaultBranch: "main", branches: ["main", "feat/x"])
    let model = await chosenDraft(host)
    await model.choose(repo: "AshuLab/carrier")
    model.choose(startBranch: "feat/x")
    model.text = "hello"
    #expect(await model.send() == opened)
    #expect(host.plans == [SessionPlan(agent: "claude", workspace: .repo("AshuLab/carrier"), branch: "feat/x", text: "hello")])
    #expect(model.repo == nil && model.folder == nil)
    await model.choose(repo: "AshuLab/carrier")
    await model.useWorktree(true)
    model.choose(startBranch: "feat/x")
    model.text = "again"
    let name = model.worktreeName
    _ = await model.send()
    #expect(host.plans.last == SessionPlan(agent: "claude", workspace: .repo("AshuLab/carrier"), worktree: WorktreeRequest(from: "feat/x", name: name), text: "again"))
    #expect(host.plans.last?.wire.contains("\"name\":\"\(name)\"") == true && host.plans.last?.wire.contains("\"kind\":\"repo\",\"repo\":\"AshuLab\\/carrier\"") == true)
}

@MainActor @Test func choosingARepositoryThatIsAProjectPastedInAnyFormUsesItsFolderAndClonesNothing() async throws {
    let project = ProjectRow(path: "/w/api", name: "api", repo: "acme/api")
    for form in ["git@github.com:acme/api.git", "https://github.com/ACME/api.git/", "acme/api"] {
        let host = FakeChat()
        let model = await draft(host)
        let sheet = projectSheetState(mode: .newSession, query: form, projects: [project], github: ProjectSheetGithub(defaultParent: "/nowhere"), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
        let result = try #require(sheet.firstResult)
        #expect(result.kind == .existingProject(project), Comment(rawValue: form))
        await model.choose(result)
        #expect(model.folder == "/w/api" && model.repo == nil && model.toClone == false, Comment(rawValue: form))
        #expect(host.branchCalls.isEmpty, Comment(rawValue: form))
    }
}

@MainActor @Test func aRepositoryAlreadyInTheProjectsFolderIsReadLocallyAndFetchedWhenTheMessageIsSent() async throws {
    let root = try projectsRoot(["AshuLab/carrier"])
    defer { try? FileManager.default.removeItem(atPath: root) }
    let host = FakeChat()
    host.workspaces[root + "/AshuLab/carrier"] = WorkspaceInfo(folder: root + "/AshuLab/carrier", branch: "main", defaultBranch: "main", dirty: 3, branches: [.init(name: "main", remote: false), .init(name: "origin/feat", remote: true)])
    let model = await chosenDraft(host, projects: root)
    await model.choose(repo: "AshuLab/carrier")
    #expect(host.branchCalls.isEmpty && model.toClone == false && model.repo == "AshuLab/carrier")
    #expect(model.folder == root + "/AshuLab/carrier" && model.workspace?.dirty == 3 && model.warning != nil)
    #expect(model.sendSteps.map(\.parts) == [[.text("Updates "), .code("AshuLab/carrier"), .text(" from GitHub first")]])
    model.text = "hello"
    _ = await model.send()
    #expect(host.plans.count == 1 && host.plans[0].folder == nil)
}

@MainActor @Test func aRepositoryThatGitHubWillNotListStillWorksOnItsDefaultBranchAndSaysWhy() async {
    let host = FakeChat()
    host.refuse["repoBranches"] = ControlError.remote(.words("GitHub could not be reached; check the network connection"))
    let model = await chosenDraft(host)
    await model.choose(repo: "AshuLab/carrier")
    #expect(model.workspaceProblem == "GitHub could not be reached; check the network connection" && model.workspace == nil && model.offersWorktree == false)
    model.text = "hello"
    #expect(model.canSend && model.loadingBranches == false)
    // a name that is not a repository is not taken
    await model.choose(repo: "../x")
    #expect(model.repo == "AshuLab/carrier")
}

@MainActor @Test func theBranchesAreAPartialListWhenGitHubSaysThereAreMoreAndTheDefaultIsAlwaysThere() async {
    let host = FakeChat()
    host.branchesOf["AshuLab/api"] = RepoBranches(defaultBranch: "trunk", branches: ["a", "b"], hasMore: true)
    let model = await chosenDraft(host)
    await model.choose(repo: "AshuLab/api")
    #expect(model.branchesPartial && model.workspace?.branches.map(\.name) == ["trunk", "a", "b"])
    await model.choose(folder: "/w/api")
    #expect(model.branchesPartial == false && model.repo == nil && model.toClone == false)
}

@MainActor @Test func aCancelledRepositoryPlanComesBackInTheDraftWithItsBranchAndWorktree() async {
    let host = FakeChat()
    host.branchesOf["AshuLab/carrier"] = RepoBranches(defaultBranch: "main", branches: ["main", "feat/x"])
    let model = await chosenDraft(host)
    model.restore(SessionPlan(agent: "claude", workspace: .repo("AshuLab/carrier"), worktree: WorktreeRequest(from: "feat/x"), text: "again"))
    await model.load()
    #expect(model.repo == "AshuLab/carrier" && model.toClone && model.worktree && model.startBranch == "feat/x" && model.text == "again" && model.worktreeName.isEmpty == false)
}

@MainActor @Test func choosingAProjectOnlyFillsThePlanAndOffersNoWorktreeNorBranch() async {
    let host = FakeChat()
    let model = await chosenDraft(host)
    model.choose(newProject: "my-idea")
    #expect(host.calls.isEmpty)
    #expect(model.newProject == "my-idea" && model.folder == "/nowhere/local/my-idea")
    #expect(model.projectNote == "/nowhere/local/my-idea will be created, with git ready, when the message is sent.")
    #expect(model.sentence == "Work in my-idea in the folder (new project, no commits yet: no worktree)")
    #expect(model.offersWorktree == false && model.warning == nil && branchStep(model) == nil && model.picked == nil)
    await model.useWorktree(true)
    #expect(model.worktree == false && model.workspaceProblem == nil)
    model.clearWorkspace()
    #expect(model.newProject == nil && model.folder == nil && model.projectNote == nil)
}

@MainActor @Test func sendingAProjectPlanAsksTheHostForTheProjectStepAndNothingElse() async {
    let host = FakeChat()
    let model = await chosenDraft(host)
    model.choose(newProject: "my-idea")
    model.text = "build it"
    #expect(await model.send() == opened)
    #expect(host.plans == [SessionPlan(agent: "claude", workspace: .newProject("my-idea"), text: "build it")])
    #expect(model.newProject == nil && model.folder == nil)
}

@MainActor @Test func aCancelledProjectPlanComesBackInTheDraft() async {
    let model = await chosenDraft(FakeChat())
    model.restore(SessionPlan(agent: "claude", workspace: .newProject("my-idea"), text: "again"))
    await model.load()
    #expect(model.newProject == "my-idea" && model.folder == "/nowhere/local/my-idea" && model.text == "again")
}

/// A host that is not there until `ensureHost` runs: its agents are refused before and answered after.
private final class LateChat: SessionsHost, @unchecked Sendable {
    var up = false
    var agentCalls = 0
    func agents() async throws -> [ChatAgent] {
        agentCalls += 1
        guard up else { throw ControlError.closed }
        return [ChatAgent(name: "claude", harness: "claude", found: true)]
    }
    func list(archived: Bool) async throws -> [SessionRecord] { [] }
    func open(plan: SessionPlan) async throws -> String { opened }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { cleanRepo(folder) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { cleanRepo(folder) }
    func suggestName(_ folder: String) async throws -> String { "x" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func send(_ id: String, _ text: String) async throws {}
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: [], cursor: after) }
    func resume(_ id: String) async throws {}
    func interrupt(_ id: String) async throws {}
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func setOption(_ id: String, option: String, value: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func capabilities() async throws -> Set<Capability> { [.plan] }
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
}

@MainActor @Test func openingTheDraftStartsAHostThatIsNotThereAndOffersItsAgents() async {
    let host = LateChat()
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { host.up = true; return true }, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    #expect(host.agentCalls == 2 && model.agents.map(\.name) == ["claude"] && model.agent == "claude")

    // one that does not come up is asked once, says nothing and leaves the draft empty
    let dead = LateChat()
    let none = NewSessionModel(host: dead, hostId: ServerChoice.thisMacID, ensureHost: { false }, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await none.load()
    #expect(dead.agentCalls == 1 && none.agents.isEmpty)
}

// MARK: the agent's options before a session exists

private let claudeOptions = [
    ChatOption(id: "model", label: "Model", values: [.init(id: "default", label: "Default"), .init(id: "haiku", label: "Haiku", version: "claude-haiku-5-5")], current: "default"),
    ChatOption(id: "effort", label: "Reasoning effort", values: [.init(id: "low", label: "low"), .init(id: "high", label: "high")], current: "high"),
]

@MainActor @Test func theDraftListsWhatTheChosenAgentOffersAndSendsWhatWasChosen() async {
    let host = FakeChat()
    host.offered["claude"] = claudeOptions
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    #expect(model.agent == "claude" && model.shownOptions.isEmpty)
    await model.loadOptions()
    #expect(host.optionAsks == ["claude"] && optionsPill(model.shownOptions) == "Default · high")
    // a value that is listed is taken, one that is not is not, and what is chosen shows on top of the agent's own values
    model.choose(option: "model", value: "haiku")
    model.choose(option: "model", value: "gpt-5")
    model.choose(option: "speed", value: "fast")
    #expect(model.chosenOptions == ["model": "haiku"] && optionsPill(model.shownOptions) == "Haiku · high")
    model.text = "hello"
    _ = await model.send()
    #expect(host.plans.map(\.options) == [["model": "haiku"]])
}

@MainActor @Test func aHostThatCannotListLeavesTheDraftWithoutOptionsAndAsksAgainLater() async {
    let host = FakeChat()
    var logged: [String] = []
    let model = await draft(host, log: { logged.append($0) })
    await model.loadOptions()
    #expect(model.shownOptions.isEmpty && model.loadingOptions == false && logged.count == 1)
    host.offered["claude"] = claudeOptions
    await model.loadOptions()
    #expect(host.optionAsks == ["claude", "claude"] && model.shownOptions.count == 2)
    // asking for the same agent again is not another request
    await model.loadOptions()
    #expect(host.optionAsks.count == 2)
}

@MainActor @Test func aDraftShowsWhatWasKeptForAnAgentAndKeepsItWhenTheHostFailsToAnswerAgain() async {
    let host = FakeChat()
    host.offered["claude"] = claudeOptions
    let offers = AgentOfferStore()
    let first = await draft(host, offers: offers)
    await first.loadOptions()
    #expect(host.optionAsks == ["claude"])
    // the next draft has the list before the host answers, and a host that then fails leaves it
    host.offered = [:]
    var logged: [String] = []
    let second = await draft(host, offers: offers, log: { logged.append($0) })
    await second.loadOptions()
    #expect(host.optionAsks == ["claude", "claude"] && second.loadingOptions == false)
    #expect(optionsPill(second.shownOptions) == "Default · high" && logged.count == 1)
    // and what the host lists now replaces it
    host.offered["claude"] = [ChatOption(id: "model", label: "Model", values: [.init(id: "new", label: "New")], current: "new")]
    let third = await draft(host, offers: offers)
    await third.loadOptions()
    #expect(optionsPill(third.shownOptions) == "New")
}

@MainActor @Test func aFirstMessageThatNamesACommandTravelsInThePlanAsTyped() async {
    let host = FakeChat()
    host.offered["claude"] = claudeOptions
    host.commandsOffered["claude"] = [ChatCommand(id: "review", name: "review", description: "Review a change", argumentHint: "<pr>")]
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.loadOptions()
    #expect(model.agentCommands.map(\.name) == ["review"])
    model.text = "/review 42"
    _ = await model.send()
    #expect(host.plans.map(\.text) == ["/review 42"] && host.calls == ["open claude /w/api"])
}


// The health: what `agentChoices` and the draft's provider make of it, and the store that asks the host.

private func agentHealth(_ states: [String: ToolState]) -> HostHealth {
    HostHealth(git: .ready, gh: .ready, agents: states.sorted { $0.key < $1.key }.map { .init(name: $0.key, harness: $0.key, state: $0.value) })
}

@Test func aBlockedProviderGhAndGitOfferTheirFixFromTheList() {
    let agents = [ChatAgent(name: "work", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: true), ChatAgent(name: "x'; id", harness: "agy", found: true)]
    let choices = agentChoices(agents, health: agentHealth(["work": .signedOut, "codex": .missing, "x'; id": .signedOut]))
    // the harness picks the fix, never the name the person gave the agent
    #expect(choices.map(\.fix) == [.command(["claude", "auth", "login"]), healthFix(.agent(harness: "codex"), .missing), nil])
    #expect(agentChoices(agents, health: agentHealth(["work": .ready, "codex": .unknown])).prefix(2).map(\.fix) == [nil, nil])
}

@MainActor @Test func theModelSaysWhatGhIs() async {
    let host = FakeChat()
    host.healthReply = HostHealth(git: .ready, gh: .signedOut, agents: [])
    host.capabilities.insert(.health)
    let store = HealthStore(host: host)
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, health: store, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    #expect(model.ghState == nil)
    await store.check(.open)
    #expect(model.ghState == .signedOut)
}

@Test func aProviderThatIsMissingOrSignedOutIsListedDisabledWithWhyAndReadyOrUnknownCanBeChosen() {
    let agents = [ChatAgent(name: "a", harness: "claude", found: true), ChatAgent(name: "b", harness: "codex", found: true), ChatAgent(name: "c", harness: "codex", found: true), ChatAgent(name: "d", harness: "codex", found: true)]
    let choices = agentChoices(agents, health: agentHealth(["a": .ready, "b": .signedOut, "c": .missing, "d": .unknown]))
    #expect(choices.map(\.available) == [true, false, false, true])
    #expect(choices.map { $0.note(bundle: english.bundle, locale: english.locale) } == [nil, "signed out", "not installed", nil])
}

@Test func withoutAHealthAnAgentIsReadyWhenItsBinaryWasFoundAndMissingWhenItWasNot() {
    let agents = [ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: false)]
    #expect(agentChoices(agents).map(\.state) == [.ready, .missing])
    // an agent the health does not list is read the same way
    #expect(agentChoices(agents, health: agentHealth(["claude": .signedOut])).map(\.state) == [.signedOut, .missing])
}

@MainActor @Test func theDraftTakesTheFirstProviderThatIsAvailableAndNeverASignedOutOne() async {
    let host = FakeChat()
    host.agents = [ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: true)]
    host.healthReply = agentHealth(["claude": .signedOut, "codex": .ready])
    let store = HealthStore(host: host)
    host.capabilities.insert(.health)
    await store.check(.open)
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, health: store, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    #expect(model.agents.map { $0.note(bundle: english.bundle, locale: english.locale) } == ["signed out", nil])
    #expect(model.agent == "codex")
    #expect(model.noAgentReason == nil)
}

@MainActor @Test func aProviderThatLosesItsLoginAfterTheDraftOpenedIsLeftForAnAvailableOne() async {
    let host = FakeChat()
    host.agents = [ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: true)]
    host.capabilities.insert(.health)
    let store = HealthStore(host: host)
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, health: store, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.choose(folder: "/w/api")
    model.text = "hello"
    #expect(model.agent == "claude" && model.canSend)
    host.healthReply = agentHealth(["claude": .signedOut, "codex": .unknown])
    await store.check(.active)
    #expect(model.canSend == false)
    model.pickAvailableAgent()
    #expect(model.agent == "codex" && model.canSend)
}

@MainActor @Test func withNoProviderAvailableTheBoxSaysWhyAndSendIsOff() async {
    let host = FakeChat()
    host.agents = [ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: false)]
    host.healthReply = agentHealth(["claude": .signedOut, "codex": .missing])
    host.capabilities.insert(.health)
    let store = HealthStore(host: host)
    await store.check(.open)
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, health: store, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.choose(folder: "/w/api")
    model.text = "hello"
    #expect(model.agent == nil && model.canSend == false)
    #expect(model.noAgentReason == "No provider can start a session: claude is signed out, codex is not installed.")
    #expect(await model.send() == nil && host.calls.isEmpty)
}

@MainActor @Test func aHostWithoutTheHealthCapabilityIsNeverAskedAndTheDraftBehavesAsBefore() async {
    let host = FakeChat()
    host.healthReply = agentHealth(["claude": .signedOut])
    let store = HealthStore(host: host)
    for moment in HealthMoment.allCases { await store.check(moment) }
    #expect(host.healthAsks.isEmpty && store.latest == nil)
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, health: store, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    #expect(model.agents == [AgentChoice(name: "codex", harness: "codex", state: .missing), AgentChoice(name: "claude", harness: "claude", state: .ready)] && model.agent == "claude")
}

@MainActor @Test func theStoreAsksAfreshWhenTheAppBecomesActiveOrIsAskedToCheckAgainButNotAtOpen() async {
    let host = FakeChat()
    host.capabilities.insert(.health)
    let store = HealthStore(host: host)
    await store.check(.open)
    await store.check(.active)
    await store.check(.refresh)
    #expect(host.healthAsks == [false, true, true])
    #expect(store.latest == host.healthReply)
}

@MainActor @Test func aHostThatRefusesTheHealthIsLoggedAndTheLastAnswerStands() async {
    let host = FakeChat()
    host.capabilities.insert(.health)
    var lines: [String] = []
    let store = HealthStore(host: host, log: { lines.append($0) })
    await store.check(.open)
    let answered = store.latest
    host.refuse["health"] = ControlError.remote(.words("boom"))
    await store.check(.refresh)
    #expect(lines == ["health: boom"] && store.latest == answered && answered != nil)
}

@MainActor @Test func theStoreForgetsItsAnswerWhenTheHostNoLongerListsHealth() async {
    let host = FakeChat()
    host.capabilities.insert(.health)
    let store = HealthStore(host: host)
    await store.check(.open)
    #expect(store.latest != nil)
    host.capabilities.remove(.health)
    await store.check(.active)
    #expect(store.latest == nil)
}

// Without git: the draft turns off New worktree and says why where the branch would be.

private func gitHealth(_ git: ToolState) -> HostHealth { HostHealth(git: git, gh: .ready, agents: []) }

@MainActor private func draftWithGit(_ git: ToolState?, folder: String) async -> NewSessionModel {
    let host = FakeChat()
    host.workspaces[folder] = WorkspaceInfo(folder: folder, branch: "main", defaultBranch: "main", dirty: 2, branches: [.init(name: "main", remote: false)])
    var store: HealthStore?
    if let git {
        host.healthReply = gitHealth(git)
        host.capabilities.insert(.health)
        store = HealthStore(host: host)
        await store?.check(.open)
    }
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, health: store, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.choose(folder: folder)
    return model
}

@MainActor @Test func withGitMissingTheDraftOffersNoWorktreeAndSaysWhyInsteadOfTheBranch() async {
    let model = await draftWithGit(.missing, folder: "/w/api")
    #expect(model.gitMissing && model.offersWorktree == false && model.warning == nil)
    #expect(model.sentence == "Work in api in the folder (git is missing: no worktree, no branch. See Health in Settings)")
    await model.useWorktree(true)
    #expect(model.worktree == false)
}

@MainActor @Test func withGitReadyOrUnknownOrNoHealthTheDraftIsAsBefore() async {
    for git in [ToolState.ready, .unknown, nil] {
        let model = await draftWithGit(git, folder: "/w/api")
        #expect(model.gitMissing == false && model.offersWorktree)
        #expect(model.sentence == "Work in api on the base folder (main)" && model.warning != nil)
        await model.useWorktree(true)
        #expect(model.worktree)
    }
}

@MainActor @Test func withGhSignedOutTheSheetKeepsTheFolderAndTheNewProjectOpen() async {
    let host = FakeChat()
    host.healthReply = HostHealth(git: .ready, gh: .signedOut, agents: [])
    host.capabilities.insert(.health)
    let store = HealthStore(host: host)
    await store.check(.open)
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, health: store, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    #expect(model.ghState == .signedOut && model.hostCreates)
    // a folder and a new project never depend on gh
    await model.choose(folder: "/w/api")
    #expect(model.folder == "/w/api" && model.workspaceProblem == nil)
    model.choose(newProject: "my-idea")
    #expect(model.newProject == "my-idea")
    host.healthReply = HostHealth(git: .ready, gh: .unknown, agents: [])
    await store.check(.refresh)
    #expect(model.ghState == .unknown)
}

// MARK: the plan of a cancelled preparation comes back

@MainActor @Test func aRestoredPlanBringsBackTheFolderTheBranchTheAgentTheOptionsAndTheText() async {
    let host = FakeChat()
    host.offered["claude"] = claudeOptions
    host.workspaces["/w/api"] = WorkspaceInfo(folder: "/w/api", branch: "main", dirty: 0, branches: [.init(name: "main", remote: false), .init(name: "feat/x", remote: false)])
    let model = await draft(host)
    model.restore(SessionPlan(agent: "claude", folder: "/w/api", branch: "feat/x", options: ["model": "haiku"], text: "build the thing\nthen test it"))
    // the draft that opens next is the one that takes it: opening starts blank and then puts the plan back
    await model.load()
    await model.loadOptions()
    #expect(model.folder == "/w/api" && model.text == "build the thing\nthen test it" && model.agent == "claude")
    #expect(model.branchChange?.to == "feat/x" && model.worktree == false)
    #expect(model.chosenOptions == ["model": "haiku"])
    // nothing was made on the machine
    #expect(host.calls.filter { $0.hasPrefix("open") }.isEmpty)
    // the place is given back once: the next opening has none, and the text stays until it is sent
    await model.load()
    #expect(model.folder == nil && model.text == "build the thing\nthen test it")
}

@MainActor @Test func aRestoredWorktreePlanBringsBackTheBranchItStartsFromAndItsName() async {
    let host = FakeChat()
    let model = await draft(host)
    model.restore(SessionPlan(agent: "claude", folder: "/w/api", worktree: WorktreeRequest(from: "origin/main", name: "my-fix"), text: "again"))
    await model.load()
    #expect(model.worktree && model.worktreeName == "my-fix" && model.startBranch == "origin/main" && model.text == "again")
    // a worktree the host was to name keeps the name the draft suggested
    model.restore(SessionPlan(agent: "claude", folder: "/w/api", worktree: WorktreeRequest(from: "main", name: ""), text: "once more"))
    await model.load()
    #expect(model.worktree && model.worktreeName == "keen-ghost-char" && model.startBranch == "main")
}

@MainActor @Test func aRestoredPlanWhoseAgentCannotBeChosenAnyMoreKeepsTheFolderAndTheTextAndTakesAnAvailableAgent() async {
    let host = FakeChat()
    let model = await draft(host)
    model.restore(SessionPlan(agent: "codex", folder: "/w/api", text: "hello"))
    await model.load()
    #expect(model.folder == "/w/api" && model.text == "hello" && model.agent == "claude")
}

// MARK: what each agent offers, kept

private func offer(_ model: String) -> AgentOffer {
    AgentOffer(options: [ChatOption(id: "model", label: "Model", values: [.init(id: model, label: model)], current: model)], commands: [])
}

private func tempFile() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("offers-\(UUID().uuidString)/agent-offers.json") }

@MainActor @Test func anAnswerIsKeptOnDiskAndTheNextLaunchHasItBeforeAskingAnyone() async throws {
    let file = tempFile()
    let host = FakeChat()
    host.offered["claude"] = offer("sonnet").options
    let first = AgentOfferStore(file: file)
    first.told(host: "this-mac", rev: "a")
    #expect(first.offer("claude", host: "this-mac") == nil)
    try await first.refresh("claude", host: "this-mac", client: host)
    // a new store, as after a launch: no request was made and the file has it
    let second = AgentOfferStore(file: file)
    #expect(second.offer("claude", host: "this-mac") == offer("sonnet") && host.optionAsks == ["claude"])
    // the host says the same revision: what was kept stays
    second.told(host: "this-mac", rev: "a")
    #expect(second.offer("claude", host: "this-mac") == offer("sonnet"))
}

@MainActor @Test func whatWasKeptIsDroppedWhenTheHostsRevisionChanges() async throws {
    let file = tempFile()
    let host = FakeChat()
    host.offered["claude"] = offer("sonnet").options
    let store = AgentOfferStore(file: file)
    store.told(host: "this-mac", rev: "a")
    try await store.refresh("claude", host: "this-mac", client: host)
    #expect(store.offer("claude", host: "this-mac") != nil)
    store.told(host: "this-mac", rev: "b")
    #expect(store.offer("claude", host: "this-mac") == nil)
    // and so does a store opened after the change, and the file says the new revision
    #expect(AgentOfferStore(file: file).offer("claude", host: "this-mac") == nil)
}

@MainActor @Test func aFailedAskLeavesWhatWasKept() async throws {
    let host = FakeChat()
    host.offered["claude"] = offer("sonnet").options
    let store = AgentOfferStore()
    try await store.refresh("claude", host: "this-mac", client: host)
    host.offered = [:]
    await #expect(throws: (any Error).self) { try await store.refresh("claude", host: "this-mac", client: host) }
    #expect(store.offer("claude", host: "this-mac") == offer("sonnet"))
}

@MainActor @Test func warmingAsksEveryAgentWithABinaryAndSkipsTheOthers() async {
    let host = FakeChat()
    host.offered = ["claude": offer("sonnet").options, "codex": offer("gpt").options]
    host.agents = [ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: true), ChatAgent(name: "gone", harness: "x", found: false)]
    let store = AgentOfferStore()
    await store.warm(host: "this-mac", client: host, offers: HostOffers(rev: "a", agents: host.agents))
    // one at a time, in the host's order: a draft's three agents are not three launches at once
    #expect(host.optionAsks == ["claude", "codex"] && host.mostAsksOpen == 1 && store.offer("codex", host: "this-mac") == offer("gpt") && store.offer("gone", host: "this-mac") == nil)
}

@MainActor @Test func warmingSkipsAnAgentWhoseOfferWasKept() async throws {
    let host = FakeChat()
    host.offered = ["claude": offer("sonnet").options, "codex": offer("gpt").options]
    host.agents = [ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: true)]
    let store = AgentOfferStore()
    let said = HostOffers(rev: "a", agents: host.agents)
    store.told(host: "this-mac", rev: "a")
    try await store.refresh("claude", host: "this-mac", client: host)
    host.optionAsks = []
    await store.warm(host: "this-mac", client: host, offers: said)
    #expect(host.optionAsks == ["codex"] && store.offer("claude", host: "this-mac") == offer("sonnet"))
    // everything kept: nothing is launched when the app opens
    host.optionAsks = []
    await store.warm(host: "this-mac", client: host, offers: said)
    #expect(host.optionAsks.isEmpty)
}

// MARK: what Settings > Sessions says a new session opens with

@MainActor private func draft(_ host: FakeChat, starting start: NewSessionStart) async -> NewSessionModel {
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, start: { start }, bundle: english.bundle, locale: english.locale)
    await model.load()
    return model
}

@MainActor @Test func aNewDraftOpensOnTheProviderSettingsNamesWhenItCanWorkElseOnTheFirstThatCan() async {
    let host = FakeChat()
    host.agents = [ChatAgent(name: "codex", harness: "codex", found: true), ChatAgent(name: "claude", harness: "claude", found: true)]
    #expect(await draft(host).agent == "codex")
    #expect(await draft(host, starting: NewSessionStart(agent: "claude")).agent == "claude")
    // one that is gone or cannot work is not taken
    #expect(await draft(host, starting: NewSessionStart(agent: "gone")).agent == "codex")
    host.agents = [ChatAgent(name: "codex", harness: "codex", found: false), ChatAgent(name: "claude", harness: "claude", found: true)]
    #expect(await draft(host, starting: NewSessionStart(agent: "codex")).agent == "claude")
}

@MainActor @Test func theModelAndReasoningSettingsNamesGoToItsProviderAsFarAsItListsThem() async {
    let host = FakeChat()
    host.offered["claude"] = claudeOptions
    let model = await draft(host, starting: NewSessionStart(agent: "claude", model: "haiku", effort: "max"))
    await model.loadOptions()
    // the model is listed and taken; "max" is not listed and is left out
    #expect(model.chosenOptions == ["model": "haiku"])
    // a provider that is not the named one starts from its own values
    let other = await draft(host, starting: NewSessionStart(agent: "codex", model: "haiku", effort: "low"))
    await other.loadOptions()
    #expect(other.agent == "claude" && other.chosenOptions.isEmpty)
}

private let accessOptions = claudeOptions + [
    ChatOption(id: "permissionMode", label: "Permission mode", values: [.init(id: "default", label: "Ask"), .init(id: "acceptEdits", label: "Accept edits")], current: "default"),
]

@MainActor @Test func theAccessSettingsNamesGoToAnyProviderThatListsItAndNothingElse() async {
    let host = FakeChat()
    host.offered["claude"] = accessOptions
    let model = await draft(host, starting: NewSessionStart(access: ["permissionMode": "acceptEdits", "sandbox": "read-only"]))
    await model.loadOptions()
    #expect(model.agent == "claude" && model.chosenOptions == ["permissionMode": "acceptEdits"])
    // the model of the named provider and the access come together
    let both = await draft(host, starting: NewSessionStart(agent: "claude", model: "haiku", access: ["permissionMode": "acceptEdits"]))
    await both.loadOptions()
    #expect(both.chosenOptions == ["model": "haiku", "permissionMode": "acceptEdits"])
}

@Test func theAccessIsKeptAsJSONAndABadOneReadsAsNone() {
    let access = ["permissionMode": "acceptEdits", "sandbox": "read-only"]
    #expect(NewSessionStart.access(fromJSON: NewSessionStart.json(fromAccess: access)) == access)
    #expect(NewSessionStart.access(fromJSON: "").isEmpty && NewSessionStart.access(fromJSON: "[1]").isEmpty)
}

// MARK: what Settings > Sessions says a new session opens in

@MainActor private func draft(_ host: FakeChat, workIn: WorkIn) async -> NewSessionModel {
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, workIn: { workIn }, bundle: english.bundle, locale: english.locale)
    await model.load()
    return model
}

@MainActor @Test func aGitFolderOpensInANewWorktreeWhenWorkInSaysSoAndOnTheBaseFolderOtherwise() async {
    let host = FakeChat()
    host.workspaces["/w/api"] = WorkspaceInfo(folder: "/w/api", branch: "main", defaultBranch: "main", branches: [.init(name: "main", remote: false)])
    let base = await draft(host, workIn: .baseFolder)
    await base.choose(folder: "/w/api")
    #expect(base.worktree == false)
    let model = await draft(host, workIn: .newWorktree)
    await model.choose(folder: "/w/api")
    #expect(model.worktree && model.worktreeName == "brave-marine-aiur" && model.nameState == .free && model.startBranch == "main")
}

@MainActor @Test func aFolderThatOffersNoWorktreeOpensOnTheBaseFolderWhateverWorkInSays() async {
    let host = FakeChat()
    host.workspaces["/w/plain"] = WorkspaceInfo(folder: "/w/plain", git: false)
    host.workspaces["/w/bare"] = WorkspaceInfo(folder: "/w/bare", bare: true, branches: [.init(name: "main", remote: false)])
    host.workspaces["/w/empty"] = WorkspaceInfo(folder: "/w/empty")
    let model = await draft(host, workIn: .newWorktree)
    for folder in ["/w/plain", "/w/bare", "/w/empty"] {
        await model.choose(folder: folder)
        #expect(model.offersWorktree == false && model.worktree == false, "\(folder)")
    }
}

@MainActor @Test func whatThePersonChoosesInTheDraftWinsOverWorkIn() async {
    let host = FakeChat()
    host.workspaces["/w/api"] = WorkspaceInfo(folder: "/w/api", branch: "main", defaultBranch: "main", branches: [.init(name: "main", remote: false)])
    let model = await draft(host, workIn: .newWorktree)
    await model.choose(folder: "/w/api")
    await model.useWorktree(false)
    await model.fetchNow()
    #expect(model.worktree == false)
    // a plan sent for the base folder comes back on it
    model.restore(SessionPlan(agent: "claude", folder: "/w/api", text: "hi"))
    await model.load()
    #expect(model.folder == "/w/api" && model.worktree == false && model.text == "hi")
}

@MainActor @Test func aRepositoryToCloneOpensInANewWorktreeWhenWorkInSaysSo() async {
    let host = FakeChat()
    host.branchesOf["AshuLab/carrier"] = RepoBranches(defaultBranch: "main", branches: ["main", "feat/x"])
    let base = await draft(host, workIn: .baseFolder)
    await base.choose(repo: "AshuLab/carrier")
    #expect(base.toClone && base.worktree == false)
    let model = await draft(host, workIn: .newWorktree)
    await model.choose(repo: "AshuLab/carrier")
    #expect(model.toClone && model.worktree && model.worktreeName.isEmpty == false && model.startBranch == "main")
}

// MARK: the reasoning levels follow the model chosen in the draft

/// What a host lists when it opened its probe session with `best-model`: the effort is that model's, the models say their own levels.
private let codexLevels = [
    ChatOption(id: "model", label: "Model", values: [
        .init(id: "best-model", label: "Best model", efforts: ["low"], defaultEffort: "low"),
        .init(id: "gpt-6.1-terra", label: "GPT-6.1 Terra", efforts: ["low", "medium", "high"], defaultEffort: "low"),
        .init(id: "gpt-6.1-sol", label: "GPT-6.1 Sol", efforts: ["low", "medium", "high"], defaultEffort: "medium"),
    ], current: "best-model"),
    ChatOption(id: "effort", label: "Reasoning effort", values: [.init(id: "low", label: "low")], current: "low"),
]

@MainActor private func effortOf(_ model: NewSessionModel) -> ChatOption? { model.shownOptions.first { $0.id == "effort" } }

@MainActor @Test func theSettingsReasoningIsKeptWhenTheModelItNamesTakesIt() async {
    let host = FakeChat()
    host.agents = [ChatAgent(name: "codex", harness: "codex", found: true)]
    host.offered["codex"] = codexLevels
    let model = await draft(host, starting: NewSessionStart(agent: "codex", model: "gpt-6.1-terra", effort: "high"))
    await model.loadOptions()
    #expect(model.chosenOptions == ["model": "gpt-6.1-terra", "effort": "high"])
    #expect(effortOf(model)?.values.map(\.id) == ["low", "medium", "high"] && optionsPill(model.shownOptions) == "GPT-6.1 Terra · high")
}

@MainActor @Test func choosingAModelInTheDraftBringsItsLevelsAndItsDefault() async {
    let host = FakeChat()
    host.agents = [ChatAgent(name: "codex", harness: "codex", found: true)]
    host.offered["codex"] = codexLevels
    let model = await draft(host)
    await model.loadOptions()
    #expect(effortOf(model)?.values.map(\.id) == ["low"])
    model.choose(option: "model", value: "gpt-6.1-sol")
    #expect(effortOf(model)?.values.map(\.id) == ["low", "medium", "high"] && effortOf(model)?.current == "medium")
    model.choose(option: "effort", value: "high")
    #expect(model.chosenOptions == ["model": "gpt-6.1-sol", "effort": "high"])
    // a level the next model does not take is let go, and that model's default shows
    model.choose(option: "model", value: "best-model")
    #expect(model.chosenOptions == ["model": "best-model"] && effortOf(model)?.values.map(\.id) == ["low"] && effortOf(model)?.current == "low")
}

@MainActor @Test func aHostThatSendsNoLevelsLeavesTheReasoningAsItListsIt() async {
    let host = FakeChat()
    host.offered["claude"] = claudeOptions
    let model = await draft(host)
    await model.loadOptions()
    model.choose(option: "model", value: "haiku")
    #expect(effortOf(model)?.values.map(\.id) == ["low", "high"] && effortOf(model)?.current == "high")
    model.choose(option: "effort", value: "low")
    #expect(model.chosenOptions == ["model": "haiku", "effort": "low"])
}

@MainActor @Test func theProbeModelKeepsTheEffortTheHostReportsAndAModelWithNoDefaultNamesNone() async {
    let host = FakeChat()
    host.offered["codex"] = [
        ChatOption(id: "model", label: "Model", values: [
            .init(id: "probe", label: "Probe", efforts: ["low", "high"], defaultEffort: "low"),
            .init(id: "other", label: "Other", efforts: ["low", "high"]),
        ], current: "probe"),
        ChatOption(id: "effort", label: "Reasoning effort", values: [.init(id: "low", label: "low"), .init(id: "high", label: "high")], current: "high"),
    ]
    host.agents = [ChatAgent(name: "codex", harness: "codex", found: true)]
    let model = await draft(host)
    await model.loadOptions()
    // the probe's own model: the effort the host reports (it may come from the person's own config), not the model's default
    model.choose(option: "model", value: "probe")
    #expect(effortOf(model)?.current == "high")
    // a model that names no default: the host's current stays and no level is made up
    model.choose(option: "model", value: "other")
    #expect(effortOf(model)?.current == "high")
}

@MainActor @Test func aModelThatListsNoLevelsHasNoReasoningOption() async {
    let host = FakeChat()
    host.offered["codex"] = [
        ChatOption(id: "model", label: "Model", values: [
            .init(id: "plain", label: "Plain", efforts: []),
            .init(id: "deep", label: "Deep", efforts: ["low", "high"], defaultEffort: "low"),
        ], current: "deep"),
        ChatOption(id: "effort", label: "Reasoning effort", values: [.init(id: "low", label: "low"), .init(id: "high", label: "high")], current: "low"),
    ]
    host.agents = [ChatAgent(name: "codex", harness: "codex", found: true)]
    let model = await draft(host)
    await model.loadOptions()
    model.choose(option: "model", value: "plain")
    #expect(effortOf(model) == nil)
    model.choose(option: "effort", value: "high")
    #expect(model.chosenOptions == ["model": "plain"])
    model.choose(option: "model", value: "deep")
    #expect(effortOf(model)?.values.map(\.id) == ["low", "high"])
}

// Where a new worktree starts: the picker's Remote and Local tabs, the setting that opens one, and what is sent.

private let startSides = WorkspaceInfo(
    folder: "/w/api", branch: "main", defaultBranch: "main",
    branches: [
        .init(name: "main", remote: false), .init(name: "local-only", remote: false),
        .init(name: "origin/main", remote: true), .init(name: "origin/remote-only", remote: true),
    ]
)

/// A draft on `/w/api` (main on both sides, `local-only` never pushed) whose `sessions.json` says `setting`, in a new worktree.
@MainActor private func startDraft(_ host: FakeChat, setting: String? = nil, listing: Bool = true) async -> NewSessionModel {
    host.workspaces["/w/api"] = startSides
    if listing { host.capabilities.insert(.worktreeStart) }
    let file = setting.map { Data("{\"worktreeStart\":\"\($0)\"}".utf8) }
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, readSessionsConfig: { file }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.text = "hi"
    return model
}

@MainActor @Test func thePickerOpensOnTheTabTheSettingSaysAndRemoteWhenTheFileSaysNothing() async {
    #expect(await startDraft(FakeChat()).startTab == .remote)
    #expect(await startDraft(FakeChat(), setting: "remote").startTab == .remote)
    #expect(await startDraft(FakeChat(), setting: "local").startTab == .local)
    #expect(await startDraft(FakeChat(), setting: "elsewhere").startTab == .remote)
}

@MainActor @Test func theSettingDecidesTheStartOfTheBranchTheFolderIsOn() async {
    let remote = await startDraft(FakeChat())
    #expect(remote.startPoint == StartPoint(branch: "main", side: .remote) && remote.sentence.hasSuffix("from origin/main"))
    let local = await startDraft(FakeChat(), setting: "local")
    #expect(local.startPoint == StartPoint(branch: "main", side: .local) && local.sentence.hasSuffix("from main"))
}

@MainActor @Test func theTabLeftOnIsTheSessionsChoiceAndIsSentAsStartFromWithTheBareName() async {
    let host = FakeChat()
    host.workspaces["/w/api"] = startSides
    host.capabilities.insert(.worktreeStart)
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, readSessionsConfig: { nil }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.text = "hi"
    model.choose(startTab: .local)
    #expect(model.startTab == .local && model.worktreeRequest == WorktreeRequest(from: "main", name: model.worktreeName, startFrom: .local))
    model.choose(startBranch: "origin/main", on: .remote)
    #expect(model.startTab == .remote && model.startBranch == "main" && model.worktreeRequest == WorktreeRequest(from: "main", name: model.worktreeName, startFrom: .remote))
    let name = model.worktreeName
    _ = await model.send()
    #expect(host.plans.last?.wire.contains("\"worktree\":{\"name\":\"\(name)\",\"startFrom\":\"remote\"}") == true)
}

@MainActor @Test func theTabLeftOnIsForgottenWhenAnotherWorkspaceIsChosen() async {
    let model = await startDraft(FakeChat(), setting: "local")
    model.choose(startTab: .remote)
    await model.choose(folder: "/w/api")
    #expect(model.startTab == .local)
}

@MainActor @Test func aLocalBranchWithNoCounterpartOnOriginStartsFromLocalAndSaysSo() async {
    let model = await startDraft(FakeChat())
    model.choose(startBranch: "local-only", on: .local)
    #expect(model.startPoint == StartPoint(branch: "local-only", side: .local))
    #expect(model.picker(query: "")?.rows(.local).first { $0.name == "local-only" }?.localOnly == true)
    #expect(model.worktreeRequest == WorktreeRequest(from: "local-only", name: model.worktreeName, startFrom: .local))
    #expect(model.sentence.hasSuffix("from local-only"))
}

@MainActor @Test func theSendStepsBringTheLatestRemoteBranchBeforeCreatingTheBranchOnlyForARemoteStart() async {
    let model = await startDraft(FakeChat())
    #expect(model.sendSteps.map(\.title) == ["Bring the latest origin/main", "Create a branch of its own"])
    #expect(model.sendSteps.last?.parts.contains(.code("origin/main")) == true)
    model.choose(startTab: .local)
    #expect(model.sendSteps.map(\.title) == ["Create a branch of its own"] && model.sendSteps.first?.parts.contains(.code("main")) == true)
}

@MainActor @Test func aHostThatDoesNotListWorktreeStartIsToldTheRemoteRefAndNoStartFrom() async {
    let host = FakeChat()
    let model = await startDraft(host, listing: false)
    // the setting is Remote: the app's old way of saying so is the ref itself
    #expect(model.worktreeRequest == WorktreeRequest(from: "origin/main", name: model.worktreeName))
    #expect(model.sendSteps.map(\.title) == ["Create a branch of its own"], "an older host does not fetch the folder")
    model.choose(startTab: .local)
    #expect(model.worktreeRequest == WorktreeRequest(from: "main", name: model.worktreeName))
    model.choose(startBranch: "origin/remote-only", on: .remote)
    #expect(model.worktreeRequest == WorktreeRequest(from: "origin/remote-only", name: model.worktreeName))
    _ = await model.send()
    #expect(host.plans.last?.wire.contains("\"branch\":\"origin\\/remote-only\"") == true && host.plans.last?.wire.contains("startFrom") == false)
}

@MainActor @Test func aRepositoryToCloneHasNoTabsAndNoStartFrom() async {
    let host = FakeChat()
    host.capabilities.insert(.worktreeStart)
    host.branchesOf["AshuLab/carrier"] = RepoBranches(defaultBranch: "main", branches: ["main", "feat/x"])
    let model = await chosenDraft(host)
    await model.choose(repo: "AshuLab/carrier")
    await model.useWorktree(true)
    model.choose(startBranch: "feat/x")
    #expect(model.hasStartTabs == false && model.startPoint == StartPoint(branch: "feat/x", side: nil))
    #expect(model.worktreeRequest == WorktreeRequest(from: "feat/x", name: model.worktreeName))
    #expect(model.sendSteps.map(\.title) == ["Download the repository", "Create a branch of its own"])
    let folder = await startDraft(FakeChat())
    #expect(folder.hasStartTabs)
}

@MainActor @Test func aCancelledWorktreeComesBackWithItsSide() async {
    let model = await startDraft(FakeChat(), setting: "local")
    model.choose(startBranch: "origin/main", on: .remote)
    #expect(model.startPoint?.side == .remote)
    let wanted = SessionPlan(agent: "claude", folder: "/w/api", worktree: WorktreeRequest(from: "main", name: "my-fix", startFrom: .remote), text: "hi")
    let back = await startDraft(FakeChat(), setting: "local")
    back.restore(wanted)
    await back.load()
    #expect(back.startPoint == StartPoint(branch: "main", side: .remote))
}

// Choosing a project brings its branches up to date: the fetch behind the branches, what it shows and when it says nothing.

private let behindInfo = WorkspaceInfo(
    folder: "/w/api", branch: "main", defaultBranch: "main",
    branches: [.init(name: "main", remote: false, ahead: 0, behind: 2), .init(name: "origin/main", remote: true)], fetchedAt: 1_000, repo: .init(owner: "a", name: "api")
)
private let freshInfo = WorkspaceInfo(
    folder: "/w/api", branch: "main", defaultBranch: "main",
    branches: [.init(name: "main", remote: false, ahead: 0, behind: 14), .init(name: "origin/main", remote: true)], fetchedAt: 2_000, repo: .init(owner: "a", name: "api")
)

/// A host that lists `fetchIfStale`, with `/w/api` as it is on disk (`behindInfo`) and as a fetch would leave it (`freshInfo`).
@MainActor private func fetchingHost(listing: Bool = true) -> FakeChat {
    let host = FakeChat()
    host.workspaces["/w/api"] = behindInfo
    host.fetched = freshInfo
    if listing { host.capabilities.insert(.fetchIfStale) }
    return host
}

@MainActor @Test func choosingAProjectShowsTheBranchesAtOnceAndFetchesBehindThemAskingForTheFreshnessWindow() async {
    let host = fetchingHost()
    var release: CheckedContinuation<Void, Never>?
    host.fetchGate = { await withCheckedContinuation { release = $0 } }
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await settle { release != nil }
    // what is on disk is shown and the spinner runs while the fetch is out
    #expect(model.workspace == behindInfo && model.fetching && model.unreachable == false)
    #expect(host.fetches.map(\.folder) == ["/w/api"] && host.fetches.map(\.ifStale) == [true])
    release?.resume()
    await model.refreshed()
    #expect(model.workspace == freshInfo && model.fetching == false && model.unreachable == false && model.fetchProblem == nil)
    #expect(model.picker(query: "")?.local.first?.behindText(bundle: english.bundle, locale: english.locale) == "14 behind origin")
}

@MainActor @Test func aFetchInsideTheFreshnessWindowChangesNothingButTheSpinnerEndingAtOnce() async {
    let host = fetchingHost()
    host.fetched = behindInfo  // the host skipped the git call and answered what the folder is
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.refreshed()
    #expect(model.workspace == behindInfo && model.fetching == false && model.unreachable == false && model.fetchProblem == nil)
    #expect(model.picker(query: "")?.unreachable == nil)
}

@MainActor @Test func aFetchThatCannotReachTheRemoteShowsNoErrorAndTheFooterSaysSoWithWhenItWasLastFetched() async {
    let host = fetchingHost()
    host.refuse["fetch"] = ControlError.remote(.words("The fetch of origin failed"))
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.refreshed()
    #expect(model.workspace == behindInfo && model.fetching == false && model.fetchProblem == nil && model.refusal == nil && model.workspaceProblem == nil)
    let picker = model.picker(query: "", now: Date(timeIntervalSince1970: 1.5))
    #expect(picker?.unreachable == "Could not reach origin" && picker?.fetched == "Fetched just now")
    // Fetch now asks for no window, shows its own error, and a later one that works clears the footer's note
    await model.fetchNow()
    #expect(host.fetches.map(\.ifStale) == [true, false] && model.fetchProblem == "The fetch of origin failed" && model.unreachable)
    host.refuse["fetch"] = nil
    await model.fetchNow()
    #expect(model.workspace == freshInfo && model.unreachable == false && model.fetchProblem == nil)
}

@MainActor @Test func aHostWithoutFetchIfStaleIsNotFetchedOnChoosingAndFetchNowWorksAsItDid() async {
    let host = fetchingHost(listing: false)
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await model.refreshed()
    #expect(host.fetches.isEmpty && model.workspace == behindInfo && model.fetching == false)
    await model.fetchNow()
    #expect(host.fetches.map(\.ifStale) == [false] && model.workspace == freshInfo)
}

@MainActor @Test func onlyAGitRepositoryWithAnOriginIsFetchedOnChoosing() async {
    let host = fetchingHost()
    host.workspaces["/w/notes"] = WorkspaceInfo(folder: "/w/notes", git: false)
    host.workspaces["/w/bare"] = WorkspaceInfo(folder: "/w/bare", bare: true, defaultBranch: "main", branches: [.init(name: "main", remote: false)])
    host.workspaces["/w/local"] = WorkspaceInfo(folder: "/w/local", branch: "main", branches: [.init(name: "main", remote: false)])
    let model = await draft(host)
    for folder in ["/w/notes", "/w/bare", "/w/local"] {
        await model.choose(folder: folder)
        await model.refreshed()
    }
    #expect(host.fetches.isEmpty && model.unreachable == false)
    // a repository the person has in the projects folder is a folder, and is fetched; one still to clone is read from GitHub and is not
    host.branchesOf["a/new"] = RepoBranches(defaultBranch: "main", branches: ["main"])
    await model.choose(repo: "a/new")
    await model.refreshed()
    #expect(host.fetches.isEmpty && model.fetching == false)
}

@MainActor @Test func theFetchOfAFolderLeftBehindDoesNotAnswerTheOneChosenAfterIt() async {
    let host = fetchingHost()
    host.workspaces["/w/notes"] = WorkspaceInfo(folder: "/w/notes", git: false)
    var release: CheckedContinuation<Void, Never>?
    host.fetchGate = { await withCheckedContinuation { release = $0 } }
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    await settle { release != nil }
    await model.choose(folder: "/w/notes")  // nothing to fetch: the first fetch is left behind
    #expect(model.fetching == false)
    release?.resume()
    await model.refreshed()
    #expect(model.folder == "/w/notes" && model.workspace?.folder == "/w/notes" && model.unreachable == false)
}

@MainActor @Test func aFolderChosenWhileTheNameIsBeingSuggestedIsNotFetchedForTheOneLeftBehind() async {
    let host = fetchingHost()
    host.workspaces["/w/notes"] = WorkspaceInfo(folder: "/w/notes", git: false)
    var release: CheckedContinuation<Void, Never>?
    host.suggestGate = { await withCheckedContinuation { release = $0 } }
    let model = await draft(host, workIn: .newWorktree)
    let first = Task { await model.choose(folder: "/w/api") }
    await settle { release != nil }
    await model.choose(folder: "/w/notes")  // the first read is still waiting for its name
    release?.resume()
    await first.value
    await model.refreshed()
    #expect(host.fetches.isEmpty && model.folder == "/w/notes" && model.fetching == false)
}

@Test func theWireOfFetchCarriesIfStaleOnlyToAHostThatListsIt() async throws {
    var lines: [String] = []
    for listed in [true, false] {
        let server = TestServer { connection in
            connection.send(listed ? "{\"event\":\"hello\",\"protocol\":1,\"capabilities\":[\"fetch\",\"fetchIfStale\"]}\n" : "{\"event\":\"hello\",\"protocol\":1,\"capabilities\":[\"fetch\"]}\n")
            guard let line = connection.readLine(), let id = (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["id"] as? Int else { return }
            lines.append(line)
            connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"folder\":\"/w\",\"git\":false,\"bare\":false,\"linkedWorktree\":false,\"repo\":null,\"branch\":null,\"defaultBranch\":null,\"dirty\":0,\"branches\":[],\"fetchedAt\":null}}\n")
        }
        defer { server.stop() }
        let host = SessionsClient(socketPath: { server.path })
        _ = try await host.fetch("/w", ifStale: true)
    }
    #expect(lines.count == 2 && lines[0].contains("\"ifStale\":true") && lines[1].contains("ifStale") == false)
}

// A project's defaults for a new session (docs/specs/projects.md, Scope 11): they fill the draft when the project is chosen and win over Settings > Sessions.

/// A draft whose projects file holds `defaults` for `/work/web`; Settings > Sessions says `settings`.
@MainActor private func draft(defaults: String?, settings: WorkIn = .baseFolder, host: FakeChat = FakeChat(), health: HealthStore? = nil, loaded: Bool = true) async throws -> NewSessionModel {
    let carrier = NSTemporaryDirectory() + "carrier-" + UUID().uuidString
    try FileManager.default.createDirectory(atPath: carrier, withIntermediateDirectories: true)
    let extra = defaults.map { #","defaults":\#($0)"# } ?? ""
    try Data(#"{"projects":[{"path":"/work/web","origin":"added"\#(extra)}]}"#.utf8).write(to: URL(fileURLWithPath: carrier + "/projects.json"))
    host.agents = [ChatAgent(name: "codex", harness: "codex", found: true), ChatAgent(name: "claude", harness: "claude", found: true)]
    host.workspaces["/work/web"] = WorkspaceInfo(
        folder: "/work/web", branch: "main", defaultBranch: "main",
        branches: [.init(name: "main", remote: false), .init(name: "develop", remote: false), .init(name: "origin/release", remote: true)]
    )
    let projects = projectsModel(CloneHost(writing: carrier), repo: { _ in nil })
    await projects.refresh()
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, health: health, ensureHost: { true }, log: { _ in }, sleep: { _ in }, workIn: { settings }, projects: projects, bundle: english.bundle, locale: english.locale)
    if loaded { await model.load() }
    return model
}

@MainActor @Test func choosingAProjectFillsTheDraftWithItsAgentWorkInAndBaseBranchAndThePersonCanChangeThem() async throws {
    let model = try await draft(defaults: #"{"agent":"claude","workIn":"worktree","baseBranch":"develop"}"#)
    #expect(model.agent == "codex") // Settings > Sessions names none: the first provider that can work
    await model.choose(folder: "/work/web")
    #expect(model.agent == "claude" && model.worktree && model.startBranch == "develop")
    // the draft shows them as its own choices, which the person changes there
    model.agent = "codex"
    await model.useWorktree(false)
    model.choose(startBranch: "main")
    #expect(model.agent == "codex" && model.worktree == false && model.startBranch == "main")
}

@MainActor @Test func aProjectsValueWinsOverSettingsSessionsAndAnUnsetOneFallsBackToIt() async throws {
    // Settings says a new worktree: the project's base folder wins, and with no value the setting stands
    let wins = try await draft(defaults: #"{"workIn":"baseFolder"}"#, settings: .newWorktree)
    await wins.choose(folder: "/work/web")
    #expect(wins.worktree == false)
    let falls = try await draft(defaults: #"{"baseBranch":"develop"}"#, settings: .newWorktree)
    await falls.choose(folder: "/work/web")
    #expect(falls.worktree && falls.projectDefaults.workIn == nil)
    // the same for the agent: the project's wins, an unset one keeps the one Settings > Sessions gave
    let agent = try await draft(defaults: #"{"agent":"claude"}"#)
    await agent.choose(folder: "/work/web")
    #expect(agent.agent == "claude")
    let unset = try await draft(defaults: nil)
    await unset.choose(folder: "/work/web")
    #expect(unset.agent == "codex" && unset.worktree == false && unset.startBranch == "main")
}

// A project that is not a git repository: a session started in it works in its folder, whatever Settings > Sessions or the project's defaults say.
@MainActor @Test func aSessionInAProjectThatIsNotAGitRepositoryWorksInItsFolder() async throws {
    let host = FakeChat()
    let model = try await draft(defaults: #"{"workIn":"worktree"}"#, settings: .newWorktree, host: host)
    host.workspaces["/work/web"] = WorkspaceInfo(folder: "/work/web", git: false)
    await model.choose(folder: "/work/web")
    #expect(model.offersWorktree == false && model.worktree == false)
    #expect(model.sentence == "Work in web in the folder (not a git repository: no worktree)")
}

@MainActor @Test func aProjectsAgentThatCannotWorkAndABranchTheFolderLacksAreLeftOutOfTheDraft() async throws {
    let host = FakeChat()
    let model = try await draft(defaults: #"{"agent":"gone","baseBranch":"deleted"}"#, host: host)
    await model.choose(folder: "/work/web")
    #expect(model.agent == "codex" && model.startBranch == "main")
}

@MainActor @Test func aProjectsModelReasoningAndAccessGoWithItsAgentOverWhatSettingsSessionsSays() async throws {
    let host = FakeChat()
    host.offered["claude"] = accessOptions
    let model = try await draft(defaults: #"{"agent":"claude","model":"haiku","access":{"permissionMode":"acceptEdits"}}"#, host: host)
    await model.choose(folder: "/work/web")
    #expect(model.agent == "claude" && model.chosenOptions == ["model": "haiku", "permissionMode": "acceptEdits"])
    // a project that names no agent leaves the options to Settings > Sessions
    let plain = try await draft(defaults: #"{"model":"haiku"}"#, host: host)
    await plain.choose(folder: "/work/web")
    #expect(plain.chosenOptions.isEmpty)
}

// MARK: starting a session from the command palette (docs/macos/palette.md)
// The palette sends through a model of its own, built like the app's draft, so a message being written in the draft is never blanked.

private let paletteDefaults = #"{"agent":"claude","model":"haiku","workIn":"worktree","baseBranch":"develop","access":{"permissionMode":"acceptEdits"}}"#

/// What the host last said: `git` and each agent's state, so the models built on it see the same health.
@MainActor private func health(_ host: FakeChat, git: ToolState = .ready, agents: [String: ToolState] = [:]) async -> HealthStore {
    host.healthReply = HostHealth(git: git, gh: .ready, agents: agents.sorted { $0.key < $1.key }.map { .init(name: $0.key, harness: $0.key, state: $0.value) })
    host.capabilities.insert(.health)
    let store = HealthStore(host: host)
    await store.check(.open)
    return store
}

@MainActor private func paletteHost() -> FakeChat {
    let host = FakeChat()
    host.offered["claude"] = accessOptions
    return host
}

@MainActor @Test func theCommandPaletteStartsTheProjectsPlanTheDraftWouldSendForTheSameProjectAndText() async throws {
    let host = paletteHost()
    // the draft, as the person would use it
    host.names = ["brave-marine-aiur"]
    let written = try await draft(defaults: paletteDefaults, host: host)
    await written.choose(folder: "/work/web")
    await written.loadOptions()
    written.text = "fix the bug"
    #expect(await written.send() == opened)
    let planOfTheDraft = try #require(host.plans.first)
    host.plans = []
    // the palette's own model, which loads itself
    host.names = ["brave-marine-aiur"]
    let palette = try await draft(defaults: paletteDefaults, host: host, loaded: false)
    #expect(await palette.startSession(in: "/work/web", host: ServerChoice.thisMacID, text: " fix the bug \n") == .started(SessionKey(thisMac: opened)))
    #expect(host.plans == [planOfTheDraft])
    #expect(host.plans.first?.agent == "claude" && host.plans.first?.worktree?.from == "develop" && host.plans.first?.options == ["model": "haiku", "permissionMode": "acceptEdits"])
    // the conversation of the app takes the message from its draft
    let app = try await draft(defaults: nil, host: host)
    app.keep(firstMessage: "fix the bug", of: opened)
    #expect(app.takeFirstMessage(of: opened) == "fix the bug")
}

@MainActor @Test func theCommandPaletteRefusesWithTheReasonTheDraftShowsAndSendsNothing() async throws {
    // a host older than the plan
    let older = paletteHost()
    older.capabilities = [.githubRepos]
    let model = try await draft(defaults: paletteDefaults, host: older, loaded: false)
    let reason = await model.startSession(in: "/work/web", host: ServerChoice.thisMacID, text: "hello")
    #expect(reason == .refused(model.olderHostNotice) && model.olderHostNotice.contains("Restart"))
    // no agent can work: signed out
    let host = paletteHost()
    let signedOut = try await draft(defaults: paletteDefaults, host: host, health: await health(host, agents: ["claude": .signedOut, "codex": .missing]), loaded: false)
    let said = await signedOut.startSession(in: "/work/web", host: ServerChoice.thisMacID, text: "hello")
    #expect(said == .refused(try #require(signedOut.noAgentReason)) && signedOut.noAgentReason?.contains("signed out") == true)
    // git is missing and the project works in a worktree
    let gitHost = paletteHost()
    let noGit = try await draft(defaults: paletteDefaults, host: gitHost, health: await health(gitHost, git: .missing), loaded: false)
    #expect(await noGit.startSession(in: "/work/web", host: ServerChoice.thisMacID, text: "hello") == .refused(Copy.newSessionGitMissing(bundle: english.bundle, locale: english.locale)))
    for refused in [older, host, gitHost] { #expect(refused.plans.isEmpty && refused.calls.contains { $0.hasPrefix("open") } == false) }
    // the text stays, for the draft
    #expect(model.text == "hello" && signedOut.text == "hello" && noGit.text == "hello")
}

@MainActor @Test func theCommandPaletteWithGitMissingStartsAProjectThatWorksInTheBaseFolder() async throws {
    let host = paletteHost()
    let model = try await draft(defaults: #"{"agent":"claude","workIn":"baseFolder"}"#, host: host, health: await health(host, git: .missing), loaded: false)
    #expect(await model.startSession(in: "/work/web", host: ServerChoice.thisMacID, text: "hello") == .started(SessionKey(thisMac: opened)))
    #expect(host.plans.first?.worktree == nil)
}

@MainActor @Test func aRefusedOpenIsTheDraftsRefusalInTheCommandPalette() async throws {
    let host = paletteHost()
    host.refuse["open"] = ControlError.remote(Refusal(code: "agent.notLoggedIn", params: ["agent": "claude"], text: "claude is not logged in; run claude once to log in"))
    let model = try await draft(defaults: paletteDefaults, host: host, loaded: false)
    let said = await model.startSession(in: "/work/web", host: ServerChoice.thisMacID, text: "hello")
    let shown = try #require(model.refusal).shown(bundle: english.bundle, locale: english.locale)
    #expect(said == .refused("The agent is not logged in") && said == .refused(shown))
    #expect(model.text == "hello")
}

@MainActor @Test func aMessageBeingWrittenInTheDraftIsUntouchedWhenThePaletteStartsOrRefuses() async throws {
    let host = paletteHost()
    // the draft, with a message, a folder and a worktree chosen
    host.names = ["brave-marine-aiur", "keen-ghost-char", "calm-probe-zerg", "wry-drone-tosh"]
    let written = try await draft(defaults: paletteDefaults, host: host)
    await written.choose(folder: "/work/web")
    written.text = "half a message"
    let before = (written.text, written.folder, written.agent, written.worktree, written.worktreeName, written.refusal)
    // the palette starts a session
    let palette = try await draft(defaults: paletteDefaults, host: host, loaded: false)
    #expect(await palette.startSession(in: "/work/web", host: ServerChoice.thisMacID, text: "hello") == .started(SessionKey(thisMac: opened)))
    #expect(written.text == before.0 && written.folder == before.1 && written.agent == before.2 && written.worktree == before.3 && written.worktreeName == before.4 && written.refusal == before.5)
    // and one that refuses
    host.refuse["open"] = ControlError.remote(Refusal(code: nil, text: "nope"))
    let refused = try await draft(defaults: paletteDefaults, host: host, loaded: false)
    #expect(await refused.startSession(in: "/work/web", host: ServerChoice.thisMacID, text: "hello") == .refused("nope"))
    #expect(written.text == before.0 && written.folder == before.1 && written.agent == before.2 && written.worktree == before.3 && written.worktreeName == before.4 && written.refusal == before.5)
}

// MARK: in Spanish (design/copy/es.json)

/// The same draft as `draft`, saying its words in Spanish.
@MainActor private func spanishDraft(_ host: FakeChat, health: HealthStore? = nil, projects: String = "/nowhere") async -> NewSessionModel {
    host.projectsFolder = projects
    let model = NewSessionModel(
        host: host, hostId: ServerChoice.thisMacID, health: health, ensureHost: { true }, log: { _ in }, sleep: { _ in }, readSessionsConfig: { nil },
        bundle: spanish.bundle, locale: spanish.locale)
    await model.load()
    await model.openPicker()
    return model
}

@MainActor @Test func theDraftsSentenceAndWarningAreSpanish() async {
    let host = FakeChat()
    host.workspaces["/w/dirty"] = WorkspaceInfo(folder: "/w/dirty", branch: "main", defaultBranch: "main", dirty: 2, branches: [.init(name: "main", remote: false), .init(name: "feat/x", remote: false)])
    host.workspaces["/w/one"] = WorkspaceInfo(folder: "/w/one", branch: "main", defaultBranch: "main", dirty: 1, branches: [.init(name: "main", remote: false)])
    host.workspaces["/w/plain"] = WorkspaceInfo(folder: "/w/plain", git: false)
    let model = await spanishDraft(host)
    #expect(model.sentence == "Trabaja en Elige un espacio de trabajo… en la carpeta base")
    await model.choose(folder: "/w/dirty")
    #expect(model.sentence == "Trabaja en dirty en la carpeta base (main)" && model.sentenceRest == "en la carpeta base (main)")
    #expect(model.warning == "2 archivos sin confirmar en la carpeta. Un worktree los mantiene fuera del camino del agente.")
    model.choose(startBranch: "feat/x")
    #expect(model.warning == "2 archivos sin confirmar en la carpeta, así que cambiar su rama fallará y se queda en la rama en la que está. Guarda el trabajo primero o usa un worktree.")
    let step = model.sendSteps.first
    #expect(step?.title == "Cambiar la rama de la carpeta")
    #expect(step?.parts == [.text("Cambia la carpeta de "), .code("main"), .text(" a "), .code("feat/x"), .text(" al enviar.")])
    await model.choose(folder: "/w/one")
    #expect(model.warning == "1 archivo sin confirmar en la carpeta. Un worktree los mantiene fuera del camino del agente.")
    await model.choose(folder: "/w/plain")
    #expect(model.sentence == "Trabaja en plain en la carpeta (no es un repositorio git: sin worktree)" && model.sentenceRest == "en la carpeta (no es un repositorio git: sin worktree)")
    #expect(model.olderHostNotice == "El servicio de sesiones es más antiguo que esta app, así que no puede iniciar una sesión. Reinícialo para usar el Carrier instalado.")
}

@MainActor @Test func theDraftsNewProjectNoteAndNoProviderReasonAreSpanish() async {
    let host = FakeChat()
    let model = await spanishDraft(host)
    model.choose(newProject: "my-idea")
    #expect(model.projectNote == "/nowhere/local/my-idea se creará, con git listo, cuando se envíe el mensaje.")
    #expect(model.sentence.hasSuffix("en la carpeta (proyecto nuevo, aún sin commits: sin worktree)"))

    let down = FakeChat()
    down.agents = [ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: false), ChatAgent(name: "pi", harness: "pi", found: true)]
    down.healthReply = agentHealth(["claude": .signedOut, "codex": .missing, "pi": .signedOut])
    down.capabilities.insert(.health)
    let store = HealthStore(host: down)
    await store.check(.open)
    let none = await spanishDraft(down, health: store)
    #expect(none.agents.map { $0.note(bundle: spanish.bundle, locale: spanish.locale) } == ["sin sesión iniciada", "no instalado", "sin sesión iniciada"])
    #expect(none.noAgentReason == "Ningún proveedor puede iniciar una sesión: claude está sin sesión iniciada, codex está no instalado, pi está sin sesión iniciada.")
}

@MainActor @Test func theSendStepsOfARepositoryAndAWorktreeAreSpanish() async {
    let host = FakeChat()
    host.workspaces["/w/api"] = startSides
    host.capabilities.insert(.worktreeStart)
    let model = await spanishDraft(host)
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    #expect(model.sendSteps.map(\.title) == ["Traer lo último de origin/main", "Crear una rama propia"])
    #expect(model.sendSteps[0].parts == [.text("Antes hace fetch de "), .code("origin"), .text(". Si no se puede contactar, el worktree empieza desde tu copia local.")])
    #expect(model.sendSteps[1].parts.contains(.text(" en una carpeta aparte. Tu carpeta actual no se toca.")))
    #expect(model.sentence.hasPrefix("Trabaja en api en un worktree nuevo carrier/"))

    host.branchesOf["AshuLab/carrier"] = RepoBranches(defaultBranch: "main", branches: ["main"])
    await model.choose(repo: "AshuLab/carrier")
    await model.useWorktree(true)
    #expect(model.sendSteps.map(\.title) == ["Descargar el repositorio", "Crear una rama propia"])
    #expect(model.sendSteps[0].parts.first == .text("Al enviar, Carrier descarga "))
    #expect(model.sendSteps[1].parts.last == .text(" en una carpeta aparte."))
}

@MainActor @Test func aRepositoryThatIsOnThisMacIsUpdatedAndTheStepIsSpanish() async throws {
    let root = try projectsRoot(["AshuLab/carrier"])
    defer { try? FileManager.default.removeItem(atPath: root) }
    let host = FakeChat()
    host.workspaces[root + "/AshuLab/carrier"] = WorkspaceInfo(folder: root + "/AshuLab/carrier", branch: "main", defaultBranch: "main", branches: [.init(name: "main", remote: false)])
    let model = await spanishDraft(host, projects: root)
    await model.choose(repo: "AshuLab/carrier")
    #expect(model.sendSteps.map(\.title) == ["Actualizar el repositorio"])
    #expect(model.sendSteps.first?.parts == [.text("Antes actualiza "), .code("AshuLab/carrier"), .text(" desde GitHub")])
}

@MainActor @Test func theSameAgentNameOfTwoHostsKeepsTwoOffersAndOneHostsRevisionDropsOnlyItsOwn() async throws {
    let file = tempFile()
    let mac = FakeChat(), studio = FakeChat()
    mac.offered["claude"] = offer("sonnet").options
    studio.offered["claude"] = offer("opus").options
    let store = AgentOfferStore(file: file)
    store.told(host: "this-mac", rev: "a")
    store.told(host: "studio", rev: "b")
    try await store.refresh("claude", host: "this-mac", client: mac)
    try await store.refresh("claude", host: "studio", client: studio)
    #expect(store.offer("claude", host: "this-mac") == offer("sonnet") && store.offer("claude", host: "studio") == offer("opus"))
    // the studio's accounts changed: its offers go and This Mac's stay, in memory and on disk
    store.told(host: "studio", rev: "c")
    #expect(store.offer("claude", host: "studio") == nil && store.offer("claude", host: "this-mac") == offer("sonnet"))
    let launched = AgentOfferStore(file: file)
    #expect(launched.offer("claude", host: "studio") == nil && launched.offer("claude", host: "this-mac") == offer("sonnet"))
    // a host that left the registry is forgotten
    launched.keep(hosts: ["studio"])
    #expect(launched.offer("claude", host: "this-mac") == nil && AgentOfferStore(file: file).offer("claude", host: "this-mac") == nil)
}

@MainActor @Test func aHostWithoutARevisionIsKeptInMemoryAndNeverWritten() async throws {
    let file = tempFile()
    let old = FakeChat()
    old.offered["claude"] = offer("sonnet").options
    let store = AgentOfferStore(file: file)
    store.told(host: "old", rev: nil)
    try await store.refresh("claude", host: "old", client: old)
    #expect(store.offer("claude", host: "old") == offer("sonnet"))
    #expect(AgentOfferStore(file: file).offer("claude", host: "old") == nil)
}

@MainActor @Test func anAnswerThatArrivesAfterTheHostsRevisionChangedIsGivenAndNotKept() async throws {
    let host = FakeChat()
    host.offered["claude"] = offer("sonnet").options
    let store = AgentOfferStore()
    store.told(host: "studio", rev: "a")
    // the host answers after 20 milliseconds: its offers change before that
    let asking = Task { try await store.refresh("claude", host: "studio", client: host) }
    try await Task.sleep(for: .milliseconds(5))
    store.told(host: "studio", rev: "b")
    let answered = try await asking.value
    #expect(answered == offer("sonnet") && store.offer("claude", host: "studio") == nil)
}

// MARK: the host of the draft (docs/adr/server/0080)

private let thisMac = ServerChoice.thisMacID
private func hostOptions(_ answering: [String], silent: [String] = []) -> [DraftHostOption] {
    answering.map { DraftHostOption(id: $0, answers: true) } + silent.map { DraftHostOption(id: $0, answers: false) }
}

@Test func aSessionSelectedGivesItsHostAndAProjectOfAHostGivesThatHost() {
    let hosts = hostOptions([thisMac, "b", "c"])
    // a session of host B: B, whatever was used last
    #expect(newSessionHost(selected: selectedHost(.session(SessionKey(host: "b", id: "s"))), lastUsed: "c", hosts: hosts) == "b")
    // a project of host C, which a `+` or a project's page names
    #expect(newSessionHost(selected: "c", lastUsed: "b", hosts: hosts) == "c")
    // a place that is not a session selects no host
    #expect(selectedHost(.home) == nil && selectedHost(.newSession) == nil && selectedHost(nil) == nil)
}

@Test func withNothingSelectedTheLastHostASessionStartedOnIsUsedWhileItAnswers() {
    #expect(newSessionHost(selected: nil, lastUsed: "b", hosts: hostOptions([thisMac, "b"])) == "b")
    // never used one, or a record that is empty: This Mac
    #expect(newSessionHost(selected: nil, lastUsed: nil, hosts: hostOptions([thisMac, "b"])) == thisMac)
    #expect(newSessionHost(selected: nil, lastUsed: "", hosts: hostOptions([thisMac, "b"])) == thisMac)
}

@Test func aHostThatDoesNotAnswerGivesWayToThisMacAndThenToTheFirstOneThatDoes() {
    // the last host is not connected: This Mac answers
    #expect(newSessionHost(selected: nil, lastUsed: "b", hosts: hostOptions([thisMac], silent: ["b"])) == thisMac)
    // the selected one is not connected: This Mac too, not the last one
    #expect(newSessionHost(selected: "b", lastUsed: "c", hosts: hostOptions([thisMac, "c"], silent: ["b"])) == thisMac)
    // This Mac does not answer either: the first connected, in the order the hosts are listed
    #expect(newSessionHost(selected: nil, lastUsed: "b", hosts: [.init(id: thisMac, answers: false), .init(id: "b", answers: false), .init(id: "c", answers: true), .init(id: "d", answers: true)]) == "c")
    // none answers: no host
    #expect(newSessionHost(selected: "b", lastUsed: "b", hosts: hostOptions([], silent: [thisMac, "b"])) == nil)
    #expect(newSessionHost(selected: nil, lastUsed: nil, hosts: []) == nil)
}

/// The hosts of a draft: each a fake chat, with the ones that answer and the memory of the last host a session was started on.
@MainActor private final class HostRig {
    var chats: [String: FakeChat] = [thisMac: FakeChat(), "b": FakeChat(), "c": FakeChat()]
    var answering: Set<String> = [thisMac, "b", "c"]
    var last: String?
    var remembered: [String] = []
    var order = [thisMac, "b", "c"]

    var hosts: DraftHosts {
        DraftHosts(
            options: { [self] in order.map { DraftHostOption(id: $0, answers: answering.contains($0)) } },
            resolve: { [self] id in chats[id].map { DraftHost(id: id, name: id == thisMac ? "This Mac" : "Box \(id)", client: $0) } },
            lastUsed: { [self] in last }, remember: { [self] in remembered.append($0) })
    }

    func draft(sessionsJSON: String? = nil) -> NewSessionModel {
        let file = sessionsJSON.map { Data($0.utf8) }
        return NewSessionModel(
            host: chats[thisMac]!, hostId: thisMac, hosts: hosts, ensureHost: { true }, log: { _ in }, sleep: { _ in }, readSessionsConfig: { file }, bundle: english.bundle, locale: english.locale)
    }
}

@MainActor @Test func theDraftOpensOnTheHostOfTheSessionSelectedOrOfTheProjectAskedFor() {
    let rig = HostRig()
    rig.last = "c"
    let draft = rig.draft()
    draft.opened(from: .session(SessionKey(host: "b", id: "s")))
    #expect(draft.hostId == "b" && draft.noHostAnswers == false)
    // nothing selected: the last host a session was started on
    draft.opened(from: .home)
    #expect(draft.hostId == "c")
    // a `+` of a project of B, with a session of C selected: the project's host is the one
    draft.start(in: "/w/api", host: "b")
    draft.opened(from: .session(SessionKey(host: "c", id: "s")))
    #expect(draft.hostId == "b")
    // opening New session again from the draft itself, with nothing named, keeps the host
    draft.opened(from: .newSession)
    #expect(draft.hostId == "b")
}

@MainActor @Test func theLastHostThatDoesNotAnswerGivesWayAndNoHostAtAllSaysSoInWords() {
    let rig = HostRig()
    rig.last = "b"
    rig.answering = [thisMac, "c"]
    let draft = rig.draft()
    draft.opened(from: .home)
    #expect(draft.hostId == thisMac)
    rig.answering = ["c"]
    draft.opened(from: .home)
    #expect(draft.hostId == "c")
    rig.answering = []
    draft.opened(from: .home)
    #expect(draft.noHostAnswers && draft.canSendWithText == false && draft.noHostNotice == "No host answers. Start the server of This Mac in Settings, or check your remote hosts.")
    // a host that connects later is taken as soon as the app says the hosts changed
    rig.answering = ["b"]
    draft.hostsChanged()
    #expect(draft.noHostAnswers == false && draft.hostId == "b")
}

@MainActor @Test func theHostPickedInTheSheetChangesOnlyThatDraftAndIsRememberedOnlyWhenASessionStartsThere() async {
    let rig = HostRig()
    let draft = rig.draft()
    let palette = rig.draft()
    await draft.load()
    draft.choose(host: "b")
    #expect(draft.hostId == "b" && palette.hostId == thisMac && rig.remembered.isEmpty)
    // a picked host stays through a change of the hosts that answer while it still answers
    rig.answering = [thisMac, "b"]
    draft.hostsChanged()
    #expect(draft.hostId == "b")
    // and is given up when it stops answering
    rig.answering = [thisMac]
    draft.hostsChanged()
    #expect(draft.hostId == thisMac)
    draft.choose(host: "c")
    await draft.load()
    await draft.choose(folder: "/w/api")
    draft.text = "hi"
    #expect(await draft.send() == opened)
    #expect(rig.remembered == ["c"] && rig.chats["c"]?.plans.count == 1 && rig.chats[thisMac]?.plans.isEmpty == true)
}

@MainActor @Test func aDraftOnAnotherHostStartsOverAndReadsNothingOfThisMacsSessionsFile() async {
    let rig = HostRig()
    for id in [thisMac, "b"] {
        rig.chats[id]?.workspaces["/w/api"] = startSides
        rig.chats[id]?.capabilities.insert(.worktreeStart)
    }
    // This Mac's sessions.json says `local`: it is This Mac's setting, not another host's
    let draft = rig.draft(sessionsJSON: #"{"worktreeStart":"local"}"#)
    await draft.load()
    await draft.choose(folder: "/w/api")
    await draft.useWorktree(true)
    #expect(draft.startTab == .local)
    draft.choose(host: "b")
    #expect(draft.folder == nil)
    await draft.load()
    await draft.choose(folder: "/w/api")
    await draft.useWorktree(true)
    #expect(draft.startTab == .remote && draft.hostId == "b")
}

@MainActor @Test func aFileOfThisMacCannotBeAttachedToASessionOnAnotherHostAndIsDroppedWhenTheHostChanges() {
    let rig = HostRig()
    let draft = rig.draft()
    #expect(draft.canAttachFiles && draft.attachRefusal == nil)
    draft.files = [AttachedFile(path: "/c/pending/1/shot.png", kind: .image, size: 10)]
    draft.choose(host: "b")
    #expect(draft.canAttachFiles == false && draft.files.isEmpty)
    #expect(draft.attachRefusal == "A file of this Mac cannot be attached to a session on Box b: it cannot read it. Write what it needs in the message, or start the session on This Mac.")
    draft.choose(host: thisMac)
    #expect(draft.attachRefusal == nil)
    // a conversation says the same for its own host
    #expect(fileAttachRefusal(host: thisMac, hostName: "This Mac") == nil)
    #expect(fileAttachRefusal(host: "b", hostName: "Studio", bundle: english.bundle, locale: english.locale)?.contains("Studio") == true)
    #expect(fileAttachRefusal(host: "b", hostName: "Studio", bundle: spanish.bundle, locale: spanish.locale)?.hasPrefix("Un archivo de esta Mac") == true)
}

@MainActor @Test func theCommandPaletteStartsInTheHostOfTheProjectAndGivesBackTheKeyOfThatHost() async {
    let rig = HostRig()
    rig.chats["b"]?.workspaces["/w/api"] = cleanRepo("/w/api")
    let palette = rig.draft()
    let said = await palette.startSession(in: "/w/api", host: "b", text: "fix it")
    #expect(said == .started(SessionKey(host: "b", id: opened)))
    #expect(rig.chats["b"]?.plans.count == 1 && rig.chats[thisMac]?.plans.isEmpty == true)
    // a host that does not answer is refused in words and nothing is made on another
    rig.answering = [thisMac]
    let down = await rig.draft().startSession(in: "/w/api", host: "b", text: "fix it")
    #expect(down == .refused("Box b does not answer, so a session cannot start there. Try again when it is connected."))
    #expect(rig.chats["b"]?.plans.count == 1 && rig.chats[thisMac]?.plans.isEmpty == true)
}
