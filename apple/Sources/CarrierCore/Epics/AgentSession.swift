import Foundation

// One agent's whole session, as the page an agent of the timeline opens draws it: the engine's runs that are one conversation, with a cut
// where a review stands between two of the builder's.

public struct AgentSession: Equatable {
    public struct Run: Equatable, Identifiable {
        /// The execution id.
        public var id: String
        /// "Review 1 · 2 changes": the review the builder answers with this run; nil for any other.
        public var cut: String?
        /// Why the run ended badly.
        public var failure: String?
        /// This fix run shows, before its work, what the review it answers left.
        public var answers = false
    }

    /// "Builder", "Reviewer · review 2".
    public var title: String
    /// Who it is, as the timeline says it, of its latest run.
    public var agent: TimelineAgent
    /// Oldest first.
    public var runs: [Run]
    public var state: SubagentStatus
    /// Ms since epoch; for a running one, set back by what the earlier runs worked, so the timer counts time worked only.
    public var startedAt: Int
    /// What its ended runs worked.
    public var durationMs: Int
    /// Fleet stopped in the middle of its latest run, which goes on once it starts.
    public var cut = false

    /// The agent of this session the epic waits for, whose page takes the timeline's box; a disagreement is answered in the timeline only.
    public func asker(of epic: PanelEpic, in steps: [TimelineStep]) -> TimelineAgent? {
        guard ["agent_needs_human", "triage_human"].contains(epic.needsHumanKind),
            let asker = steps.first(where: { if case .stopped = $0.state { true } else { false } })?.agents.first, runs.contains(where: { $0.id == asker.id })
        else { return nil }
        return asker
    }

    /// The header's state capsule.
    public var header: SubagentHeader {
        SubagentHeader(title: title, type: agent.role, state: state, startedAt: startedAt, durationMs: state == .running ? nil : durationMs)
    }
}

private func isAuthor(_ run: SessionsReply.Session) -> Bool { run.stage == "ship" || run.stage == "fix" }

/// Whether `run` goes on in the provider conversation of `last`. A running run has no `resume` yet, so how `last` ended tells.
private func continues(_ last: SessionsReply.Session, _ run: SessionsReply.Session) -> Bool {
    guard last.setAside != true, last.agent.harness == run.agent.harness, last.agent.provider == run.agent.provider else { return false }
    if let before = last.resume?.sessionId, let after = run.resume?.sessionId { return before == after }
    switch last.status {
    case "running", "interrupted": return true
    // only the builder goes on after it finished, and whoever asked: a review launched again is a new conversation
    case "finished": return run.status != "running" || isAuthor(run) || last.result?.outcome == "needs_human"
    // the engine retries in the same conversation unless it was lost; a timeout is not retried
    default: return run.status == "running" && last.resume != nil && last.failure?.kind != "session_lost" && (isAuthor(run) || last.status != "timed_out")
    }
}

/// The runs that are one session with `id`, and which attempt it is. The builder keeps one through ship and fix; every other slot has one
/// for each review.
func agentRuns(_ id: String, in history: [SessionsReply.Session]) -> (runs: [SessionsReply.Session], attempt: Int)? {
    var sessions: [(slot: String, runs: [SessionsReply.Session], attempt: Int)] = []
    var open: [String: Int] = [:]
    var lost: [String: Int] = [:]
    for run in history {
        let author = isAuthor(run)
        // after the builder worked, a review of the same number is another one (a restart counts from 1 again)
        if author {
            open = open.filter { $0.key == "author" }
            lost = lost.filter { $0.key == "author" }
        }
        let slot = author ? "author" : "\(run.stage) \(run.reviewer ?? "") \(run.round ?? 0)"
        let failed = run.status != "running" && run.status != "finished"
        if let at = open[slot], let last = sessions[at].runs.last, continues(last, run) {
            sessions[at].runs.append(run)
        } else {
            open[slot] = sessions.count
            sessions.append((slot, [run], lost[slot, default: 0] + 1))
        }
        // attempts are the failures in a row
        lost[slot] = failed ? lost[slot, default: 0] + 1 : run.status == "finished" ? 0 : lost[slot]
    }
    return sessions.first { $0.runs.contains { $0.executionId == id } }.map { ($0.runs, $0.attempt) }
}

/// nil until `sessions` answered, or for a session it does not have.
public func agentSession(
    _ id: String, _ subject: EpicSubject, sessions: SessionsReply?, reply: EpicReply?, roles: RoleIdentities = .none, off: Bool = false, now: Int, bundle: Bundle? = nil, locale: Locale = .current
) -> AgentSession? {
    let builder = TimelineBuilder(
        subject: subject, history: (sessions?.sessions ?? []).reversed(), reply: reply, live: [], slots: nil, roles: roles, answers: [], answering: false, answered: false, off: off, stopping: false, now: now, time: .stored(), bundle: bundle, locale: locale
    )
    return builder.agentSession(id)
}

extension TimelineBuilder {
    func agentSession(_ id: String) -> AgentSession? {
        guard let (runs, attempt) = agentRuns(id, in: history), let first = runs.first, let last = runs.last else { return nil }
        let groups = grouped(history)
        func group(of run: SessionsReply.Session) -> Group? { groups.first { $0.sessions.contains { $0.executionId == run.executionId } } }
        guard let lastGroup = group(of: last) else { return nil }
        let made = agent(last, in: lastGroup, attempt: attempt, asking: false)
        var title = made.role
        if last.stage == "review" { title += " · " + noun(lastGroup.kind).lowercased(with: locale) }
        let state: SubagentStatus = made.working ? .running
            : last.status == "finished" ? .completed
            : last.status == "running" || last.status == "interrupted" ? .stopped : .failed
        let worked = runs.reduce(0) { $0 + max(0, ($1.finishedAt ?? $1.startedAt) - $1.startedAt) }
        // the first fix run of a review shows it, unless a later review took its number (a restart counts from 1 again)
        func stale(_ run: SessionsReply.Session) -> Bool {
            history.drop { $0.executionId != run.executionId }.contains { $0.stage == "review" && $0.round == run.round }
        }
        var answered = Set<Int>()
        return AgentSession(
            title: title, agent: made,
            runs: runs.map { run in
                AgentSession.Run(
                    id: run.executionId, cut: cut(before: run, groups: groups), failure: run.failure.map { $0.detail.isEmpty ? $0.kind : $0.detail },
                    answers: run.stage == "fix" && stale(run) == false && answered.insert(run.round ?? 0).inserted
                )
            },
            state: state, startedAt: made.working ? last.startedAt - worked : first.startedAt, durationMs: worked,
            cut: off && epic?.status == .running && (last.status == "running" || last.status == "interrupted")
        )
    }

    /// The reviews between the builder's run before this one and this one, in the timeline's words.
    private func cut(before run: SessionsReply.Session, groups: [Group]) -> String? {
        guard isAuthor(run), let at = history.firstIndex(where: { $0.executionId == run.executionId }), let before = history[..<at].lastIndex(where: isAuthor) else { return nil }
        let reviews = history[(before + 1)..<at].filter { ($0.stage == "review" || $0.stage == "lead") && $0.setAside != true }
        let outcomes = reviews.compactMap { $0.result?.outcome }
        guard let review = reviews.last, let group = groups.first(where: { $0.sessions.contains { $0.executionId == review.executionId } }) else { return nil }
        let count = changes(group, slot: nil), suggestions = attended(group)
        let what: String
        if outcomes.contains("changes_requested") {
            what = count > 0 ? Copy.epicsTimelineChanges(count: count, bundle: bundle, locale: locale) : Copy.epicsTimelineChangesAsked(bundle: bundle, locale: locale)
        } else if suggestions > 0 {
            what = Copy.epicsTimelineApprovedSuggestions(count: suggestions, bundle: bundle, locale: locale)
        } else if outcomes.contains("completed") {
            what = Copy.epicsTimelineApproved(bundle: bundle, locale: locale)
        } else {
            return nil
        }
        return noun(group.kind) + " · " + what
    }
}
