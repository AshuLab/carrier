#if os(macOS) // macOS only: the Mac's side of the icons, `NSImage` (the iPhone's is the `+iOS` file)
import AppKit

extension ProviderMark {
    /// The icon in the file at `url` as a template, nil when it cannot be read.
    static func templateImage(at url: URL) -> NSImage? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        image.isTemplate = true
        return image
    }

    /// Where the middle of `image`'s drawing is, as a fraction of its box from the top left; nil when nothing is drawn, or it is drawn all over the box.
    static func inkCenter(of image: NSImage) -> CGPoint? {
        let side = 96
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        var low = (x: side, y: side), high = (x: -1, y: -1)
        for y in 0..<side {
            for x in 0..<side where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 {
                low = (min(low.x, x), min(low.y, y))
                high = (max(high.x, x), max(high.y, y))
            }
        }
        // nothing drawn, or drawn all over the box: leave it where it is
        return high.x >= low.x ? CGPoint(x: Double(low.x + high.x + 1) / 2 / Double(side), y: Double(low.y + high.y + 1) / 2 / Double(side)) : nil
    }
}
#endif
