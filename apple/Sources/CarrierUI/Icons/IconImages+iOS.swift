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

extension PlatformImage {
    /// What a drawing says of itself to VoiceOver, if it was given a description.
    var accessibleName: String? { accessibilityLabel }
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

    /// The same in the set and weight it is given, for a caller that draws the image itself (a layer gets no tint from the system): an SF Symbol comes at `pointSize`.
    public static func image(_ icon: AppIcon, set: IconSet, weight: Double, bold: Bool, pointSize: CGFloat = 24) -> UIImage {
        let weight = weight + (bold ? 0.75 : 0)
        if let image = image(icon, set: set, weight: weight) { return image }
        let configuration = UIImage.SymbolConfiguration(pointSize: pointSize * 0.9, weight: UIImage.SymbolWeight(strokeWeight: weight))
        return UIImage(systemName: icon.systemSymbolName, withConfiguration: configuration)?.withRenderingMode(.alwaysTemplate) ?? UIImage()
    }
}

extension UIImage {
    /// A template image drawn in `color` and fitted in `size` without stretching it: a layer gets no tint from the system. The scale is 1, so `size` is pixels.
    public func tinted(_ color: UIColor, size: CGSize = CGSize(width: 24, height: 24)) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let ratio = min(size.width / max(self.size.width, 1), size.height / max(self.size.height, 1))
        let fit = CGSize(width: self.size.width * ratio, height: self.size.height * ratio)
        let target = CGRect(x: (size.width - fit.width) / 2, y: (size.height - fit.height) / 2, width: fit.width, height: fit.height)
        let source = withTintColor(color, renderingMode: .alwaysOriginal)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in source.draw(in: target) }
    }
}

extension UIImage.SymbolWeight {
    public init(strokeWeight weight: Double) {
        self = [UIImage.SymbolWeight.thin, .light, .regular, .medium, .semibold, .bold, .heavy][IconWeight.symbolStep(weight)]
    }
}
#endif
