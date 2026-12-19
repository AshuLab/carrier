import Foundation
import Testing

@testable import CarrierCore

@Suite struct TypeScaleTests {
    @Test func a_percent_outside_the_range_is_clamped() {
        #expect(TypeScale(percent: 50).percent == 90)
        #expect(TypeScale(percent: 200).percent == 130)
        var scale = TypeScale()
        scale.percent = 500
        #expect(scale.percent == 130)
    }
}
