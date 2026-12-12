import Foundation
import Testing
@testable import CarrierCore

// The chat source decides what the host's session list says; it knows nothing of switches, sounds or the centre.

private func events(from previous: [SessionRow]?, to new: [SessionRow], language: (bundle: Bundle, locale: Locale) = (english.bundle, english.locale)) -> [AppNotification] {
    ChatNotificationSource(bundle: language.bundle, locale: language.locale).events(from: previous, to: new)
}

private func session(_ id: String, _ state: SessionState, archived: Bool = false, failure: SessionStop? = nil, childrenWaiting: Int = 0) -> SessionRow {
    Note.session(id, state, archived: archived, failure: failure, childrenWaiting: childrenWaiting)
}

@Test func aSessionThatGoesFromWorkingToWaitingNeedsAttentionAndOpensOnItself() {
    let due = events(from: [session("1", .working)], to: [session("1", .waiting)])
    #expect(due == [AppNotification(.chatNeedsAttention, title: "Session 1 needs your attention", body: "It is waiting for your approval or answer", subject: .session("1"))])
}

@Test func aSessionThatGoesFromWorkingToIdleIsDone() {
    let due = events(from: [session("1", .working)], to: [session("1", .idle)])
    #expect(due == [AppNotification(.chatDone, title: "Session 1 finished", body: "The agent is done. It is your turn", subject: .session("1"))])
}

@Test func aSessionThatStopsOnAFailureSaysSoOnceAndIsNotDone() {
    let turn = events(from: [session("1", .working)], to: [session("1", .idle, failure: .turn)])
    #expect(turn == [AppNotification(.chatFailed, title: "Session 1 failed", body: "Its last turn ended in an error", subject: .session("1"))])
    let start = events(from: [session("1", .working)], to: [session("1", .idle, failure: .preparation)])
    #expect(start == [AppNotification(.chatFailed, title: "Session 1 failed", body: "The session could not start", subject: .session("1"))])
    // the same failure again says nothing, and a new failure after a turn that ran is a new notification
    #expect(events(from: [session("1", .idle, failure: .turn)], to: [session("1", .idle, failure: .turn)]).isEmpty)
    #expect(events(from: [session("1", .idle, failure: .turn)], to: [session("1", .working)]).isEmpty)
    #expect(events(from: [session("1", .working)], to: [session("1", .idle, failure: .turn)]).count == 1)
    // an archived one and one seen for the first time say nothing
    #expect(events(from: [session("1", .working)], to: [session("1", .idle, archived: true, failure: .turn)]).isEmpty)
    #expect(events(from: [], to: [session("2", .idle, failure: .turn)]).isEmpty)
}

@Test func aSessionWhoseChildStartsToWaitNeedsAttentionWhileItsOwnStateDoesNotChange() {
    let due = events(from: [session("1", .working)], to: [session("1", .working, childrenWaiting: 1)])
    #expect(due == [AppNotification(.chatNeedsAttention, title: "Session 1 needs your attention", body: "A session it started is waiting for your approval or answer", subject: .session("1"))])
    // another child waiting adds one; the same count, or fewer, says nothing
    #expect(events(from: [session("1", .working, childrenWaiting: 1)], to: [session("1", .working, childrenWaiting: 2)]).count == 1)
    #expect(events(from: [session("1", .working, childrenWaiting: 1)], to: [session("1", .working, childrenWaiting: 1)]).isEmpty)
    #expect(events(from: [session("1", .working, childrenWaiting: 2)], to: [session("1", .working, childrenWaiting: 1)]).isEmpty)
    // the session itself waiting is one notification, not two
    #expect(events(from: [session("1", .working)], to: [session("1", .waiting, childrenWaiting: 1)]).count == 1)
}

@Test func anyOtherChangeOfASessionSaysNothing() {
    for (was, now) in [(SessionState.idle, SessionState.waiting), (.waiting, .idle), (.waiting, .working), (.idle, .working), (.working, .working), (.waiting, .waiting), (.working, .done)] {
        #expect(events(from: [session("1", was)], to: [session("1", now)]).isEmpty)
    }
}

@Test func aSessionSeenForTheFirstTimeNeverNotifies() {
    #expect(events(from: nil, to: [session("1", .waiting), session("2", .idle)]).isEmpty)
    #expect(events(from: [session("1", .working)], to: [session("1", .working), session("2", .waiting)]).isEmpty)
}

@Test func aSessionThatDisappearsOrIsArchivedSaysNothing() {
    #expect(events(from: [session("1", .working)], to: []).isEmpty)
    #expect(events(from: [session("1", .working)], to: [session("1", .idle, archived: true)]).isEmpty)
}

@Test func theSourceSeedsOnTheFirstListAndSaysWhatChangesAfter() {
    let chat = ChatNotificationSource(bundle: english.bundle, locale: english.locale)
    #expect(chat.observe([session("1", .working)]).events.isEmpty)
    #expect(chat.observe([session("1", .waiting)]).events.map(\.title) == ["Session 1 needs your attention"])
    #expect(chat.observe([session("1", .waiting)]).events.isEmpty)
}

// what waits

@Test func whatWaitsForAPersonIsTheSessionsThatWaitAndTheChildrenThatDo() {
    let chat = ChatNotificationSource(bundle: english.bundle, locale: english.locale)
    let reading = chat.observe([
        session("1", .waiting, childrenWaiting: 1), session("2", .working, childrenWaiting: 2), session("3", .idle, archived: true, childrenWaiting: 5),
        session("4", .idle, failure: .turn), session("5", .working),
    ])
    #expect(reading.waiting.map(\.key) == ["session this-mac/1", "children this-mac/1", "children this-mac/2"])
    #expect(reading.waiting.map(\.weight) == [1, 1, 2])
    // a session that waits and has children that wait is told once: only the first repeats
    #expect(reading.waiting.map { $0.notification?.kind } == [.chatNeedsAttention, nil, .chatNeedsAttention])
    #expect(reading.waiting[2].notification?.body == "A session it started is waiting for your approval or answer")
}

// in Spanish

private let inSpanish = (bundle: spanish.bundle, locale: spanish.locale)

@Test func aSessionThatNeedsAnApprovalIsDoneOrFailedNotifiesInSpanish() {
    let waiting = events(from: [session("1", .working)], to: [session("1", .waiting)], language: inSpanish)
    #expect(waiting == [AppNotification(.chatNeedsAttention, title: "Session 1 necesita tu atención", body: "Espera tu aprobación o tu respuesta", subject: .session("1"))])
    let done = events(from: [session("1", .working)], to: [session("1", .idle)], language: inSpanish)
    #expect(done == [AppNotification(.chatDone, title: "Session 1 terminó", body: "El agente terminó. Es tu turno", subject: .session("1"))])
    let failed = events(from: [session("1", .working)], to: [session("1", .idle, failure: .turn)], language: inSpanish)
    #expect(failed.map(\.kind) == [.chatFailed])
    #expect(failed[0].title.contains("Session 1") && failed[0].title != "Session 1 failed")
}
