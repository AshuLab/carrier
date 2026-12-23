import Testing

@testable import CarrierUI

@Test func theCardTakesSixtyPercentOfThePaneAndNeverMoreThan440() {
    #expect(cardHeight(in: 900) == 440)
    #expect(cardHeight(in: 500) == 300)
    #expect(cardHeight(in: 0) == 440)
}
