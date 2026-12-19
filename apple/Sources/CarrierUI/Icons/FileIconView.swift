#if os(macOS) // macOS only: the file explorer stays on the Mac
import CarrierCore
import SwiftUI

/// The file's icon in the set the person chose: a bundled SVG, or the category's symbol. A path that ends in `/` is a folder.
public struct FileIconView: View {
    @Environment(\.pieceTheme) private var theme
    let path: String
    var size: CGFloat = 18

    public init(path: String, size: CGFloat = 18) { (self.path, self.size) = (path, size) }

    public var body: some View {
        switch fileIcon(path, in: theme.fileIconSet) {
        case .bundled(_, let url):
            if let image = FileIconImages.image(url) {
                Image(nsImage: image).resizable().scaledToFit().frame(width: size, height: size)
            }
        case .symbol(let name):
            Glyph(name, size: size - 3).foregroundStyle(.secondary)
        }
    }
}
#endif
