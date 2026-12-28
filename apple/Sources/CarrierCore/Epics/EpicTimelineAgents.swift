import Foundation

// Who worked in a step of the epic timeline, what each says, and which reviews' verdicts stand.

extension TimelineBuilder {
    // MARK: agents

    func agents(_ group: Group, stopped: Bool) -> [TimelineAgent] {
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

    func agent(_ session: SessionsReply.Session, in group: Group, attempt: Int, asking: Bool) -> TimelineAgent {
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
        } else {
            let result = session.result
            // the box right under it says the question
            let boxSaysIt = asking && answering
            made.says = result.map { $0.outcome == "needs_human" && boxSaysIt == false ? $0.reason ?? $0.summary : $0.summary } ?? session.failure.map { $0.detail.isEmpty ? $0.kind : $0.detail }
            // the run that ran out did not fail: it says so, or when it goes on
            made.badge = epic?.needsHumanKind == "usage_limit" && (asking || session.failure?.kind == "usage_limit")
                ? quotaBadge
                : badge(session, in: group, asking: asking)
            made.time = session.finishedAt.map { formatDuration($0 - session.startedAt) }
        }
        return made
    }

    private var quotaBadge: TimelineAgent.Badge? {
        guard let epic, (off && epic.isWaiting) == false else { return nil }
        if let line = goesOnLine(epic, now: now, time: time, bundle: bundle, locale: locale) {
            return .init(text: line.prefix(1).lowercased() + line.dropFirst(), tone: .neutral)
        }
        return .init(text: Copy.sidebarNoQuota(bundle: bundle, locale: locale).lowercased(), tone: .warning)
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
        case "fix":
            let attended = attended(group)
            if attended > 0 { return Copy.epicsTimelineAttending(count: attended, bundle: bundle, locale: locale) }
            return Copy.epicsTimelineFixing(count: changes(group, slot: nil), bundle: bundle, locale: locale)
        case "lead": return Copy.epicsTimelineLookingWhole(bundle: bundle, locale: locale)
        case "review":
            if case .review(let round) = group.kind, round > 1 {
                let before = grouped(history).last { $0.kind == .review(round - 1) } ?? Group(kind: .review(round - 1))
                return Copy.epicsTimelineCheckingFixes(count: changes(before, slot: session.reviewer ?? "reviewer"), bundle: bundle, locale: locale)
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
        // a review set aside, or run again later in the step, has no verdict to show
        if session.stage == "review" || session.stage == "lead", session.result?.outcome != "needs_human",
            session.setAside == true || (session.stage == "review" && standing(group).contains { $0.executionId == session.executionId } == false) {
            return nil
        }
        // a triage that leaves it to a person completes: it waits all the same
        let outcome = asking && epic?.needsHumanKind == "triage_human" ? "needs_human" : session.result?.outcome
        switch outcome {
        case "needs_human":
            let waiting = asking && answered == false
            return .init(text: waiting ? Copy.epicsTimelineWaitingForYou(bundle: bundle, locale: locale) : Copy.epicsTimelineAsked(bundle: bundle, locale: locale), tone: waiting ? .warning : .neutral)
        case "changes_requested":
            let count = changes(group, slot: session.reviewer)
            return .init(text: count > 0 ? Copy.epicsTimelineChanges(count: count, bundle: bundle, locale: locale) : Copy.epicsTimelineChangesAsked(bundle: bundle, locale: locale), tone: .warning)
        case "completed":
            if session.stage == "review" || session.stage == "lead" { return .init(text: Copy.epicsTimelineApproved(bundle: bundle, locale: locale), tone: .good) }
            return session.result?.verification.map { .init(text: ciVerdictText($0.ci, bundle: bundle, locale: locale), tone: .good) }
        default: return nil
        }
    }

    /// Each reviewer's last review of the step, but the ones set aside.
    func standing(_ group: Group) -> [SessionsReply.Session] {
        let reviews = group.sessions.filter { $0.stage == "review" || $0.stage == "lead" }
        let last = Dictionary(reviews.map { ("\($0.stage) \($0.reviewer ?? "")", $0.executionId) }, uniquingKeysWith: { $1 })
        return reviews.filter { last.values.contains($0.executionId) && $0.setAside != true }
    }

    /// The reply's round of a review step. A restart counts from 1 again, so its sessions tell it apart; an older engine only has the number.
    func round(of group: Group) -> EpicReply.Round? {
        guard case .review(let number) = group.kind, let rounds = reply?.rounds else { return nil }
        if rounds.allSatisfy({ $0.executionIds == nil }) { return rounds.last { $0.round == number } }
        let ids = Set(group.sessions.map(\.executionId))
        return rounds.last { ids.isDisjoint(with: $0.executionIds ?? []) == false }
    }

    /// The blockers a review step was left with: of one reviewer's slot, or of all of them. 0 when the engine has not said.
    func changes(_ group: Group, slot: String?) -> Int {
        guard let round = round(of: group) else { return 0 }
        func open(_ blockers: [EpicReply.Blocker]) -> Int { blockers.filter { $0.mark != "fixed" }.count }
        let others = round.otherReviewers ?? []
        let main = round.slot ?? "reviewer"
        guard let slot else { return open(round.blockers) + others.reduce(0) { $0 + open($1.blockers) } }
        if slot == main { return open(round.blockers) }
        return others.first { $0.slot == slot }.map { open($0.blockers) } ?? 0
    }

    /// The suggestions of the pass after an approval: 0 unless every standing verdict approved and a fix follows.
    func attended(_ group: Group) -> Int {
        let outcomes = standing(group).compactMap { $0.result?.outcome }
        guard group.sessions.contains(where: { $0.stage == "fix" }), outcomes.contains("completed"), outcomes.contains("changes_requested") == false,
            let round = round(of: group)
        else { return 0 }
        return round.observations.count + (round.otherReviewers ?? []).reduce(0) { $0 + ($1.observations?.count ?? 0) }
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
}
