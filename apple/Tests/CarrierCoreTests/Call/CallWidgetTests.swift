import CoreGraphics
import Foundation
import Testing
@testable import CarrierCore

@Suite struct CallWidgetTests {
    private let area = CGRect(x: 100, y: 50, width: 1000, height: 800)

    @Test func theControlStaysInItsCornerAsItGrows() {
        for size in [CGSize(width: 236, height: 40), CGSize(width: 340, height: 160)] {
            #expect(callWidgetOrigin(size: size, in: area, position: .bottomLeft) == CGPoint(x: 124, y: 74))
            #expect(callWidgetOrigin(size: size, in: area, position: .bottomRight) == CGPoint(x: 1076 - size.width, y: 74))
            #expect(callWidgetOrigin(size: size, in: area, position: .topRight) == CGPoint(x: 1076 - size.width, y: 826 - size.height))
            #expect(callWidgetOrigin(size: size, in: area, position: .topLeft) == CGPoint(x: 124, y: 826 - size.height))
        }
    }

    @Test func whereItWasDraggedWinsOverTheCorner() {
        let frame = CGRect(x: 500, y: 300, width: 236, height: 40)
        let origin = callWidgetOrigin(size: frame.size, in: area, position: .topLeft, spot: DictationWidgetSpot(frame: frame, in: area))
        #expect(abs(origin.x - 500) < 0.001 && abs(origin.y - 300) < 0.001)
    }

    @Test func theIconSaysHowLongTheCallIsAndThatItAsks() {
        #expect(CallIcon.time(84) == "1:24" && CallIcon.time(3725) == "1:02:05")
        var icon = IconState()
        icon.call = CallIcon()
        #expect(icon.parts.dot == false)
        icon.call = CallIcon(asks: true)
        #expect(icon.parts.dot)
    }
}
