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

@Test func withOneHostTheBannerOfOneSessionIsAsToday() {
    let attention = banners(.working, .waiting, host: mac, hosts: one)
    #expect(attention.map(\.title) == ["Migrate DB schema needs your attention"])
    #expect(attention.map(\.body) == ["It is waiting for your approval or answer"])
    let done = banners(.working, .idle, host: mac, hosts: one)
    #expect(done.map(\.title) == ["Migrate DB schema finished"])
    #expect(done.map(\.body) == ["The agent is done. It is your turn"])
    let spanishAttention = banners(.working, .waiting, host: mac, hosts: one, spanishCopy: true)
    #expect(spanishAttention.map(\.title) == ["Migrate DB schema necesita tu atención"])
    #expect(spanishAttention.map(\.body) == ["Espera tu aprobación o tu respuesta"])
    let spanishDone = banners(.working, .idle, host: mac, hosts: one, spanishCopy: true)
    #expect(spanishDone.map(\.body) == ["El agente terminó. Es tu turno"])
}

@Test func withTwoHostsABannerNamesTheHostOfItsSessionInEnglish() {
    let attention = banners(.working, .waiting, host: studio, hosts: two)
    #expect(attention.map(\.title) == ["Migrate DB schema needs your attention"])
    #expect(attention.map(\.body) == ["It is waiting for your approval or answer on Mac Studio"])
    #expect(attention.first?.session == SessionKey(host: studio, id: "1"))
    let done = banners(.working, .idle, host: studio, hosts: two)
    #expect(done.map(\.title) == ["Migrate DB schema finished"])
    #expect(done.map(\.body) == ["The agent is done on Mac Studio. It is your turn"])
}

@Test func withTwoHostsABannerNamesTheHostOfItsSessionInSpanish() {
    let attention = banners(.working, .waiting, host: studio, hosts: two, spanishCopy: true)
    #expect(attention.map(\.body) == ["Espera tu aprobación o tu respuesta en Mac Studio"])
    let done = banners(.working, .idle, host: studio, hosts: two, spanishCopy: true)
    #expect(done.map(\.body) == ["El agente terminó en Mac Studio. Es tu turno"])
}

@Test func thisMacIsNamedThisMacWhenThereIsMoreThanOneHost() {
    #expect(banners(.working, .waiting, host: mac, hosts: two).map(\.body) == ["It is waiting for your approval or answer on This Mac"])
    #expect(banners(.working, .idle, host: mac, hosts: two).map(\.body) == ["The agent is done on This Mac. It is your turn"])
}

@Test func aSessionOfAHostTheLabelsDoNotListIsNotNamedByItsId() {
    #expect(banners(.working, .waiting, host: "gone", hosts: two).map(\.body) == ["It is waiting for your approval or answer"])
}

@Test func theGroupedBannerIsUnchanged() {
    let many: (SessionState) -> [SessionRow] = { state in (1...4).map { SessionRow(id: "s\($0)", host: studio, title: "S\($0)", workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 0), archived: false) } }
    let due = ChatNotificationSource(bundle: english.bundle, locale: english.locale).events(from: many(.working), to: many(.waiting), hosts: two)
    #expect(due.map(\.title) == ["4 sessions on Mac Studio need your attention"])
    #expect(due.map(\.body) == ["They are waiting for your approval or answer. Open Carrier to see which."])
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

@Test func theReminderOfOneSessionNamesItsHostWithMoreThanOneHostInBothLanguages() {
    #expect(reminded(hosts: two, host: studio).map(\.body) == ["It is waiting for your approval or answer on Mac Studio"])
    #expect(reminded(hosts: two, host: mac).map(\.body) == ["It is waiting for your approval or answer on This Mac"])
    #expect(reminded(hosts: two, host: studio, spanishCopy: true).map(\.body) == ["Espera tu aprobación o tu respuesta en Mac Studio"])
}

@Test func theReminderWithOneHostIsAsToday() {
    #expect(reminded(hosts: one, host: mac).map(\.body) == ["It is waiting for your approval or answer"])
    #expect(reminded(hosts: one, host: mac, spanishCopy: true).map(\.body) == ["Espera tu aprobación o tu respuesta"])
}

@Test func theHubPostsTheBannerWithTheHostWhenTwoHostsAreRegistered() {
    let rig = ChatRig(done: true)
    for state in [SessionState.working, .idle] {
        rig.hear(HostSessions(host: studio, read: true, stale: false, active: [row(state, host: studio)], epoch: 0), hosts: two)
    }
    #expect(rig.centre.posted.map(\.body) == ["The agent is done on Mac Studio. It is your turn"])
}
