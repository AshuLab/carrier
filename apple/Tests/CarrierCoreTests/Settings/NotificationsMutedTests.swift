import Foundation
import Testing
@testable import CarrierCore

// A host's mute (docs/adr/server/0078): a switch apart from hiding it. A muted host posts no banner, no reminder, adds nothing to the Dock badge or the menu bar icon's dot, and still updates its memory,
// so turning it back on never banners what it held meanwhile. This Mac cannot be muted. Also: the menu bar icon's dot for a session that needs a person, and the Dock label of a dev build.

private let mac = ServerChoice.thisMacID
private let studio = "studio"
private let office = "office"
private let labels = [HostLabel(id: mac, name: "This Mac"), HostLabel(id: studio, name: "Mac Studio"), HostLabel(id: office, name: "Office")]

private func row(_ id: String, _ state: SessionState, host: String = mac, stale: Bool = false) -> SessionRow {
    var made = SessionRow(id: id, host: host, title: "Session \(id)", workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 0), archived: false)
    made.stale = stale
    return made
}

private func said(_ host: String, _ rows: [SessionRow], stale: Bool = false) -> HostSessions { HostSessions(host: host, read: true, stale: stale, active: rows, epoch: 0) }

private extension ChatRig {
    func hear(_ change: HostSessions) { hear(change, hosts: labels) }
}

// what is kept

@Test func aMuteIsKeptByHostIdAndUnmutingTakesItOut() {
    let defaults = UserDefaults(suiteName: "muted-\(UUID().uuidString)")!
    let store = AppPreferences(defaults: defaults)
    #expect(store.mutedHostIds.isEmpty && store.isMuted(studio, among: labels) == false, "on by default")
    store.setMuted(true, host: studio, among: labels)
    store.setMuted(true, host: office, among: labels)
    let again = AppPreferences(defaults: defaults)
    #expect(again.mutedHostIds == [studio, office] && again.isMuted(studio, among: labels))
    #expect(defaults.string(forKey: "notify.mutedHosts") == "office,studio", "stored like the hidden hosts: ids joined by commas")
    again.setMuted(false, host: studio, among: labels)
    #expect(AppPreferences(defaults: defaults).mutedHostIds == [office] && AppPreferences(defaults: defaults).isMuted(studio, among: labels) == false)
}

// what a muted host says

@Test func twoHostsThatAlternateWithOneMutedOnlyTheOtherSpeaks() {
    let rig = ChatRig()
    rig.muted = [studio]
    rig.hear(said(mac, [row("a", .working)]))
    rig.hear(said(studio, [row("b", .working, host: studio)]))
    rig.hear(said(mac, [row("a", .waiting)]))
    rig.hear(said(studio, [row("b", .waiting, host: studio)]))
    rig.hear(said(mac, [row("a", .waiting)]))
    rig.hear(said(studio, [row("b", .waiting, host: studio)]))
    #expect(rig.titles == ["Session a needs your attention"])
    #expect(rig.badge == 1 && rig.waiting == 1)
    rig.muted = []
    rig.refresh()
    #expect(rig.badge == 2, "unmuted, both count; the muted one's session was kept in memory")
}

// the status menu's header and the icon's dot

// the Dock label

@Test func aDevBuildShowsDevAtCountZeroAndTheCountAboveItAndAReleaseBuildNeverShowsDev() {
    #expect(dockBadgeLabel(count: 0, devBuild: true) == "DEV")
    #expect(dockBadgeLabel(count: 3, devBuild: true) == "3")
    #expect(dockBadgeLabel(count: 0, devBuild: false) == nil)
    #expect(dockBadgeLabel(count: 12, devBuild: false) == "12")
}

@Test func theCopyOfTheMuteIsInBothLanguages() {
    let (en, es) = (english, spanish)
    #expect(Copy.hostMute(bundle: en.bundle, locale: en.locale) == "Mute notifications" && Copy.hostMute(bundle: es.bundle, locale: es.locale) == "Silenciar notificaciones")
    #expect(Copy.hostUnmute(bundle: en.bundle, locale: en.locale) == "Turn notifications back on" && Copy.hostUnmute(bundle: es.bundle, locale: es.locale) == "Volver a activar las notificaciones")
    #expect(Copy.serversNotifyTitle(bundle: en.bundle, locale: en.locale) == "Notify me about this host" && Copy.serversNotifyTitle(bundle: es.bundle, locale: es.locale) == "Avisarme de este servidor")
    let pairs = [
        (Copy.hostMuted(bundle: en.bundle, locale: en.locale), Copy.hostMuted(bundle: es.bundle, locale: es.locale)),
        (Copy.hostMutedHelp(bundle: en.bundle, locale: en.locale), Copy.hostMutedHelp(bundle: es.bundle, locale: es.locale)),
        (Copy.serversNotifyDetail(bundle: en.bundle, locale: en.locale), Copy.serversNotifyDetail(bundle: es.bundle, locale: es.locale)),
    ]
    for (inEnglish, inSpanish) in pairs { #expect(inEnglish.isEmpty == false && inEnglish != inSpanish) }
}
