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

/// On the main actor, like the tests that drive it: the model's background fetch calls it from a task, and a dictionary or an array that the test changes meanwhile is a crash in the run and not a failed test.
@MainActor private final class FakeChat: SessionsHost {
    var agents: [ChatAgent] = [ChatAgent(name: "codex", harness: "codex", found: false), ChatAgent(name: "claude", harness: "claude", found: true)]
    var active: [SessionRecord] = []
    var archived: [SessionRecord] = []
    var calls: [String] = []
    var refuse: [String: Error] = [:]
    /// What `sessionsSettings` says the host's `sessions.json` holds: what a new session opens with, where it works and where a worktree is cut.
    var settings = SessionsSettingsRead()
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
    var openGate: (() async -> Void)?
    var taken: [String: NameCheck] = [:]
    /// The plan of each `open`.
    var plans: [SessionPlan] = []
    /// What `agentOptions` lists for each agent (one not listed fails) and how often it was asked.
    var offered: [String: [ChatOption]] = [:]
    var optionAsks: [String] = []
    /// What `agentOptions` lists to invoke.
    var commandsOffered: [String: [ChatCommand]] = [:]
    /// What `githubRepos` answers by page (one not listed is an empty last page) and the pages it was asked for.
    var repoPages: [Int: GithubReposPage] = [:]
    var repoCalls: [Int] = []
    /// What `repoBranches` answers by repository (one not listed is refused as for a repository the login cannot see) and what it was asked for.
    var branchesOf: [String: RepoBranches] = [:]
    var branchCalls: [String] = []
    /// The projects folder the draft reads; a test points it at the config's projects folder.
    var projects: () -> String = { "/projects" }

    func agents() async throws -> [ChatAgent] { agents }
    func sessionsSettings() async throws -> SessionsSettingsRead {
        if let error = refuse["sessionsSettings"] { throw error }
        return settings
    }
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
        guard let listed = offered[agent] else { throw ControlError.closed }
        return AgentOffer(options: listed, commands: commandsOffered[agent] ?? [])
    }
    func open(plan: SessionPlan) async throws -> String {
        calls.append("open \(plan.agent) \(plan.folder ?? "")")
        plans.append(plan)
        await openGate?()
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

@MainActor @Test func aWorkspacePlusOverADraftInProgressReplacesItsWorkspaceAndKeepsWhatWasWritten() async {
    let model = await draft(FakeChat())
    await model.choose(folder: "/w/web")
    model.text = "half a thought"
    model.start(in: "/w/api", host: thisMac)
    await model.load()
    #expect(model.folder == "/w/api" && model.text == "half a thought")
}

@MainActor @Test func aRestoredPlanGoesBeforeADraftAlreadyInProgressAndDoesNotReplaceIt() async {
    let model = await draft(FakeChat())
    model.text = "a new idea"
    model.restore(SessionPlan(agent: "claude", folder: "/w/api", text: "build the thing"))
    await model.load()
    #expect(model.text == "build the thing\na new idea")
}

@MainActor @Test func aLocalModelWhoseServerIsOffStaysChosenSoNothingGoesToTheCloudInstead() async {
    let host = FakeChat()
    host.offered["claude"] = [
        ChatOption(id: "model", label: "Model", values: [.init(id: "opus", label: "Opus", efforts: ["high"])], current: "opus"),
        ChatOption(id: "effort", label: "Effort", values: [.init(id: "high", label: "high")], current: "high"),
    ]
    let model = await draft(host)
    await model.loadOptions()
    model.choose(option: "model", value: "a model that is gone")
    #expect(model.draftPlan().options?["model"] == nil)
    model.choose(option: "model", value: "lmstudio:qwen/qwen3-4b")
    #expect(model.draftPlan().options?["model"] == "lmstudio:qwen/qwen3-4b")
    let menu = composerMenu(model.shownOptions, bundle: english.bundle, locale: english.locale)
    #expect(menu.models.first(where: \.ticked)?.detail == "LM Studio" && menu.reasoning == nil)
}

@MainActor @Test func aWorktreeStartsFromTheDefaultBranchAndTheBaseFolderKeepsItsOwn() async {
    let host = FakeChat()
    host.workspaces["/w/api"] = WorkspaceInfo(
        folder: "/w/api", branch: "docs/x", defaultBranch: "main",
        branches: [.init(name: "main", remote: false), .init(name: "docs/x", remote: false), .init(name: "origin/main", remote: true)])
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    #expect(model.startBranch == "docs/x" && model.branchChange == nil && model.draftPlan().branch == "docs/x")
    await model.useWorktree(true)
    #expect(model.startPoint?.ref == "origin/main" && model.draftPlan().branch == "main")
}

@MainActor @Test(arguments: [nil, "feat/x"]) func aResumedDraftKeepsAPickedBranchAndEachPlaceItsOwnWhenNoneWasPicked(pick: String?) async {
    for worktree in [true, false] {
        let host = FakeChat()
        host.workspaces["/w/api"] = WorkspaceInfo(
            folder: "/w/api", branch: "docs/x", defaultBranch: "main",
            branches: ["main", "docs/x", "feat/x"].map { .init(name: $0, remote: false) } + [.init(name: "origin/main", remote: true)])
        let model = await draft(host)
        await model.choose(folder: "/w/api")
        await model.useWorktree(worktree)
        if let pick { model.choose(startBranch: pick) }
        let resumed = await draft(host)
        await resumed.resumeDraft(NewSessionDraftRow(host: ServerChoice.thisMacID, record: NewSessionDraftRecord(id: "d", text: "hi", plan: model.draftPlan())))
        #expect(resumed.worktree == worktree && resumed.startBranch == model.startBranch)
        await resumed.useWorktree(true)
        #expect(resumed.startPoint?.ref == pick ?? "origin/main")
        await resumed.useWorktree(false)
        #expect(resumed.branchChange?.to == pick)
    }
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
    // a branch the folder no longer has leaves the draft as the project sets it, and the next load keeps it
    model.start(in: "/w/api", host: ServerChoice.thisMacID, branch: "gone")
    await model.load()
    #expect(model.folder == "/w/api" && model.worktree == false && model.startBranch == "main")
    await model.load()
    #expect(model.folder == "/w/api" && model.worktree == false)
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

@MainActor @Test func aMentionPickedWhileTheFirstMessageGoesStaysWithWhatWasTyped() async {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    model.text = "fix the bug"
    let mention = MessageReference.agent("codex", token: "@codex")
    host.openGate = { @MainActor in
        model.text = "fix the bug ask @codex"
        model.pickedReferences = [mention]
    }
    _ = await model.send()
    #expect(model.takeTypedSince(of: opened) == BoxContent(text: "ask @codex", references: [mention]))
}

@MainActor @Test func aHostThatCannotStartStopsTheSendBeforeOpen() async {
    let host = FakeChat()
    let model = await draft(host, hostStarts: false)
    await model.choose(folder: "/w/api")
    model.text = "hello"
    #expect(await model.send() == nil)
    #expect(model.refusal == .hostNotRunning && host.calls.isEmpty && model.text == "hello")
}

@Test func theClientOpensWithThePlanInsideJSONStringsAndReadsTheNewId() async throws {
    var lines: [String] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":3,\"pid\":1,\"startedAt\":0,\"version\":\"x\"}\n")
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
        connection.send("{\"event\":\"hello\",\"protocol\":3,\"pid\":1,\"startedAt\":0,\"version\":\"x\"}\n")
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

@MainActor @Test func aFolderTheHostWillNotReadIsSaidInWordsAndTheDraftStillWorksInIt() async {
    let host = FakeChat()
    host.refuse["workspace"] = ControlError.remote(.words("That folder is inside Carrier's own folders"))
    let model = await draft(host)
    await model.choose(folder: "/w/api")
    #expect(model.workspaceProblem == "That folder is inside Carrier's own folders" && model.workspace == nil)
    #expect(model.sentence == "Work in api on the base folder" && model.offersWorktree == false)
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

@MainActor @Test func aNameTheServerCouldNotCheckIsAskedAgainAndATakenOneStays() async {
    let host = FakeChat()
    host.taken["one"] = NameCheck(valid: true, free: false, reason: "taken")
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    host.refuse["checkName"] = ControlError.closed
    model.worktreeName = "two"
    await model.verifyName()
    #expect(model.canSend == false)
    host.refuse["checkName"] = nil
    await model.checkNameAgain()
    #expect(model.nameState == .free && model.worktreeName == "two")
    model.worktreeName = "one"
    await model.verifyName()
    let asked = host.calls.count
    await model.checkNameAgain()
    #expect(host.calls.count == asked && model.worktreeName == "one")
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
    #expect(host.plans.map(\.branch) == [nil] && host.plans.map(\.worktree) == [WorktreeRequest(from: "feat/x", name: "my-fix", startFrom: .local)])
}

@Test func thePlanPutsTheBranchOnTheWireWithNoWorktree() async throws {
    var lines: [String] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":3,\"pid\":1,\"startedAt\":0,\"version\":\"x\"}\n")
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
        connection.send("{\"event\":\"hello\",\"protocol\":3,\"pid\":1,\"startedAt\":0,\"version\":\"x\"}\n")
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

@MainActor @Test func theRepositoriesAreKeptByTheHostsModelAndALaterReadReplacesThemOrKeepsThemWithTheReason() async {
    let host = FakeChat()
    host.repoPages = [1: GithubReposPage(repos: [AvailableRepo(name: "ana/a")], hasMore: true), 2: GithubReposPage(repos: [AvailableRepo(name: "ana/b")], hasMore: false)]
    let model = ProjectsModel(host: host, bundle: english.bundle, locale: english.locale, isLocal: { true }, name: { "Mac" })
    await model.refreshRepositories()
    #expect(model.repositories.map(\.name) == ["ana/a", "ana/b"] && model.repositoriesProblem == nil && model.repositoriesLoading == false)
    host.refuse["githubRepos"] = ControlError.remote(.words("gh is not signed in"))
    await model.refreshRepositories()
    #expect(model.repositories.map(\.name) == ["ana/a", "ana/b"] && model.repositoriesProblem == "gh is not signed in")
    host.refuse["githubRepos"] = nil
    host.repoPages = [1: GithubReposPage(repos: [AvailableRepo(name: "ana/c")], hasMore: false)]
    await model.refreshRepositories()
    #expect(model.repositories.map(\.name) == ["ana/c"] && model.repositoriesProblem == nil)
    // an error that is no refusal is said too, and one the app caused by dropping the read says nothing
    host.refuse["githubRepos"] = ControlError.timeout
    await model.refreshRepositories()
    #expect(model.repositories.map(\.name) == ["ana/c"] && model.repositoriesProblem == "The sessions service is not answering")
    host.repoPages = [1: GithubReposPage(repos: [AvailableRepo(name: "ana/c")], hasMore: false)]
    host.refuse["githubRepos"] = nil
    await model.refreshRepositories()
    host.refuse["githubRepos"] = CancellationError()
    await model.refreshRepositories()
    #expect(model.repositoriesProblem == nil)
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
    for _ in 0..<15000 where done() == false { try? await Task.sleep(for: .milliseconds(2)) }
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
    #expect(state.sections.map(\.title) == ["Projects", "GitHub"])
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

@MainActor @Test func aDraftShowsWhatWasKeptForAnAgentAndKeepsItWhenTheHostFailsToAnswerAgain() async {
    let host = FakeChat()
    host.offered["claude"] = claudeOptions
    let offers = AgentOfferStore()
    offers.told(host: ServerChoice.thisMacID, rev: "a")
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

@MainActor @Test func aDraftWhoseOptionsTheHostCannotListSaysWhyUntilItDoes() async {
    let host = FakeChat()
    let model = await draft(host, offers: AgentOfferStore())
    await model.loadOptions()
    #expect(model.optionsRefusal != nil && model.loadingOptions == false)
    host.offered["claude"] = claudeOptions
    await model.loadOptions()
    #expect(model.optionsRefusal == nil && model.shownOptions.isEmpty == false)
}

// Which provider the draft offers: the ones the host found.

@Test func anAgentIsChoosableWhenTheHostFoundItsBinaryAndNotInstalledWhenItDidNot() {
    let agents = [ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: false)]
    let choices = agentChoices(agents)
    #expect(choices.map(\.available) == [true, false])
    #expect(choices.map { $0.note(bundle: english.bundle, locale: english.locale) } == [nil, "not installed"])
}

@MainActor @Test func withNoProviderFoundTheBoxSaysWhyAndSendIsOff() async {
    let host = FakeChat()
    host.agents = [ChatAgent(name: "claude", harness: "claude", found: false), ChatAgent(name: "codex", harness: "codex", found: false)]
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.choose(folder: "/w/api")
    model.text = "hello"
    #expect(model.agent == nil && model.canSend == false)
    #expect(model.noAgentReason == "No provider can start a session: claude is not installed, codex is not installed.")
    #expect(await model.send() == nil && host.calls.isEmpty)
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
    // the plan is given back once: coming back to the draft keeps the place and does not put the text in again
    await model.load()
    #expect(model.folder == "/w/api" && model.text == "build the thing\nthen test it")
}

// MARK: what each agent offers, kept

private func offer(_ model: String) -> AgentOffer {
    AgentOffer(options: [ChatOption(id: "model", label: "Model", values: [.init(id: model, label: model)], current: model)], commands: [])
}

// MARK: what Settings > Sessions says a new session opens with

@MainActor private func draft(_ host: FakeChat, starting start: NewSessionStart) async -> NewSessionModel {
    host.settings.defaults.start = start
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    return model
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

@MainActor @Test func anAccessTheAgentLacksBecomesAskingAndOneNotReadYetGoesWithTheMessage() async {
    let host = FakeChat()
    host.offered["claude"] = accessOptions
    let lacks = await draft(host, starting: NewSessionStart(access: ["permissionMode": "plan"]))
    await lacks.loadOptions()
    #expect(lacks.chosenOptions == ["permissionMode": "default"] && lacks.sentOptions == lacks.chosenOptions)
    let old = await draft(host, starting: NewSessionStart(access: ["approvalPolicy": "untrusted", "sandbox": "read-only"]))
    await old.loadOptions()
    #expect(old.chosenOptions == ["permissionMode": "default"])
    let none = await draft(host, starting: NewSessionStart())
    await none.loadOptions()
    #expect(none.sentOptions.isEmpty)
    // the list failed: what waits for it is sent, for the host to check
    host.refuse["agentOptions"] = ControlError.remote(Refusal(code: nil, text: "nope"))
    host.offered["claude"] = nil
    let unread = await draft(host, starting: NewSessionStart(model: "haiku", access: ["permissionMode": "plan"]))
    await unread.loadOptions()
    #expect(unread.chosenOptions.isEmpty && unread.sentOptions == ["permissionMode": "plan"])
}

// MARK: what Settings > Sessions says a new session opens in

@MainActor private func draft(_ host: FakeChat, workIn: WorkIn) async -> NewSessionModel {
    host.settings.defaults.workIn = workIn
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    return model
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

// Where a new worktree starts: the picker's Remote and Local tabs, the setting that opens one, and what is sent.

private let startSides = WorkspaceInfo(
    folder: "/w/api", branch: "main", defaultBranch: "main",
    branches: [
        .init(name: "main", remote: false), .init(name: "local-only", remote: false),
        .init(name: "origin/main", remote: true), .init(name: "origin/remote-only", remote: true),
    ]
)

/// A draft on `/w/api` (main on both sides, `local-only` never pushed) whose `sessions.json` says `setting`, in a new worktree.
@MainActor private func startDraft(_ host: FakeChat, setting: String? = nil) async -> NewSessionModel {
    host.workspaces["/w/api"] = startSides
    if let setting { host.settings = sessionsSettingsRead(#"{"worktreeStart":"\#(setting)"}"#) }
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    await model.load()
    await model.choose(folder: "/w/api")
    await model.useWorktree(true)
    model.text = "hi"
    return model
}

@MainActor @Test func theSendStepsBringTheLatestRemoteBranchBeforeCreatingTheBranchOnlyForARemoteStart() async {
    let model = await startDraft(FakeChat())
    #expect(model.sendSteps.map(\.title) == ["Bring the latest origin/main", "Create a branch of its own"])
    #expect(model.sendSteps.last?.parts.contains(.code("origin/main")) == true)
    model.choose(startTab: .local)
    #expect(model.sendSteps.map(\.title) == ["Create a branch of its own"] && model.sendSteps.first?.parts.contains(.code("main")) == true)
}

@MainActor @Test func aRepositoryToCloneHasNoTabsAndNoStartFrom() async {
    let host = FakeChat()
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

/// A host with `/w/api` as it is on disk (`behindInfo`) and as a fetch would leave it (`freshInfo`).
@MainActor private func fetchingHost() -> FakeChat {
    let host = FakeChat()
    host.workspaces["/w/api"] = behindInfo
    host.fetched = freshInfo
    return host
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

@Test func theWireOfFetchCarriesIfStale() async throws {
    var lines: [String] = []
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":3}\n")
        guard let line = connection.readLine(), let id = (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["id"] as? Int else { return }
        lines.append(line)
        connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"folder\":\"/w\",\"git\":false,\"bare\":false,\"linkedWorktree\":false,\"repo\":null,\"branch\":null,\"defaultBranch\":null,\"dirty\":0,\"branches\":[],\"fetchedAt\":null}}\n")
    }
    defer { server.stop() }
    _ = try await SessionsClient(socketPath: { server.path }).fetch("/w", ifStale: true)
    #expect(lines.count == 1 && lines[0].contains("\"ifStale\":true"))
}

// A project's defaults for a new session (docs/specs/projects.md, Scope 11): they fill the draft when the project is chosen and win over Settings > Sessions.

/// A draft whose projects file holds `defaults` for `/work/web`; Settings > Sessions says `settings`.
@MainActor private func draft(defaults: String?, settings: WorkIn = .baseFolder, host given: FakeChat? = nil, found: Bool = true, loaded: Bool = true) async throws -> NewSessionModel {
    let host = given ?? FakeChat()
    let carrier = NSTemporaryDirectory() + "carrier-" + UUID().uuidString
    try FileManager.default.createDirectory(atPath: carrier, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: carrier) }
    let extra = defaults.map { #","defaults":\#($0)"# } ?? ""
    try Data(#"{"projects":[{"path":"/work/web","origin":"added"\#(extra)}]}"#.utf8).write(to: URL(fileURLWithPath: carrier + "/projects.json"))
    host.agents = [ChatAgent(name: "codex", harness: "codex", found: found), ChatAgent(name: "claude", harness: "claude", found: found)]
    host.workspaces["/work/web"] = WorkspaceInfo(
        folder: "/work/web", branch: "main", defaultBranch: "main",
        branches: [.init(name: "main", remote: false), .init(name: "develop", remote: false), .init(name: "origin/release", remote: true)]
    )
    host.settings.defaults.workIn = settings
    let projects = projectsModel(CloneHost(writing: carrier), repo: { _ in nil })
    await projects.refresh()
    let model = NewSessionModel(host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in }, projects: projects, bundle: english.bundle, locale: english.locale)
    if loaded { await model.load() }
    return model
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

// MARK: starting a session from the command palette (docs/macos/palette.md)
// The palette sends through a model of its own, built like the app's draft, so a message being written in the draft is never blanked.

private let paletteDefaults = #"{"agent":"claude","model":"haiku","workIn":"worktree","baseBranch":"develop","access":{"permissionMode":"acceptEdits"}}"#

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
    // no agent can work: none was found
    let host = paletteHost()
    let none = try await draft(defaults: paletteDefaults, host: host, found: false, loaded: false)
    let said = await none.startSession(in: "/work/web", host: ServerChoice.thisMacID, text: "hello")
    #expect(said == .refused(try #require(none.noAgentReason)) && none.noAgentReason?.contains("not installed") == true)
    #expect(host.plans.isEmpty && host.calls.contains { $0.hasPrefix("open") } == false)
    // the text stays, for the draft
    #expect(none.text == "hello")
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
@MainActor private func spanishDraft(_ host: FakeChat, projects: String = "/nowhere") async -> NewSessionModel {
    host.projectsFolder = projects
    let model = NewSessionModel(
        host: host, hostId: ServerChoice.thisMacID, ensureHost: { true }, log: { _ in }, sleep: { _ in },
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
}

// MARK: the host of the draft (docs/adr/server/0080)

private let thisMac = ServerChoice.thisMacID
private func hostOptions(_ answering: [String], silent: [String] = []) -> [DraftHostOption] {
    answering.map { DraftHostOption(id: $0, answers: true) } + silent.map { DraftHostOption(id: $0, answers: false) }
}

@Test func withNothingSelectedTheLastHostASessionStartedOnIsUsedWhileItAnswers() {
    #expect(newSessionHost(selected: nil, lastUsed: "b", hosts: hostOptions([thisMac, "b"])) == "b")
    // never used one, or a record that is empty: This Mac
    #expect(newSessionHost(selected: nil, lastUsed: nil, hosts: hostOptions([thisMac, "b"])) == thisMac)
    #expect(newSessionHost(selected: nil, lastUsed: "", hosts: hostOptions([thisMac, "b"])) == thisMac)
}

/// The hosts of a draft: each a fake chat, with the ones that answer and the memory of the last host a session was started on.
@MainActor private final class HostRig {
    var chats: [String: FakeChat] = [thisMac: FakeChat(), "b": FakeChat(), "c": FakeChat()]
    var answering: Set<String> = [thisMac, "b", "c"]
    var last: String?
    var remembered: [String] = []
    var order = [thisMac, "b", "c"]
    /// The hosts whose offers say they have scratch sessions.
    var scratch: Set<String> = []

    var hosts: DraftHosts {
        DraftHosts(
            options: { [self] in order.map { DraftHostOption(id: $0, answers: answering.contains($0)) } },
            resolve: { [self] id in chats[id].map { DraftHost(id: id, name: id == thisMac ? "This Mac" : "Box \(id)", client: $0) } },
            lastUsed: { [self] in last }, remember: { [self] in remembered.append($0) }, scratch: { [self] in scratch.contains($0) })
    }

    func draft(sessionsJSON: String? = nil) -> NewSessionModel {
        if let sessionsJSON { chats[thisMac]!.settings = sessionsSettingsRead(sessionsJSON) }
        return NewSessionModel(
            host: chats[thisMac]!, hostId: thisMac, hosts: hosts, ensureHost: { true }, log: { _ in }, sleep: { _ in }, bundle: english.bundle, locale: english.locale)
    }
}

@MainActor @Test func theDraftOpensOnTheHostOfTheSessionSelectedOrOfTheProjectAskedFor() {
    let rig = HostRig()
    rig.last = "c"
    let draft = rig.draft()
    draft.opened(from: .session(SessionKey(host: "b", id: "s")))
    #expect(draft.hostId == "b" && draft.noHostAnswers == false)
    // nothing selected: the last host a session was started on
    draft.opened(from: .usage)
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
    draft.opened(from: .usage)
    #expect(draft.hostId == thisMac)
    rig.answering = ["c"]
    draft.opened(from: .usage)
    #expect(draft.hostId == "c")
    rig.answering = []
    draft.opened(from: .usage)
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

@MainActor @Test func aDraftOnAnotherHostStartsOverAndReadsItsOwnSessionsSettings() async {
    let rig = HostRig()
    rig.chats["b"]?.settings = sessionsSettingsRead(#"{"worktreeStart":"remote","newSession":{"agent":"codex","effort":"high","workIn":"newWorktree"}}"#)
    for id in [thisMac, "b"] {
        rig.chats[id]?.workspaces["/w/api"] = startSides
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
    // the defaults are the ones of that host, not This Mac's
    #expect(draft.defaults.workIn == .newWorktree && draft.defaults.start.agent == "codex" && draft.defaults.start.effort == "high")
}

@MainActor @Test func aFolderOfThisMacCannotBeAttachedToASessionOnAnotherHostAndIsDroppedWhenTheHostChanges() {
    let rig = HostRig()
    let draft = rig.draft()
    #expect(draft.folderAttachRefusal == nil)
    draft.files = [AttachedFile(path: "/w/fixtures", kind: .folder, items: 3), AttachedFile(path: "/c/pending/1/shot.png", kind: .image, size: 10)]
    draft.choose(host: "b")
    // the folder is only a path of this Mac; the file goes again to the new host, from where it was dropped (a chip with no original is kept as it is)
    #expect(draft.files.map(\.kind) == [.image])
    #expect(draft.folderAttachRefusal == "A folder cannot be attached to a session on Box b: it is only a path on this Mac, which Box b cannot read. Attach the files in it, or start the session on This Mac.")
    draft.choose(host: thisMac)
    #expect(draft.folderAttachRefusal == nil)
    // a conversation says the same for its own host
    #expect(folderAttachRefusal(host: thisMac, hostName: "This Mac") == nil)
    #expect(folderAttachRefusal(host: "b", hostName: "Studio", bundle: english.bundle, locale: english.locale)?.contains("Studio") == true)
    #expect(folderAttachRefusal(host: "b", hostName: "Studio", bundle: spanish.bundle, locale: spanish.locale)?.hasPrefix("Una carpeta no se puede adjuntar") == true)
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

// MARK: the phone's card and chip

@MainActor @Test func theCardSaysWhereTheSessionWorksAndHasNoRowsWhereThereIsNoBranchToChoose() async {
    let host = FakeChat()
    host.workspaces["/w/plain"] = WorkspaceInfo(folder: "/w/plain", git: false)
    let model = await draft(host)
    #expect(model.workplace == nil)
    await model.choose(folder: "/w/plain")
    #expect(model.workplace == nil)
    await model.choose(folder: "/w/api")
    #expect(model.workplace == Workplace(worktree: false, newBranch: nil, from: "main"))
    // another branch for the folder is what the card says, and sending says it switches the folder; a worktree's own steps are the card's
    model.choose(startBranch: "origin/main")
    #expect(model.workplace?.from == "origin/main" && model.folderSteps.map(\.title) == ["Change the folder's branch"])
    await model.useWorktree(true)
    #expect(model.workplace?.worktree == true && model.workplace?.newBranch == "carrier/" + model.worktreeName && model.workplace?.from == "origin/main")
    #expect(model.folderSteps.isEmpty && model.sendSteps.isEmpty == false)
    model.worktreeName = ""
    #expect(model.workplace?.newBranch == "carrier/…")
}

@MainActor @Test func theAgentChipIsTheModelThenTheReasoningAndThenTheAccessWhenItIsFreerThanTheCarefulDefault() async {
    let host = FakeChat()
    host.offered["claude"] = claudeOptions + [
        ChatOption(id: "permissionMode", label: "Permissions", values: [.init(id: "default", label: "Ask"), .init(id: "acceptEdits", label: "Accept edits")], current: "default")
    ]
    let model = await draft(host)
    // while the agent's options are not known, the chip says the agent
    #expect(model.agentChip == ["claude"])
    await model.loadOptions()
    #expect(model.agentChip == ["Default", "High"])
    model.choose(option: "model", value: "haiku")
    model.choose(option: "effort", value: "low")
    model.choose(option: "permissionMode", value: "acceptEdits")
    #expect(model.agentChip == ["Haiku", "Low", "Accept edits"])
}

@Test func aModelRowSaysItsDescriptionElseItsExactNameWhenThatIsNotItsLabelAgain() {
    #expect(OptionRow.Choice(id: "m", label: "Opus", detail: "Most capable", version: "claude-opus-5-5").line == "Most capable")
    #expect(OptionRow.Choice(id: "m", label: "GPT-6-Luna", version: "gpt-6-luna").line == nil)
    #expect(OptionRow.Choice(id: "m", label: "Haiku", version: "claude-haiku-5-5").line == "claude-haiku-5-5")
}

@Test func theAgentTabsAreNamedAsTheHostsAccountsNameThemAndAnAgentItDidNotFindSaysWhy() {
    let offers = HostOffers(rev: "r", agents: [], accounts: ["claude": HostAccount(harness: "claude", displayName: "Claude Max", identity: ProviderIdentity(label: "Max"))])
    let tabs = agentTabs(agentChoices([ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "agy", harness: "agy", found: false)]), offers: offers, bundle: english.bundle, locale: english.locale)
    #expect(tabs.map(\.title) == ["Max", "agy"] && tabs.map(\.icon) == ["claude", "antigravity"])
    #expect(tabs.map(\.available) == [true, false] && tabs.map(\.note) == [nil, "not installed"])
}

// MARK: Scratch (docs/adr/sessions/0105)

@MainActor private func scratchDraft(offering: Set<String> = [thisMac]) async -> (rig: HostRig, draft: NewSessionModel) {
    let rig = HostRig()
    rig.scratch = offering
    let draft = rig.draft()
    await draft.load()
    return (rig, draft)
}

@MainActor @Test func theDraftsHostOffersScratchByItsOffersAndAHostThatSaysNothingHasNone() async {
    let (_, draft) = await scratchDraft(offering: [thisMac])
    #expect(draft.offersScratch)
    draft.choose(host: "b")
    #expect(draft.offersScratch == false)
    // a draft with no hosts to ask has none
    #expect(await chosenDraft(FakeChat()).offersScratch == false)
}

@MainActor @Test func choosingScratchFillsThePlanWithNoFolderNoBranchAndNoWorktreeAndSendingMakesTheScratchPlan() async {
    let (rig, draft) = await scratchDraft()
    let host = rig.chats[thisMac]!
    await draft.choose(folder: "/w/api")
    await draft.useWorktree(true)
    draft.chooseScratch()
    #expect(draft.inScratch && draft.hasWorkspace && draft.folder == nil && draft.worktree == false && draft.workspace == nil && draft.picked == nil)
    #expect(draft.sentence == "Work in Scratch" && draft.scratchNote == "A new empty folder, not a project, kept for a few days.")
    #expect(draft.offersWorktree == false && draft.warning == nil && draft.sendSteps.isEmpty && draft.projectNote == nil)
    // nothing but the text is missing, and nothing was asked of the host for it
    #expect(draft.canSendWithText && draft.canSend == false)
    draft.text = " look into the patch \n"
    #expect(draft.canSend)
    #expect(await draft.send() == opened)
    // the host's defaults: the agent chosen on load and no option of the person's, and the folder is the host's to make
    #expect(host.plans == [SessionPlan(agent: "claude", workspace: .scratch, text: "look into the patch")])
    #expect(host.calls.last == "open claude ")
    // after the send the draft starts over, with no workspace
    #expect(draft.inScratch == false && draft.hasWorkspace == false)
}

@MainActor @Test func theScratchResultTheSheetListsForItsNameFillsThePlanAsItsButtonDoes() async {
    let (_, draft) = await scratchDraft()
    let listed = projectSheetState(mode: .newSession, query: "scratch", projects: [], home: "/Users/nobody", offersScratch: draft.offersScratch, bundle: english.bundle, locale: english.locale)
    guard let result = listed.defaultResult else { return #expect(Bool(false), "no result") }
    await draft.choose(result)
    #expect(draft.inScratch && draft.folder == nil && draft.newProject == nil)
}

@MainActor @Test func theChooserChangesScratchBackToAProjectAndAProjectToScratch() async {
    let (rig, draft) = await scratchDraft()
    draft.chooseScratch()
    #expect(draft.inScratch)
    await draft.choose(folder: "/w/api")
    #expect(draft.inScratch == false && draft.folder == "/w/api" && draft.sentence.hasPrefix("Work in api") && draft.scratchNote == nil)
    draft.text = "hi"
    #expect(await draft.send() == opened)
    #expect(rig.chats[thisMac]?.plans == [SessionPlan(agent: "claude", folder: "/w/api", text: "hi")])
    draft.chooseScratch()
    #expect(draft.inScratch)
    draft.clearWorkspace()
    #expect(draft.inScratch == false && draft.hasWorkspace == false)
}

@MainActor @Test func scratchIsNeverChosenNorSentToAHostThatDoesNotOfferIt() async {
    let (rig, draft) = await scratchDraft(offering: [])
    draft.chooseScratch()
    #expect(draft.inScratch == false && draft.hasWorkspace == false && draft.scratchNote == nil)
    draft.text = "hi"
    #expect(draft.canSend == false && draft.sentence != "Work in Scratch")
    #expect(await draft.send() == nil && rig.chats[thisMac]?.plans.isEmpty == true)
    // a host that stops saying it has them after Scratch was chosen is not sent the plan either
    rig.scratch = [thisMac]
    draft.chooseScratch()
    #expect(draft.canSend)
    rig.scratch = []
    #expect(draft.canSend == false && draft.planWorkspace == nil)
    #expect(await draft.send() == nil && rig.chats[thisMac]?.plans.isEmpty == true)
}

@MainActor @Test func changingTheHostOfTheDraftDropsScratchAndACancelledScratchPlanComesBack() async {
    let (rig, draft) = await scratchDraft(offering: [thisMac, "b"])
    draft.chooseScratch()
    draft.choose(host: "b")
    #expect(draft.scratch == false && draft.hasWorkspace == false)
    draft.choose(host: thisMac)
    draft.restore(SessionPlan(agent: "claude", workspace: .scratch, text: "again"))
    await draft.load()
    #expect(draft.inScratch && draft.text == "again")
    _ = rig
}

@MainActor @Test func aPendingScratchAskDoesNotSurviveARestoredPlan() async {
    let (_, draft) = await scratchDraft()
    #expect(draft.startScratch(on: thisMac))
    draft.restore(SessionPlan(agent: "claude", folder: "/w/api", text: "again"))
    await draft.load()
    #expect(draft.folder == "/w/api" && draft.inScratch == false)
    // the ask was spent by the restore: the next load keeps the project
    await draft.load()
    #expect(draft.folder == "/w/api" && draft.inScratch == false)
}

// MARK: the ways into Scratch (docs/adr/sessions/0105)

@MainActor @Test func aWayIntoScratchStartsOnTheHostTheRuleChoosesWhenItOffersScratchAndElseOnAnotherThatDoes() async {
    let (rig, draft) = await scratchDraft(offering: ["b"])
    rig.last = thisMac
    // the last host does not have it: the first that answers and does
    #expect(draft.scratchHost(preferring: nil) == "b")
    // the host of what is selected comes first when it has it
    rig.scratch = [thisMac, "b", "c"]
    #expect(draft.scratchHost(preferring: "c") == "c" && draft.scratchHost(preferring: nil) == thisMac)
    // a host that does not answer is not one: its offers are no use
    rig.scratch = ["b", "c"]
    rig.answering = [thisMac, "c"]
    #expect(draft.scratchHost(preferring: "b") == "c")
    // no host has it, or none that has it answers: no way in
    rig.scratch = []
    #expect(draft.scratchHost(preferring: nil) == nil)
    rig.scratch = ["b"]
    #expect(draft.scratchHost(preferring: nil) == nil && draft.canStartScratch(on: "b") == false && draft.canStartScratch(on: thisMac) == false)
}

@MainActor @Test func startingScratchOpensTheDraftOnThatHostWithScratchChosenAndNothingElse() async {
    let (rig, draft) = await scratchDraft(offering: [thisMac, "b"])
    draft.text = "kept"
    #expect(draft.startScratch(on: "b"))
    draft.opened(from: .sessions)
    #expect(draft.hostId == "b")
    await draft.load()
    #expect(draft.inScratch && draft.hasWorkspace && draft.folder == nil && draft.text == "kept")
    // asked once: the next load leaves the draft as the person has it
    draft.clearWorkspace()
    await draft.load()
    #expect(draft.inScratch == false)
    // another host that does not offer it is no way in, and the draft is as it was
    rig.scratch = [thisMac]
    #expect(draft.startScratch(on: "b") == false && draft.startScratch(on: "zzz") == false)
    await draft.load()
    #expect(draft.inScratch == false)
}

@MainActor @Test func startingScratchWhileAFolderWasAskedForWinsOverTheFolder() async {
    let (rig, draft) = await scratchDraft(offering: [thisMac])
    rig.chats[thisMac]?.workspaces["/w/api"] = WorkspaceInfo(folder: "/w/api", branches: [])
    draft.start(in: "/w/api", host: thisMac)
    #expect(draft.startScratch(on: thisMac))
    draft.opened(from: .sessions)
    await draft.load()
    #expect(draft.inScratch && draft.folder == nil)
    // and a folder asked for afterwards wins over a scratch asked for before
    #expect(draft.startScratch(on: thisMac))
    draft.start(in: "/w/api", host: thisMac)
    draft.opened(from: .sessions)
    await draft.load()
    #expect(draft.inScratch == false && draft.folder == "/w/api")
}

@MainActor @Test func askingInANewSessionFromAScratchSessionOrACallStartsScratchNotItsFolderAndFromAProjectSessionItsFolder() async {
    let (rig, draft) = await scratchDraft(offering: [thisMac])
    rig.chats[thisMac]?.workspaces["/w/api"] = WorkspaceInfo(folder: "/w/api", branches: [])
    let when = Date(timeIntervalSince1970: 0)
    let scratch = SessionRow(id: "s", title: "t", workspace: "Scratch", agent: "claude", state: .idle, updatedAt: when, folder: "/home/sessions/scratch/s", scratch: true)
    #expect(draft.start(askingAbout: scratch))
    draft.opened(from: .sessions)
    await draft.load()
    #expect(draft.inScratch && draft.folder == nil)
    let project = SessionRow(id: "p", title: "t", workspace: "api", agent: "claude", state: .idle, updatedAt: when, folder: "/w/api")
    #expect(draft.start(askingAbout: project))
    draft.opened(from: .sessions)
    await draft.load()
    #expect(draft.inScratch == false && draft.folder == "/w/api")
    var call = SessionRow(id: "c", title: "t", workspace: "c", agent: "claude", state: .idle, updatedAt: when, folder: "/home/sessions/calls/c")
    call.call = true
    #expect(draft.start(askingAbout: call))
    draft.opened(from: .sessions)
    await draft.load()
    #expect(draft.inScratch && draft.folder == nil)
    // a host that does not offer scratch any more is no way in
    rig.scratch = []
    #expect(draft.start(askingAbout: scratch) == false)
}

@MainActor @Test func aCancelledScratchPlanIsKeptWhenTheHostsOffersLoadAfterTheDraft() async {
    let (rig, draft) = await scratchDraft(offering: [])
    draft.restore(SessionPlan(agent: "claude", workspace: .scratch, text: "again"))
    await draft.load()
    // the offers are not in yet: the choice is kept, but nothing says Scratch is the workspace nor sends it
    #expect(draft.scratch && draft.inScratch == false && draft.text == "again")
    draft.text = "again"
    #expect(draft.canSend == false)
    rig.scratch = [thisMac]
    #expect(draft.inScratch && draft.hasWorkspace && draft.canSend)
    #expect(await draft.send() == opened)
    #expect(rig.chats[thisMac]?.plans == [SessionPlan(agent: "claude", workspace: .scratch, text: "again")])
}

@MainActor @Test func aBoxThatKeepsItsFilesBesideTheTextSendsThemAsPathsAndARefusalKeepsBoth() async throws {
    let host = FakeChat()
    let model = await draft(host)
    await model.choose(folder: "/w/web")
    var file = AttachedFile(path: "/w/pending/notes.md", kind: .other)
    model.files = [file]
    // a file alone is something to send, and one that is still on its way is waited for
    #expect(model.canSendBox && model.canSend == false)
    file.uploading = 0
    model.files = [file]
    #expect(model.canSendBox == false)
    file.uploading = nil
    model.files = [file]
    host.refuse["open"] = ControlError.remote(.words("That folder cannot be read"))
    #expect(await model.sendWithFiles() == nil)
    #expect(model.text == "" && model.files == [file] && model.refusal != nil)
    host.refuse["open"] = nil
    model.text = "  Read these  "
    #expect(await model.sendWithFiles() != nil)
    #expect(host.plans.last?.text == messageWithAttachments("Read these", files: [file]).trimmingCharacters(in: .whitespacesAndNewlines))
    #expect(host.plans.last?.text.contains("/w/pending/notes.md") == true && model.files.isEmpty && model.text == "")
}
