#if os(iOS)
import UIKit

/// Puts `text` on the clipboard, for the person to paste.
@MainActor func copyToPasteboard(_ text: String) {
    UIPasteboard.general.string = text
}
#endif
