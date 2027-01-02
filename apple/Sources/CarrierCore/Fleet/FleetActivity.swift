import Foundation

// What the Fleet activity shows, decided from a snapshot (docs/macos/fleet-activity.md). The extension that draws it gets this value and decides nothing.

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
        /// The epic's own title when `title` is a question, for VoiceOver; nil when `title` is the epic's.
        public var asker: String?
        /// How many lines the title may take: a stop's own takes one, so that its reason has two and there is room for a button.
        public var titleLines = 2
        /// The step in a word ("Review 2"), which closed is all there is to read: it names no project and no epic.
        public var step: String
        /// The step whole, where `step` is short for the screen ("Final") or is only a time; what VoiceOver says of it.
        public var name: String
        public var narrow: Narrow
        public var tone: Tone
        /// What is being done, as the epic's timeline says it; of a stop, why.
        public var line: String
        /// Of an epic that wants something of the person.
        public var button: Button?
        /// Of an epic that runs.
        public var steps: Steps?
        /// The step as VoiceOver says it, and how much is done.
        public var spoken: String

        /// The step in a row of the list: beside other epics a time alone does not say of what it is.
        public var rowStep: String { tone == .waiting ? name : step }
    }

    /// How far an epic that runs is: only the steps the engine's news say it has.
    public struct Steps: Codable, Hashable, Sendable {
        public struct Slices: Codable, Hashable, Sendable {
            public var done: Int
            public var total: Int
        }

        /// The steps before the current one, and the ones after it.
        public var done: Int
        public var toCome: Int
        /// Inside the current one; nil when it has none.
        public var slices: Slices?
        /// When it entered the current one: the system counts from it, with no news from the app.
        public var since: Date
        /// The person's "Tell states apart by shape", which the extension cannot read.
        public var byShape = false
    }

    /// It only opens something: nothing is answered, resumed or cancelled from the activity.
    public struct Button: Codable, Hashable, Sendable {
        public var title: String
        public var address: FleetAddress
    }

    /// What there is to show besides the lead when more than one epic is under way.
    public struct Several: Codable, Hashable, Sendable {
        /// One of the epics behind the lead, a line of the open list.
        public struct Row: Codable, Hashable, Sendable {
            /// The epic's own, of one that asks too.
            public var title: String
            public var step: String
            public var tone: Tone
            public var spoken: String
        }

        /// All of them, the lead and the ones without a row included.
        public var count: Int
        /// The same in words ("3 epics").
        public var title: String
        public var rows: [Row]
        /// "… and 2 more", which is all there is of the others when the lead has a button; nil when each has its row.
        public var more: String?
    }

    /// The epic the closed and the narrow forms speak of, and the first of the list.
    public var lead: Epic
    /// nil with one epic.
    public var several: Several?
    /// What a click outside a button opens: the epic it shows, or Fleet's home when it speaks of several.
    public var address = FleetAddress.home
    /// What it says in words once it is old, since the extension does not know the app's language.
    public var noNews: String

    /// What the open view's first row names: the repository of the epic it speaks of, or how many there are when it is a list that speaks of none.
    /// A lead with a button is named with several too, since its question does not say whose it is.
    public var place: String { lead.button == nil ? several?.title ?? lead.repo : lead.repo }
}

/// What the activity shows, and until when it can be believed with no news.
public struct FleetActivity: Equatable, Sendable {
    /// Half of the longest life macOS gives an activity. With the engine answering it is told again before this is over, so only one with no news grows old.
    static let believed: TimeInterval = 4 * 60 * 60

    /// How long an epic that needs the person, or that failed, stays after it stopped.
    static let stopStays: TimeInterval = 60 * 60
    static let readyStays: TimeInterval = 5 * 60

    public var content: FleetActivityContent
    /// When macOS marks it as old, which is all that says so if Carrier died.
    public var staleAt: Date
    /// When what it shows may be another with no news from the engine; nil when only its news change it.
    public var changesAt: Date?
}

/// nil when no epic is under way: there is no activity then. First an epic that needs the person, then one that failed, then whichever changed last;
/// one that needs the person or failed leaves an hour after it stopped, and one that is ready after five minutes.
/// `past`: what was heard before, `snapshot` included; with none, the one that changed last is the one the engine says entered its step last.
/// `byShape`: the person's "Tell states apart by shape".
public func fleetActivity(_ snapshot: PanelSnapshot, now: Date, past: FleetActivityPast = FleetActivityPast(), time: TimeFormat = .stored(), byShape: Bool = AppPreferences().statesByShape, bundle: Bundle? = nil, locale: Locale = .current) -> FleetActivity? {
    func listed(_ moment: Moment, _ repo: String, _ issue: Int, _ title: String?) -> Listed {
        let key = epicKey(repo, issue)
        // the stops are ordered by when they stopped
        let change = moment.rank < 2 ? nil : past.change(of: key)
        return Listed(moment: moment, key: key, title: epicTitle(title, repo: repo, issue: issue), change: change ?? .init(heard: moment.since, began: moment.since))
    }
    let all = snapshot.epics.map { epic in
        let moment =
            switch epic.status {
            case .running: Moment(epic: running(epic, byShape: byShape, bundle: bundle, locale: locale), address: address(epic.repo, epic.issue), rank: 2, since: Date(ms: epic.stageSince))
            case .needsHuman where epic.isWaiting: waiting(epic, now: now, time: time, bundle: bundle, locale: locale)
            case .needsHuman: stopped(epic, lostWait: past.lostWaits[stopKey(epic)], now: now, time: time, bundle: bundle, locale: locale)
            }
        return listed(moment, epic.repo, epic.issue, epic.title)
    } + snapshot.done.compactMap { done in ready(done, bundle: bundle, locale: locale).map { listed($0, done.repo, done.issue, done.title) } }
    let inOrder = all.filter { $0.moment.leavesAt.map { now < $0 } ?? true }.sorted(by: goesBefore)
    let shown = inOrder.map(\.moment)
    guard let first = shown.first else { return nil }
    return FleetActivity(
        content: FleetActivityContent(lead: first.epic, several: several(inOrder, bundle: bundle, locale: locale), address: shown.count == 1 ? first.address : .home, noNews: Copy.fleetActivityNoNews(bundle: bundle, locale: locale)), staleAt: now.addingTimeInterval(FleetActivity.believed),
        changesAt: shown.flatMap { $0.changes + [$0.leavesAt].compactMap { $0 } }.filter { now < $0 }.min()
    )
}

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
}

/// A moment among the others.
private struct Listed {
    var moment: Moment
    var key: String
    var title: String
    var change: FleetActivityPast.Change
}

/// Two that changed in the same news go by the engine's time, and with the same time by their name: the order never depends on the one they came in.
private func goesBefore(_ one: Listed, _ other: Listed) -> Bool {
    (one.moment.rank, other.change.heard, other.change.began, one.key) < (other.moment.rank, one.change.heard, one.change.began, other.key)
}

/// nil with one. A lead with a button leaves no room for rows: the others are only counted, and the view is never higher than macOS allows.
private func several(_ all: [Listed], bundle: Bundle?, locale: Locale) -> FleetActivityContent.Several? {
    guard all.count > 1 else { return nil }
    let rows = all[0].moment.epic.button == nil ? 2 : 0
    let left = all.count - 1 - rows
    return .init(
        count: all.count, title: Copy.fleetActivityEpics(count: all.count, bundle: bundle, locale: locale),
        rows: all.dropFirst().prefix(rows).map { .init(title: cut(flat($0.title), bytes: 120), step: $0.moment.epic.rowStep, tone: $0.moment.epic.tone, spoken: $0.moment.epic.spoken) },
        more: left > 0 ? Copy.epicsMenuMore(count: left, bundle: bundle, locale: locale) : nil)
}

/// One that waited for its quota and lost its time is taken for a wait while it may be a resume by hand on its way. After that it needs the person,
/// and its hour counts from the change: the engine keeps the time of the first stop, hours before maybe.
private func stopped(_ epic: PanelEpic, lostWait: FleetActivityPast.LostWait?, now: Date, time: TimeFormat, bundle: Bundle?, locale: Locale) -> Moment {
    guard let lostWait else { return stopped(epic, now: now, choice: nil, time: time, bundle: bundle, locale: locale) }
    let until = lostWait.heard.addingTimeInterval(FleetActivityPast.resumeTakes)
    guard now < until else { return stopped(epic, now: now, choice: lostWait.heard, time: time, bundle: bundle, locale: locale) }
    var epic = epic
    epic.resumeAt = lostWait.resumeAt
    var moment = waiting(epic, now: now, time: time, bundle: bundle, locale: locale)
    moment.changes.append(until)
    return moment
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
        line = errorCause(epic, bundle: bundle, locale: locale) ?? reason ?? Copy.notificationEpicNeedsAttentionBody(bundle: bundle, locale: locale)
    }
    var moment = Moment(
        epic: shown(
            epic.repo, title: title, titleLines: titleLines, step: failed ? Copy.sidebarFailed(bundle: bundle, locale: locale) : Copy.epicsStateNeedsAttention(bundle: bundle, locale: locale),
            symbol: failed ? "xmark.octagon.fill" : "exclamationmark.triangle.fill", tone: failed ? .failed : .needsYou, line: line, button: button),
        address: button.address, rank: failed ? 1 : 0, since: since, leavesAt: since.addingTimeInterval(FleetActivity.stopStays),
        changes: epic.quotaBackAt.map { changes(ofQuotaAt: Date(ms: $0), now: now, time: time) } ?? []
    )
    // the question has the two lines
    if titleLines == 2 { moment.epic.asker = cut(flat(epicTitle(epic.title, repo: epic.repo, issue: epic.issue)), bytes: 120) }
    return moment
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
    let line = [why, goesOn].compactMap { $0 }.joined(separator: " · ")
    return Moment(
        epic: shown(
            epic.repo, title: epicTitle(epic.title, repo: epic.repo, issue: epic.issue), titleLines: 1, step: step, name: why ?? Copy.fleetActivityWaits(bundle: bundle, locale: locale), spoken: line, symbol: "hourglass", tone: .waiting,
            line: line),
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
            done.repo, title: epicTitle(done.title, repo: done.repo, issue: done.issue), titleLines: 1, step: Copy.fleetActivityReady(bundle: bundle, locale: locale), name: Copy.epicsStateReady(bundle: bundle, locale: locale),
            symbol: "checkmark.seal.fill", tone: .ready,
            line: done.prNumber.map { Copy.notificationReadyBodyPullRequest(number: String($0), bundle: bundle, locale: locale) } ?? Copy.notificationReadyBodyDone(bundle: bundle, locale: locale), button: button),
        address: epic, rank: 2, since: since, leavesAt: since.addingTimeInterval(FleetActivity.readyStays)
    )
}

/// Fleet's home for a repository no address can name, which GitHub has none of.
private func address(_ repo: String, _ issue: Int) -> FleetAddress { FleetAddress.isRepo(repo) ? .epic(repo: repo, issue: issue) : .home }

private func epicTitle(_ title: String?, repo: String, issue: Int) -> String { title.flatMap { $0.isEmpty ? nil : $0 } ?? "\(shortName(repo)) #\(issue)" }

/// A question of several paragraphs is read as one.
private func flat(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

/// The value the extension draws, with each text cut so that it fits in what macOS carries.
private func shown(_ repo: String, title: String, titleLines: Int, step: String, name: String? = nil, spoken: String? = nil, symbol: String, tone: FleetActivityContent.Tone, line: String, button: FleetActivityContent.Button? = nil) -> FleetActivityContent.Epic {
    .init(repo: cut(shortName(repo), bytes: 200), title: cut(flat(title), bytes: 600), titleLines: titleLines, step: step, name: name ?? step, narrow: .symbol(symbol), tone: tone, line: cut(flat(line), bytes: 600), button: button, spoken: spoken ?? name ?? step)
}

/// Its steps are the ones of its timeline, as far as the snapshot knows them: Triage and Refine only while it is in them, Final only with a lead reviewer.
private func steps(_ epic: PanelEpic, byShape: Bool) -> FleetActivityContent.Steps {
    let fixesLead = epic.leadFix == true
    let kind = fixesLead ? .final : timelineKind(of: epic)
    let done =
        switch kind {
        case .review(let number): number
        case .final: 1 + (epic.round ?? 1)
        default: 0
        }
    // the next review looks at the fixes; an approval's suggestions get none
    let again = epic.stage == .fix && epic.blockers > 0 && (epic.round ?? 1) < epic.maxReviews
    let toCome = timelineKinds(after: kind, lead: epic.lead == true || fixesLead || epic.agents?.lead != nil, again: again)
    let slices = kind == .build ? epic.slices.flatMap { $0.total > 0 ? FleetActivityContent.Steps.Slices(done: min(max($0.done, 0), $0.total), total: $0.total) : nil } : nil
    return .init(done: done, toCome: toCome.count, slices: slices, since: Date(ms: epic.stageSince), byShape: byShape)
}

private func running(_ epic: PanelEpic, byShape: Bool, bundle: Bundle?, locale: Locale) -> FleetActivityContent.Epic {
    func noun(_ kind: Copy.EpicsTimelineNoun) -> String { Copy.epicsTimelineNoun(kind: kind, bundle: bundle, locale: locale) }
    let (step, narrow, line): (String, FleetActivityContent.Narrow, String) =
        switch timelineKind(of: epic) {
        case .triage: (noun(.triage), .symbol("line.3.horizontal.decrease"), Copy.epicsTimelineDeciding(bundle: bundle, locale: locale))
        case .refine: (noun(.refine), .symbol("pencil"), Copy.epicsTimelineSettling(bundle: bundle, locale: locale))
        case .final: (Copy.fleetActivityFinal(bundle: bundle, locale: locale), .symbol("magnifyingglass"), Copy.epicsTimelineLookingWhole(bundle: bundle, locale: locale))
        case .review where epic.stage == .fix:
            (
                Copy.epicsTimelineVerb(kind: .fix, bundle: bundle, locale: locale), .symbol("wrench.adjustable.fill"),
                // no blockers is the pass after an approval, for the suggestions, which the snapshot does not count
                epic.blockers > 0 ? Copy.epicsTimelineFixing(count: epic.blockers, bundle: bundle, locale: locale) : Copy.epicsTimelineAttending(count: 0, bundle: bundle, locale: locale)
            )
        case .review(let number):
            (
                Copy.epicsTimelineReview(number: number, bundle: bundle, locale: locale), .symbol("eye.fill"),
                number > 1 ? Copy.epicsTimelineCheckingFixes(count: epic.blockers, bundle: bundle, locale: locale) : Copy.epicsTimelineLooking(bundle: bundle, locale: locale)
            )
        default:
            if let slices = epic.slices, let count = slicesBadge(slices) {
                (
                    Copy.fleetActivityBuildSlices(done: slices.done, total: slices.total, bundle: bundle, locale: locale), .count(count),
                    Copy.epicsTimelineBuildingSlices(done: slices.done, total: slices.total, bundle: bundle, locale: locale)
                )
            } else {
                (noun(.build), .symbol("hammer.fill"), Copy.epicsTimelineMaking(bundle: bundle, locale: locale))
            }
        }
    let name = timelineKind(of: epic) == .final ? noun(.final) : step
    let steps = steps(epic, byShape: byShape)
    // the line says the slices in words, which the step has as "3/5"
    let spoken = [steps.slices != nil ? line : name, Copy.fleetActivityStepsDone(done: steps.done, total: steps.done + 1 + steps.toCome, bundle: bundle, locale: locale)]
    return .init(
        repo: cut(shortName(epic.repo), bytes: 200), title: cut(epicTitle(epic.title, repo: epic.repo, issue: epic.issue), bytes: 600),
        step: step, name: name, narrow: narrow, tone: .working, line: line, steps: steps, spoken: spoken.joined(separator: ", ")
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
