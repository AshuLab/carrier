import Foundation

// The app's side of the sessions service's socket (docs/specs/sessions-service.md, sessions-in-the-app.md): the requests it needs so far,
// a monitor that says whether the host answers, and the rule for the Sessions + flag. The slices that use more requests add them to `SessionsHost`.
// Here is the protocol; `SessionsClient.swift` is the host over its socket, and the types of its replies are
// `ChatAgent.swift`, `SessionRecord.swift`, `SessionsHostModels.swift`, `SessionPlan.swift` and `SessionsHostReplies.swift`.

/// Finds the host that owns a session from its key (docs/adr/server/0077): the app gives `HostConnections.client(for:)`, tests give fake hosts. Nil when that host is gone, and
/// whoever asks then refuses or behaves as a host that does not answer: it never falls back to another host.
public typealias SessionHosts = @MainActor (SessionKey) -> SessionsHost?

/// What the app needs from the sessions service's socket; the real one speaks to the socket, tests use a fake.
public protocol SessionsHost {
    func agents() async throws -> [ChatAgent]
    /// What the host offers: its chat agents, its accounts with the name and look each has, and the revision of both (docs/adr/server/0079). It launches no agent, so it is asked when a host connects and when it
    /// says it changed.
    func offers() async throws -> HostOffers
    /// What the host last said it offers, when already read without asking again; nil before `offers()` has been read.
    var heldOffers: HostOffers? { get }
    /// One element (the revision the host now has) each time the host says its offers changed, for as long as the stream is iterated; the caller asks `offers` when it is not the revision it holds. nil for a host that cannot be asked now: the caller asks again later. The stream ends when the host stops pushing.
    func offerNotices() async -> AsyncStream<String>?
    /// The other hosts this host's agents may use; nil when its `offers` do not say it takes these three requests (`SessionsClient+AllowedHosts.swift`).
    func allowedHosts() async throws -> [AllowedHost]?
    /// The host tries the other one first; a refusal's code says why it kept nothing.
    func allowHost(name: String, address: String, serverId: String, token: String?) async throws -> [AllowedHost]?
    func removeAllowedHost(_ serverId: String) async throws -> [AllowedHost]?
    func list(archived: Bool) async throws -> [SessionRecord]
    /// The sessions as the host reports them, one update at each read and the last one at once: the active list, the archived one, and whether
    /// the host answered (`SessionsUpdate`). The reads are shared by everyone who asks and end with the task that iterates.
    func sessionUpdates() async -> AsyncStream<SessionsUpdate>
    /// Creates a session from the plan, in one request that carries the first message, and returns its id at once: the host prepares it in
    /// the background (the `step` events of its conversation say how far). The host refuses a
    /// folder inside Carrier's own folders, a provider that is not logged in, and a message over its limit.
    func open(plan: SessionPlan) async throws -> String
    /// Repeats the steps of a failed preparation that did not finish (what was made is reused); refused in words for a session that is not in
    /// a failed preparation.
    func retryPreparation(_ id: String) async throws
    /// Stops the running step and deletes the session with its worktree; answers the plan it was opened with, for the draft to take back.
    /// Refused in words for a session that is not being prepared. Nil when the session stays (a worktree coming back: only its running action stops).
    func cancelPreparation(_ id: String) async throws -> SessionPlan?
    /// What an agent offers (its options with the values it would start with, and the commands to invoke) before a session exists; the host
    /// starts the agent to know, and keeps the answer.
    func agentOptions(_ agent: String) async throws -> AgentOffer
    /// The models the host's own CLI lists for a harness as a role names them (Antigravity's: `agy`, the full id with the level in it), as the host parsed them (docs/adr/server/0079, docs/adr/server/0084). The host runs that CLI with the account's own program and keeps the answer for the revision of its
    /// offers; the app runs nothing. Refused with a code when the host has no account that can run, its CLI fails, or it does not answer in time.
    func harnessModels(_ harness: String) async throws -> [ModelOption]
    /// What a folder is as a git repository (`WorkspaceInfo.git` is false for a plain folder); refused for a folder the host will not open.
    func workspace(_ folder: String) async throws -> WorkspaceInfo
    /// Fetches the folder's `origin` and answers what the folder is after it; a fetch that fails or takes too long is refused in words.
    /// With `ifStale` the host skips the git call when the last fetch is within its window and answers all the same.
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo
    /// A free generated name for a worktree of the folder: the part after `carrier/`.
    func suggestName(_ folder: String) async throws -> String
    /// Whether a typed name (the part after `carrier/`) is valid and free, and why not.
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck
    /// One page (1 to 100) of the repositories the person's `gh` login can read, thirty at a time, newest push first. Refused in words
    /// (`gh` missing or signed out, no network, too slow). Gh can take seconds.
    func githubRepos(page: Int) async throws -> GithubReposPage
    /// The default branch and the branches of `owner/repo`, read from GitHub with the person's `gh` login: the repository need not be on this
    /// Mac. Refused in words (`gh` missing or signed out, no network, not found or not visible, too slow).
    func repoBranches(_ repo: String) async throws -> RepoBranches
    /// Starts cloning `repo` (`owner/name`) into `parent/<owner>/<name>`, or into the projects folder when `parent` is nil, and answers at once with the clone
    /// (`cloning`): the host registers the folder as a project, with origin `cloned`, when git ends, and never makes Carrier watch it. One running for the same
    /// repository is shared, not started twice. Refused in words for a folder that is already a project or a parent inside Carrier's own folders.
    func cloneProject(_ repo: String, into parent: String?) async throws -> ProjectClone
    /// The clones started from Settings that are running or failed.
    func listProjectClones() async throws -> [ProjectClone]
    /// The worktrees of each project folder asked (1 to 100), in one request: its main clone and each worktree git lists for it under Carrier's worktrees folder that is still on disk, with
    /// branch, session, age and state. A folder that is gone or not a repository is refused in words in its own entry (`ProjectWorktreesOf.outcome`) and does not fail the others.
    func listProjectWorktrees(_ folders: [String]) async throws -> [ProjectWorktreesOf]
    /// Deletes the folder of a project Carrier made from the host's disk for good and takes the project out of the list, or touches nothing and answers what blocks it. Refused in words for any other project.
    func deleteProjectFolder(path: String) async throws -> [ProjectDeleteBlocker]
    /// What each project folder takes on disk as the host last measured it (nil bytes: never), and which of them it has queued or is measuring; `refresh` says what it
    /// measures meanwhile. A folder that is gone or not allowed is left out of the answer.
    func listProjectDisk(_ folders: [String], refresh: ProjectDiskRefresh) async throws -> ProjectDiskReply
    /// A project's worktrees and branches by category: a few git commands whatever the repository holds. `scope` nil is the summary.
    func listProjectRefs(_ folder: String, scope: RefCategory?, query: String, limit: Int) async throws -> ProjectRefsReply
    /// What removing each of `ids` (1 to 100) would lose, and whether it is safe to; one git no longer lists is left out. `refetch` fetches origin even when a fetch is recent.
    func checkProjectRefs(_ folder: String, ids: [String], refetch: Bool) async throws -> [ProjectRef]
    /// What Clean up takes, each one checked: safe, on this Mac, and not the branch a session comes back on.
    func findFinishedRefs(_ folder: String, scope: RefCategory?) async throws -> [ProjectRef]
    /// Removes each one (1 to 100), checked again just before, and says why for each one it did not.
    func removeProjectRefs(_ folder: String, items: [RefRemoval]) async throws -> [RefRemoved]
    /// Puts `data` (a PNG or a JPEG of at most 32 KiB) as the icon image of the project at `path`: the host keeps the file under a name of its own, clears the colour and the mark and deletes the previous
    /// image. Refused in words for an image it does not take.
    func setProjectIconImage(path: String, image: ProjectIconImage) async throws
    /// The icon image of the project at `path`, nil when it has none or the file is gone.
    func getProjectIconImage(path: String) async throws -> ProjectIconImage?
    /// The repositories the host's engine watches and whether it runs.
    func listWatchedRepos() async throws -> WatchedRepos
    /// Makes the engine of the host watch `repo` (`owner/name`) and answers the list as saved and what the running engine did with it.
    func watchProject(_ repo: String) async throws -> WatchedReposSaved
    /// Stops the engine of the host watching `repo`; as `watchProject` answers.
    func unwatchProject(_ repo: String) async throws -> WatchedReposSaved
    /// Forgets a failed clone (one that is running stays) and answers the clones that are left.
    func dismissClone(_ repo: String) async throws -> [ProjectClone]
    /// Makes `<parent>/local/<name>` (the projects folder when `parent` is nil) with `git init` and registers it in `projects.json` with origin `created`; answers its
    /// folder. Refused in words for a name that is not a plain folder name, a folder that is already there or a parent inside Carrier's own folders, and nothing is
    /// written then.
    func newProject(_ name: String, into parent: String?) async throws -> String
    /// The accounts of `providers.json` with their state, the harnesses found with no account and the local servers with their models; a file
    /// that does not match answers `problem`.
    func providers() async throws -> HostProviders
    /// Live quotas per account and what was used, filtered as asked; the host reads the machine's
    /// CLIs and logs, so it can take seconds.
    func usage(_ query: UsageQuery) async throws -> UsageSnapshot
    /// Sets or clears the price of a model for the cost in `usage`; refused in words for a rate the host cannot use.
    func usageOverride(_ override: UsageOverride) async throws
    /// Forks an idle session at a `turn_end` the host marked `forkable` (`eventId` is that event's) and answers the new session's id at once: the host
    /// prepares it in the background. Refused in words for a source that is not idle or a turn that cannot be forked.
    func fork(_ id: String, at eventId: Int) async throws -> String
    /// The events of a session after the cursor, at most `limit` (the host takes 1 to 200).
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents
    /// The newest `limit` events of a session (`before` nil) or the `limit` events immediately before an id, oldest first, never one the host still holds back or any after it.
    /// `more` of the reply says whether the session has older ones; `dbId` which database answered.
    func eventsBefore(_ id: String, before: Int?, limit: Int) async throws -> ChatEvents
    /// One element each time the host says the session changed (its latest event cursor, which may repeat: streaming text, the state and approvals change without a new event), for as long as the stream
    /// is iterated; the host then also counts the session as named, so the caller reads no `events` to keep it awake and reads `events` after its own cursor at each element (and on a slow timer, as a notice is at most once). nil for a host that cannot be asked now: the caller asks again
    /// at its next round. The stream ends when the host stops pushing.
    func liveEvents(of id: String) async -> AsyncStream<Int>?
    /// Opens a closed session's agent again; the host refuses a `send` to one that is not live.
    func resume(_ id: String) async throws
    /// Switches an idle session to another configured agent: it keeps its transcript and folder, and its new agent goes on with a handoff of what was said.
    /// Refused in words, with the session as it was, for a session that is working, waiting for an approval, preparing, archived or a child, for the agent it
    /// already has, an agent that is not configured, not found or signed out, a model the harness does not list, and a conversation that cannot open.
    /// the message box's panel asks for it (`ConversationModel.switchAgent`).
    func switchAgent(_ id: String, to agent: String) async throws -> AgentSwitch
    /// The host refuses it while the agent is answering ("The agent is still answering") and when it is over its character limit.
    func send(_ id: String, _ text: String) async throws
    /// `send` that invokes a command the session listed: `text` is what follows its name (nothing is allowed), and the host shows it as the
    /// slash and the name and tells the provider in the provider's own way.
    func send(_ id: String, _ text: String, command: String?) async throws
    /// `send` with what the text names (its `@` tags: sessions of this host and agents); the host takes the references it can resolve and refuses the rest in words.
    func send(_ id: String, _ text: String, command: String?, references: [MessageReference]) async throws
    /// `send` with `steer: true` delivers a message into the active turn without interrupting it; the host falls back to starting a normal turn if the turn just ended, and refuses with `session.notSteerable` when steering is not allowed.
    func send(_ id: String, _ text: String, command: String?, references: [MessageReference], steer: Bool) async throws
    /// `send` with the sentence of a voice call the person talked over, which the host tells its agent apart from their words.
    func send(_ id: String, _ text: String, command: String?, references: [MessageReference], steer: Bool, unheard: String?) async throws
    /// Ends the turn that is in progress; with none running, it stops what the agent waits for in the background.
    func interrupt(_ id: String) async throws
    func interruptTurn(_ id: String) async throws
    /// Stops one running subagent, by the `taskId` of its `task` events, or one of the tasks the agent waits for in the background (`BackgroundTask.id`), and not the turn;
    /// the subagent ends when its `stopped` event arrives, not when this returns. The host refuses a task that is not running in that session.
    func stopTask(_ id: String, task: String) async throws
    /// The processes and subagents that ended in the whole session, and what Clear hid of them.
    func endedWork(_ id: String) async throws -> EndedWork
    /// Hides finished subagents (by their call) and ended processes (by their task) from the lists of the session, on every device.
    func clearWork(_ id: String, ids: [String]) async throws
    /// Passes the person's choice for a pending approval to the agent; the host refuses one that is not pending and a choice the provider did not list.
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws

    /// Changes one of the session's options; the host refuses a value the provider does not list and an option that can only change between turns.
    func setOption(_ id: String, option: String, value: String) async throws
    /// Closes the session's agent and leaves the session listed as asleep, freeing its memory; a message wakes it where it left off. Nothing to do for a session that is not live.
    /// The caller does not ask for a session that works or waits, since closing it ends the turn.
    func close(_ id: String) async throws
    /// Sets or clears the archived mark; the host refuses a session that is working or waiting for an approval.
    func archive(_ id: String, _ archived: Bool) async throws
    /// The person's marks on a session, kept by the host (ADR 0103): pinned or not, snoozed until a time (nil brings it back), and when it was last seen. Each is the last write; the host refuses a session it does not have, and a host older than the app refuses the request itself.
    func pin(_ id: String, _ pinned: Bool) async throws
    func snooze(_ id: String, until: Date?) async throws
    func seen(_ id: String, at: Date) async throws
    /// Sets or clears the unsent composer draft on an existing session (ADR 0110).
    func setDraft(_ id: String, draft: SessionDraftRecord?) async throws
    /// Creates or updates a New session draft on this host (ADR 0110).
    func saveNewDraft(id: String?, text: String, files: [DraftAttachmentRecord], references: [DraftReferenceRecord], plan: NewSessionDraftPlanRecord, updatedAt: Int?) async throws -> NewSessionDraftRecord?
    /// Deletes a New session draft on this host (ADR 0110).
    func deleteNewDraft(_ id: String) async throws
    /// Removes the session and its transcript, and the worktree and branch of one in a worktree; refused like `archive` for a working or waiting
    /// one, and for a worktree that cannot be removed (the session stays).
    func delete(_ id: String) async throws
    /// Gives the session a title of the person's own; the host refuses an empty one and keeps it from then on.
    func rename(_ id: String, _ title: String) async throws
    /// Asks the host to write the session's title again from what was said in it and answers the new one.
    func regenerateTitle(_ id: String) async throws -> String
    /// Starts writing titles in the background for earlier sessions whose title is still their first line and answers how many it started.
    func regenerateTitles() async throws -> Int
    /// What deleting these sessions would discard, one entry per id in the order asked; the host refuses the whole request when an id is unknown.
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview]
    /// The settings of the host's `sessions.json` as the host reads them, defaults in (ADR 0080, step 4): the ages, where a worktree is cut, when an idle session sleeps and what a new session opens with. Refused with `config.problem` for a file that does not match its schema.
    func sessionsSettings() async throws -> SessionsSettingsRead
    /// `engine.json` as the host's engine loads it, the defaults in, and whether the file is there (ADR 0080, step 4); refused with `config.problem` for a file the engine would not load.
    func engineConfig() async throws -> EngineConfigRead
    /// The bots of the host's Agent Forge registry, by name, never a key.
    func forgeAgents() async throws -> ForgeAgentsRead
    /// What Fleet's setup needs of the host besides its accounts, projects and config: its `gh` login and what it found of Agent Forge (docs/adr/0088). The login takes `gh`'s own seconds.
    func engineSetup() async throws -> EngineSetupRead
    /// Makes `engine.json` from the setup's choices and answers what the engine did with it (`notRunning` for a file that is new). Refused with `config.problem` (the key path and kind: `(file)` and `alreadySetUp` when the file is there, `repos[0]` and `notAProject`, `agents.author.provider` and `invalid`),
    /// nothing written then. A host older than the app answers `request.invalid`. Over the socket, through `carrier config` when This Mac's host does not answer.
    func createEngineConfig(_ request: CreateEngineConfig) async throws -> EngineConfigReply
    /// Changes keys of `sessions.json` and answers the keys as the file now has them; refused with a code and the key path and kind for a value the file's schema
    /// refuses, the file left as it was. Over the socket, through `carrier config` when This Mac's host does not answer.
    func editSessionsSettings(_ changes: SessionsSettingChanges) async throws -> SessionsSettingsSaved
    /// Changes `providers.json` and answers what the running engine did with the file; refused with a code for a value the file's schema refuses, the file left as it was.
    /// Over the socket, through `carrier config` when This Mac's host does not answer.
    func changeProviders(_ request: ProvidersRequest) async throws -> ProvidersSaved
    /// Changes `projects.json` or `projectsFolder` of `sessions.json` (ProjectsRequests.swift); refused with a code, the file left as it was. Over the socket, through `carrier config` when This Mac's host does not answer.
    func changeProjects(_ change: ProjectsChange) async throws -> ProjectsChanged
    /// Where the host is: its home (what `~` means there), the projects folder, the Carrier folder and its name.
    func hostInfo() async throws -> HostInfo
    /// Every entry of the host's `projects.json` with what the host reads from each folder (there or not, a git repository or not, its GitHub `owner/name`); refused with
    /// `config.problem` when the file does not match its schema.
    func listProjects() async throws -> [HostProject]
    /// `listProjects` with the revision the host gave the list ; what a model that follows the host's notices holds, so a notice for the revision it holds is nothing to read.
    func readProjects() async throws -> ProjectsRead
    /// One element (the revision the host's projects now have) each time the host says its projects changed, and when the connection is subscribed to them, for as long as the stream is iterated; the caller reads
    /// `listProjects` when it is not the revision it holds. nil for a host that cannot be asked now: the caller asks again later. The stream ends when the host stops pushing.
    func projectNotices() async -> AsyncStream<String>?
    /// One element (the revision the host's `engine.json` now has) each time the host says it changed, and when the connection is subscribed to it, for as long as the stream is iterated; the caller reads `getEngineConfig` when it is
    /// not the revision it holds. nil for a host that cannot be asked now: the caller asks again later. The stream ends when the host stops pushing.
    func engineConfigNotices() async -> AsyncStream<String>?
    /// The folders inside `path` on the host (absolute or `~`), sorted, with the folder as the host resolved it and its parent; refused in words for a path that is relative,
    /// missing, not a folder or unreadable.
    func listDirectory(_ path: String) async throws -> DirectoryListing
    /// One element each time the host says something under the session's folder changed (or its turn ended), for as long as the stream is iterated; the caller reads again what it shows. The host is told on the kept
    /// connection and no session is kept awake for it. nil for a host that cannot be asked now or does not push: the caller then reads only when the person acts.
    func fileNotices(_ id: String) async -> AsyncStream<Void>?
    /// The folder a session works in, for the file explorer: live or closed, without waking its agent. Refused in words for a folder that is gone.
    func sessionRoot(_ id: String) async throws -> SessionRoot
    /// The entries of a folder of the session, `path` relative to its folder ('' is the folder); `generated` brings the generated folders too. Refused in words for a path that leaves it.
    func sessionFolder(_ id: String, path: String, generated: Bool) async throws -> SessionFolder
    /// What differs from the folder before the session's first message; refused in words when that is not tracked.
    func sessionChanges(_ id: String) async throws -> SessionChanges
    /// A file of the session's folder, or why it is not drawn; `secret` says the person asked for a probable secret, which sends no content otherwise.
    func sessionFile(_ id: String, path: String, secret: Bool) async throws -> SessionFile
    /// The HTML of a page the agent showed, by the id of its `page` event; refused in words when the host no longer has it.
    func sessionPage(_ id: String, page: String) async throws -> String
    /// How a file differs from the folder before the session's first message; `secret` says the person asked for the diff of a probable secret, which is withheld otherwise.
    func sessionDiff(_ id: String, path: String, secret: Bool) async throws -> SessionFileDiff
    /// Which of the names a conversation holds are a file or a folder of the host (at most `SessionLink.most` at once, each as the agent wrote it); the others are left out of the answer.
    func sessionLinks(_ id: String, names: [String]) async throws -> [SessionLink]
    /// The files of the session's folder, as the tree shows it, whose name or path the words typed match: at most `SessionSearchReply.most`, best first.
    func sessionSearch(_ id: String, query: String) async throws -> SessionSearchReply
    /// Sends a file of this Mac to the host, which keeps it until the message that names it is sent, and answers its id and the path on the host to name it by; refused in words for a file the host will not keep
    /// (too big, too many at once, no room). `progress` is told the bytes the host has so far. The host drops what it has of an upload that is cancelled or whose connection goes.
    func uploadAttachment(_ file: URL, progress: @escaping @Sendable (Int64) -> Void) async throws -> HostAttachment
    /// Takes an uploaded file away from the host (the person took its chip out); a file already gone, or already sent, is no error.
    func discardAttachment(_ id: String) async throws
}

extension SessionsHost {
    public var heldOffers: HostOffers? { nil }

    public func interruptTurn(_ id: String) async throws { try await interrupt(id) }

    /// A host with no references gets the message without them.
    public func send(_ id: String, _ text: String, command: String?, references: [MessageReference]) async throws { try await send(id, text, command: command) }
    public func send(_ id: String, _ text: String, command: String?, references: [MessageReference], steer: Bool) async throws {
        try await send(id, text, command: command, references: references)
    }
    public func send(_ id: String, _ text: String, command: String?, references: [MessageReference], steer: Bool, unheard: String?) async throws {
        if steer { try await send(id, text, command: command, references: references, steer: true) } else { try await send(id, text, command: command, references: references) }
    }

    /// An answer that is only a choice, the one every approval but a question has.
    public func answer(_ id: String, approval: String, choice: String) async throws {
        try await answer(id, approval: approval, choice: choice, answers: nil)
    }

    public func setDraft(_ id: String, draft: SessionDraftRecord?) async throws {}
    public func saveNewDraft(id: String?, text: String, files: [DraftAttachmentRecord], references: [DraftReferenceRecord], plan: NewSessionDraftPlanRecord, updatedAt: Int?) async throws -> NewSessionDraftRecord? { nil }
    public func deleteNewDraft(_ id: String) async throws {}
}
