import Foundation
import Testing
@testable import CarrierCore

private func session(
    _ id: String, folder: String = "/Users/dev/carrier", base: String? = nil, state: String = "idle", live: Bool = true, archived: Bool = false,
    title: String? = "t", lastActiveAt: Int = 1_792_000_000_000
) throws -> SessionRecord {
    let workspace = base.map { ",\"workspace\":{\"kind\":\"worktree\",\"base\":\"\($0)\",\"branch\":\"carrier/fix\"}" } ?? ""
    let name = title.map { "\"\($0)\"" } ?? "null"
    let json = """
        {"id":"\(id)","agent":"codex","harness":"codex","folder":"\(folder)"\(workspace),"title":\(name),"state":"\(state)",
         "createdAt":1,"lastActiveAt":\(lastActiveAt),"archived":\(archived),"live":\(live)}
        """
    return try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
}

private func decodedSession(_ extra: String, state: String = "idle", live: Bool = true) throws -> SessionRecord {
    try JSONDecoder().decode(
        SessionRecord.self,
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

@Test func aSessionIsDrawnAsWorkingWhileItsTurnRunsAndAsWaitingForItsAgentsOnceItEnded() throws {
    func row(_ extra: String) throws -> SessionRow {
        try #require(sessionRows([try decodedSession(extra, state: "working")], bundle: english.bundle, locale: english.locale).first)
    }
    let agent = #","background":[{"id":"a","kind":"local_agent","description":"review","agentWork":true}]"#
    let (during, after) = (try row(#","turn":true"# + agent), try row(#","turn":false"# + agent))
    #expect(during.turnState == .working && during.homeStatus(bundle: english.bundle, locale: english.locale) == .working(waitingOn: "Waiting on review"))
    #expect(after.turnState == .idle && after.homeStatus(bundle: english.bundle, locale: english.locale) == .waitingOn("Waiting on review"))
    // it is not done: nothing is told and it is still in Working
    #expect(after.state == .working && after.isWorking && after.status == .working && after.unread == false)
    #expect(archiveBlock(after, bundle: english.bundle, locale: english.locale) != archiveBlock(during, bundle: english.bundle, locale: english.locale))
    // a host that does not say, and the moment before the turn that follows the last agent
    #expect(try row(agent).turnState == .working && row(#","turn":false"#).turnState == .working)
    // the clock goes on after the turn, and a new turn begins again
    var keeper = WorkingOrder()
    func since(_ row: SessionRow, _ at: Double) -> Double? {
        var rows = [row]
        rows[0].updatedAt = Date(timeIntervalSince1970: at)
        keeper.apply(to: &rows)
        return rows[0].workingSince?.timeIntervalSince1970
    }
    #expect(since(during, 10) == 10 && since(after, 20) == 10 && since(during, 30) == 30)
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

@Test func aGroupIsTitledWithTheProjectsNameAndTwoNamesKeepTheirParentFolder() throws {
    let projects = testRows(
        try readProjects(Data(#"{"projects":[{"path":"/Users/dev/web","origin":"added","name":"Site"},{"path":"/Users/dev/api","origin":"added"}]}"#.utf8)),
        remote: { _ in nil }
    )
    let rows = sessionRows([try session("a", folder: "/Users/dev/web"), try session("b", folder: "/Users/dev/api"), try session("c", folder: "/Users/dev/other")], bundle: english.bundle, locale: english.locale)
    #expect(retitled(rows, projects: { _ in projects }).map(\.workspace) == ["Site", "api", "other"])
    #expect(retitled(rows, projects: { _ in [] }).map(\.workspace) == rows.map(\.workspace))

    // one name on two folders: the parent folder is added to each, whether the name is the project's or the folder's
    let clash = testRows(
        try readProjects(Data(#"{"projects":[{"path":"/Users/dev/web","origin":"added","name":"api"}]}"#.utf8)), remote: { _ in nil }
    )
    let apis = sessionRows([try session("a", folder: "/Users/dev/web"), try session("b", folder: "/Users/me/api")], bundle: english.bundle, locale: english.locale)
    #expect(retitled(apis, projects: { _ in clash }).map(\.workspace) == ["dev/api", "me/api"])
    let twoNames = testRows(
        try readProjects(Data(#"{"projects":[{"path":"/Users/dev/web","origin":"added","name":"Site"},{"path":"/Users/me/web","origin":"added","name":"Site"}]}"#.utf8)),
        remote: { _ in nil }
    )
    let moved = sessionRows([try session("a", folder: "/Users/dev/web"), try session("b", folder: "/Users/me/web")], bundle: english.bundle, locale: english.locale)
    #expect(retitled(moved, projects: { _ in twoNames }).map(\.workspace) == ["dev/Site", "me/Site"])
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

private let fixtures = testPaths().fixtures.path

@Test func theGoldenListGivesTheFixturesGroupsAndTheArchivedCount() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let rows = sessionRows(try await host.list(archived: false) + (try await host.list(archived: true)), bundle: english.bundle, locale: english.locale)
    // the fixture's pinned session leaves its group for the Pinned one, and the scratch one is the Scratch group: both before the projects, and its row says Scratch where the others say their project
    #expect(sessionGroups(rows, bundle: english.bundle, locale: english.locale).map(\.title) == ["Pinned", "Scratch", "agent-forge", "carrier", "dev/web", "work/web"])
    #expect(rows.filter(\.scratch).map(\.workspace) == ["Scratch"])
    #expect(archivedCount(rows) == 2)
}

private final class FakeHost: SessionsHost, @unchecked Sendable {
    var active: [SessionRecord]? = []
    var archived: [SessionRecord]? = []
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
    func list(archived wanted: Bool) async throws -> [SessionRecord] {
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
    func pin(_ id: String, _ pinned: Bool) async throws {
        changes.append("\(pinned ? "pin" : "unpin") \(id)")
        if let error = refuse[id] { throw error }
    }
    func snooze(_ id: String, until: Date?) async throws {
        changes.append("snooze \(id) \(until.map { String($0.epochMilliseconds) } ?? "nil")")
        if let error = refuse[id] { throw error }
    }
    func seen(_ id: String, at: Date) async throws {
        changes.append("seen \(id) \(at.epochMilliseconds)")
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

// The Sessions home: search across active and archived, filters, sorts, counts and the empty states, over rows.

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func row(
    _ id: String, _ title: String = "t", workspace: String = "web", agent: String = "claude", state: SessionState = .idle, ago: TimeInterval = 60,
    archived: Bool = false, kept: Bool = false, deleteAt: Date? = nil, scratch: Bool = false
) -> SessionRow {
    SessionRow(id: id, title: title, workspace: workspace, agent: agent, state: state, updatedAt: now.addingTimeInterval(-ago), archived: archived, kept: kept, deleteAt: deleteAt, scratch: scratch)
}

private let sample = [
    row("a", "Rate-limit the webhook", workspace: "api", state: .working, ago: 30),
    row("b", "Billing schema", workspace: "api", agent: "codex", state: .waiting, ago: 240),
    row("c", "Pricing copy", workspace: "web", ago: 7200),
    row("d", "Old spike", workspace: "web", agent: "codex", ago: 86400 * 3),
    row("x", "Rate limit v1", workspace: "api", ago: 86400 * 12, archived: true),
]

@Test func theFilterCountsItsTickedValuesAndHasAChipForEachThatRemovesIt() {
    var filter = SessionFilter(statuses: [.working, .needsYou], agents: ["codex"])
    #expect(filter.count == 3 && SessionFilter().count == 0)
    #expect(filter.chips() == [.status(.needsYou), .status(.working), .agent("codex")])
    #expect(filter.chips().map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Needs you", "Working", "codex"])
    filter.remove(.status(.working))
    #expect(filter.chips() == [.status(.needsYou), .agent("codex")])
    filter.remove(.agent("codex"))
    filter.remove(.status(.needsYou))
    #expect(filter == SessionFilter())
}

private func worktreeSession() throws -> SessionRecord {
    try JSONDecoder().decode(
        SessionRecord.self,
        from: Data(
            """
            {"id":"t","agent":"claude","harness":"claude","folder":"/w/fix","workspace":{"kind":"worktree","base":"/Users/dev/web","branch":"carrier/fix","from":"main","path":"/w/fix"},
             "title":"Fix login","state":"idle","createdAt":1,"lastActiveAt":2,"archived":false,"live":false}
            """.utf8))
}

@Test func theTitleBarSaysTheTitleAndTheWorkspaceOfAFolderSession() throws {
    let row = sessionRows([try session("plain", folder: "/Users/dev/web", title: "Explore")], bundle: english.bundle, locale: english.locale)[0]
    #expect(conversationTitle(row, bundle: english.bundle, locale: english.locale) == "Explore")
    #expect(row.workspace == "web" && conversationWorktree(row) == nil)
}

@Test func theTitleBarSaysTheWorktreeFolderOfAWorktreeSession() throws {
    let row = sessionRows([try worktreeSession()], bundle: english.bundle, locale: english.locale)[0]
    #expect(row.workspace == "web" && conversationWorktree(row) == "fix")
    #expect(row.branchFrom == "main")
}

@Test func theTitleBarOfAProviderRunSaysItsTaskAndTheSessionThatStartedIt() throws {
    let parent = try #require(sessionRows([try session("p", title: "Ship the fix")], bundle: english.bundle, locale: english.locale).first)
    let key = SessionKey(thisMac: "p")
    let named = runHeader(OpenRun(title: "Review the diff", parent: key), parent: parent, bundle: english.bundle, locale: english.locale)
    #expect(named.title == "Review the diff" && named.subtitle == "Ship the fix")
    let bare = runHeader(OpenRun(title: nil, parent: key), parent: nil, bundle: english.bundle, locale: english.locale)
    #expect(bare.title == "Run" && bare.subtitle == "Run")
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

@Test func theArchiveSortsByProjectIgnoringCaseAndANonEmptyGroupOnly() {
    let page = archivePage(archived, by: .project, now: now, bundle: english.bundle, locale: english.locale)
    #expect(page.groups.map(\.title) == ["api", "web", "Web2"])
    #expect(page.groups.map { $0.rows.map(\.id) } == [["z", "x"], ["y"], ["w"]])
    #expect(archivePage([archived[0]], now: now, bundle: english.bundle, locale: english.locale).groups.map(\.title) == ["Last 30 days"])
}

@Test func anArchiveWithNothingIsNothingArchivedAndASearchWithNoResultIsNoSessionsMatch() {
    let empty = archivePage(sample.filter { $0.archived == false }, now: now, bundle: english.bundle, locale: english.locale)
    #expect(empty.emptyState == .nothingArchived && empty.subtitle == "" && empty.canClear == false)
    #expect(EmptyState.nothingArchived.title(bundle: english.bundle, locale: english.locale) == "Nothing archived" && EmptyState.nothingArchived.line(bundle: english.bundle, locale: english.locale) == "Archived sessions are kept here.")
    #expect(archivePage(archived, query: "zzz", now: now, bundle: english.bundle, locale: english.locale).emptyState == .noSessionsMatch)
    #expect(archivePage(archived, query: "zzz", now: now, bundle: english.bundle, locale: english.locale).canClear)
    #expect(archivePage([], query: "zzz", now: now, bundle: english.bundle, locale: english.locale).emptyState == .nothingArchived)
}

private func worktree(dirty: Int, unpushed: Int) -> SessionDeletePreview.Worktree {
    SessionDeletePreview.Worktree(path: "/home/.carrier/sessions/worktrees/o/r/x", branch: "carrier/x", dirty: dirty, unpushed: unpushed)
}

private func preview(_ id: String, _ worktree: SessionDeletePreview.Worktree?) -> SessionDeletePreview { SessionDeletePreview(sessionId: id, worktree: worktree) }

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

private func key(_ id: String) -> SessionKey { SessionKey(thisMac: id) }

@MainActor @Test func sessionActionsRespectTerminalRemovalConfirmationAndCleanUpOnSuccess() async {
    let host = FakeHost()
    let actions = SessionActions(hosts: { _ in host }, log: { _ in })
    var removed: [SessionKey] = []
    var seenKinds: [SessionRemovalKind] = []
    actions.confirmSessionRemoval = { kind, ids in
        seenKinds.append(kind)
        return ids.contains(key("blocked")) == false
    }
    actions.didRemoveSession = { removed.append($0) }

    #expect(await actions.archive(key("blocked")) == nil)
    #expect(await actions.delete(key("blocked")) == nil)
    #expect(await actions.clear([key("a"), key("blocked")]) == nil)
    #expect(host.changes.isEmpty)
    #expect(removed.isEmpty)
    #expect(seenKinds == [.archive, .delete, .clear])

    #expect(await actions.archive(key("a")) == nil)
    #expect(await actions.delete(key("b")) == nil)
    #expect(await actions.clear([key("c"), key("d")]) == nil)
    #expect(host.changes == ["archive a", "delete b", "delete c", "delete d"])
    #expect(removed.map(\.id) == ["a", "b", "c", "d"])
    #expect(seenKinds == [.archive, .delete, .clear, .archive, .delete, .clear])
}

@MainActor @Test func theMarksGoToTheHostThatOwnsTheSessionAndWhatItRefusesComesBackInWords() async {
    let host = FakeHost()
    host.refuse["old"] = ControlError.remote(.words("unknown request"))
    var changed: [SessionKey] = []
    let actions = SessionActions(hosts: { _ in host }, log: { _ in })
    actions.changed = { changed.append($0) }
    let refusals = [
        await actions.pin(key("a"), true), await actions.pin(key("a"), false), await actions.snooze(key("a"), until: Date(ms: 9000)), await actions.snooze(key("a"), until: nil),
        await actions.seen(key("a"), at: Date(ms: 0)),
    ]
    #expect(refusals.allSatisfy { $0 == nil })
    #expect(host.changes == ["pin a", "unpin a", "snooze a 9000", "snooze a nil", "seen a 0"])
    #expect(changed.count == 5, "the lists are read again after each, which is how the change shows")
    // a server too old to know the request refuses it in words, and nothing is said changed
    changed = []
    let refused = [await actions.pin(key("old"), true), await actions.snooze(key("old"), until: nil), await actions.seen(key("old"), at: Date(ms: 1))]
    #expect(refused == ["unknown request", "unknown request", "unknown request"])
    #expect(changed.isEmpty)
    // a host that is gone is refused in words, and nothing is sent anywhere else
    let gone = SessionActions(hosts: { _ in nil }, log: { _ in })
    let missing = await gone.pin(key("a"), true)
    #expect(missing != nil)
}

@MainActor @Test func anArchivedSessionIsDrawnArchivedAtOnceUntilTheHostListsItSoAndComesBackIfRefused() async {
    func row(_ id: String, archived: Bool = false) -> SessionRow {
        SessionRow(id: id, title: id, workspace: "w", agent: "claude", state: .idle, updatedAt: Date(timeIntervalSince1970: 0), archived: archived)
    }
    let host = FakeHost()
    host.refuse["no"] = ControlError.remote(.words("This session is working"))
    let actions = SessionActions(hosts: { _ in host }, log: { _ in })
    var said = 0
    actions.archivingChanged = { said += 1 }
    #expect(await actions.archive(key("a")) == nil)
    // the host answered, but its list still has the session active: it stays out of the active ones
    #expect(actions.archiving == [key("a")] && said == 1)
    actions.settle([row("a")])
    #expect(actions.archiving == [key("a")])
    // the list caught up, or the session is gone
    actions.settle([row("a", archived: true)])
    #expect(actions.archiving.isEmpty)
    #expect(await actions.archive(key("b")) == nil)
    actions.settle([])
    #expect(actions.archiving.isEmpty)
    // refused: it comes back, and the change is said twice (it went, it returned)
    said = 0
    #expect(await actions.archive(key("no")) == "This session is working")
    #expect(actions.archiving.isEmpty && said == 2)
    // restored before the host listed it archived
    #expect(await actions.archive(key("c")) == nil)
    #expect(await actions.restore(key("c")) == nil)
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

@MainActor @Test func clearStopsWhenTheHostStopsAnswering() async {
    let host = FakeHost()
    host.refuse["a"] = ControlError.closed
    let actions = SessionActions(hosts: { _ in host }, log: { _ in })
    #expect(await actions.clear([key("a"), key("b")]) == "Deleted 0 of 2 archived sessions. The sessions service is not answering")
    #expect(host.changes == ["delete a"])
    // the same for one that cannot say whose device this is
    host.refuse["a"] = ControlError.unanswered
    _ = await actions.clear([key("a"), key("b")])
    #expect(host.changes == ["delete a", "delete a"])
}

// The real client against the fixture host.

@Test func theClientArchivesRestoresAndDeletesOnTheFixtureHostAndItRefusesAWorkingSession() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let idle = "c3d4e5f6-2a1b-4c8d-9e0f-1a2b3c4d5e03"
    let working = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"
    try await host.archive(idle, true)
    #expect(try await host.list(archived: true).count == 3)
    #expect(try await host.list(archived: false).count == 23)
    try await host.archive(idle, false)
    #expect(try await host.list(archived: true).count == 2)
    await #expect(throws: ControlError.remote(.words("This session is working; interrupt or close it first, then archive it"))) { try await host.archive(working, true) }
    let old = "d4e5f6a7-3b2c-4d9e-8f1a-2b3c4d5e6f04"
    try await host.delete(old)
    #expect(try await host.list(archived: true).map(\.id) == ["e5f6a7b8-4c3d-4e0f-9a2b-3c4d5e6f7a05"])
    await #expect(throws: ControlError.remote(.words("unknown session"))) { try await host.delete(old) }
    await #expect(throws: ControlError.remote(.sessionIdInvalid)) { try await host.delete("../x") }
}

@MainActor @Test func theClosedNoticeIsForASleepingSessionNotForOneOnItsWayToAnotherState() async throws {
    let host = FakeHost()
    // read for the first time and closed: asleep at once
    host.active = [try session("a", live: false)]
    let sleeping = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "a"), log: { _ in })
    await sleeping.poll()
    #expect(sleeping.asleep)
    // a live session that closes while it is open (archiving closes it before the list says archived) is not asleep yet
    host.active = [try session("b")]
    let leaving = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "b"), log: { _ in })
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
    let preparing = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "c"), log: { _ in })
    await preparing.poll()
    #expect(preparing.asleep == false)
}

// Delete and Clear ask the host what would be lost first, and a refusal of `delete` is told with the session left alone.

private func freshPreferences() -> AppPreferences { AppPreferences(defaults: UserDefaults(suiteName: "delete-\(UUID().uuidString)")!) }

@MainActor @Test func withTheQuestionSwitchedOffADeleteGoesAheadWithoutAskingTheHostAnything() async {
    let host = FakeHost()
    host.worktrees["a"] = worktree(dirty: 2, unpushed: 1)
    let preferences = freshPreferences()
    let actions = SessionActions(hosts: { _ in host }, preferences: preferences, log: { _ in })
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
    let actions = SessionActions(hosts: { _ in host }, preferences: preferences, log: { _ in })
    preferences.confirmDelete = false
    var running = row("a", "Dev")
    running.background = [BackgroundTask(id: "p", kind: "local_bash", description: "pnpm dev", agentWork: false)]
    guard case .ask(let question) = await actions.confirmDelete(running) else { Issue.record("a delete that stops a process must ask"); return }
    #expect(question.message.hasPrefix("This stops pnpm dev"))
}

@MainActor @Test func confirmingClearAsksOnePreviewForAllTheSessions() async {
    let host = FakeHost()
    host.worktrees["b"] = worktree(dirty: 0, unpushed: 5)
    let actions = SessionActions(hosts: { _ in host }, log: { _ in })
    let asked = await actions.confirmClear([row("a"), row("b"), row("c")])
    #expect(asked == .ask(clearSessionsQuestion(count: 3, previews: [preview("a", nil), preview("b", worktree(dirty: 0, unpushed: 5)), preview("c", nil)], bundle: english.bundle, locale: english.locale)))
    #expect(host.previewed == [["a", "b", "c"]])
}

// Story 6 of docs/specs/scratch-sessions.md: archiving and deleting a scratch session, by the person or by Clear, ask nothing.

@MainActor @Test func deletingAScratchSessionNeverAsksEvenWithTheQuestionOnAndProcessesRunning() async {
    let host = FakeHost()
    let preferences = freshPreferences()
    let actions = SessionActions(hosts: { _ in host }, preferences: preferences, log: { _ in })
    preferences.confirmDelete = true
    var scratch = row("a", "Review", workspace: "Scratch", scratch: true)
    #expect(await actions.confirmDelete(scratch) == .proceed)
    scratch.background = [BackgroundTask(id: "p", kind: "local_bash", description: "pnpm dev", agentWork: false)]
    #expect(await actions.confirmDelete(scratch) == .proceed)
    #expect(host.previewed.isEmpty)
    // the words of the archive's question hold for a project's session only
    #expect(processesStopped(scratch).isEmpty && archiveStopsQuestion(scratch) == nil)
    var project = scratch
    project.scratch = false
    #expect(archiveStopsQuestion(project) != nil)
}

@MainActor @Test func clearAsksOnlyAboutTheSessionsThatAreNotScratchAndNothingWhenAllAre() async {
    let host = FakeHost()
    let actions = SessionActions(hosts: { _ in host }, log: { _ in })
    #expect(await actions.confirmClear([row("s", scratch: true), row("t", scratch: true)]) == .proceed)
    #expect(host.previewed.isEmpty)
    let asked = await actions.confirmClear([row("s", scratch: true), row("p")])
    #expect(asked == .ask(clearSessionsQuestion(count: 2, previews: [preview("p", nil)], bundle: english.bundle, locale: english.locale)))
    #expect(host.previewed == [["p"]])
}

@MainActor @Test func aPreviewThatFailsIsToldInWordsAndLoggedUnlessTheHostRefusedIt() async {
    let host = FakeHost()
    var logged: [String] = []
    let actions = SessionActions(hosts: { _ in host }, preferences: freshPreferences(), log: { logged.append($0) })
    host.previewError = ControlError.remote(.words("There is no such session"))
    #expect(await actions.confirmDelete(row("a", "t")) == .refused("There is no such session"))
    #expect(logged.isEmpty)
    host.previewError = ControlError.closed
    #expect(await actions.confirmClear([row("a")]) == .refused("The sessions service is not answering"))
    #expect(logged.count == 1 && logged[0].contains("would discard"))
}

@Test func theClientAsksTheFixtureHostWhatDeletingWouldDiscard() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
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

private func clockSession(_ extra: String) throws -> SessionRecord {
    let json = """
        {"id":"c","agent":"codex","harness":"codex","folder":"/f","title":"t","state":"idle","createdAt":1,"lastActiveAt":1,"archived":true,"live":false\(extra)}
        """
    return try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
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
        key("due"): "Deletes in 12 days", key("part"): "Deletes in 12 days", key("tomorrow"): "Deletes in 1 day", key("late"): "Deletes soon",
        key("kept"): "Kept because its worktree has unsaved work",
    ])
    #expect(archivePage(activeSample, now: now, bundle: english.bundle, locale: english.locale).notes.isEmpty)
}


// Archive tells a scratch session apart (story 10 of docs/specs/scratch-sessions.md): archived records as the host lists them, through `sessionRows`.

private func archivedRecord(_ id: String, folder: String, scratch: Bool, extra: String = "", lastActiveAt: Int = 1_799_000_000_000) throws -> SessionRecord {
    let json = """
        {"id":"\(id)","agent":"claude","harness":"claude","folder":"\(folder)","title":"t\(id)","state":"idle","createdAt":1,"lastActiveAt":\(lastActiveAt),"archived":true,"live":false\(scratch ? ",\"scratch\":true" : "")\(extra)}
        """
    return try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
}

private func deleteAt(days: Double) -> String { ",\"kept\":false,\"deleteAt\":\(Int((now.timeIntervalSince1970 + days * 86400) * 1000))" }

@Test func anArchivedScratchRecordIsTaggedScratchCarriesWhenItIsDeletedAndNeverThatItIsKeptForUnsavedWork() throws {
    let rows = sessionRows([
        try archivedRecord("in", folder: "/w/scratch/a3000000-0000-4000-8000-000000000001", scratch: true, extra: deleteAt(days: 2)),
        try archivedRecord("soon", folder: "/w/scratch/a3000000-0000-4000-8000-000000000002", scratch: true, extra: deleteAt(days: -0.1)),
        // a host that said both: the scratch flag wins, since its files are what goes
        try archivedRecord("kept", folder: "/w/scratch/a3000000-0000-4000-8000-000000000003", scratch: true, extra: ",\"kept\":true,\"deleteAt\":null"),
        try archivedRecord("keptDated", folder: "/w/scratch/a3000000-0000-4000-8000-000000000004", scratch: true, extra: ",\"kept\":true" + String(deleteAt(days: 2).dropFirst(13))),
        try archivedRecord("project", folder: "/w/api", scratch: false, extra: ",\"kept\":true,\"deleteAt\":null"),
    ], bundle: english.bundle, locale: english.locale)
    let page = archivePage(rows, now: now, bundle: english.bundle, locale: english.locale)
    // the page's tag is the row's workspace (`RowTag`): Scratch for the scratch rows, the folder's name for the project's
    #expect(rows.map(\.workspace) == ["Scratch", "Scratch", "Scratch", "Scratch", "api"])
    #expect(page.notes == [
        key("in"): "Deletes in 2 days", key("soon"): "Deletes soon", key("keptDated"): "Deletes in 2 days", key("project"): "Kept because its worktree has unsaved work",
    ])
    #expect(page.notes[key("kept")] == nil)
}

@Test func theArchiveGroupsAScratchRecordByTheFlagAndNotByTheTitleOfAProjectCalledScratch() throws {
    let rows = sessionRows([
        try archivedRecord("s", folder: "/w/scratch/a3000000-0000-4000-8000-000000000001", scratch: true, lastActiveAt: 1_798_000_000_000),
        try archivedRecord("p", folder: "/w/Scratch", scratch: false, lastActiveAt: 1_799_000_000_000),
        try archivedRecord("a", folder: "/w/api", scratch: false, lastActiveAt: 1_798_500_000_000),
    ], bundle: english.bundle, locale: english.locale)
    let byProject = archivePage(rows, by: .project, now: now, bundle: english.bundle, locale: english.locale).groups
    #expect(byProject.map(\.scratch) == [true, false, false] && byProject.map { $0.rows.map(\.id) } == [["s"], ["a"], ["p"]])
    // by date archived the rows mix, the groups are the age buckets
    #expect(archivePage(rows, now: now, bundle: english.bundle, locale: english.locale).groups.map(\.title) == ["Last 30 days"])
    // `archivedGroups` of the shared list: by workspace the same two groups, by age one bucket with the three rows
    let byWorkspace = archivedGroups(rows, by: .workspace, bundle: english.bundle, locale: english.locale)
    #expect(byWorkspace.map(\.scratch) == [true, false, false] && byWorkspace.map { $0.rows.map(\.id) } == [["s"], ["a"], ["p"]])
    let byAge = archivedGroups(rows, by: .age, now: now, bundle: english.bundle, locale: english.locale)
    #expect(byAge.allSatisfy { $0.scratch == false } && byAge.flatMap(\.rows).count == 3)
}
