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
