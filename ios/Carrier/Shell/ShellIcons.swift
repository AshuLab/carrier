import CarrierCore
import CarrierUI
import SwiftUI

/// The icons the shell hands to the system's bars, which take images and not views.
@MainActor struct ShellIcons {
    let theme: PieceTheme

    /// An icon of the person's set at the size the system's bar draws its symbols.
    func tab(_ tab: PhoneTab) -> Image { Image(uiImage: art(tab.icon, side: 26)) }

    /// The round button's icon: a plus, or beside Remote Hosts a server with a plus at its corner. The system colors it.
    func action(adding: Bool) -> Image {
        guard adding else { return Image(uiImage: art(.plus, side: 26, bold: true)) }
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: 26, height: 26)).image { _ in
            art(.server, side: 22).draw(at: .zero)
            art(.plus, side: 12, bold: true).draw(at: CGPoint(x: 14, y: 14))
        }
        return Image(uiImage: drawn.withRenderingMode(.alwaysTemplate))
    }

    private func art(_ icon: AppIcon, side: CGFloat, bold: Bool = false) -> UIImage {
        let source = IconImages.image(icon, set: theme.iconSet, weight: theme.iconWeight, bold: bold, pointSize: side)
        let size = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: size).image { _ in source.draw(in: CGRect(origin: .zero, size: size)) }.withRenderingMode(.alwaysTemplate)
    }
}
