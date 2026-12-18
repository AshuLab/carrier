#if os(macOS)
import CarrierCore
import CoreGraphics
import Testing
@testable import CarrierUI

// The header's items are the same distance from its left, right and top, and the 36 pt capsules in its 52 pt row leave the same above and below: 8 all round.
@Test func theHeadersCapsulesLeaveTheSameMarginOnEverySide() {
    #expect((HeaderMetrics.height - ToolbarPillButton.toolbarHeight) / 2 == HeaderMetrics.edge)
    #expect(HeaderMetrics.edge == CGFloat(LayoutMetrics.gap))
}

// A capsule 8 pt in from the card's top-left corner never enters the corner square (the card's 12 pt radius), so it stays inside the card's rounded corner.
@Test func aCapsuleAnEdgeInFromTheCardsCornerStaysOutOfTheRoundedCornerSquare() {
    let radius = ToolbarPillButton.toolbarHeight / 2
    let centre = HeaderMetrics.edge + radius
    // the nearest the capsule's end comes to the corner is its centre's distance minus its radius; it is past the corner square's diagonal (12 * sqrt 2) when it is more than that
    let nearest = (centre * centre * 2).squareRoot() - radius
    #expect(nearest > CGFloat(LayoutMetrics.radius) * 2.0.squareRoot())
}
#endif
