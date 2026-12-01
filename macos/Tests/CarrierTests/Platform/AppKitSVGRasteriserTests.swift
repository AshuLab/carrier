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

    @Test func theTerminalStoreTakesAnSvgThroughIt() throws {
        let folder = NSTemporaryDirectory() + "carrier-svg-\(UUID().uuidString)"
        let input = URL(fileURLWithPath: folder + "-in.svg")
        try svg.write(to: input)
        defer { try? FileManager.default.removeItem(atPath: folder); try? FileManager.default.removeItem(at: input) }
        let store = ProjectIconStore.terminalIcons(folder: folder, svg: AppKitSVGRasteriser())
        let name = try store.save(from: input)
        #expect(name.hasSuffix(".png") && store.existingURL(for: name) != nil)
    }
}
