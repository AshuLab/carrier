import Foundation

// What the two chips of the phone's message box say (docs/research/ios-app-design, "3. New session"): where the session works and what runs it, as short as the box has room for. The rules are the draft's own
// (`worktree`, `startPoint`, `picked`, `shownOptions`); this only words them.

/// The branch chip: "Worktree · main" when the session gets a worktree cut from `main`, else the branch the folder is on (or will be switched to).
public struct BranchChip: Equatable, Sendable {
    public let title: String
    public let worktree: Bool
}

extension NewSessionModel {
    /// The branch chip; nil while the host has not said what the folder is, and for a folder that offers no branch to choose (not a git repository, a bare one, a new project): the sentence says that in words.
    public var branchChip: BranchChip? {
        guard let workspace, workspace.offersWorktree else { return nil }
        if worktree { return BranchChip(title: Copy.phoneNewSessionChipWorktree(branch: startPoint?.ref ?? "…", bundle: bundle, locale: locale), worktree: true) }
        return BranchChip(title: picked ?? workspace.branch ?? Copy.newSessionDetachedHead(bundle: bundle, locale: locale), worktree: false)
    }

    /// The agent chip's words, the Mac's pill: the model (the agent's own name until it lists one), then the reasoning, then the access when it is freer than the careful value.
    public var agentChip: [String] {
        let menu = composerMenu(shownOptions, bundle: bundle, locale: locale)
        return [menu.pillModel ?? agent, menu.pillReasoning, menu.accessFlag].compactMap { $0 }
    }
}

extension OptionRow.Choice {
    /// What a model's row says of it: the provider's description, else its exact name when that is not the label said again ("GPT-6-Luna" and "gpt-6-luna" are one thing).
    public var line: String? {
        if let detail { return detail }
        guard let version, version.lowercased() != label.lowercased() else { return nil }
        return version
    }
}

/// An agent as a tab of the agent sheet: the name the host's account gives it where there is little room, the tool whose mark it wears, and, for one the host did not find, why it cannot be chosen.
public struct AgentTab: Equatable, Identifiable, Sendable {
    public let name: String
    public let title: String
    /// What the mark is looked up by (`ProviderMark`).
    public let icon: String
    public let available: Bool
    public let note: String?
    public var id: String { name }
}

/// The tabs of `agents`, each named as `offers` (the host's accounts) names it, the agent's own name when the host has not said.
public func agentTabs(_ agents: [AgentChoice], offers: HostOffers? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> [AgentTab] {
    agents.map { agent in
        AgentTab(
            name: agent.name, title: offers?.shortName(of: agent.name) ?? agent.name, icon: providerIconName(harness: agent.harness), available: agent.available,
            note: agent.note(bundle: bundle, locale: locale))
    }
}

extension ConversationModel {
    /// The agent chip of an open session, worded as the new session's: the model (the agent's own name until it lists one), the reasoning and the access when it is freer than the careful value.
    /// An agent only picked, which the next message switches to, is the one it names.
    public func agentChip(bundle: Bundle? = nil, locale: Locale = .current) -> [String] {
        let menu = composerMenu(shownOptions, bundle: bundle, locale: locale)
        return [menu.pillModel ?? pendingAgent ?? agent, menu.pillReasoning, menu.accessFlag].compactMap { $0 }.filter { $0.isEmpty == false }
    }

    /// The tabs of the agent sheet: the agents the session could switch to, else its own alone (a host that lists none, or the first answer not yet read).
    public func agentTabs(offers: HostOffers? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> [AgentTab] {
        let choices = switchTargets.isEmpty ? (agent.isEmpty ? [] : [AgentChoice(name: agent, harness: offers?.harness(of: agent) ?? agent, available: true)]) : switchTargets
        return CarrierCore.agentTabs(choices, offers: offers, bundle: bundle, locale: locale)
    }
}
