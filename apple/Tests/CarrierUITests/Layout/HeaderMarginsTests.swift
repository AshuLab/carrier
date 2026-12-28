import CarrierCore
import CoreGraphics
import Testing
@testable import CarrierUI

// The header's capsules are the same distance from its top, its bottom and its sides, and inside the rounded corner of the card it is the top of.
@Test func theHeadersCapsulesLeaveTheSameMarginOnEverySide() {
    #expect((HeaderMetrics.height - HeaderMetrics.itemHeight) / 2 == HeaderMetrics.edge)
    #expect(HeaderMetrics.itemHeight == CarrierButtonStyle.Size.regular.height)
    #expect(HeaderMetrics.edge + HeaderMetrics.itemHeight / 2 > CGFloat(LayoutMetrics.radius))
}
