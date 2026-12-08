import CoreGraphics
import Foundation
import ImageIO
import os

/// The picture chosen as the window's background, decoded, with the measure that keeps the text readable over it.
public struct BackgroundPicture: @unchecked Sendable {
    public let image: CGImage
    /// nil when the machine could not measure it (logged): the picture is then drawn with no least blur or veil.
    public let legibility: BackgroundLegibility?

    /// Only the last picture is kept: a copy has a name of its own, so a name never stands for another picture, and there is one at a time.
    private static let last = OSAllocatedUnfairLock<(name: String, picture: BackgroundPicture)?>(initialState: nil)

    /// The copy `name` has in `store`, decoded and measured off the main thread, once per file; nil with no name or no file (the copy is gone), and
    /// when the file cannot be decoded (logged).
    public static func load(named name: String?, in store: BackgroundImageStore) async -> BackgroundPicture? {
        guard let name, let url = store.fileURL(for: name) else { return nil }
        if let kept = last.withLock({ $0 }), kept.name == name { return kept.picture }
        let picture = await Task.detached(priority: .userInitiated) { () -> BackgroundPicture? in
            let options: [CFString: Any] = [kCGImageSourceShouldCacheImmediately: true]
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary) else {
                NSLog("Carrier: the background image %@ could not be decoded", name)
                return nil
            }
            return BackgroundPicture(image: image, legibility: BackgroundLegibility(measuring: image))
        }.value
        if let picture { last.withLock { $0 = (name, picture) } }
        return picture
    }
}
