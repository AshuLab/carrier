import CarrierCore
import SwiftUI

/// The mark of a provider, as the rest of the app draws it (its bundled icon in the text colour, its letter when it has none).
public struct ProviderMark: View {
    let name: String
    var size: CGFloat = 14

    public init(name: String, size: CGFloat = 14) { self.name = name; self.size = size }
    @MainActor private static var images: [String: PlatformImage] = [:]

    public var body: some View {
        if let image = Self.image(name) {
            let center = Self.inkCenter(name)
            Image(platform: image).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
                // an icon whose drawing sits off the middle of its box (Codex's is high and to the left) is moved so its ink is centred
                .offset(x: (0.5 - center.x) * size, y: (0.5 - center.y) * size)
        } else {
            Text(String(name.prefix(1)).uppercased()).scaledFont(size * 0.8, weight: .bold).frame(width: size, height: size)
        }
    }

    @MainActor private static var inkCenters: [String: CGPoint] = [:]

    /// Where the middle of the icon's drawing is, as a fraction of its box from the top left: (0.5, 0.5) when it is centred. Read once from a small render of the icon.
    @MainActor public static func inkCenter(_ harness: String) -> CGPoint {
        if let known = inkCenters[harness] { return known }
        let found = image(harness).flatMap(inkCenter(of:)) ?? CGPoint(x: 0.5, y: 0.5)
        inkCenters[harness] = found
        return found
    }

    /// The bundled icon of the provider `harness`, as a template, nil when it has none.
    @MainActor public static func image(_ harness: String) -> PlatformImage? {
        if let known = images[harness] { return known }
        guard let url = providerIconURL(harness), let image = templateImage(at: url) else { return nil }
        images[harness] = image
        return image
    }
}
