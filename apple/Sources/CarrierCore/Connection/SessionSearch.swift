import Foundation

// The file explorer's search of the session's folder by name (docs/specs/file-explorer.md, "The requests"): which files of what the tree shows the words typed match, best first.
// The host ranks and the app keeps its order.

/// The reply of `sessionSearch`: at most `most` files, best first.
public struct SessionSearchReply: Decodable, Equatable, Sendable {
    /// One file, by its path relative to the session's folder, with `/`.
    public struct Match: Decodable, Equatable, Sendable {
        public let path: String

        public init(path: String) { self.path = path }
    }

    public let matches: [Match]
    /// There are more matches than the host answers, or it stopped before the end of the folder.
    public let truncated: Bool

    /// What the host answers at most for one request.
    public static let most = 50
    /// What the host takes at most as the words typed (src/sessions/search.ts), in UTF-16 units as JavaScript counts them.
    public static let longest = 256
    public static let none = SessionSearchReply(matches: [], truncated: false)

    public init(matches: [Match], truncated: Bool = false) { (self.matches, self.truncated) = (matches, truncated) }
}
