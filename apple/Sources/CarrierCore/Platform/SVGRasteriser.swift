import CoreGraphics
import Foundation

/// Draws an SVG into pixels. ImageIO does not decode SVG, so what can is the machine's: `Carrier/Platform` implements it with AppKit.
public protocol SVGRasteriser: Sendable {
    /// `svg` drawn to fit `pixelSize` on its longest side, or `ProjectIconStoreError.unreadableImage` when it has no size or does not draw.
    func rasterise(svg: Data, pixelSize: Int) throws -> CGImage
}
