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
    /// The chosen font at `base` points (a size over the default 12), scaled by the person's text size.
    public func font(_ base: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        let points = TextSize.shared.scale.size(base * size / Self.defaultSize)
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

extension UIFont {
    /// The font of code and output at `base` points, as the monospace settings and the text size make it.
    public static func code(_ base: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        MonospaceStyle.shared.settings.font(base, weight: weight)
    }

    /// The system font of a message at `points` (monospaced for inline code), the chat's own size.
    public static func chat(_ points: CGFloat, mono: Bool = false, weight: UIFont.Weight = .regular) -> UIFont {
        mono ? .monospacedSystemFont(ofSize: points, weight: weight) : .systemFont(ofSize: points, weight: weight)
    }

    /// The system font at `base` points scaled by the person's text size.
    public static func scaled(_ base: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        .systemFont(ofSize: TextSize.shared.scale.size(base), weight: weight)
    }

    /// The monospaced system font at `base` points scaled by the person's text size.
    public static func scaledMono(_ base: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        .monospacedSystemFont(ofSize: TextSize.shared.scale.size(base), weight: weight)
    }
}

private struct CodeFont: ViewModifier {
    let base: CGFloat
    let weight: UIFont.Weight

    func body(content: Content) -> some View {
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
