import Foundation

// The Changes tab of the file explorer's preview (docs/specs/file-explorer.md, "What changed"): how the open file differs from the folder before the session's first
// message, as rows the view draws unified or side by side. It reads only a file the host lists as changed.

/// What the preview of a changed file shows.
public enum FilePreviewTab: String, Codable, Equatable, Sendable { case file, changes }

/// What the host said of the open file's diff and why the last read of it failed; what was read stays.
public struct FileDiffState: Equatable, Sendable {
    public var reply: SessionFileDiff?
    public var rows: [DiffRow] = []
    public var problem: FilesProblem?
    /// Whether the person asked for the diff of a probable secret; asked again for the next file.
    var secretAsked = false
}

/// What the Changes tab draws.
public enum FileDiffContent: Equatable, Sendable {
    case loading
    /// Nothing to show but the problem.
    case problem(FilesProblem)
    case noChanges, binary, tooBig, secret
    /// `cut`: the host left rows out.
    case rows(cut: Bool)
}

extension FileExplorerModel {
    /// The open file as the host lists it among the changed ones.
    public var changeOfOpenFile: SessionChange? {
        guard let openFile else { return nil }
        return changes?.files.first { $0.path == openFile }
    }

    /// Only a changed file of a folder whose changes are tracked has the tab.
    public var hasChangesTab: Bool { root?.tracked == true && changeOfOpenFile != nil }

    /// The tab on view: the person's choice, or, for a deleted file, whose content is gone, its changes.
    public var shownTab: FilePreviewTab {
        guard hasChangesTab else { return .file }
        return tab ?? (changeOfOpenFile?.status == .deleted ? .changes : .file)
    }

    public var diffContent: FileDiffContent {
        guard let reply = diff.reply else { return diff.problem.map(FileDiffContent.problem) ?? .loading }
        switch reply.note {
        case .secret: return .secret
        case .binary: return .binary
        case .tooBig: return .tooBig
        case .noChanges: return .noChanges
        case nil: return diff.rows.isEmpty ? .noChanges : .rows(cut: reply.truncated)
        }
    }

    public func selectTab(_ next: FilePreviewTab) async {
        tab = next
        // whoever reads the changes has seen what the notice says
        if next == .changes { fileChanged = false }
        await readDiff()
    }

    /// The person asked for the diff of the probable secret that is open.
    public func showDiffSecret() async {
        diff.reply = nil
        diff.secretAsked = true
        await readDiff()
    }

    /// Reads the diff of the open file while the tab shows it; a read again keeps what it showed.
    func readDiff() async {
        guard shownTab == .changes, let path = openFile else { return }
        guard let host = hosts(key) else {
            diff.problem = .hostDown
            return
        }
        let secret = diff.secretAsked
        do {
            let read = try await host.sessionDiff(key.id, path: path, secret: secret)
            // another file was picked, or the secret asked for, meanwhile: its own read says what it holds
            guard path == openFile, secret == diff.secretAsked else { return }
            (diff.reply, diff.rows, diff.problem) = (read, cardDiff(read.rows)?.rows ?? [], nil)
        } catch {
            guard path == openFile, secret == diff.secretAsked else { return }
            diff.problem = FilesProblem.reading(error, atRoot: false)
        }
    }
}
