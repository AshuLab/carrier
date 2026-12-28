import Foundation
import Observation

/// What the person chooses in the first-run flow for new sessions: the agent and how much it can do. They live in the host's `sessions.json`, as Settings > Sessions writes them.
@MainActor @Observable public final class OnboardingChoices {
    /// The harness chosen; nil until the person or the host's settings say one.
    public var agent: String?
    /// The access chosen (`permissionMode`); nil until the person or the host's settings say one.
    public var access: String?
    public private(set) var isSaving = false
    public private(set) var problem: String?

    @ObservationIgnored private let host: SessionsHost
    @ObservationIgnored private let hostID: String
    @ObservationIgnored private let store: SessionsDefaultsStore
    @ObservationIgnored private let log: (String) -> Void
    @ObservationIgnored private var saved: NewSessionStart?

    public init(
        host: SessionsHost, hostID: String = ServerChoice.thisMacID, store: SessionsDefaultsStore = .shared,
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }
    ) {
        (self.host, self.hostID, self.store, self.log) = (host, hostID, store, log)
    }

    /// From the least asked to the one that changes nothing; `auto` is only for a host that already has it.
    public var accesses: [String] { ["free", "acceptEdits", "default", "plan"] + (saved?.access["permissionMode"] == "auto" ? ["auto"] : []) }

    /// What the host already has shows as chosen; it never moves a choice the person made.
    public func load() async {
        guard let start = await store.refresh(host: hostID, client: host)?.defaults.start else { return }
        saved = start
        access = access ?? start.access["permissionMode"]
    }

    /// The agent that shows as chosen: the person's, else the one the host has, else the first that is ready.
    public func shown(in agents: OnboardingAgents) -> String? {
        let ready = agents.ready
        if let agent, ready.contains(where: { $0.id == agent }) { return agent }
        return (ready.first { tool in tool.accounts.contains { $0.name == saved?.agent } } ?? ready.first)?.id
    }

    /// Adds the agents that no account has yet, so all of them can be picked in a session, and makes the chosen one the agent of new sessions. Whether the flow can go on.
    public func saveAgent(from agents: OnboardingAgents) async -> Bool {
        guard let id = shown(in: agents), let tool = agents.ready.first(where: { $0.id == id }) else { return true }
        return await save {
            let unadded = agents.ready.filter { $0.status == .foundNotAdded }
            if unadded.isEmpty == false { _ = try await self.host.changeProviders(.setAccounts(unadded.map { DetectedAccount(name: $0.id, harness: $0.id) })) }
            let chat = (try? await self.host.offers())?.agents ?? []
            let accountOf = { (name: String) in chat.first { $0.name == name }?.account ?? name }
            try await self.change { start in
                // another account of the same agent is a choice made in Settings, and stays
                guard tool.accounts.contains(where: { $0.name == accountOf(start.agent) }) == false else { return }
                start.agent = chat.first { ($0.account ?? $0.name) == tool.startAccount }?.name ?? tool.startAccount
                // they were the other agent's
                (start.model, start.effort) = ("", "")
            }
        }
    }

    public func saveAccess() async -> Bool {
        guard let access else { return false }
        return await save { try await self.change { $0.access["permissionMode"] = access } }
    }

    /// Writes over what the host has now, since the whole `newSession` is replaced.
    private func change(_ edit: (inout NewSessionStart) -> Void) async throws {
        var defaults = try await host.sessionsSettings().defaults
        let before = defaults.start
        edit(&defaults.start)
        if defaults.start != before { _ = try await host.editSessionsSettings(.newSession(defaults.start, workIn: defaults.workIn)) }
        saved = defaults.start
        store.set(defaults, host: hostID)
    }

    /// A save that fails says why and stays on the step; pressing again tries again and goes on whatever happens, since Settings has the same choice.
    private func save(_ work: () async throws -> Void) async -> Bool {
        guard isSaving == false else { return false }
        isSaving = true
        defer { isSaving = false }
        let again = problem != nil
        problem = nil
        do {
            try await work()
            return true
        } catch {
            log("onboarding: saving the choice for new sessions failed: \(error)")
            if again == false { problem = Copy.onboardingNotSaved(reason: sessionsSaveProblem(error)) }
            return again
        }
    }
}

/// Why `sessions.json` was not saved: the host's own words, or what kept them from arriving.
public func sessionsSaveProblem(_ error: Error) -> String {
    if case ControlError.remote(let refusal) = error { return refusal.shown() }
    return Copy.sessionsSettingsSaveFailed(error: error.localizedDescription)
}
