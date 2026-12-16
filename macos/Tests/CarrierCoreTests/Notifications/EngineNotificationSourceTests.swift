import Foundation
import Testing
@testable import CarrierCore

// The engine source decides what the engine's snapshots say; it knows nothing of switches, sounds or the centre. English unless a test says Spanish.
private func source(_ language: (bundle: Bundle, locale: Locale) = (english.bundle, english.locale), now: @escaping () -> Date = Date.init) -> EngineNotificationSource {
    EngineNotificationSource(now: now, bundle: language.bundle, locale: language.locale)
}

private func events(from previous: PanelSnapshot?, to new: PanelSnapshot, language: (bundle: Bundle, locale: Locale) = (english.bundle, english.locale)) -> [AppNotification] {
    source(language).events(from: previous, to: new)
}

@Test func theSourceSeedsOnTheFirstSnapshotAndSaysWhatChangesAfter() {
    let engine = source()
    #expect(engine.observe(Note.running(Note.snapshot([Note.epic(1, .needsHuman)], done: [Note.ready(3)]))).events.isEmpty)
    #expect(engine.observe(Note.running(Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2, .needsHuman)], done: [Note.ready(3)]))).events.map(\.title) == ["a/b #2 needs your attention"])
    #expect(engine.observe(Note.running(Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2, .needsHuman)], done: [Note.ready(3)]))).events.isEmpty)
}

// what waits

// problems

@Test func aRepoGitHubRefusesNotifiesOnceUntilItRecovers() {
    let fine = Note.snapshot(watched: [Note.watched("a/b")])
    let refused = Note.snapshot(watched: [Note.watched("a/b", ok: false, error: "Repository not found")])
    #expect(events(from: fine, to: refused) == [AppNotification(.problem, title: "GitHub refused a/b", body: "Repository not found")])
    let withoutError = Note.snapshot(watched: [Note.watched("a/b", ok: false)])
    #expect(events(from: fine, to: withoutError) == [AppNotification(.problem, title: "GitHub refused a/b", body: "Fleet cannot read it. Check its access.")])
    #expect(events(from: refused, to: refused).isEmpty)
    #expect(events(from: refused, to: fine).isEmpty)
    #expect(events(from: fine, to: refused).count == 1)
}

@Test func aStopTheAppDidNotAskForIsAProblemAndOneItDidAskForIsNot() {
    let engine = source()
    _ = engine.observe(Note.running(Note.snapshot()))
    #expect(engine.observe(.stopped).events.map(\.title) == ["Fleet stopped unexpectedly"])
    #expect(engine.observe(.stopped).events.isEmpty) // already stopped: the retries say nothing more
    _ = engine.observe(Note.running(Note.snapshot()))
    engine.expectStop()
    #expect(engine.observe(.stopped).events.isEmpty)
    _ = engine.observe(Note.running(Note.snapshot()))
    #expect(engine.observe(.stopped).events.map(\.title) == ["Fleet stopped unexpectedly"])
}

// in Spanish (design/copy/es.json): each is built from its arguments through its key, never from pieces of English

private let inSpanish = (bundle: spanish.bundle, locale: spanish.locale)

@Test func anEpicThatNeedsAPersonNotifiesInSpanishWithItsIssueNumberUngrouped() {
    // 1234 stays 1234: an issue number is not grouped by the locale (`es_AR` would write 1.234)
    let withReason = events(from: Note.snapshot([Note.epic(1234)]), to: Note.snapshot([Note.epic(1234, .needsHuman, reason: "review limit")]), language: inSpanish)
    #expect(withReason == [AppNotification(.epicNeedsYou, title: "a/b #1234 necesita tu atención", body: "review limit", subject: .epic(EpicRef(repo: "a/b", issue: 1234)))])
    let withoutReason = events(from: Note.snapshot(), to: Note.snapshot([Note.epic(7, .needsHuman)]), language: inSpanish)
    #expect(withoutReason == [AppNotification(.epicNeedsYou, title: "a/b #7 necesita tu atención", body: "Se detuvo y te está esperando", subject: .epic(EpicRef(repo: "a/b", issue: 7)))])
}

@Test func anEpicReadyForTestNotifiesInSpanishWithAndWithoutItsPullRequest() {
    let withPull = events(from: Note.snapshot(), to: Note.snapshot(done: [Note.ready(9, pr: 1042)]), language: inSpanish)
    #expect(withPull == [AppNotification(.epicReady, title: "a/b #9 está listo para probar", body: "El pull request #1042 espera que lo pruebes", subject: .epic(EpicRef(repo: "a/b", issue: 9)))])
    let withoutPull = events(from: Note.snapshot(), to: Note.snapshot(done: [Note.ready(9)]), language: inSpanish)
    #expect(withoutPull == [AppNotification(.epicReady, title: "a/b #9 está listo para probar", body: "Su trabajo terminó y espera que lo pruebes", subject: .epic(EpicRef(repo: "a/b", issue: 9)))])
}

@Test func aProblemAndARefusedRepoNotifyInSpanishAndKeepTheTextsTheyCarry() {
    let stalled = events(from: Note.snapshot(), to: Note.snapshot(problem: "GitHub is stalled"), language: inSpanish)
    #expect(stalled == [AppNotification(.problem, title: "Fleet tiene un problema", body: "GitHub is stalled")])
    let fine = Note.snapshot(watched: [Note.watched("a/b")])
    let withError = events(from: fine, to: Note.snapshot(watched: [Note.watched("a/b", ok: false, error: "Repository not found")]), language: inSpanish)
    #expect(withError == [AppNotification(.problem, title: "GitHub rechazó a/b", body: "Repository not found")])
    let withoutError = events(from: fine, to: Note.snapshot(watched: [Note.watched("a/b", ok: false)]), language: inSpanish)
    #expect(withoutError == [AppNotification(.problem, title: "GitHub rechazó a/b", body: "Fleet no puede leerlo. Revisa su acceso.")])
}
