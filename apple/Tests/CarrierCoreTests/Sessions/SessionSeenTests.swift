import Foundation
import Testing
@testable import CarrierCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)

/// `ago` is how long before `now` the session was last active, `seenAgo` how long before `now` it was seen (nil: never marked).
private func row(_ id: String, _ state: SessionState = .idle, ago: TimeInterval = 60, seenAgo: TimeInterval? = nil, stale: Bool = false) -> SessionRow {
    var made = SessionRow(id: id, title: id, workspace: "w", agent: "a", state: state, updatedAt: now.addingTimeInterval(-ago), seenAt: seenAgo.map { now.addingTimeInterval(-$0) })
    made.unread = isUnread(state: state, updatedAt: made.updatedAt, seenAt: made.seenAt)
    made.stale = stale
    return made
}

private func key(_ id: String) -> SessionKey { SessionKey(thisMac: id) }

// MARK: when a session reads unread

@Test func aSessionIsUnreadWhenItAnsweredAfterWhatWasSeenAndOnlyWhileIdle() {
    #expect(row("a", ago: 60, seenAgo: 120).unread, "its last activity is later than what was seen")
    #expect(row("a", ago: 60, seenAgo: 30).unread == false, "seen after its last activity")
    #expect(row("a", ago: 60, seenAgo: 60).unread == false, "seen at its last activity")
    #expect(row("a", .working, ago: 60, seenAgo: 120).unread == false && row("a", .waiting, ago: 60, seenAgo: 120).unread == false)
    #expect(row("a", ago: 60, seenAgo: 1_800_000_000).unread, "marked unread: seen at the epoch")
}

@Test func aSessionNothingWasMarkedOnReadsAsSeenSoAnOldListDoesNotAllTurnUnread() {
    #expect(row("a", ago: 10).unread == false)
}

@Test func theMarksOfARecordBecomeTheMarksOfItsRow() throws {
    let json = """
    {"id": "s", "agent": "claude", "harness": "claude", "folder": "/w", "state": "idle", "createdAt": 1, "lastActiveAt": 3000, "archived": false, "live": true,
     "pinned": true, "snoozedUntil": 9000, "seenAt": 2000}
    """
    let row = try #require(sessionRows([try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))], bundle: english.bundle, locale: english.locale).first)
    #expect(row.pinned && row.snoozedUntil == Date(ms: 9000) && row.seenAt == Date(ms: 2000) && row.unread)
    #expect(row.listed == false, "a snoozed session is not listed")
}

// MARK: a mark shown before the server's notice

@Test func aMarkChangesTheRowTheWayTheServerWouldAndSeenSettlesUnread() {
    var made = row("a", ago: 60, seenAgo: 120)
    #expect(made.unread)
    made.apply(.seen(now))
    #expect(made.unread == false && made.seenAt == now)
    made.apply(.seen(Date(timeIntervalSince1970: 0)))
    #expect(made.unread, "Mark as unread is seen at the epoch")
    made.apply(.pinned(true))
    made.apply(.snoozed(now.addingTimeInterval(60)))
    #expect(made.pinned && made.snoozedUntil == now.addingTimeInterval(60))
    made.apply(.snoozed(nil))
    #expect(made.snoozedUntil == nil)
}

// MARK: the seen the app owes the server

@Test func theSessionOnScreenIsSeenOnceItsTurnEndedAndNotWhileItWorks() {
    let rows = [row("open", ago: 60, seenAgo: 120), row("busy", .working, ago: 5, seenAgo: 120), row("other", ago: 60, seenAgo: 120)]
    let owed = seenToSend(rows, viewing: key("open"), sent: [:])
    #expect(owed.map(\.key) == [key("open")] && owed.first?.at == now.addingTimeInterval(-60), "the time of the activity read, not the clock")
    #expect(seenToSend(rows, viewing: key("busy"), sent: [:]).isEmpty, "a turn that works is not caught up with on each event")
}

@Test func aSeenIsAskedOnceAndNothingIsAskedWhenTheServerIsAlreadyAtOrPastTheActivity() {
    let rows = [row("open", ago: 60, seenAgo: 120)]
    #expect(seenToSend(rows, viewing: key("open"), sent: [key("open"): now.addingTimeInterval(-60).epochMilliseconds]).isEmpty, "asked already, and a host that refused is not asked again")
    #expect(seenToSend(rows, viewing: key("open"), sent: [key("open"): 0]).count == 1, "Mark as unread asked for the epoch, so the next catch up is owed")
    #expect(seenToSend([row("open", ago: 60, seenAgo: 30)], viewing: key("open"), sent: [:]).isEmpty, "the server has it")
}

@Test func leavingASessionMarksItSeenWhateverItDoesAndAHostThatDoesNotAnswerIsNotAsked() {
    let rows = [row("gone", .working, ago: 5, seenAgo: 120), row("far", ago: 60, seenAgo: 120, stale: true)]
    #expect(seenToSend(rows, viewing: nil, leaving: key("gone"), sent: [:]).map(\.key) == [key("gone")])
    #expect(seenToSend(rows, viewing: nil, leaving: key("far"), sent: [:]).isEmpty)
}

@Test func aSessionThatWorksWithNoMarkGetsItsFirstOneSoItsAnswerReadsUnread() {
    let rows = [row("new", .working, ago: 5), row("old", ago: 600), row("marked", .working, ago: 5, seenAgo: 100)]
    #expect(seenToSend(rows, viewing: nil, sent: [:]).map(\.key) == [key("new")], "an idle session nothing was marked on waits: it is marked when it first works")
}
