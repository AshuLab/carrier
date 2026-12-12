import Foundation

// Back and forward through what was opened in the explorer's preview (docs/specs/file-explorer.md, "Around the preview"). It starts over with each run of the app.

/// One thing the preview showed: a file, at the line a link took it to, or a folder's list.
public struct FilePlace: Equatable, Sendable {
    public let path: String
    public let folder: Bool
    public let line: Int?

    public init(path: String, folder: Bool = false, line: Int? = nil) { (self.path, self.folder, self.line) = (path, folder, line) }
}

/// The places opened, oldest first, and the one on view.
public struct FileHistory: Equatable, Sendable {
    /// The most places kept: the oldest goes first.
    public static let limit = 50
    public private(set) var places: [FilePlace] = []
    public private(set) var index = 0

    public init() {}

    public var canGoBack: Bool { index > 0 }
    public var canGoForward: Bool { index + 1 < places.count }
    public var current: FilePlace? { places.indices.contains(index) ? places[index] : nil }

    /// What was opened now. Opening what is already on view, or the same file with no line, changes nothing; anything else drops what was ahead and goes last.
    public mutating func visit(_ place: FilePlace) {
        if let current, current.path == place.path, current.folder == place.folder, place.line == nil || place.line == current.line { return }
        places = Array(places.prefix(index + (places.isEmpty ? 0 : 1))) + [place]
        if places.count > Self.limit { places.removeFirst(places.count - Self.limit) }
        index = places.count - 1
    }

    /// The place before the one on view, which becomes the one on view; nil at the start.
    public mutating func back() -> FilePlace? {
        guard canGoBack else { return nil }
        index -= 1
        return places[index]
    }

    public mutating func forward() -> FilePlace? {
        guard canGoForward else { return nil }
        index += 1
        return places[index]
    }
}
