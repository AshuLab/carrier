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
    let back = epic.quotaBackAt.map { $0 <= now } ?? false
    var choices: [QuotaPiece.Choice] = []
    var title = Copy.epicsQuotaTitleNoTime(name: account, bundle: bundle, locale: locale)
    if let at = epic.quotaBackAt {
        if back {
            title = Copy.epicsQuotaTitleBack(name: account, bundle: bundle, locale: locale)
            choices.append(.init(title: Copy.epicsQuotaGoOnSame(name: account, bundle: bundle, locale: locale), detail: Copy.epicsQuotaGoOnSameDetail(bundle: bundle, locale: locale), action: .wait))
        } else {
            let until = quotaUntil(at, now: now, time: time, bundle: bundle, locale: locale)
            title = Copy.epicsQuotaTitle(name: account, until: until, bundle: bundle, locale: locale)
            choices.append(.init(title: Copy.epicsQuotaWait(until: until, bundle: bundle, locale: locale), detail: Copy.epicsQuotaWaitDetail(bundle: bundle, locale: locale), action: .wait))
        }
    }
    if let role = epic.stopParam("role"), let options = epic.options {
        let spent = Set((epic.stopParam("ranOut") ?? "").components(separatedBy: ", ").compactMap { $0.components(separatedBy: " ").first })
        for option in options.names where option != ranOut && spent.contains(option) == false {
            guard let move = quotaMove(role: role, to: option, epic: epic, can: can) else { break }
            choices.append(.init(title: Copy.epicsQuotaGoOn(name: name(option), bundle: bundle, locale: locale), detail: Copy.epicsQuotaGoOnDetail(bundle: bundle, locale: locale), action: .move(move)))
        }
    }
    guard choices.isEmpty == false else { return nil }
    return QuotaPiece(stop: answerStop(epic), title: title, choices: choices)
}

private func quotaMove(role: String, to option: String, epic: PanelEpic, can: QuotaCan) -> QuotaMove? {
    // the engine takes no `from` for the lead: its stop goes back through the reviewers, as a person's resume does
    let stage: String? = epic.preparing != nil || can.stage == false ? nil
        : epic.lead == true ? "review" : epic.stage == .review || epic.stage == .fix ? epic.stage?.rawValue : nil
    switch role {
    case "author": return QuotaMove(author: option, from: stage)
    case "reviewer": return QuotaMove(reviewer: option, from: stage)
    case "lead": return can.otherReviewers ? QuotaMove(lead: option, from: stage) : nil
    default: return can.otherReviewers ? QuotaMove(extraReviewers: [role: option], from: stage) : nil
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
    return Copy.epicsQuotaGoesOn(when: quotaAt(at, now: now, time: time, bundle: bundle, locale: locale), bundle: bundle, locale: locale)
}

// MARK: requests

/// Blocks: call it off the main thread.
public func waitForQuota(socketPath: String, repo: String, issue: Int) -> ResumeResult {
    guard let client = ControlClient.connect(path: socketPath, timeout: 45) else { return .stopped }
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

/// What the piece says when the wait or the move did not happen; nil when it did. The engine's own words say why a wait was refused.
public func quotaFailureWords(_ result: ResumeResult, waiting: Bool, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    if waiting, case .refused(let refusal) = result, refusal.has("epic.unknown") == false { return refusal.shown(bundle: bundle, locale: locale) }
    return resumeFailureWords(result, bundle: bundle, locale: locale)
}
