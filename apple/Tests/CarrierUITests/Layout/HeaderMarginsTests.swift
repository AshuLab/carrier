import CarrierCore
import CoreGraphics
import Testing
@testable import CarrierUI

// The fill of a header's button, round and only there under the pointer, stays inside the rounded corner of the card the header is the top of.
@Test func aButtonAtTheEndOfTheHeaderStaysInsideTheCardsRoundedCorner() {
    let radius = HeaderMetrics.itemHeight / 2, corner = CGFloat(LayoutMetrics.radius)
    let centre = CGPoint(x: HeaderMetrics.edge + radius, y: HeaderMetrics.height / 2)
    // from the centre of the corner's arc to the farthest point of the button, toward the corner
    let reach = radius - hypot(centre.x - corner, centre.y - corner)
    #expect(reach < corner - 4)
    #expect((HeaderMetrics.height - HeaderMetrics.itemHeight) / 2 >= 6)
}
