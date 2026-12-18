#if os(macOS) // macOS only: the Mac's side of the theme, `NSColor` and `NSFont` (the iPhone's is the `+iOS` file)
import AppKit
import CarrierCore
import SwiftUI

/// The Mac's side of the text: its fonts are `NSFont`, and what only a Mac window has (the menu bar's fonts, its appearance) is here.
extension MonospaceStyle {
    /// The monospaced families installed on this Mac, by name.
    public static let installedFamilies: [String] = {
        let manager = NSFontManager.shared
        return manager.availableFontFamilies.filter { family in
            guard let traits = manager.availableMembers(ofFontFamily: family)?.first?[3] as? UInt else { return false }
            return NSFontTraitMask(rawValue: traits).contains(.fixedPitchFontMask)
        }
    }()
}

extension MonospaceSettings {
    /// The chosen font at `base` points (a size over the default 12), scaled by the person's text size.
    public func font(_ base: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        let points = TextSize.shared.scale.size(base * size / Self.defaultSize)
        let own = family == Self.systemFamily ? nil : NSFont(
            descriptor: NSFontDescriptor(fontAttributes: [.family: family, .traits: [NSFontDescriptor.TraitKey.weight: weight.rawValue]]),
            size: points
        )
        let font = own ?? .monospacedSystemFont(ofSize: points, weight: weight)
        let ligature = ligatures ? kCommonLigaturesOnSelector : kCommonLigaturesOffSelector
        var features: [[NSFontDescriptor.FeatureKey: Int]] = [[.typeIdentifier: kLigaturesType, .selectorIdentifier: ligature]]
        // coding fonts such as Fira Code join through contextual alternates, not common ligatures
        if ligatures == false { features.append([.typeIdentifier: kContextualAlternatesType, .selectorIdentifier: kContextualAlternatesOffSelector]) }
        return NSFont(descriptor: font.fontDescriptor.addingAttributes([.featureSettings: features]), size: points) ?? font
    }
}

extension NSFont {
    /// The font of code and output at `base` points, as the monospace settings and the text size make it.
    public static func code(_ base: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        MonospaceStyle.shared.settings.font(base, weight: weight)
    }
}

private struct CodeFont: ViewModifier {
    let base: CGFloat
    let weight: NSFont.Weight

    func body(content: Content) -> some View {
        let mono = MonospaceStyle.shared.settings
        let font = mono.font(base, weight: weight)
        content.font(Font(font)).lineSpacing(mono.lineHeight.extraSpacing(forSize: font.pointSize))
    }
}

extension View {
    /// The font and line height of code and output at `base` points: the monospace settings, then the text size. A view that reads it
    /// is drawn again when either changes.
    public func codeFont(_ base: CGFloat, weight: NSFont.Weight = .regular) -> some View { modifier(CodeFont(base: base, weight: weight)) }
}

extension NSFont {
    /// The system font of a message at `points` (monospaced for inline code), the chat's own size.
    public static func chat(_ points: CGFloat, mono: Bool = false, weight: NSFont.Weight = .regular) -> NSFont {
        mono ? .monospacedSystemFont(ofSize: points, weight: weight) : .systemFont(ofSize: points, weight: weight)
    }

    /// The system font at `base` points scaled by the person's text size.
    public static func scaled(_ base: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        .systemFont(ofSize: TextSize.shared.scale.size(base), weight: weight)
    }

    /// The monospaced system font at `base` points scaled by the person's text size.
    public static func scaledMono(_ base: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        .monospacedSystemFont(ofSize: TextSize.shared.scale.size(base), weight: weight)
    }

    // The menu bar and the menus are the system's chrome: the text size does not reach them.
    public static let statusItemDigits = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
    public static let menuTitle = NSFont.systemFont(ofSize: NSFont.menuFont(ofSize: 0).pointSize, weight: .semibold)
}

extension ColorSchemeChoice {
    /// What `NSApp.appearance` takes: nil follows the Mac.
    public var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// The color scheme chosen in Settings, on every window of the app: set now and again whenever the defaults change.
@MainActor public func followColorScheme() {
    func apply() {
        let appearance = AppPreferences().colorScheme.appearance
        if NSApp.appearance?.name != appearance?.name { NSApp.appearance = appearance }
    }
    apply()
    NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
        MainActor.assumeIsolated { apply() }
    }
}
#endif
