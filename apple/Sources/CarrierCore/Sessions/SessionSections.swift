import Foundation

// The sessions of an epic, oldest first, built from the `sessions` reply and the events fetched so far: what an agent of the timeline opens on.

// MARK: sections

public struct SessionSection: Equatable, Identifiable {
    public enum State: Equatable { case running, stopped, done }

    public var id: String
    public var state: State
    /// "Claude", "Codex".
    public var agent: String
    /// "Builder" (ship), "Reviewer", "Fixer".
    public var role: String
    /// What Continue in Terminal resumes; nil for a running session, whatever the engine sent (ADR 0007).
    public var resume: ResumeDescriptor?
    /// What the agent reported when it ended; nil when no result was imported.
    public var result: ResultCard?
    /// The role of `engine.json` the session ran as (`author`, `reviewer`), which says whose profile it acted as.
    public var engineRole = ""
    /// The engine's stage (`ship`, `review`, `fix`) and round, to find what the session answers or found.
    public var stage = ""
    public var round: Int?
    /// The GitHub profile it acted as (an Agent Forge bot); nil when neither the engine nor the config says.
    public var profile: String?
    /// The login of the AI tool it ran on (`pro`); nil for the tool's default.
    public var account: String?
    public var model: String?
    public var effort: String?
    /// What shows under the header when it is open: the main rows and the subagents (read-only, the resume above covers the whole
    /// session) in the order the events happened.
    public var body: TranscriptBody = .items([])

    /// Whether its transcript has a row that says what went wrong.
    public var showsError: Bool {
        guard case .items(let items) = body else { return false }
        return items.contains { if case .error = $0 { true } else { false } }
    }
}

// MARK: result

/// The closing row of a session: how it ended and what the agent says it checked. Its summary is the engine's hand-off to the
/// next agent, not for the person: the agent's own last message already tells it.
public struct ResultCard: Equatable {
    public struct CI: Equatable {
        /// "passed" or "absent" (no CI to check); a value added later still shows.
        public var verdict: String
        public var evidence: String
    }

    public enum Tone: Equatable { case good, warning, stop }

    /// "Completed", "Changes requested", "Needs a human".
    public var outcome: String
    public var tone: Tone
    /// What the agent says it checked; nil when the result has no verification.
    public var ci: CI?
    /// Why the agent stopped; nil unless the outcome is needs_human.
    public var reason: String?

    /// Whether the row opens: only the evidence is behind it, the reason of a stop is always drawn.
    public var hasDetails: Bool { ci != nil }
}

public func resultCard(_ result: SessionResult?, bundle: Bundle? = nil, locale: Locale = .current) -> ResultCard? {
    guard let result else { return nil }
    let outcome: (String, ResultCard.Tone) = switch result.outcome {
    case "completed": (Copy.sessionOutcomeCompleted(bundle: bundle, locale: locale), .good)
    case "changes_requested": (Copy.sessionOutcomeChangesRequested(bundle: bundle, locale: locale), .warning)
    case "needs_human": (Copy.sessionOutcomeNeedsHuman(bundle: bundle, locale: locale), .stop)
    default: (capitalizingFirst(result.outcome.replacingOccurrences(of: "_", with: " ")), .warning) // a value added later still shows
    }
    return ResultCard(
        outcome: outcome.0, tone: outcome.1,
        ci: result.verification.map { ResultCard.CI(verdict: $0.ci, evidence: $0.evidence) },
        reason: result.outcome == "needs_human" ? result.reason : nil
    )
}

/// "CI passed", "No CI".
public func ciVerdictText(_ word: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch word {
    case "passed": Copy.sessionCiPassed(bundle: bundle, locale: locale)
    case "absent": Copy.sessionCiAbsent(bundle: bundle, locale: locale)
    default: Copy.sessionCiOther(verdict: word, bundle: bundle, locale: locale) // a value added later still shows
    }
}

public struct SessionList: Equatable {
    /// Whether the `sessions` reply has arrived: until it does the tab is loading, not empty.
    public var loaded: Bool
    /// Every session, oldest first: the log reads top to bottom as it happened, and the last one is what is happening now.
    public var sections: [SessionSection]
}

/// "Builder", "Reviewer", "Fixer": what the engine's stage is for the person; a stage added later still shows, by its own name.
private func stageRole(_ stage: String, bundle: Bundle?, locale: Locale) -> String {
    switch stage {
    case "ship": Copy.sessionRoleShip(bundle: bundle, locale: locale)
    case "review": Copy.sessionRoleReview(bundle: bundle, locale: locale)
    case "fix": Copy.sessionRoleFix(bundle: bundle, locale: locale)
    default: capitalizingFirst(stage)
    }
}

/// Anything but running and finished is a session that stopped before it was done (failed, timed_out, interrupted, invalid_result).
func sessionState(_ status: String) -> SessionSection.State {
    switch status {
    case "running": .running
    case "finished": .done
    default: .stopped
    }
}

/// The reply is newest first; the list is the other way round, like a chat. `transcripts` holds the events fetched so far, by execution id.
/// `resumable` is false for an epic that ended: its sessions are over and Continue in Terminal is not offered. Given `open`,
/// only those runs get their body built: the others are not drawn, and building every transcript at every update
/// (once a second, with the clock) is what made an epic with many sessions slow.
public func sessionList(
    _ reply: SessionsReply?, transcripts: [String: Transcript] = [:], slices: [EpicReply.Slice] = [],
    now: Int = Int(Date().timeIntervalSince1970 * 1000), time: TimeFormat = .stored(), resumable: Bool = true,
    open: Set<String>? = nil, off: Bool = false, bundle: Bundle? = nil, locale: Locale = .current
) -> SessionList {
    let all = reply?.sessions ?? []
    let built = all.map { session -> SessionSection in
        // with Fleet stopped nothing runs
        let cut = off && session.status == "running"
        let state = cut ? .stopped : sessionState(session.status)
        let transcript = transcripts[session.executionId]
        let agent = agentName(session.agent.harness)
        var section = SessionSection(
            id: session.executionId,
            state: state,
            agent: agent,
            role: stageRole(session.stage, bundle: bundle, locale: locale),
            resume: state == .running || resumable == false ? nil : session.resume,
            result: resultCard(session.result, bundle: bundle, locale: locale),
            engineRole: session.role,
            stage: session.stage,
            round: session.round,
            profile: session.profile,
            account: session.agent.provider,
            model: session.agent.model,
            body: .items([])
        )
        if open?.contains(section.id) ?? true {
            section.body = transcriptBody(transcript, slices: slices, running: state == .running, now: now, time: time, bundle: bundle, locale: locale)
            // nothing of the cut run in memory: unread, not "not kept"
            if cut, section.body == .items([]) || section.body == .tail([]) { section.body = .loading }
        }
        return section
    }
    return SessionList(loaded: reply != nil, sections: built.reversed())
}

/// What the poller should ask for: of the session the person has open (`agent`, any of its runs), the events of the running run (live)
/// and, once, those of the others, the newest first.
public func epicFocus(_ epic: EpicRef, running: Bool, data: EpicData?, agent: String?, filesShown: Bool) -> EpicFocus {
    let history = (data?.sessions?.sessions ?? []).reversed() as [SessionsReply.Session]
    let runs = agent.flatMap { agentRuns($0, in: history) }?.runs.reversed() ?? []
    return EpicFocus(
        epic: epic,
        epicRunning: running,
        // the tab's count shows before the tab is opened, so the files are asked until a reply with its totals came (an epic with no worktree yet has none); after that, only while the tab is on screen
        filesTabVisible: filesShown || data?.files?.total == nil,
        transcript: runs.first { sessionState($0.status) == .running }?.executionId,
        counting: runs.filter { sessionState($0.status) != .running }.map(\.executionId)
    )
}

/// The ids of the runs of the session `agent` is one of.
public func agentRunIds(_ agent: String, in reply: SessionsReply?) -> Set<String> {
    Set(agentRuns(agent, in: (reply?.sessions ?? []).reversed())?.runs.map(\.executionId) ?? [])
}
