import Foundation

// Resuming a stopped epic from its view (docs/specs/resume-a-stopped-epic.md): the card the view draws, the request that asks the
// engine and the words of each way it can fail. The app has no GitHub token (ADR 0005): the engine puts the label back.

/// What the card between an epic's title and its tabs says. The view only draws it.
public struct ResumeCard: Equatable {
    /// The reason, capitalised: "Review limit reached".
    public var title: String
    /// One line of what resuming does for this kind.
    public var words: String
    /// Orange when a person's input is needed, red when something failed.
    public var attention: Attention
    /// What the confirmation sheet says will happen.
    public var sheet: [String]
    /// False for an engine that cannot be asked: the card still gives the reason and the words.
    public var showsButton: Bool
    /// The engine's own reason, under the words of an error or a quota stop: it names the skill, the profile or what failed.
    public var detail: String?

    public init(title: String, words: String, attention: Attention, sheet: [String], showsButton: Bool, detail: String? = nil) {
        (self.title, self.words, self.attention, self.sheet, self.showsButton, self.detail) = (title, words, attention, sheet, showsButton, detail)
    }
}

/// nil unless the epic is stopped in needs-human. `canResume`: the engine's hello lists `resumeEpic`.
public func resumeCard(_ epic: PanelEpic, canResume: Bool, stopping: Bool = false, bundle: Bundle? = nil, locale: Locale = .current) -> ResumeCard? {
    guard epic.status == .needsHuman else { return nil }
    let line = interventionLine(epic, bundle: bundle, locale: locale)
    let attention = Attention(kind: epic.needsHumanKind)
    let words: String
    switch epic.needsHumanKind {
    case "review_limit": words = Copy.epicsResumeWordsReviewLimit(count: epic.maxReviews, bundle: bundle, locale: locale)
    case "agent_needs_human": words = Copy.epicsResumeWordsAgentNeedsHuman(bundle: bundle, locale: locale)
    case "triage_human": words = Copy.epicsResumeWordsTriageHuman(bundle: bundle, locale: locale)
    default: words = errorWords(epic, bundle: bundle, locale: locale) ?? Copy.epicsResumeWordsOther(bundle: bundle, locale: locale)
    }
    return ResumeCard(
        title: sentenceCased(line), words: stopping ? words + " " + Copy.fleetStoppingResume(bundle: bundle, locale: locale) : words, attention: attention,
        sheet: [
            Copy.epicsResumeSheetLabel(bundle: bundle, locale: locale),
            Copy.epicsResumeSheetStart(bundle: bundle, locale: locale),
            Copy.epicsResumeSheetRounds(bundle: bundle, locale: locale),
            Copy.epicsResumeSheetStops(bundle: bundle, locale: locale),
        ],
        showsButton: canResume && stopping == false, detail: attention == .error || epic.needsHumanKind == "usage_limit" ? epic.shownNeedsHumanReason(bundle: bundle, locale: locale) : nil
    )
}

/// The cause of an error and how to fix it, in plain words; nil for a stop that is not one.
func errorWords(_ epic: PanelEpic, bundle: Bundle?, locale: Locale) -> String? {
    switch epic.needsHumanKind {
    case "retries_exhausted": Copy.epicsErrorRetriesExhausted(bundle: bundle, locale: locale)
    case "timeout": Copy.epicsErrorTimeout(bundle: bundle, locale: locale)
    case "auth": Copy.epicsErrorAuth(which: refused(epic), bundle: bundle, locale: locale)
    case "workspace": Copy.epicsErrorWorkspace(bundle: bundle, locale: locale)
    case "pr_invalid": Copy.epicsErrorPrInvalid(bundle: bundle, locale: locale)
    case "skill_missing": Copy.epicsErrorSkillMissing(bundle: bundle, locale: locale)
    case "engine_error": Copy.epicsErrorEngine(bundle: bundle, locale: locale)
    case "reviewers_failed": Copy.epicsErrorReviewersFailed(bundle: bundle, locale: locale)
    default: nil
    }
}

/// The same stops in a few words, for where there is no room to say how to fix them.
func errorCause(_ epic: PanelEpic, bundle: Bundle?, locale: Locale) -> String? {
    let kind: Copy.FleetActivityCause? =
        switch epic.needsHumanKind {
        case "retries_exhausted": .retries
        case "timeout": .timeout
        case "auth":
            switch refused(epic) {
            case .identity: .identity
            case .account: .account
            case .other: .signIn
            }
        case "workspace": .workspace
        case "pr_invalid": .pullRequest
        case "skill_missing": .skill
        case "engine_error": .other
        case "reviewers_failed": .reviewers
        default: nil
        }
    return kind.map { Copy.fleetActivityCause(kind: $0, bundle: bundle, locale: locale) }
}

// with no detail no GitHub token could be made, so no agent ran; with one, the agent's tool refused its account
private func refused(_ epic: PanelEpic) -> Copy.EpicsErrorAuth {
    switch epic.needsHumanCode {
    case "epic.stop.authProfileRemoved": .identity
    case "epic.stop.auth": if case .string(let detail)? = epic.needsHumanParams?["detail"], detail.isEmpty == false { .account } else { .identity }
    default: .other
    }
}

/// The reasons the engine gives for refusing `resumeEpic`, by the code of its refusal.
public enum ResumeRefusal: String, CaseIterable {
    case unknownEpic = "epic.unknown"
    case notStopped = "resume.notStopped"
    case githubUnavailable = "github.unavailable"
    case didNotRestart = "resume.didNotRestart"
    case stopping = "resume.stopping"

    func words(bundle: Bundle?, locale: Locale) -> String {
        switch self {
        case .unknownEpic: Copy.epicsResumeRefusedUnknown(bundle: bundle, locale: locale)
        case .notStopped: Copy.epicsResumeRefusedNotStopped(bundle: bundle, locale: locale)
        case .githubUnavailable: Copy.epicsResumeRefusedGithub(bundle: bundle, locale: locale)
        case .didNotRestart: Copy.epicsResumeRefusedNotRestarted(bundle: bundle, locale: locale)
        case .stopping: Copy.fleetStoppingRefused(bundle: bundle, locale: locale)
        }
    }
}

public enum ResumeResult: Equatable {
    /// The epic started again.
    case resumed
    /// The engine's refusal.
    case refused(Refusal)
    /// no socket to talk to, or the connection died
    case stopped
    /// an engine that does not list `resumeEpic`
    case unsupported
    /// an answer was sent and no reply came: whether the engine took it is not known
    case unanswered
}

/// Asks the engine at `address`. Blocks (the engine answers when the epic has started, up to thirty seconds): call it off the
/// main thread.
public func resumeEpic(at address: ServiceAddress, repo: String, issue: Int, answer: EpicAnswer? = nil, move: QuotaMove? = nil) -> ResumeResult {
    guard let client = ControlClient.connect(address, timeout: 45) else { return .stopped }
    defer { client.close() }
    var asked = false
    do {
        _ = try client.hello()
        asked = true
        return try client.resumeEpic(repo: repo, issue: issue, answer: answer, move: move) ? .resumed : .unsupported
    } catch ControlError.remote(let reason) {
        return .refused(reason)
    } catch {
        return asked && answer != nil ? .unanswered : .stopped
    }
}

public func resumeEpic(socketPath: String, repo: String, issue: Int, answer: EpicAnswer? = nil, move: QuotaMove? = nil) -> ResumeResult {
    resumeEpic(at: .unix(path: socketPath), repo: repo, issue: issue, answer: answer, move: move)
}

/// What the card says when the epic was not resumed; nil when it was. `host`: the name of another host that has it, which may have taken a request it did not answer.
public func resumeFailureWords(_ result: ResumeResult, host: String? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    switch result {
    case .resumed: nil
    // the engine's words for a file say it all
    case .refused(let refusal) where refusal.has("resume.answerFileRefused") || refusal.has("resume.answerFileTooLarge"): refusal.shown(bundle: bundle, locale: locale)
    case .refused(let refusal):
        refusal.code.flatMap(ResumeRefusal.init(rawValue:))?.words(bundle: bundle, locale: locale)
            ?? Copy.epicsResumeFailed(reason: refusal.shown(bundle: bundle, locale: locale), bundle: bundle, locale: locale)
    case .stopped: host.map { Copy.phoneFleetNoReply(name: $0, bundle: bundle, locale: locale) } ?? Copy.epicsResumeStopped(bundle: bundle, locale: locale)
    case .unanswered: Copy.epicsAnswerChecking(bundle: bundle, locale: locale)
    case .unsupported: Copy.epicsResumeUnsupported(bundle: bundle, locale: locale)
    }
}
