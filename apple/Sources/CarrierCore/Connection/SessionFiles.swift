import Foundation

// The file explorer's replies of the sessions service (docs/specs/file-explorer.md): what the folder of a session holds. Every path is relative to that
// folder, with `/`; '' is the folder itself. The app never reads the disk for them (docs/adr/app/0093).

/// The reply of `sessionRoot`: the folder a session works in.
public struct SessionRoot: Decodable, Equatable, Sendable {
    public let name: String
    /// Its path on the host.
    public let path: String
    /// Nil on a detached head, or with no git.
    public let branch: String?
    public let git: Bool
    /// Whether what changed since the session began can be told.
    public let tracked: Bool

    public init(name: String, path: String, branch: String? = nil, git: Bool = false, tracked: Bool = false) {
        (self.name, self.path, self.branch, self.git, self.tracked) = (name, path, branch, git, tracked)
    }
}

/// One entry of a folder of a session.
public struct SessionEntry: Decodable, Equatable, Sendable {
    public enum Kind: String, Decodable, Sendable { case folder, file, link }

    public let name: String
    public let kind: Kind
    public let size: Int
    /// Milliseconds since the epoch.
    public let modifiedAt: Int
    public let executable: Bool
    public let ignored: Bool
    /// Said of a link that leads to a folder inside the session's folder.
    public let folder: Bool?

    public init(name: String, kind: Kind, size: Int = 0, modifiedAt: Int = 0, executable: Bool = false, ignored: Bool = false, folder: Bool? = nil) {
        (self.name, self.kind, self.size, self.modifiedAt, self.executable, self.ignored, self.folder) = (name, kind, size, modifiedAt, executable, ignored, folder)
    }

    /// Whether the tree can expand it.
    public var opens: Bool { kind == .folder || folder == true }
}

/// The reply of `sessionFile`: a file's text, an image's bytes, or why it is not drawn.
public struct SessionFile: Decodable, Equatable, Sendable {
    public enum State: String, Decodable, Sendable { case text, image, secret, app, binary, tooLarge, empty, missing, outside }

    public let state: State
    /// Said with `text`: the content, whether it was cut and a digest of it.
    public let text: String?
    public let cut: Bool?
    /// A digest of what `text` or `data` was read from.
    public let rev: String?
    /// The bytes of a file that is not drawn, when it has them; of an image, its bytes.
    public let size: Int?
    /// Said with `image`: its type and its bytes in base64.
    public let mime: String?
    public let data: String?

    public init(state: State, text: String? = nil, cut: Bool? = nil, rev: String? = nil, size: Int? = nil, mime: String? = nil, data: String? = nil) {
        (self.state, self.text, self.cut, self.rev, self.size, self.mime, self.data) = (state, text, cut, rev, size, mime, data)
    }
}

/// The reply of `sessionFolder`: the entries of one folder, folders first. `truncated` says there are more than the host answers, `hidden` how many generated folders are left out.
public struct SessionFolder: Decodable, Equatable, Sendable {
    public let entries: [SessionEntry]
    public let truncated: Bool
    public let hidden: Int

    public init(entries: [SessionEntry], truncated: Bool = false, hidden: Int = 0) { (self.entries, self.truncated, self.hidden) = (entries, truncated, hidden) }
}

/// One file that differs from the state of the session's folder before its first message.
public struct SessionChange: Decodable, Equatable, Sendable {
    /// `A` is one git tracks, `U` one it does not.
    public enum Status: String, Decodable, Sendable { case modified = "M", added = "A", untracked = "U", deleted = "D" }

    public let path: String
    public let status: Status
    /// Lines; 0 for a file that is not text.
    public let added: Int
    public let removed: Int

    public init(path: String, status: Status, added: Int = 0, removed: Int = 0) { (self.path, self.status, self.added, self.removed) = (path, status, added, removed) }
}

/// The reply of `sessionChanges`: the changed files by path, at most what the host answers, and how many there are.
public struct SessionChanges: Decodable, Equatable, Sendable {
    public let files: [SessionChange]
    public let total: Int
    public let truncated: Bool

    public init(files: [SessionChange], total: Int? = nil, truncated: Bool = false) { (self.files, self.total, self.truncated) = (files, total ?? files.count, truncated) }
}
