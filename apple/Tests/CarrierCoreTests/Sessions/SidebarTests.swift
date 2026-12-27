import Foundation
import Testing
@testable import CarrierCore

private func epic(
    _ repo: String, _ issue: Int, _ status: PanelEpic.Status = .running, stage: PanelEpic.Stage? = .ship, round: Int? = nil,
    slices: PanelEpic.Slices? = nil, kind: String? = nil, reason: String? = nil, title: String? = nil
) -> PanelEpic {
    var epic = PanelEpic(
        repo: repo, issue: issue, status: status, stage: stage, round: round, maxReviews: 5, blockers: 0, stageSince: 0,
        lastActivityAt: nil, issueUrl: "https://example.test/\(issue)", prUrl: nil, lastError: nil, needsHumanReason: reason,
        slices: slices, executionId: nil
    )
    epic.needsHumanKind = kind
    epic.title = title
    return epic
}

private func snapshot(
    _ epics: [PanelEpic] = [], queue: [PanelSnapshot.QueuedEpic] = [], done: [PanelSnapshot.DoneEpic] = [], busy: Int = 0, total: Int = 3
) -> PanelSnapshot {
    PanelSnapshot(
        now: 125_000, slots: .init(busy: busy, total: total), queue: queue, epics: epics, startedAt: 0, repos: 1, nextCheckAt: nil,
        problem: nil, paused: false, done: done
    )
}

private func queued(_ repo: String, _ issue: Int) -> PanelSnapshot.QueuedEpic { .init(repo: repo, issue: issue, title: nil, queuedAt: nil) }

private func groups(_ snapshot: PanelSnapshot, by: GroupBy = .status) -> [SidebarGroup] {
    sidebarGroups(snapshot, by: by, bundle: english.bundle, locale: english.locale)
}

private func rows(_ epics: [PanelEpic], sessions: [PanelSnapshot.Session]? = nil) -> [SidebarRow] {
    var all = snapshot(epics)
    all.sessions = sessions
    return groups(all).flatMap(\.rows)
}

private func session(_ issue: Int, _ harness: String) -> PanelSnapshot.Session {
    .init(executionId: UUID().uuidString, repo: "a/b", issue: issue, stage: .review, round: 1, harness: harness, model: "m", startedAt: 0, last: nil)
}

@Test func eachStateHasItsGroupRowAndDetailLine() throws {
    let all = snapshot(
        [
            epic("acme/web", 1, stage: .ship, slices: .init(done: 3, total: 5)),
            epic("acme/web", 2, stage: .review, round: 2, slices: .init(done: 5, total: 5)),
            epic("acme/api", 3, .needsHuman, stage: .fix, round: 5, kind: "review_limit"),
        ],
        queue: [queued("acme/api", 4)],
        done: [.init(repo: "acme/web", issue: 2244, prNumber: 9, finishedAt: 5_000, executionId: nil, title: "Logo in the menu bar")]
    )
    let found = groups(all)
    #expect(found.map(\.title) == ["Needs you", "Ready for test", "Working", "Up next"])
    #expect(found.map { $0.countLabel(bundle: english.bundle, locale: english.locale) } == ["1", "1", "2 of 3", "1"])
    #expect(found[0].rows.map(\.detail) == ["5 reviews, no agreement"] && found[0].rows.map(\.age) == ["You decide"])
    #expect(found[0].rows[0].bar == SidebarBar(done: 1, stopped: true))
    #expect(found[2].rows.map(\.detail) == ["Building · 3 of 5", "Reviewing · 2 of 5"])
    #expect(found[2].rows.map(\.bar) == [SidebarBar(done: 0, current: true), SidebarBar(done: 1, current: true)])
    #expect(found[3].rows.map(\.age) == ["1st"] && found[3].rows[0].bar == nil && found[3].rows[0].detail == "")
    let ready = found[1].rows[0]
    #expect(ready.title == "Logo in the menu bar" && ready.subtitle == "web · #2244" && ready.bar == SidebarBar(done: 4) && ready.age == "2m")
    let first = try #require(found[0].rows.first)
    #expect(first.subtitle == "api · #3" && first.state == .needsYou && first.selection == .epic(repo: "acme/api", issue: 3))
}

@Test func aStuckRowSaysWhatItWantsAndWhereItStoppedOrWhy() {
    func said(_ kind: String?, stage: PanelEpic.Stage = .ship, round: Int? = nil, reason: String? = nil) -> [String] {
        let row = rows([epic("a/b", 1, .needsHuman, stage: stage, round: round, kind: kind, reason: reason)])[0]
        return [row.age, row.detail]
    }
    #expect(said("agent_needs_human") == ["Asks you", "Build"])
    #expect(said("agent_needs_human", stage: .review, round: 3) == ["Asks you", "Review 3"])
    #expect(said("triage_human") == ["Asks you", "Triage"])
    #expect(said("usage_limit") == ["No quota", "Build"])
    #expect(said("lead_limit") == ["You decide", "Lead review limit reached"])
    #expect(said("timeout") == ["Failed", "Timed out"])
    #expect(said("something_new", reason: "the engine's words") == ["Needs you", "The engine's words"])
    #expect(said(nil) == ["Needs you", "Needs you"])
}

@Test func aRunningRowNamesItsStepAndNeverTheEnginesStage() {
    var refine = epic("a/b", 2)
    refine.preparing = "refine"
    var triage = epic("a/b", 3)
    triage.preparing = "triage"
    var lead = epic("a/b", 4, stage: .review, round: 2)
    lead.lead = true
    var fixing = epic("a/b", 5, stage: .fix, round: 2)
    fixing.blockers = 2
    let found = rows([epic("a/b", 1, stage: nil), refine, triage, lead, fixing, epic("a/b", 6, stage: .fix)])
    #expect(found.map(\.detail) == ["Starting", "Refining", "Triaging", "Final review", "Fixing · 2 changes", "Fixing"])
    #expect(found.map { $0.bar?.done } == [0, 0, 0, 2, 1, 1])
    #expect(found.map(\.single) == [false, false, false, false, false, false])
}

@Test func aRowShowsTheProvidersOnItEachOnceAndSaysThemAloud() {
    var agents = epic("a/b", 2, stage: .review)
    agents.agents = .init(author: .init(harness: "claude", model: "m"), reviewer: .init(harness: "agy", model: "m"))
    var asks = agents
    asks.issue = 3
    (asks.status, asks.stage) = (.needsHuman, .fix)
    let found = rows([asks, epic("a/b", 1, stage: .review), agents, epic("a/b", 4)], sessions: [session(1, "codex"), session(1, "claude"), session(1, "codex"), session(4, "nobody")])
    #expect(found.map(\.providers) == [["claude"], ["codex", "claude"], ["agy"], []])
    #expect(found[1].spoken(bundle: english.bundle, locale: english.locale).contains("Codex Claude"))
}

@Test func theEngineSaysWhichRowsAreASingleIssueAtEveryStage() {
    var one = epic("a/b", 1)
    one.single = true
    var all = snapshot(
        [one, epic("a/b", 2)], queue: [.init(repo: "a/b", issue: 3, title: nil, queuedAt: nil, single: true), queued("a/b", 4)],
        done: [.init(repo: "a/b", issue: 5, prNumber: 9, finishedAt: 5_000, executionId: nil, single: true)]
    )
    var merged = ended(6, .merged, at: 100_000)
    merged.single = true
    all.finished = [merged, ended(7, .merged, at: 90_000)]
    let found = groups(all).flatMap(\.rows).sorted { $0.issue < $1.issue }
    #expect(found.map(\.single) == [true, false, true, false, true, true, false])
    #expect(found[0].spoken(bundle: english.bundle, locale: english.locale).contains("single issue, b · #1"))
}

@Test(arguments: [false, true]) func theBarNeverGoesBackThroughANormalLife(single: Bool) {
    func at(_ stage: PanelEpic.Stage?, preparing: String? = nil, lead: Bool = false, leadFix: Bool = false) -> Int {
        var one = epic("a/b", 1, stage: stage)
        (one.preparing, one.lead, one.leadFix, one.single) = (preparing, lead, leadFix, single && preparing != "refine")
        return rows([one])[0].bar!.done
    }
    var life = [at(.ship, preparing: "triage")]
    if single == false { life.append(at(.ship, preparing: "refine")) }
    life += [at(.ship), at(.review), at(.fix), at(.review), at(.review, lead: true), at(.fix, leadFix: true), at(.review, lead: true)]
    life.append(groups(snapshot(done: [.init(repo: "a/b", issue: 1, prNumber: 9, finishedAt: 5_000, executionId: nil)])).flatMap(\.rows)[0].bar!.done)
    #expect(life == (single ? [0, 1, 1, 1, 1, 2, 2, 2, 4] : [0, 0, 0, 1, 1, 1, 2, 2, 2, 4]))
}

@Test func aSearchSaysNoSlotCountAndAFoldOutlivesItsGroupsRename() throws {
    var all = snapshot([epic("a/b", 1, title: "One"), epic("a/b", 2, title: "Two")], queue: [queued("a/b", 3)])
    let found = sidebarGroups(all, by: .status, query: "one", bundle: english.bundle, locale: english.locale)
    #expect(found.map { $0.countLabel(bundle: english.bundle, locale: english.locale) } == ["1"])
    var collapse = SidebarCollapse()
    collapse.toggle(try #require(groups(all).last), by: .status)
    all.paused = true
    let renamed = try #require(groups(all).last)
    #expect(renamed.title == "Waits until you resume" && collapse.isCollapsed(renamed, by: .status))
}

@Test func aPausedFleetSaysWhatIsInLineWaits() {
    var all = snapshot(queue: [queued("a/b", 1)])
    all.paused = true
    #expect(groups(all).map(\.title) == ["Waits until you resume"])
}

@Test func aRowLeadsWithItsTitleAndItsRepositoryIsItsIconNotAWord() {
    let all = snapshot([epic("acme/web", 4), epic("acme/web", 5, title: "Add login"), epic("acme/web", 6, title: "")])
    let byStatus = sidebarGroups(all, by: .status, bundle: english.bundle, locale: english.locale)[0].rows
    #expect(byStatus.map(\.title) == [nil, "Add login", nil])
    #expect(byStatus.map(\.name) == ["web", "web", "web"])
    #expect(byStatus.map(\.card.name) == ["web", "web", "web"])
    #expect(sidebarGroups(all, by: .repo, bundle: english.bundle, locale: english.locale)[0].rows.map(\.title) == [nil, "Add login", nil])
}

// The sidebar gives way to the detail in a narrow window, never below its own minimum, and never above its maximum in a wide one.
@Test(arguments: [(360.0, 1100.0, 360.0), (800.0, 1100.0, 540.0), (800.0, 1600.0, 800.0), (800.0, 2400.0, 800.0), (100.0, 2400.0, 280.0), (500.0, 700.0, 280.0), (420.0, 0.0, 280.0)])
func theSidebarsShownWidthKeepsTheDetailItsRoomAndStaysInItsRange(wanted: Double, container: Double, shown: Double) {
    #expect(SidebarStore.shownWidth(wanted: wanted, container: container) == shown)
}

@Test func theLastSlotsTotalSurvivesARelaunch() {
    let name = "carrier-sidebar-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    #expect(SidebarStore(defaults: defaults).slotsTotal == nil)
    SidebarStore(defaults: defaults).slotsTotal = 4
    #expect(SidebarStore(defaults: defaults).slotsTotal == 4)
}

@Test func eachGroupCountsItsRowsInBothGroupings() {
    let all = snapshot(
        [epic("a/b", 1), epic("a/b", 2), epic("c/d", 3, .needsHuman)], queue: [queued("a/b", 4)],
        done: [.init(repo: "c/d", issue: 7, prNumber: 9, finishedAt: 5_000, executionId: nil)]
    )
    let byStatus = sidebarGroups(all, by: .status, bundle: english.bundle, locale: english.locale)
    #expect(byStatus.map(\.title) == ["Needs you", "Ready for test", "Working", "Up next"])
    #expect(byStatus.map(\.count) == [1, 1, 2, 1])
    let byRepo = sidebarGroups(all, by: .repo, bundle: english.bundle, locale: english.locale)
    #expect(byRepo.map(\.title) == ["b", "d"])
    #expect(byRepo.map(\.count) == [3, 2])
    // grouped by repository no header says an epic is ready, so its row does
    let ready = byRepo.flatMap(\.rows).first { $0.issue == 7 }
    #expect(ready?.detail == "Ready for test" && ready?.spoken(bundle: english.bundle, locale: english.locale).components(separatedBy: "Ready for test").count == 2)
}

@Test func theOpenSectionSurvivesARelaunchAndANonsenseValueGivesSessions() {
    let name = "carrier-sidebar-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    #expect(SidebarStore(defaults: defaults).open == .sessions)
    SidebarStore(defaults: defaults).open = .carrier
    #expect(SidebarStore(defaults: defaults).open == .carrier)
    SidebarStore(defaults: defaults).open = .terminal
    #expect(SidebarStore(defaults: defaults).open == .terminal)
    SidebarStore(defaults: defaults).open = .archive
    #expect(SidebarStore(defaults: defaults).open == .archive)
    SidebarStore(defaults: defaults).open = nil
    #expect(SidebarStore(defaults: defaults).open == nil)
    SidebarStore(defaults: defaults).open = .sessions
    #expect(defaults.string(forKey: "sidebar.open") == "sessions")
    defaults.set("nonsense", forKey: "sidebar.open")
    #expect(SidebarStore(defaults: defaults).open == .sessions)
}

@Test func noCurrentGroupStartsCollapsedAndEveryOneStartsExpanded() {
    let all = snapshot(
        [epic("acme/web", 1), epic("acme/api", 2, .needsHuman)], queue: [queued("acme/api", 3)],
        done: [.init(repo: "acme/web", issue: 4, prNumber: nil, finishedAt: nil, executionId: nil)]
    )
    let collapse = SidebarCollapse()
    for by in GroupBy.allCases {
        let groups = sidebarGroups(all, by: by, bundle: english.bundle, locale: english.locale)
        #expect(groups.allSatisfy { $0.startsCollapsed == false && collapse.isCollapsed($0, by: by) == false })
    }
}

// MARK: finished epics

private func ended(
    _ issue: Int, _ status: PanelSnapshot.FinishedEpic.Status, at: Int, repo: String = "acme/web", title: String? = nil, reason: String? = nil
) -> PanelSnapshot.FinishedEpic {
    .init(
        repo: repo, issue: issue, title: title, labels: [], prNumber: nil, finishedAt: at, status: status, cancelReason: reason, executionId: nil
    )
}

private func withFinished(_ finished: [PanelSnapshot.FinishedEpic], done: [PanelSnapshot.DoneEpic] = []) -> PanelSnapshot {
    var all = snapshot(done: done)
    all.finished = finished
    return all
}

@Test func everyFinishedEpicIsListedWithNoCapInTheSnapshotsOrder() {
    let many = (1...40).map { ended($0, .merged, at: 1_000_000 - $0) }
    let rows = sidebarGroups(withFinished(many), by: .status, bundle: english.bundle, locale: english.locale)[0].rows
    #expect(rows.map(\.issue) == Array(1...40))
}

@Test func aFinishedRowHasRepoIssueTitleAndHowLongAgoAndACancelledOneItsReason() {
    let all = withFinished([
        ended(7, .merged, at: 5_000, title: "Add login"),
        ended(8, .cancelled, at: 5_000, title: "Add logout", reason: "final PR closed without merge"),
        ended(9, .cancelled, at: 5_000),
    ])
    let groups = sidebarGroups(all, by: .status, bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["Finished"] && groups[0].startsCollapsed)
    let done = groups[0].rows[0], cancelled = Array(groups[0].rows.dropFirst())
    #expect((done.name, done.issue, done.detail, done.age, done.card.title) == ("web", 7, "Merged", "2m", "Add login"))
    #expect((cancelled[0].detail, cancelled[0].age) == ("final PR closed without merge", "2m"))
    #expect(cancelled[0].card.facts == [.init(label: "Reason", value: "final PR closed without merge")])
    #expect((cancelled[1].detail, cancelled[1].age, cancelled[1].card.title) == ("Cancelled", "2m", "Epic #9"))
    #expect(cancelled[0].selection == .epic(repo: "acme/web", issue: 8))
}

@Test func onlyAStuckEpicHasAnAttentionAndItsKindDecidesWhich() {
    func attention(_ kind: String?) -> Attention? {
        sidebarGroups(snapshot([epic("a/b", 1, .needsHuman, kind: kind)]), by: .status, bundle: english.bundle, locale: english.locale)[0].rows[0].attention
    }
    #expect(attention("review_limit") == .input && attention("agent_needs_human") == .input)
    #expect(attention("timeout") == .error)
    #expect(attention("from_the_future") == .input && attention(nil) == .input)
    let others = snapshot([epic("a/b", 1)], queue: [queued("a/b", 2)])
    #expect(sidebarGroups(others, by: .status, bundle: english.bundle, locale: english.locale).flatMap(\.rows).allSatisfy { $0.attention == nil })
}

// MARK: search

private func searchable() -> PanelSnapshot {
    var all = snapshot(
        [epic("acme/web", 12, title: "Add Login page"), epic("acme/api", 7, .needsHuman, title: "Fix timeout")],
        queue: [queued("acme/web", 120)],
        done: [.init(repo: "acme/api", issue: 31, prNumber: 9, finishedAt: 5_000, executionId: nil)]
    )
    all.finished = [
        ended(40, .merged, at: 100_000, title: "Ship the dashboard"), ended(41, .cancelled, at: 90_000, repo: "acme/docs", title: "Rewrite the guide"),
    ]
    return all
}

private func found(_ query: String, by: GroupBy = .status) -> [String] {
    sidebarGroups(searchable(), by: by, query: query, bundle: english.bundle, locale: english.locale).flatMap { group in group.rows.map { "\(group.title):\($0.issue)" } }
}

@Test func theRepositoryGroupingFiltersItsOwnSections() {
    let groups = sidebarGroups(searchable(), by: .repo, query: "#12", bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["web"])
    #expect(groups[0].rows.map(\.issue) == [12, 120])
    #expect(found("acme/api", by: .repo) == ["api:7", "api:31"])
    // finished epics are only in the repository sections while a query is typed
    #expect(found("guide", by: .repo) == ["docs:41"])
    #expect(found("dashboard", by: .repo) == ["web:40"])
    #expect(sidebarGroups(searchable(), by: .repo, bundle: english.bundle, locale: english.locale).flatMap(\.rows).map(\.issue).contains(41) == false)
}

@Test func aCollapsedGroupShowsOpenWhileThereIsAQueryAndGoesBackWhenItIsCleared() throws {
    let done = try #require(sidebarGroups(searchable(), by: .status, query: "dashboard", bundle: english.bundle, locale: english.locale).first)
    var collapse = SidebarCollapse()
    #expect(collapse.isCollapsed(done, by: .status, query: ""))
    #expect(collapse.isCollapsed(done, by: .status, query: "dashboard") == false)
    // a group the user opened and closed again stays closed once the query goes
    collapse.toggle(done, by: .status)
    collapse.toggle(done, by: .status)
    #expect(collapse.isCollapsed(done, by: .status, query: "dashboard") == false)
    #expect(collapse.isCollapsed(done, by: .status, query: ""))
}

// MARK: what a session row shows (Settings, Sidebar page)

private let sessionNow = Date(timeIntervalSince1970: 1_000_000)
private let workRow = SessionRow(
    id: "s", title: "Fix it", workspace: "carrier", agent: "claude", state: .idle, updatedAt: sessionNow.addingTimeInterval(-11 * 60),
    branch: "fix/it", folder: "/w", providers: ["claude", "codex"]
)

private func content(_ row: SessionRow = workRow, workspace: Bool = true, parts: SessionRowParts = SessionRowParts()) -> SessionRowContent {
    SessionRowContent(row, showsWorkspace: workspace, parts: parts, now: sessionNow)
}

@Test func everyPartOfARowIsOnByDefaultAndShows() {
    #expect(SessionRowParts() == SessionRowParts(icon: true, branch: true, providers: true, age: true))
    #expect(content() == SessionRowContent(workRow, showsWorkspace: true, parts: SessionRowParts(), now: sessionNow))
    let all = content()
    #expect(all.showsIcon && all.workspace == "carrier" && all.place == .branch("fix/it") && all.age == "11m" && all.providers == ["claude", "codex"])
}

@Test func aRowCountsItsBackgroundProcessesAndSaysThemAloudInEnglish() {
    let process = { (id: String) in BackgroundTask(id: id, kind: "local_bash", description: "pnpm dev", agentWork: false) }
    let agent = BackgroundTask(id: "a", kind: "local_agent", description: "Review the diff", agentWork: true)
    var row = workRow
    // none: no mark and nothing said
    #expect(content(row).processes == 0 && content(row).processesSpoken(bundle: english.bundle, locale: english.locale) == nil)
    row.background = [process("p1")]
    #expect(content(row).processes == 1 && content(row).processesSpoken(bundle: english.bundle, locale: english.locale) == "1 background process")
    // agent work is not a process, and the mark shows whatever the other parts say or the state is, a turn included
    row.background = [process("p1"), process("p2"), agent]
    row.state = .working
    #expect(content(row).processes == 2 && content(row).processesSpoken(bundle: english.bundle, locale: english.locale) == "2 background processes")
    #expect(content(row, parts: SessionRowParts(icon: false, branch: false, providers: false, age: false)).processes == 2)
    row.background = [agent]
    #expect(content(row).processes == 0)
}

// MARK: the sidebar's preferences (Settings, Sidebar page)

@Test func resetOfTheSidebarPageRestoresItsDefaultsAndLeavesTheOtherPages() {
    let defaults = UserDefaults(suiteName: "sidebar-prefs-\(UUID().uuidString)")!
    let store = SidebarStore(defaults: defaults)
    store.groupBy = .repo
    store.sessionSort = .status
    store.archiveSort = .project
    for key in [Preference.sidebarRowIcon.name, Preference.sidebarRowBranch.name, Preference.sidebarRowProviders.name, Preference.sidebarRowAge.name] {
        #expect(defaults.object(forKey: key) == nil)
        defaults.set(false, forKey: key)
    }
    store.open = .archive
    store.width = 500
    defaults.set(false, forKey: AppPreferences.animatesKey)
    AppPreferences(defaults: defaults).reset(.sidebar)
    #expect(store.width == SidebarStore.defaultWidth)
    #expect(store.groupBy == .status && store.sessionSort == .workspace && store.archiveSort == .dateArchived)
    for key in [Preference.sidebarRowIcon.name, Preference.sidebarRowBranch.name, Preference.sidebarRowProviders.name, Preference.sidebarRowAge.name] {
        #expect(defaults.object(forKey: key) == nil)
    }
    // the unfolded section is not a setting of the page, and the General keys are another page's
    #expect(store.open == .archive)
    #expect(defaults.object(forKey: AppPreferences.animatesKey) as? Bool == false)
}

@Test func theThirdLineHasThePullRequestAndTheLinesChangedAndFollowsItsTwoSwitches() {
    var row = workRow
    row.pullRequest = SessionPullRequest(number: 412, url: "https://github.com/AshuLab/carrier/pull/412", state: .open, checks: .passing)
    row.diff = SessionDiff(added: 86, removed: 12)
    let both = content(row)
    #expect(both.hasThirdLine && both.pullRequest?.number == 412 && both.diff == SessionDiff(added: 86, removed: 12))
    // the chip off: the line stays for the lines changed, and the other way round
    let linesOnly = content(row, parts: SessionRowParts(pullRequest: false))
    #expect(linesOnly.hasThirdLine && linesOnly.pullRequest == nil && linesOnly.diff != nil)
    let chipOnly = content(row, parts: SessionRowParts(diff: false))
    #expect(chipOnly.hasThirdLine && chipOnly.pullRequest != nil && chipOnly.diff == nil)
    // both off: two lines
    #expect(content(row, parts: SessionRowParts(pullRequest: false, diff: false)).hasThirdLine == false)
    // a session with lines changed and no pull request has the third line for them alone
    var changed = workRow
    changed.diff = SessionDiff(added: 3, removed: 1)
    #expect(content(changed).hasThirdLine && content(changed).pullRequest == nil && content(changed).diff != nil)
    #expect(content(changed, parts: SessionRowParts(diff: false)).hasThirdLine == false)
    // neither known: two lines
    #expect(content(workRow).hasThirdLine == false)
}
