import Foundation

// The epics of the Fleet section as plain values: the groups, their rows and what each row says.

/// The four stages a row's bar stands for: preparing or building, review, final review, ready for test.
public struct SidebarBar: Equatable {
    public static let stages = 4
    public var done: Int
    /// The one after `done` is where an agent is, or where it stopped.
    public var current = false
    public var stopped = false
}

public struct SidebarRow: Equatable {
    public var repo: String
    public var issue: Int
    public var state: EpicMenuState
    /// The epic's title; nil while the engine has none, and the view then shows `name` in its place.
    public var title: String?
    /// The repository's name, never its owner.
    public var name: String
    /// An issue Fleet prepared and builds on its own, with no tickets.
    public var single: Bool
    /// The third line's words: the step it is on, or why it stopped; empty when the group says it all.
    public var detail: String
    public var bar: SidebarBar?
    /// The harnesses of the agents on it now, each once; empty when nobody is or the engine does not say.
    public var providers: [String]
    /// On the right of the first line: how long ago, the place in line, or what it wants of the person; empty when the engine has no time.
    public var age: String
    /// Only for a stuck epic: decides the colour of `age` and of the bar.
    public var attention: Attention?
    /// What opens when the pointer rests on the row.
    public var card: EpicCard
    /// It was running when Fleet was stopped.
    public var halfway = false

    /// The second line. A String, so the number never takes a thousands separator.
    public var subtitle: String { "\(name) · #\(issue)" }

    /// What VoiceOver says of the row: what its marks show, in words.
    public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let said = halfway ? Copy.sidebarStopped(bundle: bundle, locale: locale) : state.label(bundle: bundle, locale: locale)
        let kind = single ? Copy.sidebarSingleIssue(bundle: bundle, locale: locale) : ""
        return ([title ?? name, said, kind, subtitle, detail == said ? "" : detail, providers.map(agentName).joined(separator: " "), age]).filter { $0.isEmpty == false }.joined(separator: ", ")
    }

    public var selection: Selection { .epic(repo: repo, issue: issue) }
}

/// The groups for `snapshot`, each hidden when empty. By status: needs you, ready for test, working, up next and finished (collapsed),
/// rows in the snapshot's order, finished ones newest first as the engine sends them.
/// By repository: sections ordered by name, rows by issue number, with no finished epics.
/// A non-empty `query` keeps the rows whose title, issue number (with or without `#`) or `owner/name` contain it, ignoring case, and
/// hides the groups left empty; an empty one changes nothing. Grouped by repository, a query also looks through the finished epics,
/// so they are reachable in both groupings.
/// `off`: Fleet is stopped and the snapshot is the kept one, so what was running is left halfway and has no age.
public func sidebarGroups(_ snapshot: PanelSnapshot, by groupBy: GroupBy, query: String = "", off: Bool = false, bundle: Bundle? = nil, locale: Locale = .current) -> [SidebarGroup] {
    let needle = query.trimmingCharacters(in: .whitespaces)
    let groups = allSidebarGroups(snapshot, by: groupBy, withFinished: needle.isEmpty == false, off: off, bundle: bundle, locale: locale)
    guard needle.isEmpty == false else { return groups }
    let number = needle.hasPrefix("#") ? String(needle.dropFirst()) : needle
    func matches(_ row: SidebarRow) -> Bool {
        (row.title?.localizedCaseInsensitiveContains(needle) ?? false) || row.repo.localizedCaseInsensitiveContains(needle)
            || (number.isEmpty == false && String(row.issue).contains(number))
    }
    return groups.compactMap { group in
        var kept = group
        kept.rows = group.rows.filter(matches)
        // the slots count every epic at work, not the ones found
        kept.room = nil
        return kept.rows.isEmpty ? nil : kept
    }
}

/// `withFinished` adds the finished epics to the repository sections; the status grouping always has them as Finished.
private func allSidebarGroups(_ snapshot: PanelSnapshot, by groupBy: GroupBy, withFinished: Bool, off: Bool, bundle: Bundle?, locale: Locale) -> [SidebarGroup] {
    let titles = Dictionary(
        uniqueKeysWithValues: (snapshot.epics.map { (key($0.repo, $0.issue), $0.title) } + snapshot.queue.map { (key($0.repo, $0.issue), $0.title) })
    )
    func row(
        _ subject: EpicSubject, _ state: EpicMenuState, _ detail: String = "", age: String, single: Bool, title own: String? = nil, bar: SidebarBar? = nil,
        providers: [String] = [], attention: Attention? = nil
    ) -> SidebarRow {
        let (repo, issue) = (subject.repo, subject.issue)
        let title = (own ?? titles[key(repo, issue)].flatMap { $0 }).flatMap { $0.isEmpty ? nil : $0 }
        return SidebarRow(
            repo: repo, issue: issue, state: state, title: title, name: shortName(repo), single: single, detail: detail, bar: bar, providers: providers,
            age: age, attention: attention, card: epicCard(subject, now: snapshot.now, off: off)
        )
    }
    func ago(_ time: Int?) -> String { time.map { timeText(Date(ms: $0), now: Date(ms: snapshot.now), bundle: bundle) } ?? "" }
    let finished = snapshot.finished.map { epic in
        let words = epic.status == .merged
            ? sentenceCased(Copy.sidebarMerged(bundle: bundle, locale: locale))
            : epic.cancelReason.flatMap { $0.isEmpty ? nil : $0 } ?? sentenceCased(Copy.sidebarCancelled(bundle: bundle, locale: locale))
        return row(.ended(epic), epic.status == .merged ? .done : .cancelled, words, age: ago(epic.finishedAt), single: epic.single == true, title: epic.title)
    }

    /// Which of the bar's stages an epic is on: preparing is the first, and a single issue builds after its triage.
    func stage(_ epic: PanelEpic, single: Bool) -> Int {
        if epic.preparing != nil { return 0 }
        if epic.lead == true || epic.leadFix == true { return 2 }
        return epic.stage == .review || epic.stage == .fix ? 1 : single ? 1 : 0
    }
    /// The agents on it now; between two runs, stopped or with Fleet off, the one of its stage.
    func providers(_ epic: PanelEpic) -> [String] {
        var names = (snapshot.sessions ?? []).filter { $0.repo == epic.repo && $0.issue == epic.issue }.map(\.harness)
        if names.isEmpty, epic.lead != true, let agents = epic.agents { names = [(epic.stage == .review ? agents.reviewer : agents.author).harness] }
        var seen: Set<String> = []
        return names.filter { providerIconURL($0) != nil && seen.insert($0).inserted }
    }
    func active(_ epic: PanelEpic) -> SidebarRow {
        let single = epic.single == true
        let at = stage(epic, single: single)
        if let line = goesOnLine(epic, now: snapshot.now, bundle: bundle, locale: locale) {
            var waiting = row(
                .active(epic), .waiting, off ? Copy.fleetOffStoppedAt(stage: runningLine(epic, bundle: bundle, locale: locale), bundle: bundle, locale: locale) : line,
                age: off ? "" : ago(epic.finishedAt), single: single, bar: SidebarBar(done: at, current: off == false), providers: providers(epic))
            waiting.halfway = off
            return waiting
        }
        guard epic.status == .needsHuman else {
            let line = runningLine(epic, bundle: bundle, locale: locale)
            var working = row(
                .active(epic), .running, off ? Copy.fleetOffStoppedAt(stage: line, bundle: bundle, locale: locale) : sentenceCased(line),
                age: off ? "" : ago(epic.stageSince), single: single, bar: SidebarBar(done: at, current: true), providers: providers(epic))
            working.halfway = off
            return working
        }
        let attention = Attention(kind: epic.needsHumanKind)
        return row(
            .active(epic), .needsYou, stoppedLine(epic, bundle: bundle, locale: locale), age: asksWord(epic, bundle: bundle, locale: locale), single: single,
            bar: SidebarBar(done: at, stopped: true), providers: providers(epic), attention: attention)
    }
    let needsYou = snapshot.epics.filter(\.needsYou).map(active)
    let atWork = snapshot.epics.filter { $0.status == .running }.map(active)
    // what waits for its quota is under way, and holds no slot
    let running = atWork + snapshot.epics.filter(\.isWaiting).map(active)
    let waiting = snapshot.queue.enumerated().map {
        row(.queued($1, position: $0 + 1), .waiting, age: queueOrdinal($0 + 1, bundle: bundle, locale: locale), single: $1.single == true)
    }
    let ready = snapshot.done.map {
        // grouped by repository no header says it, and colour alone would
        row(.finished($0), .ready, groupBy == .repo ? EpicMenuState.ready.label(bundle: bundle, locale: locale) : "", age: ago($0.finishedAt), single: $0.single == true, title: $0.title, bar: SidebarBar(done: SidebarBar.stages))
    }

    switch groupBy {
    case .status:
        let working = off ? Copy.fleetOffHalfway(bundle: bundle, locale: locale) : Copy.sidebarGroupWorking(bundle: bundle, locale: locale)
        let next = off ? Copy.sidebarGroupUpNext(bundle: bundle, locale: locale)
            : snapshot.isStopping ? Copy.sidebarGroupStopping(bundle: bundle, locale: locale)
            : snapshot.paused ? Copy.sidebarGroupPaused(bundle: bundle, locale: locale) : Copy.sidebarGroupUpNext(bundle: bundle, locale: locale)
        return [
            SidebarGroup(id: "needsYou", title: Copy.sidebarGroupNeedsAttention(bundle: bundle, locale: locale), rows: needsYou),
            SidebarGroup(id: "ready", title: Copy.sidebarGroupReadyForTest(bundle: bundle, locale: locale), rows: ready),
            SidebarGroup(id: "working", title: working, rows: running, room: off ? nil : snapshot.slots.total, resting: running.count - atWork.count),
            SidebarGroup(id: "upNext", title: next, rows: waiting),
            SidebarGroup(id: "finished", title: Copy.sidebarGroupFinished(bundle: bundle, locale: locale), rows: finished, startsCollapsed: true),
        ].filter { $0.rows.isEmpty == false }
    case .repo:
        let byRepo = Dictionary(grouping: needsYou + running + waiting + ready + (withFinished ? finished : []), by: \.repo)
        return byRepo.keys.sorted { (shortName($0).lowercased(), $0) < (shortName($1).lowercased(), $1) }.map { repo in
            SidebarGroup(id: repo, title: shortName(repo), rows: byRepo[repo]!.sorted { $0.issue < $1.issue })
        }
    }
}

/// What a stuck epic wants of the person, in two words.
private func asksWord(_ epic: PanelEpic, bundle: Bundle?, locale: Locale) -> String {
    switch epic.needsHumanKind {
    case "agent_needs_human", "triage_human": Copy.sidebarAsks(bundle: bundle, locale: locale)
    case "review_limit", "lead_limit": Copy.sidebarDecide(bundle: bundle, locale: locale)
    case "usage_limit": Copy.sidebarNoQuota(bundle: bundle, locale: locale)
    default:
        Attention(kind: epic.needsHumanKind) == .error
            ? Copy.sidebarFailed(bundle: bundle, locale: locale) : sentenceCased(Copy.sidebarNeedYou(bundle: bundle, locale: locale))
    }
}

/// Where a stuck epic stopped, by the step's name; a failure and a kind the app does not know say why.
private func stoppedLine(_ epic: PanelEpic, bundle: Bundle?, locale: Locale) -> String {
    func noun(_ kind: Copy.EpicsTimelineNoun) -> String { Copy.epicsTimelineNoun(kind: kind, bundle: bundle, locale: locale) }
    switch epic.needsHumanKind {
    case "review_limit":
        return Copy.sidebarNoAgreement(count: epic.round ?? epic.maxReviews, bundle: bundle, locale: locale)
    case "agent_needs_human", "triage_human", "usage_limit":
        if let preparing = epic.preparing { return noun(preparing == "refine" ? .refine : .triage) }
        if epic.needsHumanKind == "triage_human" { return noun(.triage) }
        if epic.lead == true { return noun(.final) }
        guard epic.stage == .review || epic.stage == .fix else { return noun(.build) }
        return Copy.epicsTimelineReview(number: epic.round ?? 1, bundle: bundle, locale: locale)
    default:
        return sentenceCased(interventionLine(epic, bundle: bundle, locale: locale))
    }
}

/// "1st", "2nd": a row's place in line.
private func queueOrdinal(_ position: Int, bundle: Bundle?, locale: Locale) -> String {
    let kind: Copy.SidebarQueuePlace = switch (position % 10, position % 100) {
    case (_, 11...13): .other
    case (1, _): .one
    case (2, _): .two
    case (3, _): .few
    default: .other
    }
    return Copy.sidebarQueuePlace(kind: kind, place: String(position), bundle: bundle, locale: locale)
}

private func key(_ repo: String, _ issue: Int) -> String { "\(repo)#\(issue)" }

/// "web" of "acme/web".
func shortName(_ repo: String) -> String { repo.split(separator: "/").last.map(String.init) ?? repo }

/// The step an epic is on, by the timeline's names, lower case: "building · 3 of 5", "reviewing · 2 of 5", "fixing · 2 changes".
func runningLine(_ epic: PanelEpic, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    func lower(_ word: String) -> String { word.prefix(1).lowercased() + word.dropFirst() }
    if let preparing = epic.preparing {
        return lower(Copy.epicsTimelineVerb(kind: preparing == "refine" ? .refine : .triage, bundle: bundle, locale: locale))
    }
    if epic.lead == true { return lower(Copy.epicsTimelineNoun(kind: .final, bundle: bundle, locale: locale)) }
    let stage = stageName(epic.stage, bundle: bundle, locale: locale)
    if epic.stage == .fix && epic.blockers > 0 { return "\(stage) · \(Copy.epicsTimelineChanges(count: epic.blockers, bundle: bundle, locale: locale))" }
    if let round = epic.round { return Copy.sidebarStageRound(stage: stage, round: round, max: epic.maxReviews, bundle: bundle, locale: locale) }
    if let slices = epic.slices, slices.total > 0 { return Copy.sidebarStageSlices(stage: stage, done: slices.done, total: slices.total, bundle: bundle, locale: locale) }
    return stage
}

/// Lower case, as the sidebar's detail line; Your turn capitalises it.
func interventionLine(_ epic: PanelEpic, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch epic.needsHumanKind {
    case "review_limit": Copy.sidebarNeedReviewLimit(bundle: bundle, locale: locale)
    case "agent_needs_human", "triage_human": Copy.sidebarNeedAgentNeedsHuman(bundle: bundle, locale: locale)
    case "retries_exhausted": Copy.sidebarNeedRetriesExhausted(bundle: bundle, locale: locale)
    case "timeout": Copy.sidebarNeedTimeout(bundle: bundle, locale: locale)
    case "auth": Copy.sidebarNeedAuth(bundle: bundle, locale: locale)
    case "workspace": Copy.sidebarNeedWorkspace(bundle: bundle, locale: locale)
    case "pr_invalid": Copy.sidebarNeedPrInvalid(bundle: bundle, locale: locale)
    case "skill_missing": Copy.sidebarNeedSkillMissing(bundle: bundle, locale: locale)
    case "reviewers_failed": Copy.sidebarNeedReviewersFailed(bundle: bundle, locale: locale)
    case "engine_error": Copy.sidebarNeedEngineError(bundle: bundle, locale: locale)
    case "lead_limit": Copy.sidebarNeedLeadLimit(bundle: bundle, locale: locale)
    // a server error is filed as a quota stop and is not one: it keeps the engine's words
    case "usage_limit" where epic.stopParam("cause") != "serverError": Copy.sidebarNoQuota(bundle: bundle, locale: locale).lowercased()
    default: epic.shownNeedsHumanReason(bundle: bundle, locale: locale) ?? Copy.sidebarNeedYou(bundle: bundle, locale: locale)
    }
}
