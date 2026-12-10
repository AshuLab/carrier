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

@Test func anEpicThatNowNeedsAPersonNotifiesWithItsReason() {
    let due = events(from: Note.snapshot([Note.epic(7)]), to: Note.snapshot([Note.epic(7, .needsHuman, reason: "review limit")]))
    #expect(due == [AppNotification(.epicNeedsYou, title: "a/b #7 needs your attention", body: "review limit", subject: .epic(EpicRef(repo: "a/b", issue: 7)))])
}

@Test func aNeedsHumanWithoutAReasonStillSaysWhatHappened() {
    let due = events(from: Note.snapshot(), to: Note.snapshot([Note.epic(7, .needsHuman)]))
    #expect(due.count == 1)
    #expect(due[0].title == "a/b #7 needs your attention")
    #expect(due[0].body == "It stopped and is waiting for you")
}

@Test func anEpicNewInTheReadyListNotifiesWithItsPullRequest() {
    let due = events(from: Note.snapshot(), to: Note.snapshot(done: [Note.ready(9, pr: 42)]))
    #expect(due == [AppNotification(.epicReady, title: "a/b #9 is ready for test", body: "Pull request #42 is waiting for you to test it", subject: .epic(EpicRef(repo: "a/b", issue: 9)))])
}

@Test func aReadyEpicWithoutAPullRequestStillNotifies() {
    let due = events(from: Note.snapshot(), to: Note.snapshot(done: [Note.ready(9)]))
    #expect(due.map(\.title) == ["a/b #9 is ready for test"])
    #expect(due.map(\.body) == ["Its work is done and it waits for you to test it"])
}

@Test func whatWasAlreadyThereDoesNotNotify() {
    let before = Note.snapshot([Note.epic(7, .needsHuman, reason: "x")], done: [Note.ready(9)])
    #expect(events(from: before, to: before).isEmpty)
    #expect(events(from: before, to: Note.snapshot([Note.epic(7, .needsHuman, reason: "y")], done: [Note.ready(9), Note.ready(8)])).map(\.title) == ["a/b #8 is ready for test"])
}

@Test func theSameIssueNumberInAnotherRepoIsAnotherEpic() {
    let due = events(from: Note.snapshot([Note.epic(7, .needsHuman)]), to: Note.snapshot([Note.epic(7, .needsHuman), Note.epic(7, .needsHuman, repo: "c/d")]))
    #expect(due.map(\.title) == ["c/d #7 needs your attention"])
}

@Test func theFirstSnapshotOnlySeeds() {
    let full = Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2, .needsHuman)], done: [Note.ready(3), Note.ready(4)])
    #expect(events(from: nil, to: full).isEmpty)
}

@Test func anEpicThatLeavesAndEntersAgainNotifiesAgain() {
    let needs = Note.snapshot([Note.epic(7, .needsHuman)])
    let running = Note.snapshot([Note.epic(7)])
    #expect(events(from: needs, to: running).isEmpty)
    #expect(events(from: running, to: needs).count == 1)

    let listed = Note.snapshot(done: [Note.ready(9)])
    #expect(events(from: listed, to: Note.snapshot()).isEmpty)
    #expect(events(from: Note.snapshot(), to: listed).count == 1)
}

@Test func theSourceSeedsOnTheFirstSnapshotAndSaysWhatChangesAfter() {
    let engine = source()
    #expect(engine.observe(Note.running(Note.snapshot([Note.epic(1, .needsHuman)], done: [Note.ready(3)]))).events.isEmpty)
    #expect(engine.observe(Note.running(Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2, .needsHuman)], done: [Note.ready(3)]))).events.map(\.title) == ["a/b #2 needs your attention"])
    #expect(engine.observe(Note.running(Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2, .needsHuman)], done: [Note.ready(3)]))).events.isEmpty)
}

@Test func theFirstSnapshotAfterCarrierWasStoppedAndStartedAgainSeedsToo() {
    let engine = source()
    _ = engine.observe(Note.running(Note.snapshot()))
    _ = engine.observe(.stopped)
    #expect(engine.observe(Note.running(Note.snapshot([Note.epic(1, .needsHuman)], done: [Note.ready(3)]))).events.isEmpty)
    _ = engine.observe(.incompatible(update: nil))
    #expect(engine.observe(Note.running(Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2, .needsHuman)], done: [Note.ready(3)]))).events.isEmpty)
}

// what waits

@Test func whatWaitsForAPersonIsTheEpicsThatNeedOneAndTheOnesReadyForTest() {
    let engine = source()
    let reading = engine.observe(Note.running(Note.snapshot([Note.epic(1, .needsHuman), Note.epic(2)], done: [Note.ready(3, pr: 5)])))
    #expect(reading.waiting.map(\.key) == ["epic a/b#1", "ready a/b#3"])
    #expect(reading.waiting.map { $0.notification?.kind } == [.epicNeedsYou, .epicReady])
    #expect(reading.waiting.map(\.weight) == [1, 1])
    // a state that is not a running Carrier holds nothing
    #expect(engine.observe(.stopped).waiting.isEmpty)
}

// problems

@Test func aProblemNotifiesOnceForEachText() {
    let none = Note.snapshot()
    let stalled = Note.snapshot(problem: "GitHub is stalled")
    #expect(events(from: none, to: stalled) == [AppNotification(.problem, title: "Carrier has a problem", body: "GitHub is stalled")])
    #expect(events(from: stalled, to: stalled).isEmpty)
    #expect(events(from: stalled, to: Note.snapshot(problem: "A profile was rejected")).map(\.body) == ["A profile was rejected"])
    #expect(events(from: stalled, to: none).isEmpty)
    #expect(events(from: none, to: stalled).count == 1)
}

@Test func aRepoGitHubRefusesNotifiesOnceUntilItRecovers() {
    let fine = Note.snapshot(watched: [Note.watched("a/b")])
    let refused = Note.snapshot(watched: [Note.watched("a/b", ok: false, error: "Repository not found")])
    #expect(events(from: fine, to: refused) == [AppNotification(.problem, title: "GitHub refused a/b", body: "Repository not found")])
    let withoutError = Note.snapshot(watched: [Note.watched("a/b", ok: false)])
    #expect(events(from: fine, to: withoutError) == [AppNotification(.problem, title: "GitHub refused a/b", body: "Carrier cannot read it. Check its access.")])
    #expect(events(from: refused, to: refused).isEmpty)
    #expect(events(from: refused, to: fine).isEmpty)
    #expect(events(from: fine, to: refused).count == 1)
}

@Test func aStopTheAppDidNotAskForIsAProblemAndOneItDidAskForIsNot() {
    let engine = source()
    _ = engine.observe(Note.running(Note.snapshot()))
    #expect(engine.observe(.stopped).events.map(\.title) == ["Carrier stopped unexpectedly"])
    #expect(engine.observe(.stopped).events.isEmpty) // already stopped: the retries say nothing more
    _ = engine.observe(Note.running(Note.snapshot()))
    engine.expectStop()
    #expect(engine.observe(.stopped).events.isEmpty)
    _ = engine.observe(Note.running(Note.snapshot()))
    #expect(engine.observe(.stopped).events.map(\.title) == ["Carrier stopped unexpectedly"])
}

@Test func aStopAskedForThatNeverHappensDoesNotHideACrashLater() {
    let clock = TestClock(Date(timeIntervalSince1970: 0))
    let engine = source(now: { clock.now })
    _ = engine.observe(Note.running(Note.snapshot()))
    engine.expectStop(for: 30)
    clock.now = Date(timeIntervalSince1970: 31)
    #expect(engine.observe(.stopped).events.map(\.title) == ["Carrier stopped unexpectedly"])
}

@Test func aCarrierThatNeverRanIsNotStopped() {
    let engine = source()
    #expect(engine.observe(.stopped).events.isEmpty)
    #expect(engine.observe(.incompatible(update: nil)).events.isEmpty)
}

@Test func aStopTheAppDidNotAskForSaysItsTitleAndBodyInBothLanguages() {
    for (language, title, body) in [
        (english, "Carrier stopped unexpectedly", "Open Carrier to start it again."),
        (spanish, "Carrier se detuvo de forma inesperada", "Abre Carrier para iniciarlo de nuevo."),
    ] {
        let engine = source((language.bundle, language.locale))
        _ = engine.observe(Note.running(Note.snapshot()))
        let stop = engine.observe(.stopped).events
        #expect(stop.map(\.title) == [title] && stop.map(\.body) == [body])
    }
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

@Test func theReasonOfAnEpicThatNeedsAPersonIsSaidInSpanishWhenItHasACode() {
    var stopped = Note.epic(7, .needsHuman, reason: "the head of PR #5 changed")
    stopped.needsHumanCode = "epic.stop.pullRequestNotOpen"
    stopped.needsHumanParams = ["pr": .string("5")]
    #expect(events(from: Note.snapshot(), to: Note.snapshot([stopped]), language: inSpanish).map(\.body) == ["el PR #5 no está abierto"])
}

@Test func anEpicReadyForTestNotifiesInSpanishWithAndWithoutItsPullRequest() {
    let withPull = events(from: Note.snapshot(), to: Note.snapshot(done: [Note.ready(9, pr: 1042)]), language: inSpanish)
    #expect(withPull == [AppNotification(.epicReady, title: "a/b #9 está listo para probar", body: "El pull request #1042 espera que lo pruebes", subject: .epic(EpicRef(repo: "a/b", issue: 9)))])
    let withoutPull = events(from: Note.snapshot(), to: Note.snapshot(done: [Note.ready(9)]), language: inSpanish)
    #expect(withoutPull == [AppNotification(.epicReady, title: "a/b #9 está listo para probar", body: "Su trabajo terminó y espera que lo pruebes", subject: .epic(EpicRef(repo: "a/b", issue: 9)))])
}

@Test func aProblemAndARefusedRepoNotifyInSpanishAndKeepTheTextsTheyCarry() {
    let stalled = events(from: Note.snapshot(), to: Note.snapshot(problem: "GitHub is stalled"), language: inSpanish)
    #expect(stalled == [AppNotification(.problem, title: "Carrier tiene un problema", body: "GitHub is stalled")])
    let fine = Note.snapshot(watched: [Note.watched("a/b")])
    let withError = events(from: fine, to: Note.snapshot(watched: [Note.watched("a/b", ok: false, error: "Repository not found")]), language: inSpanish)
    #expect(withError == [AppNotification(.problem, title: "GitHub rechazó a/b", body: "Repository not found")])
    let withoutError = events(from: fine, to: Note.snapshot(watched: [Note.watched("a/b", ok: false)]), language: inSpanish)
    #expect(withoutError == [AppNotification(.problem, title: "GitHub rechazó a/b", body: "Carrier no puede leerlo. Revisa su acceso.")])
}
