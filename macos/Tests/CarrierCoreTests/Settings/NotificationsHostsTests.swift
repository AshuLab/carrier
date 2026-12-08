import Foundation
import Testing
@testable import CarrierCore

// The attention of every host (docs/adr/server/0078): a "Needs you" on any host notifies, counts in the Dock badge and is reminded, each host on its own memory.

private final class Centre: NotificationCentre {
    var banners: [EpicNotification] = []
    var titles: [String] { banners.map(\.title) }
    func post(_ notifications: [EpicNotification]) { banners += notifications }
    func sendTest() {}
}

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

private struct Rig {
    let centre = Centre()
    var badge = -1
    let watcher: NotificationWatcher
    private let clock: Clock

    final class Clock { var now = Date(timeIntervalSince1970: 1_000_000) }

    init(reminder: ReminderInterval = .never, kinds: NotificationKinds = NotificationKinds(), badge: @escaping (Int) -> Void = { _ in }) {
        let clock = Clock()
        self.clock = clock
        watcher = NotificationWatcher(
            centre: centre, kinds: { kinds }, setBadge: badge, reminder: { reminder }, now: { clock.now }, bundle: english.bundle, locale: english.locale)
    }

    func hear(_ change: HostSessions, hosts: [HostLabel] = labels) { watcher.react(toSessions: change, hosts: hosts) }
    func wait(minutes: Double) { clock.now = clock.now.addingTimeInterval(minutes * 60) }
}

private func many(_ count: Int, _ state: SessionState, host: String) -> [SessionRow] { (1...count).map { row("s\($0)", state, host: host) } }

// notifications

@Test func theFirstListOfAHostOnlySeedsAndNothingIsSaid() {
    let rig = Rig()
    rig.hear(said(studio, [row("1", .working, host: studio), row("2", .waiting, host: studio)]))
    #expect(rig.centre.banners.isEmpty)
}

@Test func aRemoteHostsSessionThatGoesFromWorkingToWaitingNotifiesAndOpensOnItsHost() {
    let rig = Rig()
    rig.hear(said(studio, [row("1", .working, host: studio)]))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    #expect(rig.centre.titles == ["Session 1 needs attention"])
    #expect(rig.centre.banners.first?.session == SessionKey(host: studio, id: "1"))
}

@Test func aHostThatWasNotReadYetIsIgnored() {
    let rig = Rig()
    rig.hear(said(studio, [], read: false))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    #expect(rig.centre.banners.isEmpty, "the first list read is the seed, whatever came before it")
}

@Test func twoHostsThatAlternateEachKeepTheirOwnMemory() {
    let rig = Rig()
    rig.hear(said(mac, [row("a", .working)]))
    rig.hear(said(studio, [row("b", .working, host: studio)]))
    // the first list of each was a seed; from here each is compared with its own last list, not with the other host's
    rig.hear(said(mac, [row("a", .waiting)]))
    rig.hear(said(studio, [row("b", .waiting, host: studio)]))
    #expect(rig.centre.titles == ["Session a needs attention", "Session b needs attention"])
    rig.hear(said(mac, [row("a", .waiting)]))
    rig.hear(said(studio, [row("b", .waiting, host: studio)]))
    #expect(rig.centre.banners.count == 2, "what was already waiting says nothing again")
}

@Test func theSameSessionIdOnTwoHostsNeverInterferes() {
    let rig = Rig()
    rig.hear(said(mac, [row("dup", .working)]))
    rig.hear(said(studio, [row("dup", .working, host: studio)]))
    rig.hear(said(studio, [row("dup", .waiting, host: studio)]))
    #expect(rig.centre.banners.map(\.session) == [SessionKey(host: studio, id: "dup")])
    rig.hear(said(mac, [row("dup", .idle)]))
    #expect(rig.centre.banners.count == 1, "This Mac's own dup went idle: it says nothing, and the other one waiting changes nothing")
}

@Test func aHostThatDoesNotAnswerKeepsItsMemoryAndTheNextFreshListSaysOnlyWhatReallyHappened() {
    let rig = Rig()
    rig.hear(said(studio, [row("1", .working, host: studio), row("2", .waiting, host: studio), row("3", .working, host: studio), row("4", .idle, host: studio)]))
    // it stops answering: the app hands over its last rows, flagged, and the list is not an event
    rig.hear(said(studio, [row("1", .working, host: studio), row("2", .waiting, host: studio), row("3", .working, host: studio), row("4", .idle, host: studio)], stale: true))
    #expect(rig.centre.banners.isEmpty)
    // it is back: 1 went to waiting while it was away, 2 was already waiting, 3 went idle (done is off), 4 is the same
    rig.hear(said(studio, [row("1", .waiting, host: studio), row("2", .waiting, host: studio), row("3", .idle, host: studio), row("4", .idle, host: studio)]))
    #expect(rig.centre.titles == ["Session 1 needs attention"])
}

@Test func aStaleListOfAHostNeverReadSeedsNothing() {
    let rig = Rig()
    rig.hear(said(studio, [row("1", .working, host: studio)], stale: true))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    #expect(rig.centre.banners.isEmpty)
}

// the flood

@Test func moreThanThreeSessionsOfOneHostInOneUpdateAreOneBannerThatNamesTheHost() {
    let rig = Rig()
    rig.hear(said(studio, many(4, .working, host: studio)))
    rig.hear(said(studio, many(4, .waiting, host: studio)))
    #expect(rig.centre.titles == ["4 sessions on Mac Studio need attention"])
    #expect(rig.centre.banners.first?.body == "They wait for an approval. Open Carrier to see which.")
    #expect(rig.centre.banners.first?.session == nil)
}

@Test func upToThreeSessionsKeepTheirOwnBanner() {
    let rig = Rig()
    rig.hear(said(studio, many(3, .working, host: studio)))
    rig.hear(said(studio, many(3, .waiting, host: studio)))
    #expect(rig.centre.titles == ["Session s1 needs attention", "Session s2 needs attention", "Session s3 needs attention"])
}

@Test func theDoneOnesAreGroupedApartFromTheOnesThatNeedYou() {
    let rig = Rig(kinds: NotificationKinds(chatDone: true))
    rig.hear(said(studio, many(8, .working, host: studio)))
    rig.hear(said(studio, many(4, .waiting, host: studio) + (5...8).map { row("s\($0)", .idle, host: studio) }))
    #expect(rig.centre.titles == ["4 sessions on Mac Studio need attention", "4 sessions on Mac Studio are done"])
    // the same count split across kinds is not a flood
    let split = Rig(kinds: NotificationKinds(chatDone: true))
    split.hear(said(studio, many(6, .working, host: studio)))
    split.hear(said(studio, many(3, .waiting, host: studio) + (4...6).map { row("s\($0)", .idle, host: studio) }))
    #expect(split.centre.banners.count == 6)
}

@Test func theBannerOfAFloodSaysTheHostsIdWhenTheLabelsDoNotListIt() {
    let due = chatBanners(from: many(4, .working, host: "x"), to: many(4, .waiting, host: "x"), hosts: [], bundle: english.bundle, locale: english.locale)
    #expect(due.map(\.title) == ["4 sessions on x need attention"])
}

@Test func aLongOutageOfARemoteHostSaysItsBacklogInOneBanner() {
    let rig = Rig()
    rig.hear(said(studio, many(5, .working, host: studio)))
    rig.hear(said(studio, many(5, .working, host: studio), stale: true))
    rig.hear(said(studio, many(5, .waiting, host: studio)))
    #expect(rig.centre.titles == ["5 sessions on Mac Studio need attention"])
}

// forgetting a host

@Test func aHostWhoseAddressChangedSeedsAgainAndSaysNothingOfItsHistory() {
    let rig = Rig()
    rig.hear(said(studio, many(5, .working, host: studio), epoch: 0))
    rig.hear(said(studio, many(5, .waiting, host: studio), epoch: 1))
    #expect(rig.centre.banners.isEmpty, "another address is another list: its first one is a seed")
    rig.hear(said(studio, many(5, .working, host: studio), epoch: 1))
    rig.hear(said(studio, many(5, .waiting, host: studio), epoch: 1))
    #expect(rig.centre.titles == ["5 sessions on Mac Studio need attention"])
}

@Test func aStaleListAtAnotherAddressForgetsTheOldRows() {
    let rig = Rig()
    rig.hear(said(studio, [row("1", .waiting, host: studio)], epoch: 0))
    rig.hear(said(studio, [row("1", .waiting, host: studio)], stale: true, epoch: 1))
    rig.hear(said(studio, [row("1", .working, host: studio)], epoch: 1))
    rig.hear(said(studio, [row("1", .waiting, host: studio)], epoch: 1))
    #expect(rig.centre.titles == ["Session 1 needs attention"])
}

@Test func aHostThatLeftTheLabelsIsForgottenAndItsSessionsStopCounting() {
    var badge = -1
    let rig = Rig(badge: { badge = $0 })
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    #expect(badge == 1)
    rig.hear(said(mac, []), hosts: [labels[0], labels[2]])
    #expect(badge == 0)
    // added again, it is a new host: its first list seeds
    rig.hear(said(studio, [row("1", .working, host: studio)]))
    rig.hear(said(studio, many(1, .working, host: studio)))
    #expect(rig.centre.banners.isEmpty)
}

@Test func aChangeOfAddressForgetsTheHostEvenWhenItHasNotAnsweredAtTheNewOne() {
    var badge = -1
    let rig = Rig(badge: { badge = $0 })
    rig.hear(said(studio, [row("1", .waiting, host: studio)], epoch: 0))
    #expect(badge == 1)
    rig.hear(said(studio, [], read: false, epoch: 1))
    #expect(badge == 0, "what was read at the old address does not count, with no list at the new one yet")
    rig.hear(said(studio, [row("1", .working, host: studio)], epoch: 1))
    rig.hear(said(studio, [row("1", .waiting, host: studio)], epoch: 1))
    #expect(rig.centre.titles == ["Session 1 needs attention"])
}

// the Dock badge

@Test func theBadgeCountsTheWaitingSessionsOfEveryHostThatAnswersAndNothingElse() {
    var badge = -1
    let rig = Rig(badge: { badge = $0 })
    rig.hear(said(mac, [row("1", .waiting), row("2", .working), row("3", .waiting, archived: true), row("4", .waiting, snoozed: true)]))
    #expect(badge == 1)
    rig.hear(said(studio, [row("1", .waiting, host: studio), row("2", .waiting, host: studio)]))
    #expect(badge == 3)
    rig.hear(said(office, [row("1", .waiting, host: office)]))
    #expect(badge == 4)
    // the host that stops answering counts toward nothing, and the others stay as they are
    rig.hear(said(studio, [row("1", .waiting, host: studio), row("2", .waiting, host: studio)], stale: true))
    #expect(badge == 2)
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    #expect(badge == 3)
}

// the reminders

@Test func aRemoteHostsWaitingSessionIsRemindedAndAStaleHostsIsNot() {
    let rig = Rig(reminder: .quarterHour)
    rig.hear(said(studio, [row("1", .working, host: studio)]))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    #expect(rig.centre.titles == ["Session 1 needs attention"])
    rig.wait(minutes: 15)
    rig.watcher.remind()
    #expect(rig.centre.titles == ["Session 1 needs attention", "Session 1 needs attention"])
    rig.hear(said(studio, [row("1", .waiting, host: studio)], stale: true))
    rig.wait(minutes: 15)
    rig.watcher.remind()
    #expect(rig.centre.banners.count == 2, "a host that does not answer is not known to need anyone")
}

@Test func theRemindersOfAHostThatCameBackWithManyWaitingAreOneBanner() {
    let rig = Rig(reminder: .quarterHour)
    rig.hear(said(studio, many(5, .waiting, host: studio)))
    rig.wait(minutes: 15)
    rig.watcher.remind()
    #expect(rig.centre.titles == ["5 sessions on Mac Studio need attention"])
}

@Test func theClockOfASessionSurvivesAnOutageAndIsForgottenWithTheSessionOrTheHost() {
    let rig = Rig(reminder: .quarterHour)
    rig.hear(said(studio, [row("1", .working, host: studio)]))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    rig.wait(minutes: 10)
    rig.hear(said(studio, [row("1", .waiting, host: studio)], stale: true))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    rig.wait(minutes: 5)
    rig.watcher.remind()
    #expect(rig.centre.banners.count == 2, "it began to wait 15 minutes ago, the outage did not restart the clock")
    // it stops waiting and comes back: the clock starts over, and a host that is gone has none left
    rig.hear(said(studio, [row("1", .idle, host: studio)]))
    rig.wait(minutes: 1)
    rig.hear(said(studio, [row("1", .working, host: studio)]))
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    rig.wait(minutes: 14)
    rig.watcher.remind()
    #expect(rig.centre.banners.count == 3)
    rig.hear(said(mac, []), hosts: [labels[0]])
    rig.wait(minutes: 60)
    rig.watcher.remind()
    #expect(rig.centre.banners.count == 3)
}

@Test func theBannerOfAFloodSpeaksSpanishToo() {
    let kinds = NotificationKinds(chatDone: true)
    let due = chatBanners(
        from: many(4, .working, host: studio) + (5...8).map { row("s\($0)", .working, host: studio) }, to: many(4, .waiting, host: studio) + (5...8).map { row("s\($0)", .idle, host: studio) },
        hosts: labels, kinds: kinds, bundle: spanish.bundle, locale: spanish.locale)
    #expect(due.map(\.title) == ["4 sesiones en Mac Studio requieren atención", "4 sesiones en Mac Studio terminaron"])
    #expect(due.map(\.body) == ["Esperan una aprobación. Abre Carrier para ver cuáles.", "Los agentes terminaron su turno. Abre Carrier para ver cuáles."])
}
