#if os(macOS)
import AppKit
import Testing

@testable import CarrierUI

/// macOS keeps an SVG of an activity's view as a filled box, so what the activity is given has to be a bitmap of the mark with its background clear.
@MainActor @Suite struct FleetActivityMarkTests {
    @Test func theMarkIsABitmapWithAClearBackground() throws {
        let image = FleetActivityMark.drawn
        let drawn = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(image.representations.allSatisfy { $0 is NSBitmapImageRep || $0.className.contains("CGImage") })
        let pixels = NSBitmapImageRep(cgImage: drawn)
        // the drawing leaves the top left corner empty and fills the top right one's start of the wing
        #expect(pixels.colorAt(x: 1, y: 1)?.alphaComponent == 0)
        #expect(pixels.colorAt(x: pixels.pixelsWide / 2, y: pixels.pixelsHigh / 6)?.alphaComponent == 1)
    }
}
#endif
