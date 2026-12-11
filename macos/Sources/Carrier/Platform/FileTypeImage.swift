import AppKit
import CarrierCore
import CarrierUI

/// The icon of a file name as an image, in the set of file icons the person chose: for what AppKit draws itself (`FileIconView` is the same for a view).
@MainActor enum FileTypeImage {
    static func image(_ path: String) -> NSImage? {
        switch fileIcon(path, in: IconAppearance.shared.fileSet) {
        case .bundled(_, let url): FileIconImages.image(url)
        case .symbol(let name): IconImages.image(name).tinted(.secondaryLabelColor)
        }
    }
}
