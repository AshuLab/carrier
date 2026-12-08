import Foundation
import Testing
@testable import CarrierCore

// What `AppDelegate.watchSessions` does with each change of a host's sessions, with the real watcher and fakes for what only the app has: the menu, the Mac's keep-awake, the centre and the Dock badge.

private final class Centre: NotificationCentre {
    var banners: [EpicNotification] = []
    var titles: [String] { banners.map(\.title) }
    func post(_ notifications: [EpicNotification]) { banners += notifications }
    func sendTest() {}
}

private let mac = ServerChoice.thisMacID
private let studio = "studio"
private let office = "office"
private let everyHost = [HostLabel(id: mac, name: "This Mac"), HostLabel(id: studio, name: "Mac Studio"), HostLabel(id: office, name: "Office")]

private func row(_ id: String, _ state: SessionState, host: String = mac) -> SessionRow {
    SessionRow(id: id, host: host, title: "Session \(id)", workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 0))
}

private func said(_ host: String, _ rows: [SessionRow], stale: Bool = false, read: Bool = true, epoch: Int = 0) -> HostSessions {
    HostSessions(host: host, read: read, stale: stale, active: rows, epoch: epoch)
}

/// The pipeline over a real watcher, and what each sink was told.
@MainActor private final class Rig {
    let centre = Centre()
    var badges: [Int] = []
    var awake: [Int] = []
    var menus: [(rows: [SessionRow], labels: [HostLabel])] = []
    var labels = everyHost
    private var now = Date(timeIntervalSince1970: 1_000_000)
    private(set) var watcher: NotificationWatcher!
    private(set) var pipeline: SessionsPipeline!

    init(reminder: ReminderInterval = .never) {
        watcher = NotificationWatcher(
            centre: centre, setBadge: { [unowned self] in badges.append($0) }, reminder: { reminder }, now: { [unowned self] in now }, bundle: english.bundle, locale: english.locale)
        pipeline = SessionsPipeline(
            snapshot: { [unowned self] in SessionsPipeline.Snapshot(rows: [], labels: labels) },
            menu: { [unowned self] in menus.append((rows: $0, labels: $1)) },
            keepAwake: { [unowned self] in awake.append($0) },
            attention: { [unowned self] in watcher.react(toSessions: $0, hosts: $1) }
        )
    }

    var badge: Int? { badges.last }
    func hear(_ change: HostSessions) { pipeline.handle(change) }
    func wait(minutes: Double) { now = now.addingTimeInterval(minutes * 60) }
}

@MainActor @Test func aRemoteHostsSessionGoingFromWorkingToWaitingReachesTheBannerAndTheBadgeAndNeverKeepAwake() {
    let rig = Rig()
    rig.hear(said(studio, [row("1", .working, host: studio)]))
    #expect(rig.centre.banners.isEmpty && rig.badge == 0, "the first list of a host only seeds")
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    #expect(rig.centre.titles == ["Session 1 needs attention"])
    #expect(rig.centre.banners.first?.session == SessionKey(host: studio, id: "1"))
    #expect(rig.badge == 1)
    #expect(rig.awake.isEmpty, "a session of another host never holds this Mac awake")
    #expect(rig.menus.count == 2, "the menu hears each change, with every host's labels")
}

@MainActor @Test func aSessionWorkingOnThisMacReachesKeepAwakeAndOneOnARemoteHostNever() {
    let rig = Rig()
    rig.hear(said(mac, [row("a", .working), row("b", .working), row("c", .idle)]))
    #expect(rig.awake == [2])
    rig.hear(said(studio, [row("a", .working, host: studio), row("b", .working, host: studio), row("c", .working, host: studio)]))
    #expect(rig.awake == [2], "three working on the studio change nothing here")
    rig.hear(said(mac, []))
    #expect(rig.awake == [2, 0])
}

@MainActor @Test func aStaleUpdateReachesKeepAwakeAsZeroOnlyForThisMac() {
    let rig = Rig()
    rig.hear(said(mac, [row("a", .working)]))
    rig.hear(said(studio, [row("a", .working, host: studio)]))
    #expect(rig.awake == [1])
    rig.hear(said(studio, [row("a", .working, host: studio)], stale: true))
    #expect(rig.awake == [1], "a remote host that does not answer says nothing to keep-awake")
    rig.hear(said(mac, [row("a", .working)], stale: true))
    #expect(rig.awake == [1, 0], "This Mac's last rows are not work happening now")
}

@MainActor @Test func aStaleUpdateIsNotAnEventForTheBannersAndTheBadgeDropsItsRows() {
    let rig = Rig()
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    #expect(rig.badge == 1)
    rig.hear(said(studio, [row("1", .waiting, host: studio)], stale: true))
    #expect(rig.centre.banners.isEmpty && rig.badge == 0)
    #expect(rig.menus.count == 2, "the menu still hears it, to flag the rows")
}

@MainActor @Test func theSameSessionIdOnTwoHostsEachFollowsItsOwnHost() {
    let rig = Rig()
    rig.hear(said(mac, [row("dup", .working)]))
    rig.hear(said(studio, [row("dup", .working, host: studio)]))
    rig.hear(said(studio, [row("dup", .waiting, host: studio)]))
    #expect(rig.centre.banners.map(\.session) == [SessionKey(host: studio, id: "dup")], "only the studio's went to waiting")
    #expect(rig.awake == [1], "and only This Mac's working one counts for keep-awake")
    rig.hear(said(mac, [row("dup", .waiting)]))
    #expect(rig.centre.banners.map(\.session) == [SessionKey(host: studio, id: "dup"), SessionKey(thisMac: "dup")])
    #expect(rig.badge == 2)
    #expect(rig.awake == [1, 0])
}

@MainActor @Test func aHostRemovedFromTheLabelsIsForgottenAtOnceWithItsBadgeAndItsReminders() {
    let rig = Rig(reminder: .quarterHour)
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    rig.hear(said(office, [row("2", .waiting, host: office)]))
    #expect(rig.badge == 2)
    // the studio is removed: AllSessions tells it with a change that has no list, and the labels no longer name it
    rig.labels = [everyHost[0], everyHost[2]]
    rig.hear(HostSessions(host: studio))
    #expect(rig.badge == 1, "no other host had to say anything")
    rig.wait(minutes: 15)
    rig.watcher.remind()
    #expect(rig.centre.titles == ["Session 2 needs attention"], "the studio's waiting session is not reminded, the office's is")
    #expect(rig.menus.last?.labels.map(\.id) == [mac, office])
    // added again it is a new host: its first list seeds
    rig.labels = everyHost
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    #expect(rig.centre.banners.count == 1)
}

@MainActor @Test func aHostWhoseAddressChangedIsForgottenAtOnceAndItsFirstListAtTheNewOneSeeds() {
    let rig = Rig(reminder: .quarterHour)
    rig.hear(said(studio, [row("1", .waiting, host: studio)], epoch: 0))
    #expect(rig.badge == 1)
    // AllSessions tells the new address as it happens: no list yet
    rig.hear(HostSessions(host: studio, epoch: 1))
    #expect(rig.badge == 0)
    rig.wait(minutes: 15)
    rig.watcher.remind()
    #expect(rig.centre.banners.isEmpty, "what was waiting at the old address is not reminded")
    rig.hear(said(studio, [row("1", .waiting, host: studio)], epoch: 1))
    #expect(rig.centre.banners.isEmpty && rig.badge == 1, "the first list at the new address seeds, and counts")
}

@MainActor @Test func aChangeThatSaysNothingWasReadNeverReachesKeepAwake() {
    let rig = Rig()
    rig.hear(said(mac, [row("a", .working)], read: false))
    rig.hear(HostSessions(host: mac))
    #expect(rig.awake.isEmpty)
}

@MainActor @Test func runHearsEveryChangeOfTheStreamInOrderAndEndsWithIt() async {
    let rig = Rig()
    let (stream, feed) = AsyncStream.makeStream(of: HostSessions.self)
    feed.yield(said(mac, [row("a", .working)]))
    feed.yield(said(studio, [row("1", .working, host: studio)]))
    feed.yield(said(studio, [row("1", .waiting, host: studio)]))
    feed.finish()
    await rig.pipeline.run(stream)
    #expect(rig.awake == [1] && rig.centre.titles == ["Session 1 needs attention"] && rig.badge == 1 && rig.menus.count == 3)
}
