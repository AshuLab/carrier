import Foundation

/// How a subagent stands: it runs from its start until an end arrives, and a start with no end keeps running.
public enum SubagentStatus: Equatable { case running, completed, failed, stopped }

/// What a running subagent is doing now, as its row says it.
public enum SubagentStep: Equatable {
    /// The tool a `progress` event names, while the subagent has no event of its own.
    case using(String)
    /// The call it started.
    case call(ToolCall)
    case thinking, answering

    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .using(let tool): Copy.chatStepUsing(tool: tool, bundle: bundle, locale: locale)
        case .call(let call): call.doing(bundle: bundle, locale: locale)
        case .thinking: Copy.chatStepThinking(bundle: bundle, locale: locale)
        case .answering: Copy.chatStepAnswering(bundle: bundle, locale: locale)
        }
    }
}

/// The kinds of call a subagent's row counts: a call to an MCP server or to any tool of no kind of its own is `other`.
public enum SubagentCallKind: CaseIterable, Equatable {
    case read, search, edit, shell, other

    init(_ kind: ToolKind) {
        switch kind {
        case .read: self = .read
        case .search: self = .search
        case .edit: self = .edit
        case .shell: self = .shell
        case .other, .mcp: self = .other
        }
    }

    /// The icon of the kind of call, as `ToolKind` says it; an MCP call and a tool of no kind both draw the generic tool.
    public var icon: AppIcon {
        switch self {
        case .read: ToolKind.read.icon
        case .search: ToolKind.search.icon
        case .edit: ToolKind.edit.icon
        case .shell: ToolKind.shell.icon
        case .other: ToolKind.other.icon
        }
    }
}

/// How many calls a subagent made, by kind, from the calls made inside it.
public struct SubagentCalls: Equatable {
    private var counts: [SubagentCallKind: Int] = [:]

    public var total: Int { counts.values.reduce(0, +) }

    /// The kinds it made at least one call of, in the order of `SubagentCallKind.allCases`, with how many.
    public var kinds: [(kind: SubagentCallKind, count: Int)] {
        SubagentCallKind.allCases.compactMap { kind in counts[kind].map { (kind, $0) } }
    }

    mutating func add(_ kind: ToolKind) { counts[SubagentCallKind(kind), default: 0] += 1 }
}

/// One subagent the main agent launched, built from the `task` events that share its launching call's id and the events made inside it
/// (`parentCallId` is that call). It is counted on the run line that launched it and listed in the Subagents list; the launching `Agent` call is not a call of the run.
public struct Subagent: Equatable, Identifiable {
    /// The launching call's id.
    public let id: String
    /// What stopping it takes; nil until a `task` event says it.
    public internal(set) var taskId: String?
    /// `Explore`, `general-purpose`: the type it was launched with, `Agent` when the events do not say.
    public internal(set) var type: String
    /// The description it was launched with.
    public internal(set) var title: String
    public internal(set) var status = SubagentStatus.running
    /// What it is doing now, nil until it does anything: its last event, or the last tool of its latest `progress` while it has no event of its own.
    public internal(set) var step: SubagentStep?
    /// The calls its own events show, by kind.
    public internal(set) var calls = SubagentCalls()
    /// Its own calls and thoughts, in the order they happened, each call completed by its end: the iPhone opens a subagent to them (the Mac opens it in a view of its own).
    public internal(set) var inside = ToolGroup(calls: [])
    /// How many calls it made: the larger of what its own events show and what the provider reported.
    public var steps: Int { max(calls.total, reported) }
    /// Milliseconds since the epoch.
    public let startedAt: Int
    public internal(set) var endedAt: Int?
    /// The time the provider reported for its whole life, once it ended.
    private var reportedMs: Int?
    /// What the subagent returned (or why it failed), from its end notification; nil when none was sent or when it was stopped.
    public internal(set) var report: String?
    private var reported = 0

    init(task event: ChatEvent, bundle: Bundle? = nil, locale: Locale = .current) {
        id = event.callId ?? "e\(event.id)"
        taskId = event.taskId
        type = event.agentType ?? Copy.chatSubagentTypeDefault(bundle: bundle, locale: locale)
        title = event.state == "started" ? (event.text ?? "") : ""
        startedAt = event.at
        apply(task: event)
    }

    /// A `task` event of this subagent: its start gives the title and type, a progress its last tool and counts, an end its state.
    mutating func apply(task event: ChatEvent) {
        taskId = taskId ?? event.taskId
        if let type = event.agentType { self.type = type }
        if event.state == "started", let text = event.text, text.isEmpty == false { title = text }
        if let tools = event.tools { reported = max(reported, tools) }
        switch event.state {
        case "progress":
            if calls.total == 0, let tool = event.lastTool { step = .using(tool) }
        case "completed", "failed", "stopped":
            status = event.state == "completed" ? .completed : event.state == "failed" ? .failed : .stopped
            endedAt = event.at
            stopCalls()
            reportedMs = event.ms
            if status == .stopped {
                report = nil
            } else if let text = event.summary?.trimmingCharacters(in: .whitespacesAndNewlines), text.isEmpty == false {
                report = text
            }
        default: break
        }
    }

    /// It started and never ended while its session is not working: the host restarted or lost it, so it is shown stopped, at the time of the last event.
    mutating func stop(at time: Int) {
        status = .stopped
        endedAt = max(startedAt, time)
        stopCalls()
    }

    /// A call of its own that never ended, in a subagent that has: it was stopped, not going on.
    private mutating func stopCalls() {
        for index in inside.calls.indices where inside.calls[index].status == .running { inside.calls[index].stop() }
    }

    /// An event made inside the subagent: a call it starts, a thought or its text is what it is doing now.
    mutating func apply(inside event: ChatEvent) {
        switch event.kind {
        case "tool_start":
            let call = ToolCall(start: event)
            calls.add(call.kind)
            step = .call(call)
            inside.calls.append(call)
        case "tool_end":
            if let id = event.callId, let at = inside.calls.firstIndex(where: { $0.id == id }) { inside.calls[at].finish(event) }
        case "reasoning":
            step = .thinking
            if let text = event.text?.trimmingCharacters(in: .whitespacesAndNewlines), text.isEmpty == false {
                inside.thoughts.append(Thought(id: "e\(event.id)", text: text, at: event.at, before: inside.calls.count))
            }
        case "assistant": step = .answering
        default: break
        }
    }

    /// The row's name for it: the title, or the type while the events give none.
    public var name: String { title.isEmpty ? type : title }

    /// What the row says after the title: the step while it runs ("Starting" before the first), the way it ended otherwise.
    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch status {
        case .running: step?.words(bundle: bundle, locale: locale) ?? Copy.chatSubagentStarting(bundle: bundle, locale: locale)
        case .completed: Copy.chatSubagentFinished(bundle: bundle, locale: locale)
        case .failed: Copy.chatFailed(bundle: bundle, locale: locale)
        case .stopped: Copy.chatSubagentStopped(bundle: bundle, locale: locale)
        }
    }

    /// What VoiceOver reads aloud for this subagent: its type, title, step or how it ended, and step count (the sum of the counts its row shows while its own calls are known).
    public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let count = Copy.chatSubagentSteps(count: calls.total > 0 ? calls.total : steps, bundle: bundle, locale: locale)
        return Copy.chatSubagentSpoken(type: type, name: name, words: words(bundle: bundle, locale: locale), steps: count, bundle: bundle, locale: locale)
    }

    /// How long it has run at `now`, or how long it ran: the provider's own count when it gave one.
    public func elapsedMs(now: Int) -> Int {
        if let endedAt { return max(0, reportedMs ?? endedAt - startedAt) }
        return max(0, now - startedAt)
    }
}
