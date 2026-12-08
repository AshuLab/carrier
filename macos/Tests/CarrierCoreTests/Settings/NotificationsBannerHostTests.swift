import Foundation
import Testing
@testable import CarrierCore

// The banner of one session names its host when there is more than one host (docs/adr/server/0078); with one it is as it always was.

private final class Centre: NotificationCentre {
    var banners: [EpicNotification] = []
    func post(_ notifications: [EpicNotification]) { banners += notifications }
    func sendTest() {}
}

private final class Clock { var now = Date(timeIntervalSince1970: 1_000_000) }

private let mac = ServerChoice.thisMacID
private let studio = "studio"
private let one = [HostLabel(id: mac, name: "This Mac")]
private let two = [HostLabel(id: mac, name: "This Mac"), HostLabel(id: studio, name: "Mac Studio")]

private func row(_ state: SessionState, host: String = mac) -> SessionRow {
    SessionRow(id: "1", host: host, title: "Migrate DB schema", workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 0), archived: false)
}

private func banners(_ before: SessionState, _ after: SessionState, host: String, hosts: [HostLabel], spanishCopy: Bool = false) -> [EpicNotification] {
    let (bundle, locale) = spanishCopy ? (spanish.bundle, spanish.locale) : (english.bundle, english.locale)
    return chatBanners(
        from: [row(before, host: host)], to: [row(after, host: host)], hosts: hosts, kinds: NotificationKinds(chatNeedsAttention: true, chatDone: true), bundle: bundle, locale: locale)
}

@Test func withOneHostTheBannerOfOneSessionIsAsToday() {
    let attention = banners(.working, .waiting, host: mac, hosts: one)
    #expect(attention.map(\.title) == ["Migrate DB schema needs attention"])
    #expect(attention.map(\.body) == ["It waits for an approval"])
    let done = banners(.working, .idle, host: mac, hosts: one)
    #expect(done.map(\.title) == ["Migrate DB schema is done"])
    #expect(done.map(\.body) == ["The agent finished its turn"])
    let spanishAttention = banners(.working, .waiting, host: mac, hosts: one, spanishCopy: true)
    #expect(spanishAttention.map(\.title) == ["Migrate DB schema requiere atención"])
    #expect(spanishAttention.map(\.body) == ["Espera una aprobación"])
    let spanishDone = banners(.working, .idle, host: mac, hosts: one, spanishCopy: true)
    #expect(spanishDone.map(\.body) == ["El agente terminó su turno"])
}

@Test func withTwoHostsABannerNamesTheHostOfItsSessionInEnglish() {
    let attention = banners(.working, .waiting, host: studio, hosts: two)
    #expect(attention.map(\.title) == ["Migrate DB schema needs attention"])
    #expect(attention.map(\.body) == ["It waits for an approval on Mac Studio"])
    #expect(attention.first?.session == SessionKey(host: studio, id: "1"))
    let done = banners(.working, .idle, host: studio, hosts: two)
    #expect(done.map(\.title) == ["Migrate DB schema is done"])
    #expect(done.map(\.body) == ["The agent finished its turn on Mac Studio"])
}

@Test func withTwoHostsABannerNamesTheHostOfItsSessionInSpanish() {
    let attention = banners(.working, .waiting, host: studio, hosts: two, spanishCopy: true)
    #expect(attention.map(\.body) == ["Espera una aprobación en Mac Studio"])
    let done = banners(.working, .idle, host: studio, hosts: two, spanishCopy: true)
    #expect(done.map(\.body) == ["El agente terminó su turno en Mac Studio"])
}

@Test func thisMacIsNamedThisMacWhenThereIsMoreThanOneHost() {
    #expect(banners(.working, .waiting, host: mac, hosts: two).map(\.body) == ["It waits for an approval on This Mac"])
    #expect(banners(.working, .idle, host: mac, hosts: two).map(\.body) == ["The agent finished its turn on This Mac"])
}

@Test func aSessionOfAHostTheLabelsDoNotListIsNotNamedByItsId() {
    #expect(banners(.working, .waiting, host: "gone", hosts: two).map(\.body) == ["It waits for an approval"])
}

@Test func theGroupedBannerIsUnchanged() {
    let many: (SessionState) -> [SessionRow] = { state in (1...4).map { SessionRow(id: "s\($0)", host: studio, title: "S\($0)", workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 0), archived: false) } }
    let due = chatBanners(from: many(.working), to: many(.waiting), hosts: two, bundle: english.bundle, locale: english.locale)
    #expect(due.map(\.title) == ["4 sessions on Mac Studio need attention"])
    #expect(due.map(\.body) == ["They wait for an approval. Open Carrier to see which."])
}

// the reminder says it too

private func reminded(hosts: [HostLabel], host: String, spanishCopy: Bool = false) -> [EpicNotification] {
    let (centre, clock) = (Centre(), Clock())
    let (bundle, locale) = spanishCopy ? (spanish.bundle, spanish.locale) : (english.bundle, english.locale)
    let watcher = NotificationWatcher(centre: centre, reminder: { .quarterHour }, now: { clock.now }, bundle: bundle, locale: locale)
    func hear(_ state: SessionState) { watcher.react(toSessions: HostSessions(host: host, read: true, stale: false, active: [row(state, host: host)], epoch: 0), hosts: hosts) }
    hear(.working)
    hear(.waiting)
    let first = centre.banners.count
    clock.now = clock.now.addingTimeInterval(16 * 60)
    watcher.remind()
    return Array(centre.banners.dropFirst(first))
}

@Test func theReminderOfOneSessionNamesItsHostWithMoreThanOneHostInBothLanguages() {
    #expect(reminded(hosts: two, host: studio).map(\.body) == ["It waits for an approval on Mac Studio"])
    #expect(reminded(hosts: two, host: mac).map(\.body) == ["It waits for an approval on This Mac"])
    #expect(reminded(hosts: two, host: studio, spanishCopy: true).map(\.body) == ["Espera una aprobación en Mac Studio"])
}

@Test func theReminderWithOneHostIsAsToday() {
    #expect(reminded(hosts: one, host: mac).map(\.body) == ["It waits for an approval"])
    #expect(reminded(hosts: one, host: mac, spanishCopy: true).map(\.body) == ["Espera una aprobación"])
}

@Test func theWatcherPostsTheBannerWithTheHostWhenTwoHostsAreRegistered() {
    let (centre, clock) = (Centre(), Clock())
    let watcher = NotificationWatcher(centre: centre, kinds: { NotificationKinds(chatDone: true) }, now: { clock.now }, bundle: english.bundle, locale: english.locale)
    for state in [SessionState.working, .idle] {
        watcher.react(toSessions: HostSessions(host: studio, read: true, stale: false, active: [row(state, host: studio)], epoch: 0), hosts: two)
    }
    #expect(centre.banners.map(\.body) == ["The agent finished its turn on Mac Studio"])
}
