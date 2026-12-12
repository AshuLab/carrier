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

@Test func aKindWhoseSwitchIsOffDoesNotNotify() {
    let both = Note.snapshot([Note.epic(7, .needsHuman, reason: "x")], done: [Note.ready(9, pr: 4)])
    let titles = { (off: Set<NotificationKind>) -> [String] in
        let rig = Rig(policy: NotificationPolicy(isEnabled: { off.contains($0) == false }))
        rig.engine(Note.snapshot([Note.epic(7)]))
        rig.engine(both)
        return rig.centre.posted.map(\.title)
    }
    #expect(titles([]) == ["a/b #7 needs your attention", "a/b #9 is ready for test"])
    #expect(titles([.epicNeedsYou]) == ["a/b #9 is ready for test"])
    #expect(titles([.epicReady]) == ["a/b #7 needs your attention"])
    #expect(titles([.epicNeedsYou, .epicReady]).isEmpty)
}

@Test func theHubReadsTheSwitchesOnEverySnapshotAndRemembersWhatItSkipped() {
    var off: Set<NotificationKind> = [.epicNeedsYou]
    let rig = Rig(policy: NotificationPolicy(isEnabled: { off.contains($0) == false }))
    rig.engine(Note.snapshot())
    rig.engine(Note.snapshot([Note.epic(1, .needsHuman)]))
    #expect(rig.centre.posted.isEmpty)
    off = []
    // the epic that needed a person while the switch was off is not news when it goes on
    rig.engine(Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2, .needsHuman)]))
    #expect(rig.centre.titles == [["a/b #2 needs your attention"]])
}

@Test func theChatSwitchesSilenceEachKindAlone() {
    let before = [session("1", .working), session("2", .working), session("3", .working)]
    let after = [session("1", .waiting), session("2", .idle), session("3", .idle, failure: .turn)]
    let titles = { (off: Set<NotificationKind>) -> [String] in
        let rig = Rig(policy: NotificationPolicy(isEnabled: { off.contains($0) == false }))
        rig.chat(before)
        rig.chat(after)
        return rig.centre.posted.map(\.title)
    }
    #expect(titles([]) == ["Session 1 needs your attention", "Session 2 finished", "Session 3 failed"])
    #expect(titles([.chatNeedsAttention]) == ["Session 2 finished", "Session 3 failed"])
    #expect(titles([.chatDone]) == ["Session 1 needs your attention", "Session 3 failed"])
    #expect(titles([.chatFailed]) == ["Session 1 needs your attention", "Session 2 finished"])
    #expect(titles([.chatNeedsAttention, .chatDone, .chatFailed]).isEmpty)
}

@Test func withoutTheProblemSwitchAStopIsSilent() {
    let rig = Rig(policy: NotificationPolicy(isEnabled: { $0 != .problem }))
    rig.engine(Note.snapshot())
    rig.engine(Note.snapshot(problem: "GitHub is stalled"))
    rig.hub.feed(rig.engine, .stopped)
    #expect(rig.centre.posted.isEmpty)
}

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

@Test func aTerminalNoticeFollowsItsOwnSwitchAndPlaysTheSound() {
    let terminal = TerminalNotificationSource(now: { Note.start })
    let notice = TerminalNoticeInput(owner: .terminal(UUID()), pane: UUID(), name: "zsh", notice: TerminalNotice(title: "Build", body: "done", at: Note.start))
    let on = Rig()
    on.hub.feed(terminal, notice)
    #expect(on.centre.titles == [["Build"]] && on.centre.sounds == [true])
    let off = Rig(policy: NotificationPolicy(isEnabled: { $0 != .terminalNotice }))
    off.hub.feed(TerminalNotificationSource(now: { Note.start }), notice)
    #expect(off.centre.posted.isEmpty)
}

// the sound and the quiet hours

@Test func aBannerPlaysASoundOnlyWhileTheSoundSwitchIsOn() {
    var sound = true
    let rig = Rig(policy: NotificationPolicy(sound: { sound }))
    rig.hub.post(AppNotification(.chatDone, title: "t", body: "b"))
    sound = false
    rig.hub.post(AppNotification(.chatDone, title: "t", body: "b"))
    #expect(rig.centre.sounds == [true, false])
}

@Test func insideTheQuietHoursEveryNotificationIsPostedQuietAndWithoutASound_OutsideAsTheSettingsSay() {
    let rig = Rig(policy: NotificationPolicy(quietHours: { QuietHours(enabled: true) }))
    rig.clock.now = Note.at(23)
    rig.engine(Note.snapshot())
    rig.engine(Note.snapshot([Note.epic(1, .needsHuman)], done: [Note.ready(3)]))
    #expect(rig.centre.quiets == [true, true])
    #expect(rig.centre.sounds == [false, false])
    rig.clock.now = Note.at(12)
    rig.engine(Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2, .needsHuman)], done: [Note.ready(3)]))
    #expect(rig.centre.quiets == [true, true, false])
    #expect(rig.centre.sounds == [false, false, true])
}

@Test func theHubPostsInTheLanguageOfItsSources() {
    let centre = RecordingCentre()
    let hub = NotificationHub(centre: centre)
    let engine = EngineNotificationSource(bundle: spanish.bundle, locale: spanish.locale)
    hub.feed(engine, Note.running(Note.snapshot()))
    hub.feed(engine, Note.running(Note.snapshot([Note.epic(2, .needsHuman)])))
    #expect(centre.titles == [["a/b #2 necesita tu atención"]])
}

// the Dock badge

@Test func theBadgeCountsEpicsThatNeedAPersonPlusSessionsWaitingForAnApproval() {
    let epics = Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2), Note.epic(3, .needsHuman)])
    let sessions = [session("1", .waiting), session("2", .working), session("3", .idle), session("4", .waiting), session("5", .waiting, archived: true)]
    let rig = Rig()
    rig.engine(Note.snapshot([Note.epic(1)]))
    rig.chat([session("1", .working)])
    #expect(rig.shown == 0)
    rig.engine(epics)
    #expect(rig.shown == 2)
    rig.chat(sessions)
    #expect(rig.shown == 4)
}

@Test func theBadgeAlsoCountsWhatIsReadyForTestAndTheChildrenThatWait() {
    let epics = Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2)], done: [Note.ready(3), Note.ready(4)])
    let sessions = [session("1", .waiting, childrenWaiting: 1), session("2", .working, childrenWaiting: 2), session("3", .idle, archived: true, childrenWaiting: 5), session("4", .idle, failure: .turn)]
    let rig = Rig()
    rig.engine(epics)
    rig.chat(sessions)
    // one epic that needs a person, two ready for test, one session that waits and three children that wait; an archived session and a failure are not counted
    #expect(rig.shown == 1 + 2 + 1 + 3)
}

@Test func theBadgeFollowsTheTwoLastStatesAndClearsAtZeroOrWithTheSwitchOff() {
    var shown = true
    let rig = Rig(policy: NotificationPolicy(showsBadge: { shown }))
    rig.engine(Note.snapshot([Note.epic(1, .needsHuman)]))
    #expect(rig.shown == 1)
    rig.chat([session("1", .waiting)])
    #expect(rig.shown == 2)
    shown = false
    rig.hub.refreshBadge()
    #expect(rig.shown == 0)
    shown = true
    rig.hub.refreshBadge()
    #expect(rig.shown == 2)
    rig.hub.feed(rig.engine, .stopped)
    #expect(rig.shown == 1)
    rig.chat([session("1", .idle)])
    #expect(rig.shown == 0)
}

// reminders

@Test func theHubRemindsAnEpicAndASessionAtTheirOwnPaceAndLeavesTheRestAlone() {
    let rig = Rig(policy: NotificationPolicy(reminder: { .quarterHour }))
    rig.engine(Note.snapshot([Note.epic(1, .needsHuman)], done: [Note.ready(3)]))
    rig.chat([session("1", .working)])
    rig.clock.now = Note.after(10)
    rig.chat([session("1", .waiting)])
    #expect(rig.centre.titles == [["Session 1 needs your attention"]])

    rig.clock.now = Note.after(15)
    rig.hub.remind()
    #expect(rig.centre.titles.last == ["a/b #1 needs your attention"])
    rig.clock.now = Note.after(24)
    rig.hub.remind()
    #expect(rig.centre.titles.count == 2)
    rig.clock.now = Note.after(25)
    rig.hub.remind()
    #expect(rig.centre.titles.last == ["Session 1 needs your attention"])
    rig.clock.now = Note.after(30)
    rig.hub.remind()
    #expect(rig.centre.titles.count == 4)
    #expect(rig.centre.posted.contains { $0.kind == .epicReady } == false)
}

@Test func theHubRemindsOfAChildThatStillWaitsAsItDoesOfASession() {
    let rig = Rig(policy: NotificationPolicy(reminder: { .quarterHour }))
    rig.chat([session("1", .working)])
    rig.chat([session("1", .working, childrenWaiting: 1)])
    #expect(rig.centre.titles == [["Session 1 needs your attention"]])
    rig.clock.now = Note.start.addingTimeInterval(901)
    rig.hub.remind()
    #expect(rig.centre.titles == [["Session 1 needs your attention"], ["Session 1 needs your attention"]])
}

@Test func anItemThatStopsNeedingAttentionStopsRemindingAndOneThatReturnsStartsOver() {
    let rig = Rig(policy: NotificationPolicy(reminder: { .quarterHour }))
    rig.engine(Note.snapshot([Note.epic(1, .needsHuman)]))
    rig.clock.now = Note.after(10)
    rig.engine(Note.snapshot([Note.epic(1)]))
    rig.clock.now = Note.after(11)
    rig.engine(Note.snapshot([Note.epic(1, .needsHuman)]))
    // its return notified at 11, so the clock started over then and the first 10 minutes did not count
    rig.clock.now = Note.after(25)
    rig.hub.remind()
    #expect(rig.centre.titles == [["a/b #1 needs your attention"]])
    rig.clock.now = Note.after(26)
    rig.hub.remind()
    #expect(rig.centre.titles.count == 2)
}

@Test func withNeverOrASwitchOffTheHubDoesNotRemind() {
    var interval = ReminderInterval.never
    var off: Set<NotificationKind> = []
    let rig = Rig(policy: NotificationPolicy(isEnabled: { off.contains($0) == false }, reminder: { interval }))
    rig.engine(Note.snapshot([Note.epic(1, .needsHuman)]))
    rig.clock.now = Note.after(120)
    rig.hub.remind()
    #expect(rig.centre.posted.isEmpty)
    interval = .hour
    off = [.epicNeedsYou]
    rig.hub.remind()
    #expect(rig.centre.posted.isEmpty)
}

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
