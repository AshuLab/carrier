import Foundation
import Testing

@testable import CarrierCore

// The iPhone's Sessions list: the sidebar's rules fed by several servers with the marks their sessions carry, and what the person does to a row (shown at once, sent to its server, taken back when refused).

private let epoch = Date(timeIntervalSince1970: 1_800_000_000)

private let studioId = "studio", boxId = "box", homeId = "home"
private func label(_ id: String, _ name: String, _ status: HostStatus = .connected) -> HostLabel { HostLabel(id: id, name: name, icon: .desktop, status: status, answeredAt: epoch) }
private let studio = label(studioId, "Mac Studio"), box = label(boxId, "build-box"), home = label(homeId, "Home server")

private func row(
    _ id: String, host: String, workspace: String = "carrier", agent: String = "claude", state: SessionState = .idle, minutesAgo: Int = 1, pinned: Bool = false, snoozed: Bool = false,
    archived: Bool = false, stale: Bool = false, seenAgo: Int? = nil
) -> SessionRow {
    var made = SessionRow(
        id: id, host: host, title: "t\(id)", workspace: workspace, agent: agent, state: state, updatedAt: epoch.addingTimeInterval(Double(-60 * minutesAgo)), archived: archived,
        snoozedUntil: snoozed ? epoch.addingTimeInterval(7200) : nil, pinned: pinned, seenAt: seenAgo.map { epoch.addingTimeInterval(Double(-60 * $0)) }
    )
    made.unread = isUnread(state: state, updatedAt: made.updatedAt, seenAt: made.seenAt)
    made.stale = stale
    return made
}

private func change(_ host: String, _ rows: [SessionRow]) -> HostSessions {
    HostSessions(host: host, reach: .connected(version: nil), read: true, authoritative: true, active: rows.filter { $0.archived == false }, archived: rows.filter(\.archived))
}

/// A server that keeps the marks it is sent, or refuses them.
private final class MarkHost: SessionsHost, @unchecked Sendable {
    private let lock = NSLock()
    private var calls: [String] = []
    var refuses = false
    var down = false
    var told: [String] { lock.withLock { calls } }
    private func record(_ call: String) throws {
        lock.withLock { calls.append(call) }
        if down { throw ControlError.closed }
        if refuses { throw ControlError.remote(Refusal(code: "session.busy", text: "The session is busy")) }
    }

    func pin(_ id: String, _ pinned: Bool) async throws { try record("\(pinned ? "pin" : "unpin") \(id)") }
    func snooze(_ id: String, until: Date?) async throws { try record("snooze \(id) \(until == nil ? "off" : "on")") }
    func seen(_ id: String, at: Date) async throws { try record("seen \(id) \(at.epochMilliseconds)") }
    func archive(_ id: String, _ archived: Bool) async throws { try record("\(archived ? "archive" : "restore") \(id)") }
    func rename(_ id: String, _ title: String) async throws { try record("rename \(id) \(title)") }
    func close(_ id: String) async throws { try record("sleep \(id)") }
    func regenerateTitle(_ id: String) async throws -> String {
        try record("regenerate \(id)")
        return "A new title"
    }
    func delete(_ id: String) async throws { try record("delete \(id)") }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { ids.map { SessionDeletePreview(sessionId: $0, worktree: nil) } }

    func agents() async throws -> [ChatAgent] { [] }
    func open(plan: SessionPlan) async throws -> String { "" }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived: Bool) async throws -> [SessionRecord] { [] }
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: [], cursor: after) }
    func resume(_ id: String) async throws {}
    func send(_ id: String, _ text: String) async throws {}
    func interrupt(_ id: String) async throws { try record("stop \(id)") }
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func setOption(_ id: String, option: String, value: String) async throws {}
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
}

@MainActor private final class Clock { var now = epoch }

/// The registry's side of hiding a server: the label changes as `AllSessions.labels` would after `ServerRegistry.setHidden`.
@MainActor private final class Labels {
    var all: [HostLabel] = []
    var list: SessionsList?
    func hide(_ id: String, _ hidden: Bool) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        all[index].hidden = hidden
        list?.setHosts(all)
    }
}

@MainActor private struct Rig {
    let list: SessionsList
    let servers: [String: MarkHost]
    let clock = Clock()
    let labels = Labels()
    private let suite = "carrier-test-\(UUID().uuidString)"

    init(_ ids: [String] = [studioId, boxId]) {
        let servers = Dictionary(uniqueKeysWithValues: ids.map { ($0, MarkHost()) })
        let clock = clock
        let defaults = UserDefaults(suiteName: suite)!
        list = SessionsList(
            actions: SessionActions(hosts: { servers[$0.host] }, preferences: AppPreferences(defaults: defaults), log: { _ in }), store: SidebarStore(defaults: defaults), clock: { clock.now },
            hiding: { [labels] id, hidden in labels.hide(id, hidden) }, titles: TitleRegeneration(minimum: .zero, keeps: .zero), recents: RecentSearches(defaults: defaults))
        labels.list = list
        self.servers = servers
    }

    func answer(_ labels: [HostLabel], _ rows: [String: [SessionRow]]) {
        self.labels.all = labels
        list.setHosts(labels)
        for (host, held) in rows { list.adopt(change(host, held)) }
    }

    func clean() { UserDefaults().removePersistentDomain(forName: suite) }
}

@MainActor private func settle(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<2000 {
        if done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

private func titles(_ group: SessionGroup?) -> [String] { group?.rows.map(\.id) ?? [] }

// MARK: several servers, with the marks they carry

@MainActor @Test func theSessionOfACallIsNotOnThePhone() {
    let rig = Rig()
    defer { rig.clean() }
    var operatorRow = row("op", host: studioId, state: .waiting)
    operatorRow.call = true
    rig.answer([studio], [studioId: [row("s1", host: studioId), operatorRow]])
    #expect(rig.list.allRows.map(\.id) == ["s1"] && rig.list.waiting == 0)
}

@MainActor @Test func theListIsByHostWithPinnedOnTopSnoozedAndArchivedLeftOut() {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer(
        [studio, box],
        [
            studioId: [row("s1", host: studioId, pinned: true), row("s2", host: studioId), row("s3", host: studioId, snoozed: true), row("s4", host: studioId, archived: true)],
            boxId: [row("b1", host: boxId, minutesAgo: 3, pinned: true), row("b2", host: boxId, workspace: "web")],
        ])
    #expect(rig.list.sort == .status, "the phone starts by state, with several servers too")
    rig.list.setSort(.host)
    #expect(rig.list.sort == .host)
    #expect(titles(rig.list.sidebar.pinned) == ["s1", "b1"], "the pinned of every server in one group, newest first")
    #expect(rig.list.sidebar.hosts.map(\.host.id) == [studioId, boxId])
    #expect(rig.list.sidebar.hosts.map { $0.rows.map(\.id) } == [["s2"], ["b2"]], "pinned, snoozed and archived are not in the sections")
    #expect(rig.list.snoozedCount == 1 && rig.list.archivedCount == 1)
}

@MainActor @Test func aServerThatDoesNotAnswerKeepsItsSectionAndItsRowsDimmed() {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer(
        [studio, label(boxId, "build-box", .notAnswering)],
        [studioId: [row("s1", host: studioId)], boxId: [row("b1", host: boxId, stale: true), row("b2", host: boxId, state: .waiting, stale: true)]])
    rig.list.setSort(.host)
    let section = rig.list.sidebar.hosts.first { $0.host.id == boxId }
    #expect(section?.rows.map(\.id).sorted() == ["b1", "b2"] && section?.rows.allSatisfy(\.stale) == true)
    #expect(section?.host.notAnswering == true && section?.attention == false, "what a server that does not answer last said is no news")
    #expect(rig.list.waiting == 0)
}

@MainActor @Test func theFilterByStateAgentAndHostAppliesAcrossServersAndAHostThatLeavesIsLetGo() {
    let rig = Rig([studioId, boxId, homeId])
    defer { rig.clean() }
    rig.answer(
        [studio, box, home],
        [
            studioId: [row("s1", host: studioId, state: .waiting), row("s2", host: studioId, agent: "codex")],
            boxId: [row("b1", host: boxId, agent: "codex", state: .waiting), row("b2", host: boxId)],
            homeId: [row("h1", host: homeId, state: .working)],
        ])
    rig.list.setSort(.host)
    rig.list.filter = SessionFilter(statuses: [.needsYou])
    #expect(rig.list.sidebar.rows.map(\.id).sorted() == ["b1", "s1"])
    rig.list.filter = SessionFilter(statuses: [.needsYou], agents: ["codex"])
    #expect(rig.list.sidebar.rows.map(\.id) == ["b1"])
    rig.list.filter = SessionFilter(hosts: [homeId])
    #expect(rig.list.sidebar.hosts.map(\.host.id) == [homeId], "a host with nothing that matches has no section while a filter is on")
    #expect(rig.list.subtitle == "Home server only", "the subtitle says what the filter keeps")
    // the ticked host goes: its tick means nothing now, and its rows go with it
    rig.list.setHosts([studio, box])
    #expect(rig.list.filter.hosts.isEmpty)
    #expect(rig.list.rows.map(\.host).contains(homeId) == false)
}

@MainActor @Test func theSearchFindsSessionsOfEveryServerIncludingArchivedAndSnoozedOnes() {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer(
        [studio, box],
        [
            studioId: [row("s1", host: studioId, workspace: "auth"), row("s2", host: studioId, workspace: "auth old", archived: true)],
            boxId: [row("b1", host: boxId, workspace: "auth web", snoozed: true), row("b2", host: boxId, workspace: "docs")],
        ])
    rig.list.query = "auth"
    #expect(Set(rig.list.found.groups.flatMap(\.rows).map(\.id)) == ["s1", "s2", "b1"])
    #expect(rig.list.subtitle.hasPrefix("3 result"))
    rig.list.query = ""
    #expect(rig.list.found.groups.isEmpty)
}

@MainActor @Test func aServerHiddenInTheServersViewLeavesTheListAndTheHostMenuAgreesWithIt() {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId)], boxId: [row("b1", host: boxId)]])
    // "Hide from Sessions" on the server's page: the label says hidden, and the sessions leave the list, the counts and the search
    rig.labels.hide(boxId, true)
    #expect(rig.list.hidden == [boxId] && rig.list.rows.map(\.id) == ["s1"] && rig.list.sidebar.hidden.map(\.id) == [boxId])
    rig.list.query = "b1"
    #expect(rig.list.found.groups.isEmpty)
    rig.list.query = ""
    // the host's menu shows it again through the same call
    rig.list.show(host: boxId)
    #expect(rig.list.hidden.isEmpty && Set(rig.list.rows.map(\.id)) == ["s1", "b1"])
}

@MainActor @Test func hidingAServerTakesItOutOfTheListAndShowingBringsItBack() {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId)], boxId: [row("b1", host: boxId)]])
    rig.list.setSort(.host)
    rig.list.hide(boxId)
    #expect(rig.list.sidebar.hosts.map(\.host.id) == [studioId] && rig.list.sidebar.hidden.map(\.id) == [boxId])
    rig.list.show(host: boxId)
    #expect(rig.list.sidebar.hosts.count == 2 && rig.list.sidebar.hidden.isEmpty)
    rig.list.fold(studioId)
    #expect(rig.list.sidebar.hosts.first?.folded == true && rig.list.sidebar.hosts.first?.groups.isEmpty == true)
}

@MainActor @Test func withOneServerThereIsNoHostInTheList() {
    let rig = Rig([studioId])
    defer { rig.clean() }
    rig.answer([studio], [studioId: [row("s1", host: studioId), row("s2", host: studioId, workspace: "web")]])
    #expect(rig.list.sort == .status && rig.list.sidebar.hosts.isEmpty && rig.list.sorts == [.status, .workspace, .age])
    #expect(rig.list.groups.map(\.title) == ["Idle"])
    rig.list.setSort(.workspace)
    #expect(rig.list.sidebar.groups.map(\.title).sorted() == ["carrier", "web"])
    rig.list.setSort(.host)
    #expect(rig.list.sort == .status, "a stored By server means nothing with one server")
}

// MARK: what the person does to a row

@MainActor @Test func aPinShowsAtOnceAndGoesToTheServerThatOwnsTheSession() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId)], boxId: [row("b1", host: boxId)]])
    rig.list.pin(SessionKey(host: boxId, id: "b1"), true)
    #expect(titles(rig.list.sidebar.pinned) == ["b1"], "shown before the server answers")
    #expect(await settle { rig.servers[boxId]?.told == ["pin b1"] })
    #expect(rig.servers[studioId]?.told == [])
    rig.list.pin(SessionKey(host: boxId, id: "b1"), false)
    #expect(rig.list.sidebar.pinned == nil)
}

@MainActor @Test func aMarkOnAServerThatDoesNotAnswerIsTakenBackAndCountedForTheToastWithNoAlert() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.servers[studioId]?.down = true
    rig.answer([studio, box], [studioId: [row("s1", host: studioId)], boxId: []])
    rig.list.pin(SessionKey(host: studioId, id: "s1"), true)
    #expect(await settle { rig.list.missed == 1 })
    #expect(rig.list.refusal == nil && rig.list.rows.first?.pinned == false)
    // one already known not to answer is not even asked
    var gone = studio
    gone.status = .notAnswering
    rig.answer([gone, box], [studioId: [row("s1", host: studioId)], boxId: []])
    rig.list.pin(SessionKey(host: studioId, id: "s1"), true)
    #expect(rig.list.missed == 2 && rig.list.sidebar.pinned == nil)
}

@MainActor @Test func aDraftOfAServerThatDoesNotAnswerStaysAndIsCountedForTheToast() {
    let rig = Rig()
    defer { rig.clean() }
    var gone = studio
    gone.status = .notAnswering
    rig.answer([gone, box], [studioId: [row("s1", host: studioId)], boxId: []])
    rig.list.discardSessionDraft(row("s1", host: studioId))
    #expect(rig.list.missed == 1 && rig.list.draftUndo.deleted == nil)
}

@MainActor @Test func aMarkTheServerRefusesIsTakenBackAndToldInWords() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.servers[studioId]?.refuses = true
    rig.answer([studio, box], [studioId: [row("s1", host: studioId)], boxId: []])
    rig.list.pin(SessionKey(host: studioId, id: "s1"), true)
    #expect(titles(rig.list.sidebar.pinned) == ["s1"])
    #expect(await settle { rig.list.refusal != nil })
    #expect(rig.list.sidebar.pinned == nil && rig.list.rows.first?.pinned == false, "the row goes back as it was")
}

@MainActor @Test func aSnoozeTakesTheSessionOutOfTheListUntilItsTimeAndBringingItBackPutsItBack() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId), row("s2", host: studioId)], boxId: []])
    let key = SessionKey(host: studioId, id: "s1")
    rig.list.snooze(key, until: epoch.addingTimeInterval(3600))
    #expect(rig.list.sidebar.rows.map(\.id) == ["s2"] && rig.list.snoozedCount == 1)
    #expect(await settle { rig.servers[studioId]?.told == ["snooze s1 on"] })
    // a time that has passed cannot hold, so it is refused and nothing is sent
    rig.list.snooze(SessionKey(host: studioId, id: "s2"), until: epoch.addingTimeInterval(-5))
    #expect(rig.list.snoozedCount == 1)
    // its time comes: the list reads again and the session is back
    rig.clock.now = epoch.addingTimeInterval(3601)
    rig.list.adopt(change(studioId, [row("s1", host: studioId, snoozed: false), row("s2", host: studioId)]))
    rig.list.snooze(key, until: nil)
    #expect(rig.list.sidebar.rows.map(\.id).sorted() == ["s1", "s2"] && rig.list.snoozedCount == 0)
}

@MainActor @Test func aSnoozeThatEndedBeforeItsTimeBecauseTheSessionWorksIsBroughtBackOnTheServer() async {
    let rig = Rig()
    defer { rig.clean() }
    var working = row("s1", host: studioId, state: .working)
    working.snoozedUntil = epoch.addingTimeInterval(3600)
    rig.answer([studio, box], [studioId: [working], boxId: []])
    #expect(rig.list.sidebar.rows.map(\.id) == ["s1"], "a session that works is not put off")
    #expect(await settle { rig.servers[studioId]?.told.contains("snooze s1 off") == true })
}

@MainActor @Test func markAsUnreadSendsTheEpochAndReadsAsUnreadAtOnce() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId, seenAgo: 0)], boxId: []])
    #expect(rig.list.rows.first?.unread == false)
    rig.list.setUnread(SessionKey(host: studioId, id: "s1"), true)
    #expect(rig.list.rows.first?.unread == true && rig.list.rows.first?.status == .unread)
    #expect(await settle { rig.servers[studioId]?.told == ["seen s1 0"] })
    rig.list.setUnread(SessionKey(host: studioId, id: "s1"), false)
    #expect(rig.list.rows.first?.unread == false)
}

@MainActor @Test func aSessionThatWorksAndWasNeverMarkedOwesTheServerItsFirstSeen() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId, state: .working, minutesAgo: 2)], boxId: []])
    #expect(await settle { rig.servers[studioId]?.told == ["seen s1 \(epoch.addingTimeInterval(-120).epochMilliseconds)"] })
    rig.list.adopt(change(studioId, [row("s1", host: studioId, state: .working, minutesAgo: 2)]))
    try? await Task.sleep(for: .milliseconds(50))
    #expect(rig.servers[studioId]?.told.count == 1, "asked once")
}

@MainActor @Test func theSessionOpenOnScreenNeverReadsUnreadAndLeavingItSendsWhatItDidAsSeen() async {
    let rig = Rig()
    defer { rig.clean() }
    let key = SessionKey(host: studioId, id: "s1")
    // answered a minute ago and not seen since: unread in the list
    rig.answer([studio, box], [studioId: [row("s1", host: studioId, minutesAgo: 1, seenAgo: 5)], boxId: []])
    #expect(rig.list.rows.first?.unread == true)
    rig.list.open(key)
    #expect(rig.list.rows.first?.unread == false)
    // its turn ended while it is open: the server learns it, once
    #expect(await settle { rig.servers[studioId]?.told == ["seen s1 \(epoch.addingTimeInterval(-60).epochMilliseconds)"] })
    // it answers again while open (the change notice brings the new row): still not unread, and not sent before the person leaves while it works
    rig.list.adopt(change(studioId, [row("s1", host: studioId, state: .working, minutesAgo: 0, seenAgo: 1)]))
    #expect(rig.list.rows.first?.unread == false)
    try? await Task.sleep(for: .milliseconds(50))
    #expect(rig.servers[studioId]?.told.count == 1)
    rig.list.leave(key)
    #expect(await settle { rig.servers[studioId]?.told.count == 2 })
    #expect(rig.servers[studioId]?.told.last == "seen s1 \(epoch.addingTimeInterval(0).epochMilliseconds)")
}

@MainActor @Test func aSeenThatDidNotReachTheServerIsSentAgainWhenItsListIsRead() async {
    let rig = Rig()
    defer { rig.clean() }
    let read = row("s1", host: studioId, minutesAgo: 1, seenAgo: 5)
    rig.servers[studioId]?.down = true // the connection drops
    rig.answer([studio, box], [studioId: [read], boxId: []])
    let key = SessionKey(host: studioId, id: "s1")
    rig.list.open(key)
    #expect(await settle { rig.servers[studioId]?.told.count == 1 })
    rig.list.leave(key)
    try? await Task.sleep(for: .milliseconds(50))
    rig.servers[studioId]?.down = false
    let before = rig.servers[studioId]?.told.count ?? 0
    // the refusal is noted once its request comes back, which a slow machine may not have done yet: the list is read until it is asked again
    #expect(await settle {
        rig.list.adopt(change(studioId, [read]))
        return rig.servers[studioId]?.told.count == before + 1
    }, "it is still owed, though the session is closed")
    rig.list.adopt(change(studioId, [read]))
    try? await Task.sleep(for: .milliseconds(50))
    #expect(rig.servers[studioId]?.told.count == before + 1, "and once it arrived it is not asked again")
}

@MainActor @Test func nothingIsMarkedAsSeenUnderTheLock() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId, state: .working, minutesAgo: 2, seenAgo: 5)], boxId: []])
    rig.list.open(SessionKey(host: studioId, id: "s1"))
    rig.list.covered = true
    rig.list.adopt(change(studioId, [row("s1", host: studioId, minutesAgo: 1, seenAgo: 5)]))
    try? await Task.sleep(for: .milliseconds(50))
    #expect(rig.servers[studioId]?.told.isEmpty == true)
    rig.list.covered = false
    #expect(await settle { rig.servers[studioId]?.told.count == 1 })
}

@MainActor @Test func aSessionTheServersListDoesNotHaveAnyMoreIsGoneButOnlyOnceTheListWasRead() {
    let rig = Rig()
    defer { rig.clean() }
    let key = SessionKey(host: studioId, id: "s1")
    #expect(rig.list.isGone(key) == false, "nothing was read: not a session that is gone")
    rig.answer([studio, box], [studioId: [row("s1", host: studioId), row("s2", host: studioId)], boxId: []])
    #expect(rig.list.isGone(key) == false && rig.list.isGone(SessionKey(host: boxId, id: "b1")))
    // archived and snoozed ones are in the list: they are not gone
    rig.list.adopt(change(studioId, [row("s1", host: studioId, archived: true), row("s2", host: studioId, snoozed: true)]))
    #expect(rig.list.isGone(key) == false)
    // another device deleted it
    rig.list.adopt(change(studioId, [row("s2", host: studioId)]))
    #expect(rig.list.isGone(key))
    // a server hidden from the list leaves its rows out and says nothing
    rig.labels.hide(studioId, true)
    #expect(rig.list.isGone(key) == false)
}

@MainActor @Test func aSessionThatIsNotTheOpenOneDoesNotLeaveIt() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId, state: .working, seenAgo: 5), row("s2", host: studioId, state: .working, seenAgo: 5)], boxId: []])
    rig.list.open(SessionKey(host: studioId, id: "s1"))
    // the screen of another session closes after this one opened: nothing is sent for it
    rig.list.leave(SessionKey(host: studioId, id: "s2"))
    try? await Task.sleep(for: .milliseconds(50))
    #expect(rig.servers[studioId]?.told == [])
}

@MainActor @Test func archivingShowsAtOnceAndAServerThatRefusesPutsTheRowBackWithItsWords() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId), row("s2", host: studioId)], boxId: []])
    rig.list.archive(rig.list.rows[0])
    #expect(await settle { rig.servers[studioId]?.told == ["archive s1"] })
    #expect(rig.list.sidebar.rows.map(\.id) == ["s2"] && rig.list.archivedCount == 1)
    rig.servers[studioId]?.refuses = true
    rig.list.archive(rig.list.rows.first { $0.id == "s2" }!)
    #expect(await settle { rig.list.refusal != nil })
    #expect(await settle { rig.list.sidebar.rows.map(\.id) == ["s2"] })
}

@MainActor @Test func deletingAsksWhatItDiscardsAndOnlyThenDeletes() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId)], boxId: []])
    rig.list.delete(rig.list.rows[0])
    #expect(await settle { rig.list.asking != nil })
    #expect(rig.servers[studioId]?.told == [], "nothing is deleted before the answer")
    rig.list.asking?.confirm()
    #expect(await settle { rig.servers[studioId]?.told == ["delete s1"] })
}

@MainActor @Test func whatTheHostWouldRefuseIsToldBeforeAnythingIsSent() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId, state: .working), row("s2", host: studioId, state: .waiting)], boxId: []])
    rig.list.archive(rig.list.rows[0])
    #expect(rig.list.refusal != nil)
    rig.list.refusal = nil
    rig.list.snooze(rig.list.rows[1].key, until: epoch.addingTimeInterval(3600))
    #expect(rig.list.refusal != nil && rig.list.snoozedCount == 0)
    rig.list.refusal = nil
    rig.list.delete(rig.list.rows[0])
    #expect(rig.list.refusal != nil)
    rig.list.stop(rig.list.rows[0].key)
    #expect(await settle { rig.servers[studioId]?.told.contains("stop s1") == true })
}

@MainActor @Test func renamingSendsTheTrimmedTitleAndNothingForAnEmptyOne() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId)], boxId: []])
    rig.list.rename(SessionKey(host: studioId, id: "s1"), to: "   ")
    rig.list.rename(SessionKey(host: studioId, id: "s1"), to: "  New name ")
    #expect(await settle { rig.servers[studioId]?.told == ["rename s1 New name"] })
}

@MainActor @Test func aServerThatHasNotAnsweredYetIsReadingAndNotEmpty() {
    let rig = Rig()
    defer { rig.clean() }
    rig.list.setHosts([label(studioId, "Mac Studio", .reading), box])
    #expect(rig.list.reading)
    rig.list.adopt(change(studioId, []))
    #expect(rig.list.reading == false)
}

// MARK: what the list is about when it shows nothing

private func hostLabel(_ id: String, _ status: HostStatus, hidden: Bool = false, problem: ServerStanding? = nil) -> HostLabel {
    HostLabel(id: id, name: id, icon: .desktop, status: status, answeredAt: epoch, hidden: hidden, problem: problem)
}

@Test func theListSaysWhatIsWrongWhenNoServerAnswers() {
    let down = hostLabel("a", .notAnswering), alsoDown = hostLabel("b", .notAnswering)
    #expect(sessionsPlace(hosts: [down, alsoDown], reading: false, shown: 0) == .noServerAnswers)
    // what each last said stays below the card
    #expect(sessionsPlace(hosts: [down, alsoDown], reading: false, shown: 5) == .noServerAnswers)
    // one that answers is enough: the others are told in their header
    #expect(sessionsPlace(hosts: [down, hostLabel("b", .connected)], reading: false, shown: 3) == .sessions)
    // a server that wants a token or speaks another protocol says so itself: "is Tailscale on?" would be wrong for it
    #expect(sessionsPlace(hosts: [down, hostLabel("b", .notAnswering, problem: .needsToken)], reading: false, shown: 0) == .sessions)
    #expect(sessionsPlace(hosts: [hostLabel("b", .notAnswering, problem: .needsUpdate(.carrierOlder))], reading: false, shown: 0) == .sessions)
}

@Test func aListWithNoSessionsIsEmptyOnlyWhenAServerAnswered() {
    #expect(sessionsPlace(hosts: [hostLabel("a", .connected)], reading: false, shown: 0) == .noSessions)
    #expect(sessionsPlace(hosts: [hostLabel("a", .connected), hostLabel("b", .notAnswering)], reading: false, shown: 0) == .noSessions)
    #expect(sessionsPlace(hosts: [hostLabel("a", .connected)], reading: false, shown: 1) == .sessions)
    // nothing was read yet: the list is being read, not empty
    #expect(sessionsPlace(hosts: [hostLabel("a", .reading)], reading: true, shown: 0) == .reading)
    // one server still being read does not make the others "not answering"
    #expect(sessionsPlace(hosts: [hostLabel("a", .reading), hostLabel("b", .notAnswering)], reading: false, shown: 0) == .sessions)
}

@Test func everyServerHiddenIsItsOwnStateWhateverTheyAreDoing() {
    #expect(sessionsPlace(hosts: [hostLabel("a", .connected, hidden: true)], reading: false, shown: 3) == .everyServerHidden)
    #expect(sessionsPlace(hosts: [hostLabel("a", .notAnswering, hidden: true), hostLabel("b", .connected, hidden: true)], reading: true, shown: 0) == .everyServerHidden)
    // one still shown is a list
    #expect(sessionsPlace(hosts: [hostLabel("a", .connected, hidden: true), hostLabel("b", .connected)], reading: false, shown: 1) == .sessions)
    // no server at all is the onboarding's, not a state of this list
    #expect(sessionsPlace(hosts: [], reading: false, shown: 0) == .sessions)
}

@MainActor @Test func theListFollowsHidingTheOnlyServerAndShowingItAgain() {
    let rig = Rig([studioId])
    defer { rig.clean() }
    rig.answer([studio], [studioId: [row("s1", host: studioId)]])
    #expect(rig.list.place == .sessions)
    rig.list.hide(studioId)
    #expect(rig.list.place == .everyServerHidden)
    rig.list.show(host: studioId)
    #expect(rig.list.place == .sessions)
    rig.answer([studio], [studioId: []])
    #expect(rig.list.place == .noSessions)
    rig.answer([label(studioId, "Mac Studio", .notAnswering)], [:])
    #expect(rig.list.place == .noServerAnswers)
}

@MainActor @Test func sendingToSleepShowsAtOnceAndAServerThatRefusesPutsTheRowBackAwakeWithItsWords() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId), row("s2", host: studioId)], boxId: []])
    let key = SessionKey(host: studioId, id: "s1")
    rig.list.sleep(key)
    #expect(rig.list.rows.first { $0.key == key }?.asleep == true, "shown before the server answers")
    #expect(await settle { rig.servers[studioId]?.told == ["sleep s1"] })
    #expect(rig.list.refusal == nil)
    rig.servers[studioId]?.refuses = true
    rig.list.sleep(SessionKey(host: studioId, id: "s2"))
    #expect(await settle { rig.list.refusal != nil })
    #expect(rig.list.rows.first { $0.id == "s2" }?.asleep == false, "the row goes back as it was")
}

@MainActor @Test func regeneratingTheTitleAsksTheServerThatOwnsTheSessionAndTellsWhatItRefuses() async {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer([studio, box], [studioId: [row("s1", host: studioId)], boxId: []])
    rig.list.regenerateTitle(SessionKey(host: studioId, id: "s1"))
    #expect(await settle { rig.servers[studioId]?.told == ["regenerate s1"] })
    #expect(rig.list.refusal == nil)
    rig.servers[studioId]?.refuses = true
    rig.list.regenerateTitle(SessionKey(host: studioId, id: "s1"))
    #expect(await settle { rig.list.refusal != nil })
}

// MARK: the phone's list: one list by state, with the tab's number and the last searches

@MainActor @Test func theListFollowsTheMacsGroupsWithWorkingLastAndTheFilterTicksSeveralAtOnce() {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer(
        [studio, box],
        [
            studioId: [row("s1", host: studioId, state: .waiting, pinned: true), row("s2", host: studioId, state: .waiting), row("s3", host: studioId, state: .working)],
            boxId: [row("b1", host: boxId, state: .waiting, minutesAgo: 5), row("b2", host: boxId, agent: "codex", seenAgo: 0), row("b3", host: boxId, snoozed: true), row("b4", host: boxId, minutesAgo: 1, seenAgo: 5)],
        ])
    #expect(rig.list.groups.map(\.title) == ["Pinned", "Needs you", "Unread", "Idle", "Working"])
    #expect(rig.list.groups.map { $0.rows.map(\.id) } == [["s1"], ["s2", "b1"], ["b4"], ["b2"], ["s3"]], "no server or project headers, newest first, a pinned one only in Pinned, snoozed ones not listed")
    #expect(rig.list.needsYouCount == 3)
    rig.list.filter = SessionFilter(hosts: [boxId])
    #expect(rig.list.groups.map { $0.rows.map(\.id) } == [["b1"], ["b4"], ["b2"]])
    #expect(rig.list.subtitle == "build-box only")
    rig.list.filter = SessionFilter(statuses: [.needsYou, .working])
    #expect(rig.list.groups.map { $0.rows.map(\.id) } == [["s1"], ["s2", "b1"], ["s3"]], "several states at once")
    rig.list.filter = SessionFilter(agents: ["codex"])
    #expect(rig.list.groups.map { $0.rows.map(\.id) } == [["b2"]])
}

@MainActor @Test func theSortChoosesTheGroupsAndByServerIsOfferedOnlyWithSeveralServers() {
    let rig = Rig()
    defer { rig.clean() }
    rig.answer(
        [studio, box],
        [
            studioId: [row("s1", host: studioId, workspace: "web", pinned: true), row("s2", host: studioId, workspace: "web", minutesAgo: 3)],
            boxId: [row("b1", host: boxId, workspace: "api", minutesAgo: 2), row("b2", host: boxId, workspace: "api", minutesAgo: 60 * 30)],
        ])
    #expect(rig.list.sorts == [.status, .workspace, .age, .host])
    rig.list.setSort(.workspace)
    #expect(rig.list.groups.map(\.title) == ["Pinned", "api", "web"])
    rig.list.setSort(.age)
    #expect(rig.list.groups.map { $0.rows.map(\.id) } == [["s1"], ["b1", "s2"], ["b2"]])
    rig.list.setSort(.host)
    #expect(rig.list.groups.map(\.title) == ["Pinned", "Mac Studio", "build-box"])
    rig.list.filter = SessionFilter(hosts: [boxId])
    #expect(rig.list.groups.map { $0.rows.map(\.id) } == [["b1", "b2"]], "a filter narrows the groups")
}

@MainActor @Test func theLastSearchesAreKeptWhenSentAndCleared() {
    let rig = Rig()
    defer { rig.clean() }
    rig.list.query = "feed"
    rig.list.keepSearch()
    rig.list.query = "auth"
    rig.list.keepSearch()
    #expect(rig.list.recent == ["auth", "feed"])
    rig.list.clearRecent()
    #expect(rig.list.recent.isEmpty)
}

@MainActor @Test func aHiddenServersSessionsAreOutOfTheListAndStillThereForItsOwnPage() {
    let rig = Rig()
    var hidden = box
    hidden.hidden = true
    rig.answer([studio, hidden], [studioId: [row("1", host: studioId)], boxId: [row("2", host: boxId)]])
    #expect(rig.list.rows.map(\.id) == ["1"])
    #expect(rig.list.allRows.map(\.id).sorted() == ["1", "2"])
    #expect(rig.list.row(for: SessionKey(host: boxId, id: "2"))?.title == "t2")
}
