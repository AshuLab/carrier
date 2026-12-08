import Foundation

// The processes list (docs/specs/background-processes-apart-from-the-turn.md): what the window's Processes button and its list say of the background
// processes one view launched. It is decided here from the session's tasks, the `process` events and whether the host can stop one; the views only draw it.

/// How a background process ended; the host says no exit code, and none is shown.
public enum EndedOutcome: Equatable, Sendable {
    case completed, failed, stopped

    init?(state: String?) {
        switch state {
        case "completed": self = .completed
        case "failed": self = .failed
        case "stopped": self = .stopped
        default: return nil
        }
    }

    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .completed: Copy.chatProcessCompleted(bundle: bundle, locale: locale)
        case .failed: Copy.chatFailed(bundle: bundle, locale: locale)
        case .stopped: Copy.chatSubagentStopped(bundle: bundle, locale: locale)
        }
    }
}

/// A background process that ended, from its `process` event.
public struct EndedProcess: Equatable, Identifiable, Sendable {
    /// The `taskId` of its event.
    public let id: String
    public let outcome: EndedOutcome
    /// Its command or description, as the host stored it (redacted and cut).
    public let command: String
    /// When it ended, in milliseconds since the epoch.
    public let endedAt: Int
    public let durationMs: Int
    /// The `taskId` of the subagent that launched it; nil for the main agent's.
    public let parentTaskId: String?

    init?(_ event: ChatEvent) {
        guard event.kind == "process", let id = event.taskId, let outcome = EndedOutcome(state: event.state) else { return nil }
        self.id = id
        self.outcome = outcome
        command = event.text ?? ""
        endedAt = event.at
        durationMs = max(0, event.ms ?? 0)
        parentTaskId = event.parentTaskId
    }

    /// How long ago it ended at `now`: "just now", "5 min ago".
    public func ago(now: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        agoWords(since: endedAt, now: now, bundle: bundle, locale: locale)
    }

    /// What VoiceOver reads for its row: the command, how it ended and how long it took.
    public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        "\(command), \(outcome.words(bundle: bundle, locale: locale)), \(formatCallDuration(durationMs))"
    }
}

/// The processes the events say ended, the last to end first; one that is told twice is one.
public func endedProcesses(in events: [ChatEvent]) -> [EndedProcess] {
    var seen: Set<String> = []
    return events.reversed().compactMap { EndedProcess($0) }.filter { seen.insert($0.id).inserted }
}

/// "just now", "5 min ago", "3 h ago", "2 d ago".
public func agoWords(since time: Int, now: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let seconds = max(0, (now - time) / 1000)
    if seconds < 60 { return Copy.chatAgoNow(bundle: bundle, locale: locale) }
    let age = seconds < 3600
        ? Copy.chatLaunchAgeMinutes(count: seconds / 60, bundle: bundle, locale: locale)
        : seconds < 86_400
            ? Copy.chatLaunchAgeHours(count: seconds / 3600, bundle: bundle, locale: locale)
            : Copy.chatLaunchAgeDays(count: seconds / 86_400, bundle: bundle, locale: locale)
    return Copy.chatAgo(age: age, bundle: bundle, locale: locale)
}

/// What the Processes list says: the processes that run (with the Stop of each and of all, when the host can stop one) and the ones that ended.
public struct ProcessesCard: Equatable {
    public let running: [BackgroundTask]
    public let ended: [EndedProcess]
    /// Whether the host lists `stopTask`: with no Stop the rows have none at all.
    public let canStop: Bool

    init(running: [BackgroundTask], ended: [EndedProcess], canStop: Bool) {
        (self.running, self.ended, self.canStop) = (running, ended, canStop)
    }

    public var counts: BackgroundCounts {
        BackgroundCounts(running: running.count, finished: ended.count, failed: ended.filter { $0.outcome == .failed }.count)
    }

    /// What the Stop all of the running line says on hover and to VoiceOver.
    public func stopAllHelp(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.chatProcessesStopHelp(count: running.count, bundle: bundle, locale: locale)
    }

    /// What VoiceOver and the tooltip say for the Processes button.
    public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        counts.spoken({ Copy.chatProcessesCountsSpoken(running: $0, finished: $1, bundle: bundle, locale: locale) }, bundle: bundle, locale: locale)
    }
}

extension ProcessesCard {
    /// The card for the processes among `tasks` (agent work is the subagents') that `scope` launched, with the ended ones the same; nil when there is none:
    /// the button is gone with the last one. `scope` is nil for the main agent, else the `taskId` of the subagent whose view is open; `subagents` are the
    /// `taskId`s the events show, and a process whose `parentTaskId` is none of them is the main agent's.
    public init?(
        _ tasks: [BackgroundTask], ended: [EndedProcess] = [], scope: String? = nil, subagents: Set<String> = [], cleared: Set<String> = [], canStop: Bool
    ) {
        func owner(_ parent: String?) -> String? { parent.flatMap { subagents.contains($0) ? $0 : nil } }
        let running = tasks.filter { $0.agentWork == false && owner($0.parentTaskId) == scope }
        let runningIds = Set(running.map(\.id))
        let ended = ended.filter { owner($0.parentTaskId) == scope && cleared.contains($0.id) == false && runningIds.contains($0.id) == false }
        guard running.isEmpty == false || ended.isEmpty == false else { return nil }
        self.init(running: running, ended: ended, canStop: canStop)
    }
}
