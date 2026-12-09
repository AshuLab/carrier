import CarrierCore
import CarrierUI
import AppKit
import SwiftUI

/// A process's icon at `size`: a symbol, the mark of its AI provider (in the text colour) or the icon of its language or tool, which the bundle draws in its own colours.
struct TerminalProcessIcon: View {
    @Environment(\.pieceTheme) private var theme
    let process: TerminalProcess
    var size: CGFloat

    var body: some View {
        switch process.mark {
        case .symbol(let icon): Glyph(icon, size: size).foregroundStyle(process.tint)
        case .provider(let name): ProviderMark(name: name, size: size + 1).foregroundStyle(.primary)
        case .file(let name):
            if case .bundled(_, let url) = fileIcon(name, in: theme.fileIconSet), let image = FileIconImages.image(url) {
                Image(nsImage: image).resizable().scaledToFit().frame(width: size + 1, height: size + 1)
            } else {
                Glyph(.terminal, size: size).foregroundStyle(.secondary)
            }
        }
    }
}
