@testable import CarrierCore
import Foundation
import Testing

@Suite struct OnboardingGateTests {
    private func launch(completed: Bool = false, started: Bool = false, usedBefore: Bool, forced: Bool = false, scripted: Bool = false) -> OnboardingLaunch {
        onboardingLaunch(completed: completed, started: started, usedBefore: usedBefore, forced: forced, scripted: scripted)
    }

    @Test func aCleanInstallSeesTheFlow() {
        #expect(launch(usedBefore: false) == .show)
    }

    @Test func aCleanInstallThatQuitMidFlowSeesItAgain() {
        // its first launch saved the setup, so it now looks used; it started the flow and never finished it
        #expect(launch(started: true, usedBefore: true) == .show)
    }

    @Test func anExistingInstallThatNeverStartedItIsMarkedAndSeesNothing() {
        #expect(launch(usedBefore: true) == .markSeen)
    }

    @Test func aPersonWhoFinishedItDoesNotSeeItAgain() {
        for started in [false, true] {
            for usedBefore in [false, true] { #expect(launch(completed: true, started: started, usedBefore: usedBefore) == .skip) }
        }
    }

    @Test func aScriptedRunTreatsItAsSeenAndWritesNothing() {
        for started in [false, true] {
            for usedBefore in [false, true] { #expect(launch(started: started, usedBefore: usedBefore, scripted: true) == .skip) }
        }
    }

    @Test func theFlagShowsItWhateverElseIsTrue() {
        for completed in [false, true] {
            for started in [false, true] {
                for usedBefore in [false, true] {
                    for scripted in [false, true] { #expect(launch(completed: completed, started: started, usedBefore: usedBefore, forced: true, scripted: scripted) == .show) }
                }
            }
        }
    }

    @Test func theSetupASavedFirstLaunchLeavesMeansItWasUsed() {
        #expect(onboardingUsedBefore(savedSetup: nil) == false)
        #expect(onboardingUsedBefore(savedSetup: SetupSettings()))
        #expect(onboardingUsedBefore(savedSetup: SetupSettings(node: "/opt/homebrew/bin/node", path: "/usr/bin")))
    }

    @Test func theSignalIsTheSetupStoreOfTheAppWithAnEmptyAndAFilledDefaults() throws {
        let name = "OnboardingGateTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SetupStore(defaults: defaults)
        #expect(onboardingUsedBefore(savedSetup: store.load()) == false)
        // what the app's first launch saves, even when the shell found nothing
        store.save(SetupSettings())
        #expect(onboardingUsedBefore(savedSetup: store.load()))
    }
}
