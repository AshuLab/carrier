import Foundation

// The file explorer's answer about the names of a conversation (docs/specs/file-explorer.md, "File links"): which are a file or a folder of the session's host,
// and where. It is the one explorer request that takes a name as the agent wrote it, absolute or under `~` (docs/adr/app/0093).

/// A name of a conversation that the host has, as the host answered it.
public struct SessionLink: Decodable, Equatable, Sendable {
    public enum Kind: String, Decodable, Sendable { case file, folder }

    /// The name as it was asked, the line after it included.
    public let name: String
    public let kind: Kind
    /// Whether the session's folder holds it; `path` is then relative to that folder, with `/` ('' is the folder itself), and otherwise absolute on the host.
    public let inside: Bool
    public let path: String
    /// The line the name asks for (`a.ts:42`).
    public let line: Int?

    /// What the host answers at most for one request: the names asked at once.
    public static let most = 200

    public init(name: String, kind: Kind, inside: Bool, path: String, line: Int? = nil) { (self.name, self.kind, self.inside, self.path, self.line) = (name, kind, inside, path, line) }
}

/// The reply of `sessionLinks`: only the names that are there.
struct SessionLinksReply: Decodable {
    let links: [SessionLink]
}
