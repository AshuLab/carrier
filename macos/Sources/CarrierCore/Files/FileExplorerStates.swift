import Foundation

// What the file explorer's panel and preview say and draw, as values the model keeps and the views read (docs/specs/file-explorer.md).

/// Why the panel cannot show what was asked, as a kind the view tells apart and, where the host said it, its words.
public enum FilesProblem: Equatable, Sendable {
    case folderGone, hostDown
    /// The host does not know the explorer's requests.
    case olderHost
    case refused(String)
    case failed(String)
    /// What changed could not be read; the folder may be.
    case changesFailed(String)

    /// What a failed read says. `atRoot`: it was the session's folder itself that was asked.
    public static func reading(_ error: Error, atRoot: Bool, bundle: Bundle? = nil, locale: Locale = .current) -> FilesProblem {
        if case ControlError.badLine = error { return .failed(Refusal.hostNotUnderstood.shown(bundle: bundle, locale: locale)) }
        guard case ControlError.remote(let refusal) = error else { return .hostDown }
        if refusal.has("request.invalid") { return .olderHost }
        if refusal.has(Refusal.hostNotAnswering.code ?? "") { return .hostDown }
        if atRoot, refusal.has("folder.missing") { return .folderGone }
        let words = refusal.shown(bundle: bundle, locale: locale)
        if refusal.has("files.changesFailed") { return .changesFailed(words) }
        return ["request.internal", "folder.unreadable", "files.unreadable", "files.diffFailed"].contains(where: refusal.has) ? .failed(words) : .refused(words)
    }
}

/// The line of the open file that a link asked for.
public struct LineFocus: Equatable, Sendable {
    public let line: Int
    /// Moves with each link that asks, so a line asked twice is shown twice.
    public let count: Int

    public init(line: Int, count: Int) { (self.line, self.count) = (line, count) }
}

/// What the panel draws under its header.
public enum FilesContent: Equatable, Sendable {
    case loading
    /// Nothing to show but the problem.
    case problem(FilesProblem)
    case empty
    /// Every entry of the folder is a generated one.
    case allGenerated
    /// Only the changed files were asked for, and they are on their way or there are none.
    case loadingChanges
    case noChanges
    /// The tree, under the problem of the last read when there is one.
    case tree
}

/// What the preview draws when the open item is a folder.
public enum FolderPreview: Equatable, Sendable {
    case loading
    case listing(SessionFolder)
    /// The folder is not there any more.
    case missing
    case problem(FilesProblem)
}
