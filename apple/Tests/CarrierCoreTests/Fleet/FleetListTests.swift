import Foundation
import Testing

@testable import CarrierCore

// The one list of every host's Fleet (docs/specs/fleet-on-iphone.md, One list and What is wrong is said).

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let ms = now.epochMilliseconds
private let minute = 60_000

private func decoded<Value: Decodable>(_ json: String) -> Value { try! JSONDecoder().decode(Value.self, from: Data(json.utf8)) }

private func epic(_ issue: Int, repo: String = "acme/web", kind: String? = nil, stopped: Int = 5, started: Int = 60, resumes: Bool = false) -> PanelEpic {
    var epic: PanelEpic = decoded(
        """
        {"repo":"\(repo)","issue":\(issue),"status":"\(kind == nil ? "running" : "needs_human")","stage":"review","round":2,"maxReviews":5,"blockers":0,"stageSince":\(ms - 10 * minute),
        "issueUrl":"https://github.com/\(repo)/issues/\(issue)","title":"Epic \(issue)","startedAt":\(ms - started * minute)}
        """)
    if let kind { (epic.needsHumanKind, epic.finishedAt) = (kind, ms - stopped * minute) }
    if resumes { epic.resumeAt = ms + 30 * minute }
    return epic
}

private func queued(_ issue: Int, ago: Int) -> PanelSnapshot.QueuedEpic { PanelSnapshot.QueuedEpic(repo: "acme/web", issue: issue, title: "Epic \(issue)", queuedAt: ms - ago * minute) }
private func ready(_ issue: Int, ago: Int) -> PanelSnapshot.DoneEpic { PanelSnapshot.DoneEpic(repo: "acme/web", issue: issue, prNumber: 90, finishedAt: ms - ago * minute, title: "Epic \(issue)") }
private func ended(_ issue: Int, ago: Int, cancelled: String? = nil, merged: Bool = false) -> PanelSnapshot.FinishedEpic {
    decoded(
        """
        {"repo":"acme/web","issue":\(issue),"title":"Epic \(issue)","labels":[],"finishedAt":\(ms - ago * minute),"status":"\(merged ? "merged" : "cancelled")"\(cancelled.map { ",\"cancelKind\":\"\($0)\"" } ?? "")}
        """)
}

private let current: Set<Capability> = [.claims, .resumeWithAnswer, .waitForQuota, .resumeEpic]

private func snapshot(
    _ epics: [PanelEpic] = [], queue: [PanelSnapshot.QueuedEpic] = [], done: [PanelSnapshot.DoneEpic] = [], finished: [PanelSnapshot.FinishedEpic] = [], paused: Bool = false,
    capabilities: Set<Capability> = current
) -> PanelSnapshot {
    var snapshot: PanelSnapshot = decoded(#"{"now":\#(ms),"slots":{"busy":0,"total":2},"queue":[],"epics":[],"startedAt":0,"repos":1,"paused":\#(paused),"done":[]}"#)
    (snapshot.epics, snapshot.queue, snapshot.done, snapshot.finished, snapshot.capabilities) = (epics, queue, done, finished, capabilities)
    return snapshot
}

private func studio(_ state: ConnectionState?, kept: PanelSnapshot? = nil, setUp: Bool? = nil) -> FleetHost { FleetHost(id: "studio", name: "Mac Studio", state: state, kept: kept, setUp: setUp) }
private func box(_ state: ConnectionState?, standing: ServerStanding = .connected(version: nil), kept: PanelSnapshot? = nil, setUp: Bool? = nil) -> FleetHost {
    FleetHost(id: "box", name: "linux-box", standing: standing, state: state, kept: kept, setUp: setUp)
}

private func list(_ hosts: FleetHost..., only: String? = nil) -> FleetList { FleetList(hosts, only: only, now: now, bundle: english.bundle, locale: english.locale) }

extension FleetList {
    fileprivate func issues(_ section: FleetSection) -> [Int] { rows(section).map(\.epic.issue) }
}

@Test func aHostThatIsStoppingCountsOnlyWhatCanStillBeAnswered() {
    var stopping = snapshot([epic(1, kind: "agent_needs_human"), epic(2, kind: "timeout")])
    #expect(list(studio(.running(stopping))).waiting == 2)
    stopping.stopping = true
    #expect(list(studio(.running(stopping))).waiting == 1, "an answer is kept for the next start, a resume is not")
}

@Test func theAgesOfAHostAreToldByItsOwnClock() {
    var ahead = studio(.running(snapshot([epic(1, kind: "timeout", stopped: 5)])))
    let right = list(ahead).rows(.yourTurn).map(\.line)
    // the phone is 20 minutes behind, and nothing else changes
    ahead.ahead = 20 * minute
    let behind = FleetList([ahead], now: now.addingTimeInterval(-20 * 60), bundle: english.bundle, locale: english.locale)
    #expect(behind.rows(.yourTurn).map(\.line) == right && right.first?.hasSuffix("5 min ago") == true)
}

@Test func theSectionsAreInOrderWithTheEmptyOnesLeftOut() {
    let one = snapshot([epic(1), epic(2, kind: "timeout", stopped: 9)], queue: [queued(3, ago: 4)], done: [ready(4, ago: 8)])
    let two = snapshot([epic(5), epic(6, kind: "agent_needs_human", stopped: 2)], queue: [queued(3, ago: 6), queued(7, ago: 9)], done: [ready(8, ago: 1)], finished: [ended(9, ago: 3, merged: true)])
    let joined = list(studio(.running(one)), box(.running(two)))
    #expect(joined.groups.map(\.section) == [.yourTurn, .ready, .running, .queued, .finished])
    #expect(joined.issues(.yourTurn) == [6, 2], "the last to stop first")
    #expect(joined.issues(.ready) == [8, 4])
    #expect(joined.issues(.running) == [1, 5])
    #expect(joined.issues(.queued) == [7, 3], "once, however many hosts queue it")
    #expect(joined.waiting == 2 && joined.page == .list && joined.notices == [])
}

@Test func aRowSaysWhereItStandsWhoTookItAndWhatToDo() throws {
    let joined = list(
        studio(.running(snapshot([epic(1), epic(2, kind: "agent_needs_human"), epic(3, kind: "timeout"), epic(4, kind: "usage_limit", resumes: true)], queue: [queued(5, ago: 1)], done: [ready(6, ago: 60)]))),
        box(.running(snapshot())))
    let running = try #require(joined.rows(.running).first)
    #expect(running.title == "Epic 1" && running.place == "web #1" && running.host?.name == "Mac Studio" && running.epic == EpicRef(host: "studio", repo: "acme/web", issue: 1))
    #expect(running.state == .running && running.action == nil && running.line.hasPrefix("Reviewing"))
    #expect(joined.rows(.yourTurn).map(\.action) == ["Answer", "View"])
    #expect(joined.rows(.yourTurn)[0].line.hasSuffix(" · 5 min ago"))
    #expect(joined.issues(.running) == [1, 4], "one that waits for its quota asks nothing")
    let waits = try #require(joined.rows(.queued).first)
    #expect(waits.host == nil && waits.line == "The first host with room takes it")
    #expect(joined.rows(.ready).first?.line == "PR #90 · 1 h ago")
}

@Test func withOneHostNoRowNamesIt() {
    let alone = list(studio(.running(snapshot([epic(1)], queue: [queued(2, ago: 1)]))))
    #expect(alone.groups.flatMap(\.rows).allSatisfy { $0.host == nil })
    #expect(alone.rows(.queued).first?.line == "Starts when there is room" && alone.filterable == [])
}

@Test func anIssueTwoHostsKnowShowsOnceByTheOneThatIsFurther() {
    func one(_ first: PanelSnapshot, _ second: PanelSnapshot) -> [String] {
        let forth = list(studio(.running(first)), box(.running(second))), back = list(box(.running(second)), studio(.running(first)))
        #expect(forth.groups.map(\.section) == back.groups.map(\.section) && forth.groups.flatMap(\.rows).map(\.epic) == back.groups.flatMap(\.rows).map(\.epic), "whatever host is first")
        return forth.groups.flatMap { group in group.rows.map { "\(group.section) \($0.epic.host)" } }
    }
    #expect(one(snapshot(queue: [queued(1, ago: 3)]), snapshot([epic(1)])) == ["running box"], "past the queue")
    #expect(one(snapshot(finished: [ended(1, ago: 1)]), snapshot([epic(1)])) == ["running box"], "not cancelled")
    #expect(one(snapshot(finished: [ended(1, ago: 9, merged: true)]), snapshot(done: [ready(1, ago: 2)])) == ["ready box"], "the newest")
    #expect(one(snapshot(finished: [ended(1, ago: 1, cancelled: "taken")]), snapshot(queue: [queued(1, ago: 5)])) == ["queued box"])
    #expect(one(snapshot(finished: [ended(1, ago: 9)]), snapshot(queue: [queued(1, ago: 5)])) == ["queued box"], "labelled again after it was cancelled")
    #expect(one(snapshot(finished: [ended(1, ago: 2)]), snapshot(queue: [queued(1, ago: 5)])) == ["finished studio"])
}

@Test func anEpicAnotherHostTookIsInNoSection() {
    #expect(list(studio(.running(snapshot(finished: [ended(1, ago: 1, cancelled: "taken")])))).groups == [])
}

@Test func theFilterKeepsOneHostsEpicsAndTheQueue() {
    let first = studio(.running(snapshot([epic(1)], queue: [queued(3, ago: 1)]))), second = box(.running(snapshot([epic(2, kind: "timeout")]))), idle = FleetHost(id: "idle", name: "Idle", state: .running(snapshot()))
    let kept = list(first, second, only: "studio")
    #expect(kept.issues(.running) == [1] && kept.issues(.queued) == [3] && kept.rows(.yourTurn) == [])
    #expect(kept.waiting == 1, "the tab counts them all")
    #expect(kept.filterable.map(\.name) == ["Mac Studio", "linux-box"])
    #expect(list(studio(.running(snapshot([epic(1)]))), second, idle, only: "idle").page == .filteredOut)
}

@Test func aHostThatDoesNotAnswerKeepsItsEpicsWithTheirAgeAndOffersNothing() throws {
    var kept = snapshot([epic(1), epic(2, kind: "agent_needs_human")], done: [ready(3, ago: 60)])
    kept.now = ms - 14 * minute
    let joined = list(studio(.running(snapshot([epic(4, kind: "timeout")]))), box(.unreachable, kept: kept))
    let away = try #require(joined.rows(.running).first)
    #expect(away.dimmed && away.line == "Status from 14 min ago" && away.host?.notAnswering == true)
    let asked = try #require(joined.rows(.yourTurn).first { $0.epic.issue == 2 })
    #expect(asked.dimmed && asked.action == nil)
    #expect(joined.waiting == 1 && joined.rows(.ready).first?.dimmed == true && joined.rows(.ready).first?.line == "PR #90 · Status from 14 min ago")
    #expect(list(box(nil, standing: .needsToken, kept: kept)).issues(.running) == [1], "one that refuses the token does not answer either")
}

@Test func aStoppedHostsEpicsAreLeftHalfway() {
    let kept = snapshot([epic(1), epic(2, kind: "agent_needs_human")], queue: [queued(3, ago: 1)])
    let joined = list(studio(.running(snapshot())), box(.stopped, kept: kept))
    #expect(joined.groups.map(\.section) == [.halfway, .queued] && joined.issues(.halfway) == [1, 2] && joined.waiting == 0)
    #expect(joined.rows(.halfway).map(\.line) == ["Stopped at: reviewing · 2 of 5 · just now", "Your turn when you start · just now"] && joined.rows(.halfway).allSatisfy { $0.action == nil })
    #expect(joined.rows(.queued).first?.line == "Starts when Fleet runs again")
    #expect(joined.notices.map(\.title) == ["Fleet is stopped on linux-box"])
}

@Test func aQueuedEpicIsOfTheHostThatWouldTakeIt() throws {
    let old = snapshot(queue: [queued(1, ago: 9)]), live = studio(.running(snapshot(queue: [queued(1, ago: 2)])))
    for other in [box(.unreachable, kept: old), box(.stopped, kept: old), box(.running(snapshot(queue: [queued(1, ago: 9)], paused: true)))] {
        for joined in [list(live, other), list(other, live)] {
            let row = try #require(joined.rows(.queued).first)
            #expect(row.epic.host == "studio" && row.dimmed == false && row.line == "Starts when there is room")
        }
    }
    let paused = studio(.running(snapshot(queue: [queued(1, ago: 2)], paused: true)))
    #expect(list(box(.unreachable, kept: old), paused).rows(.queued).first?.dimmed == false, "one that answers before one that does not")
    let asleep = try #require(page(1, box(.unreachable, kept: old)))
    #expect(asleep.notice(now: now, bundle: english.bundle, locale: english.locale)?.title == "linux-box is not answering", "nobody has it")
}

@Test func nothingIsPromisedWhileNoHostTakesEpics() {
    var stopping = snapshot(queue: [queued(1, ago: 2)])
    stopping.stopping = true
    for held in [snapshot(queue: [queued(1, ago: 2)], paused: true), stopping] {
        #expect(list(studio(.running(held))).rows(.queued).map(\.line) == ["Starts when Fleet runs again"])
    }
    #expect(list(studio(.running(snapshot(paused: true)))).page == .list, "its notice says it is paused")
    #expect(list(studio(.incompatible(update: nil))).page == .list, "its notice says it cannot be read")
}

@Test func whatIsWrongIsSaidWithTheHostsName() throws {
    #expect(list(studio(.running(snapshot(paused: true)))).notices.map(\.title) == ["Fleet is paused on Mac Studio"])
    var troubled = snapshot()
    troubled.watched = [decoded(#"{"repo":"acme/web","ok":false,"error":"GitHub refuses the token","agents":{"author":{"harness":"claude","model":"m"},"reviewer":{"harness":"codex","model":"m"}}}"#)]
    let refused = try #require(list(studio(.running(troubled))).notices.first)
    #expect(refused.title == "Mac Studio can't read web" && refused.line == "GitHub refuses the token")
    troubled.problem = "GitHub is not answering"
    #expect(list(studio(.running(troubled))).notices.map(\.line) == ["GitHub is not answering"])
    #expect(list(studio(.incompatible(update: nil))).notices.map(\.kind) == [.unreadable])
}

@Test func aHostTooOldToHonourClaimsIsSaidOnlyBesideAnother() {
    let old = box(.running(snapshot(capabilities: [.subscribe])))
    #expect(list(studio(.running(snapshot())), old).notices.map(\.title) == ["Update Carrier on linux-box"])
    #expect(list(old).notices == [])
    #expect(list(studio(.stopped, setUp: false), old).notices == [])
}

@Test func thePageSaysWhatThereIs() {
    #expect(list().page == .none)
    #expect(list(studio(nil)).page == .reading)
    #expect(list(studio(.stopped)).page == .reading, "whether it is set up is still asked")
    #expect(list(studio(.stopped, setUp: false)).page == .none)
    #expect(list(studio(.stopped, setUp: true)).page == .list, "stopped, which its notice says")
    #expect(list(studio(.unreachable)).page == .away)
    #expect(list(studio(.stopped, setUp: false), box(.unreachable)).page == .none)
    #expect(list(studio(.running(snapshot(done: [ready(1, ago: 1)])))).page == .idle)
    let half = list(studio(.running(snapshot([epic(1)]))), box(nil))
    #expect(half.page == .list && half.connecting == ["linux-box"])
}

// One epic's page.

private func page(_ issue: Int, of host: String = "studio", _ hosts: FleetHost...) -> FleetEpic? {
    if case .epic(let epic) = FleetEpic.page(EpicRef(host: host, repo: "acme/web", issue: issue), in: hosts) { epic } else { nil }
}

@Test func anEpicsPageFollowsItToTheHostThatTookIt() throws {
    let queue = studio(.running(snapshot(queue: [queued(3, ago: 4)])))
    #expect(try #require(page(3, queue)).ref.host == "studio")
    #expect(try #require(page(3, queue, box(.running(snapshot([epic(3)]))))).ref.host == "box", "another host took it from the queue")
    let taken = studio(.running(snapshot(finished: [ended(3, ago: 1, cancelled: "taken")])))
    #expect(try #require(page(3, taken, box(.running(snapshot([epic(3)]))))).ref.host == "box")
    // two hosts have it: the page stays with the one it was opened from
    #expect(try #require(page(3, studio(.running(snapshot([epic(3)]))), box(.running(snapshot([epic(3, started: 1)]))))).ref.host == "studio")
}

@Test func anEpicNobodyHasIsGoneAndOneOfAHostStillConnectingIsRead() {
    func outcome(_ host: FleetHost) -> String {
        switch FleetEpic.page(EpicRef(host: "studio", repo: "acme/web", issue: 3), in: [host]) {
        case .epic: "epic"
        case .reading: "reading"
        case .gone: "gone"
        }
    }
    #expect(outcome(studio(.running(snapshot()))) == "gone")
    #expect(outcome(studio(nil)) == "reading")
    #expect(outcome(box(.running(snapshot()))) == "gone", "its host was removed")
}

@Test func anEpicsPageSaysWhatIsWrongWithItsHost() throws {
    let kept = snapshot([epic(1), epic(2, kind: "agent_needs_human")], done: [ready(4, ago: 8)])
    let later = now.addingTimeInterval(14 * 60)
    func words(_ epic: FleetEpic) -> [String] { epic.notice(now: later, bundle: english.bundle, locale: english.locale).map { [$0.title, $0.line] } ?? [] }

    let away = try #require(page(1, studio(.unreachable, kept: kept)))
    #expect(words(away) == ["Mac Studio has it and isn't answering", "What you see is from 14 min ago. It may still be working. If that host was turned off, it goes on when it is back."])
    let header = away.header(nil, now: later, bundle: english.bundle, locale: english.locale)
    #expect(header.state == .waiting && header.status == "Status from 14 min ago")
    #expect(away.live == false)

    let off = try #require(page(1, studio(.stopped, kept: kept)))
    #expect(words(off) == ["Fleet is stopped on Mac Studio", "Start it in Carrier, on that host."])
    #expect(words(try #require(page(4, studio(.unreachable, kept: kept)))) == [], "it is over, whatever its host does")
    #expect(words(try #require(page(1, studio(.running(kept))))) == [])
}

@Test func theStepsOfAHostOutOfSightDoNotSayItStopped() throws {
    let kept = snapshot([epic(1), epic(2, kind: "agent_needs_human")])
    let sessions: SessionsReply = decoded(#"{"sessions":[{"executionId":"a","stage":"review","round":2,"role":"reviewer","status":"running","startedAt":1,"agent":{"harness":"codex","model":"gpt-5"}}]}"#)
    func steps(_ issue: Int, _ state: ConnectionState) throws -> [TimelineStep] {
        try #require(page(issue, studio(state, kept: kept))).steps(EpicData(sessions: sessions), bundle: english.bundle, locale: english.locale)
    }
    #expect(try steps(1, .running(kept)).contains { $0.state == .current && $0.agents.first?.working == true })
    #expect(try steps(1, .stopped).contains { $0.state == .halfway && $0.agents.first?.says != nil })
    #expect(try steps(1, .unreachable).contains { $0.state == .waiting && $0.agents.first?.says == nil && $0.agents.first?.working == false })
    #expect(try steps(2, .unreachable).contains { $0.line == Copy.fleetOffNeedsYou(bundle: english.bundle, locale: english.locale) } == false)
}

// MARK: the hosts with Fleet

@Test func aHostsRowSaysHowItsFleetGoesAndWhatCanBeAsked() {
    func row(_ host: FleetHost) -> FleetHostRow { FleetHostRow(host, bundle: english.bundle, locale: english.locale) }
    func said(_ host: FleetHost) -> String { row(host).line }
    let busy = snapshot([epic(1), epic(2), epic(3, kind: "timeout")])
    #expect(said(studio(.running(busy))) == "1 epic needs you · 2 epics running")
    #expect(row(studio(.running(busy))).command == .pause && row(studio(.running(busy))).attention)
    #expect(said(studio(.running(snapshot()))) == "Nothing running" && row(studio(.running(snapshot()))).attention == false)
    let paused = row(studio(.running(snapshot([epic(1)], paused: true))))
    #expect(paused.line == "Paused · 1 epic running" && paused.command == .resume)
    var stopping = snapshot([epic(1)])
    stopping.stopping = true
    #expect(said(studio(.running(stopping))) == "Stopping · 1 epic running" && row(studio(.running(stopping))).command == nil)
    let stopped = row(studio(.stopped, kept: busy))
    #expect(stopped.line == "Stopped. Start it in Carrier, on that host." && stopped.command == nil)
    #expect(said(studio(.stopped, setUp: false)) == "Not set up" && said(studio(.stopped)) == "Checking…")
    #expect(said(studio(.unreachable, kept: busy)) == "Not answering" && row(studio(.unreachable, kept: busy)).command == nil)
}
