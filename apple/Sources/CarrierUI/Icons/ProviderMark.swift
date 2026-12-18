#if os(macOS)
import AppKit
import CarrierCore
import SwiftUI

/// The mark of a provider, as the rest of the app draws it (its bundled icon in the text colour, its letter when it has none).
public struct ProviderMark: View {
    let name: String
    var size: CGFloat = 14

    public init(name: String, size: CGFloat = 14) { self.name = name; self.size = size }
    @MainActor private static var images: [String: NSImage] = [:]

    public var body: some View {
        if let image = Self.image(name) {
            let center = Self.inkCenter(name)
            Image(nsImage: image).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
                // an icon whose drawing sits off the middle of its box (Codex's is high and to the left) is moved so its ink is centred
                .offset(x: (0.5 - center.x) * size, y: (0.5 - center.y) * size)
        } else {
            Text(String(name.prefix(1)).uppercased()).scaledFont(size * 0.8, weight: .bold).frame(width: size, height: size)
        }
    }

    @MainActor private static var inkCenters: [String: CGPoint] = [:]

    /// Where the middle of the icon's drawing is, as a fraction of its box from the top left: (0.5, 0.5) when it is centred. Read once from a small render of the icon.
    @MainActor static func inkCenter(_ harness: String) -> CGPoint {
        if let known = inkCenters[harness] { return known }
        let centred = CGPoint(x: 0.5, y: 0.5)
        guard let image = image(harness) else { return centred }
        let side = 96
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return centred }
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
        let found = high.x >= low.x ? CGPoint(x: Double(low.x + high.x + 1) / 2 / Double(side), y: Double(low.y + high.y + 1) / 2 / Double(side)) : centred
        inkCenters[harness] = found
        return found
    }

    /// The bundled icon of the provider `harness`, as a template, nil when it has none.
    @MainActor public static func image(_ harness: String) -> NSImage? {
        if let known = images[harness] { return known }
        guard let url = providerIconURL(harness), let image = NSImage(contentsOf: url) else { return nil }
        image.isTemplate = true
        images[harness] = image
        return image
    }
}
#endif
