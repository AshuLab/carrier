import Foundation

// The epic timeline as plain values (docs/specs/fleet-timeline-and-answers.md, story 10), from what the app already has: the snapshot,
// the `sessions` reply and the `epic` reply. Steps are oldest first; the view draws them from the bottom up.

public func epicTimeline(
    _ subject: EpicSubject, sessions: SessionsReply?, reply: EpicReply?, live: [PanelSnapshot.Session] = [], slots: PanelSnapshot.Slots? = nil,
    roles: RoleIdentities = .none, answers: [EpicReply.Answer] = [], answering: Bool = false, choosing: Bool = false, answered: Bool = false, note: String? = nil, off: Bool = false, stopping: Bool = false, now: Int, time: TimeFormat = .stored(), bundle: Bundle? = nil, locale: Locale = .current
) -> [TimelineStep] {
    TimelineBuilder(
        subject: subject, history: (sessions?.sessions ?? []).reversed(), reply: reply, live: live, slots: slots, roles: roles, answers: answers, answering: answering, choosing: choosing, answered: answered, note: note, off: off, stopping: stopping, now: now, time: time, bundle: bundle, locale: locale
    ).steps()
}

/// The step an epic is in, as far as the snapshot says; `last`: the one before it, whose number a review has when the snapshot gives none.
func timelineKind(of epic: PanelEpic, after last: TimelineStep.Kind? = nil) -> TimelineStep.Kind {
    if epic.preparing == "triage" { return .triage }
    if epic.preparing == "refine" { return .refine }
    if epic.lead == true { return .final }
    switch epic.stage {
    case .ship?, nil: return .build
    case .review?, .fix?:
        if let round = epic.round { return .review(round) }
        if case .review(let round)? = last { return .review(round) }
        return .review(1)
    }
}

/// The steps an epic has left after one, in order; a review with no number yet is 0. `again`: another review looks at what this one asked for.
func timelineKinds(after kind: TimelineStep.Kind, lead: Bool, again: Bool) -> [TimelineStep.Kind] {
    let end: [TimelineStep.Kind] = (lead ? [.final] : []) + [.ready]
    return switch kind {
    case .triage, .refine: [.build, .review(0)] + end
    case .build: [.review(0)] + end
    case .review(let number): (again ? [.review(number + 1)] : []) + end
    default: [.ready]
    }
}

struct TimelineBuilder {
    let subject: EpicSubject
    /// Oldest first.
    let history: [SessionsReply.Session]
    let reply: EpicReply?
    let live: [PanelSnapshot.Session]
    let slots: PanelSnapshot.Slots?
    let roles: RoleIdentities
    let answers: [EpicReply.Answer]
    /// The box to answer is there.
    let answering: Bool
    /// The quota piece is there.
    var choosing = false
    /// The stop has its answer, and the snapshot does not say the epic runs again yet.
    let answered: Bool
    var note: String?
    let off: Bool
    /// Fleet stops when the agents finish: no step after this one is promised.
    let stopping: Bool
    let now: Int
    let time: TimeFormat
    let bundle: Bundle?
    let locale: Locale

    struct Group {
        var kind: TimelineStep.Kind
        var sessions: [SessionsReply.Session] = []
    }

    var epic: PanelEpic? { if case .active(let epic) = subject { epic } else { nil } }
    private var maxReviews: Int { epic?.maxReviews ?? 0 }
    private var hasLead: Bool { reply?.lead != nil || epic?.lead == true }

    func steps() -> [TimelineStep] {
        if case .queued(_, let position) = subject { return queued(position) }
        var groups = grouped(history)
        var current: Int?
        if let epic {
            let kind = timelineKind(of: epic, after: groups.last?.kind)
            let matches = groups.last.map { $0.kind == kind || ($0.kind == .final && epic.stage == .fix) } ?? false
            if matches == false { groups.append(Group(kind: kind)) }
            current = groups.count - 1
        }
        var steps = groups.enumerated().map { index, group in
            index == current ? currentStep(group, id: index) : doneStep(group, id: index, next: index + 1 < groups.count ? groups[index + 1].kind : nil)
        }
        for answer in answers { place(answer, in: &steps, groups) }
        switch subject {
        case .queued: break
        case .active(let epic): steps += toCome(after: groups.last!, stopped: epic.needsYou && choosing == false && answered == false, from: steps.count)
        case .finished(let done): steps += ready(done, after: steps, from: steps.count)
        case .ended(let ended): steps.append(end(ended, id: steps.count))
        }
        return steps
    }

    /// An answer goes to the step of the last session that had started when it was given, above that agent; with no sessions, to the step of its stage.
    private func place(_ answer: EpicReply.Answer, in steps: inout [TimelineStep], _ groups: [Group]) {
        let asked = history.last { $0.startedAt <= answer.at }
        let kind: TimelineStep.Kind = switch answer.stage {
        case "triage": .triage
        case "refine": .refine
        case "review", "fix": .review(answer.round ?? 1)
        case "lead": .final
        default: .build
        }
        let index = asked.flatMap { asked in groups.firstIndex { $0.sessions.contains { $0.executionId == asked.executionId } } }
            ?? groups.lastIndex { $0.kind == kind }
        guard let index else { return }
        // `more` with words or files may be a decision written with no side picked: the line claims no choice then
        let written = answer.text != nil || answer.files.isEmpty == false
        let side = answer.side.map {
            let side: Copy.EpicsAnswerSide = switch $0 {
            case "author": .author
            case "reviewer": .reviewer
            case "more": written ? .other : .more
            default: .other
            }
            return Copy.epicsAnswerSide(side: side, bundle: bundle, locale: locale)
        }
        steps[index].answers.append(TimelineAnswer(at: answer.at, text: answer.text, option: answer.option, files: answer.files, side: side, above: asked?.executionId))
    }

    // MARK: grouping

    /// Sessions of one step are contiguous; a review and the fixes it asked for are one.
    func grouped(_ sessions: [SessionsReply.Session]) -> [Group] {
        var groups: [Group] = []
        for session in sessions {
            let kind: TimelineStep.Kind = switch session.stage {
            case "triage": .triage
            case "refine": .refine
            case "review": .review(session.round ?? 1)
            case "fix": fixKind(session, after: groups.last?.kind)
            case "lead": .final
            default: .build
            }
            if groups.last?.kind == kind { groups[groups.count - 1].sessions.append(session) } else { groups.append(Group(kind: kind, sessions: [session])) }
        }
        return groups
    }

    private func fixKind(_ session: SessionsReply.Session, after last: TimelineStep.Kind?) -> TimelineStep.Kind {
        switch last {
        case .review?, .final?: last!
        default: .review(session.round ?? 1)
        }
    }

    // MARK: steps

    func noun(_ kind: TimelineStep.Kind) -> String {
        if case .review(let number) = kind { return Copy.epicsTimelineReview(number: number, bundle: bundle, locale: locale) }
        let noun: Copy.EpicsTimelineNoun = switch kind {
        case .queued: .queued
        case .triage: .triage
        case .refine: .refine
        case .build: .build
        case .final: .final
        case .ready: .ready
        case .merged: .merged
        case .cancelled, .review: .other
        }
        return Copy.epicsTimelineNoun(kind: noun, bundle: bundle, locale: locale)
    }

    /// Time worked: the sessions' own spans, the parallel ones once, the hours stopped or waiting left out. `now` ends the ones still running.
    private func worked(_ sessions: [SessionsReply.Session], now: Int? = nil) -> String? {
        let spans = sessions.compactMap { session in
            (session.finishedAt ?? (session.status == "running" ? now : nil)).map { (start: session.startedAt, end: $0) }
        }.sorted { $0.start < $1.start }
        guard spans.isEmpty == false else { return nil }
        var total = 0
        var reached = Int.min
        for span in spans {
            total += max(0, span.end - max(span.start, reached))
            reached = max(reached, span.end)
        }
        return formatDuration(total)
    }

    private func currentStep(_ group: Group, id: Int) -> TimelineStep {
        let epic = epic!
        let stopped = epic.needsYou && answered == false
        let halted = stopped || off || epic.isWaiting
        let agents = agents(group, stopped: epic.status == .needsHuman)
        var title = noun(group.kind)
        var detail: [String] = []
        if case .review(let number) = group.kind {
            let max = max(maxReviews, number)
            if halted {
                title = Copy.epicsTimelineReviewTitleOf(number: number, max: max, bundle: bundle, locale: locale)
            } else {
                detail.append(Copy.epicsTimelineReviewOf(number: number, max: max, bundle: bundle, locale: locale))
            }
        }
        if halted == false {
            let fixing = group.sessions.contains { $0.status == "running" && $0.stage == "fix" }
            let verb: Copy.EpicsTimelineVerb? = switch group.kind {
            case .triage: .triage
            case .refine: .refine
            case .build: .build
            case .review: fixing || epic.stage == .fix ? .fix : .other
            default: nil
            }
            if let verb { title = Copy.epicsTimelineVerb(kind: verb, bundle: bundle, locale: locale) }
        }
        // a step the engine has just entered has no session yet: its time is the stage's
        let time = off && stopped == false ? nil
            : group.sessions.isEmpty ? (stopped || epic.isWaiting ? nil : formatDuration(max(0, now - epic.stageSince))) : worked(group.sessions, now: stopped || epic.isWaiting ? nil : now)
        detail += [time].compactMap { $0 }
        return TimelineStep(
            id: id, kind: group.kind, state: stopped ? .stopped(Attention(kind: epic.needsHumanKind)) : off ? .halfway : epic.isWaiting ? .waiting : .current, title: title,
            detail: detail.isEmpty ? nil : detail.joined(separator: " · "), note: note, agents: agents
        )
    }

    private func doneStep(_ group: Group, id: Int, next: TimelineStep.Kind?) -> TimelineStep {
        let line: String? = switch group.kind {
        case .build:
            reply.flatMap { $0.slices.isEmpty ? nil : Copy.epicsTimelineSlices(count: $0.slices.count, bundle: bundle, locale: locale) }
        case .triage:
            next == .refine ? Copy.epicsTimelineShaping(bundle: bundle, locale: locale) : next == .build ? Copy.epicsTimelineContained(bundle: bundle, locale: locale) : nil
        case .review, .final: reviewLine(group)
        default: nil
        }
        return TimelineStep(id: id, kind: group.kind, state: .done, title: noun(group.kind), line: line, time: worked(group.sessions), agents: agents(group, stopped: false))
    }

    private func reviewLine(_ group: Group) -> String? {
        let outcomes = standing(group).compactMap { $0.result?.outcome }
        let count = changes(group, slot: nil)
        if group.kind != .final, group.sessions.contains(where: { $0.stage == "fix" && $0.result?.outcome == "completed" }) {
            if outcomes.contains("changes_requested"), count > 0 { return Copy.epicsTimelineChangesFixed(count: count, bundle: bundle, locale: locale) }
            let attended = attended(group)
            if attended > 0 { return Copy.epicsTimelineApprovedSuggestions(count: attended, bundle: bundle, locale: locale) }
        }
        if outcomes.contains("changes_requested") {
            return count > 0 ? Copy.epicsTimelineChanges(count: count, bundle: bundle, locale: locale) : Copy.epicsTimelineChangesAsked(bundle: bundle, locale: locale)
        }
        return outcomes.contains("completed") ? Copy.epicsTimelineApproved(bundle: bundle, locale: locale) : nil
    }

    // MARK: to come

    private func coming(_ kind: TimelineStep.Kind, id: Int) -> TimelineStep {
        let line: String? = switch kind {
        case .review: Copy.epicsTimelineReviewerLooks(bundle: bundle, locale: locale)
        case .final: Copy.epicsTimelineLeadLooks(bundle: bundle, locale: locale)
        case .ready: Copy.epicsTimelineYouTest(bundle: bundle, locale: locale)
        default: nil
        }
        // a review to come has no number yet, unless it is the one after a fix
        let title = if case .review(0) = kind { Copy.epicsTimelineNoun(kind: .review, bundle: bundle, locale: locale) } else { noun(kind) }
        return TimelineStep(id: id, kind: kind, state: .toCome, title: title, line: line)
    }

    private func toCome(after group: Group, stopped: Bool, from: Int) -> [TimelineStep] {
        var again = false
        var then: String
        switch group.kind {
        case .triage:
            then = Copy.epicsTimelineThenTriaged(bundle: bundle, locale: locale)
        case .refine:
            then = Copy.epicsTimelineThenRefined(bundle: bundle, locale: locale)
        case .build:
            then = epic?.slices.flatMap { $0.total > 1 ? Copy.epicsTimelineThenSlices(count: $0.total, bundle: bundle, locale: locale) : nil }
                ?? Copy.epicsTimelineThenBuilt(bundle: bundle, locale: locale)
        case .review(let number):
            let fixing = group.sessions.contains { $0.status == "running" && $0.stage == "fix" } || epic?.stage == .fix
            let asked = standing(group).contains { $0.result?.outcome == "changes_requested" }
            if fixing, asked, number < maxReviews {
                again = true
                then = Copy.epicsTimelineThenFixed(bundle: bundle, locale: locale)
            } else if fixing {
                then = hasLead ? Copy.epicsTimelineThenFinal(bundle: bundle, locale: locale) : Copy.epicsTimelineThenReady(bundle: bundle, locale: locale)
            } else {
                then = afterReview(number, reviewers: Set(group.sessions.filter { $0.stage == "review" }.map { $0.reviewer ?? "" }).count)
            }
        default:
            then = Copy.epicsTimelineThenLead(bundle: bundle, locale: locale)
        }
        if stopped {
            let disputed = ["review_limit", "lead_limit"].contains(epic?.needsHumanKind)
            then = answering
                ? Copy.epicsAnswerThen(stage: disputed ? .decision : group.kind == .triage || group.kind == .refine ? .triage : group.kind == .build ? .build : .other, bundle: bundle, locale: locale)
                : Copy.epicsTimelineThenResume(bundle: bundle, locale: locale)
        }
        // a stopped epic with no box keeps its sentence: its notice already says Fleet is stopping
        if stopping, stopped == false || answering {
            then = stopped ? Copy.fleetStoppingAnswer(bundle: bundle, locale: locale) : Copy.fleetStoppingStep(bundle: bundle, locale: locale)
        }
        if off, stopped { then = Copy.fleetOffNeedsYou(bundle: bundle, locale: locale) }
        var steps = timelineKinds(after: group.kind, lead: hasLead, again: again).enumerated().map { coming($0.element, id: from + $0.offset) }
        steps[0].line = then
        return steps
    }

    private func afterReview(_ number: Int, reviewers: Int) -> String {
        let several = reviewers > 1
        let approved: Copy.EpicsTimelineThenApproved = hasLead ? (several ? .finalAll : .other) : (several ? .readyAll : .readyOne)
        let changes = number >= maxReviews
            ? Copy.epicsTimelineThenLimit(bundle: bundle, locale: locale)
            : several
                ? Copy.epicsTimelineThenAnyChanges(number: number + 1, max: maxReviews, bundle: bundle, locale: locale)
                : Copy.epicsTimelineThenChanges(number: number + 1, max: maxReviews, bundle: bundle, locale: locale)
        return Copy.epicsTimelineThenApproved(kind: approved, bundle: bundle, locale: locale) + " " + changes
    }

    // MARK: queued, ready and ended

    private func queued(_ position: Int) -> [TimelineStep] {
        let line = stopping ? Copy.fleetStoppingRoom(bundle: bundle, locale: locale) : slots.map { slots in
            slots.busy < slots.total
                ? Copy.epicsTimelineQueuedRoom(busy: slots.busy, total: slots.total, bundle: bundle, locale: locale)
                : Copy.epicsTimelineQueuedFull(busy: slots.busy, total: slots.total, bundle: bundle, locale: locale)
        }
        let first = TimelineStep(id: 0, kind: .queued, state: .queued, title: noun(.queued), detail: queuePlaceLine(position, bundle: bundle, locale: locale), line: line)
        // whether it has a lead is not known until it starts
        return [first] + [.build, .review(0), .ready].enumerated().map { coming($0.element, id: $0.offset + 1) }
    }

    private func ready(_ done: PanelSnapshot.DoneEpic, after steps: [TimelineStep], from: Int) -> [TimelineStep] {
        var parts: [String] = []
        if let slices = reply?.slices.count, slices > 0 { parts.append(Copy.epicsTimelineSlices(count: slices, bundle: bundle, locale: locale)) }
        let reviews = steps.filter { if case .review = $0.kind { true } else { false } }.count
        if reviews > 0 { parts.append(Copy.epicsTimelineReviews(count: reviews, bundle: bundle, locale: locale)) }
        if let checks = reply?.pr?.checks, checks.failing == 0, checks.pending == 0 { parts.append(Copy.sessionCiPassed(bundle: bundle, locale: locale)) }
        if let worked = worked(history) { parts.append(Copy.epicsTimelineIn(duration: worked, bundle: bundle, locale: locale)) }
        var line = parts.isEmpty ? nil : parts.joined(separator: ", ") + "."
        if let left = done.unansweredObservations?.count ?? reply?.unansweredObservations?.count, left > 0 {
            line = [line, Copy.epicsTimelineUnanswered(count: left, bundle: bundle, locale: locale)].compactMap { $0 }.joined(separator: " ")
        }
        let ready = TimelineStep(
            id: from, kind: .ready, state: .ready, title: noun(.ready), detail: done.finishedAt.map { agoLine($0, now: now, time: time, bundle: bundle, locale: locale) }, line: line
        )
        var merged = coming(.merged, id: from + 1)
        merged.line = Copy.epicsTimelineThenMerged(bundle: bundle, locale: locale)
        return [ready, merged]
    }

    private func end(_ epic: PanelSnapshot.FinishedEpic, id: Int) -> TimelineStep {
        let merged = epic.status == .merged
        let kind: TimelineStep.Kind = merged ? .merged : .cancelled
        let line = merged
            ? worked(history).map { Copy.epicsTimelineWork(duration: $0, bundle: bundle, locale: locale) }
            : epic.cancelReason.flatMap { $0.isEmpty ? nil : $0 }
        return TimelineStep(
            id: id, kind: kind, state: merged ? .done : .cancelled, title: noun(kind), line: line,
            time: agoLine(epic.finishedAt, now: now, time: time, bundle: bundle, locale: locale)
        )
    }
}
