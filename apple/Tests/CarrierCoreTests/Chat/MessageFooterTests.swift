import Foundation
import Testing

@testable import CarrierCore

// The line under a message: the words of a turn, made once, and the rule that decides which parts of it are drawn.

private let turn = TurnSummary(model: "claude-sonnet-5-5", duration: "26s", input: 18_400, cacheRead: 1_912_300, cacheWrite: 61_200, output: 2_104, contextTokens: 234_712)

@Test func theFactsSayTheModelTheDurationAndTheNumbersInOneWayOfWritingCounts() {
    let facts = MessageFooterFacts(turn, bundle: english.bundle, locale: english.locale)
    #expect(facts.model == "sonnet 5.5" && facts.fullModel == "claude-sonnet-5-5" && facts.duration == "26s")
    #expect(facts.contextAndOut == "234.7K context · 2.1K out")
    // what the three kinds of input and the cache add up to, said as the host's calls read it
    #expect(facts.read == "1.99M in".replacingOccurrences(of: "1.99M", with: "2M"))
    #expect(facts.breakdown.contains("Context at the end: 234,712"))
}

@Test func theSettingPicksTheNumbersAndTheDuration() {
    let facts = MessageFooterFacts(turn, bundle: english.bundle, locale: english.locale)
    #expect(facts.line(numbers: .context, duration: true) == "26s · 234.7K context · 2.1K out")
    #expect(facts.line(numbers: .context, duration: false) == "234.7K context · 2.1K out")
    #expect(facts.line(numbers: .read, duration: true) == "26s · 2M in")
    #expect(facts.line(numbers: .none, duration: true) == "26s")
    #expect(facts.line(numbers: .none, duration: false) == nil)
}

@Test func aTurnThatDidNotSayItsContextFallsBackToWhatItRead() {
    let facts = MessageFooterFacts(TurnSummary(model: "claude-sonnet-5-5", duration: "9s", input: 540_100, output: 310), bundle: english.bundle, locale: english.locale)
    #expect(facts.contextAndOut == "540.1K in · 310 out" && facts.read == "540.1K in")
    let none = MessageFooterFacts(TurnSummary(model: "claude-sonnet-5-5"), bundle: english.bundle, locale: english.locale)
    #expect(none.contextAndOut == nil && none.read == nil && none.line(numbers: .context, duration: true) == nil)
}

@Test func theWordsFollowTheLanguageAndItsDecimalMark() {
    let facts = MessageFooterFacts(turn, bundle: spanish.bundle, locale: spanish.locale)
    #expect(facts.contextAndOut == "234,7K de contexto · 2,1K de salida")
    #expect(facts.line(numbers: .read, duration: true) == "26s · 2M de entrada")
}

@Test func theLineThatClosesATurnIsMadeOnceWhereTheFeedIsMade() {
    // the feed's pass gives each summary its footer, so a row does not make the words each time it is drawn
    var summary = turn
    #expect(summary.footer == nil)
    summary.footer = MessageFooterFacts(summary, bundle: english.bundle, locale: english.locale)
    #expect(summary.footer?.model == "sonnet 5.5")
}

// MARK: which parts are drawn

private func parts(_ shows: FooterShows, time: Bool = true, over: Bool = false, pinned: Bool = false, copied: Bool = false) -> MessageFooterParts {
    messageFooterParts(shows: shows, showsTime: time, pointerOver: over, pinned: pinned, copied: copied)
}

@Test func theLineIsInViewOrItIsNotAndNothingOfItShowsAlone() {
    let whole: MessageFooterParts = [.buttons, .time, .details]
    #expect(parts(.hover) == [] && parts(.last) == [] && parts(.always) == whole)
    // the last answer keeps its line in view with Last answer, and only then
    #expect(parts(.last, pinned: true) == whole && parts(.hover, pinned: true) == [])
}

@Test func thePointerOrTheCopyTickBringsTheWholeLine() {
    for shows in FooterShows.allCases {
        #expect(parts(shows, over: true) == [.buttons, .time, .details])
        #expect(parts(shows, copied: true) == [.buttons, .time, .details])
    }
}

@Test func theTimeIsAPartThatIsOnOrOffAndIsNeverInViewWithoutTheRest() {
    for shows in FooterShows.allCases {
        #expect(parts(shows, time: false, over: true) == [.buttons, .details])
        // a setting that is off takes nothing away from a line that is not in view
        #expect(parts(shows, time: true) == (shows == .always ? [.buttons, .time, .details] : []))
    }
    #expect(parts(.always, time: false) == [.buttons, .details])
}

@Test func theLineOfATurnWithNoAnswerIsItsDetailsAlone() {
    #expect(MessageFooterParts.line == [.details] && MessageFooterParts.line.contains(.buttons) == false)
}

@Test func aCountOfTokensIsWrittenTheSameEverywhere() {
    let counts = [0, 85, 999, 1_000, 2_104, 234_712, 1_250_000, 1_840_000, 3_200_000_000]
    _ = String(format: "%.1f", locale: .current, 2.1)
    #expect(counts.map { tokenCount($0, bundle: english.bundle, locale: english.locale) } == ["0", "85", "999", "1K", "2.1K", "234.7K", "1.3M", "1.8M", "3.2B"])
    #expect(counts.map { tokenCount($0, bundle: spanish.bundle, locale: spanish.locale) } == ["0", "85", "999", "1K", "2,1K", "234,7K", "1,3M", "1,8M", "3,2B"])
}
