import Foundation

// The context menu of a row of the tree (docs/specs/file-explorer.md, "Around the preview"): what it offers is told here, and the view draws the items.

/// Whether the name of a file is one the panel withholds as a probable secret: the host's rule (`SECRET` in `src/sessions/explorer.ts`), asked of the name alone since a row has not been read.
public func looksSecret(_ name: String) -> Bool {
    let lower = name.lowercased()
    if lower == ".env" || lower.hasPrefix(".env.") || lower == ".netrc" { return true }
    if ["id_rsa", "id_dsa", "id_ecdsa", "id_ed25519"].contains(lower) { return true }
    return ["pem", "key", "p12", "pfx", "keystore", "jks"].contains { lower.hasSuffix("." + $0) }
}

/// What a row's menu offers beyond Attach and Copy path, for a session of This Mac: another host's files are not on this Mac's disk, so it offers neither. Show in Finder is for any row;
/// Open with the system's app only for a file that the panel does not withhold (not a probable secret) and that a click with ⌘ on its name would open (`fileClick`),
/// so nothing that could run, and nothing the preview asks a click for, is opened from the panel: the same rule as for a file that is not drawn (`fileWaysOut`).
/// A symbolic link (`isLink`) has no Open with: the rules above are for the name it resolves to, which may be a secret or outside the folder, and a link out is not followed.
public func rowWaysOut(path: String, isFolder: Bool, isLink: Bool = false, root: String, host: String, opens: (URL) -> Bool = { fileClick($0, command: true) == .open }) -> FileWaysOut {
    guard host == ServerChoice.thisMacID, root.hasPrefix("/") else { return FileWaysOut() }
    let url = URL(fileURLWithPath: root).appendingPathComponent(path)
    let name = (path as NSString).lastPathComponent
    return FileWaysOut(finder: url, open: isFolder == false && isLink == false && looksSecret(name) == false && opens(url) ? url : nil)
}

extension FileExplorerModel {
    /// What the menu of `row` offers to do with the file on this Mac's disk.
    public func waysOut(of row: FileTreeRow) -> FileWaysOut {
        guard let root else { return FileWaysOut() }
        if case .folder = row.kind { return rowWaysOut(path: row.path, isFolder: true, root: root.path, host: key.host) }
        return rowWaysOut(path: row.path, isFolder: false, isLink: row.kind == .link, root: root.path, host: key.host)
    }
}
