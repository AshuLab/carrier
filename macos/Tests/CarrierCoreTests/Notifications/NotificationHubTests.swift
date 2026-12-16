import Foundation
import Testing
@testable import CarrierCore

// The hub applies the person's policy and keeps what waits; its sources are real ones, in English, and its centre writes down what it gets.

private struct Rig {
    let centre = RecordingCentre()
    let clock = TestClock()
    var badge = BadgeBox()
    let engine = EngineNotificationSource(bundle: english.bundle, locale: english.locale)
    let chat = ChatNotificationSource(bundle: english.bundle, locale: english.locale)
    let hub: NotificationHub

    init(policy: NotificationPolicy = NotificationPolicy()) {
        let centre = centre, clock = clock, box = badge
        hub = NotificationHub(centre: centre, policy: policy, setBadge: { box.value = $0 }, now: { clock.now })
    }

    func engine(_ snapshot: PanelSnapshot) { hub.feed(engine, Note.running(snapshot)) }
    func chat(_ sessions: [SessionRow]) {
        hub.feed(chat, ChatUpdate(change: HostSessions(host: ServerChoice.thisMacID, read: true, active: sessions), hosts: [HostLabel(id: ServerChoice.thisMacID, name: "This Mac")]))
    }
}

private final class BadgeBox { var value = -1 }
private extension Rig { var shown: Int { badge.value } }

private func session(_ id: String, _ state: SessionState, archived: Bool = false, failure: SessionStop? = nil, childrenWaiting: Int = 0) -> SessionRow {
    Note.session(id, state, archived: archived, failure: failure, childrenWaiting: childrenWaiting)
}

// the switches

@Test func anyPartOfTheAppCanPostAndItStillFollowsThePolicy() {
    let rig = Rig()
    rig.hub.post(AppNotification(.keepAwakeEnded, title: "Keep awake ended", body: "b"))
    #expect(rig.centre.posted.count == 1)
    #expect(rig.centre.posted[0].always)
    #expect(rig.centre.sounds == [false]) // its kind does not play one

    let off = Rig(policy: NotificationPolicy(isEnabled: { $0 != .chatDone }))
    off.hub.post(AppNotification(.chatDone, title: "t", body: "b"))
    #expect(off.centre.posted.isEmpty)
}

// the sound and the quiet hours

@Test func theHubPostsInTheLanguageOfItsSources() {
    let centre = RecordingCentre()
    let hub = NotificationHub(centre: centre)
    let engine = EngineNotificationSource(bundle: spanish.bundle, locale: spanish.locale)
    hub.feed(engine, Note.running(Note.snapshot()))
    hub.feed(engine, Note.running(Note.snapshot([Note.epic(2, .needsHuman)])))
    #expect(centre.titles == [["a/b #2 necesita tu atención"]])
}

// the Dock badge

// reminders

@Test func aReminderIsPostedLikeTheOriginalWouldBeWithTheSoundAndTheQuietHours() {
    var sound = true
    var quiet = QuietHours()
    let rig = Rig(policy: NotificationPolicy(sound: { sound }, quietHours: { quiet }, reminder: { .quarterHour }))
    rig.engine(Note.snapshot([Note.epic(1, .needsHuman)]))
    rig.clock.now = Note.after(15)
    rig.hub.remind()
    #expect(rig.centre.sounds == [true] && rig.centre.quiets == [false])
    sound = false
    quiet = QuietHours(enabled: true, start: 0, end: 24 * 60 - 1)
    rig.clock.now = Note.after(30)
    rig.hub.remind()
    #expect(rig.centre.sounds == [true, false] && rig.centre.quiets == [false, true])
}
