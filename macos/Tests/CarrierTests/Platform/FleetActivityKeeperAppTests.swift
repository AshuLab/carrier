import Testing
@testable import Carrier
@testable import CarrierCore

@Suite struct FleetActivityKeeperAppTests {
    @Test func overAFixtureNoRealActivityStartsUnlessItIsAskedFor() {
        #expect(FleetActivityKeeper.showsRealActivity(["Carrier"]))
        #expect(FleetActivityKeeper.showsRealActivity(["Carrier", "--fixture"]) == false)
        #expect(FleetActivityKeeper.showsRealActivity(["Carrier", "--fixture", "--fixture-live-activity"]))
        #expect(FleetActivityKeeper.showsRealActivity(["Carrier", "--selftest", "log"]) == false)
        #expect(FleetActivityKeeper.showsRealActivity(["Carrier", "--fixture", "--fixture-live-activity", "--smoke-window"]) == false)
    }
}
