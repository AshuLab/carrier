import CarrierCore
import Foundation
import Testing

@testable import Carrier

// Only what starts nothing: the shared controller's own start would spawn the real Carrier.

@MainActor @Test func aRunningEngineHeardLeavesNoFailedStartBehind() throws {
    let start = StartController.shared
    start.showForFixture("failed")
    start.heard(.stopped)
    #expect(start.failure != nil)
    start.heard(.running(try decodeSnapshot(Data(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot.json")))))
    #expect(start.failure == nil)
}
