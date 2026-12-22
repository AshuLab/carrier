import CarrierCore
import CarrierUI
import SwiftUI

/// A host's icon as an image of `side` points, for a menu or a label that takes an image: the app's own icon in the set the person chose, or the Carrier mark.
@MainActor func hostIconImage(_ icon: HostIcon, side: CGFloat, theme: PieceTheme) -> Image {
    if let app = icon.appIcon {
        return Image(nsImage: IconImages.inline(app, side: side, set: theme.iconSet, weight: theme.iconWeight)).renderingMode(.template)
    }
    return Image(nsImage: BrandLogo.markImage(side: side)).renderingMode(.template)
}

/// A host's icon for a native menu (`ChoicePopUp`'s items): a menu does not tint the SVG icons of a set as a template, so they came out black on the dark menu while the mark came out
/// white. Each is drawn here in the label colour (resolved when the menu draws, so it follows light and dark), fitted in the same square so the mark and the others line up.
@MainActor func hostMenuIconImage(_ icon: HostIcon, side: CGFloat, theme: PieceTheme) -> Image {
    Image(nsImage: hostMenuIcon(icon, side: side, theme: theme))
}

/// The same as an `NSImage`, for an `NSMenu`'s item.
@MainActor func hostMenuIcon(_ icon: HostIcon, side: CGFloat, theme: PieceTheme) -> NSImage {
    let source = icon.appIcon.map { IconImages.inline($0, side: side, set: theme.iconSet, weight: theme.iconWeight) } ?? BrandLogo.markImage(side: side)
    return source.tinted(.labelColor, size: NSSize(width: side, height: side))
}
