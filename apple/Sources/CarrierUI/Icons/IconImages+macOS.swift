#if os(macOS) // macOS only: the Mac's side of the icons, `NSImage` (the iPhone's is the `+iOS` file)
import AppKit
import CarrierCore
import SwiftUI

/// The Mac's side of the icons: `NSImage` reads the bundled SVGs itself.
public typealias PlatformImage = NSImage

extension Image {
    /// An image of the platform's own kind, the same call on both.
    public init(platform image: PlatformImage) { self.init(nsImage: image) }
}

extension PlatformImage {
    /// What a drawing says of itself to VoiceOver, if it was given a description.
    var accessibleName: String? { accessibilityDescription }
}

/// The image of an icon in a set at a weight: the SVG with its stroke rewritten, as a template image so it takes the color of its text. Kept by set, icon and weight.
@MainActor public enum IconImages {
    private static var cache: [String: NSImage] = [:]

    /// nil for an SF Symbol, which `Glyph` draws as text.
    public static func image(_ icon: AppIcon, set: IconSet, weight: Double) -> NSImage? {
        let asset = iconAsset(icon, in: set)
        guard case .svg(_, _, let fill) = asset else { return nil }
        let weight = IconWeight.clamped(weight)
        let key = "\(set.rawValue)/\(icon.rawValue)@\(weight)"
        if let known = cache[key] { return known }
        let image = asset.url
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            .flatMap { NSImage(data: Data(IconWeight.svg($0, weight: weight, fill: fill).utf8)) } ?? NSImage()
        image.isTemplate = true
        cache[key] = image
        return image
    }

    /// The same in the set and weight it is given: what a test, or a caller that holds the appearance itself, asks for.
    public static func image(_ icon: AppIcon, set: IconSet, weight: Double, bold: Bool, pointSize: CGFloat = 24) -> NSImage {
        let weight = weight + (bold ? 0.75 : 0)
        if let image = image(icon, set: set, weight: weight) { return image }
        guard let symbol = NSImage(systemSymbolName: icon.systemSymbolName, accessibilityDescription: nil) else { return NSImage() }
        let configured = symbol.withSymbolConfiguration(.init(pointSize: pointSize * 0.9, weight: NSFont.Weight(strokeWeight: weight))) ?? symbol
        configured.isTemplate = true
        return configured
    }

    /// The image of an icon in a `Text`, `side` points square: an SVG is made that size, and a symbol, which comes at its own proportions, at that point size.
    public static func inline(_ icon: AppIcon, side: CGFloat, set: IconSet, weight: Double) -> NSImage {
        let image = self.image(icon, set: set, weight: weight, bold: false, pointSize: side)
        let own = (image.copy() as? NSImage) ?? image
        if case .svg = iconAsset(icon, in: set) { own.size = NSSize(width: side, height: side) }
        own.isTemplate = true
        return own
    }
}

extension NSImage {
    /// A template image drawn in `color` and fitted in `size` without stretching it: a text attachment or a layer gets no tint from the system.
    public func tinted(_ color: NSColor, size: NSSize = NSSize(width: 24, height: 24)) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            let ratio = min(rect.width / max(self.size.width, 1), rect.height / max(self.size.height, 1))
            let fit = NSSize(width: self.size.width * ratio, height: self.size.height * ratio)
            let target = NSRect(x: rect.midX - fit.width / 2, y: rect.midY - fit.height / 2, width: fit.width, height: fit.height)
            self.draw(in: target)
            color.set()
            target.fill(using: .sourceAtop)
            return true
        }
    }
}

extension NSFont.Weight {
    public init(strokeWeight weight: Double) {
        self = [NSFont.Weight.thin, .light, .regular, .medium, .semibold, .bold, .heavy][IconWeight.symbolStep(weight)]
    }
}
#endif
