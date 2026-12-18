#if os(macOS) // macOS only: the Mac's side of the theme, `NSColor` and `NSFont` (the iPhone's is the `+iOS` file)
import AppKit
import CarrierCore
import SwiftUI

/// The Mac's side of `PieceTheme`: the accent of System Settings, and the icons as images.
extension PieceTheme {
    /// The accent the person chose in the Mac's System Settings, as it is in `scheme`.
    static func systemAccent(_ scheme: ThemeScheme) -> RGBA {
        var system = RGBA(hex: scheme == .dark ? Tokens.Accent.system.dark : Tokens.Accent.system.light)
        NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            if let color = NSColor.controlAccentColor.usingColorSpace(.sRGB) {
                system = RGBA(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
            }
        }
        return system
    }
}

extension IconImages {
    /// For the AppKit that draws an icon itself (an attachment, a layer): the icon in the set and at the weight now, with `bold` as `Glyph` has it. An SF
    /// Symbol comes at `pointSize` and the weight as the weight of its font, as `Glyph` draws it.
    public static func image(_ icon: AppIcon, bold: Bool = false, pointSize: CGFloat = 24) -> NSImage {
        let style = IconAppearance.shared
        return image(icon, set: style.set, weight: style.weight, bold: bold, pointSize: pointSize)
    }
}

extension Image {
    /// An icon of the interface to put inside a `Text` (`Text("\(Image(inline: .gitBranch)) main")`), where a view cannot go: sized in points to the text, in
    /// the set and weight now, and a template, so it takes the color of the text.
    @MainActor public init(inline icon: AppIcon, size: CGFloat = 11) {
        let style = IconAppearance.shared
        self.init(nsImage: IconImages.inline(icon, side: TextSize.shared.scale.size(size), set: style.set, weight: style.weight))
    }
}
#endif
