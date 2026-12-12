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

@Test func theIdsOfHostsThatAreGoneAreDroppedWhenReadAndWhenWritten() {
    let defaults = UserDefaults(suiteName: "muted-\(UUID().uuidString)")!
    let store = AppPreferences(defaults: defaults)
    defaults.set("studio,gone-host,3F2A-removed", forKey: "notify.mutedHosts")
    #expect(mutedHosts(store.mutedHostIds, among: labels) == [studio], "read: only a host the app has")
    #expect(mutedHosts(store.mutedHostIds, among: []).isEmpty)
    store.setMuted(true, host: office, among: labels)
    #expect(store.mutedHostIds == [studio, office], "written: the ids of removed hosts leave with the change")
}

@Test func thisMacCannotBeMutedAndNeitherCanAHostTheAppDoesNotHave() {
    let defaults = UserDefaults(suiteName: "muted-\(UUID().uuidString)")!
    let store = AppPreferences(defaults: defaults)
    store.setMuted(true, host: mac, among: labels)
    store.setMuted(true, host: "stranger", among: labels)
    #expect(store.mutedHostIds.isEmpty)
    // a stored value that names This Mac (written by hand) is not a mute either
    defaults.set(mac, forKey: "notify.mutedHosts")
    #expect(mutedHosts(store.mutedHostIds, among: labels).isEmpty && store.isMuted(mac, among: labels) == false)
    let rig = ChatRig()
    rig.muted = [mac]
    rig.hear(said(mac, [row("1", .working)]))
    rig.hear(said(mac, [row("1", .waiting)]))
    #expect(rig.titles == ["Session 1 needs your attention"] && rig.badge == 1, "This Mac still notifies and counts")
}

@Test func muteAndHideAreTwoSwitches() {
    let defaults = UserDefaults(suiteName: "muted-\(UUID().uuidString)")!
    SidebarStore(defaults: defaults).hiddenHosts = [studio]
    #expect(AppPreferences(defaults: defaults).mutedHostIds.isEmpty, "hiding is not muting")
    AppPreferences(defaults: defaults).setMuted(true, host: office, among: labels)
    #expect(SidebarStore(defaults: defaults).hiddenHosts == [studio], "muting is not hiding")
}

// what a muted host says

@Test func aMutedHostsTransitionPostsNothingAndUnmutingNeverBannersItsBacklog() {
    let rig = ChatRig()
    rig.hear(said(studio, [row("1", .working, host: studio), row("2", .working, host: studio)]))
    rig.muted = [studio]
    rig.hear(said(studio, [row("1", .waiting, host: studio), row("2", .working, host: studio)]))
    #expect(rig.centre.posted.isEmpty, "muted: nothing posted")
    rig.muted = []
    rig.hear(said(studio, [row("1", .waiting, host: studio), row("2", .working, host: studio)]))
    #expect(rig.centre.posted.isEmpty, "its memory was kept up while it was muted: session 1 already waited, so unmuting says nothing about it")
    rig.hear(said(studio, [row("1", .waiting, host: studio), row("2", .waiting, host: studio)]))
    #expect(rig.titles == ["Session 2 needs your attention"], "and the next real transition notifies")
}

@Test func aHostMutedFromTheStartStillSeedsAndNeverFloodsAfterItIsTurnedBackOn() {
    let rig = ChatRig()
    rig.muted = [studio]
    rig.hear(said(studio, [row("1", .waiting, host: studio)]))
    rig.hear(said(studio, [row("1", .waiting, host: studio), row("2", .waiting, host: studio), row("3", .waiting, host: studio), row("4", .waiting, host: studio)]))
    rig.muted = []
    rig.hear(said(studio, [row("1", .waiting, host: studio), row("2", .waiting, host: studio), row("3", .waiting, host: studio), row("4", .waiting, host: studio)]))
    #expect(rig.centre.posted.isEmpty)
}

@Test func aMutedHostIsOutOfTheBadgeAndTheIconsCountAndAHiddenOneIsNot() {
    let defaults = UserDefaults(suiteName: "muted-\(UUID().uuidString)")!
    let rig = ChatRig()
    rig.hear(said(mac, [row("a", .waiting)]))
    rig.hear(said(studio, [row("b", .waiting, host: studio), row("c", .waiting, host: studio)]))
    #expect(rig.badge == 3 && rig.waiting == 3)
    // hiding a host in the sidebar is a different switch: the watcher never hears of it and still counts the host
    SidebarStore(defaults: defaults).hiddenHosts = [studio]
    rig.refresh()
    #expect(rig.badge == 3 && rig.waiting == 3, "a hidden host still counts")
    rig.muted = [studio]
    rig.refresh()
    #expect(rig.badge == 1 && rig.waiting == 1, "a muted one does not, as soon as the switch is flipped")
    rig.muted = []
    rig.refresh()
    #expect(rig.badge == 3 && rig.waiting == 3)
}

@Test func theIconsCountIsNotTheDockBadgesSwitch() {
    let rig = ChatRig(showsBadge: false)
    rig.hear(said(studio, [row("b", .waiting, host: studio)]))
    #expect(rig.badge == 0 && rig.waiting == 1, "the badge is off, the icon's dot still has its count")
}

@Test func aMutedHostsRemindersAreNeverSaidAndItsClocksAreDroppedWhileItIsMuted() {
    let rig = ChatRig(reminder: .quarterHour)
    rig.hear(said(studio, [row("b", .working, host: studio)]))
    rig.hear(said(studio, [row("b", .waiting, host: studio)]))
    #expect(rig.centre.posted.count == 1)
    rig.muted = [studio]
    rig.refresh()  // the app does this at every write of the preferences (AppDelegate), and the hub counts what the source said last
    rig.wait(minutes: 20)
    rig.hub.remind()
    #expect(rig.centre.posted.count == 1, "muted: no reminder")
    // turned back on: its clock starts now, so the reminder is a quarter of an hour from now and not at once
    rig.muted = []
    rig.refresh()
    rig.hub.remind()
    #expect(rig.centre.posted.count == 1, "the clock of what waited while it was muted was dropped")
    rig.wait(minutes: 16)
    rig.hub.remind()
    #expect(rig.centre.posted.count == 2)
}

@Test func aMutedStaleHostKeepsNoClockEither() {
    let rig = ChatRig(reminder: .quarterHour)
    rig.hear(said(studio, [row("b", .working, host: studio)]))
    rig.hear(said(studio, [row("b", .waiting, host: studio)]))
    rig.hear(said(studio, [row("b", .waiting, host: studio, stale: true)], stale: true))
    rig.muted = [studio]
    rig.refresh()
    rig.wait(minutes: 20)
    rig.hub.remind()
    // back, unmuted, still waiting: it is not reminded the instant it is unmuted
    rig.muted = []
    rig.hear(said(studio, [row("b", .waiting, host: studio)]))
    rig.hub.remind()
    #expect(rig.centre.posted.count == 1)
}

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

@Test func theSessionsThatNeedYouLeaveOutAMutedHostAStaleOneAndWhatIsNotListed() {
    let rows = [
        row("m", .waiting), row("s", .waiting, host: studio), row("o", .waiting, host: office, stale: true), row("w", .working, host: studio),
    ]
    #expect(sessionsNeedingYou(rows, hosts: labels, mutedStored: []).map(\.id) == ["m", "s"])
    #expect(sessionsNeedingYou(rows, hosts: labels, mutedStored: [studio]).map(\.id) == ["m"])
    #expect(sessionsNeedingYou(rows, hosts: labels, mutedStored: [mac, "gone"]).map(\.id) == ["m", "s"], "This Mac cannot be muted, and a host that is gone mutes nothing")
}

@Test func theIconsDotLightsForAWaitingSessionOfAnUnmutedAnswerHostOnly() {
    func dot(_ rows: [SessionRow], muted: Set<String> = []) -> Bool {
        IconState(connected: true, sessionsWaiting: sessionsNeedingYou(rows, hosts: labels, mutedStored: muted).count).parts.dot
    }
    #expect(dot([row("s", .waiting, host: studio)]), "a session that needs you on an unmuted host")
    #expect(dot([row("s", .waiting, host: studio)], muted: [studio]) == false, "on a muted host")
    #expect(dot([row("s", .waiting, host: studio, stale: true)]) == false, "on a host that does not answer")
    #expect(dot([row("s", .working, host: studio), row("m", .idle)]) == false, "a working or idle session is not a person's")
    #expect(dot([row("s", .waiting, host: studio), row("m", .waiting)], muted: [studio]), "the other host still lights it")
}

@Test func theDotForSessionsLeavesTheEpicsCountBarAndAttentionAlone() {
    var state = IconState(connected: true, working: 2, done: 1, total: 4)
    #expect(state.parts == IconParts(count: true, bar: true, dot: false, cup: false))
    state.sessionsWaiting = 3
    #expect(state.parts == IconParts(count: true, bar: true, dot: true, cup: false), "only the dot changes")
    #expect(state.attention == 0 && state.working == 2 && state.fraction == 0.25)
    // the epics' own attention and the problem still light it with no session waiting
    #expect(IconState(connected: true, attention: 1).parts.dot && IconState(connected: true, attention: 1).sessionsWaiting == 0)
    // with Fleet stopped the dot can still be a session's: the sessions service is not the engine
    #expect(IconState(.stopped).parts.dot == false)
    var stopped = IconState(.stopped)
    stopped.sessionsWaiting = 1
    #expect(stopped.parts.dot && stopped.parts.count == false)
}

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
