#if os(macOS) // macOS only: the file explorer stays on the Mac
import AppKit

/// The image of a bundled file icon, read once. One with a `_light` twin beside it draws the twin on a light background.
@MainActor public enum FileIconImages {
    private static var cache: [URL: NSImage] = [:]

    public static func image(_ url: URL) -> NSImage? {
        if let known = cache[url] { return known }
        guard let dark = NSImage(contentsOf: url) else { return nil }
        let twin = url.deletingPathExtension().lastPathComponent + "_light.svg"
        var image = dark
        if let light = NSImage(contentsOf: url.deletingLastPathComponent().appending(path: twin)) {
            image = NSImage(size: dark.size, flipped: false) { rect in
                let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                (isDark ? dark : light).draw(in: rect)
                return true
            }
        }
        cache[url] = image
        return image
    }
}
#endif
