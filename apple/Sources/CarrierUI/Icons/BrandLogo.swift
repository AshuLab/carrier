#if os(macOS) // macOS only: its mark is an `NSImage` the sidebar draws; the phone has no sidebar logo
import CarrierCore
import SwiftUI

/// The logo in the sidebar's top row (the header's height, `HeaderMetrics.height`): the mark alone, at the row's left, where the sidebar's button leaves off. A one-colour template that takes the text's colour in light
/// and in dark. A dev build ("Carrier Dev") draws it in the pink of its Dock icon and puts a DEV MODE badge after it, so it is told from the installed one at a glance.
public struct BrandLogo: View {

    public init() {}
    public static let height: CGFloat = 18
    /// The mark as a template image, for a piece or a view that draws it at a place of its own (`ServerBlock`'s tile, the Server page's row).
    @MainActor public static var mark: NSImage = {
        let image = brandMarkURL().flatMap { NSImage(contentsOf: $0) } ?? NSImage()
        image.isTemplate = true
        return image
    }()

    /// The mark as a template image `side` points wide, for a menu item or a label that takes an image (`SelectMenu`'s icons).
    @MainActor public static func markImage(side: CGFloat) -> NSImage {
        let image = (mark.copy() as? NSImage) ?? NSImage()
        let ratio = image.size.width > 0 ? image.size.height / image.size.width : 1
        image.size = NSSize(width: side, height: side * ratio)
        image.isTemplate = true
        return image
    }

    /// The pink of the dev app's Dock icon (`AppIconDev.icon`).
    private static let devPink = Color(.displayP3, red: 0.96921, green: 0.15760, blue: 0.85935)
    /// The same pink as numbers for the badge, which works out how it reads (sRGB, so a little off the P3 one).
    private static let devPinkRGBA = RGBA(red: 0.97, green: 0.16, blue: 0.86)

    public var body: some View {
        let image = Self.mark
        let mark = Image(nsImage: image).renderingMode(.template).resizable()
            .frame(width: Self.width(of: image), height: Self.height).foregroundStyle(isDevBuild ? Self.devPink : .primary)
        Group {
            if isDevBuild {
                // the badge goes when the sidebar is too narrow for both: the pink mark still says it
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Tokens.Space.s8) { mark; badge }
                    mark
                }
            } else {
                mark
            }
        }
        .frame(height: HeaderMetrics.height)
        .accessibilityElement(children: .ignore).accessibilityLabel(isDevBuild ? Copy.pieceBrandDevelopment() : Copy.appName())
    }

    private var badge: some View {
        Badge(tone: .color(Self.devPinkRGBA), size: .small) { Text(Copy.pieceDevMode()).fontWeight(.bold).tracking(0.8).lineLimit(1) }
    }

    /// The width at the logo's height, from the proportions of its own drawing, so a new export needs no change here.
    private static func width(of image: NSImage) -> CGFloat {
        image.size.height > 0 ? height * image.size.width / image.size.height : 0
    }
}
#endif
