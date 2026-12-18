#if os(iOS)
import CarrierCore
import CoreText
import SwiftUI
import UIKit

/// The iPhone's side of the text: its fonts are `UIFont`, with the same calls and the same values as the Mac's `NSFont`.
extension MonospaceStyle {
    /// The monospaced families installed on this device, by name.
    public static let installedFamilies: [String] = UIFont.familyNames.filter { family in
        UIFont.fontNames(forFamilyName: family).first.flatMap { UIFont(name: $0, size: 12) }?.fontDescriptor.symbolicTraits.contains(.traitMonoSpace) == true
    }
}

extension MonospaceSettings {
    /// The chosen font at `base` points (a size over the default 12), scaled by the person's text size and the phone's.
    public func font(_ base: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        let points = TextSize.shared.scale.dynamicSize(base * size / Self.defaultSize)
        let own = family == Self.systemFamily ? nil : UIFont(
            descriptor: UIFontDescriptor(fontAttributes: [.family: family, .traits: [UIFontDescriptor.TraitKey.weight: weight.rawValue]]),
            size: points
        )
        let font = own ?? .monospacedSystemFont(ofSize: points, weight: weight)
        let ligature = ligatures ? kCommonLigaturesOnSelector : kCommonLigaturesOffSelector
        var features: [[UIFontDescriptor.FeatureKey: Int]] = [[.type: kLigaturesType, .selector: ligature]]
        // coding fonts such as Fira Code join through contextual alternates, not common ligatures
        if ligatures == false { features.append([.type: kContextualAlternatesType, .selector: kContextualAlternatesOffSelector]) }
        return UIFont(descriptor: font.fontDescriptor.addingAttributes([.featureSettings: features]), size: points)
    }
}

extension TypeScale {
    /// `size(base)` after the phone's own text size (Settings > Display > Text Size, its Dynamic Type) scaled `base`: the `.body` curve, whatever the point size, so one setting moves every token alike.
    /// `category` is the phone's by default; a test passes one.
    func dynamicSize(_ base: CGFloat, category: UIContentSizeCategory? = nil) -> CGFloat {
        let traits = category.map { UITraitCollection(preferredContentSizeCategory: $0) }
        return size(UIFontMetrics(forTextStyle: .body).scaledValue(for: base, compatibleWith: traits))
    }
}

extension UIFont {
    /// The font of code and output at `base` points, as the monospace settings and the text size make it.
    public static func code(_ base: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        MonospaceStyle.shared.settings.font(base, weight: weight)
    }

    /// The system font of a message at `points` (monospaced for inline code), the chat's own size.
    public static func chat(_ points: CGFloat, mono: Bool = false, weight: UIFont.Weight = .regular) -> UIFont {
        mono ? .monospacedSystemFont(ofSize: points, weight: weight) : .systemFont(ofSize: points, weight: weight)
    }

    /// The system font at `base` points scaled by the person's text size and the phone's.
    public static func scaled(_ base: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        .systemFont(ofSize: TextSize.shared.scale.dynamicSize(base), weight: weight)
    }

    /// The monospaced system font at `base` points scaled by the person's text size and the phone's.
    public static func scaledMono(_ base: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        .monospacedSystemFont(ofSize: TextSize.shared.scale.dynamicSize(base), weight: weight)
    }
}

private struct CodeFont: ViewModifier {
    let base: CGFloat
    let weight: UIFont.Weight
    // read so that the view is drawn again when the phone's text size changes: `font(_:)` asks the system for it
    @Environment(\.dynamicTypeSize) private var dynamicType

    func body(content: Content) -> some View {
        let _ = dynamicType
        let mono = MonospaceStyle.shared.settings
        let font = mono.font(base, weight: weight)
        content.font(Font(font)).lineSpacing(mono.lineHeight.extraSpacing(forSize: font.pointSize))
    }
}

extension View {
    /// The font and line height of code and output at `base` points: the monospace settings, then the text size. A view that reads it
    /// is drawn again when either changes.
    public func codeFont(_ base: CGFloat, weight: UIFont.Weight = .regular) -> some View { modifier(CodeFont(base: base, weight: weight)) }
}
#endif
