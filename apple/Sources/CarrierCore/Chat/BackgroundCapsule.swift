import Foundation

// What the iPhone's chat says of the background work of a session (docs/ios/chat.md): one capsule in the bar with a segment for each kind that exists, and a page for each kind. The Mac draws the same lists in popovers
// (`SessionHeaderCluster`); what differs on the phone is decided here: the capsule is quiet (the icon and how many run, the icon alone once only ended ones are left) and the page is where what ended is read.

/// The four kinds of work a chat launches, in the order the capsule draws them.
public enum BackgroundKind: String, CaseIterable, Hashable, Sendable {
    case subagents, runs, created, processes

    public var icon: AppIcon {
        switch self {
        case .subagents: .robot
        case .runs: .cpu
        case .created: .messages
        case .processes: .terminal
        }
    }

    /// The name of its segment's page.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .subagents: Copy.phoneBackgroundSubagents(bundle: bundle, locale: locale)
        case .runs: Copy.phoneBackgroundRuns(bundle: bundle, locale: locale)
        case .created: Copy.phoneBackgroundCreated(bundle: bundle, locale: locale)
        case .processes: Copy.phoneBackgroundProcesses(bundle: bundle, locale: locale)
        }
    }

    /// The line over what ended: processes "end", the rest "finish".
    public func endedTitle(count: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        self == .processes ? Copy.chatSectionEnded(count: count, bundle: bundle, locale: locale) : Copy.chatSectionFinished(count: count, bundle: bundle, locale: locale)
    }

    /// Whether the person stops and clears it here: the host's own state is the one of the runs and the sessions.
    public var canStop: Bool { self == .subagents || self == .processes }
}

/// The part of the capsule for one kind: it counts what runs and says whether anything ended.
public struct CapsuleSegment: Equatable, Identifiable, Sendable {
    public let kind: BackgroundKind
    public let counts: BackgroundCounts

    public var id: BackgroundKind { kind }
    public var running: Int { counts.running }
    /// Whether it draws its number: only while something runs. With nothing running it is the icon alone, grey and still, the way into the page.
    public var showsNumber: Bool { counts.isRunning }

    /// What VoiceOver says of the segment.
    public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let words: (Int, Int) -> String
        switch kind {
        case .subagents: words = { Copy.chatSubagentsCountsSpoken(running: $0, finished: $1, bundle: bundle, locale: locale) }
        case .runs: words = { Copy.chatProviderRunsCountsSpoken(running: $0, finished: $1, bundle: bundle, locale: locale) }
        case .created: words = { Copy.chatCreatedSessionsCountsSpoken(running: $0, finished: $1, bundle: bundle, locale: locale) }
        case .processes: words = { Copy.chatProcessesCountsSpoken(running: $0, finished: $1, bundle: bundle, locale: locale) }
        }
        return counts.spoken(words, bundle: bundle, locale: locale)
    }
}

/// The segments of the bar's capsule, from the lists of the open view. None means no capsule: the bar is as it is with no background work.
public struct BackgroundCapsule: Equatable, Sendable {
    public let segments: [CapsuleSegment]

    /// The subagents and the processes show while any runs or any ended (a subagent's view shows what that subagent launched); the provider runs and the created sessions only while one runs.
    public init(subagents: SubagentsList, processes: ProcessesCard?, handed: HandedOverLists) {
        var segments: [CapsuleSegment] = []
        if subagents.counts.isVisible { segments.append(CapsuleSegment(kind: .subagents, counts: subagents.counts)) }
        if handed.runs.isVisible { segments.append(CapsuleSegment(kind: .runs, counts: handed.runs.counts)) }
        if handed.sessions.isVisible { segments.append(CapsuleSegment(kind: .created, counts: handed.sessions.counts)) }
        if let processes { segments.append(CapsuleSegment(kind: .processes, counts: processes.counts)) }
        self.segments = segments
    }

    public var isVisible: Bool { segments.isEmpty == false }
    /// Whether the arc of light turns round the capsule: while anything of any kind runs.
    public var isRunning: Bool { segments.contains { $0.counts.isRunning } }
}

/// What a page says of its kind: the line under its title and the sections it has. Read live, so when the last one that ran ends the page stays and the running section goes.
public struct BackgroundPage: Equatable, Sendable {
    public let kind: BackgroundKind
    public let counts: BackgroundCounts

    public init(kind: BackgroundKind, counts: BackgroundCounts) {
        (self.kind, self.counts) = (kind, counts)
    }

    /// "Feed tour · 2 running", or "Feed tour · nothing running".
    public func subtitle(chat title: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        counts.isRunning ? Copy.phoneBackgroundRunning(title: title, count: counts.running, bundle: bundle, locale: locale) : Copy.phoneBackgroundNothingRunning(title: title, bundle: bundle, locale: locale)
    }

    public var hasRunning: Bool { counts.isRunning }
    public var hasEnded: Bool { counts.finished > 0 }
    /// Stop all, in the line of what runs: with more than one, and only for what the person can stop.
    public var offersStopAll: Bool { kind.canStop && counts.running > 1 }
    /// Clear, in the line of what ended.
    public var offersClear: Bool { kind.canStop && hasEnded }
}

extension Subagent {
    /// The second line of its row: the type and what it does, or how it ended; a finished one says how many steps it took.
    public func pageLine(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.phoneBackgroundSubagentLine(type: type, words: status == .completed ? Copy.chatSubagentSteps(count: steps, bundle: bundle, locale: locale) : words(bundle: bundle, locale: locale), bundle: bundle, locale: locale)
    }
}

extension BackgroundTask {
    /// The second line of a process that runs: where it runs and since when ("carrier · started 3 min ago"); only the age with no project, and the project alone while the host does not say when.
    public func startedLine(project: String?, now: Date, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        let ago = startedAt.map { agoWords(since: Int($0.timeIntervalSince1970 * 1000), now: Int(now.timeIntervalSince1970 * 1000), bundle: bundle, locale: locale) }
        switch (project, ago) {
        case (let project?, let ago?): return Copy.phoneBackgroundStarted(project: project, ago: ago, bundle: bundle, locale: locale)
        case (nil, let ago?): return Copy.phoneBackgroundStartedAlone(ago: ago, bundle: bundle, locale: locale)
        case (let project?, nil): return project
        case (nil, nil): return nil
        }
    }
}
