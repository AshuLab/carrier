import Foundation

// What a chat handed to another session (docs/macos/chat.md): each `session_create` and `provider_run_start` is a card that never changes, and what `provider_run_wait`, `provider_run_list`,
// `provider_run_stop` and `session_wait` answer is not a step of the agent's work: it only brings a provider run's answer to its card.

/// The tools whose answers say how the delegated agents stand.
let delegationPolls: Set<String> = ["mcp__carrier-sessions__provider_run_wait", "mcp__carrier-sessions__provider_run_list", "mcp__carrier-sessions__provider_run_stop", "mcp__carrier-sessions__session_wait"]

/// One child as a poll answered it.
struct ChildReport: Equatable {
    enum State: String { case working, needsApproval = "needs_approval", done, error, usageLimit = "usage_limit", interrupted }

    let childId: String
    let state: State
    /// The last thing it said, once it is done.
    let message: String?
    /// The commands or questions it waits for the person to approve.
    let asks: [String]

    /// Each child is read by itself: the host cuts a long output in its middle, so the whole may not be JSON.
    static func all(in output: [String]) -> [ChildReport] {
        output.joined(separator: "\n").replacingOccurrences(of: "\n…\n", with: "…").components(separatedBy: #"{"runId""#).dropFirst().compactMap { rest in
            let child = #"{"runId""# + rest
            guard let childId = jsonField("runId", in: child), let state = jsonField("state", in: child).flatMap(State.init) else { return nil }
            let asks = child.components(separatedBy: #"{"tool""#).dropFirst().compactMap { ask in jsonField("arg", in: ask) ?? jsonField("question", in: ask) }
            return ChildReport(childId: childId, state: state, message: jsonField("message", in: child), asks: asks)
        }
    }
}

/// Where a handed-over agent stands, as the header lists it.
public enum DelegationState: Equatable {
    case working, needsYou, done, failed, usageLimit, interrupted

    public var running: Bool { self == .working || self == .needsYou }

    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .working: Copy.chatReachWorking(bundle: bundle, locale: locale)
        case .needsYou: Copy.chatDelegationNeedsYou(bundle: bundle, locale: locale)
        case .done: Copy.chatDelegationDone(bundle: bundle, locale: locale)
        case .failed: Copy.chatFailed(bundle: bundle, locale: locale)
        case .usageLimit: Copy.chatDelegationUsageLimit(bundle: bundle, locale: locale)
        case .interrupted: Copy.chatDelegationInterrupted(bundle: bundle, locale: locale)
        }
    }
}

/// The card of a hand-over: the words of its line and of what it shows opened (`DelegationCard`).
extension SessionReach {
    /// A `session_create` or a `provider_run_start`: each is one card of its own.
    public var isHandOver: Bool { action == .created || action == .delegated }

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

    /// Where it works: a created session in a worktree of its own, a provider run in the folder of the chat that started it.
    public func whereWords(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        action == .created ? Copy.chatHandOverWhereSession(bundle: bundle, locale: locale) : Copy.chatHandOverWhereRun(bundle: bundle, locale: locale)
    }

    /// The permissions it starts with.
    public func permissionWords(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        action == .created ? Copy.chatHandOverPermissionsSession(bundle: bundle, locale: locale) : Copy.chatHandOverPermissionsRun(bundle: bundle, locale: locale)
    }
}
