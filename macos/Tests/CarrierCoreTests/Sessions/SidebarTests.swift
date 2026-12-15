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

@Test func eachStateHasItsGroupRowAndDetailLine() throws {
    let all = snapshot(
        [
            epic("acme/web", 1, stage: .ship, slices: .init(done: 3, total: 5)),
            epic("acme/web", 2, stage: .review, round: 2, slices: .init(done: 5, total: 5)),
            epic("acme/api", 3, .needsHuman, kind: "review_limit"),
        ],
        queue: [queued("acme/api", 4)],
        done: [.init(repo: "acme/web", issue: 5, prNumber: 9, finishedAt: 5_000, executionId: nil)]
    )
    let groups = sidebarGroups(all, by: .status, bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["Needs attention", "Running", "Up next", "Ready for test"])
    #expect(groups[0].rows.map(\.detail) == ["review limit reached"])
    #expect(groups[1].rows.map(\.detail) == ["ship · 3/5 slices", "review · round 2/5"])
    #expect(groups[2].rows.map(\.detail) == ["waiting for a slot"])
    #expect(groups[3].rows.map(\.detail) == ["PR #9"])
    #expect(groups[3].rows.map(\.age) == ["2m"] && groups[0].rows.map(\.age) == ["2m"])
    let first = try #require(groups[0].rows.first)
    #expect(first.name == "api" && first.issue == 3 && first.state == .needsYou && first.selection == .epic(repo: "acme/api", issue: 3))
}

@Test func theKindOfInterventionIsSaidInWords() {
    func line(_ kind: String?, _ reason: String? = nil) -> String {
        sidebarGroups(snapshot([epic("a/b", 1, .needsHuman, kind: kind, reason: reason)]), by: .status, bundle: english.bundle, locale: english.locale)[0].rows[0].detail
    }
    #expect(line("timeout") == "timed out" && line("auth") == "authentication failed" && line("pr_invalid") == "pull request invalid")
    #expect(line("reviewers_failed") == "a reviewer gave no verdict" && line("lead_limit") == "lead review limit reached")
    #expect(line("something_new", "the engine's words") == "the engine's words")
    #expect(line(nil) == "needs you")
}

@Test func aRunningEpicWithNoStageOrCountStillHasALine() {
    let rows = sidebarGroups(snapshot([epic("a/b", 1, stage: nil), epic("a/b", 2, stage: .fix)]), by: .status, bundle: english.bundle, locale: english.locale)[1].rows
    #expect(rows.map(\.detail) == ["starting", "fix"])
}

@Test func aRowLeadsWithItsTitleAndItsRepositoryIsItsIconNotAWord() {
    let all = snapshot([epic("acme/web", 4), epic("acme/web", 5, title: "Add login"), epic("acme/web", 6, title: "")])
    let byStatus = sidebarGroups(all, by: .status, bundle: english.bundle, locale: english.locale)[1].rows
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
    #expect(byStatus.map(\.title) == ["Needs attention", "Running", "Up next", "Ready for test"])
    #expect(byStatus.map(\.count) == [1, 2, 1, 1])
    let byRepo = sidebarGroups(all, by: .repo, bundle: english.bundle, locale: english.locale)
    #expect(byRepo.map(\.title) == ["b", "d"])
    #expect(byRepo.map(\.count) == [3, 2])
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
    let rows = sidebarGroups(withFinished(many), by: .status, bundle: english.bundle, locale: english.locale)[3].rows
    #expect(rows.map(\.issue) == Array(1...40))
}

@Test func aFinishedRowHasRepoIssueTitleAndHowLongAgoAndACancelledOneItsReason() {
    let all = withFinished([
        ended(7, .merged, at: 5_000, title: "Add login"),
        ended(8, .cancelled, at: 5_000, title: "Add logout", reason: "final PR closed without merge"),
        ended(9, .cancelled, at: 5_000),
    ])
    let groups = sidebarGroups(all, by: .status, bundle: english.bundle, locale: english.locale)
    let done = groups[3].rows[0], cancelled = groups[4].rows
    #expect((done.name, done.issue, done.detail, done.age, done.card.title) == ("web", 7, "merged", "2m", "Add login"))
    #expect((cancelled[0].detail, cancelled[0].age) == ("final PR closed without merge", "2m"))
    #expect(cancelled[0].card.facts == [.init(label: "Reason", value: "final PR closed without merge")])
    #expect((cancelled[1].detail, cancelled[1].age, cancelled[1].card.title) == ("cancelled", "2m", "Epic #9"))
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
