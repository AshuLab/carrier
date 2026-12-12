import Foundation

// Finding a file by name in the explorer (docs/specs/file-explorer.md): the tree's filter lists what the host found where the tree is, and the quick open (⌘⇧O) has a search of its own.

extension FileExplorerModel {
    /// A search that is not the tree's filter: the quick open has one for as long as it is open.
    public func makeSearch() -> FileSearch { FileSearch(hosts: hosts, key: key) }

    /// The rows of the filter's list, with the marks of the changed files.
    public var foundRows: [FileTreeRow] { filter.rows(changes: changes?.files ?? []) }

    /// A file picked in the filter's list: it opens in the preview and the tree opens down to it, so it is there when the filter is cleared; the list stays, for the next one.
    public func openFound(_ path: String) async {
        await expandAncestors(of: path)
        selected = path
        await open(path)
    }

    /// A key in the filter's list: the arrows walk the files, Return opens the one chosen.
    public func pressFound(_ key: FileTreeKey) async {
        if key == .activate {
            if let selected, foundRows.contains(where: { $0.selectable && $0.path == selected }) { await openFound(selected) }
            return
        }
        if case .select(let path) = fileTreeStep(key, rows: foundRows, selected: selected) { selected = path }
    }
}
