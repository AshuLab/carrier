import Foundation

// What an epic's view shows as plain values: the pipeline of the sidebar's card, the header with its links and the two tabs
// (docs/specs/macos-app-redesign.md, stories 17 and 18). The views map them one to one. Everything works from the snapshot
// alone; the `epic` reply, when the engine answers it, adds the time of each finished stage and the number of rounds.

/// Where an epic is, found by repository and number in the snapshot.
public enum EpicSubject: Equatable {
    /// `position` counts from 1.
    case queued(PanelSnapshot.QueuedEpic, position: Int)
    case active(PanelEpic)
    case finished(PanelSnapshot.DoneEpic)
    /// Merged or cancelled, from the snapshot's finished window.
    case ended(PanelSnapshot.FinishedEpic)

    public var repo: String {
        switch self {
        case .queued(let epic, _): epic.repo
        case .active(let epic): epic.repo
        case .finished(let epic): epic.repo
        case .ended(let epic): epic.repo
        }
    }

    public var isQueued: Bool {
        if case .queued = self { true } else { false }
    }

    public var issue: Int {
        switch self {
        case .queued(let epic, _): epic.issue
        case .active(let epic): epic.issue
        case .finished(let epic): epic.issue
        case .ended(let epic): epic.issue
        }
    }
}

extension PanelSnapshot {
    public func subject(repo: String, issue: Int) -> EpicSubject? {
        if let epic = epics.first(where: { $0.repo == repo && $0.issue == issue }) { return .active(epic) }
        if let at = queue.firstIndex(where: { $0.repo == repo && $0.issue == issue }) { return .queued(queue[at], position: at + 1) }
        if let done = done.first(where: { $0.repo == repo && $0.issue == issue }) { return .finished(done) }
        if let ended = finished.first(where: { $0.repo == repo && $0.issue == issue }) { return .ended(ended) }
        return nil
    }
}

// MARK: pipeline

/// Why a stuck epic is stuck, for the colour it is drawn in: a person's input, or something that failed.
public enum Attention: Equatable {
    case input, error
    /// nil kind and kinds the app does not know are `.input`: a person has to act either way.
    public init(kind: String?) {
        switch kind {
        case "retries_exhausted", "timeout", "auth", "workspace", "pr_invalid", "skill_missing", "engine_error", "reviewers_failed": self = .error
        default: self = .input
        }
    }
}

public enum StepState: Equatable {
    case done, current, waiting, input, error, cancelled
}

public struct PipelineStep: Equatable {
    public var name: String
    public var state: StepState
    /// Only the words of a stuck or cancelled step; never a time or a count.
    public var label: String?
}

/// Queued, Ship, Review / Fix and Ready, each with its state; a stuck or cancelled step carries its words.
public func pipelineSteps(_ subject: EpicSubject, reply: EpicReply? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> [PipelineStep] {
    let names = [
        Copy.epicsStepQueued(bundle: bundle, locale: locale), Copy.epicsTimelineNoun(kind: .build, bundle: bundle, locale: locale),
        Copy.epicsStepReviewFix(bundle: bundle, locale: locale), Copy.epicsStepReady(bundle: bundle, locale: locale),
    ]
    func steps(_ states: [StepState], words: String? = nil) -> [PipelineStep] {
        (0..<4).map {
            PipelineStep(
                name: names[$0], state: states[$0], label: [.input, .error, .cancelled].contains(states[$0]) ? words : nil
            )
        }
    }

    switch subject {
    case .queued:
        return steps([.current, .waiting, .waiting, .waiting])
    case .finished:
        return steps([.done, .done, .done, .done])
    case .ended(let epic):
        // a merged epic went through every step; a cancelled one stopped at the first step it had not reached
        if epic.status == .merged { return steps([.done, .done, .done, .done]) }
        let shipped = reply?.stages.contains { $0.stage == "ship" && $0.endedAt != nil } ?? false
        let reached = [true, shipped, reply.map { $0.rounds.isEmpty == false } ?? false, false]
        var states = reached.map { $0 ? StepState.done : .waiting }
        states[reached.firstIndex(of: false) ?? 3] = .cancelled
        return steps(states, words: Copy.epicsStepCancelled(bundle: bundle, locale: locale))
    case .active(let epic):
        let at = epic.stage == .review || epic.stage == .fix ? 2 : 1
        let stuck: StepState = Attention(kind: epic.needsHumanKind) == .error ? .error : .input
        var states = [StepState.done, .waiting, .waiting, .waiting]
        for i in 1...3 { states[i] = i < at ? .done : i == at ? (epic.status == .needsHuman ? stuck : .current) : .waiting }
        return steps(states, words: interventionLine(epic, bundle: bundle, locale: locale))
    }
}

/// "1st in queue", "2nd in queue", "11th in queue": English tells its ordinals apart by the last digits, so the place says which kind it is and the
/// words of each language follow.
public func queuePlaceLine(_ position: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let kind: Copy.EpicsQueuePlace = switch (position % 10, position % 100) {
    case (_, 11...13): .other
    case (1, _): .one
    case (2, _): .two
    case (3, _): .few
    default: .other
    }
    return Copy.epicsQueuePlace(kind: kind, place: String(position), bundle: bundle, locale: locale)
}

// MARK: header

public struct EpicHeader: Equatable {
    /// The epic's title, or "Epic #issue" while the engine has none.
    public var title: String
    /// "owner/name · #issue".
    public var subtitle: String
    public var repo: String
    public var issue: Int
    /// Without the `solve:` ones.
    public var labels: [String]
    public var prURL: String?
    /// "PR #50"; nil without a number.
    public var prLabel: String?
    public var prNumber: Int?
    public var issueURL: String
    /// The glyph beside the title.
    public var state: EpicMenuState
    /// Why it needs you, for the glyph's and the pill's colour; nil in any other state.
    public var attention: Attention?
    /// The state in words, for the pill: "Running · review · round 2/5", "Needs attention · review limit reached", "Up next · 2nd in queue", "Ready for test", "Done", "Cancelled · closed before start".
    public var status: String
    /// The engine's own reason of a quota stop, whose `status` gives only the kind.
    public var reason: String? = nil
}

public func epicHeader(_ subject: EpicSubject, reply: EpicReply? = nil, off: Bool = false, now: Int? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> EpicHeader {
    let (repo, issue) = (subject.repo, subject.issue)
    var title: String?
    var labels: [String] = []
    var state = EpicMenuState.ready
    var status = EpicMenuState.ready.label(bundle: bundle, locale: locale)
    var prURL: String?
    var attention: Attention?
    var issueURL = "https://github.com/\(repo)/issues/\(issue)"
    switch subject {
    case .queued(let epic, let position): (title, state, status) = (epic.title, .waiting, Copy.epicsStatusUpNext(place: queuePlaceLine(position, bundle: bundle, locale: locale), bundle: bundle, locale: locale))
    case .finished(let done): (title, prURL) = (done.title, donePullURL(done))
    case .ended(let epic):
        (title, labels, prURL) = (epic.title, epic.labels, donePullURL(epic.asDone))
        (state, status) = epic.status == .merged
            ? (.done, EpicMenuState.done.label(bundle: bundle, locale: locale))
            : (.cancelled, epic.cancelReason.flatMap { $0.isEmpty ? nil : Copy.epicsStatusCancelledWhy(reason: $0, bundle: bundle, locale: locale) } ?? EpicMenuState.cancelled.label(bundle: bundle, locale: locale))
    case .active(let epic):
        (title, labels, prURL, issueURL) = (epic.title, epic.labels ?? [], epic.prUrl, epic.issueUrl)
        attention = epic.status == .needsHuman ? Attention(kind: epic.needsHumanKind) : nil
        if off == false, let line = goesOnLine(epic, now: now ?? Date().epochMilliseconds, bundle: bundle, locale: locale) {
            (state, status) = (.waiting, line)
            break
        }
        (state, status) = (epic.status == .running || epic.isWaiting) && off
            ? (.waiting, Copy.fleetOffStoppedAt(stage: runningLine(epic, bundle: bundle, locale: locale), bundle: bundle, locale: locale))
            : epic.status == .running
            ? (.running, Copy.epicsStatusRunning(line: runningLine(epic, bundle: bundle, locale: locale), bundle: bundle, locale: locale))
            : (.needsYou, Copy.epicsStatusNeedsAttention(line: interventionLine(epic, bundle: bundle, locale: locale), bundle: bundle, locale: locale))
    }
    prURL = prURL ?? reply?.pr?.url
    let number = reply?.pr?.number ?? prURL.flatMap { URL(string: $0)?.lastPathComponent }.flatMap(Int.init)
    return EpicHeader(
        title: title.flatMap { $0.isEmpty ? nil : $0 } ?? Copy.epicsTitleFallback(issue: String(issue), bundle: bundle, locale: locale),
        subtitle: "\(repo) · #\(issue)",
        repo: repo,
        issue: issue,
        labels: labels.filter { $0.hasPrefix("solve:") == false && $0.hasPrefix("carrier:") == false },
        prURL: prURL,
        prLabel: number.map { Copy.sidebarPr(number: String($0), bundle: bundle, locale: locale) },
        prNumber: number,
        issueURL: issueURL,
        state: state,
        attention: attention,
        status: status,
        reason: state == .needsYou && subject.quotaStop != nil ? subject.quotaStop?.shownNeedsHumanReason(bundle: bundle, locale: locale) : nil
    )
}

private extension EpicSubject {
    var quotaStop: PanelEpic? { if case .active(let epic) = self, epic.needsHumanKind == "usage_limit" { epic } else { nil } }
}

// MARK: tabs

public enum EpicTab: CaseIterable {
    case agentOutput, filesChanged

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .agentOutput: Copy.epicsTabAgentOutput(bundle: bundle, locale: locale)
        case .filesChanged: Copy.epicsTabFilesChanged(bundle: bundle, locale: locale)
        }
    }

    /// The tab's label: Files changed carries the count only when it is above zero.
    public func title(filesChanged: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        self == .filesChanged && filesChanged > 0 ? "\(title(bundle: bundle, locale: locale)) · \(filesChanged)" : title(bundle: bundle, locale: locale)
    }
}

/// How many files the epic changed: each path once, whatever number of sessions touched it.
public func filesChangedCount(_ reply: FilesReply?) -> Int {
    Set((reply?.sections ?? []).flatMap { $0.files.map(\.path) }).count
}
