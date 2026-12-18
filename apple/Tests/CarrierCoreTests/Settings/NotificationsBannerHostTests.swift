import Foundation
import Testing
@testable import CarrierCore

// The banner of one session names its host when there is more than one host (docs/adr/server/0078); with one it is as it always was.

private let mac = ServerChoice.thisMacID
private let studio = "studio"
private let one = [HostLabel(id: mac, name: "This Mac")]
private let two = [HostLabel(id: mac, name: "This Mac"), HostLabel(id: studio, name: "Mac Studio")]

private func row(_ state: SessionState, host: String = mac) -> SessionRow {
    SessionRow(id: "1", host: host, title: "Migrate DB schema", workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 0), archived: false)
}

private func banners(_ before: SessionState, _ after: SessionState, host: String, hosts: [HostLabel], spanishCopy: Bool = false) -> [AppNotification] {
    let (bundle, locale) = spanishCopy ? (spanish.bundle, spanish.locale) : (english.bundle, english.locale)
    return ChatNotificationSource(bundle: bundle, locale: locale).events(from: [row(before, host: host)], to: [row(after, host: host)], hosts: hosts)
}

// the reminder says it too

private func reminded(hosts: [HostLabel], host: String, spanishCopy: Bool = false) -> [AppNotification] {
    let rig = ChatRig(reminder: .quarterHour, language: spanishCopy ? (spanish.bundle, spanish.locale) : (english.bundle, english.locale))
    func hear(_ state: SessionState) { rig.hear(HostSessions(host: host, read: true, stale: false, active: [row(state, host: host)], epoch: 0), hosts: hosts) }
    hear(.working)
    hear(.waiting)
    let first = rig.centre.posted.count
    rig.wait(minutes: 16)
    rig.hub.remind()
    return Array(rig.centre.posted.dropFirst(first))
}

@Test func theHubPostsTheBannerWithTheHostWhenTwoHostsAreRegistered() {
    let rig = ChatRig(done: true)
    for state in [SessionState.working, .idle] {
        rig.hear(HostSessions(host: studio, read: true, stale: false, active: [row(state, host: studio)], epoch: 0), hosts: two)
    }
    #expect(rig.centre.posted.map(\.body) == ["The agent is done on Mac Studio. It is your turn"])
}
