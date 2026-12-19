#if os(iOS)
import CarrierCore
import SwiftUI
import UIKit

/// The mark of Carrier on the iPhone, a one-colour template that takes the color of its text: what the Mac's `BrandLogo.mark` is, drawn by `SVGImage`. Nothing at all when the file is missing.
public struct BrandMark: View {
    public init() {}

    /// The mark as an image, read once.
    static let image: UIImage? = brandMarkURL()
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        .flatMap { SVGImage.image($0) }?
        .withRenderingMode(.alwaysTemplate)

    public var body: some View {
        if let image = Self.image {
            Image(uiImage: image).renderingMode(.template).resizable().scaledToFit().accessibilityHidden(true)
        }
    }
}
#endif
