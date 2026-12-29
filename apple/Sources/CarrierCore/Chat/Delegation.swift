import Foundation

// What a chat handed to another session (docs/macos/chat.md): each `session_create` and `provider_run_start` is a card that never changes, and what `provider_run_wait`, `provider_run_list`,
// `provider_run_stop` and `session_wait` answer is not a step of the agent's work and is not drawn: what came back is the answer row (`HandBack`).

/// The tools that hold the agent until a session or run ends and give it the answer.
let delegationWaits: Set<String> = ["mcp__carrier-sessions__provider_run_wait", "mcp__carrier-sessions__session_wait"]

/// The tools whose answers say how the delegated agents stand, and the one whose page is a row of its own: a call that went well is not a step of the feed.
let delegationPolls: Set<String> = delegationWaits.union(["mcp__carrier-sessions__provider_run_list", "mcp__carrier-sessions__provider_run_stop", "mcp__carrier-sessions__html_show"])

/// Where a handed-over agent stands, as the header lists it.
public enum DelegationState: Equatable {
    case working, needsYou, done, failed, interrupted

    public var running: Bool { self == .working || self == .needsYou }

    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .working: Copy.chatReachWorking(bundle: bundle, locale: locale)
        case .needsYou: Copy.chatDelegationNeedsYou(bundle: bundle, locale: locale)
        case .done: Copy.chatDelegationDone(bundle: bundle, locale: locale)
        case .failed: Copy.chatFailed(bundle: bundle, locale: locale)
        case .interrupted: Copy.chatDelegationInterrupted(bundle: bundle, locale: locale)
        }
    }
}

/// The card of a hand-over: the words of its line and of what it shows opened (`DelegationCard`).
extension SessionReach {
    /// "New session" or "Run on".
    public func kindWords(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        action == .created ? Copy.chatHandOverSession(bundle: bundle, locale: locale) : Copy.chatHandOverRun(bundle: bundle, locale: locale)
    }

    /// The first line of the task.
    public var firstLine: String { detail?.split(separator: "\n").first.map(String.init) ?? "" }

    /// The agent the card badges: nil when the call chose none, or the chat's own account with nothing else, so the chat's own agent shows no badge. `words` are the provider with the model and the effort the call chose
    /// ("Claude Code · Opus · high"), never the account's name, which reads as a person; `account` draws the mark. `harness` says which provider an account runs on.
    public func badge(own: String?, harness: (String) -> String) -> (account: String, words: String)? {
        guard let account = agent ?? own, (agent != nil && agent != own) || model != nil || effort != nil else { return nil }
        // an account whose harness the host did not say is not a provider: the lookup falls back to its name, which reads as a person
        let provider = harnesses.first { $0.id == harness(account) }?.title
        return (account, ([provider, model, effort].compactMap { $0 }).joined(separator: " \u{00B7} "))
    }

    /// What the opened card says the task runs on: the account, with the model and the effort the call chose.
    public func runsOn(own: String?) -> String {
        ([agent ?? own] + [model, effort]).compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    /// Where it works: a created session in the project its call named, or in a worktree of its own, a provider run in the folder of the chat that started it.
    public func whereWords(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if action == .created, let project { return Copy.chatHandOverWhereProject(name: project, bundle: bundle, locale: locale) }
        return action == .created ? Copy.chatHandOverWhereSession(bundle: bundle, locale: locale) : Copy.chatHandOverWhereRun(bundle: bundle, locale: locale)
    }

    /// The permissions it starts with.
    public func permissionWords(on place: HostPlace? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if place != nil { return Copy.chatHandOverPermissionsHost(bundle: bundle, locale: locale) }
        return action == .created ? Copy.chatHandOverPermissionsSession(bundle: bundle, locale: locale) : Copy.chatHandOverPermissionsRun(bundle: bundle, locale: locale)
    }
}
