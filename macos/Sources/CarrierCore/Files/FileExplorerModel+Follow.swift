import Foundation

// Keeping the explorer current while files change (docs/specs/file-explorer.md, "Following changes"): the host says something changed and the model reads again what it shows.

extension FileExplorerModel {
    /// Reads the root, the expanded folders, the open file and the changes again each time the host says something under the session's folder changed, and again after a reconnect, until the task is cancelled.
    /// What was shown stays until the answer arrives, with its scroll and selection. A host that does not push (older, or not answering) is asked again every `retry`, and the panel then reads only when the person acts.
    public func follow(retry: Duration = .seconds(5)) async {
        while Task.isCancelled == false {
            if root != nil, let notices = await hosts(key)?.fileNotices(key.id) {
                for await _ in notices { await load() }
            }
            try? await Task.sleep(for: retry)
        }
    }

    /// The open file changed while the person was reading it, and is not on its Changes tab, which says it: only a changed file of a tracked folder has that tab to go to.
    public var showsFileChanged: Bool { fileChanged && hasChangesTab && shownTab == .file }

    /// The notice's View changes.
    public func viewFileChanges() async { await selectTab(.changes) }

    /// The notice's Dismiss: the next change of the file says so again.
    public func dismissFileChanged() { fileChanged = false }
}
