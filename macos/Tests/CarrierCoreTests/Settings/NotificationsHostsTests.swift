import Foundation
import Testing
@testable import CarrierCore

// The attention of every host (docs/adr/server/0078): a "Needs you" on any host notifies, counts in the Dock badge and is reminded, each host on its own memory.

private let mac = ServerChoice.thisMacID
private let studio = "studio"
private let office = "office"
private let labels = [HostLabel(id: mac, name: "This Mac"), HostLabel(id: studio, name: "Mac Studio"), HostLabel(id: office, name: "Office")]

private func row(_ id: String, _ state: SessionState, host: String = mac, archived: Bool = false, snoozed: Bool = false) -> SessionRow {
    SessionRow(
        id: id, host: host, title: "Session \(id)", workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 0), archived: archived,
        snoozedUntil: snoozed ? Date(timeIntervalSince1970: 9_999_999_999) : nil
    )
}

/// What one host says at one read.
private func said(_ host: String, _ rows: [SessionRow], stale: Bool = false, read: Bool = true, epoch: Int = 0) -> HostSessions {
    HostSessions(host: host, read: read, stale: stale, active: rows, epoch: epoch)
}

private extension ChatRig {
    func hear(_ change: HostSessions) { hear(change, hosts: labels) }
}

private func many(_ count: Int, _ state: SessionState, host: String) -> [SessionRow] { (1...count).map { row("s\($0)", state, host: host) } }

// notifications

@Test func aRemoteHostsSessionThatGoesFromWorkingToWaitingNotifiesAndOpensOnItsHost() {
    let rig = ChatRig()
    rig.hear(said(studio, [row("1", .working, host: studio)]))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    #expect(rig.titles == ["Session 1 needs your attention"])
    #expect(rig.centre.posted.first?.session == SessionKey(host: studio, id: "1"))
}

// the flood

@Test func upToThreeSessionsKeepTheirOwnBanner() {
    let rig = ChatRig()
    rig.hear(said(studio, many(3, .working, host: studio)))
    rig.hear(said(studio, many(3, .waiting, host: studio)))
    #expect(rig.titles == ["Session s1 needs your attention", "Session s2 needs your attention", "Session s3 needs your attention"])
}

@Test func theBannerOfAFloodSaysTheHostsIdWhenTheLabelsDoNotListIt() {
    let due = ChatNotificationSource(bundle: english.bundle, locale: english.locale).events(from: many(4, .working, host: "x"), to: many(4, .waiting, host: "x"))
    #expect(due.map(\.title) == ["4 sessions on x need your attention"])
}

// forgetting a host

// the Dock badge

// the reminders

@Test func theClockOfASessionSurvivesAnOutageAndIsForgottenWithTheSessionOrTheHost() {
    let rig = ChatRig(reminder: .quarterHour)
    rig.hear(said(studio, [row("1", .working, host: studio)]))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    rig.wait(minutes: 10)
    rig.hear(said(studio, [row("1", .waiting, host: studio)], stale: true))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    rig.wait(minutes: 5)
    rig.hub.remind()
    #expect(rig.centre.posted.count == 2, "it began to wait 15 minutes ago, the outage did not restart the clock")
    // it stops waiting and comes back: the clock starts over, and a host that is gone has none left
    rig.hear(said(studio, [row("1", .idle, host: studio)]))
    rig.wait(minutes: 1)
    rig.hear(said(studio, [row("1", .working, host: studio)]))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    rig.wait(minutes: 14)
    rig.hub.remind()
    #expect(rig.centre.posted.count == 3)
    rig.hear(said(mac, []), hosts: [labels[0]])
    rig.wait(minutes: 60)
    rig.hub.remind()
    #expect(rig.centre.posted.count == 3)
}

@Test func theBannerOfAFloodSpeaksSpanishToo() {
    let due = ChatNotificationSource(bundle: spanish.bundle, locale: spanish.locale).events(
        from: (1...8).map { row("s\($0)", .working, host: studio) }, to: many(4, .waiting, host: studio) + (5...8).map { row("s\($0)", .idle, host: studio) }, hosts: labels)
    #expect(due.map(\.title) == [Copy.notificationSessionsNeedAttentionTitle(count: "4", host: "Mac Studio", bundle: spanish.bundle, locale: spanish.locale), Copy.notificationSessionsDoneTitle(count: "4", host: "Mac Studio", bundle: spanish.bundle, locale: spanish.locale)])
    #expect(due.map(\.title).allSatisfy { $0.hasPrefix("4 sesiones en Mac Studio") })
    #expect(due.map(\.body) == [Copy.notificationSessionsNeedAttentionBody(bundle: spanish.bundle, locale: spanish.locale), Copy.notificationSessionsDoneBody(bundle: spanish.bundle, locale: spanish.locale)])
}
