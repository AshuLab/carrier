import Foundation
import Testing
@testable import CarrierCore

private func session(
    _ id: String, folder: String = "/Users/dev/carrier", base: String? = nil, state: String = "idle", live: Bool = true, archived: Bool = false,
    title: String? = "t", lastActiveAt: Int = 1_792_000_000_000
) throws -> ChatSession {
    let workspace = base.map { ",\"workspace\":{\"kind\":\"worktree\",\"base\":\"\($0)\",\"branch\":\"carrier/fix\"}" } ?? ""
    let name = title.map { "\"\($0)\"" } ?? "null"
    let json = """
        {"id":"\(id)","agent":"codex","harness":"codex","folder":"\(folder)"\(workspace),"title":\(name),"state":"\(state)",
         "createdAt":1,"lastActiveAt":\(lastActiveAt),"archived":\(archived),"live":\(live)}
        """
    return try JSONDecoder().decode(ChatSession.self, from: Data(json.utf8))
}

@Test func aSessionMapsToARowWithItsStateAgentTitleTimeAndArchive() throws {
    let rows = sessionRows([
        try session("w", state: "working"), try session("a", state: "waiting_approval", archived: true), try session("i"),
        try session("n", title: nil, lastActiveAt: 1_792_000_123_456),
    ], bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.state) == [.working, .waiting, .idle, .idle])
    #expect(rows.map(\.agent) == ["codex", "codex", "codex", "codex"])
    #expect(rows.map(\.archived) == [false, true, false, false])
    #expect(rows[3].title == "Untitled session")
    #expect(rows[3].updatedAt == Date(timeIntervalSince1970: 1_792_000_123.456))
}

private func decodedSession(_ extra: String, state: String = "idle", live: Bool = true) throws -> ChatSession {
    try JSONDecoder().decode(
        ChatSession.self,
        from: Data("""
            {"id":"x","agent":"claude","harness":"claude","folder":"/w","title":"t","state":"\(state)","createdAt":1,"lastActiveAt":2,"archived":false,"live":\(live)\(extra)}
            """.utf8))
}

@Test func aRowSaysWhyAnIdleSessionStoppedOnAFailureAndHowManyOfItsChildrenWait() throws {
    func row(_ extra: String, state: String = "idle", live: Bool = true) throws -> SessionRow {
        try #require(sessionRows([try decodedSession(extra, state: state, live: live)], bundle: english.bundle, locale: english.locale).first)
    }
    // a turn that ended in an error, or a preparation that failed, leaves the session idle and waiting for the person
    #expect(try row(#","lastOutcome":"error""#).failure == .turn)
    #expect(try row(#","preparation":"failed""#).failure == .preparation)
    // the preparation says more than the last turn
    #expect(try row(#","preparation":"failed","lastOutcome":"error""#).failure == .preparation)
    // a finished or interrupted turn, no outcome, one this app does not know, and a session that works are no failure
    #expect(try row(#","lastOutcome":"ok""#).failure == nil)
    #expect(try row(#","lastOutcome":"interrupted""#).failure == nil)
    #expect(try row("").failure == nil)
    #expect(try row(#","lastOutcome":"exploded""#).failure == nil)
    #expect(try row(#","lastOutcome":"error""#, state: "working").failure == nil)
    // the children that wait for an approval
    let children = #","children":[{"id":"c1","agent":"claude","harness":"claude","state":"waiting_approval","level":1,"needsPerson":true},{"id":"c2","agent":"claude","harness":"claude","state":"working","level":1,"needsPerson":false},{"id":"c3","agent":"claude","harness":"claude","state":"waiting_approval","level":2,"needsPerson":true}]"#
    #expect(try row(children, state: "working").childrenWaiting == 2)
    #expect(try row("").childrenWaiting == 0)
}

@Test func aRowCarriesTheLinesItChangedItsPullRequestAndWhatTheAgentWaitsFor() throws {
    let full = try decodedSession(
        """
        ,"diff":{"added":86,"removed":12},"pr":{"repo":"AshuLab/carrier","number":983,"url":"https://github.com/AshuLab/carrier/pull/983","state":"draft","checks":null},
         "background":[{"id":"b1","kind":"local_bash","description":"pnpm build"}]
        """)
    let row = try #require(sessionRows([full], bundle: english.bundle, locale: english.locale).first)
    #expect(row.diff == SessionDiff(added: 86, removed: 12))
    #expect(row.pullRequest == SessionPullRequest(number: 983, url: "https://github.com/AshuLab/carrier/pull/983", state: .draft))
    #expect(row.background == [BackgroundTask(id: "b1", kind: "local_bash", description: "pnpm build")])
    // a host that says none of it, or a shape this app does not know, is no data and never a list that cannot be read
    let bare = try #require(sessionRows([try decodedSession("")], bundle: english.bundle, locale: english.locale).first)
    #expect(bare.diff == nil && bare.pullRequest == nil && bare.background.isEmpty)
    let odd = try #require(sessionRows([try decodedSession(#","diff":"lots","pr":{"number":"x"},"background":7"#)], bundle: english.bundle, locale: english.locale).first)
    #expect(odd.diff == nil && odd.pullRequest == nil && odd.background.isEmpty)
    let unknownState = try #require(sessionRows([try decodedSession(#","pr":{"number":1,"url":"https://x","state":"queued","checks":null}"#)], bundle: english.bundle, locale: english.locale).first)
    #expect(unknownState.pullRequest == nil)
}

@Test func aSessionThatWaitsForBackgroundWorkIsWorkingNotIdleOrDoneAndAWaitingOneStaysWaiting() throws {
    let task = #","background":[{"id":"b","kind":"local_bash","description":"pnpm build"}]"#
    let idle = try #require(sessionRows([try decodedSession(task)], bundle: english.bundle, locale: english.locale).first)
    #expect(idle.state == .idle && idle.isWorking && idle.status == .working)
    // it answered and was not opened: with the build still running it is not "Done" yet
    var unread = idle
    unread.unread = true
    #expect(unread.status == .working)
    unread.background = []
    #expect(unread.isWorking == false && unread.status == .unread)
    // waiting for an answer is what it is for the person, whatever else it runs
    let waiting = try #require(sessionRows([try decodedSession(task, state: "waiting_approval")], bundle: english.bundle, locale: english.locale).first)
    #expect(waiting.status == .needsYou && waiting.isWorking == false)
}

@Test func aBackgroundTaskDecodedWithAgentWorkTrueWithItFalseAndWithoutTheFieldIsAgentWorkAProcessAndAgentWorkInThatOrder() throws {
    func decoded(_ extra: String) throws -> BackgroundTask {
        try JSONDecoder().decode(BackgroundTask.self, from: Data(#"{"id":"b","kind":"local_agent","description":"review"\#(extra)}"#.utf8))
    }
    #expect(try decoded(#","agentWork":true"#).agentWork)
    #expect(try decoded(#","agentWork":false"#).agentWork == false)
    // a host that predates the field says nothing, and the app reads that as it did before: agent work
    #expect(try decoded("").agentWork)
}

@Test func aSessionWithOnlyProcessesIsNotWorkingAndOneWithAgentWorkIs() throws {
    let process = BackgroundTask(id: "p", kind: "local_bash", description: "pnpm dev", agentWork: false)
    let agent = BackgroundTask(id: "a", kind: "local_agent", description: "review", agentWork: true)
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func row(_ state: SessionState, _ tasks: [BackgroundTask], unread: Bool = false) -> SessionRow {
        SessionRow(id: "s", title: "s", workspace: "w", agent: "a", state: state, updatedAt: now, unread: unread, background: tasks)
    }
    // only processes: the turn ended, so it reads as Done while unread and idle after, with no clock
    var only = row(.idle, [process], unread: true)
    #expect(only.isWorking == false && only.status == .unread && only.processes == [process])
    only.unread = false
    #expect(only.status == .idle)
    var keeper = WorkingOrder()
    var rows = [only]
    keeper.apply(to: &rows)
    #expect(rows[0].workingSince == nil && rows[0].orderedAt == nil)
    // it lands in its age group and in no Working one
    let groups = sessionGroups(rows, by: .status, now: now, bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["Idle"])
    #expect(sessionGroups(rows, by: .age, now: now, bundle: english.bundle, locale: english.locale).map(\.title) == ["Today"])
    // one agent-work task keeps it working, as before, and so do both kinds together
    for tasks in [[agent], [process, agent]] {
        var working = [row(.idle, tasks)]
        keeper.apply(to: &working)
        #expect(working[0].isWorking && working[0].status == .working && working[0].workingSince != nil)
        #expect(sessionGroups(working, by: .status, now: now, bundle: english.bundle, locale: english.locale).map(\.title) == ["Working"])
    }
    #expect(row(.idle, [process, agent]).processes == [process])
    // a session that waits for the person still waits, and one in a turn still works, whatever its tasks are
    #expect(row(.waiting, [agent]).status == .needsYou && row(.waiting, [agent]).isWorking == false)
    #expect(row(.working, [process]).isWorking && row(.working, [process]).status == .working)
}

@Test func aSessionSaysWhatItWaitsForInOneLineAndANilWhenItWaitsForNothing() {
    func task(_ description: String, kind: String = "local_bash") -> BackgroundTask { BackgroundTask(id: description, kind: kind, description: description) }
    #expect(waitingOnText([], bundle: english.bundle, locale: english.locale) == nil)
    #expect(waitingOnText([task("pnpm build")], bundle: english.bundle, locale: english.locale) == "Waiting on pnpm build")
    #expect(waitingOnText([task("pnpm build"), task("pnpm test"), task("review", kind: "local_agent")], bundle: english.bundle, locale: english.locale) == "Waiting on pnpm build and 2 more")
    // a task with no description is named by its kind
    #expect(waitingOnText([task("", kind: "monitor")], bundle: english.bundle, locale: english.locale) == "Waiting on monitor")
}

@Test func theLineOfWhatAWorkingSessionWaitsForNamesAgentWorkAndNeverAProcess() {
    let process = BackgroundTask(id: "p", kind: "local_bash", description: "pnpm dev", agentWork: false)
    let agent = BackgroundTask(id: "a", kind: "local_agent", description: "review")
    func row(_ state: SessionState, _ tasks: [BackgroundTask]) -> SessionRow {
        SessionRow(id: "s", title: "s", workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 1), background: tasks)
    }
    func line(_ row: SessionRow) -> String? { row.waitingOn(bundle: english.bundle, locale: english.locale) }
    // in a turn with a process, or idle with only a process, the line is the status's own words, not "Waiting on pnpm dev"
    #expect(line(row(.working, [process])) == nil && line(row(.idle, [process])) == nil)
    // mixed, it names the agent work and counts only it
    #expect(line(row(.idle, [process, agent])) == "Waiting on review")
    #expect(line(row(.idle, [process, agent, BackgroundTask(id: "b", kind: "local_agent", description: "tests")])) == "Waiting on review and 1 more")
    // a session that waits for the person says nothing of its tasks
    #expect(line(row(.waiting, [agent])) == nil)
}

@Test func theHomeStatusLineKeepsWorkingBesideTheAgentWorkItWaitsFor() {
    let process = BackgroundTask(id: "p", kind: "local_bash", description: "pnpm dev", agentWork: false)
    let agent = BackgroundTask(id: "a", kind: "local_agent", description: "review")
    func status(_ state: SessionState, _ tasks: [BackgroundTask], message: String? = nil, reports: Bool = false) -> SessionHomeStatus {
        SessionRow(id: "s", title: "s", workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 1), lastMessage: message, reportsActivity: reports, background: tasks)
            .homeStatus(bundle: english.bundle, locale: english.locale)
    }
    // a turn that runs is working, violet like its icon, and says besides what agent work it waits for; a process is never named
    #expect(status(.working, [agent]) == .working(waitingOn: "Waiting on review"))
    #expect(status(.working, [process, agent]) == .working(waitingOn: "Waiting on review"))
    #expect(status(.working, [process]) == .working(waitingOn: nil) && status(.working, []) == .working(waitingOn: nil))
    // its turn ended and it waits for agent work: the cyan line, as the icon's cyan ring
    #expect(status(.idle, [agent]) == .waitingOn("Waiting on review") && status(.done, [process, agent]) == .waitingOn("Waiting on review"))
    // the person is waited for, whatever runs in the background
    #expect(status(.waiting, [agent]) == .waitingForYou)
    // nothing runs but a process: what the agent last wrote, or that it has not answered, or nothing for a host that says nothing
    #expect(status(.idle, [process], message: "Done") == .message("Done"))
    #expect(status(.idle, [], reports: true) == .noReplyYet && status(.idle, []) == .blank)
}

@Test func aRowNamesItsProcessesUpToTwoAndCountsTheRest() {
    func process(_ name: String) -> BackgroundTask { BackgroundTask(id: name, kind: "local_bash", description: name, agentWork: false) }
    let agent = BackgroundTask(id: "a", kind: "local_agent", description: "review")
    func names(_ tasks: [BackgroundTask]) -> String? {
        SessionRow(id: "s", title: "s", workspace: "w", agent: "a", state: .idle, updatedAt: Date(timeIntervalSince1970: 1), background: tasks)
            .processNames(bundle: english.bundle, locale: english.locale)
    }
    #expect(names([]) == nil && names([agent]) == nil)
    #expect(names([process("pnpm dev")]) == "pnpm dev")
    #expect(names([process("pnpm dev"), agent, process("tsc")]) == "pnpm dev, tsc")
    #expect(names([process("pnpm dev"), process("tsc"), process("vitest"), process("build")]) == "pnpm dev, tsc +2 more")
}

@Test func twoSessionsThatWorkKeepTheirPlaceWhateverTheirAgentsDoAndTakeItOnceWhenTheyStop() {
    let base = Date(timeIntervalSince1970: 1_000_000)
    func row(_ id: String, _ state: SessionState, at seconds: Double, background: [BackgroundTask] = []) -> SessionRow {
        SessionRow(id: id, title: id, workspace: "w", agent: "a", state: state, updatedAt: base.addingTimeInterval(seconds), background: background)
    }
    func order(_ rows: [SessionRow]) -> [String] { sessionGroups(rows, bundle: english.bundle, locale: english.locale).flatMap(\.rows).map(\.id) }
    var keeper = WorkingOrder()

    // A began first, B a minute later: B is on top
    var rows = [row("a", .working, at: 0), row("b", .working, at: 60), row("c", .idle, at: -500)]
    keeper.apply(to: &rows)
    #expect(order(rows) == ["b", "a", "c"])
    // their agents go on: A's last activity passes B's, and then B's passes A's, again and again. The lists do not move them
    for tick in 1...4 {
        var next = [row("a", .working, at: Double(100 + tick * 20 + (tick % 2 == 0 ? 10 : 0))), row("b", .working, at: Double(100 + tick * 20 + (tick % 2 == 0 ? 0 : 10))), row("c", .idle, at: -500)]
        keeper.apply(to: &next)
        #expect(order(next) == ["b", "a", "c"])
    }
    // A waits for the person: it keeps the place it had
    var waiting = [row("a", .waiting, at: 400), row("b", .working, at: 380), row("c", .idle, at: -500)]
    keeper.apply(to: &waiting)
    #expect(order(waiting) == ["b", "a", "c"] && waiting[0].orderedAt == base)
    // A finishes: it has its last activity again and takes its place once, on top
    var done = [row("a", .idle, at: 420), row("b", .working, at: 410), row("c", .idle, at: -500)]
    keeper.apply(to: &done)
    #expect(order(done) == ["a", "b", "c"] && done[0].orderedAt == nil && done[1].orderedAt == base.addingTimeInterval(60))
    // one that waits for what it started in the background works too, and a session first seen waiting has no place to keep
    let task = [BackgroundTask(id: "t", kind: "local_bash", description: "pnpm build")]
    var background = [row("a", .idle, at: 500, background: task), row("d", .waiting, at: 490)]
    keeper.apply(to: &background)
    #expect(background[0].orderedAt == base.addingTimeInterval(500) && background[1].orderedAt == nil)
    // a session that went is forgotten: when it comes back working it begins again
    var gone = [row("c", .idle, at: -500)]
    keeper.apply(to: &gone)
    var back = [row("a", .working, at: 900)]
    keeper.apply(to: &back)
    #expect(back[0].orderedAt == base.addingTimeInterval(900))
}

@Test func theClockOfASessionCountsItsCurrentTurnAlone() {
    let base = Date(timeIntervalSince1970: 1_000_000)
    func row(_ state: SessionState, at seconds: Double, background: [BackgroundTask] = []) -> SessionRow {
        SessionRow(id: "a", title: "a", workspace: "w", agent: "a", state: state, updatedAt: base.addingTimeInterval(seconds), background: background)
    }
    var keeper = WorkingOrder()
    func since(_ state: SessionState, at seconds: Double, background: [BackgroundTask] = []) -> Date? {
        var rows = [row(state, at: seconds, background: background)]
        keeper.apply(to: &rows)
        return rows[0].workingSince
    }
    #expect(since(.working, at: 0) == base)
    #expect(since(.working, at: 30) == base)
    // it waits for the person and goes on: the same turn
    #expect(since(.waiting, at: 40) == nil)
    #expect(since(.working, at: 50) == base)
    // the turn ended while it waits for what it started, and a new turn begins: the clock starts again
    let task = [BackgroundTask(id: "t", kind: "local_bash", description: "pnpm build")]
    #expect(since(.idle, at: 100, background: task) == base)
    #expect(since(.working, at: 500, background: task) == base.addingTimeInterval(500))
    #expect(since(.working, at: 520, background: task) == base.addingTimeInterval(500))
    // it stopped while its row was not drawn, and works again: not the old start
    #expect(since(.idle, at: 600) == nil)
    #expect(since(.working, at: 900) == base.addingTimeInterval(900))
}

@Test func theListsOrderAndBucketASessionByItsPlaceWhileItWorks() {
    let calendar = Calendar(identifier: .gregorian)
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let day: TimeInterval = 86_400
    // it began ten days ago and its agent just spoke: by age it is not in Today, it is where it began, above the older one
    var working = SessionRow(id: "w", title: "w", workspace: "a", agent: "a", state: .working, updatedAt: now, orderedAt: now.addingTimeInterval(-10 * day))
    let idle = SessionRow(id: "i", title: "i", workspace: "b", agent: "a", state: .idle, updatedAt: now.addingTimeInterval(-12 * day))
    let groups = sessionGroups([working, idle], by: .age, now: now, calendar: calendar, bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["Older"] && groups[0].rows.map(\.id) == ["w", "i"])
    // without the place it has, its last activity puts it in Today
    working.orderedAt = nil
    #expect(sessionGroups([working, idle], by: .age, now: now, calendar: calendar, bundle: english.bundle, locale: english.locale).map(\.title) == ["Today", "Older"])
    // and a search lists the active matches by the place too
    working.orderedAt = now.addingTimeInterval(-100)
    var other = idle
    other.updatedAt = now.addingTimeInterval(-50)
    #expect(sessionsPage([working, other], by: .age, query: "a", now: now, bundle: english.bundle, locale: english.locale).groups.first?.rows.map(\.id) == ["i", "w"])
}

@Test func aPullRequestSaysItsStateAndHowItsChecksWent() {
    func pr(_ state: PullRequestState, _ checks: PullRequestChecks? = nil) -> SessionPullRequest { SessionPullRequest(number: 412, url: "u", state: state, checks: checks) }
    #expect(pr(.draft).chipText(bundle: english.bundle, locale: english.locale) == "#412 · Draft" && pr(.draft).tone == .quiet)
    #expect(pr(.open).chipText(bundle: english.bundle, locale: english.locale) == "#412" && pr(.open).tone == .open)
    #expect(pr(.open, .passing).chipText(bundle: english.bundle, locale: english.locale) == "#412 · ✓" && pr(.open, .passing).tone == .open)
    #expect(pr(.open, .failing).chipText(bundle: english.bundle, locale: english.locale) == "#412 · CI ✕" && pr(.open, .failing).tone == .failing)
    #expect(pr(.open, .pending).chipText(bundle: english.bundle, locale: english.locale) == "#412 · CI running" && pr(.open, .pending).tone == .open)
    #expect(pr(.merged).chipText(bundle: english.bundle, locale: english.locale) == "#412 · Merged" && pr(.merged).tone == .merged)
    #expect(pr(.closed).chipText(bundle: english.bundle, locale: english.locale) == "#412 · Closed" && pr(.closed).tone == .quiet)
    #expect(pr(.open, .passing).spoken(bundle: english.bundle, locale: english.locale) == "Pull request 412, open, checks passing")
    #expect(pr(.merged).spoken(bundle: english.bundle, locale: english.locale) == "Pull request 412, merged")
}

@Test func aWorktreeSessionRowCarriesItsBranchAndAFolderSessionHasNone() throws {
    let tree = try JSONDecoder().decode(
        ChatSession.self,
        from: Data(
            """
            {"id":"t","agent":"claude","harness":"claude","folder":"/w/fix","workspace":{"kind":"worktree","base":"/Users/dev/web","branch":"carrier/fix","from":"main","path":"/w/fix"},
             "title":"t","state":"idle","createdAt":1,"lastActiveAt":2,"archived":false,"live":false}
            """.utf8))
    #expect(sessionRows([tree, try session("plain")], bundle: english.bundle, locale: english.locale).map(\.branch) == ["carrier/fix", nil])
}

@Test func aRowCarriesTheBaseFolderItIsGroupedUnder() throws {
    let rows = sessionRows([try session("w", folder: "/w/fix", base: "/Users/dev/web"), try session("plain", folder: "/Users/dev/api")], bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.base) == ["/Users/dev/web", "/Users/dev/api"])
    #expect(rows.map(\.providers) == [["codex"], ["codex"]])
}

@Test func aGroupIsTitledWithTheProjectsNameAndTwoNamesKeepTheirParentFolder() throws {
    let projects = projectRows(
        try readProjects(Data(#"{"projects":[{"path":"/Users/dev/web","origin":"added","name":"Site"},{"path":"/Users/dev/api","origin":"added"}]}"#.utf8)),
        remote: { _ in nil }
    )
    let rows = sessionRows([try session("a", folder: "/Users/dev/web"), try session("b", folder: "/Users/dev/api"), try session("c", folder: "/Users/dev/other")], bundle: english.bundle, locale: english.locale)
    #expect(retitled(rows, projects: projects).map(\.workspace) == ["Site", "api", "other"])
    #expect(retitled(rows, projects: []).map(\.workspace) == rows.map(\.workspace))

    // one name on two folders: the parent folder is added to each, whether the name is the project's or the folder's
    let clash = projectRows(
        try readProjects(Data(#"{"projects":[{"path":"/Users/dev/web","origin":"added","name":"api"}]}"#.utf8)), remote: { _ in nil }
    )
    let apis = sessionRows([try session("a", folder: "/Users/dev/web"), try session("b", folder: "/Users/me/api")], bundle: english.bundle, locale: english.locale)
    #expect(retitled(apis, projects: clash).map(\.workspace) == ["dev/api", "me/api"])
    let twoNames = projectRows(
        try readProjects(Data(#"{"projects":[{"path":"/Users/dev/web","origin":"added","name":"Site"},{"path":"/Users/me/web","origin":"added","name":"Site"}]}"#.utf8)),
        remote: { _ in nil }
    )
    let moved = sessionRows([try session("a", folder: "/Users/dev/web"), try session("b", folder: "/Users/me/web")], bundle: english.bundle, locale: english.locale)
    #expect(retitled(moved, projects: twoNames).map(\.workspace) == ["dev/Site", "me/Site"])
}

@Test func aSessionThatIsNotLiveIsIdle() throws {
    let rows = sessionRows([try session("w", state: "working", live: false), try session("a", state: "waiting_approval", live: false)], bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.state) == [.idle, .idle])
}

/// The host says `working` for a turn and for a session held by running subagents after its turn ended in the same words, so the app
/// draws both alike: the row, the clock and the menu say working, and Archive is off with the reason.
@MainActor @Test func aSessionTheHostReportsWorkingAfterItsTurnEndedIsDrawnWorkingWithArchiveOff() throws {
    let rows = sessionRows([try session("turn", state: "working"), try session("subagents", state: "working")], bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.state) == [.working, .working])
    let row = rows[1]
    #expect(row.workingSince == row.updatedAt)
    #expect(archiveBlock(row, bundle: english.bundle, locale: english.locale) == "Stop the session to archive it")
    let menu = sessionMenu(row, bundle: english.bundle, locale: english.locale).flatMap { $0 }
    #expect(menu.first { $0.title == "Archive" }?.disabledReason == "Stop the session to archive it")
    #expect(menu.first { $0.title == "Stop" }?.disabledReason == nil)
    // the same session once the last subagent ended: idle, Archive on
    let idle = sessionRows([try session("subagents", state: "idle")], bundle: english.bundle, locale: english.locale)[0]
    #expect(idle.state == .idle && archiveBlock(idle, bundle: english.bundle, locale: english.locale) == nil)
}

@Test func aSessionThatIsPreparingShowsAtOnceAsWorkingWhetherOrNotItsAgentHasStarted() throws {
    let rows = sessionRows([try session("p", state: "preparing", live: false), try session("q", state: "preparing", live: true)], bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.state) == [.working, .working])
}

@Test func aWorktreeSessionIsGroupedUnderItsBaseFolderAndAFolderSessionUnderItsFolder() throws {
    let rows = sessionRows([
        try session("tree", folder: "/Users/dev/.carrier/worktrees/web/fix", base: "/Users/dev/web"), try session("plain", folder: "/Users/dev/web"),
    ], bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.workspace) == ["web", "web"])
    #expect(sessionGroups(rows, bundle: english.bundle, locale: english.locale).map(\.title) == ["web"])
}

@Test func theSessionsOfARemovedProjectStayGroupedUnderItsFolderAsAPlainFolderWould() throws {
    let rows = sessionRows([
        try session("tree", folder: "/Users/dev/.carrier/worktrees/web/fix", base: "/Users/dev/web"), try session("plain", folder: "/Users/dev/web"),
    ], bundle: english.bundle, locale: english.locale)
    // the host took the entry out of projects.json
    #expect(try readProjects(Data(#"{"projects":[]}"#.utf8)).isEmpty)
    // the grouping reads the sessions' base folders, never the projects list: the same rows, the same group
    #expect(rows.map(\.base) == ["/Users/dev/web", "/Users/dev/web"])
    #expect(sessionGroups(rows, bundle: english.bundle, locale: english.locale).map(\.title) == ["web"] && sessionGroups(rows, bundle: english.bundle, locale: english.locale)[0].rows.count == 2)
}

@Test func twoGroupsWithTheSameNameShowTheirParentFolderAndOthersDoNot() throws {
    let rows = sessionRows([
        try session("1", folder: "/Users/dev/web"), try session("2", folder: "/Users/dev/work/web"), try session("3", folder: "/Users/dev/carrier"),
        try session("4", folder: "/Users/dev/web"),
    ], bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.workspace) == ["dev/web", "work/web", "carrier", "dev/web"])
    #expect(sessionGroups(rows, bundle: english.bundle, locale: english.locale).map(\.title) == ["carrier", "dev/web", "work/web"])
}

private let fixtures = testPaths().fixtures.path

@Test func theGoldenListGivesTheFixturesGroupsAndTheArchivedCount() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SocketChatHost(socketPath: { server.chatSocketPath })
    let rows = sessionRows(try await host.list(archived: false) + (try await host.list(archived: true)), bundle: english.bundle, locale: english.locale)
    #expect(sessionGroups(rows, bundle: english.bundle, locale: english.locale).map(\.title) == ["agent-forge", "carrier", "dev/web", "work/web"])
    #expect(archivedCount(rows) == 2)
}

private final class FakeHost: ChatHost, @unchecked Sendable {
    var active: [ChatSession]? = []
    var archived: [ChatSession]? = []
    var calls: [Bool] = []
    /// What `sessionUpdates` gives, then ends.
    var updates: [SessionsUpdate] = []
    var agentsAsked = 0

    func sessionUpdates() async -> AsyncStream<SessionsUpdate> {
        let given = updates
        return AsyncStream { continuation in
            for update in given { continuation.yield(update) }
            continuation.finish()
        }
    }

    func agents() async throws -> [ChatAgent] {
        agentsAsked += 1
        return []
    }
    func open(plan: SessionPlan) async throws -> String { "" }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived wanted: Bool) async throws -> [ChatSession] {
        calls.append(wanted)
        guard let answer = wanted ? archived : active else { throw ControlError.closed }
        return answer
    }
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: [], cursor: after) }
    func resume(_ id: String) async throws {}
    func send(_ id: String, _ text: String) async throws {}
    func interrupt(_ id: String) async throws {}
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func setOption(_ id: String, option: String, value: String) async throws {}
    var changes: [String] = []
    var refuse: [String: Error] = [:]
    func archive(_ id: String, _ archived: Bool) async throws {
        changes.append("\(archived ? "archive" : "restore") \(id)")
        if let error = refuse[id] { throw error }
    }
    func close(_ id: String) async throws {
        changes.append("sleep \(id)")
        if let error = refuse[id] { throw error }
    }
    func delete(_ id: String) async throws {
        changes.append("delete \(id)")
        if let error = refuse[id] { throw error }
    }
    /// What `deletePreview` says per session; one with no entry is in a base folder. `previewError` makes the request fail.
    var worktrees: [String: SessionDeletePreview.Worktree] = [:]
    var previewError: Error?
    var previewed: [[String]] = []
    var listed: Set<ControlClient.Capability> = []
    func capabilities() async throws -> Set<ControlClient.Capability> { listed }
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] {
        previewed.append(ids)
        if let previewError { throw previewError }
        return ids.map { SessionDeletePreview(sessionId: $0, worktree: worktrees[$0]) }
    }
}

private final class Clock: @unchecked Sendable { var now = Date(timeIntervalSince1970: 1_800_000_000) }

/// A reader over a fake host, with the clock the test moves.
private func rig(_ host: FakeHost, archivedEvery: TimeInterval = 5) -> (read: () async -> SessionsUpdate, clock: Clock, reader: SessionsReader) {
    let clock = Clock()
    let reader = SessionsReader(archivedEvery: archivedEvery, now: { clock.now })
    return ({ await reader.read { try await host.list(archived: $0) }.update }, clock, reader)
}

private func ids(_ update: SessionsUpdate) -> [String] { (update.active + update.archived).map(\.id) }

@Test func theActiveListIsReadEveryCycleAndTheArchivedOneEveryFiveSeconds() async throws {
    let host = FakeHost()
    let (read, clock, _) = rig(host)
    for _ in 0..<7 {
        _ = await read()
        clock.now.addTimeInterval(1)
    }
    // cycles at 0...6 s: the archived list at 0 and at 5
    #expect(host.calls == [false, true, false, false, false, false, false, true, false])
}

@Test func theArchivedListIsReadEveryMinuteUnlessTheAppChangedIt() async throws {
    let host = FakeHost()
    let (read, clock, reader) = rig(host, archivedEvery: 60)
    _ = await read()
    clock.now.addTimeInterval(59)
    _ = await read()
    #expect(host.calls == [false, true, false])
    clock.now.addTimeInterval(1)
    _ = await read()
    #expect(host.calls == [false, true, false, false, true])
    // an archive, a restore or a delete made in the app reads it at once
    clock.now.addTimeInterval(1)
    reader.invalidateArchived()
    _ = await read()
    #expect(host.calls.suffix(2) == [false, true])
}

@Test func aSessionThatLeavesTheActiveListMakesTheArchivedOneReadAtOnce() async throws {
    let host = FakeHost()
    host.active = [try session("a"), try session("b")]
    let (read, clock, _) = rig(host, archivedEvery: 60)
    var update = await read()
    #expect(ids(update) == ["a", "b"] && update.archived.isEmpty)
    // the host's clock archives b: it is no longer active and the cached archived list does not have it
    host.active = [try session("a")]
    host.archived = [try session("b", archived: true)]
    clock.now.addTimeInterval(2)
    update = await read()
    #expect(ids(update) == ["a", "b"] && update.archived.count == 1)
    // nothing left the active list: the archived list waits for its minute
    host.archived = [try session("b", archived: true), try session("z", archived: true)]
    clock.now.addTimeInterval(2)
    update = await read()
    #expect(update.archived.count == 1)
}

@Test func aSessionThatLeftTheActiveListIsNotLostWhenTheArchivedListFailsOnce() async throws {
    let host = FakeHost()
    host.active = [try session("a"), try session("b")]
    let (read, clock, reader) = rig(host, archivedEvery: 60)
    _ = await read()
    host.active = [try session("a")]
    host.archived = nil // the archived list fails right when b left the active one
    clock.now.addTimeInterval(2)
    var update = await read()
    #expect(update.authoritative == false)
    host.archived = [try session("b", archived: true)]
    clock.now.addTimeInterval(2)
    update = await read()
    #expect(ids(update) == ["a", "b"] && update.archived.count == 1 && update.authoritative)
    // the same for a list the app asked to read again
    host.active = [try session("a"), try session("c")]
    host.archived = []
    clock.now.addTimeInterval(2)
    _ = await read()
    reader.invalidateArchived()
    host.archived = nil
    clock.now.addTimeInterval(2)
    _ = await read()
    host.archived = [try session("z", archived: true)]
    clock.now.addTimeInterval(2)
    update = await read()
    #expect(ids(update).contains("z"))
}

@Test func aHostThatDoesNotAnswerGivesTheLastListsAsStaleAndTheArchivedListIsReadAgainWhenItComesBack() async throws {
    let host = FakeHost()
    host.active = [try session("a")]
    host.archived = [try session("x", archived: true)]
    let (read, clock, _) = rig(host)
    var update = await read()
    #expect(ids(update) == ["a", "x"] && update.stale == false)
    host.active = nil
    clock.now.addTimeInterval(1)
    update = await read()
    // the failure carries what was last good, never an empty list: what the person has seen is compared with that
    #expect(update.stale && ids(update) == ["a", "x"] && update.authoritative == false)
    host.active = [try session("a")]
    clock.now.addTimeInterval(1)
    update = await read()
    // the archived list is read again as soon as the host answers
    #expect(host.calls.suffix(2) == [false, true])
    #expect(update.stale == false && ids(update) == ["a", "x"])
}

@Test func theIdsAreAuthoritativeOnlyInACycleThatReadBothListsAndTheHostAnswered() async throws {
    let host = FakeHost()
    host.active = [try session("a")]
    host.archived = [try session("x", archived: true)]
    let (read, clock, _) = rig(host)
    var update = await read()
    #expect(update.authoritative)

    // an active failure keeps the lists and must not trigger session terminal pruning
    host.active = nil
    clock.now.addTimeInterval(1)
    update = await read()
    #expect(update.stale && update.authoritative == false)

    // recovery is authoritative once both lists succeed again
    host.active = [try session("a")]
    clock.now.addTimeInterval(1)
    update = await read()
    #expect(update.authoritative && Set(ids(update)) == ["a", "x"])

    // a session that leaves the active list reads the archived list again at once, so the ids pruning sees are never from a stale
    // snapshot: here the host's clock archived `a`, and it is still known
    host.archived = [try session("x"), try session("a")]
    host.active = []
    clock.now.addTimeInterval(1)
    update = await read()
    #expect(update.authoritative && Set(ids(update)) == ["a", "x"])

    // a cached archived list (within archivedEvery) is not authoritative
    clock.now.addTimeInterval(1)
    update = await read()
    #expect(update.authoritative == false && update.stale == false)

    // once archivedEvery elapses and archived refreshes cleanly, it is again
    clock.now.addTimeInterval(5)
    update = await read()
    #expect(update.authoritative)

    // an archived list that fails also suppresses it
    let partial = FakeHost()
    partial.active = [try session("live")]
    partial.archived = nil
    update = await rig(partial).read()
    #expect(update.authoritative == false && update.stale == false)
}

@Test func aHostThatFailsOnTheFirstReadGivesAStaleUpdateWithNoSessions() async throws {
    // the first list of a window opened before the host is up (a cold start)
    let host = FakeHost()
    host.active = nil
    let update = await rig(host).read()
    #expect(update.stale && update.active.isEmpty && update.archived.isEmpty)
}

@Test func anArchivedListThatFailsKeepsTheLastOneAndTriesAgainNextCycle() async throws {
    let host = FakeHost()
    host.active = [try session("a")]
    host.archived = [try session("x", archived: true)]
    let (read, clock, _) = rig(host)
    _ = await read()
    host.archived = nil
    clock.now.addTimeInterval(5)
    var update = await read()
    #expect(ids(update) == ["a", "x"])
    host.archived = []
    clock.now.addTimeInterval(1)
    update = await read()
    #expect(ids(update) == ["a"])
}

@Test func theWaitBetweenReadsDoublesWithEachMissUpToHalfAMinuteWhileNobodyLooksAndTenSecondsWhileSomeoneDoes() {
    #expect(sessionsPollWait(pace: 2, failures: 0, looking: false) == 2 && sessionsPollWait(pace: 2, failures: 0, looking: true) == 2)
    #expect((1...6).map { sessionsPollWait(pace: 5, failures: $0, looking: false) } == [10, 20, 30, 30, 30, 30])
    #expect((1...6).map { sessionsPollWait(pace: 2, failures: $0, looking: false) } == [4, 8, 16, 30, 30, 30])
    #expect(sessionsPollWait(pace: 10, failures: 1, looking: false) == 20 && sessionsPollWait(pace: 10, failures: 2, looking: false) == 30)
    // someone looks: a host restarted by hand shows within 10 seconds, as the window's own poll did
    #expect((1...6).map { sessionsPollWait(pace: 2, failures: $0, looking: true) } == [4, 8, 10, 10, 10, 10])
    #expect(sessionsPollWait(pace: 5, failures: 1, looking: true) == 10 && sessionsPollWait(pace: 10, failures: 3, looking: true) == 10)
}

/// The poller over the updates a host gives.
private func follow(_ updates: [SessionsUpdate]) async throws -> (rows: [[String]], authoritative: [Set<String>]) {
    let host = FakeHost()
    var rows: [[String]] = []
    var authoritative: [Set<String>] = []
    let poller = ChatSessionsPoller(host: host, onAuthoritativeSessionIds: { authoritative.append($0) }) { rows.append($0.map(\.id)) }
    host.updates = updates
    await poller.run()
    return (rows, authoritative)
}

@Test func thePollerReadsTheAgentsBeforeTheFirstRowThatNamesANewOneSinceItsMarkIsLookedUpByThem() async throws {
    let host = FakeHost()
    let a = try session("a")
    host.updates = [SessionsUpdate(active: [a], archived: []), SessionsUpdate(active: [a], archived: [])]
    var askedWhenDrawn: [Int] = []
    await ChatSessionsPoller(host: host) { _ in askedWhenDrawn.append(host.agentsAsked) }.run()
    #expect(askedWhenDrawn == [1, 1])
}

@Test func thePollerPublishesTheActiveAndTheArchivedSessionsAsRowsAndSaysTheIdsOnlyWhenTheyAreAuthoritative() async throws {
    let a = try session("a"), x = try session("x", archived: true)
    let (rows, authoritative) = try await follow([
        SessionsUpdate(active: [a], archived: [x], authoritative: true),
        SessionsUpdate(active: [a], archived: [x]),
    ])
    #expect(rows == [["a", "x"], ["a", "x"]] && authoritative == [["a", "x"]])
}

@Test func aStaleUpdateChangesNothingInThePoller() async throws {
    let a = try session("a")
    let (rows, authoritative) = try await follow([
        SessionsUpdate(active: [a], archived: [], authoritative: true),
        SessionsUpdate(active: [a], archived: [], stale: true),
        SessionsUpdate(active: [], archived: [], stale: true),
    ])
    // the failure published nothing, not even an empty list
    #expect(rows == [["a"]] && authoritative == [["a"]])
}

// The Sessions home: search across active and archived, filters, sorts, counts and the empty states, over rows.

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func row(
    _ id: String, _ title: String = "t", workspace: String = "web", agent: String = "claude", state: SessionState = .idle, ago: TimeInterval = 60,
    archived: Bool = false, kept: Bool = false, deleteAt: Date? = nil
) -> SessionRow {
    SessionRow(id: id, title: title, workspace: workspace, agent: agent, state: state, updatedAt: now.addingTimeInterval(-ago), archived: archived, kept: kept, deleteAt: deleteAt)
}

private let sample = [
    row("a", "Rate-limit the webhook", workspace: "api", state: .working, ago: 30),
    row("b", "Billing schema", workspace: "api", agent: "codex", state: .waiting, ago: 240),
    row("c", "Pricing copy", workspace: "web", ago: 7200),
    row("d", "Old spike", workspace: "web", agent: "codex", ago: 86400 * 3),
    row("x", "Rate limit v1", workspace: "api", ago: 86400 * 12, archived: true),
]

@Test func theSubtitleCountsActiveSessionsAndTheOnesThatWaitForThePerson() {
    #expect(sessionsPage(sample, now: now, bundle: english.bundle, locale: english.locale).subtitle == "4 active · 1 waits for you")
    #expect(sessionsPage([sample[0], sample[1], row("w", state: .waiting)], now: now, bundle: english.bundle, locale: english.locale).subtitle == "3 active · 2 wait for you")
    #expect(sessionsPage([sample[0], sample[2]], now: now, bundle: english.bundle, locale: english.locale).subtitle == "2 active")
    #expect(sessionsPage([sample[4]], now: now, bundle: english.bundle, locale: english.locale).subtitle == "")
}

@Test func aFilterKeepsWhatMatchesAndTheSubtitleSaysHowManyOfTheActiveOnes() {
    let page = sessionsPage(sample, filter: SessionFilter(statuses: [.needsYou]), now: now, bundle: english.bundle, locale: english.locale)
    #expect(page.groups.flatMap(\.rows).map(\.id) == ["b"])
    #expect(page.subtitle == "1 of 4 · 1 waits for you")
    let codex = sessionsPage(sample, filter: SessionFilter(agents: ["codex"]), now: now, bundle: english.bundle, locale: english.locale)
    #expect(codex.groups.flatMap(\.rows).map(\.id) == ["b", "d"])
    // statuses and agents together both have to hold; within a kind any of the ticked ones does
    let both = SessionFilter(statuses: [.idle, .needsYou], agents: ["codex"])
    #expect(sessionsPage(sample, filter: both, now: now, bundle: english.bundle, locale: english.locale).groups.flatMap(\.rows).map(\.id) == ["b", "d"])
}

@Test func theFilterCountsItsTickedValuesAndHasAChipForEachThatRemovesIt() {
    var filter = SessionFilter(statuses: [.working, .needsYou], agents: ["codex"])
    #expect(filter.count == 3 && SessionFilter().count == 0)
    #expect(filter.chips == [.status(.needsYou), .status(.working), .agent("codex")])
    #expect(filter.chips.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Needs you", "Working", "codex"])
    filter.remove(.status(.working))
    #expect(filter.chips == [.status(.needsYou), .agent("codex")])
    filter.remove(.agent("codex"))
    filter.remove(.status(.needsYou))
    #expect(filter == SessionFilter())
}

@Test func searchFindsActiveThenArchivedByTitleWorkspaceOrAgentAndSaysHowManyResults() {
    let page = sessionsPage(sample, query: "rate", now: now, bundle: english.bundle, locale: english.locale)
    #expect(page.groups.flatMap(\.rows).map(\.id) == ["a", "x"])
    #expect(page.subtitle == "2 results")
    #expect(sessionsPage(sample, query: "API", now: now, bundle: english.bundle, locale: english.locale).groups.flatMap(\.rows).map(\.id) == ["a", "b", "x"])
    #expect(sessionsPage(sample, query: "codex", now: now, bundle: english.bundle, locale: english.locale).groups.flatMap(\.rows).map(\.id) == ["b", "d"])
    #expect(sessionsPage(sample, query: "billing", now: now, bundle: english.bundle, locale: english.locale).subtitle == "1 result")
}

@Test func aFilterNarrowsASearchToo() {
    let page = sessionsPage(sample, query: "rate", filter: SessionFilter(statuses: [.working]), now: now, bundle: english.bundle, locale: english.locale)
    #expect(page.groups.flatMap(\.rows).map(\.id) == ["a"])
}

@Test func theSortsGroupByWorkspaceByAgeAndByStatus() {
    #expect(sessionsPage(sample, by: .workspace, now: now, bundle: english.bundle, locale: english.locale).groups.map(\.title) == ["api", "web"])
    #expect(sessionsPage(sample, by: .age, now: now, bundle: english.bundle, locale: english.locale).groups.map(\.title) == ["Today", "Last 7 days"])
    #expect(sessionsPage(sample, by: .status, now: now, bundle: english.bundle, locale: english.locale).groups.map(\.title) == ["Needs you", "Idle", "Working"])
}

@Test func withNoActiveSessionsThePageIsNoSessionsYetEvenWhenSomethingIsArchived() {
    #expect(sessionsPage([], now: now, bundle: english.bundle, locale: english.locale).emptyState == .noSessions)
    #expect(sessionsPage([sample[4]], now: now, bundle: english.bundle, locale: english.locale).emptyState == .noSessions)
    #expect(sessionsPage(sample, now: now, bundle: english.bundle, locale: english.locale).emptyState == nil)
}

@Test func aSearchOrAFilterThatMatchesNothingIsNoSessionsMatch() {
    #expect(sessionsPage(sample, query: "zzz", now: now, bundle: english.bundle, locale: english.locale).emptyState == .noSessionsMatch)
    #expect(sessionsPage(sample, filter: SessionFilter(statuses: [.working], agents: ["codex"]), now: now, bundle: english.bundle, locale: english.locale).emptyState == .noSessionsMatch)
    #expect(sessionsPage([], query: "x", now: now, bundle: english.bundle, locale: english.locale).emptyState == .noSessionsMatch)
}

private func worktreeSession() throws -> ChatSession {
    try JSONDecoder().decode(
        ChatSession.self,
        from: Data(
            """
            {"id":"t","agent":"claude","harness":"claude","folder":"/w/fix","workspace":{"kind":"worktree","base":"/Users/dev/web","branch":"carrier/fix","from":"main","path":"/w/fix"},
             "title":"Fix login","state":"idle","createdAt":1,"lastActiveAt":2,"archived":false,"live":false}
            """.utf8))
}

@Test func theTitleBarSaysTheTitleAndTheWorkspaceOfAFolderSession() throws {
    let row = sessionRows([try session("plain", folder: "/Users/dev/web", title: "Explore")], bundle: english.bundle, locale: english.locale)[0]
    #expect(conversationTitle(row, bundle: english.bundle, locale: english.locale) == "Explore")
    #expect(conversationSubtitle(row) == "web")
}

@Test func theTitleBarSaysTheWorktreeFolderOfAWorktreeSession() throws {
    let row = sessionRows([try worktreeSession()], bundle: english.bundle, locale: english.locale)[0]
    // the project and, after it, the worktree's folder
    #expect(conversationSubtitle(row) == "web · fix")
    #expect(row.branchFrom == "main")
}

@Test func aSessionWithoutATitleIsANewSessionInTheTitleBar() throws {
    #expect(conversationTitle(sessionRows([try session("n", title: nil)])[0], bundle: english.bundle, locale: english.locale) == "New session")
}

// The Archive page: the archived rows, searched and sorted, counted, with its empty states.

private let activeSample = sample.filter { $0.archived == false }

private let archived = [
    row("x", "Rate limit v1", workspace: "api", ago: 86400 * 12, archived: true),
    row("y", "Old spike", workspace: "web", agent: "codex", ago: 86400 * 45, archived: true),
    row("z", "Billing notes", workspace: "api", agent: "codex", ago: 86400 * 2, archived: true),
    row("w", "Pricing copy", workspace: "Web2", ago: 86400 * 40, archived: true),
]

@Test func theArchiveListsOnlyArchivedSessionsByDateArchivedNewestFirst() {
    let page = archivePage(activeSample + archived, now: now, bundle: english.bundle, locale: english.locale)
    #expect(page.groups.map(\.title) == ["Last 30 days", "Older"])
    #expect(page.groups.map { $0.rows.map(\.id) } == [["z", "x"], ["w", "y"]])
    #expect(page.subtitle == "4 sessions" && page.emptyState == nil && page.canClear)
}

@Test func theArchiveSortsByProjectIgnoringCaseAndANonEmptyGroupOnly() {
    let page = archivePage(archived, by: .project, now: now, bundle: english.bundle, locale: english.locale)
    #expect(page.groups.map(\.title) == ["api", "web", "Web2"])
    #expect(page.groups.map { $0.rows.map(\.id) } == [["z", "x"], ["y"], ["w"]])
    #expect(archivePage([archived[0]], now: now, bundle: english.bundle, locale: english.locale).groups.map(\.title) == ["Last 30 days"])
}

@Test func archiveSearchFindsByTitleWorkspaceOrAgentAndNeverListsActiveSessions() {
    #expect(archivePage(activeSample + archived, query: "rate", now: now, bundle: english.bundle, locale: english.locale).groups.flatMap(\.rows).map(\.id) == ["x"])
    #expect(archivePage(activeSample + archived, query: "API", now: now, bundle: english.bundle, locale: english.locale).groups.flatMap(\.rows).map(\.id) == ["z", "x"])
    let codex = archivePage(activeSample + archived, query: "codex", now: now, bundle: english.bundle, locale: english.locale)
    #expect(codex.groups.flatMap(\.rows).map(\.id) == ["z", "y"] && codex.subtitle == "2 results")
    #expect(archivePage(archived, query: "billing", now: now, bundle: english.bundle, locale: english.locale).subtitle == "1 result")
}

@Test func anArchiveWithNothingIsNothingArchivedAndASearchWithNoResultIsNoSessionsMatch() {
    let empty = archivePage(sample.filter { $0.archived == false }, now: now, bundle: english.bundle, locale: english.locale)
    #expect(empty.emptyState == .nothingArchived && empty.subtitle == "" && empty.canClear == false)
    #expect(EmptyState.nothingArchived.title(bundle: english.bundle, locale: english.locale) == "Nothing archived" && EmptyState.nothingArchived.line(bundle: english.bundle, locale: english.locale) == "Archived sessions are kept here.")
    #expect(archivePage(archived, query: "zzz", now: now, bundle: english.bundle, locale: english.locale).emptyState == .noSessionsMatch)
    #expect(archivePage(archived, query: "zzz", now: now, bundle: english.bundle, locale: english.locale).canClear)
    #expect(archivePage([], query: "zzz", now: now, bundle: english.bundle, locale: english.locale).emptyState == .nothingArchived)
}

@Test func theCountIsOfTheArchivedSessionsAndFollowsAnArchiveOrARestore() {
    var rows = sample
    #expect(archivedCount(rows) == 1)
    rows[0].archived = true
    #expect(archivedCount(rows) == 2 && archivePage(rows, now: now, bundle: english.bundle, locale: english.locale).subtitle == "2 sessions")
    rows[0].archived = false
    rows[4].archived = false
    #expect(archivedCount(rows) == 0)
}

@Test func theArchiveSortIsRememberedAndDefaultsToDateArchived() {
    let defaults = UserDefaults(suiteName: "archive-sort-\(UUID().uuidString)")!
    let store = SidebarStore(defaults: defaults)
    #expect(store.archiveSort == .dateArchived)
    store.archiveSort = .project
    #expect(SidebarStore(defaults: defaults).archiveSort == .project)
}

@Test func clearSessionsNamesTheCountAndDeleteNamesTheSession() {
    #expect(clearSessionsQuestion(count: 5, bundle: english.bundle, locale: english.locale).title == "Delete all 5 archived sessions?")
    #expect(clearSessionsQuestion(count: 5, bundle: english.bundle, locale: english.locale).confirm == "Delete all")
    #expect(clearSessionsQuestion(count: 1, bundle: english.bundle, locale: english.locale).title == "Delete the archived session?")
    #expect(deleteSessionQuestion(row("x", "Old spike"), bundle: english.bundle, locale: english.locale).title == "Delete \u{201C}Old spike\u{201D}?")
}

private func worktree(dirty: Int, unpushed: Int) -> SessionDeletePreview.Worktree {
    SessionDeletePreview.Worktree(path: "/home/.carrier/chat/worktrees/o/r/x", branch: "carrier/x", dirty: dirty, unpushed: unpushed)
}

private func preview(_ id: String, _ worktree: SessionDeletePreview.Worktree?) -> SessionDeletePreview { SessionDeletePreview(sessionId: id, worktree: worktree) }

@Test func deletingASessionInABaseFolderKeepsThePlainText() {
    let plain = deleteSessionQuestion(row("x", "Old spike"), bundle: english.bundle, locale: english.locale)
    #expect(plain.message == "Its transcript is removed and cannot be brought back.")
    #expect(deleteSessionQuestion(row("x", "Old spike"), worktree: nil, bundle: english.bundle, locale: english.locale) == plain)
}

@Test func deletingASessionInAWorktreeSaysWhatWouldBeLost() {
    let t = "Its transcript is removed and cannot be brought back."
    #expect(deleteSessionQuestion(row("x", "t"), worktree: worktree(dirty: 3, unpushed: 2), bundle: english.bundle, locale: english.locale).message
        == "3 uncommitted files and 2 commits that exist nowhere else will be removed with its worktree. " + t)
    #expect(deleteSessionQuestion(row("x", "t"), worktree: worktree(dirty: 1, unpushed: 0), bundle: english.bundle, locale: english.locale).message == "1 uncommitted file will be removed with its worktree. " + t)
    #expect(deleteSessionQuestion(row("x", "t"), worktree: worktree(dirty: 0, unpushed: 1), bundle: english.bundle, locale: english.locale).message == "1 commit that exists nowhere else will be removed with its worktree. " + t)
    #expect(deleteSessionQuestion(row("x", "t"), worktree: worktree(dirty: 0, unpushed: 4), bundle: english.bundle, locale: english.locale).message == "4 commits that exist nowhere else will be removed with its worktree. " + t)
}

@Test func deletingASessionInAWorktreeThatHoldsNothingSaysOnlyThatTheWorktreeGoes() {
    #expect(deleteSessionQuestion(row("x", "t"), worktree: worktree(dirty: 0, unpushed: 0), bundle: english.bundle, locale: english.locale).message
        == "Its worktree will be removed. Its transcript is removed and cannot be brought back.")
}

@Test func theClearAlertNamesTheTotalAndSaysWhatTheWorktreesWouldLose() {
    let t = "Their transcripts are removed and cannot be brought back."
    // none: base folders only, or no preview at all
    #expect(clearSessionsQuestion(count: 3, previews: [preview("a", nil), preview("b", nil), preview("c", nil)], bundle: english.bundle, locale: english.locale).message == t)
    #expect(clearSessionsQuestion(count: 3, bundle: english.bundle, locale: english.locale).title == "Delete all 3 archived sessions?")
    // worktrees that hold nothing
    #expect(clearSessionsQuestion(count: 3, previews: [preview("a", worktree(dirty: 0, unpushed: 0)), preview("b", nil)], bundle: english.bundle, locale: english.locale).message == t + " 1 of them works in a worktree, which will be removed too.")
    #expect(clearSessionsQuestion(count: 3, previews: [preview("a", worktree(dirty: 0, unpushed: 0)), preview("b", worktree(dirty: 0, unpushed: 0))], bundle: english.bundle, locale: english.locale).message
        == t + " 2 of them work in worktrees, which will be removed too.")
    // dirty only, unpushed only, both
    #expect(clearSessionsQuestion(count: 2, previews: [preview("a", worktree(dirty: 2, unpushed: 0)), preview("b", nil)], bundle: english.bundle, locale: english.locale).message
        == t + " 1 of them works in a worktree that would lose work: 2 uncommitted files will be removed with it.")
    #expect(clearSessionsQuestion(count: 2, previews: [preview("a", worktree(dirty: 0, unpushed: 1)), preview("b", nil)], bundle: english.bundle, locale: english.locale).message
        == t + " 1 of them works in a worktree that would lose work: 1 commit that exists nowhere else will be removed with it.")
    // several: the totals add up, a worktree that loses nothing is not counted among them
    #expect(clearSessionsQuestion(count: 5, previews: [
        preview("a", worktree(dirty: 2, unpushed: 1)), preview("b", worktree(dirty: 1, unpushed: 3)), preview("c", worktree(dirty: 0, unpushed: 0)), preview("d", nil), preview("e", nil),
    ], bundle: english.bundle, locale: english.locale).message == t + " 2 of them work in worktrees that would lose work: 3 uncommitted files and 4 commits that exist nowhere else will be removed with them.")
}

// Archive, restore, delete and clear through a fake host.

@MainActor @Test func archivingRestoringAndDeletingAskTheHostAndSayThatTheListsChanged() async {
    let host = FakeHost()
    let actions = SessionActions(host: host, log: { _ in })
    var changed = 0
    actions.changed = { changed += 1 }
    #expect(await actions.archive("a") == nil)
    #expect(await actions.restore("a") == nil)
    #expect(await actions.delete("b") == nil)
    #expect(host.changes == ["archive a", "restore a", "delete b"] && changed == 3)
}

@MainActor @Test func sendingToSleepClosesTheAgentAndSaysThatTheListsChanged() async {
    let host = FakeHost()
    let actions = SessionActions(host: host, log: { _ in })
    var changed = 0
    actions.changed = { changed += 1 }
    #expect(await actions.sleep("a") == nil)
    #expect(host.changes == ["sleep a"] && changed == 1)
}

@MainActor @Test func theMenuOffersRegenerateTitleOnlyAfterTheHostListsIt() async {
    let host = FakeHost()
    let actions = SessionActions(host: host, log: { _ in })
    #expect(actions.canRegenerateTitle == false)
    await actions.learnHost()
    #expect(actions.canRegenerateTitle == false)
    host.listed = [.regenerateTitle]
    await actions.learnHost()
    #expect(actions.canRegenerateTitle)
}

@MainActor @Test func sessionActionsRespectTerminalRemovalConfirmationAndCleanUpOnSuccess() async {
    let host = FakeHost()
    let actions = SessionActions(host: host, log: { _ in })
    var removed: [String] = []
    var seenKinds: [SessionRemovalKind] = []
    actions.confirmSessionRemoval = { kind, ids in
        seenKinds.append(kind)
        return ids.contains("blocked") == false
    }
    actions.didRemoveSession = { removed.append($0) }

    #expect(await actions.archive("blocked") == nil)
    #expect(await actions.delete("blocked") == nil)
    #expect(await actions.clear(["a", "blocked"]) == nil)
    #expect(host.changes.isEmpty)
    #expect(removed.isEmpty)
    #expect(seenKinds == [.archive, .delete, .clear])

    #expect(await actions.archive("a") == nil)
    #expect(await actions.delete("b") == nil)
    #expect(await actions.clear(["c", "d"]) == nil)
    #expect(host.changes == ["archive a", "delete b", "delete c", "delete d"])
    #expect(removed == ["a", "b", "c", "d"])
    #expect(seenKinds == [.archive, .delete, .clear, .archive, .delete, .clear])
}

@MainActor @Test func onlyADeleteTheHostAcceptedForgetsWhatIsKeptForTheSession() async {
    let host = FakeHost()
    let actions = SessionActions(host: host, log: { _ in })
    var forgotten: [String] = []
    actions.didDeleteSession = { forgotten.append($0) }

    #expect(await actions.archive("a") == nil)  // archived: it can be restored with its options
    #expect(forgotten.isEmpty)
    #expect(await actions.delete("b") == nil)
    #expect(await actions.clear(["c", "d"]) == nil)
    #expect(forgotten == ["b", "c", "d"])
}

@MainActor @Test func aRefusalIsReturnedInWordsAndNothingChanges() async {
    let host = FakeHost()
    host.refuse["a"] = ControlError.remote(.words("This session is working; interrupt or close it first, then archive it"))
    let actions = SessionActions(host: host, log: { _ in })
    var changed = 0
    actions.changed = { changed += 1 }
    #expect(await actions.archive("a") == "This session is working; interrupt or close it first, then archive it")
    #expect(changed == 0)
}

@MainActor @Test func anArchivedSessionIsDrawnArchivedAtOnceUntilTheHostListsItSoAndComesBackIfRefused() async {
    func row(_ id: String, archived: Bool = false) -> SessionRow {
        SessionRow(id: id, title: id, workspace: "w", agent: "claude", state: .idle, updatedAt: Date(timeIntervalSince1970: 0), archived: archived)
    }
    let host = FakeHost()
    host.refuse["no"] = ControlError.remote(.words("This session is working"))
    let actions = SessionActions(host: host, log: { _ in })
    var said = 0
    actions.archivingChanged = { said += 1 }
    #expect(await actions.archive("a") == nil)
    // the host answered, but its list still has the session active: it stays out of the active ones
    #expect(actions.archiving == ["a"] && said == 1)
    actions.settle([row("a")])
    #expect(actions.archiving == ["a"])
    // the list caught up, or the session is gone
    actions.settle([row("a", archived: true)])
    #expect(actions.archiving.isEmpty)
    #expect(await actions.archive("b") == nil)
    actions.settle([])
    #expect(actions.archiving.isEmpty)
    // refused: it comes back, and the change is said twice (it went, it returned)
    said = 0
    #expect(await actions.archive("no") == "This session is working")
    #expect(actions.archiving.isEmpty && said == 2)
    // restored before the host listed it archived
    #expect(await actions.archive("c") == nil)
    #expect(await actions.restore("c") == nil)
    #expect(actions.archiving.isEmpty)
}

@Test func aNapCutShortReturnsAtOnceAndAWakeBeforeItStartsSkipsIt() async {
    let nap = PollNap()
    let started = ContinuousClock.now
    // the nap is a minute and the limit half of it: a nap that was not cut short fails, and a runner too busy to start a task for several
    // seconds (it took twelve in CI) does not
    async let sleeping: Void = nap.sleep(seconds: 60)
    try? await Task.sleep(for: .milliseconds(50))
    nap.wake()
    await sleeping
    #expect(ContinuousClock.now - started < .seconds(30))
    // woken while a read is in flight: the next wait does not happen
    nap.wake()
    let again = ContinuousClock.now
    await nap.sleep(seconds: 60)
    #expect(ContinuousClock.now - again < .seconds(30))
    // and the one after that waits again
    let third = ContinuousClock.now
    async let last: Void = nap.sleep(seconds: 0.2)
    await last
    #expect(ContinuousClock.now - third >= .milliseconds(150))
}

@MainActor @Test func aHostThatDoesNotAnswerIsLoggedAndSaidAndARefusalIsNotLogged() async {
    let host = FakeHost()
    host.refuse["a"] = ControlError.closed
    host.refuse["b"] = ControlError.remote(.words("unknown session"))
    var logged: [String] = []
    let actions = SessionActions(host: host, log: { logged.append($0) })
    #expect(await actions.delete("a") == "The chat host is not answering")
    #expect(await actions.delete("b") == "unknown session")
    #expect(logged.count == 1 && logged[0].contains("could not delete"))
}

@MainActor @Test func clearDeletesEverySessionAndAnswersNothingWhenAllWentThrough() async {
    let host = FakeHost()
    let actions = SessionActions(host: host, log: { _ in })
    #expect(await actions.clear(["a", "b", "c"]) == nil)
    #expect(host.changes == ["delete a", "delete b", "delete c"])
}

@MainActor @Test func clearKeepsGoingPastARefusalAndSaysHowManyWentAndWhy() async {
    let host = FakeHost()
    host.refuse["b"] = ControlError.remote(.words("This session was resumed meanwhile; close it first"))
    let actions = SessionActions(host: host, log: { _ in })
    let said = await actions.clear(["a", "b", "c"])
    #expect(host.changes == ["delete a", "delete b", "delete c"])
    #expect(said == "Deleted 2 of 3 archived sessions. This session was resumed meanwhile; close it first")
}

@MainActor @Test func clearSaysHowManyWentInSpanishInItsSingularAndPluralCases() async {
    let host = FakeHost()
    host.refuse["a"] = ControlError.closed
    let actions = SessionActions(host: host, log: { _ in })
    #expect(await actions.clear(["a"], bundle: spanish.bundle, locale: spanish.locale) == "Se eliminaron 0 de 1 sesión archivada. The chat host is not answering")
    #expect(await actions.clear(["a", "b"], bundle: spanish.bundle, locale: spanish.locale) == "Se eliminaron 0 de 2 sesiones archivadas. The chat host is not answering")
}

@MainActor @Test func clearStopsWhenTheHostStopsAnswering() async {
    let host = FakeHost()
    host.refuse["a"] = ControlError.closed
    let actions = SessionActions(host: host, log: { _ in })
    #expect(await actions.clear(["a", "b"]) == "Deleted 0 of 2 archived sessions. The chat host is not answering")
    #expect(host.changes == ["delete a"])
}

@Test func anInvalidatedArchivedListIsReadAtTheNextCycleWhateverItsAge() async throws {
    let host = FakeHost()
    host.active = [try session("a")]
    host.archived = [try session("x", archived: true)]
    let (read, _, reader) = rig(host)
    _ = await read()
    host.archived = []
    var update = await read()
    #expect(update.archived.count == 1)
    reader.invalidateArchived()
    update = await read()
    #expect(update.archived.isEmpty)
    #expect(host.calls == [false, true, false, false, true])
}

// The real client against the fixture host.

@Test func theClientArchivesRestoresAndDeletesOnTheFixtureHostAndItRefusesAWorkingSession() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SocketChatHost(socketPath: { server.chatSocketPath })
    let idle = "c3d4e5f6-2a1b-4c8d-9e0f-1a2b3c4d5e03"
    let working = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"
    try await host.archive(idle, true)
    #expect(try await host.list(archived: true).count == 3)
    #expect(try await host.list(archived: false).count == 22)
    try await host.archive(idle, false)
    #expect(try await host.list(archived: true).count == 2)
    await #expect(throws: ControlError.remote(.words("This session is working; interrupt or close it first, then archive it"))) { try await host.archive(working, true) }
    let old = "d4e5f6a7-3b2c-4d9e-8f1a-2b3c4d5e6f04"
    try await host.delete(old)
    #expect(try await host.list(archived: true).map(\.id) == ["e5f6a7b8-4c3d-4e0f-9a2b-3c4d5e6f7a05"])
    await #expect(throws: ControlError.remote(.words("unknown session"))) { try await host.delete(old) }
    await #expect(throws: ControlError.remote(.sessionIdInvalid)) { try await host.delete("../x") }
}

@MainActor @Test func aConversationOfAnArchivedSessionIsReadOnlyAndGetsItsBoxBackWhenRestored() async throws {
    let host = FakeHost()
    host.archived = [try session("a", live: false, archived: true)]
    let model = ConversationModel(host: host, sessionId: "a", log: { _ in })
    #expect(model.archived == false)
    await model.poll()
    #expect(model.archived && model.live == false && model.agent == "codex" && model.loaded)
    host.archived = []
    host.active = [try session("a")]
    await model.poll()
    #expect(model.archived == false)
}

@MainActor @Test func theClosedNoticeIsForASleepingSessionNotForOneOnItsWayToAnotherState() async throws {
    let host = FakeHost()
    // read for the first time and closed: asleep at once
    host.active = [try session("a", live: false)]
    let sleeping = ConversationModel(host: host, sessionId: "a", log: { _ in })
    await sleeping.poll()
    #expect(sleeping.asleep)
    // a live session that closes while it is open (archiving closes it before the list says archived) is not asleep yet
    host.active = [try session("b")]
    let leaving = ConversationModel(host: host, sessionId: "b", log: { _ in })
    await leaving.poll()
    host.active = [try session("b", live: false)]
    await leaving.poll()
    #expect(leaving.live == false && leaving.asleep == false)
    host.active = []
    host.archived = [try session("b", live: false, archived: true)]
    await leaving.poll()
    #expect(leaving.archived && leaving.asleep == false)
    // a session being prepared is closed too, and is not asleep
    host.active = [try session("c", state: "preparing", live: false)]
    let preparing = ConversationModel(host: host, sessionId: "c", log: { _ in })
    await preparing.poll()
    #expect(preparing.asleep == false)
}

// Delete and Clear ask the host what would be lost first, and a refusal of `delete` is told with the session left alone.

private func freshPreferences() -> AppPreferences { AppPreferences(defaults: UserDefaults(suiteName: "delete-\(UUID().uuidString)")!) }

@MainActor @Test func confirmingADeleteAsksThePreviewOfThatSessionAndBuildsItsQuestion() async {
    let host = FakeHost()
    host.worktrees["a"] = worktree(dirty: 2, unpushed: 1)
    let actions = SessionActions(host: host, preferences: freshPreferences(), log: { _ in })
    #expect(await actions.confirmDelete(row("a", "Fix login")) == .ask(deleteSessionQuestion(row("a", "Fix login"), worktree: worktree(dirty: 2, unpushed: 1), bundle: english.bundle, locale: english.locale)))
    #expect(await actions.confirmDelete(row("b", "Spike")) == .ask(deleteSessionQuestion(row("b", "Spike"), bundle: english.bundle, locale: english.locale)))
    #expect(host.previewed == [["a"], ["b"]] && host.changes.isEmpty)
}

@MainActor @Test func withTheQuestionSwitchedOffADeleteGoesAheadWithoutAskingTheHostAnything() async {
    let host = FakeHost()
    host.worktrees["a"] = worktree(dirty: 2, unpushed: 1)
    let preferences = freshPreferences()
    let actions = SessionActions(host: host, preferences: preferences, log: { _ in })
    preferences.confirmDelete = false
    #expect(await actions.confirmDelete(row("a", "Fix login")) == .proceed)
    #expect(host.previewed.isEmpty)
    preferences.confirmDelete = true
    #expect(await actions.confirmDelete(row("a", "Fix login")) != .proceed)
    #expect(host.previewed == [["a"]])
}

@MainActor @Test func aDeleteThatStopsProcessesAsksEvenWithTheQuestionSwitchedOff() async {
    let host = FakeHost()
    let preferences = freshPreferences()
    let actions = SessionActions(host: host, preferences: preferences, log: { _ in })
    preferences.confirmDelete = false
    var running = row("a", "Dev")
    running.background = [BackgroundTask(id: "p", kind: "local_bash", description: "pnpm dev", agentWork: false)]
    guard case .ask(let question) = await actions.confirmDelete(running) else { Issue.record("a delete that stops a process must ask"); return }
    #expect(question.message.hasPrefix("This stops pnpm dev"))
}

@MainActor @Test func cancellingTheQuestionDeletesNothingBecauseOnlyTheCallerDeletes() async {
    let host = FakeHost()
    let actions = SessionActions(host: host, preferences: freshPreferences(), log: { _ in })
    _ = await actions.confirmDelete(row("a", "t"))
    #expect(host.changes.isEmpty)
}

@MainActor @Test func confirmingClearAsksOnePreviewForAllTheSessions() async {
    let host = FakeHost()
    host.worktrees["b"] = worktree(dirty: 0, unpushed: 5)
    let actions = SessionActions(host: host, log: { _ in })
    let asked = await actions.confirmClear(["a", "b", "c"])
    #expect(asked == .ask(clearSessionsQuestion(count: 3, previews: [preview("a", nil), preview("b", worktree(dirty: 0, unpushed: 5)), preview("c", nil)], bundle: english.bundle, locale: english.locale)))
    #expect(host.previewed == [["a", "b", "c"]])
}

@MainActor @Test func aPreviewThatFailsIsToldInWordsAndLoggedUnlessTheHostRefusedIt() async {
    let host = FakeHost()
    var logged: [String] = []
    let actions = SessionActions(host: host, preferences: freshPreferences(), log: { logged.append($0) })
    host.previewError = ControlError.remote(.words("There is no such session"))
    #expect(await actions.confirmDelete(row("a", "t")) == .refused("There is no such session"))
    #expect(logged.isEmpty)
    host.previewError = ControlError.closed
    #expect(await actions.confirmClear(["a"]) == .refused("The chat host is not answering"))
    #expect(logged.count == 1 && logged[0].contains("would discard"))
}

@MainActor @Test func aWorktreeThatCannotBeRemovedRefusesTheDeleteInWordsAndTheSessionStays() async {
    let host = FakeHost()
    host.refuse["a"] = ControlError.remote(.words("The worktree could not be removed: it is in use by another process"))
    let actions = SessionActions(host: host, log: { _ in })
    var changed = 0
    actions.changed = { changed += 1 }
    #expect(await actions.delete("a") == "The worktree could not be removed: it is in use by another process")
    #expect(changed == 0)
    // in Clear sessions it is the first refusal that is told, with how many went
    host.refuse["b"] = ControlError.remote(.words("The worktree could not be removed: it is in use by another process"))
    #expect(await actions.clear(["a", "b", "c"]) == "Deleted 1 of 3 archived sessions. The worktree could not be removed: it is in use by another process")
    #expect(changed == 1)
}

@Test func theClientAsksTheFixtureHostWhatDeletingWouldDiscard() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SocketChatHost(socketPath: { server.chatSocketPath })
    let worktreeSession = "f6a7b8c9-5d4e-4f10-8b3c-4d5e6f7a8b06"
    let baseSession = "d4e5f6a7-3b2c-4d9e-8f1a-2b3c4d5e6f04"
    let previews = try await host.deletePreview([worktreeSession, baseSession])
    #expect(previews == [
        SessionDeletePreview(sessionId: worktreeSession, worktree: .init(path: "/Users/dev/.carrier/worktrees/web/fix-login", branch: "carrier/fix-login", dirty: 2, unpushed: 1)),
        SessionDeletePreview(sessionId: baseSession, worktree: nil),
    ])
    await #expect(throws: ControlError.remote(.words("There is no such session"))) { try await host.deletePreview([baseSession, "3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50"]) }
    await #expect(throws: ControlError.remote(.sessionIdInvalid)) { try await host.deletePreview(["../x"]) }
}

// When the clock deletes an archived session, and why a kept one is still there.

private func clockSession(_ extra: String) throws -> ChatSession {
    let json = """
        {"id":"c","agent":"codex","harness":"codex","folder":"/f","title":"t","state":"idle","createdAt":1,"lastActiveAt":1,"archived":true,"live":false\(extra)}
        """
    return try JSONDecoder().decode(ChatSession.self, from: Data(json.utf8))
}

@Test func aRowCarriesKeptAndTheDeleteDateAndAHostThatLeavesThemOutIsNotKeepingItAndGivesNoDate() throws {
    let kept = sessionRows([try clockSession(",\"kept\":true,\"deleteAt\":null")], bundle: english.bundle, locale: english.locale)[0]
    #expect(kept.kept && kept.deleteAt == nil)
    let due = sessionRows([try clockSession(",\"kept\":false,\"deleteAt\":1792000123456")], bundle: english.bundle, locale: english.locale)[0]
    #expect(due.kept == false && due.deleteAt == Date(timeIntervalSince1970: 1_792_000_123.456))
    let older = sessionRows([try clockSession("")], bundle: english.bundle, locale: english.locale)[0]
    #expect(older.kept == false && older.deleteAt == nil)
}

@Test func theArchivePageSaysWhenEachSessionIsDeletedAndWhyAKeptOneIsStillThere() {
    let day: TimeInterval = 86400
    func archivedRow(_ id: String, kept: Bool = false, deleteIn: TimeInterval? = nil) -> SessionRow {
        row(id, "s \(id)", workspace: "api", ago: day, archived: true, kept: kept, deleteAt: deleteIn.map { now.addingTimeInterval($0) })
    }
    let page = archivePage([
        archivedRow("due", deleteIn: 12 * day), archivedRow("part", deleteIn: 11.2 * day), archivedRow("tomorrow", deleteIn: day),
        archivedRow("late", deleteIn: -3600), archivedRow("kept", kept: true), archivedRow("never"),
    ], now: now, bundle: english.bundle, locale: english.locale)
    #expect(page.notes == [
        "due": "Deletes in 12 days", "part": "Deletes in 12 days", "tomorrow": "Deletes in 1 day", "late": "Deletes soon",
        "kept": "Kept because its worktree has unsaved work",
    ])
    #expect(archivePage(activeSample, now: now, bundle: english.bundle, locale: english.locale).notes.isEmpty)
}

@Test func aRowHasEveryProviderTheSessionRanOnAndAHostThatDoesNotSayLeavesItsOwn() throws {
    func decoded(_ extra: String) throws -> ChatSession {
        try JSONDecoder().decode(ChatSession.self, from: Data(
            """
            {"id":"p","agent":"codex","harness":"codex","folder":"/w","title":"Hola","state":"idle","createdAt":1,"lastActiveAt":2,"archived":false,"live":false\(extra)}
            """.utf8))
    }
    #expect(sessionRows([try decoded(#","providers":["claude","codex"]"#)], bundle: english.bundle, locale: english.locale)[0].providers == ["claude", "codex"])
    #expect(sessionRows([try decoded("")], bundle: english.bundle, locale: english.locale)[0].providers == ["codex"])
}
