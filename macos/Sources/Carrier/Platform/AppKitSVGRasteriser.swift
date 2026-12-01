import AppKit
import CarrierCore
import CoreGraphics
import Foundation

/// SVG does not decode through ImageIO, so AppKit draws it: scaled to fit `pixelSize`, an image with no size is unreadable.
struct AppKitSVGRasteriser: SVGRasteriser {
    func rasterise(svg bytes: Data, pixelSize: Int) throws -> CGImage {
        guard let image = NSImage(data: bytes), image.size.width > 0, image.size.height > 0 else { throw ProjectIconStoreError.unreadableImage }
        let scale = Double(pixelSize) / Double(max(image.size.width, image.size.height))
        var rect = NSRect(x: 0, y: 0, width: max(1, (image.size.width * scale).rounded()), height: max(1, (image.size.height * scale).rounded()))
        guard let drawn = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { throw ProjectIconStoreError.unreadableImage }
        return drawn
    }
}
