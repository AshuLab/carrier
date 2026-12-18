#if os(iOS)
import CarrierCore
import SwiftUI
import UIKit

/// The iPhone's side of the icons: `UIImage` does not read SVG data, so `SVGImage` draws the bundled files.
public typealias PlatformImage = UIImage

extension Image {
    /// An image of the platform's own kind, the same call on both.
    public init(platform image: PlatformImage) { self.init(uiImage: image) }
}

/// The image of an icon in a set at a weight: the SVG with its stroke rewritten, as a template image so it takes the color of its text. Kept by set, icon and weight.
@MainActor public enum IconImages {
    private static var cache: [String: UIImage] = [:]

    /// nil for an SF Symbol, which `Glyph` draws as text.
    public static func image(_ icon: AppIcon, set: IconSet, weight: Double) -> UIImage? {
        let asset = iconAsset(icon, in: set)
        guard case .svg(_, _, let fill) = asset else { return nil }
        let weight = IconWeight.clamped(weight)
        let key = "\(set.rawValue)/\(icon.rawValue)@\(weight)"
        if let known = cache[key] { return known }
        let image = asset.url
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            .flatMap { SVGImage.image(IconWeight.svg($0, weight: weight, fill: fill)) } ?? UIImage()
        let template = image.withRenderingMode(.alwaysTemplate)
        cache[key] = template
        return template
    }
}
#endif
