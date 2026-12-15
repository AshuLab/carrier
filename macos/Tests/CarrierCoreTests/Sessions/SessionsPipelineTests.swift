import Foundation
import Testing
@testable import CarrierCore

// What `AppDelegate.watchSessions` does with each change of a host's sessions, with the real watcher and fakes for what only the app has: the menu, the Mac's keep-awake, the centre and the Dock badge.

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

/// The pipeline over a real source and hub, and what each sink was told.
@MainActor private final class Rig {
    let chat: ChatRig
    var centre: RecordingCentre { chat.centre }
    var awake: [Int] = []
    var menus: [(rows: [SessionRow], labels: [HostLabel])] = []
    var labels = everyHost
    private(set) var pipeline: SessionsPipeline!

    init(reminder: ReminderInterval = .never) {
        chat = ChatRig(reminder: reminder)
        pipeline = SessionsPipeline(
            snapshot: { [unowned self] in SessionsPipeline.Snapshot(rows: [], labels: labels) },
            menu: { [unowned self] in menus.append((rows: $0, labels: $1)) },
            keepAwake: { [unowned self] in awake.append($0) },
            attention: { [unowned self] in chat.hear($0, hosts: $1) }
        )
    }

    var badge: Int? { chat.badge < 0 ? nil : chat.badge }
    func hear(_ change: HostSessions) { pipeline.handle(change) }
    func wait(minutes: Double) { chat.wait(minutes: minutes) }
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

