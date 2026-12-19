import Foundation
import Testing
@testable import CarrierCore

@Test func aCardThatWaitsForThePersonShowsItsMarkOverWhatTheCallerSaysItDoes() {
    #expect(FoldLive(waiting: true).lead(.thinking) == .waiting)
    #expect(FoldLive().lead(.thinking) == .thinking)
    #expect(FoldLive().lead(.running) == .running)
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
