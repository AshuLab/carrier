import Foundation
import Observation

/// A row of the feed.
public enum FeedRow: Equatable, Identifiable {
    /// What the person wrote: a bubble on the right.
    case user(id: String, text: String)
    /// A session it created or a task it handed to another account: one card for each call.
    case handedOver(id: String, SessionReach)
    /// What came back from one of them, in the order it happened: its answer, its failure or an approval it waits for.
    case handedBack(id: String, HandBack)
    /// An HTML page the agent shows.
    case page(id: String, ChatPage)
    /// What the agent wrote, as markdown; `inProgress` is the message still being written, which is not stored yet: its row holds no text, the text is `ConversationModel.streamed`.
    case agent(id: String, text: String, inProgress: Bool)
    /// The line that closes a turn: the model, how long it took and the usage the provider reported.
    case turnEnd(id: String, TurnSummary)
    /// A run of the agent's work, its reasoning and its calls: one row that opens to its steps.
    case tools(id: String, ToolGroup)
    /// An approval waiting for the person: a card with the provider's choices.
    case approval(id: String, ApprovalCard)
    /// An approval that was answered: one line, green when the choice allowed and red when it did not.
    case decided(id: String, text: String, allow: Bool)
    /// An approval that is not waiting any more and was not answered (its turn ended), or what the host said with no code the app knows: one plain line.
    case line(id: String, text: String)
    /// Where a fork was cut from: a cut that names the source and its turn, and says so when the files were not rewound.
    case forked(id: String, from: String, turn: Int, filesRewound: Bool)
    /// Something the host says about the session: a lost conversation is a cut, the rest are cards with the whole text.
    case notice(id: String, SessionNotice, text: String)
    /// The point where the session changed agent: who it was and who it is, drawn as a divider with both agents and a line of what carried over.
    case switched(id: String, ChatEvent.Switched)
    /// The same divider while the host is still changing the agent (`ConversationModel.outgoing`): a spinner stands where the arrow will be.
    case switching(id: String, ChatEvent.Switched)
    /// An error event: the provider's text, in the banner of a failed turn.
    case error(id: String, text: String)
    /// A turn the person stopped: the mark with Continue.
    case stopped(id: String)
    /// A `/clear` that went through: the agent starts again from an empty context. `freed` is the context the turn before it ended with, nil when
    /// no turn said it. It stands where the empty turn's line would be.
    case cleared(id: String, freed: Double?)
    /// The provider summarized the conversation to free context, on the person's `/compact` or by itself: a cut like the clear's, where the agent goes on from the summary.
    case compacted(id: String, Compaction)

    public var id: String {
        switch self {
        case .user(let id, _), .agent(let id, _, _), .turnEnd(let id, _), .tools(let id, _), .approval(let id, _), .decided(let id, _, _),
            .line(let id, _), .forked(let id, _, _, _), .notice(let id, _, _), .switched(let id, _), .switching(let id, _), .error(let id, _), .stopped(let id), .cleared(let id, _), .compacted(let id, _), .handedOver(let id, _), .handedBack(let id, _), .page(let id, _): id
        }
    }
}

/// The text of the message being written, in a state of its own: a streamed update changes this and not the rows, so the row that draws it is evaluated again and the conversation is not.
@MainActor @Observable public final class StreamedMessage {
    public internal(set) var text = ""

    public init() {}
}

/// What a row of the feed keeps for itself while the person looks at it. It lives in the conversation's model and not in the row's view, which the lazy stack may drop and make again.
@MainActor @Observable public final class FeedRowState {
    public var hovering = false
    public var copied = false
    public var overCopy = false
    public var overFork = false
    public var overReply = false
    /// A quote to light up in this row, for a moment: the person clicked a reply that quotes it.
    public var flash: QuoteFlash?
    /// Whether the row's own fold is open: the error of a cut, the detail of a reach.
    public var opened = false
    /// What the person chose for a fold that opens and closes by itself (a delegation card): nil while they have not.
    public var choice: Bool?
    /// How tall the page of the row is, once it said it.
    public var pageHeight: CGFloat?

    public init() {}
}

/// The notices of the host about one session that the app knows by their code; any other, and one stored before the codes, stays a plain line.
public enum SessionNotice: Equatable {
    case conversationLost, toolsUnavailable, olderStart, projectNotAdded, actionsNotRun, actionWentOn, forkByHandoff, forkLeftOut, forkWillLack

    public init?(code: String?) {
        switch code {
        case "session.notice.conversationLost": self = .conversationLost
        case "session.notice.mcpNotStarted", "session.notice.mcpNotUsed": self = .toolsUnavailable
        case "session.notice.startedFromFetched", "session.notice.startedFromLocal": self = .olderStart
        case "session.notice.projectNotAdded": self = .projectNotAdded
        case "session.notice.actionsNotRun": self = .actionsNotRun
        case "session.notice.actionWentOn": self = .actionWentOn
        case "session.notice.forkedByHandoff": self = .forkByHandoff
        case "session.notice.forkLeftOut": self = .forkLeftOut
        case "session.notice.leftOutOfSnapshot": self = .forkWillLack
        default: return nil
        }
    }

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .conversationLost: Copy.chatNoticeConversationLost(bundle: bundle, locale: locale)
        case .toolsUnavailable: Copy.chatNoticeToolsUnavailable(bundle: bundle, locale: locale)
        case .olderStart: Copy.chatNoticeOlderStart(bundle: bundle, locale: locale)
        case .projectNotAdded: Copy.chatNoticeProjectNotAdded(bundle: bundle, locale: locale)
        case .actionsNotRun: Copy.chatNoticeActionsNotRun(bundle: bundle, locale: locale)
        case .actionWentOn: Copy.chatNoticeActionWentOn(bundle: bundle, locale: locale)
        case .forkByHandoff: Copy.chatNoticeForkByHandoff(bundle: bundle, locale: locale)
        case .forkLeftOut: Copy.chatNoticeForkLeftOut(bundle: bundle, locale: locale)
        case .forkWillLack: Copy.chatNoticeForkWillLack(bundle: bundle, locale: locale)
        }
    }
}

/// What the divider of a change of agent says under the two agents: what the new one has of the conversation and what it does not.
public func handoffDetail(to agent: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    Copy.chatHandoffDetail(agent: agent, bundle: bundle, locale: locale)
}

/// What the divider of a `/clear` says under the capsule: the messages stay to be read, and the agent no longer has them.
public func clearedDetail(agent: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    Copy.chatClearedDetail(agent: agent, bundle: bundle, locale: locale)
}

/// `38.8K tokens freed`: what the capsule of a `/clear` says beside its title, nil when no turn before it said the context.
public func clearedFreedText(_ freed: Double?, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    guard let freed, freed > 0 else { return nil }
    return Copy.chatClearedFreed(tokens: tokenCount(Int(freed.rounded()), bundle: bundle, locale: locale), bundle: bundle, locale: locale)
}

/// What a `compact` event says: when it ran, the context it left and what it cost; `error` is set when it failed and nothing else is.
public struct Compaction: Equatable {
    public let auto: Bool
    public let before: Double?
    public let after: Double?
    public let ms: Int?
    public let error: String?

    public init(auto: Bool = false, before: Double? = nil, after: Double? = nil, ms: Int? = nil, error: String? = nil) {
        self.auto = auto
        self.before = before
        self.after = after
        self.ms = ms
        self.error = error
    }

    init(_ event: ChatEvent) {
        self.init(auto: event.trigger == "auto", before: event.before, after: event.after, ms: event.ms, error: event.error)
    }

    /// The capsule's title.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        error == nil ? Copy.chatCompactedTitle(bundle: bundle, locale: locale) : Copy.chatCompactionFailedTitle(bundle: bundle, locale: locale)
    }

    /// `142.3K → 18.4K tokens` from the sizes the provider gave (`18.4K tokens left` when it gave only what is left), with `auto` before when the agent did it by itself (and `auto` is true); nil when there is nothing to say.
    public func sizes(auto showAuto: Bool = true, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        guard error == nil else { return nil }
        var parts: [String] = auto && showAuto ? [Copy.chatCompactionAuto(bundle: bundle, locale: locale)] : []
        if let before, let after, before > 0 {
            parts.append(Copy.chatCompactionSizes(before: tokenCount(Int(before.rounded()), bundle: bundle, locale: locale), after: tokenCount(Int(after.rounded()), bundle: bundle, locale: locale), bundle: bundle, locale: locale))
        } else if let after, after > 0 {
            parts.append(Copy.chatCompactionLeft(after: tokenCount(Int(after.rounded()), bundle: bundle, locale: locale), bundle: bundle, locale: locale))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }

    /// `−87%`: how much of the context the summary freed; nil unless both sizes are known and it did free some.
    public var saved: String? {
        guard error == nil, let before, let after, before > 0, after < before else { return nil }
        return "\u{2212}\(Int(((before - after) / before * 100).rounded()))%"
    }

    /// Under the capsule: what happened to the agent's view of the conversation. A failure says the context is as it was and why.
    public func detail(agent: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if let error { return Copy.chatCompactionUnchanged(error: error, bundle: bundle, locale: locale) }
        let kind: Copy.ChatCompactionDetail = switch (auto, ms != nil) {
        case (true, true): .autoTook
        case (true, false): .auto
        case (false, true): .manualTook
        case (false, false): .manual
        }
        return Copy.chatCompactionDetail(kind: kind, agent: agent, duration: formatDuration(ms ?? 0), bundle: bundle, locale: locale)
    }
}

/// Whether a message of the person is the `/clear` command: the whole text, with no argument.
public func isClearCommand(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespacesAndNewlines) == "/clear" }

/// The agent each row happened with, by row id: the session's agent now, and before a change of agent the one it was then. What a row says of its agent (the
/// error that stopped it, whose answer it is) stays as it was when the session changes agent.
public func rowAgents(_ rows: [FeedRow], now: String) -> [String: String] {
    var agent = now
    var agents: [String: String] = [:]
    for row in rows.reversed() {
        agents[row.id] = agent
        switch row {
        case .switched(_, let switched), .switching(_, let switched): agent = switched.from
        default: break
        }
    }
    return agents
}

/// The row of the mark or banner that offers a way out (Continue, Try again): the last stopped or failed turn, and only while the
/// person has not written since. Earlier ones are only a record.
public func openOutcome(_ rows: [FeedRow]) -> String? {
    for row in rows.reversed() {
        switch row {
        case .user: return nil
        case .error(let id, _), .stopped(let id): return id
        default: continue
        }
    }
    return nil
}

/// A banner over the feed or the box: what the provider said (or the host's reason), and the hint under it when there is one.
public struct FailureBanner: Equatable {
    public let title: String
    public let detail: String
    public let hint: String?

    /// Whether it warns instead of failing: a banner with a hint (the provider is not signed in) is a warning, drawn in orange; one without is a failure, drawn in red.
    public var warns: Bool { hint != nil }
}

/// A key like `claude` starts a sentence as `Claude`; a name that already has a capital in it (a label like `iOS`) is the person's own and stays.
private func capitalized(_ agent: String) -> String {
    agent.contains(where: \.isUppercase) ? agent : agent.prefix(1).uppercased() + agent.dropFirst()
}

/// The banner of a turn that failed: "<Agent> couldn't continue" and the error's text.
public func failedTurnBanner(agent: String, error: String, bundle: Bundle? = nil, locale: Locale = .current) -> FailureBanner {
    FailureBanner(title: couldntContinue(agent, bundle: bundle, locale: locale), detail: error, hint: nil)
}

private func couldntContinue(_ agent: String, bundle: Bundle?, locale: Locale) -> String {
    agent.isEmpty ? Copy.chatFailedTurnUnnamed(bundle: bundle, locale: locale) : Copy.chatFailedTurn(agent: capitalized(agent), bundle: bundle, locale: locale)
}

/// The banner of a refusal from `open`, `resume` or `send`: the host's own sentence, and for a provider that is not signed in the
/// line that says where to sign in.
public func refusalBanner(agent: String, reason: Refusal, bundle: Bundle? = nil, locale: Locale = .current) -> FailureBanner {
    if let hint = signInLine(refusal: reason, bundle: bundle, locale: locale) {
        let title = agent.isEmpty ? Copy.chatNotSignedInUnnamed(bundle: bundle, locale: locale) : Copy.chatNotSignedIn(agent: capitalized(agent), bundle: bundle, locale: locale)
        return FailureBanner(title: title, detail: reason.shown(bundle: bundle, locale: locale), hint: hint)
    }
    return FailureBanner(title: couldntContinue(agent, bundle: bundle, locale: locale), detail: reason.shown(bundle: bundle, locale: locale), hint: nil)
}

/// Above the box of a session that is not live: sending to it resumes it.
public func closedSessionNotice(bundle: Bundle? = nil, locale: Locale = .current) -> (title: String, detail: String, chosen: String) {
    (Copy.chatAsleepTitle(bundle: bundle, locale: locale), Copy.chatAsleepDetail(bundle: bundle, locale: locale), Copy.chatAsleepChosen(bundle: bundle, locale: locale))
}

/// Above the box of an idle session whose folder was deleted (its project was moved to the Trash), and what a send to it is refused with.
public func folderGoneNotice(bundle: Bundle? = nil, locale: Locale = .current) -> (title: String, detail: String) {
    (Copy.chatFolderGoneTitle(bundle: bundle, locale: locale), Copy.chatFolderGoneDetail(bundle: bundle, locale: locale))
}

/// The line under a refusal when the provider is not signed in (`agent.notLoggedIn`), nil for any other.
public func signInLine(refusal reason: Refusal, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    reason.has("agent.notLoggedIn") ? Copy.chatSignInHint(bundle: bundle, locale: locale) : nil
}

/// An approval as the card draws it: the question, the tool and its argument, and the provider's choices in its own order.
public struct ApprovalCard: Equatable {
    public let approvalId: String
    public let question: String
    public let tool: String
    public let arg: String?
    public let choices: [ChatChoice]
    /// The questions of an `AskUserQuestion` approval; empty for any other, which is drawn as the generic card.
    public let questions: [ChatQuestion]

    public init(approvalId: String, question: String, tool: String, arg: String? = nil, choices: [ChatChoice], questions: [ChatQuestion] = []) {
        (self.approvalId, self.question, self.tool, self.arg, self.choices, self.questions) = (approvalId, question, tool, arg, choices, questions)
    }
}

public struct ApprovalAnswer: Hashable, Sendable {
    public var step = 0
    public var picked: [Int: Set<Int>] = [:]
    public var own: [Int: String] = [:]
    public var minimized = false
    var shownAt: Date?

    public init(step: Int = 0, picked: [Int: Set<Int>] = [:], own: [Int: String] = [:], minimized: Bool = false) {
        (self.step, self.picked, self.own, self.minimized) = (step, picked, own, minimized)
    }

    public subscript(own question: Int) -> String {
        get { own[question] ?? "" }
        set { own[question] = newValue }
    }
}
