import CarrierCore
import ImageIO
import SwiftUI

struct AttachmentBadge<Content: View>: View {
    private let color: Color
    private let content: Content

    init(_ color: Color, @ViewBuilder content: () -> Content) {
        self.color = color
        self.content = content()
    }

    var body: some View {
        ZStack { content }
            .frame(width: PastedTextCard.tile, height: PastedTextCard.tile)
            .background(color)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.tile))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.tile).strokeBorder(.white.opacity(0.16), lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}

public func imageThumbnail(at path: String?, maxPixel: CGFloat) async -> CGImage? {
    guard let path else { return nil }
    return await Task.detached {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }.value
}
