import Foundation
import Testing
@testable import CarrierCore

@Test func aCardThatWaitsForThePersonShowsItsMarkOverWhatTheCallerSaysItDoes() {
    #expect(FoldLive(waiting: true).lead(.thinking) == .waiting)
    #expect(FoldLive().lead(.thinking) == .thinking)
    #expect(FoldLive().lead(.running) == .running)
}

@Test func theTurnsTimeIsShownBesideACallsOnlyWhileItIsLonger() {
    let during = FoldTime.running(since: 9_000, turnSince: 4_000)
    guard case .live(let read) = during else { Issue.record("a running time is live"); return }
    #expect(read(10_000) == LiveTimer(primaryMs: 1_000, turnMs: 6_000, slow: false))
    // the turn began with the call: its time is the call's, and nothing is shown twice
    guard case .live(let same) = FoldTime.running(since: 4_000, turnSince: 4_000) else { return }
    #expect(same(10_000) == LiveTimer(primaryMs: 6_000, turnMs: nil, slow: false))
}

@Test func withNoCallTheTurnsTimeStandsAlone() {
    guard case .live(let read) = FoldTime.running(since: nil, turnSince: 1_000) else { return }
    #expect(read(46_000) == LiveTimer(primaryMs: 45_000, turnMs: nil, slow: false))
}

@Test func aCallIsSlowOnlyPastTheLimitAndExactlyTheLimitIsNot() {
    guard case .live(let read) = FoldTime.running(since: 0, turnSince: 0, slowAfterMs: 30_000) else { return }
    #expect(read(30_000).slow == false)
    #expect(read(30_001).slow)
    guard case .live(let never) = FoldTime.running(since: 0, turnSince: 0) else { return }
    #expect(never(99_000).slow == false)
}

@Test func aTimeNeverRunsBackwards() {
    guard case .live(let read) = FoldTime.running(since: 5_000, turnSince: 5_000) else { return }
    #expect(read(1_000) == LiveTimer(primaryMs: 0, turnMs: nil, slow: false))
}

@Test func aRunThatEndsWithNoStatusLeavesATickThatGivesItsPlaceBack() {
    let ended = FoldFinish.lead(wasLive: true, status: .none, erred: false)
    #expect(ended.shown == .done && ended.fades)
}

@Test func aRunThatFailedLeavesAMarkThatStays() {
    let ended = FoldFinish.lead(wasLive: true, status: .none, erred: true)
    #expect(ended.shown == .failed && ended.fades == false)
}

@Test func aCardThatNeverRanLeavesNothingAndAStatusOfItsOwnStays() {
    #expect(FoldFinish.lead(wasLive: false, status: .none, erred: false).shown == .none)
    #expect(FoldFinish.lead(wasLive: true, status: .stopped, erred: false).shown == .stopped)
    #expect(FoldFinish.lead(wasLive: false, status: .done, erred: false) == (.done, false))
}
