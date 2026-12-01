import CarrierCore
import CarrierUI
import AppKit
import SwiftUI

/// A process's icon at `size`: a symbol, the mark of its AI provider (in the text colour) or the icon of its language or tool, which the bundle draws in its own colours.
struct TerminalProcessIcon: View {
    let process: TerminalProcess
    var size: CGFloat
    @MainActor private static var images: [URL: NSImage] = [:]

    var body: some View {
        switch process.mark {
        case .symbol(let icon): Glyph(icon, size: size).foregroundStyle(process.tint)
        case .provider(let name): ProviderMark(name: name, size: size + 1).foregroundStyle(.primary)
        case .file(let name):
            if case .bundled(_, let url) = fileIcon(name), let image = Self.image(url) {
                Image(nsImage: image).resizable().scaledToFit().frame(width: size + 1, height: size + 1)
            } else {
                Glyph(.terminal, size: size).foregroundStyle(.secondary)
            }
        }
    }

    @MainActor private static func image(_ url: URL) -> NSImage? {
        if let known = images[url] { return known }
        guard let image = NSImage(contentsOf: url) else { return nil }
        images[url] = image
        return image
    }
}
