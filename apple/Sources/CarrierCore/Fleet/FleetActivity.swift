import Foundation

// What the Fleet activity shows, decided from a snapshot (docs/macos/fleet.md#the-fleet-activity). The extension that draws it gets this value and decides nothing.

/// What the activity shows now. Plain and small: macOS carries it to another process and takes at most 4 KB.
public struct FleetActivityContent: Codable, Hashable, Sendable {
    /// The colour of a step, by what it means; the view has the colour itself.
    public enum Tone: String, Codable, Hashable, Sendable {
        case working, needsYou, failed, ready
        /// Stopped, and it goes on by itself: nothing to look at.
        case waiting
    }

    /// What is left of it beside another app's activity.
    public enum Narrow: Codable, Hashable, Sendable {
        /// An SF Symbol, drawn after the mark.
        case symbol(String)
        /// A count that fits only without the mark ("3/5").
        case count(String)
    }

    public struct Epic: Codable, Hashable, Sendable {
        /// The repository's name, never its owner.
        public var repo: String
        /// The epic's, or the question an agent asks.
        public var title: String
        /// How many lines the title may take: a stop's own takes one, so that its reason has two and there is room for a button.
        public var titleLines = 2
        /// The step in a word ("Review 2"), which closed is all there is to read: it names no project and no epic.
        public var step: String
        public var narrow: Narrow
        public var tone: Tone
        /// What is being done, as the epic's timeline says it; of a stop, why.
        public var line: String
        /// Of an epic that wants something of the person.
        public var button: Button?
    }

    /// It only opens something: nothing is answered, resumed or cancelled from the activity.
    public struct Button: Codable, Hashable, Sendable {
        public var title: String
        public var address: FleetAddress
    }

    /// The epic the closed and the narrow forms speak of.
    public var lead: Epic
    /// What a click outside a button opens: the epic it shows, or Fleet's home when it speaks of several.
    public var address = FleetAddress.home
}

/// What the activity shows, and until when it can be believed with no news.
public struct FleetActivity: Equatable, Sendable {
    /// Half of the longest life macOS gives an activity. An epic can stay for hours in one step and nothing is sent meanwhile, so a shorter one would grey an activity that is right.
    static let believed: TimeInterval = 4 * 60 * 60

    /// How long an epic that needs the person, or that failed, stays after it stopped.
    static let stopStays: TimeInterval = 60 * 60
    static let readyStays: TimeInterval = 5 * 60

    public var content: FleetActivityContent
    /// When macOS marks it as old, which is all that says so if Carrier died.
    public var staleAt: Date
    /// When what it shows may be another with no news from the engine; nil when only its news change it.
    public var changesAt: Date?
    /// The stops that want the person, while their hour lasts.
    public var stops: Set<String> = []
    /// The one of them that is shown first, if it is one: the only one the activity may open for, since it opens on that epic.
    public var leadStop: String?
}

/// nil when no epic is under way: there is no activity then. First an epic that needs the person, then one that failed, then whichever changed last;
/// one that needs the person or failed leaves an hour after it stopped, and one that is ready after five minutes.
/// `choices`: when each epic that waited for its quota was seen to need the person instead, by `stopKey`. The engine keeps the time of the first stop, hours before maybe, so its hour counts from there.
public func fleetActivity(_ snapshot: PanelSnapshot, now: Date, choices: [String: Date] = [:], time: TimeFormat = .stored(), bundle: Bundle? = nil, locale: Locale = .current) -> FleetActivity? {
    let all = snapshot.epics.map { epic in
        switch epic.status {
        case .running: Moment(epic: running(epic, bundle: bundle, locale: locale), address: address(epic.repo, epic.issue), rank: 2, since: Date(ms: epic.stageSince))
        case .needsHuman where epic.isWaiting: waiting(epic, now: now, time: time, bundle: bundle, locale: locale)
        case .needsHuman: stopped(epic, now: now, choice: choices[stopKey(epic)], time: time, bundle: bundle, locale: locale)
        }
    } + snapshot.done.compactMap { ready($0, bundle: bundle, locale: locale) }
    let shown = all.filter { $0.leavesAt.map { now < $0 } ?? true }
    guard let first = shown.min(by: { ($0.rank, $1.since) < ($1.rank, $0.since) }) else { return nil }
    return FleetActivity(
        content: FleetActivityContent(lead: first.epic, address: shown.count == 1 ? first.address : .home), staleAt: now.addingTimeInterval(FleetActivity.believed),
        changesAt: shown.flatMap { $0.changes + [$0.leavesAt].compactMap { $0 } }.filter { now < $0 }.min(), stops: Set(shown.compactMap(\.stop)), leadStop: first.stop
    )
}

/// Tells one stop of an epic from its next, and from the other epics'.
func stopKey(_ epic: PanelEpic) -> String { "\(epic.repo)#\(epic.issue) \(answerStop(epic))" }

/// One epic that may be shown, and its place among the others.
private struct Moment {
    var epic: FleetActivityContent.Epic
    var address: FleetAddress
    var rank: Int
    /// When it came to this, which is what orders the ones of a rank.
    var since: Date
    /// nil for one that stays until the engine says something else of it.
    var leavesAt: Date?
    /// The times at which its words are others.
    var changes: [Date] = []
    /// Tells one stop that wants the person from the next, of this epic and of the others.
    var stop: String?
}

private func stopped(_ epic: PanelEpic, now: Date, choice: Date?, time: TimeFormat, bundle: Bundle?, locale: Locale) -> Moment {
    let failed = Attention(kind: epic.needsHumanKind) == .error
    let since = choice ?? Date(ms: epic.finishedAt ?? epic.stageSince)
    var (title, titleLines) = (epicTitle(epic.title, repo: epic.repo, issue: epic.issue), 1)
    let reason = epic.shownNeedsHumanReason(bundle: bundle, locale: locale).flatMap { $0.isEmpty ? nil : $0 }
    let line: String
    let asks = ["agent_needs_human", "triage_human"].contains(epic.needsHumanKind)
    let button = FleetActivityContent.Button(title: asks ? Copy.fleetActivityAnswer(bundle: bundle, locale: locale) : Copy.fleetActivityOpen(bundle: bundle, locale: locale), address: address(epic.repo, epic.issue))
    switch epic.needsHumanKind {
    case "agent_needs_human" where reason != nil:
        (title, titleLines) = (reason!, 2)
        line = askerLine(stage: stoppedStage(epic), bundle: bundle, locale: locale)
    case "review_limit", "lead_limit":
        line = Copy.epicsAnswerDisagreeTitle(who: epic.needsHumanKind == "lead_limit" ? .lead : .other, bundle: bundle, locale: locale)
    case "usage_limit" where epic.stopParam("cause") != "serverError":
        line = quotaTitle(epic, account: Copy.epicsQuotaProvider(bundle: bundle, locale: locale), now: now.epochMilliseconds, time: time, bundle: bundle, locale: locale)
    default:
        line = errorWords(epic, bundle: bundle, locale: locale) ?? reason ?? Copy.notificationEpicNeedsAttentionBody(bundle: bundle, locale: locale)
    }
    return Moment(
        epic: shown(
            epic.repo, title: title, titleLines: titleLines, step: failed ? Copy.sidebarFailed(bundle: bundle, locale: locale) : Copy.epicsStateNeedsAttention(bundle: bundle, locale: locale),
            symbol: failed ? "xmark.octagon.fill" : "exclamationmark.triangle.fill", tone: failed ? .failed : .needsYou, line: line, button: button),
        address: button.address, rank: failed ? 1 : 0, since: since, leavesAt: since.addingTimeInterval(FleetActivity.stopStays),
        changes: epic.quotaBackAt.map { changes(ofQuotaAt: Date(ms: $0), now: now, time: time) } ?? [], stop: stopKey(epic) + (choice.map { " \($0.epochMilliseconds)" } ?? "")
    )
}

/// Stopped on its quota, and it goes on by itself: closed it says when, by the clock within a day and by the date after that, and no time once it has passed.
private func waiting(_ epic: PanelEpic, now: Date, time: TimeFormat, bundle: Bundle?, locale: Locale) -> Moment {
    let at = Date(ms: epic.resumeAt ?? 0)
    let noQuota = Copy.sidebarNoQuota(bundle: bundle, locale: locale)
    let step =
        if epic.held == true || at <= now {
            noQuota
        } else if at.timeIntervalSince(now) < day {
            clockTime(at, hours: time.hours, locale: time.locale, timeZone: time.timeZone)
        } else {
            at.formatted(Date.FormatStyle(locale: time.locale, timeZone: time.timeZone).day().month(.abbreviated))
        }
    let goesOn = goesOnLine(epic, now: now.epochMilliseconds, time: time, bundle: bundle, locale: locale)
    // a server error is filed as a quota stop and is not one
    let why = epic.stopParam("cause") == "serverError" ? nil : noQuota
    return Moment(
        epic: shown(
            epic.repo, title: epicTitle(epic.title, repo: epic.repo, issue: epic.issue), titleLines: 1, step: step, symbol: "hourglass", tone: .waiting,
            line: [why, goesOn].compactMap { $0 }.joined(separator: " · ")),
        address: address(epic.repo, epic.issue), rank: 2, since: Date(ms: epic.finishedAt ?? epic.stageSince), changes: changes(ofQuotaAt: at, now: now, time: time)
    )
}

private let day: TimeInterval = 24 * 60 * 60

/// When the words of a quota that is back at `at` are others: then, a day before, and at midnight, which makes tomorrow today.
private func changes(ofQuotaAt at: Date, now: Date, time: TimeFormat) -> [Date] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = time.timeZone
    let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)).flatMap { $0 < at ? $0 : nil }
    return [at, at.addingTimeInterval(-day), midnight].compactMap { $0 }
}

private func ready(_ done: PanelSnapshot.DoneEpic, bundle: Bundle?, locale: Locale) -> Moment? {
    guard let since = done.finishedAt.map({ Date(ms: $0) }) else { return nil }
    let epic = address(done.repo, done.issue)
    let button: FleetActivityContent.Button =
        if done.prNumber != nil, case .epic(let repo, let issue) = epic {
            .init(title: Copy.epicsTimelineOpenPr(bundle: bundle, locale: locale), address: .pullRequest(repo: repo, issue: issue))
        } else {
            .init(title: Copy.fleetActivityOpen(bundle: bundle, locale: locale), address: epic)
        }
    return Moment(
        epic: shown(
            done.repo, title: epicTitle(done.title, repo: done.repo, issue: done.issue), titleLines: 1, step: Copy.fleetActivityReady(bundle: bundle, locale: locale),
            symbol: "checkmark.seal.fill", tone: .ready,
            line: done.prNumber.map { Copy.notificationReadyBodyPullRequest(number: String($0), bundle: bundle, locale: locale) } ?? Copy.notificationReadyBodyDone(bundle: bundle, locale: locale), button: button),
        address: epic, rank: 2, since: since, leavesAt: since.addingTimeInterval(FleetActivity.readyStays)
    )
}

/// Fleet's home for a repository no address can name, which GitHub has none of.
private func address(_ repo: String, _ issue: Int) -> FleetAddress { FleetAddress.isRepo(repo) ? .epic(repo: repo, issue: issue) : .home }

private func epicTitle(_ title: String?, repo: String, issue: Int) -> String { title.flatMap { $0.isEmpty ? nil : $0 } ?? "\(shortName(repo)) #\(issue)" }

/// The value the extension draws, with each text cut so that it fits in what macOS carries.
private func shown(_ repo: String, title: String, titleLines: Int, step: String, symbol: String, tone: FleetActivityContent.Tone, line: String, button: FleetActivityContent.Button? = nil) -> FleetActivityContent.Epic {
    // a question of several paragraphs is read as one
    func flat(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    return .init(repo: cut(shortName(repo), bytes: 200), title: cut(flat(title), bytes: 600), titleLines: titleLines, step: step, narrow: .symbol(symbol), tone: tone, line: cut(flat(line), bytes: 600), button: button)
}

private func running(_ epic: PanelEpic, bundle: Bundle?, locale: Locale) -> FleetActivityContent.Epic {
    func noun(_ kind: Copy.EpicsTimelineNoun) -> String { Copy.epicsTimelineNoun(kind: kind, bundle: bundle, locale: locale) }
    let (step, narrow, line): (String, FleetActivityContent.Narrow, String) =
        if epic.preparing == "triage" {
            (noun(.triage), .symbol("line.3.horizontal.decrease"), Copy.epicsTimelineDeciding(bundle: bundle, locale: locale))
        } else if epic.preparing == "refine" {
            (noun(.refine), .symbol("pencil"), Copy.epicsTimelineSettling(bundle: bundle, locale: locale))
        } else if epic.lead == true {
            (Copy.fleetActivityFinal(bundle: bundle, locale: locale), .symbol("magnifyingglass"), Copy.epicsTimelineLookingWhole(bundle: bundle, locale: locale))
        } else if epic.stage == .fix {
            (
                Copy.epicsTimelineVerb(kind: .fix, bundle: bundle, locale: locale), .symbol("wrench.adjustable.fill"),
                // no blockers is the pass after an approval, for the suggestions, which the snapshot does not count
                epic.blockers > 0 ? Copy.epicsTimelineFixing(count: epic.blockers, bundle: bundle, locale: locale) : Copy.epicsTimelineAttending(count: 0, bundle: bundle, locale: locale)
            )
        } else if epic.stage == .review {
            (
                Copy.epicsTimelineReview(number: epic.round ?? 1, bundle: bundle, locale: locale), .symbol("eye.fill"),
                (epic.round ?? 1) > 1 ? Copy.epicsTimelineCheckingFixes(count: epic.blockers, bundle: bundle, locale: locale) : Copy.epicsTimelineLooking(bundle: bundle, locale: locale)
            )
        } else if let slices = epic.slices, let count = slicesBadge(slices) {
            (
                Copy.fleetActivityBuildSlices(done: slices.done, total: slices.total, bundle: bundle, locale: locale), .count(count),
                Copy.epicsTimelineBuildingSlices(done: slices.done, total: slices.total, bundle: bundle, locale: locale)
            )
        } else {
            (noun(.build), .symbol("hammer.fill"), Copy.epicsTimelineMaking(bundle: bundle, locale: locale))
        }
    return .init(
        repo: cut(shortName(epic.repo), bytes: 200), title: cut(epicTitle(epic.title, repo: epic.repo, issue: epic.issue), bytes: 600),
        step: step, narrow: narrow, tone: .working, line: line
    )
}

/// `text` in at most `bytes` of UTF-8, which is what the limit of 4 KB counts, with its end cut at a whole character.
private func cut(_ text: String, bytes: Int) -> String {
    guard text.utf8.count > bytes else { return text }
    var kept = "", room = bytes - "…".utf8.count
    for character in text {
        room -= character.utf8.count
        if room < 0 { break }
        kept.append(character)
    }
    return kept + "…"
}
