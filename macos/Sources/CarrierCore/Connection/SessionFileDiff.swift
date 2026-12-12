import Foundation

// The reply of the sessions service's `sessionDiff` (docs/specs/file-explorer.md): how one file differs from the folder before the session's first message.

/// The rows of a file's diff, as the engine's `fileDiff` answers them, or why there are none.
public struct SessionFileDiff: Decodable, Equatable, Sendable {
    /// Why there are no rows. `secret`: a probable secret, whose diff is sent only when the person asked for it.
    public enum Note: String, Decodable, Sendable {
        case binary, tooBig = "too-big", noChanges = "no-changes", secret
    }

    /// A row's sign is `+`, `-`, ` ` or `@`, a hunk separator whose text is git's `@@ -a,b +c,d @@`.
    public let rows: [ExecEvent.DiffLine]
    /// The host cut the rows.
    public let truncated: Bool
    public let note: Note?

    public init(rows: [ExecEvent.DiffLine] = [], truncated: Bool = false, note: Note? = nil) { (self.rows, self.truncated, self.note) = (rows, truncated, note) }
}
