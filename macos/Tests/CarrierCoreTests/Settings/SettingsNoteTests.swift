import Foundation
import Testing
@testable import CarrierCore

private func running() throws -> ConnectionState {
    let fixtures = testPaths().fixtures
    return .running(try decodeSnapshot(Data(contentsOf: fixtures.appendingPathComponent("snapshot.json"))))
}

@Test func anEngineThatIsNotKnownYetOrCannotBeReadIsNotSaidToBeStopped() {
    for state in [ConnectionState.incompatible(update: nil), nil] {
        #expect(settingsNote(state: state, canReload: true, outcome: .nobody, bundle: english.bundle, locale: english.locale) == "Fleet reads this repository when it starts")
    }
}

