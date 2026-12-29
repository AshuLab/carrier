#if os(iOS)
import CarrierCore
import SwiftUI
import UIKit

/// The mark of Carrier on the iPhone, a one-colour template that takes the color of its text: what the Mac's `BrandLogo.mark` is, drawn by `SVGImage`. Nothing at all when the file is missing.
public struct BrandMark: View {
    public init() {}

    private static let svg = brandMarkURL().flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    /// The mark as an image, read once.
    public static let image: UIImage? = svg.flatMap { SVGImage.image($0) }?.withRenderingMode(.alwaysTemplate)

    /// The mark's four paths (wing, hull and two wakes), each an image of the whole drawing, so one over another is the mark: for a view that draws it big or moves its pieces.
    public static let pieces: [UIImage] = {
        guard let svg else { return [] }
        let parts = svg.components(separatedBy: "<path")
        // 768 pixels: sharp up to a 256 pt mark at 3x, where the icons' 192 are not
        return parts.dropFirst().compactMap { part in
            part.range(of: "/>").flatMap { SVGImage.image(parts[0] + "<path" + part[..<$0.upperBound] + "</svg>", pixels: 768)?.withRenderingMode(.alwaysTemplate) }
        }
    }()

    public var body: some View {
        if let image = Self.image {
            Image(uiImage: image).renderingMode(.template).resizable().scaledToFit().accessibilityHidden(true)
        }
    }
}
#endif
