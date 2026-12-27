import Foundation

// The sidebar's content as plain values: the groups, their rows and detail lines, the pill and the remembered grouping
// (docs/specs/macos-app-redesign.md, stories 11 and 12). The views map them one to one.

public enum GroupBy: String, CaseIterable {
    case status, repo
}

/// The grouping, the Sessions and Archive sorts and the unfolded section, kept in user defaults so they survive a relaunch.
public struct SidebarStore {
    /// How narrow and how wide the sidebar can be dragged, in points, and the width it opens at until the person moves it.
    public static let widthRange: ClosedRange<Double> = 280...800
    public static let defaultWidth = Preference.sidebarWidth.defaultValue

    let preferences: AppPreferences

    public init(defaults: UserDefaults = .standard) { preferences = AppPreferences(defaults: defaults) }

    public var groupBy: GroupBy {
        get { preferences.value(Preference.sidebarGroupBy) }
        nonmutating set { preferences.store(newValue, for: Preference.sidebarGroupBy) }
    }

    public var sessionSort: SessionSort {
        get { preferences.value(Preference.sidebarSessionSort) }
        nonmutating set { preferences.store(newValue, for: Preference.sidebarSessionSort) }
    }

    public var archiveSort: ArchiveSort {
        get { preferences.value(Preference.sidebarArchiveSort) }
        nonmutating set { preferences.store(newValue, for: Preference.sidebarArchiveSort) }
    }

    /// The width the person left the sidebar at, kept inside `widthRange`; `defaultWidth` until they move it.
    public var width: Double {
        get { Self.clamped(preferences.value(Preference.sidebarWidth)) }
        nonmutating set { preferences.store(Self.clamped(newValue), for: Preference.sidebarWidth) }
    }

    /// What the detail column keeps when the window is narrow: the sidebar gives way to it, down to `widthRange`'s minimum.
    public static let minDetailWidth: Double = 560

    /// The width the sidebar takes in a window `container` points wide when `wanted` is what the person left it at: inside `widthRange`, and no wider than leaves the detail `minDetailWidth`
    /// (the minimum wins in a window too narrow for both).
    public static func shownWidth(wanted: Double, container: Double) -> Double {
        let room = max(widthRange.lowerBound, min(widthRange.upperBound, container - minDetailWidth))
        return min(clamped(wanted), room)
    }

    /// `width` kept inside `widthRange`.
    public static func clamped(_ width: Double) -> Double { min(max(width, widthRange.lowerBound), widthRange.upperBound) }

    /// The slots total the engine last reported, for the bars of a stopped engine; nil until one was seen.
    public var slotsTotal: Int? {
        get { preferences.value(Preference.sidebarSlotsTotal) }
        nonmutating set { preferences.store(newValue, for: Preference.sidebarSlotsTotal) }
    }

    /// The unfolded section. Both folded is stored as "none"; a value that is not a section brings back Sessions.
    public var open: OpenSection? {
        get {
            let stored = preferences.value(Preference.sidebarOpen)
            return stored == "none" ? nil : OpenSection(rawValue: stored) ?? .sessions
        }
        nonmutating set { preferences.store(newValue?.rawValue ?? "none", for: Preference.sidebarOpen) }
    }
}

/// What a session row shows besides its title: each part is on until the person switches it off in Settings.
public struct SessionRowParts: Equatable {
    public var icon = true
    public var branch = true
    public var providers = true
    public var age = true
    /// The third line: the pull request's chip, and the lines the session changed.
    public var pullRequest = true
    public var diff = true

    public init(icon: Bool = true, branch: Bool = true, providers: Bool = true, age: Bool = true, pullRequest: Bool = true, diff: Bool = true) {
        (self.icon, self.branch, self.providers, self.age, self.pullRequest, self.diff) = (icon, branch, providers, age, pullRequest, diff)
    }
}

/// A session row as the view draws it: the title is always there, the rest follows `parts`. `workspace` is the second line's first
/// part, only outside the workspace order (`showsWorkspace`), where the group is not the workspace; the place goes with the branch switch.
public struct SessionRowContent: Equatable {
    public var showsIcon: Bool
    public var workspace: String?
    public var place: SessionPlace?
    public var age: String?
    public var providers: [String]
    /// The pull request's chip, and the lines changed, that the third line has (nil while switched off, or when the session has none or the host
    /// has not read them). The row has a third line when it has either; with neither it has two.
    public var pullRequest: SessionPullRequest?
    public var diff: SessionDiff?
    /// How many background processes the session has: the still mark at the right of the second line, none when it has none.
    public var processes: Int

    public var hasThirdLine: Bool { pullRequest != nil || diff != nil }

    public init(_ row: SessionRow, showsWorkspace: Bool, parts: SessionRowParts, now: Date) {
        showsIcon = parts.icon
        workspace = showsWorkspace ? row.workspace : nil
        place = parts.branch ? row.place : nil
        age = parts.age ? timeText(row.updatedAt, now: now) : nil
        providers = parts.providers ? row.providers : []
        pullRequest = parts.pullRequest ? row.pullRequest : nil
        diff = parts.diff ? row.diff : nil
        processes = row.processes.count
    }

    /// "2 background processes" for VoiceOver; nil with none.
    public func processesSpoken(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        processes > 0 ? Copy.sessionProcessesSpoken(count: processes, bundle: bundle, locale: locale) : nil
    }
}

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
        return ([title ?? name, said, kind, subtitle, detail, providers.map(agentName).joined(separator: " "), age]).filter { $0.isEmpty == false }.joined(separator: ", ")
    }

    public var selection: Selection { .epic(repo: repo, issue: issue) }
}

/// What a sidebar section's list says: it has rows, has nothing to list, or has rows but none match what was typed. `shown` is how
/// many rows the query leaves, `total` how many the list has without it.
public enum SidebarListState: Equatable {
    case rows, empty
    case noMatch(query: String)

    public init(shown: Int, of total: Int, query: String) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if shown > 0 {
            self = .rows
        } else if total > 0 && query.isEmpty == false {
            self = .noMatch(query: query)
        } else {
            self = .empty
        }
    }
}

public struct SidebarGroup: Equatable {
    public var title: String
    public var rows: [SidebarRow]
    /// Whether the group is collapsed until the user opens it: Finished.
    public var startsCollapsed = false
    /// The room Fleet has, on the group of what is working.
    public var room: Int?

    public var count: Int { rows.count }

    /// Shown on the group's header: "2", or "2 of 3" for the working ones.
    public func countLabel(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        room.map { Copy.sidebarGroupCountOf(count: count, total: max($0, count), bundle: bundle, locale: locale) } ?? "\(count)"
    }
}

/// What the user collapsed or expanded, by group title and grouping, kept while the app runs (not across launches). A group that
/// has no choice yet follows its `startsCollapsed`; a group that leaves the sidebar and returns keeps the choice made.
public struct SidebarCollapse: Equatable {
    private var chosen: [String: Bool] = [:]

    public init() {}

    public func isCollapsed(_ group: SidebarGroup, by groupBy: GroupBy) -> Bool {
        chosen[Self.key(group, groupBy)] ?? group.startsCollapsed
    }

    /// Whether the list shows `group` folded while `query` is typed: never, because every group left by a query has a match. The
    /// choice itself is kept, so clearing the query brings back what the user had.
    public func isCollapsed(_ group: SidebarGroup, by groupBy: GroupBy, query: String) -> Bool {
        query.trimmingCharacters(in: .whitespaces).isEmpty && isCollapsed(group, by: groupBy)
    }

    public mutating func toggle(_ group: SidebarGroup, by groupBy: GroupBy) {
        chosen[Self.key(group, groupBy)] = !isCollapsed(group, by: groupBy)
    }

    private static func key(_ group: SidebarGroup, _ groupBy: GroupBy) -> String { "\(groupBy.rawValue)/\(group.title)" }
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
        return kept.rows.isEmpty ? nil : kept
    }
}

/// `withFinished` adds the finished epics to the repository sections; the status grouping always has them as Finished.
private func allSidebarGroups(_ snapshot: PanelSnapshot, by groupBy: GroupBy, withFinished: Bool, off: Bool, bundle: Bundle?, locale: Locale) -> [SidebarGroup] {
    let titles = Dictionary(
        uniqueKeysWithValues: (snapshot.epics.map { (key($0.repo, $0.issue), $0.title) } + snapshot.queue.map { (key($0.repo, $0.issue), $0.title) })
    )
    func isSingle(_ labels: [String]?) -> Bool {
        func has(_ name: String) -> Bool { labels?.contains { $0.caseInsensitiveCompare(name) == .orderedSame } ?? false }
        return has(snapshot.labels?.triage ?? "carrier:triage") && has(snapshot.labels?.triageFull ?? "solve:triage:needs-shaping") == false
    }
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
        return row(.ended(epic), epic.status == .merged ? .done : .cancelled, words, age: ago(epic.finishedAt), single: isSingle(epic.labels), title: epic.title)
    }

    /// Which of the bar's stages an epic is on; a single issue builds after its triage.
    func stage(_ epic: PanelEpic, single: Bool) -> Int {
        if let preparing = epic.preparing { return preparing == "refine" ? 1 : 0 }
        if epic.lead == true { return 2 }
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
        let single = epic.preparing != nil || (isSingle(epic.labels) && (epic.slices?.total ?? 0) == 0)
        let at = stage(epic, single: single)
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
    let needsYou = snapshot.epics.filter { $0.status == .needsHuman }.map(active)
    let running = snapshot.epics.filter { $0.status == .running }.map(active)
    let waiting = snapshot.queue.enumerated().map {
        row(.queued($1, position: $0 + 1), .waiting, age: queueOrdinal($0 + 1, bundle: bundle, locale: locale), single: isSingle($1.labels))
    }
    let ready = snapshot.done.map {
        row(.finished($0), .ready, age: ago($0.finishedAt), single: isSingle($0.labels), title: $0.title, bar: SidebarBar(done: SidebarBar.stages))
    }

    switch groupBy {
    case .status:
        let working = off ? Copy.fleetOffHalfway(bundle: bundle, locale: locale) : Copy.sidebarGroupWorking(bundle: bundle, locale: locale)
        let next = snapshot.paused && off == false
            ? Copy.sidebarGroupPaused(bundle: bundle, locale: locale) : Copy.sidebarGroupUpNext(bundle: bundle, locale: locale)
        return [
            SidebarGroup(title: Copy.sidebarGroupNeedsAttention(bundle: bundle, locale: locale), rows: needsYou),
            SidebarGroup(title: Copy.sidebarGroupReadyForTest(bundle: bundle, locale: locale), rows: ready),
            SidebarGroup(title: working, rows: running, room: off ? nil : snapshot.slots.total),
            SidebarGroup(title: next, rows: waiting),
            SidebarGroup(title: Copy.sidebarGroupFinished(bundle: bundle, locale: locale), rows: finished, startsCollapsed: true),
        ].filter { $0.rows.isEmpty == false }
    case .repo:
        let byRepo = Dictionary(grouping: needsYou + running + waiting + ready + (withFinished ? finished : []), by: \.repo)
        return byRepo.keys.sorted { (shortName($0).lowercased(), $0) < (shortName($1).lowercased(), $1) }.map { repo in
            SidebarGroup(title: shortName(repo), rows: byRepo[repo]!.sorted { $0.issue < $1.issue })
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

/// The Carrier section's state, from what the app knows of the engine (docs/specs/sidebar-home-sessions-carrier.md).
public struct CarrierCardState: Equatable {
    public enum Kind: Equatable { case running, idle, paused, stopped, problem, connecting }

    public var kind: Kind
    /// Busy and total: present for running, paused and problem (when the engine answered), and for a stopped engine from the last
    /// total it reported (nothing busy); absent otherwise.
    public var slots: (busy: Int, total: Int)?

    /// The word of the pill.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch kind {
        case .running: Copy.sidebarRunning(bundle: bundle, locale: locale)
        case .idle: Copy.sidebarIdle(bundle: bundle, locale: locale)
        case .paused: Copy.sidebarPaused(bundle: bundle, locale: locale)
        case .stopped: Copy.sidebarStopped(bundle: bundle, locale: locale)
        case .problem: Copy.sidebarProblem(bundle: bundle, locale: locale)
        case .connecting: Copy.sidebarConnecting(bundle: bundle, locale: locale)
        }
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.kind == rhs.kind && lhs.slots?.busy == rhs.slots?.busy && lhs.slots?.total == rhs.slots?.total
    }
}

/// A problem reported by the snapshot wins over a pause: it is what the person has to look at. An engine that answers with no slot busy is
/// idle, and only one working an epic is running.
public func carrierCardState(_ state: ConnectionState?, lastTotal: Int? = nil) -> CarrierCardState {
    switch state {
    case .running(let snapshot)?:
        let kind: CarrierCardState.Kind = snapshot.problem != nil ? .problem : snapshot.paused ? .paused : snapshot.slots.busy > 0 ? .running : .idle
        return CarrierCardState(kind: kind, slots: (snapshot.slots.busy, snapshot.slots.total))
    case .incompatible?: return CarrierCardState(kind: .problem, slots: nil)
    case .stopped?: return CarrierCardState(kind: .stopped, slots: lastTotal.map { (0, $0) })
    case nil: return CarrierCardState(kind: .connecting, slots: nil)
    }
}

private func key(_ repo: String, _ issue: Int) -> String { "\(repo)#\(issue)" }

private func shortName(_ repo: String) -> String { repo.split(separator: "/").last.map(String.init) ?? repo }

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
    case "lead_limit": Copy.sidebarNeedLeadLimit(bundle: bundle, locale: locale)
    default: epic.shownNeedsHumanReason(bundle: bundle, locale: locale) ?? Copy.sidebarNeedYou(bundle: bundle, locale: locale)
    }
}
