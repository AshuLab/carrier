#if os(macOS) // macOS only: the Mac's side of the clipboard, `NSPasteboard` (the iPhone's is the `+iOS` file)
import AppKit

/// Puts `text` on the clipboard, for the person to paste.
@MainActor func copyToPasteboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}
#endif
