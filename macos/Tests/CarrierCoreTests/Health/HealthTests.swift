import Testing
@testable import CarrierCore

// The moments the app asks the host for the health.

@Test func openUsesTheHostsKeptAnswerAndTheOtherMomentsAskForAFreshOne() {
    #expect(HealthMoment.open.refreshes == false)
    #expect(HealthMoment.active.refreshes && HealthMoment.refresh.refreshes)
}

@Test func onlyMissingAndSignedOutBlock() {
    #expect([ToolState.ready, .missing, .signedOut, .unknown].filter(\.blocks) == [.missing, .signedOut])
}

@Test func showingSettingsRunsTheDoctorOnlyWhenTheWindowWasClosed() {
    #expect(shouldRunSettingsDoctor(windowShown: false))
    // another page asked of a window already open is not a new opening
    #expect(shouldRunSettingsDoctor(windowShown: true) == false)
}
