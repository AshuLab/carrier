import Foundation
import Testing
@testable import CarrierCore

private let fixtureURL = testPaths().fixtures.appendingPathComponent("snapshot.json")

private func fixture() throws -> PanelSnapshot {
    var snapshot = try decodeSnapshot(Data(contentsOf: fixtureURL))
    snapshot.stopping = nil  // the golden one is stopping
    return snapshot
}

@Test func theStageChainMarksTheCurrentStage() {
    #expect(stageChain(.review) == [StageStep(name: "ship", current: false), StageStep(name: "review", current: true), StageStep(name: "fix", current: false)])
}

@Test func theSlicesLineIsClosedOverTotalOrAbsent() throws {
    let epics = try fixture().epics
    #expect(slicesLine(epics[0].slices, bundle: english.bundle, locale: english.locale) == "3/5 slices")
    #expect(slicesLine(epics[1].slices, bundle: english.bundle, locale: english.locale) == nil)
    #expect(slicesLine(PanelEpic.Slices(done: 0, total: 0), bundle: english.bundle, locale: english.locale) == nil)
}

@Test func theHeaderLines() throws {
    var snapshot = try fixture()
    #expect(uptimeLine(snapshot, bundle: english.bundle, locale: english.locale) == "up 1m")
    #expect(nextCheckLine(snapshot, bundle: english.bundle, locale: english.locale) == "next check in 1m")
    #expect(overviewSubtitle(snapshot, repos: 5, bundle: english.bundle, locale: english.locale) == "5 repos · up 1m · next check in 1m")
    #expect(overviewSubtitle(snapshot, repos: 1, bundle: english.bundle, locale: english.locale).hasPrefix("1 repo ·"))
    snapshot.nextCheckAt = snapshot.now
    #expect(nextCheckLine(snapshot, bundle: english.bundle, locale: english.locale) == "checking now")
    snapshot.nextCheckAt = nil
    #expect(nextCheckLine(snapshot, bundle: english.bundle, locale: english.locale) == "starting")
}

@Test func finishedEpicsLinkToGitHub() throws {
    let done = try fixture().done
    #expect(donePullURL(done[0]) == "https://github.com/acme/web/pull/77")
    #expect(donePullURL(done[1]) == nil)
    #expect(doneIssueURL(done[1]) == "https://github.com/acme/api/issues/31")
    #expect(agoLine(done[0].finishedAt, now: 100_000, bundle: english.bundle, locale: english.locale) == "5s ago")
    #expect(agoLine(nil, now: 100_000, bundle: english.bundle, locale: english.locale) == "a while ago")
}

@Test func aCheckIsUnderWayUntilTheNextOneIsScheduledAgain() throws {
    var snapshot = try fixture()
    snapshot.now = 1_000_000
    snapshot.nextCheckAt = 1_060_000
    let start = Date(timeIntervalSince1970: 0)
    let asked = CheckAsked(at: start, nextCheckAt: 1_060_000)
    // nothing asked, nothing due
    #expect(isChecking(snapshot, asked: nil, now: start) == false)
    // just pressed: seen at least a second, whatever the snapshot says
    snapshot.nextCheckAt = 1_120_000
    #expect(isChecking(snapshot, asked: asked, now: start + 0.5))
    // the next check moved: the poll ended
    #expect(isChecking(snapshot, asked: asked, now: start + 2) == false)
    // not moved yet: still going, until the limit
    snapshot.nextCheckAt = 1_060_000
    #expect(isChecking(snapshot, asked: asked, now: start + 10))
    #expect(isChecking(snapshot, asked: asked, now: start + 31) == false)
    // one that is due counts, asked from here or not
    snapshot.nextCheckAt = 999_000
    #expect(isChecking(snapshot, asked: nil, now: start))
}

@Test func aLongPasteGoesWithTheMessageInAFencedBlockAndComesBackOutOfIt() {
    let log = (1...50).map { "line \($0)" }.joined(separator: "\n")
    let message = messageWithPastes("why does this fail?", pastes: [log, "second `code` ``` fence"])
    #expect(message.hasPrefix("why does this fail?\n\n```pasted\nline 1\n") && message.contains("````pasted\nsecond `code` ``` fence\n````"))
    let back = splitPastes(message)
    #expect(back.text == "why does this fail?" && back.pastes == [log, "second `code` ``` fence"])
    // no text, no pastes, an unclosed block and an ordinary fence are left as they are
    #expect(splitPastes(messageWithPastes("", pastes: [log])).text == "" && splitPastes(messageWithPastes("", pastes: [log])).pastes == [log])
    #expect(messageWithPastes("hi", pastes: []) == "hi")
    #expect(splitPastes("hi\n```pasted\nnever closed").pastes.isEmpty)
    #expect(splitPastes("hi\n```swift\nlet a = 1\n```").pastes.isEmpty)
}

@Test func whatAPasteHoldsIsSaidInOneLine() {
    #expect(PasteSummary(String(repeating: "a", count: 3412), bundle: english.bundle, locale: english.locale).stats == "3,412 chars · 1 line · ~853 tokens")
    #expect(PasteSummary(Array(repeating: "x", count: 87).joined(separator: "\n"), bundle: english.bundle, locale: english.locale).stats.contains("87 lines"))
}

@Test func aQueuedMessageWithAPasteShowsWhatWasTypedAndOneLineForTheText() {
    let message = messageWithPastes("why?", pastes: [Array(repeating: "x", count: 87).joined(separator: "\n")])
    #expect(messagePreview(message, bundle: english.bundle, locale: english.locale) == "why?\nPasted text · 87 lines")
    #expect(messagePreview(messageWithPastes("", pastes: ["a\nb"]), bundle: english.bundle, locale: english.locale) == "Pasted text · 2 lines")
    #expect(messagePreview("plain", bundle: english.bundle, locale: english.locale) == "plain")
}

@Test func aPasteSummaryCountsEmptyLinesAsTheCardDid() {
    #expect(PasteSummary("a\n\nb\n").lines == 4)
    #expect(PasteSummary("").lines == 1)
    #expect(PasteSummary("a\n\nb\n", bundle: english.bundle, locale: english.locale).stats == "5 chars · 4 lines · ~2 tokens")
}

