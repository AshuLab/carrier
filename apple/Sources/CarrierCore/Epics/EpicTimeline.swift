import Foundation

// The epic timeline as plain values (docs/specs/fleet-timeline-and-answers.md, story 10), from what the app already has: the snapshot,
// the `sessions` reply and the `epic` reply. Steps are oldest first; the view draws them from the bottom up.

public func epicTimeline(
    _ subject: EpicSubject, sessions: SessionsReply?, reply: EpicReply?, live: [PanelSnapshot.Session] = [], slots: PanelSnapshot.Slots? = nil,
    roles: RoleIdentities = .none, off: Bool = false, now: Int, time: TimeFormat = .stored(), bundle: Bundle? = nil, locale: Locale = .current
) -> [TimelineStep] {
    TimelineBuilder(subject: subject, reply: reply, live: live, slots: slots, roles: roles, off: off, now: now, time: time, bundle: bundle, locale: locale)
        .steps((sessions?.sessions ?? []).reversed())
}

private struct TimelineBuilder {
    let subject: EpicSubject
    let reply: EpicReply?
    let live: [PanelSnapshot.Session]
    let slots: PanelSnapshot.Slots?
    let roles: RoleIdentities
    let off: Bool
    let now: Int
    let time: TimeFormat
    let bundle: Bundle?
    let locale: Locale

    private struct Group {
        var kind: TimelineStep.Kind
        var sessions: [SessionsReply.Session] = []
    }

    private var epic: PanelEpic? { if case .active(let epic) = subject { epic } else { nil } }
    private var maxReviews: Int { epic?.maxReviews ?? 0 }
    private var hasLead: Bool { reply?.lead != nil || epic?.lead == true }

    func steps(_ oldestFirst: [SessionsReply.Session]) -> [TimelineStep] {
        if case .queued(_, let position) = subject { return queued(position) }
        var groups = grouped(oldestFirst)
        var current: Int?
        if let epic {
            let kind = currentKind(epic, groups)
            let matches = groups.last.map { $0.kind == kind || ($0.kind == .final && epic.stage == .fix) } ?? false
            if matches == false { groups.append(Group(kind: kind)) }
            current = groups.count - 1
        }
        var steps = groups.enumerated().map { index, group in
            index == current ? currentStep(group, id: index) : doneStep(group, id: index, next: index + 1 < groups.count ? groups[index + 1].kind : nil)
        }
        switch subject {
        case .queued: break
        case .active(let epic): steps += toCome(after: groups.last!, stopped: epic.status == .needsHuman, from: steps.count)
        case .finished(let done): steps += ready(done, after: steps, from: steps.count)
        case .ended(let ended): steps.append(end(ended, groups: groups, id: steps.count))
        }
        return steps
    }

    // MARK: grouping

    /// Sessions of one step are contiguous; a review and the fixes it asked for are one.
    private func grouped(_ sessions: [SessionsReply.Session]) -> [Group] {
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

    private func currentKind(_ epic: PanelEpic, _ groups: [Group]) -> TimelineStep.Kind {
        if epic.preparing == "triage" { return .triage }
        if epic.preparing == "refine" { return .refine }
        if epic.lead == true { return .final }
        switch epic.stage {
        case .ship?, nil: return .build
        case .review?, .fix?:
            if let round = epic.round { return .review(round) }
            if case .review(let round)? = groups.last?.kind { return .review(round) }
            return .review(1)
        }
    }

    // MARK: agents

    private func agents(_ group: Group, stopped: Bool) -> [TimelineAgent] {
        var lost: [String: Int] = [:]
        var made = group.sessions.enumerated().map { index, session in
            let slot = "\(session.stage) \(session.reviewer ?? "")"
            let before = lost[slot, default: 0]
            if session.status != "running", session.status != "finished" { lost[slot] = before + 1 }
            return agent(session, in: group, attempt: before + 1, asking: stopped && index == group.sessions.count - 1)
        }
        made.reverse()
        return made.filter(\.working).reversed() + made.filter { $0.working == false }
    }

    private func agent(_ session: SessionsReply.Session, in group: Group, attempt: Int, asking: Bool) -> TimelineAgent {
        // a session the engine left marked as running in an epic that is stopped is not working
        let working = session.status == "running" && epic?.status == .running && off == false
        let cut = session.status == "running" && epic?.status == .running && off
        let identity = roles.identity(profile: session.profile, role: session.role, model: session.agent.model)
        var made = TimelineAgent(
            id: session.executionId, role: role(session), harness: session.agent.harness, account: session.agent.provider.flatMap { $0.isEmpty ? nil : $0 },
            model: TurnSummary(model: session.agent.model.isEmpty ? nil : session.agent.model).shortModel, effort: identity.effort, identity: identity.profile, working: working,
            attempt: attempt > 1 ? Copy.epicsTimelineAttempt(kind: attempt == 2 ? .second : attempt == 3 ? .third : .other, bundle: bundle, locale: locale) : nil
        )
        if working {
            made.says = sentence(session, in: group)
            made.action = live.first { $0.executionId == session.executionId }?.last.map(action)
        } else if cut {
            made.says = Copy.fleetOffGoesOn(bundle: bundle, locale: locale)
            made.badge = .init(text: Copy.fleetOffCut(bundle: bundle, locale: locale), tone: .neutral)
            made.time = formatDuration(max(0, now - session.startedAt))
        } else {
            let result = session.result
            made.says = result.map { $0.outcome == "needs_human" ? $0.reason ?? $0.summary : $0.summary } ?? session.failure.map { $0.detail.isEmpty ? $0.kind : $0.detail }
            made.badge = badge(session, in: group, asking: asking)
            made.time = session.finishedAt.map { formatDuration($0 - session.startedAt) }
        }
        return made
    }

    private func role(_ session: SessionsReply.Session) -> String {
        switch session.stage {
        case "triage", "refine": return Copy.epicsTimelineNoun(kind: .triage, bundle: bundle, locale: locale)
        case "lead": return Copy.epicsTimelineLeadReviewer(bundle: bundle, locale: locale)
        case "review":
            guard let slot = session.reviewer, slot != "reviewer" else { return Copy.sessionRoleReview(bundle: bundle, locale: locale) }
            return capitalizingFirst(slot.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " "))
        default: return Copy.sessionRoleShip(bundle: bundle, locale: locale)
        }
    }

    private func sentence(_ session: SessionsReply.Session, in group: Group) -> String {
        switch session.stage {
        case "triage": return Copy.epicsTimelineDeciding(bundle: bundle, locale: locale)
        case "refine": return Copy.epicsTimelineSettling(bundle: bundle, locale: locale)
        case "fix": return Copy.epicsTimelineFixing(count: changes(group, slot: nil), bundle: bundle, locale: locale)
        case "lead": return Copy.epicsTimelineLookingWhole(bundle: bundle, locale: locale)
        case "review":
            if case .review(let round) = group.kind, round > 1 {
                return Copy.epicsTimelineCheckingFixes(count: changes(Group(kind: .review(round - 1)), slot: session.reviewer ?? "reviewer"), bundle: bundle, locale: locale)
            }
            return Copy.epicsTimelineLooking(bundle: bundle, locale: locale)
        default:
            if let slices = epic?.slices, slices.total > 0 { return Copy.epicsTimelineBuildingSlices(done: slices.done, total: slices.total, bundle: bundle, locale: locale) }
            return Copy.epicsTimelineMaking(bundle: bundle, locale: locale)
        }
    }

    private func badge(_ session: SessionsReply.Session, in group: Group, asking: Bool) -> TimelineAgent.Badge? {
        if session.failure != nil || (session.result == nil && session.status != "finished" && session.status != "running") {
            return .init(text: Copy.epicsTimelineFailed(bundle: bundle, locale: locale), tone: .bad)
        }
        switch session.result?.outcome {
        case "needs_human":
            return .init(text: asking ? Copy.epicsTimelineWaitingForYou(bundle: bundle, locale: locale) : Copy.epicsTimelineAsked(bundle: bundle, locale: locale), tone: asking ? .warning : .neutral)
        case "changes_requested":
            let count = changes(group, slot: session.reviewer)
            return .init(text: count > 0 ? Copy.epicsTimelineChanges(count: count, bundle: bundle, locale: locale) : Copy.epicsTimelineChangesAsked(bundle: bundle, locale: locale), tone: .warning)
        case "completed":
            if session.stage == "review" || session.stage == "lead" { return .init(text: Copy.epicsTimelineApproved(bundle: bundle, locale: locale), tone: .good) }
            return session.result?.verification.map { .init(text: ciVerdictText($0.ci, bundle: bundle, locale: locale), tone: .good) }
        default: return nil
        }
    }

    /// The blockers a review step was left with: of one reviewer's slot, or of all of them. 0 when the engine has not said.
    private func changes(_ group: Group, slot: String?) -> Int {
        guard case .review(let number) = group.kind, let round = reply?.rounds.last(where: { $0.round == number }) else { return 0 }
        func open(_ blockers: [EpicReply.Blocker]) -> Int { blockers.filter { $0.mark != "fixed" }.count }
        let others = round.otherReviewers ?? []
        if let slot, slot != "reviewer" { return others.first { $0.slot == slot }.map { open($0.blockers) } ?? 0 }
        return open(round.blockers) + (slot == nil ? others.reduce(0) { $0 + open($1.blockers) } : 0)
    }

    private func action(_ last: PanelSnapshot.Session.Last) -> TimelineAgent.Action {
        let ms = max(0, now - last.at)
        guard last.kind == "tool_start" || last.kind == "tool_end" else { return .init(chip: nil, text: last.text, ms: ms) }
        let parts = last.text.split(separator: " ", maxSplits: 1).map(String.init)
        let chip: KindChip? = switch ToolKind(tool: parts.first) {
        case .read: .read
        case .search: .search
        case .edit: .edit
        case .shell: .shell
        case .mcp(let server, _): .mcp(server: server)
        case .other: nil
        }
        return .init(chip: chip, text: chip == nil ? last.text : parts.dropFirst().first ?? "", ms: ms)
    }

    // MARK: steps

    private func noun(_ kind: TimelineStep.Kind) -> String {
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

    private func span(_ group: Group, until: Int? = nil) -> String? {
        guard let start = group.sessions.map(\.startedAt).min(), let end = until ?? group.sessions.compactMap(\.finishedAt).max() else { return nil }
        return formatDuration(end - start)
    }

    private func currentStep(_ group: Group, id: Int) -> TimelineStep {
        let epic = epic!
        let stopped = epic.status == .needsHuman
        let halted = stopped || off
        let agents = agents(group, stopped: stopped)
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
        let time = group.sessions.isEmpty ? formatDuration(max(0, now - epic.stageSince)) : span(group, until: stopped ? nil : now)
        detail += [time].compactMap { $0 }
        return TimelineStep(
            id: id, kind: group.kind, state: stopped ? .stopped(Attention(kind: epic.needsHumanKind)) : off ? .halfway : .current, title: title,
            detail: detail.isEmpty ? nil : detail.joined(separator: " · "), agents: agents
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
        return TimelineStep(id: id, kind: group.kind, state: .done, title: noun(group.kind), line: line, time: span(group), agents: agents(group, stopped: false))
    }

    private func reviewLine(_ group: Group) -> String? {
        let outcomes = group.sessions.filter { $0.stage != "fix" }.compactMap { $0.result?.outcome }
        let count = changes(group, slot: nil)
        if group.kind != .final, group.sessions.contains(where: { $0.stage == "fix" && $0.result?.outcome == "completed" }) {
            if outcomes.contains("changes_requested"), count > 0 { return Copy.epicsTimelineChangesFixed(count: count, bundle: bundle, locale: locale) }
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
        let end: [TimelineStep.Kind] = (hasLead ? [.final] : []) + [.ready]
        var kinds: [TimelineStep.Kind]
        var then: String
        switch group.kind {
        case .triage:
            kinds = [.build, .review(0)] + end
            then = Copy.epicsTimelineThenTriaged(bundle: bundle, locale: locale)
        case .refine:
            kinds = [.build, .review(0)] + end
            then = Copy.epicsTimelineThenRefined(bundle: bundle, locale: locale)
        case .build:
            kinds = [.review(0)] + end
            then = epic?.slices.flatMap { $0.total > 1 ? Copy.epicsTimelineThenSlices(count: $0.total, bundle: bundle, locale: locale) : nil }
                ?? Copy.epicsTimelineThenBuilt(bundle: bundle, locale: locale)
        case .review(let number):
            let fixing = group.sessions.contains { $0.status == "running" && $0.stage == "fix" } || epic?.stage == .fix
            let asked = group.sessions.contains { $0.result?.outcome == "changes_requested" }
            if fixing, asked, number < maxReviews {
                kinds = [.review(number + 1)] + end
                then = Copy.epicsTimelineThenFixed(bundle: bundle, locale: locale)
            } else if fixing {
                kinds = end
                then = hasLead ? Copy.epicsTimelineThenFinal(bundle: bundle, locale: locale) : Copy.epicsTimelineThenReady(bundle: bundle, locale: locale)
            } else {
                kinds = end
                then = afterReview(number, reviewers: Set(group.sessions.filter { $0.stage == "review" }.map { $0.reviewer ?? "" }).count)
            }
        default:
            kinds = [.ready]
            then = Copy.epicsTimelineThenLead(bundle: bundle, locale: locale)
        }
        if stopped { then = Copy.epicsTimelineThenResume(bundle: bundle, locale: locale) }
        var steps = kinds.enumerated().map { coming($0.element, id: from + $0.offset) }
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
        let line = slots.map { slots in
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
        if let worked = worked(until: done.finishedAt) { parts.append(Copy.epicsTimelineIn(duration: worked, bundle: bundle, locale: locale)) }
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

    /// From the first stage that is not the wait in the queue to `until`.
    private func worked(until: Int?) -> String? {
        guard let until, let start = reply?.stages.first(where: { $0.stage != "queued" })?.startedAt, until > start else { return nil }
        return formatDuration(until - start)
    }

    private func end(_ epic: PanelSnapshot.FinishedEpic, groups: [Group], id: Int) -> TimelineStep {
        let merged = epic.status == .merged
        let kind: TimelineStep.Kind = merged ? .merged : .cancelled
        let line = merged
            ? worked(until: groups.flatMap { $0.sessions.compactMap(\.finishedAt) }.max()).map { Copy.epicsTimelineWork(duration: $0, bundle: bundle, locale: locale) }
            : epic.cancelReason.flatMap { $0.isEmpty ? nil : $0 }
        return TimelineStep(
            id: id, kind: kind, state: merged ? .done : .cancelled, title: noun(kind), line: line,
            time: agoLine(epic.finishedAt, now: now, time: time, bundle: bundle, locale: locale)
        )
    }
}
