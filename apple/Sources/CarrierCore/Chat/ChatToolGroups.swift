import Foundation

// A run of the agent's work as the conversation draws it (docs/specs/sessions-in-the-app.md, "The conversation: tools grouped"): one row
// that says what was done, whose thoughts and calls open to their detail. Classification is `ToolKind(tool:)`, by the provider's own tool name.

/// One block of the agent's reasoning, placed among the calls of its run.
public struct Thought: Equatable, Identifiable {
    public let id: String
    public let text: String
    /// Milliseconds since the epoch: when the block ended (the provider gives it whole, never in pieces).
    public let at: Int
    /// How many of the run's calls came before it.
    public let before: Int
}

/// One step of a run, in the order the agent took it.
public enum WorkStep: Equatable, Identifiable {
    case thought(Thought)
    case call(ToolCall)

    public var id: String {
        switch self {
        case .thought(let thought): thought.id
        case .call(let call): call.id
        }
    }
}

/// What the agent did between two pieces of the conversation: its calls and its reasoning, in order, and what they say together.
public struct ToolGroup: Equatable {
    public internal(set) var calls: [ToolCall]
    public internal(set) var thoughts: [Thought] = []
    /// The subagents the run launched, in the order they started.
    public internal(set) var subagents: [Subagent] = []
    /// Whether the turn ended in an error while this was its last run: the work did not finish by itself, the provider failed.
    public internal(set) var erred = false
    /// Where a run of thoughts with no call counts its time from: the start of the turn. ponytail: a thought-only run late in a turn counts from the
    /// turn's start too; track the end of the previous piece if that ever reads wrong.
    var since: Int?

    public init(calls: [ToolCall], thoughts: [Thought] = [], subagents: [Subagent] = [], since: Int? = nil) {
        (self.calls, self.thoughts, self.subagents, self.since) = (calls, thoughts, subagents, since)
    }

    /// The run without its thoughts when the person does not want the reasoning.
    public func showing(reasoning: Bool) -> ToolGroup {
        var group = self
        if reasoning == false { group.thoughts = [] }
        return group
    }

    /// The thoughts and the calls as one list, in the order they happened.
    public var steps: [WorkStep] {
        var steps: [WorkStep] = []
        var next = 0
        for index in 0...calls.count {
            while next < thoughts.count, thoughts[next].before <= index {
                steps.append(.thought(thoughts[next]))
                next += 1
            }
            if index < calls.count { steps.append(.call(calls[index])) }
        }
        steps += thoughts[next...].map(WorkStep.thought)
        return steps
    }

    /// Failed when the turn ended in an error, Thought when there are no calls, Explored when there are only reads (of files or sessions), lists of sessions and searches, Changed when there is a change, Worked otherwise;
    /// Working while a call is going.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if isWorking { return Copy.chatGroupWorking(bundle: bundle, locale: locale) }
        if erred { return Copy.chatFailed(bundle: bundle, locale: locale) }
        if calls.isEmpty { return subagents.isEmpty ? Copy.chatGroupThought(bundle: bundle, locale: locale) : Copy.chatGroupWorked(bundle: bundle, locale: locale) }
        if calls.contains(where: { $0.kind == .edit }) { return Copy.chatGroupChanged(bundle: bundle, locale: locale) }
        return calls.allSatisfy({ $0.kind == .read || $0.kind == .search || $0.stepKind == .sessionRead || $0.stepKind == .sessionList || $0.stepKind == .hostList }) ? Copy.chatGroupExplored(bundle: bundle, locale: locale) : Copy.chatGroupWorked(bundle: bundle, locale: locale)
    }

    /// The non-zero counts of the run, in this order; files changed counts distinct paths.
    public func summaryParts(bundle: Bundle? = nil, locale: Locale = .current) -> [SummaryPart] {
        let changed = Set(calls.filter { $0.stepKind == .edit }.map { $0.arg.isEmpty ? $0.id : $0.arg }).count
        return StepKind.allCases.compactMap { kind in
            let count = switch kind {
            case .thought: thoughts.count
            case .edit: changed
            // one session read or stopped twice counts once; a message or a stop that failed did not happen, and its red "failed" says so
            case .sessionRead: Set(calls.filter { $0.stepKind == kind }.compactMap { $0.session?.id }).count
            case .sessionStop: Set(calls.filter { $0.stepKind == kind && $0.status != .failed }.compactMap { $0.session?.id }).count
            case .sessionSend: calls.filter { $0.stepKind == kind && $0.status != .failed }.count
            case .subagent: subagents.count
            default: calls.filter { $0.stepKind == kind }.count
            }
            return count == 0 ? nil : SummaryPart(kind: kind, words: kind.words(count, bundle: bundle, locale: locale))
        }
    }

    /// The counts as one text, "3 thoughts · 2 files read · 1 command": what the folded row's icons stand for.
    public func summary(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        summaryParts(bundle: bundle, locale: locale).map(\.words).joined(separator: " · ")
    }

    /// How many steps the folded row says the run took: its thoughts, its calls and its subagents.
    public var stepCount: Int { thoughts.count + calls.count + subagents.count }

    /// The chip of the live line: Needs you while an approval waits, N subagents while any runs, else the kind of the call going on, Thinking when none is.
    /// Nil for a call with no kind of its own (a web fetch, a todo list): the line then says only its words.
    public func chip(waiting: Bool) -> KindChip? {
        if waiting { return .needsYou }
        if runningSubagents > 0 { return .subagents(runningSubagents) }
        guard let call = calls.last(where: { $0.status == .running }) else { return .thinking }
        switch call.kind {
        case .read: return .read
        case .search: return .search
        case .edit: return .edit
        case .shell: return .shell
        case .mcp(let server, _):
            guard let session = call.session else { return .mcp(server: server) }
            return [.hosts, .accounts, .projects].contains(session.action) ? nil : .session
        case .other: return nil
        }
    }

    /// The timers of the live line at `now`: the running call's own time with the turn's beside it while that is longer, or the turn's alone
    /// while the agent is thinking. The turn counts from `turnStart`, from the run's start when the feed gives none. While subagents run the
    /// own time is the longest-running one's: that is what the line waits on.
    public func liveTimer(now: Int, turnStart: Int? = nil) -> LiveTimer {
        // the agent can be known to work before the message that began the turn is read: there is nothing to count from yet
        let turn = max(0, now - (turnStart ?? (startedAt > 0 ? startedAt : now)))
        if let first = subagents.filter({ $0.status == .running }).map(\.startedAt).min() {
            let own = max(0, now - first)
            return LiveTimer(primaryMs: own, turnMs: turn > own ? turn : nil, slow: false)
        }
        guard let call = calls.last(where: { $0.status == .running }) else { return LiveTimer(primaryMs: turn, turnMs: nil, slow: false) }
        let own = call.elapsedMs(now: now)
        return LiveTimer(primaryMs: own, turnMs: turn > own ? turn : nil, slow: call.isSlow(now: now))
    }

    public var failed: Int { calls.filter { $0.status == .failed }.count }
    public var added: Int { calls.reduce(0) { $0 + $1.added } }
    public var removed: Int { calls.reduce(0) { $0 + $1.removed } }
    /// How many subagents of the run are running.
    public var runningSubagents: Int { subagents.filter { $0.status == .running }.count }
    public var isWorking: Bool { calls.contains { $0.status == .running } || runningSubagents > 0 }
    /// Whether the turn was stopped before a call ended.
    public var isStopped: Bool { calls.contains { $0.status == .stopped } }
    /// What the agent is doing now: the call that started last of those still going.
    /// `sessionTitle` says the title of a session a call names, which the model of the window knows.
    public func doing(sessionTitle: (String) -> String? = { _ in nil }, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        runningSubagents > 0 ? Copy.chatGroupWaitingForThem(bundle: bundle, locale: locale) : calls.last { $0.status == .running }.map { $0.doing(sessionTitle: $0.session?.id.flatMap(sessionTitle), bundle: bundle, locale: locale) }
    }

    /// When the first step started, in milliseconds since the epoch.
    public var startedAt: Int { since ?? [calls.first?.startedAt, thoughts.first?.at, subagents.first?.startedAt].compactMap { $0 }.min() ?? 0 }
    /// How long the run took; nil while it goes on, and for a lone thought that has no span.
    public var durationMs: Int? {
        guard isWorking == false, let end = (calls.compactMap(\.endedAt) + thoughts.map(\.at) + subagents.compactMap(\.endedAt)).max() else { return nil }
        let ms = end - startedAt
        return calls.isEmpty && ms <= 0 ? nil : ms
    }
}

/// What a run counts apart, in the order its summary says it.
public enum StepKind: Hashable, CaseIterable {
    case thought, read, search, edit, shell, sessionRead, sessionSend, sessionStop, sessionList, hostList, mcp, subagent, skill, web, image, other

    public var icon: AppIcon {
        switch self {
        case .thought: .sparkles
        case .read: ToolKind.read.icon
        case .search: ToolKind.search.icon
        case .edit: ToolKind.edit.icon
        case .shell: ToolKind.shell.icon
        case .sessionRead: .message
        case .sessionSend: .send
        case .sessionStop: .stopCircle
        case .sessionList: .list
        case .hostList: .server
        case .mcp: .plug
        case .subagent: .robot
        case .skill: .book
        case .web: .world
        case .image: .photo
        case .other: ToolKind.other.icon
        }
    }

    fileprivate func words(_ count: Int, bundle: Bundle?, locale: Locale) -> String {
        switch self {
        case .thought: Copy.chatSummaryThoughts(count: count, bundle: bundle, locale: locale)
        case .read: Copy.chatSummaryFilesRead(count: count, bundle: bundle, locale: locale)
        case .search: Copy.chatSummarySearches(count: count, bundle: bundle, locale: locale)
        case .edit: Copy.chatSummaryFilesChanged(count: count, bundle: bundle, locale: locale)
        case .shell: Copy.chatSummaryCommands(count: count, bundle: bundle, locale: locale)
        case .sessionRead: Copy.chatSummarySessionsRead(count: count, bundle: bundle, locale: locale)
        case .sessionSend: Copy.chatSummarySessionsSent(count: count, bundle: bundle, locale: locale)
        case .sessionStop: Copy.chatSummarySessionsStopped(count: count, bundle: bundle, locale: locale)
        case .sessionList: Copy.chatSummarySessionLists(count: count, bundle: bundle, locale: locale)
        case .hostList: Copy.chatSummaryHostLists(count: count, bundle: bundle, locale: locale)
        case .mcp: Copy.chatSummaryMcpCalls(count: count, bundle: bundle, locale: locale)
        case .subagent: Copy.chatSummarySubagents(count: count, bundle: bundle, locale: locale)
        case .skill: Copy.chatSummarySkills(count: count, bundle: bundle, locale: locale)
        case .web: Copy.chatSummaryWebLookups(count: count, bundle: bundle, locale: locale)
        case .image: Copy.chatSummaryImages(count: count, bundle: bundle, locale: locale)
        case .other: Copy.chatSummaryOtherTools(count: count, bundle: bundle, locale: locale)
        }
    }
}

/// One count of a run's summary: the icon it is drawn with and what it says ("2 files read").
public struct SummaryPart: Equatable {
    public let kind: StepKind
    public let words: String
}

extension ToolCall {
    /// What the call counts as, and so its icon: its `ToolKind`, and a skill, a web lookup or an image told apart by the tool each provider calls.
    public var stepKind: StepKind {
        switch kind {
        case .read: return .read
        case .search: return .search
        case .edit: return .edit
        case .shell: return .shell
        case .mcp:
            switch session?.action {
            case .read: return .sessionRead
            case .send: return .sessionSend
            case .stop: return .sessionStop
            case .list: return .sessionList
            case .hosts, .accounts, .projects: return .hostList
            case nil: return .mcp
            }
        case .other:
            switch tool {
            case "Skill": return .skill
            case "WebSearch", "WebFetch", "search_web", "read_url_content": return .web
            case "ImageView", "ImageGeneration", "generate_image": return .image
            default: return .other
            }
        }
    }

    /// Whether the call opens by itself, by what the person chose for the tools.
    public func opensByDefault(_ mode: ToolOutputMode, opensFailed: Bool) -> Bool { mode.opens(failed: status == .failed, opensFailed: opensFailed) }
}

/// The feed without the calls of its runs when the tools are hidden, and without their thoughts when the person does not want the reasoning;
/// a run left with nothing goes.
public func visibleFeed(_ rows: [FeedRow], mode: ToolOutputMode, showsReasoning: Bool = true) -> [FeedRow] {
    rows.compactMap { row in
        switch row {
        case .tools(let id, var group):
            if mode == .hidden { group.calls = [] }
            if showsReasoning == false { group.thoughts = [] }
            return group.calls.isEmpty && group.thoughts.isEmpty && group.subagents.isEmpty ? nil : .tools(id: id, group)
        // a pending approval is not in the feed: it is the card over the message box (`pendingApprovals`); once answered it is a line
        case .approval: return nil
        default: return row
        }
    }
}

/// The approvals the person can answer now, in the order they were asked: the first is the card over the message box.
public func pendingApprovals(_ rows: [FeedRow]) -> [ApprovalCard] {
    rows.compactMap { if case .approval(_, let card) = $0 { card } else { nil } }
}

/// What the person has flipped after Fold or unfold the tool calls: every run of the feed folded, or all unfolded when all are folded
/// already. A run is folded until it is flipped, so `flipped` is the ids of the runs that are open.
public func togglingToolGroups(in rows: [FeedRow], flipped: Set<String>) -> Set<String> {
    let ids = rows.compactMap { row -> String? in if case .tools(let id, _) = row { id } else { nil } }
    let unfold = ids.allSatisfy { flipped.contains($0) == false }
    return unfold ? flipped.union(ids) : flipped.subtracting(ids)
}

/// The keys of `flipped` that belong to one row of the feed: its own id and the ones under it (`"<id>/..."`, a thought or a call of its run). A row
/// is drawn from these and from nothing else of `flipped`, so it is drawn again only when these change, not when another row's key does.
public func flippedKeys(of id: String, in flipped: Set<String>) -> Set<String> {
    if flipped.isEmpty { return [] }
    let under = id + "/"
    return flipped.filter { $0 == id || $0.hasPrefix(under) }
}

/// The text of the agent's last answer; nil when it has not written one.
public func lastAnswer(in rows: [FeedRow]) -> String? {
    for row in rows.reversed() {
        if case .agent(_, let text, _) = row, text.isEmpty == false { return text }
    }
    return nil
}

/// The run the agent is working in while a turn goes on: the last run of the feed, when no message of the person or of the agent comes after
/// it (once the answer starts, the work is over). A message that steers the turn does not end the run over it while one of its calls is going. Nil when the feed does not end in one.
public func workInProgress(in rows: [FeedRow]) -> String? {
    var steered = false
    for row in rows.reversed() {
        switch row {
        case .tools(let id, let group): return steered == false || group.calls.contains { $0.status == .running } ? id : nil
        case .user: steered = true
        // a hand-over card says by itself what was handed over, and the run over it is done
        case .agent, .turnEnd, .error, .stopped, .handedOver: return nil
        default: continue
        }
    }
    return nil
}
