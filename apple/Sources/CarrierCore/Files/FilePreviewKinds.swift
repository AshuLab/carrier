import Foundation
import ImageIO

// What the preview needs to know of a file to draw it (docs/specs/file-explorer.md, "What can be read"): whether its text is Markdown, how big the picture of an
// image is, and the breadcrumbs of a path. All pure: the model keeps the results and the views draw them.

/// Whether the text of the file at `path` is Markdown, which the preview can draw or show as source.
public func isMarkdownFile(_ path: String) -> Bool {
    ["md", "markdown", "mdown", "mkd"].contains((path as NSString).pathExtension.lowercased())
}

/// An image the host sent, decoded far enough to draw it with its measures.
public struct FileImage: Equatable, Sendable {
    public let data: Data
    /// In pixels, as the picture is shown (a photo taken sideways has them swapped).
    public let width: Int
    public let height: Int
    /// What the host read, in bytes.
    public let bytes: Int
}

/// The most pixels a picture may have to be drawn: a file under the 5 MiB cap can still say 30,000 by 30,000, which takes about a gigabyte to decode, and the repository it came from is not trusted.
public let maxImagePixels = 40_000_000

/// The image of an `image` reply, or nil when its bytes are not a picture the Mac can decode, or when it has more than `maxImagePixels`, which is told by its header alone: nothing is drawn here.
public func fileImage(_ file: SessionFile) -> FileImage? {
    guard file.state == .image, let encoded = file.data, let data = Data(base64Encoded: encoded), data.isEmpty == false else { return nil }
    guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0, width * height <= maxImagePixels
    else { return nil }
    // orientations 5 to 8 turn the picture a quarter
    let turned = (5...8).contains(properties[kCGImagePropertyOrientation] as? Int ?? 1)
    return FileImage(data: data, width: turned ? height : width, height: turned ? width : height, bytes: file.size ?? data.count)
}

/// One step of the path of the open item: the session's folder first, then each folder down to the item.
public struct Crumb: Identifiable, Equatable, Sendable {
    /// The path of the folder or file it names, relative to the session's folder; '' for the folder itself.
    public let path: String
    public let title: String
    public var id: String { path }
}

/// The crumbs of `path`, the session's folder (`root`, its name) first.
public func breadcrumbs(path: String, root: String) -> [Crumb] {
    let parts = path.split(separator: "/").map(String.init)
    return [Crumb(path: "", title: root)] + parts.indices.map { Crumb(path: parts[...$0].joined(separator: "/"), title: parts[$0]) }
}

/// The crumbs that show when they do not all fit: the first, then what is hidden behind a menu, then the last ones. `visible` is how many are drawn counting the menu as one.
public struct CollapsedCrumbs: Equatable, Sendable {
    public let head: [Crumb]
    public let hidden: [Crumb]
    public let tail: [Crumb]
}

public func collapseCrumbs(_ crumbs: [Crumb], visible: Int) -> CollapsedCrumbs {
    // the first, the menu and the open item are the least that is drawn
    let visible = max(visible, 3)
    guard crumbs.count > visible, let first = crumbs.first else { return CollapsedCrumbs(head: crumbs, hidden: [], tail: []) }
    let kept = visible - 2
    return CollapsedCrumbs(head: [first], hidden: Array(crumbs[1..<(crumbs.count - kept)]), tail: Array(crumbs.suffix(kept)))
}
