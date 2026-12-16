import CarrierCore
import CoreGraphics
import Foundation
import Testing
@testable import Carrier

// The SVG drawing `CarrierCore` cannot do itself (ImageIO does not decode SVG): AppKit draws it, scaled to fit.

struct AppKitSVGRasteriserTests {
    private let svg = Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="400" height="200" viewBox="0 0 400 200"><rect width="400" height="200" fill="green"/></svg>"#.utf8)

    @Test func anSvgIsDrawnToFitTheLongestSide() throws {
        let image = try AppKitSVGRasteriser().rasterise(svg: svg, pixelSize: 64)
        #expect(image.width == 64 && image.height == 32)
    }

    @Test func bytesThatAreNotAnImageAreUnreadable() {
        #expect(throws: ProjectIconStoreError.unreadableImage) { try AppKitSVGRasteriser().rasterise(svg: Data("<html></html>".utf8), pixelSize: 64) }
    }
}
