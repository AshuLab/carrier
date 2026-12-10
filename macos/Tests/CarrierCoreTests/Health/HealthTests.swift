import Testing
@testable import CarrierCore

// The moments the app asks the host for the health.

@Test func openUsesTheHostsKeptAnswerAndTheOtherMomentsAskForAFreshOne() {
    #expect(HealthMoment.open.refreshes == false)
    #expect(HealthMoment.active.refreshes)
}

@Test func onlyMissingAndSignedOutBlock() {
    #expect([ToolState.ready, .missing, .signedOut, .unknown].filter(\.blocks) == [.missing, .signedOut])
}
