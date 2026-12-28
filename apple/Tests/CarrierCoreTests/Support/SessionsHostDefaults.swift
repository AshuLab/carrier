import Foundation

@testable import CarrierCore

/// What a fake host that speaks for only the requests a test makes answers to the rest: it refuses them in words, and does not push. `SessionsClient` is the one real host and answers all of them.
struct NotFaked: Error, Equatable { let request: String }

extension SessionsHost {
    func pin(_ id: String, _ pinned: Bool) async throws { throw NotFaked(request: "pin") }
    func snooze(_ id: String, until: Date?) async throws { throw NotFaked(request: "snooze") }
    func seen(_ id: String, at: Date) async throws { throw NotFaked(request: "seen") }

    /// A fake that is not the socket's reads `list` by itself, at the pace of `PollPace`, by the same rules as the link's.
    func sessionUpdates() async -> AsyncStream<SessionsUpdate> {
        let reader = SessionsReader()
        let (stream, continuation) = AsyncStream.makeStream(of: SessionsUpdate.self, bufferingPolicy: .bufferingNewest(1))
        let task = Task {
            var failures = 0
            while Task.isCancelled == false {
                let (update, _) = await reader.read { try await self.list(archived: $0) }
                continuation.yield(update)
                failures = update.stale ? failures + 1 : 0
                try? await Task.sleep(for: .seconds(sessionsPollWait(pace: PollPace.shared.seconds, failures: failures, looking: PollPace.shared.looking)))
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// A fake that holds events and answers `events` by cursor gives its tail the way the service does: all of them read forward, then cut. Its metadata is the last page's.
    func eventsBefore(_ id: String, before: Int?, limit: Int) async throws -> ChatEvents {
        var all: [ChatEvent] = []
        var page = try await events(id, after: 0, limit: 200)
        while page.events.isEmpty == false {
            all += page.events
            guard page.events.count >= 200 else { break }
            page = try await events(id, after: all.last?.id ?? 0, limit: 200)
        }
        let older = all.filter { $0.id < (before ?? .max) }
        let held = Array(older.suffix(limit))
        return ChatEvents(
            events: held, cursor: held.last?.id ?? 0, streaming: page.streaming, state: page.state, turn: page.turn, pending: page.pending, options: page.options, commands: page.commands,
            preparation: page.preparation, facts: page.facts, progress: page.progress, more: older.count > held.count
        )
    }

    func liveEvents(of id: String) async -> AsyncStream<Int>? { nil }
    func offerNotices() async -> AsyncStream<String>? { nil }
    func projectNotices() async -> AsyncStream<String>? { nil }
    func engineConfigNotices() async -> AsyncStream<String>? { nil }
    func fileNotices(_ id: String) async -> AsyncStream<Void>? { nil }
    func readProjects() async throws -> ProjectsRead { ProjectsRead(projects: try await listProjects(), rev: "") }
    func offers() async throws -> HostOffers { HostOffers(rev: "", agents: try await agents()) }
    func harnessModels(_ harness: String) async throws -> [ModelOption] { throw NotFaked(request: "harnessModels") }
    func stopTask(_ id: String, task: String) async throws { throw NotFaked(request: "stopTask") }
    func deleteProjectFolder(path: String) async throws -> [ProjectDeleteBlocker] { throw NotFaked(request: "deleteProjectFolder") }
    func endedWork(_ id: String) async throws -> EndedWork { throw NotFaked(request: "endedWork") }
    func clearWork(_ id: String, ids: [String]) async throws { throw NotFaked(request: "clearWork") }
    func close(_ id: String) async throws { throw NotFaked(request: "close") }
    func retryPreparation(_ id: String) async throws { throw NotFaked(request: "retryPreparation") }
    func cancelPreparation(_ id: String) async throws -> SessionPlan? { throw NotFaked(request: "cancelPreparation") }
    func agentOptions(_ agent: String) async throws -> AgentOffer { AgentOffer() }
    func repoBranches(_ repo: String) async throws -> RepoBranches { throw NotFaked(request: "repoBranches") }
    func cloneProject(_ repo: String, into parent: String?) async throws -> ProjectClone { throw NotFaked(request: "cloneProject") }
    func listProjectClones() async throws -> [ProjectClone] { throw NotFaked(request: "listProjectClones") }
    func listProjectWorktrees(_ folders: [String]) async throws -> [ProjectWorktreesOf] { throw NotFaked(request: "listProjectWorktrees") }
    func listProjectDisk(_ folders: [String], refresh: ProjectDiskRefresh) async throws -> ProjectDiskReply { throw NotFaked(request: "listProjectDisk") }
    func listProjectRefs(_ folder: String, scope: RefCategory?, query: String, limit: Int) async throws -> ProjectRefsReply { throw NotFaked(request: "listProjectRefs") }
    func checkProjectRefs(_ folder: String, ids: [String], refetch: Bool) async throws -> [ProjectRef] { throw NotFaked(request: "checkProjectRefs") }
    func findFinishedRefs(_ folder: String, scope: RefCategory?) async throws -> [ProjectRef] { throw NotFaked(request: "findFinishedRefs") }
    func removeProjectRefs(_ folder: String, items: [RefRemoval]) async throws -> [RefRemoved] { throw NotFaked(request: "removeProjectRefs") }
    func setProjectIconImage(path: String, image: ProjectIconImage) async throws { throw NotFaked(request: "setProjectIconImage") }
    func getProjectIconImage(path: String) async throws -> ProjectIconImage? { throw NotFaked(request: "getProjectIconImage") }
    func listWatchedRepos() async throws -> WatchedRepos { throw NotFaked(request: "listWatchedRepos") }
    func watchProject(_ repo: String) async throws -> WatchedReposSaved { throw NotFaked(request: "watchProject") }
    func unwatchProject(_ repo: String) async throws -> WatchedReposSaved { throw NotFaked(request: "unwatchProject") }
    func dismissClone(_ repo: String) async throws -> [ProjectClone] { throw NotFaked(request: "dismissClone") }
    func newProject(_ name: String, into parent: String?) async throws -> String { throw NotFaked(request: "newProject") }
    func hostInfo() async throws -> HostInfo { throw NotFaked(request: "hostInfo") }
    func allowedHosts() async throws -> [AllowedHost]? { throw NotFaked(request: "allowedHosts") }
    func allowHost(name: String, address: String, serverId: String, token: String?) async throws -> [AllowedHost]? { throw NotFaked(request: "allowHost") }
    func removeAllowedHost(_ serverId: String) async throws -> [AllowedHost]? { throw NotFaked(request: "removeAllowedHost") }
    func listProjects() async throws -> [HostProject] { throw NotFaked(request: "listProjects") }
    func listDirectory(_ path: String) async throws -> DirectoryListing { throw NotFaked(request: "listDirectory") }
    func uploadAttachment(_ file: URL, progress: @escaping @Sendable (Int64) -> Void) async throws -> HostAttachment { throw NotFaked(request: "beginAttachment") }
    func discardAttachment(_ id: String) async throws { throw NotFaked(request: "discardAttachment") }
    func sessionsSettings() async throws -> SessionsSettingsRead { throw NotFaked(request: "getSessionsSettings") }
    func engineConfig() async throws -> EngineConfigRead { throw NotFaked(request: "getEngineConfig") }
    func forgeAgents() async throws -> ForgeAgentsRead { throw NotFaked(request: "listForgeAgents") }
    func engineSetup() async throws -> EngineSetupRead { throw NotFaked(request: "getEngineSetup") }
    func createEngineConfig(_ request: CreateEngineConfig) async throws -> EngineConfigReply { throw NotFaked(request: "createEngineConfig") }
    func editSessionsSettings(_ changes: SessionsSettingChanges) async throws -> SessionsSettingsSaved { throw NotFaked(request: "editSessionsSettings") }
    func changeProjects(_ change: ProjectsChange) async throws -> ProjectsChanged { throw NotFaked(request: "changeProjects") }
    func changeProviders(_ request: ProvidersRequest) async throws -> ProvidersSaved { throw NotFaked(request: "changeProviders") }
    func providers() async throws -> HostProviders { throw NotFaked(request: "providers") }
    func usage(_ query: UsageQuery) async throws -> UsageSnapshot { throw NotFaked(request: "usage") }
    func usageOverride(_ override: UsageOverride) async throws { throw NotFaked(request: "usageOverride") }
    func switchAgent(_ id: String, to agent: String) async throws -> AgentSwitch { throw NotFaked(request: "switchAgent") }
    func fork(_ id: String, at eventId: Int) async throws -> String { throw NotFaked(request: "fork") }
    func rename(_ id: String, _ title: String) async throws { throw NotFaked(request: "rename") }
    func regenerateTitle(_ id: String) async throws -> String { throw NotFaked(request: "regenerateTitle") }
    func regenerateTitles() async throws -> Int { throw NotFaked(request: "regenerateTitles") }
    func send(_ id: String, _ text: String, command: String?) async throws { try await send(id, text) }
}
