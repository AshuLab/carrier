import Foundation

/// The sessions service over a connection, local (its Unix socket) or remote (its WebSocket) as its address says (docs/adr/server/0069). What the app reads over
/// and over (`list`, `events`, the hello's version and the updates of the sessions) goes through the one connection `SessionsLink` keeps for the address;
/// everything else is an action, one connection per call, except the upload of a file, which takes the kept one too. A host that is not there, or goes away mid-call, is `ControlError.closed`; an error reply is `.remote`.
public struct SessionsClient: SessionsHost {
    /// Read at each request: the Carrier folder is worked out again at each connection.
    let address: () -> ServiceAddress
    /// What each session's options and commands were when the host last sent them, so the host can leave them out of the next answers.
    private let lists = ListsMemory()
    private let held = EventsMemory()

    /// How `carrier config` is run for a request the host cannot take; nil in a context that makes none.
    private let configLauncher: CarrierConfigLauncher?
    /// The reader of an address: the one `SessionsLink` keeps for it, except where a test brings its own (`HostConnections`' tests).
    private let links: @Sendable (ServiceAddress) -> SessionsLink

    /// A client has the address of one host and no default: the app's are `HostConnections`', and a caller that holds a host asks `HostConnections.shared.client(for:)`.
    public init(address: @escaping () -> ServiceAddress, configLauncher: CarrierConfigLauncher? = nil) {
        self.init(address: address, configLauncher: configLauncher, links: { SessionsLink.link(for: $0) })
    }

    init(address: @escaping () -> ServiceAddress, configLauncher: CarrierConfigLauncher? = nil, links: @escaping @Sendable (ServiceAddress) -> SessionsLink) {
        self.address = address
        self.configLauncher = configLauncher
        self.links = links
    }

    /// The local connection to the sessions service whose socket is at `socketPath`.
    public init(socketPath: @escaping () -> String, configLauncher: CarrierConfigLauncher? = nil) {
        self.init(address: { .unix(path: socketPath()) }, configLauncher: configLauncher)
    }

    /// This client's host with `configLauncher` for the requests only `carrier config` can take when the host is This Mac's and does not answer (a remote host never gets it).
    public func launching(config configLauncher: CarrierConfigLauncher?) -> SessionsClient {
        SessionsClient(address: address, configLauncher: configLauncher, links: links)
    }

    public func agents() async throws -> [ChatAgent] {
        let target = address()
        return try await sessionsRequest(target, "agents")
    }

    /// From the kept connection: it launches no agent and runs no probe, so it is cheap to ask whenever a host connects.
    public func offers() async throws -> HostOffers {
        try await link.readOffers()
    }

    public var heldOffers: HostOffers? { link.offers }

    public func offerNotices() async -> AsyncStream<String>? { await link.offerNotices() }

    public func list(archived: Bool) async throws -> [SessionRecord] { try await link.list(archived: archived) }

    public func sessionUpdates() async -> AsyncStream<SessionsUpdate> { await link.sessions() }

    /// Reads the list now and not at the end of the wait; with `archived`, the archived list too (after an archive, a restore or a delete).
    public func refreshSessions(archived: Bool) { link.refresh(archived: archived) }

    var link: SessionsLink { links(address()) }

    /// The host may ask the agent what it lists and moves the attached files before it answers, and asking again after a timeout would make a second session: the wait is long. Reaching it is not.
    public func open(plan: SessionPlan) async throws -> String {
        let fields = ",\"plan\":" + plan.wire
        let target = address()
        let reply: OpenedReply = try await sessionsRequest(target, "open", fields: fields, timeout: 60, connect: 10)
        return reply.session.id
    }

    /// The host reads git and copies the transcript before it answers, and asking again after a timeout would make a second fork: the wait is long.
    public func fork(_ id: String, at eventId: Int) async throws -> String {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"eventId\":\(eventId)"
        let target = address()
        let reply: OpenedReply = try await sessionsRequest(target, "fork", fields: fields, timeout: 30)
        return reply.session.id
    }

    public func retryPreparation(_ id: String) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\""
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "retryPreparation", fields: fields)
    }

    /// Deleting a worktree takes git a while, so the wait for the reply is longer than the 5 seconds of the other requests.
    public func cancelPreparation(_ id: String) async throws -> SessionPlan? {
        let fields = ",\"sessionId\":\"\(try wireId(id))\""
        let target = address()
        let reply: CancelledReply = try await sessionsRequest(target, "cancelPreparation", fields: fields, timeout: 30)
        return try reply.plan?.plan
    }

    public func agentOptions(_ agent: String) async throws -> AgentOffer {
        let fields = ",\"agent\":\(jsonString(agent))"
        let target = address()
        // starting the agent to read its options takes a few seconds
        return try await sessionsRequest(target, "agentOptions", fields: fields, timeout: 30)
    }

    /// The host runs its own CLI (a few seconds, up to its twenty), so the wait is longer than the 5 of the other requests.
    public func harnessModels(_ harness: String) async throws -> [ModelOption] {
        let fields = ",\"harness\":\(jsonString(harness))"
        let target = address()
        let reply: HarnessModelsReply = try await sessionsRequest(target, "harnessModels", fields: fields, timeout: 30)
        return reply.options
    }

    public func workspace(_ folder: String) async throws -> WorkspaceInfo {
        let fields = ",\"folder\":\(jsonString(folder))"
        let target = address()
        return try await sessionsRequest(target, "workspace", fields: fields)
    }

    public func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo {
        let fields = ",\"folder\":\(jsonString(folder))" + (ifStale ? ",\"ifStale\":true" : "")
        let target = address()
        // the host gives a fetch 60 seconds, so the wait is longer than that
        return try await sessionsRequest(target, "fetch", fields: fields, timeout: 70)
    }

    public func suggestName(_ folder: String) async throws -> String {
        let fields = ",\"folder\":\(jsonString(folder))"
        let target = address()
        let reply: SuggestedName = try await sessionsRequest(target, "suggestName", fields: fields)
        return reply.name
    }

    public func checkName(_ folder: String, _ name: String) async throws -> NameCheck {
        let fields = ",\"folder\":\(jsonString(folder)),\"name\":\(jsonString(name))"
        let target = address()
        return try await sessionsRequest(target, "checkName", fields: fields)
    }

    /// `carrier config` writes this Mac's own files, so it stands in only for the service of This Mac when it does not answer: a remote host that does not answer is refused, never written for on this machine (docs/adr/server/0079).
    private func launcher(for target: ServiceAddress) async -> CarrierConfigLauncher? {
        guard target.isLocal, let configLauncher else { return nil }
        return await link.answers() ? nil : configLauncher
    }

    public func sessionsSettings() async throws -> SessionsSettingsRead { try await link.read("getSessionsSettings") }

    public func engineConfig() async throws -> EngineConfigRead { try await link.read("getEngineConfig") }

    public func forgeAgents() async throws -> ForgeAgentsRead { try await link.read("listForgeAgents") }

    /// The host asks `gh` for the login, which has its own 30 seconds, so the wait for the reply is longer than the 5 of the other reads.
    public func engineSetup() async throws -> EngineSetupRead { try await link.read("getEngineSetup", timeout: 40) }

    /// The host reads each account's models before it writes the file (a local server's list has its own seconds), so the request waits longer; a second one would be refused, as the file is there.
    public func createEngineConfig(_ request: CreateEngineConfig) async throws -> EngineConfigReply {
        let target = address()
        if let configLauncher = await launcher(for: target) { return try await configLauncher.run(request.request, as: EngineConfigReply.self) }
        return try await sessionsRequest(target, request.command, fields: request.fields, timeout: 40)
    }

    /// To the socket when the host answers; with none running, `carrier config` takes it and writes the file with the same code.
    public func editSessionsSettings(_ changes: SessionsSettingChanges) async throws -> SessionsSettingsSaved {
        let fields = ",\"changes\":\(changes.json)"
        let target = address()
        if let configLauncher = await launcher(for: target) { return try await configLauncher.run(changes.request, as: SessionsSettingsSaved.self) }
        return try await sessionsRequest(target, "editSessionsSettings", fields: fields)
    }

    /// As `editSessionsSettings`; the host asks the engine to read the file before it answers, so the request waits longer.
    public func changeProviders(_ request: ProvidersRequest) async throws -> ProvidersSaved {
        let target = address()
        if let configLauncher = await launcher(for: target) { return try await configLauncher.run(request.request, as: ProvidersSaved.self) }
        return try await sessionsRequest(target, request.command, fields: request.fields, timeout: 15)
    }

    public func changeProjects(_ change: ProjectsChange) async throws -> ProjectsChanged {
        let target = address()
        if let configLauncher = await launcher(for: target) { return try await configLauncher.run(change.request, as: ProjectsChanged.self) }
        return try await sessionsRequest(target, change.cmd, fields: change.fields)
    }

    public func hostInfo() async throws -> HostInfo { try await link.read("hostInfo") }

    /// The host runs git in each project's folder, so the wait for the reply is longer than the 5 seconds of the other requests.
    public func listProjects() async throws -> [HostProject] { try await readProjects().projects }

    public func readProjects() async throws -> ProjectsRead {
        let reply: ProjectsListReply = try await link.read("listProjects", timeout: 20)
        return ProjectsRead(projects: reply.projects, rev: reply.rev)
    }

    public func projectNotices() async -> AsyncStream<String>? { await link.projectNotices() }
    public func engineConfigNotices() async -> AsyncStream<String>? { await link.engineConfigNotices() }
    public func fileNotices(_ id: String) async -> AsyncStream<Void>? { await link.fileNotices(id) }

    public func listDirectory(_ path: String) async throws -> DirectoryListing {
        // the host's own limit (src/sessions/server.ts): 1 to 4096 characters
        if path.isEmpty || path.count > 4096 { throw ControlError.remote(.folderUnusable) }
        return try await link.read("listDirectory", fields: ",\"path\":\(jsonString(path))", timeout: 10)
    }

    /// The version the host's hello said, if it said one.
    public func hostVersion() async throws -> String? { try await link.hostVersion() }

    /// A page has the host's 30 seconds for `gh`, so the wait for the reply is longer than the 5 seconds of the other requests.
    public func githubRepos(page: Int) async throws -> GithubReposPage {
        let fields = ",\"page\":\(page)"
        let target = address()
        return try await sessionsRequest(target, "githubRepos", fields: fields, timeout: 40)
    }

    /// Both of the host's `gh` calls have its 30 seconds, so the wait for the reply is longer than the 5 seconds of the other requests.
    public func repoBranches(_ repo: String) async throws -> RepoBranches {
        let fields = ",\"repo\":\(jsonString(repo))"
        let target = address()
        return try await sessionsRequest(target, "repoBranches", fields: fields, timeout: 40)
    }

    public func cloneProject(_ repo: String, into parent: String?) async throws -> ProjectClone {
        // the host's own limits (src/sessions/server.ts): a repository as owner/name, and a parent that is not empty or over 4096 characters
        guard isRepoName(repo) else { throw ControlError.remote(.repoInvalid(repo)) }
        if let parent, parent.isEmpty || parent.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"repo\":\(jsonString(repo))" + (parent.map { ",\"parent\":\(jsonString($0))" } ?? "")
        let target = address()
        return try await sessionsRequest(target, "cloneProject", fields: fields)
    }

    public func listProjectClones() async throws -> [ProjectClone] {
        let target = address()
        return (try await sessionsRequest(target, "listProjectClones") as ProjectClonesReply).clones
    }

    public func dismissClone(_ repo: String) async throws -> [ProjectClone] {
        let fields = ",\"repo\":\(jsonString(repo))"
        let target = address()
        return (try await sessionsRequest(target, "dismissClone", fields: fields) as ProjectClonesReply).clones
    }

    public func newProject(_ name: String, into parent: String?) async throws -> String {
        // the host's own limits (src/sessions/server.ts): a plain folder name, and a parent that is not empty or over 4096 characters
        if let refusal = projectNameProblem(name) { throw ControlError.remote(refusal) }
        if let parent, parent.isEmpty || parent.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"name\":\(jsonString(name))" + (parent.map { ",\"parent\":\(jsonString($0))" } ?? "")
        let target = address()
        return (try await sessionsRequest(target, "newProject", fields: fields) as NewProjectReply).folder
    }

    /// Each account's probe has its own seconds (Claude's takes about five), run in parallel, and the logs are read after them.
    public func usage(_ query: UsageQuery) async throws -> UsageSnapshot {
        let fields = query.wire
        let target = address()
        return try await sessionsRequest(target, "usage", fields: fields, timeout: 45)
    }

    public func usageOverride(_ override: UsageOverride) async throws {
        let fields = override.wire
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "usageOverride", fields: fields)
    }

    /// Every probe of the host has its five seconds, in parallel, and a version is read after them, so the wait is longer than the 5 of the other requests.
    public func providers() async throws -> HostProviders {
        let target = address()
        return try await sessionsRequest(target, "providers", timeout: 20)
    }

    public func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents {
        try await events(id, range: "\"after\":\(after)", limit: limit)
    }

    public func eventsBefore(_ id: String, before: Int?, limit: Int) async throws -> ChatEvents {
        try await events(id, range: "\"before\":" + (before.map(String.init) ?? "\"end\""), limit: limit)
    }

    private func events(_ id: String, range: String, limit: Int) async throws -> ChatEvents {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\(range),\"limit\":\(limit)"
        let kept = lists.kept(id)
        let known = kept.map { ",\"lists\":\"\($0.rev)\"" } ?? ""
        let reply: ChatEvents = try await link.read("events", fields: fields + ",\"reasoning\":true" + known + held.fields(id))
        return held.filled(lists.filled(reply, for: id, kept: kept), for: id)
    }

    public func liveEvents(of id: String) async -> AsyncStream<Int>? {
        guard let wired = try? wireId(id) else { return nil }
        return await link.follow(wired)
    }

    public func resume(_ id: String) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\""
        let target = address()
        // resuming starts the agent again and reads its whole history: a long session takes far more than the 5 seconds of a request that only asks
        let _: AnyReply = try await sessionsRequest(target, "resume", fields: fields, timeout: 60)
    }

    public func switchAgent(_ id: String, to agent: String) async throws -> AgentSwitch {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"agent\":" + jsonString(agent)
        let target = address()
        // the host checks the agent's sign-in and models and opens its conversation before it closes the old one: far more than the 5 seconds of a request that only asks
        return try await sessionsRequest(target, "switchAgent", fields: fields, timeout: 60)
    }

    /// The text goes on the wire JSON-encoded, so quotes, newlines and anything else in it stay inside the string.
    public func send(_ id: String, _ text: String) async throws { try await send(id, text, command: nil) }

    public func send(_ id: String, _ text: String, command: String?) async throws { try await send(id, text, command: command, references: []) }

    public func send(_ id: String, _ text: String, command: String?, references: [MessageReference]) async throws {
        try await send(id, text, command: command, references: references, steer: false)
    }

    public func send(_ id: String, _ text: String, command: String?, references: [MessageReference], steer: Bool) async throws {
        try await send(id, text, command: command, references: references, steer: steer, unheard: nil)
    }

    public func send(_ id: String, _ text: String, command: String?, references: [MessageReference], steer: Bool, unheard: String?) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"text\":" + jsonString(text) + (command.map { ",\"command\":" + jsonString($0) } ?? "")
            + (references.isEmpty ? "" : ",\"references\":" + referencesJSON(references))
            + (steer ? ",\"steer\":true" : "") + (unheard.map { ",\"unheard\":" + jsonString($0) } ?? "")
        let target = address()
        // the first message of a session waits while the host keeps the state of its folder, which reads every file of a repository
        let _: AnyReply = try await sessionsRequest(target, "send", fields: fields, timeout: 60)
    }

    public func stopTask(_ id: String, task: String) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"taskId\":" + jsonString(task)
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "stopTask", fields: fields)
    }

    /// Both ids go on the wire JSON-encoded, as they come from the provider.
    public func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {
        let encoder = JSONEncoder()
        var fields = ",\"sessionId\":\"\(try wireId(id))\",\"approvalId\":" + String(decoding: try encoder.encode(approval), as: UTF8.self)
            + ",\"choiceId\":" + String(decoding: try encoder.encode(choice), as: UTF8.self)
        if let answers { fields += ",\"answers\":" + String(decoding: try encoder.encode(answers), as: UTF8.self) }
        let target = address()
        let wire = fields
        let _: AnyReply = try await sessionsRequest(target, "answer", fields: wire)
    }

    public func setOption(_ id: String, option: String, value: String) async throws {
        let encoder = JSONEncoder()
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"option\":" + String(decoding: try encoder.encode(option), as: UTF8.self)
            + ",\"value\":" + String(decoding: try encoder.encode(value), as: UTF8.self)
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "setOption", fields: fields)
    }

    public func close(_ id: String) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\""
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "close", fields: fields)
    }

    public func archive(_ id: String, _ archived: Bool) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"archived\":\(archived)"
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "archive", fields: fields)
    }

    public func delete(_ id: String) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\""
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "delete", fields: fields)
    }

    public func rename(_ id: String, _ title: String) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"title\":" + jsonString(title)
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "rename", fields: fields)
    }

    private struct TitleReply: Decodable { let title: String }
    private struct TitlesReply: Decodable { let started: Int }

    /// The host's one generator call has 30 seconds and the call waits behind the one in progress, so the wait for the reply is longer than the 5 seconds of the other requests.
    public func regenerateTitle(_ id: String) async throws -> String {
        let fields = ",\"sessionId\":\"\(try wireId(id))\""
        let target = address()
        let reply: TitleReply = try await sessionsRequest(target, "regenerateTitle", fields: fields, timeout: 70)
        return reply.title
    }

    public func regenerateTitles() async throws -> Int {
        let target = address()
        let reply: TitlesReply = try await sessionsRequest(target, "regenerateTitles")
        return reply.started
    }

    /// The host takes 1 to 500 ids a request, so a longer list goes in several; a commit shared by two worktrees counts for both only when they are asked together.
    public func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] {
        let wired = try ids.map(wireId)
        let target = address()
        var previews: [SessionDeletePreview] = []
        for start in stride(from: 0, to: wired.count, by: 500) {
            let list = wired[start..<min(start + 500, wired.count)].map { "\"\($0)\"" }.joined(separator: ",")
            let reply: DeletePreviewReply = try await sessionsRequest(target, "deletePreview", fields: ",\"sessionIds\":[\(list)]")
            previews += reply.sessions
        }
        return previews
    }
}
