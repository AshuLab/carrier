import Foundation

// The steps of a preparation, which the conversation draws as a group of its log (docs/adr/app/0098): each step the host recorded as a `step` event, with where it
// stands and a line in words. The group stays when the agent answers, folded, since the events stay with the session.

/// A row of the list: one step, as the last of its events left it.
public struct StepRow: Equatable, Identifiable {
    public enum Status: String { case running, done, failed }

    public let step: String
    public let status: Status
    /// What the step is doing or did, in words.
    public let line: String
    /// Why a failed step failed, in the host's words.
    public let reason: String?
    /// While a clone runs: the last line of git's own progress; while an action runs, the last line it wrote.
    public let progress: String?
    /// The name of the project's action this row is (the step is `action`), and the moment it runs at: each action is a row of its own.
    public var action: String?
    public var when: String?
    /// The row's own icon, beside its line: an action is a command.
    public var icon: AppIcon? { step == "action" ? .terminal : nil }
    /// Whether the row opens: only while it has a progress line or a reason. A finished step has nothing else, so it shows no chevron.
    public var openable: Bool { progress != nil || reason != nil }

    public var id: String { [step, when, action].compactMap { $0 }.joined(separator: ":") }
}

/// The rows the session's `step` events make, in the order the steps first appeared, also once the session is not being prepared any more (the
/// agent answered, and the stored steps are read as they are); a failed preparation keeps its list, with the reason on the step that failed. `progress` goes on the step that is running.
/// `restoring`: the session exists and its worktree folder is coming back, whose steps are the `worktree` one that opens a restore and the project's actions; the log also
/// holds the steps of the original preparation and of the agent's start, so only the `worktree` and `action` steps that end it are the restore's, from the latest `worktree`
/// one: restores one after another each begin with their own, and a restore that goes on after it stopped keeps the first try's, so its finished actions still show.
/// `ended`: nobody runs these steps now, so a step whose last event says it runs never finished and is a failed row (without a reason, the host gave none).
public func preparationSteps(
    _ events: [ChatEvent], progress: String? = nil, restoring: Bool = false, ended: Bool = false, bundle: Bundle? = nil, locale: Locale = .current
) -> [StepRow] {
    var events = events
    if restoring {
        let steps = events.filter { $0.kind == "step" }
        let run = steps.reversed().prefix { $0.step == "action" || $0.step == "worktree" }
        let first = run.first { $0.step == "worktree" }?.id ?? run.last?.id ?? Int.max
        events = events.filter { $0.id >= first }
    }
    var order: [StepRow] = []
    var latest: [String: (status: StepRow.Status, detail: String?)] = [:]
    for event in events where event.kind == "step" {
        guard let step = event.step, var status = event.status.flatMap(StepRow.Status.init(rawValue:)) else { continue }
        if ended, status == .running { status = .failed }
        let key = StepRow(step: step, status: status, line: "", reason: nil, progress: nil, action: event.action, when: event.when)
        if latest[key.id] == nil { order.append(key) }
        latest[key.id] = (status, event.shown(event.detail))
    }
    return order.compactMap { key in
        guard let now = latest[key.id] else { return nil }
        return StepRow(
            step: key.step, status: now.status, line: stepLine(key.step, now.status, action: key.action, bundle: bundle, locale: locale), reason: now.status == .failed ? now.detail : nil,
            progress: now.status == .running ? progress : nil, action: key.action, when: key.when
        )
    }
}

private func stepLine(_ step: String, _ status: StepRow.Status, action: String?, bundle: Bundle?, locale: Locale) -> String {
    let b = bundle, l = locale
    let words: (running: String, done: String, failed: String) = switch step {
    case "clone": (Copy.epicsStepCloneRunning(bundle: b, locale: l), Copy.epicsStepCloneDone(bundle: b, locale: l), Copy.epicsStepCloneFailed(bundle: b, locale: l))
    case "fetch": (Copy.epicsStepFetchRunning(bundle: b, locale: l), Copy.epicsStepFetchDone(bundle: b, locale: l), Copy.epicsStepFetchFailed(bundle: b, locale: l))
    case "project": (Copy.epicsStepProjectRunning(bundle: b, locale: l), Copy.epicsStepProjectDone(bundle: b, locale: l), Copy.epicsStepProjectFailed(bundle: b, locale: l))
    case "worktree": (Copy.epicsStepWorktreeRunning(bundle: b, locale: l), Copy.epicsStepWorktreeDone(bundle: b, locale: l), Copy.epicsStepWorktreeFailed(bundle: b, locale: l))
    case "restore": (Copy.epicsStepRestoreRunning(bundle: b, locale: l), Copy.epicsStepRestoreDone(bundle: b, locale: l), Copy.epicsStepRestoreFailed(bundle: b, locale: l))
    case "checkout": (Copy.epicsStepCheckoutRunning(bundle: b, locale: l), Copy.epicsStepCheckoutDone(bundle: b, locale: l), Copy.epicsStepCheckoutFailed(bundle: b, locale: l))
    case "action":
        if let action {
            (Copy.epicsStepActionRunning(name: action, bundle: b, locale: l), Copy.epicsStepActionDone(name: action, bundle: b, locale: l), Copy.epicsStepActionFailed(name: action, bundle: b, locale: l))
        } else {
            (Copy.epicsStepAnActionRunning(bundle: b, locale: l), Copy.epicsStepAnActionDone(bundle: b, locale: l), Copy.epicsStepAnActionFailed(bundle: b, locale: l))
        }
    case "agent": (Copy.epicsStepAgentRunning(bundle: b, locale: l), Copy.epicsStepAgentDone(bundle: b, locale: l), Copy.epicsStepAgentFailed(bundle: b, locale: l))
    case "message": (Copy.epicsStepMessageRunning(bundle: b, locale: l), Copy.epicsStepMessageDone(bundle: b, locale: l), Copy.epicsStepMessageFailed(bundle: b, locale: l))
    default: (Copy.epicsStepOtherRunning(step: step, bundle: b, locale: l), Copy.epicsStepOtherDone(step: step, bundle: b, locale: l), Copy.epicsStepOtherFailed(step: step, bundle: b, locale: l))
    }
    return switch status {
    case .running: words.running
    case .done: words.done
    case .failed: words.failed
    }
}

/// A step that waits for the agent and has not answered in this long is slow: the agent is busy, or not signed in.
public let stepSlowAfter: TimeInterval = 20
/// The time of the step that runs shows once it has run this long.
public let stepTimerAfter: TimeInterval = 5

/// Whether the step that runs has run long enough to show its time; a failed or finished step shows none.
public func stepTimerShown(_ status: StepRow.Status?, elapsed: TimeInterval) -> Bool { status == .running && elapsed >= stepTimerAfter }

/// Whether the step is the one that waits for the agent (`message`) and has waited long enough for the notice; a failed or finished step is not slow.
public func stepSlow(_ step: String, _ status: StepRow.Status?, elapsed: TimeInterval) -> Bool { step == "message" && status == .running && elapsed >= stepSlowAfter }

/// Whether the preparation failed: the host says so, or says nothing of it and a step failed. While the host says it runs (the steps go again after Try again) the step that failed
/// is the old one, which stays so until the first new event comes, and the preparation has not failed.
public func preparationFailed(_ steps: [StepRow], preparation: SessionRecord.Preparation?) -> Bool {
    preparation == .failed || (preparation == nil && steps.contains { $0.status == .failed })
}

/// Where the group of a preparation stands in the feed.
public enum PreparationGroupPlace: Equatable {
    /// Right under the row with this id.
    case after(String)
    /// At the top: the feed has no first message.
    case top
}

/// A run of the session's `step` events as one group of the log: the preparation the session started with, a fork's, or one restore of its worktree (docs/adr/app/0098).
public struct PreparationGroup: Equatable, Identifiable {
    public enum Kind: Equatable {
        /// The first preparation of a session, under its first message.
        case start
        /// A fork's: it has no first message, so the group is at the top.
        case fork
        /// The restore of a cleaned worktree, under the `user` event (its id) of the message that brought the folder back.
        case restore(after: Int?)
    }

    /// The id of the run's first event.
    public let id: Int
    public let kind: Kind
    public let steps: [StepRow]
    /// The host prepares the session now and this is the run it is on: the group is open, with Cancel or Try again. Any other is folded as "Prepared the session", unless it `stopped`.
    public let live: Bool
    /// The run is not the one the host is on and it did not finish: its last step failed, or was running when the host stopped or the person cancelled (such a step is a `failed` row here).
    /// It is drawn open as one that could not be prepared, never as prepared.
    public var stopped: Bool { live == false && steps.last.map { $0.status != .done } == true }
    /// How long the run took, from the times of its events (of its last attempt, when Try again ran it again); nil with one event.
    public let ms: Int?
}

/// The groups of the session's `step` events, oldest first. A run of steps ends when the agent answers, so the steps of a restore, which come after an answer, are a group of their own
/// even though they have the names of the first preparation's (`worktree`, `action`). The last run is the live one while `preparation` is set and no answer came after it.
/// `complete`: the events held start at the session's start; otherwise the first run may be cut (the host's steps come before the first message), and it is not drawn unless it is live.
/// `restoring` and `progress` are what the host said of the session now, and only the live run takes them.
public func preparationGroups(
    _ events: [ChatEvent], preparation: SessionRecord.Preparation?, progress: String? = nil, restoring: Bool = false, complete: Bool = true, bundle: Bundle? = nil, locale: Locale = .current
) -> [PreparationGroup] {
    var runs: [[ChatEvent]] = []
    var answered = false
    // the first message's step runs: an errored end of the turn is not an answer, the host fails the step right after it (`awaitingAnswer`)
    var waiting = false
    for event in events {
        if event.kind == "step" {
            if answered || runs.isEmpty { runs.append([]) }
            answered = false
            if event.step == "message" { waiting = event.status == "running" }
            runs[runs.count - 1].append(event)
        } else if event.parentCallId == nil, event.kind == "assistant" || (event.kind == "turn_end" && (event.outcome == "error" && waiting) == false) {
            answered = true
            waiting = false
        }
    }
    let fork = events.contains(where: isForkNotice)
    return runs.enumerated().compactMap { index, run in
        let live = preparation != nil && index == runs.count - 1 && answered == false
        let restore = index > 0 || (live && restoring)
        // a window that starts at the message that brought a folder back holds its restore as the first run: it has the restore's steps, which a first preparation cut at its message never has
        let cutRestore = index == 0 && complete == false && live == false && preparationSteps(run, restoring: true).isEmpty == false
        guard index > 0 || complete || live || cutRestore else { return nil }
        // a step still running when the host is not on this run never finished
        let steps = preparationSteps(run, progress: live ? progress : nil, restoring: restore || cutRestore, ended: live == false, bundle: bundle, locale: locale)
        guard steps.isEmpty == false, let first = run.first else { return nil }
        let kind: PreparationGroup.Kind = restore || cutRestore
            ? .restore(after: events.last { $0.kind == "user" && $0.parentCallId == nil && $0.id < first.id }?.id) : fork ? .fork : .start
        return PreparationGroup(id: first.id, kind: kind, steps: steps, live: live, ms: attemptMs(run))
    }
}

/// How long the last attempt of a run took: from its first event after the last step that failed (a failure that ends the run is the attempt's own, so the one before it counts),
/// to its last event. A run Try again went through does not count the time it waited for the person.
private func attemptMs(_ run: [ChatEvent]) -> Int? {
    let failed = run.indices.dropLast().last { run[$0].kind == "step" && run[$0].status == "failed" }
    let attempt = failed.map { run[($0 + 1)...] } ?? run[...]
    guard attempt.count > 1, let first = attempt.first, let last = attempt.last else { return nil }
    return last.at - first.at
}

/// Where the group stands in the feed (docs/adr/app/0098). The first preparation: under the first `user` row (the app's own `first-message` or the recorded event), whatever the ids
/// of its steps are (the host stores that event after the `clone`, `worktree` and `agent` steps), or at the top when the feed has none. A fork has no first message: always at the top.
/// The restore of a worktree follows the event order, since the message that brings the folder back is stored first: under that message's row.
public func preparationGroupPlace(of group: PreparationGroup, in rows: [FeedRow]) -> PreparationGroupPlace {
    let isUser = { (row: FeedRow) in if case .user = row { true } else { false } }
    let user: FeedRow?
    switch group.kind {
    case .fork: return .top
    case .start: user = rows.first(where: isUser)
    case .restore(let after): user = after.flatMap { id in rows.first { $0.id == "e\(id)" } } ?? rows.last(where: isUser)
    }
    return user.map { .after($0.id) } ?? .top
}

/// How far a clone is, from git's progress line ("Receiving objects:  63% (1234/1960)"); nil when the line has no percentage.
public func progressFraction(_ line: String?) -> Double? {
    guard let line, let range = line.range(of: #"\d{1,3}(?=%)"#, options: .regularExpression), let percent = Double(line[range]), percent <= 100 else { return nil }
    return percent / 100
}
