import Foundation

// An epic stopped on its quota (docs/specs/fleet-timeline-and-answers.md, story 15): what its piece offers, what is asked of the engine
// and how the time it gives reads. The view only draws it.

/// Another account for the role that ran out: the existing options of `resumeEpic`.
public struct QuotaMove: Equatable, Sendable {
    public var author: String?
    public var reviewer: String?
    public var lead: String?
    public var extraReviewers: [String: String]?
    /// The stage that goes on, so the round and the pull request are kept.
    public var from: String?

    public init(author: String? = nil, reviewer: String? = nil, lead: String? = nil, extraReviewers: [String: String]? = nil, from: String? = nil) {
        (self.author, self.reviewer, self.lead, self.extraReviewers, self.from) = (author, reviewer, lead, extraReviewers, from)
    }
}

/// What the running engine can be asked about a quota stop.
public struct QuotaCan: Equatable, Sendable {
    public var wait, stage, otherReviewers: Bool

    public init(wait: Bool = false, stage: Bool = false, otherReviewers: Bool = false) {
        (self.wait, self.stage, self.otherReviewers) = (wait, stage, otherReviewers)
    }

    /// What an engine whose hello lists `capabilities` can be asked.
    init(_ capabilities: Set<Capability>) {
        self.init(wait: capabilities.contains(.waitForQuota), stage: capabilities.contains(.resumeFromStage), otherReviewers: capabilities.contains(.resumeReviewerOptions))
    }
}

public struct QuotaPiece: Equatable {
    public struct Choice: Equatable {
        public enum Action: Equatable {
            case wait
            case move(QuotaMove)
        }

        public var title: String
        public var detail: String
        public var action: Action
    }

    /// Tells one stop of an epic from the next.
    public var stop: String
    public var title: String
    public var choices: [Choice]
}

/// nil when the epic keeps today's card: it is not stopped on its quota or waits already, the engine cannot be asked to wait, the stop was a
/// server error and not a quota, or there is nothing to offer. `name` is what the person calls an account.
public func quotaPiece(
    _ epic: PanelEpic, can: QuotaCan, running: Bool, now: Int, name: (String) -> String, time: TimeFormat = .stored(), bundle: Bundle? = nil, locale: Locale = .current
) -> QuotaPiece? {
    guard can.wait, running, epic.status == .needsHuman, epic.needsHumanKind == "usage_limit", epic.isWaiting == false,
        epic.stopParam("cause") != "serverError"
    else { return nil }
    let ranOut = epic.stopParam("option")
    let account = ranOut.map(name) ?? Copy.epicsQuotaProvider(bundle: bundle, locale: locale)
    var choices: [QuotaPiece.Choice] = []
    let title = quotaTitle(epic, account: account, now: now, time: time, bundle: bundle, locale: locale)
    if let at = epic.quotaBackAt {
        if at <= now {
            choices.append(.init(title: Copy.epicsQuotaGoOnSame(name: account, bundle: bundle, locale: locale), detail: Copy.epicsQuotaGoOnSameDetail(bundle: bundle, locale: locale), action: .wait))
        } else {
            let until = quotaUntil(at, now: now, time: time, bundle: bundle, locale: locale)
            choices.append(.init(title: Copy.epicsQuotaWait(until: until, bundle: bundle, locale: locale), detail: Copy.epicsQuotaWaitDetail(bundle: bundle, locale: locale), action: .wait))
        }
    }
    // every role that ran out, of a round of several; an older engine names only the first
    let roles = epic.stopParam("roles")?.components(separatedBy: ",") ?? epic.stopParam("role").map { [$0] } ?? []
    if roles.isEmpty == false, let options = epic.options {
        var spent = Set((epic.stopParam("ranOut") ?? "").components(separatedBy: ", ").compactMap { $0.components(separatedBy: " ").first })
        spent.formUnion(epic.stopParam("outOptions")?.components(separatedBy: ",") ?? [])
        for option in options.names where option != ranOut && spent.contains(option) == false {
            guard let move = quotaMove(roles: roles, to: option, epic: epic, can: can) else { break }
            choices.append(.init(title: Copy.epicsQuotaGoOn(name: name(option), bundle: bundle, locale: locale), detail: Copy.epicsQuotaGoOnDetail(bundle: bundle, locale: locale), action: .move(move)))
        }
    }
    guard choices.isEmpty == false else { return nil }
    return QuotaPiece(stop: answerStop(epic), title: title, choices: choices)
}

/// "Claude work has no quota until 18:40", or that it is back.
func quotaTitle(_ epic: PanelEpic, account: String, now: Int, time: TimeFormat, bundle: Bundle?, locale: Locale) -> String {
    guard let at = epic.quotaBackAt else { return Copy.epicsQuotaTitleNoTime(name: account, bundle: bundle, locale: locale) }
    if at <= now { return Copy.epicsQuotaTitleBack(name: account, bundle: bundle, locale: locale) }
    return Copy.epicsQuotaTitle(name: account, until: quotaUntil(at, now: now, time: time, bundle: bundle, locale: locale), bundle: bundle, locale: locale)
}

private func quotaMove(roles: [String], to option: String, epic: PanelEpic, can: QuotaCan) -> QuotaMove? {
    // the engine takes no `from` for the lead: its stop goes back through the reviewers, as a person's resume does
    let stage: String? = epic.preparing != nil || can.stage == false ? nil
        : epic.lead == true ? "review" : epic.stage == .review || epic.stage == .fix ? epic.stage?.rawValue : nil
    var move = QuotaMove(from: stage)
    for role in roles {
        switch role {
        case "author": move.author = option
        case "reviewer": move.reviewer = option
        case "lead" where can.otherReviewers: move.lead = option
        case "lead": return nil
        default:
            guard can.otherReviewers else { return nil }
            move.extraReviewers = (move.extraReviewers ?? [:]).merging([role: option]) { $1 }
        }
    }
    return move
}

/// Another account a failed epic can be resumed on.
public struct ResumeAccount: Equatable, Identifiable {
    public var id: String { option }
    /// The engine's name for it.
    public var option: String
    /// What the person calls it.
    public var name: String
    public var move: QuotaMove
}

/// The other accounts an epic that failed can start again on, for the role that failed; none for an epic that did not fail, or one its host says no accounts of.
public func resumeAccounts(_ epic: PanelEpic, can: QuotaCan, name: (String) -> String) -> [ResumeAccount] {
    guard epic.status == .needsHuman, epic.isWaiting == false, Attention(kind: epic.needsHumanKind) == .error || epic.needsHumanKind == "usage_limit", let options = epic.options else { return [] }
    let role = options.failed ?? (epic.lead == true ? "lead" : epic.stage == .review ? "reviewer" : "author")
    let used = switch role {
    case "author": options.author
    case "reviewer": options.reviewer
    case "lead": options.lead
    default: options.extraReviewers?[role] ?? nil
    }
    // the sheet says it starts again from the build: no stage goes with it
    let whole = QuotaCan(otherReviewers: can.otherReviewers)
    return options.names.filter { $0 != used }.compactMap { option in
        quotaMove(roles: [role], to: option, epic: epic, can: whole).map { ResumeAccount(option: option, name: name(option), move: $0) }
    }
}

// MARK: words

private func quotaDay(_ at: Int, now: Int, time: TimeFormat) -> (kind: Copy.EpicsQuotaAt, day: String) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = time.timeZone
    let (date, today) = (Date(ms: at), Date(ms: now))
    if calendar.isDate(date, inSameDayAs: today) { return (.today, "") }
    if let next = calendar.date(byAdding: .day, value: 1, to: today), calendar.isDate(date, inSameDayAs: next) { return (.tomorrow, "") }
    return (.other, date.formatted(Date.FormatStyle(locale: time.locale, calendar: calendar, timeZone: time.timeZone).day().month(.abbreviated)))
}

/// "18:40", "tomorrow at 09:00", "Oct 28 at 09:00".
func quotaUntil(_ at: Int, now: Int, time: TimeFormat, bundle: Bundle?, locale: Locale) -> String {
    let (kind, day) = quotaDay(at, now: now, time: time)
    let until: Copy.EpicsQuotaUntil = switch kind {
    case .today: .today
    case .tomorrow: .tomorrow
    case .other: .other
    }
    return Copy.epicsQuotaUntil(kind: until, time: clockTime(at, time: time), day: day, bundle: bundle, locale: locale)
}

/// "at 18:40", "tomorrow at 09:00"; for a time already past, when the engine looks again.
private func quotaAt(_ at: Int, now: Int, time: TimeFormat, bundle: Bundle?, locale: Locale) -> String {
    guard at > now else { return Copy.epicsQuotaNextCheck(bundle: bundle, locale: locale) }
    let (kind, day) = quotaDay(at, now: now, time: time)
    return Copy.epicsQuotaAt(kind: kind, time: clockTime(at, time: time), day: day, bundle: bundle, locale: locale)
}

/// "Goes on at 18:40" of an epic that waits; nil for any other.
public func goesOnLine(_ epic: PanelEpic, now: Int, time: TimeFormat = .stored(), bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    guard epic.isWaiting, let at = epic.resumeAt else { return nil }
    if epic.held == true { return Copy.epicsQuotaGoesOnResumed(bundle: bundle, locale: locale) }
    return Copy.epicsQuotaGoesOn(when: quotaAt(at, now: now, time: time, bundle: bundle, locale: locale), bundle: bundle, locale: locale)
}

// MARK: requests

/// Blocks: call it off the main thread.
public func waitForQuota(at address: ServiceAddress, repo: String, issue: Int) -> ResumeResult {
    guard let client = ControlClient.connect(address, timeout: 45) else { return .stopped }
    defer { client.close() }
    do {
        _ = try client.hello()
        return try client.waitForQuota(repo: repo, issue: issue) ? .resumed : .unsupported
    } catch ControlError.remote(let reason) {
        return .refused(reason)
    } catch {
        return .stopped
    }
}

public func waitForQuota(socketPath: String, repo: String, issue: Int) -> ResumeResult { waitForQuota(at: .unix(path: socketPath), repo: repo, issue: issue) }

/// Goes on with another account. An author that ran out after pushing moved the head, which the engine takes only at review: the
/// reviewer then looks at what was pushed. Blocks: call it off the main thread.
public func moveQuota(at address: ServiceAddress, repo: String, issue: Int, move: QuotaMove) -> ResumeResult {
    let result = resumeEpic(at: address, repo: repo, issue: issue, move: move)
    guard move.from == "fix", case .refused(let refusal) = result, refusal.has("resume.pullRequestHeadChanged") else { return result }
    var reviewed = move
    reviewed.from = "review"
    return resumeEpic(at: address, repo: repo, issue: issue, move: reviewed)
}

public func moveQuota(socketPath: String, repo: String, issue: Int, move: QuotaMove) -> ResumeResult { moveQuota(at: .unix(path: socketPath), repo: repo, issue: issue, move: move) }

/// What the piece says when the wait or the move did not happen; nil when it did. The engine's own words say why a wait was refused.
public func quotaFailureWords(_ result: ResumeResult, waiting: Bool, host: String? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    if waiting, case .refused(let refusal) = result, refusal.has("epic.unknown") == false { return refusal.shown(bundle: bundle, locale: locale) }
    return resumeFailureWords(result, host: host, bundle: bundle, locale: locale)
}
