import Foundation

// Fleet's block of controls, the same in every state, the steps of a start and what was left halfway while it is off.

public enum FleetButton: Equatable, Sendable {
    case checkNow, pause, resume, stop, start, retry, cancel, settings, stopNow, keepRunning
}

public struct FleetControl: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case running, idle, paused, stopping, starting, failed, stopped, problem, connecting }

    public var kind: Kind
    public var title: String
    public var line: String
    public var buttons: [FleetButton]
    /// Start is drawn but off while something is missing.
    public var canStart = true
}

/// `failure` is why the last start did not come up; `kept` is the snapshot drawn while the engine is off; `missing` is the sentence of what keeps it from starting.
public func fleetControl(
    _ fleet: FleetState, connection: ConnectionState?, starting: Bool, failure: String? = nil, kept: PanelSnapshot? = nil, missing: String? = nil,
    bundle: Bundle? = nil, locale: Locale = .current
) -> FleetControl {
    if case .running(let snapshot)? = connection {
        // the engine answers, whatever its file says by now
        if snapshot.isStopping {
            return FleetControl(
                kind: .stopping, title: Copy.fleetControlStopping(bundle: bundle, locale: locale),
                line: Copy.fleetControlStoppingLine(count: snapshot.agentsAtWork, bundle: bundle, locale: locale), buttons: [.stopNow, .keepRunning])
        }
        let card = carrierCardState(connection)
        let title = card.title(bundle: bundle, locale: locale)
        let (busy, total) = (snapshot.slots.busy, snapshot.slots.total)
        let kind: FleetControl.Kind = switch card.kind {
        case .paused: .paused
        case .problem: .problem
        case .running: .running
        default: .idle
        }
        var line: [String] = []
        if let problem = snapshot.problem {
            line.append(problem)
        } else if snapshot.paused {
            line.append(busy > 0 ? Copy.fleetControlPausedBusy(busy: busy, bundle: bundle, locale: locale) : Copy.fleetControlPaused(bundle: bundle, locale: locale))
        } else {
            line.append(
                busy == 0 ? Copy.fleetControlIdle(total: total, bundle: bundle, locale: locale)
                    : busy < total ? Copy.fleetControlWorking(busy: busy, free: total - busy, bundle: bundle, locale: locale)
                    : Copy.fleetControlFull(busy: busy, bundle: bundle, locale: locale))
            if let next = snapshot.nextCheckAt, next > snapshot.now {
                line.append(Copy.fleetControlNextCheck(duration: formatDuration(next - snapshot.now), bundle: bundle, locale: locale))
            }
        }
        return FleetControl(kind: kind, title: title, line: line.joined(separator: " "), buttons: snapshot.paused ? [.stop, .resume] : [.checkNow, .pause, .stop])
    }
    let title = fleet.card(connection).title(bundle: bundle, locale: locale)
    if starting {
        return FleetControl(kind: .starting, title: Copy.fleetControlStarting(bundle: bundle, locale: locale), line: Copy.fleetControlStartingLine(bundle: bundle, locale: locale), buttons: [.cancel])
    }
    switch connection {
    case nil:
        return FleetControl(kind: .connecting, title: title, line: Copy.lifecycleLooking(bundle: bundle, locale: locale), buttons: [])
    case .incompatible(let update)?:
        return FleetControl(kind: .problem, title: title, line: update ?? Copy.lifecycleVersionsDiffer(bundle: bundle, locale: locale), buttons: [])
    default: break
    }
    let ready = fleet.canStart
    if let failure {
        return FleetControl(
            kind: .failed, title: Copy.fleetControlFailed(bundle: bundle, locale: locale),
            line: ready ? Copy.fleetControlFailedLine(reason: failure, bundle: bundle, locale: locale) : missing ?? Copy.lifecycleStoppedHint(bundle: bundle, locale: locale),
            buttons: ready ? [.retry] : [.settings, .retry], canStart: ready)
    }
    if ready == false {
        return FleetControl(kind: .stopped, title: title, line: missing ?? Copy.lifecycleStoppedHint(bundle: bundle, locale: locale), buttons: [.settings, .start], canStart: false)
    }
    let halfway = kept.map { $0.epics.filter { $0.status == .running }.count } ?? 0
    let line = kept.map { snapshot in
        halfway > 0 ? Copy.fleetControlResumes(count: halfway, repos: snapshot.repos, bundle: bundle, locale: locale) : Copy.fleetControlLooks(repos: snapshot.repos, bundle: bundle, locale: locale)
    } ?? Copy.lifecycleStoppedHint(bundle: bundle, locale: locale)
    return FleetControl(kind: .stopped, title: title, line: line, buttons: [.start])
}

/// The play or pause beside Fleet in the sidebar: the block's own, and only while the block offers it.
public func fleetRowButton(_ control: FleetControl) -> FleetButton? {
    control.canStart ? control.buttons.first { [.pause, .resume, .start, .retry].contains($0) } : nil
}

/// The word beside Fleet in the sidebar: the block's while a start is under way or failed.
public func fleetRowBadge(_ fleet: FleetState, connection: ConnectionState?, starting: Bool, failure: String?, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let control = fleetControl(fleet, connection: connection, starting: starting, failure: failure, bundle: bundle, locale: locale)
    return control.kind == .starting || control.kind == .failed ? control.title : fleet.badge(connection, bundle: bundle, locale: locale)
}

/// The Fleet home's subtitle while no engine answers: the repositories of its file.
public func fleetOffSubtitle(_ config: FleetConfig, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    guard case .set(let file) = config else { return "" }
    return Copy.epicsRepos(count: file.repos.count, bundle: bundle, locale: locale)
}

/// The log's end under the steps of a failed start; nil when the failed step already says all of it.
public func fleetStartLog(_ failure: LaunchFailure?) -> String? {
    failure.flatMap { $0.tail.split(separator: "\n").count > 1 ? $0.tail : nil }
}

/// The steps of a start the app can see. With a failure, the log's end says which: none means the app refused before it ran anything.
public func fleetStartSteps(_ failure: LaunchFailure?, kept: PanelSnapshot?, bundle: Bundle? = nil, locale: Locale = .current) -> [StartStep] {
    let refused = failure?.tail.isEmpty == true
    let why = failure.map { failure in
        let last = failure.tail.split(separator: "\n").last.map(String.init) ?? failure.reason
        return "\(last) · \(Copy.fleetStepFix(bundle: bundle, locale: locale))"
    }
    let after = Copy.fleetStepAfter(bundle: bundle, locale: locale)
    var steps = [
        StartStep(
            title: Copy.fleetStepPrograms(bundle: bundle, locale: locale), state: refused ? .error : .done, detail: refused ? why : Copy.fleetStepReady(bundle: bundle, locale: locale)),
        StartStep(
            title: Copy.fleetStepEngine(bundle: bundle, locale: locale), state: failure == nil ? .current : refused ? .waiting : .error,
            detail: failure == nil ? Copy.fleetStepWaiting(bundle: bundle, locale: locale) : refused ? after : why),
    ]
    if kept?.epics.contains(where: { $0.status == .running }) == true {
        steps.append(StartStep(title: Copy.fleetStepResume(bundle: bundle, locale: locale), state: .waiting, detail: after))
    }
    steps.append(StartStep(title: Copy.fleetStepSearch(bundle: bundle, locale: locale), state: .waiting, detail: after))
    return steps
}

public struct HalfwayRow: Equatable, Sendable {
    public var selection: Selection
    public var title: String
    public var line: String
}

/// The epics that were running when the engine went off.
public func leftHalfway(_ snapshot: PanelSnapshot, bundle: Bundle? = nil, locale: Locale = .current) -> [HalfwayRow] {
    snapshot.epics.filter { $0.status == .running || $0.isWaiting }.map { epic in
        HalfwayRow(
            selection: .epic(repo: epic.repo, issue: epic.issue), title: epicHeader(.active(epic), bundle: bundle, locale: locale).title,
            line: Copy.fleetOffStoppedAt(stage: runningLine(epic, bundle: bundle, locale: locale), bundle: bundle, locale: locale))
    }
}
