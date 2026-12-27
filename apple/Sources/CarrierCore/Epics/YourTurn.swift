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
    /// Open issue (needs you). Only a web link survives `browserURL`.
    public var issueLink: URL?
    /// Open PR (ready).
    public var prLink: URL?
    /// Why an epic that needs you does, for its colour.
    public var attention: Attention?
}

/// Order: the engine problem, then epics that need a person (most recent first), then finished epics in the snapshot's order.
/// Empty means nothing needs the person: the view shows `EmptyState.nothingNeedsYou`.
public func yourTurn(_ snapshot: PanelSnapshot, bundle: Bundle? = nil, locale: Locale = .current) -> [YourTurnItem] {
    func name(_ repo: String, _ issue: Int) -> String { "\(repo.split(separator: "/").last.map(String.init) ?? repo) #\(issue)" }
    func title(_ subject: EpicSubject) -> String { epicHeader(subject, bundle: bundle, locale: locale).title }

    let problem = snapshot.problem.map {
        YourTurnItem(kind: .problem, title: Copy.appName(bundle: bundle, locale: locale), detail: $0, selection: nil, issueLink: nil, prLink: nil)
    }
    // ponytail: recency is when the epic stopped, else its last activity, else its stage start; nothing better in the snapshot
    func stoppedAt(_ epic: PanelEpic) -> Int { epic.finishedAt ?? epic.lastActivityAt ?? epic.stageSince }
    let needsYou = snapshot.epics.filter { $0.status == .needsHuman }.sorted { stoppedAt($0) > stoppedAt($1) }.map { epic in
        var parts = [name(epic.repo, epic.issue), needsYouLine(epic, bundle: bundle, locale: locale)]
        if epic.blockers > 0 { parts.append(Copy.epicsBlockersOpen(count: epic.blockers, bundle: bundle, locale: locale)) }
        parts.append(agoLine(stoppedAt(epic), now: snapshot.now, bundle: bundle, locale: locale))
        return YourTurnItem(
            kind: .needsYou, title: title(.active(epic)), detail: parts.joined(separator: " · "),
            selection: .epic(repo: epic.repo, issue: epic.issue), issueLink: browserURL(epic.issueUrl), prLink: nil, attention: Attention(kind: epic.needsHumanKind)
        )
    }
    let ready = snapshot.done.map { done in
        var parts = [name(done.repo, done.issue), EpicMenuState.ready.label(bundle: bundle, locale: locale)]
        if let pr = done.prNumber { parts.append(Copy.sidebarPr(number: String(pr), bundle: bundle, locale: locale)) }
        parts.append(agoLine(done.finishedAt, now: snapshot.now, bundle: bundle, locale: locale))
        return YourTurnItem(
            kind: .ready, title: title(.finished(done)), detail: parts.joined(separator: " · "),
            selection: .epic(repo: done.repo, issue: done.issue), issueLink: nil, prLink: donePullURL(done).flatMap(browserURL)
        )
    }
    return (problem.map { [$0] } ?? []) + needsYou + ready
}

/// The kind, capitalised, then the engine's own reason when it says more than the kind's name; review limit also says the round.
/// An error gives only its kind: its cause and fix are on the card, and here they would cut the age.
private func needsYouLine(_ epic: PanelEpic, bundle: Bundle?, locale: Locale) -> String {
    let kind = interventionLine(epic, bundle: bundle, locale: locale)
    var line = kind.prefix(1).uppercased() + kind.dropFirst()
    if epic.needsHumanKind == "review_limit", let round = epic.round { line += " (\(round)/\(epic.maxReviews))" }
    if Attention(kind: epic.needsHumanKind) != .error, epic.needsHumanKind != nil, let reason = epic.shownNeedsHumanReason(bundle: bundle, locale: locale), reason.isEmpty == false, reason.lowercased() != kind.lowercased(), spaced(reason) != spaced(epic.needsHumanKind ?? "") {
        line += " · \(reason)"
    }
    return line
}

private func spaced(_ kind: String) -> String { kind.lowercased().replacingOccurrences(of: "_", with: " ") }
