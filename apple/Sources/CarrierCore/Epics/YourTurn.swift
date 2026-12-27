import Foundation

// The Carrier home's Your turn section as plain values (docs/specs/macos-app-redesign.md, story 14): what needs the person,
// in order, each with the link its action opens. The view maps them one to one.

public struct YourTurnItem: Equatable {
    public enum Kind: Equatable {
        case problem, needsYou, ready
    }

    public var kind: Kind
    /// The epic's title; "Carrier" for the engine's own problem.
    public var title: String
    public var detail: String
    /// Clicking the row selects this; nil for the engine problem.
    public var selection: Selection?
    /// The word of the button that opens the epic at what it asks; nil is Open issue.
    public var action: String?
    /// The button leads to a box to write in: the only case that asks for the keyboard.
    public var focuses = false
    /// Open issue (needs you, of an engine that takes no answers). Only a web link survives `browserURL`.
    public var issueLink: URL?
    /// Why an epic that needs you does, for its colour.
    public var attention: Attention?
}

/// Order: the engine problem, then epics that need a person (most recent first), then finished epics in the snapshot's order.
/// Empty means nothing needs the person: the view shows `EmptyState.nothingNeedsYou`.
/// `canAnswer` and `quota`: what the running engine can be told; neither for a kept snapshot.
public func yourTurn(_ snapshot: PanelSnapshot, canAnswer: Bool = false, quota: QuotaCan = QuotaCan(), bundle: Bundle? = nil, locale: Locale = .current) -> [YourTurnItem] {
    func name(_ repo: String, _ issue: Int) -> String { "\(repo.split(separator: "/").last.map(String.init) ?? repo) #\(issue)" }
    func title(_ subject: EpicSubject) -> String { epicHeader(subject, bundle: bundle, locale: locale).title }

    let problem = snapshot.problem.map {
        YourTurnItem(kind: .problem, title: Copy.appName(bundle: bundle, locale: locale), detail: $0, selection: nil, action: nil, issueLink: nil)
    }
    // ponytail: recency is when the epic stopped, else its last activity, else its stage start; nothing better in the snapshot
    func stoppedAt(_ epic: PanelEpic) -> Int { epic.finishedAt ?? epic.lastActivityAt ?? epic.stageSince }
    let needsYou = snapshot.epics.filter(\.needsYou).sorted { stoppedAt($0) > stoppedAt($1) }.map { epic in
        var parts = [name(epic.repo, epic.issue), needsYouLine(epic, bundle: bundle, locale: locale)]
        if epic.blockers > 0 { parts.append(Copy.epicsBlockersOpen(count: epic.blockers, bundle: bundle, locale: locale)) }
        parts.append(agoLine(stoppedAt(epic), now: snapshot.now, bundle: bundle, locale: locale))
        let action = canAnswer ? rowAction(epic, quota: quota, stopping: snapshot.isStopping, now: snapshot.now, bundle: bundle, locale: locale) : nil
        return YourTurnItem(
            kind: .needsYou, title: title(.active(epic)), detail: parts.joined(separator: " · "),
            selection: .epic(repo: epic.repo, issue: epic.issue), action: action,
            focuses: [Copy.epicsYourTurnAnswer(bundle: bundle, locale: locale), Copy.epicsYourTurnDecide(bundle: bundle, locale: locale)].contains(action),
            issueLink: action == nil ? browserURL(epic.issueUrl) : nil,
            attention: Attention(kind: epic.needsHumanKind)
        )
    }
    let ready = snapshot.done.map { done in
        var parts = [name(done.repo, done.issue), EpicMenuState.ready.label(bundle: bundle, locale: locale)]
        if let pr = done.prNumber { parts.append(Copy.sidebarPr(number: String(pr), bundle: bundle, locale: locale)) }
        parts.append(agoLine(done.finishedAt, now: snapshot.now, bundle: bundle, locale: locale))
        return YourTurnItem(
            kind: .ready, title: title(.finished(done)), detail: parts.joined(separator: " · "),
            selection: .epic(repo: done.repo, issue: done.issue), action: Copy.epicsYourTurnSee(bundle: bundle, locale: locale), issueLink: nil
        )
    }
    return (problem.map { [$0] } ?? []) + needsYou + ready
}

/// Answer, Decide or Choose when the epic's page has that piece, See otherwise.
private func rowAction(_ epic: PanelEpic, quota: QuotaCan, stopping: Bool, now: Int, bundle: Bundle?, locale: Locale) -> String {
    switch epic.needsHumanKind {
    case "agent_needs_human", "triage_human": Copy.epicsYourTurnAnswer(bundle: bundle, locale: locale)
    case "review_limit" where epic.positions?.reviewer.blockers.isEmpty == false, "lead_limit" where epic.positions?.reviewer.blockers.isEmpty == false:
        Copy.epicsYourTurnDecide(bundle: bundle, locale: locale)
    case "usage_limit" where quotaPiece(epic, can: quota, running: stopping == false, now: now, name: { $0 }, bundle: bundle, locale: locale) != nil:
        Copy.epicsYourTurnChoose(bundle: bundle, locale: locale)
    default: Copy.epicsYourTurnSee(bundle: bundle, locale: locale)
    }
}

/// The kind, capitalised; an agent's question also says the engine's reason when it says more than the kind's name, and review limit the round.
/// An error, a disagreement and a quota stop give only their kind: the rest is on the epic's page, and here it would cut the age.
private func needsYouLine(_ epic: PanelEpic, bundle: Bundle?, locale: Locale) -> String {
    let kind = interventionLine(epic, bundle: bundle, locale: locale)
    var line = kind.prefix(1).uppercased() + kind.dropFirst()
    if epic.needsHumanKind == "review_limit", let round = epic.round { line += " (\(round)/\(epic.maxReviews))" }
    if Attention(kind: epic.needsHumanKind) != .error, ["review_limit", "lead_limit", "usage_limit"].contains(epic.needsHumanKind) == false, epic.needsHumanKind != nil, let reason = epic.shownNeedsHumanReason(bundle: bundle, locale: locale), reason.isEmpty == false, reason.lowercased() != kind.lowercased(), spaced(reason) != spaced(epic.needsHumanKind ?? "") {
        line += " · \(reason)"
    }
    return line
}

private func spaced(_ kind: String) -> String { kind.lowercased().replacingOccurrences(of: "_", with: " ") }
