import Foundation

// A task handed to another agent (docs/macos/chat.md): the conversation draws it as a card, and what `provider_run_wait`, `provider_run_list`, `provider_run_stop` and `session_wait` answer is not a step of the
// agent's work, it says how the card's agents stand.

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

/// Where a delegated agent stands.
public enum DelegationState: Equatable {
    case working, needsYou, done, failed, usageLimit, interrupted
    /// It ended, and the parent never asked how.
    case ended

    public var running: Bool { self == .working || self == .needsYou }

    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .working: Copy.chatReachWorking(bundle: bundle, locale: locale)
        case .needsYou: Copy.chatDelegationNeedsYou(bundle: bundle, locale: locale)
        case .done: Copy.chatDelegationDone(bundle: bundle, locale: locale)
        case .failed: Copy.chatFailed(bundle: bundle, locale: locale)
        case .usageLimit: Copy.chatDelegationUsageLimit(bundle: bundle, locale: locale)
        case .interrupted: Copy.chatDelegationInterrupted(bundle: bundle, locale: locale)
        case .ended: Copy.chatSubagentFinished(bundle: bundle, locale: locale)
        }
    }
}

extension SessionReach {
    /// What the host says of the child now wins over what the parent was last told. `child` is nil when the parent's summary does not list it, and `parentListed` says there is a summary:
    /// a child just started may not be in it yet, and one of a session the app does not list is not running.
    public func delegationState(child: SessionRecord.Child?, parentListed: Bool) -> DelegationState {
        if status == .failed { return .failed }
        if status == .stopped { return .interrupted }
        if child?.needsPerson == true { return .needsYou }
        if let child, child.state != .idle { return .working }
        return switch report {
        case .done: .done
        case .error: .failed
        case .usageLimit: .usageLimit
        case .interrupted: .interrupted
        case .working, .needsApproval, nil: child == nil && parentListed ? .working : .ended
        }
    }
}

/// The card's one line for several agents: how many, and what of them asks to be looked at.
public func delegationSummary(_ states: [DelegationState], bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let needs = states.count { $0 == .needsYou }
    let failed = states.count { $0 == .failed }
    return [
        Copy.chatDelegationAgents(count: states.count, bundle: bundle, locale: locale),
        needs > 0 ? Copy.chatDelegationNeedCount(count: needs, bundle: bundle, locale: locale) : nil,
        failed > 0 ? Copy.chatToolFailedCount(count: failed, bundle: bundle, locale: locale) : nil,
    ].compactMap { $0 }.joined(separator: " \u{00B7} ")
}
