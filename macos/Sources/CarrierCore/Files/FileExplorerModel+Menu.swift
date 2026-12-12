import Foundation

// The context menu of a row of the tree (docs/specs/file-explorer.md, "Around the preview"): what it offers is told here, and the view draws the items.

/// What a row's menu offers beyond Attach and Copy path, for a session of This Mac: another host's files are not on this Mac's disk, so it offers neither. Show in Finder is for any row;
/// Open with the system's app only for a file that a click with ⌘ on its name would open (`fileClick`), so nothing that could run is opened from the panel, as for a file that is not drawn.
public func rowWaysOut(path: String, isFolder: Bool, root: String, host: String, opens: (URL) -> Bool = { fileClick($0, command: true) == .open }) -> FileWaysOut {
    guard host == ServerChoice.thisMacID, root.hasPrefix("/") else { return FileWaysOut() }
    let url = URL(fileURLWithPath: root).appendingPathComponent(path)
    return FileWaysOut(finder: url, open: isFolder == false && opens(url) ? url : nil)
}

extension FileExplorerModel {
    /// What the menu of `row` offers to do with the file on this Mac's disk.
    public func waysOut(of row: FileTreeRow) -> FileWaysOut {
        guard let root else { return FileWaysOut() }
        if case .folder = row.kind { return rowWaysOut(path: row.path, isFolder: true, root: root.path, host: key.host) }
        return rowWaysOut(path: row.path, isFolder: false, root: root.path, host: key.host)
    }
}
