import Foundation

// A link of the conversation takes the explorer to a file or a folder (docs/macos/files.md): the tree opens down to it, a generated folder on the way included.

extension FileExplorerModel {
    /// A link of the conversation: opens the panel, expands the tree to the file or folder, a generated folder on the way included, and opens a file at its line.
    public func reveal(_ path: String, line: Int? = nil, folder: Bool = false) async {
        (isOpen, changedOnly, problem) = (true, false, nil)
        filter.clear()
        let names = path.split(separator: "/").map(String.init)
        var holder = ""
        var shown = true
        for name in folder ? names : names.dropLast() {
            let dir = holder.isEmpty ? name : holder + "/" + name
            if folders[holder] == nil { await read(holder) }
            guard let listing = folders[holder] else {
                shown = false
                break
            }
            if listing.entries.contains(where: { $0.name == name }) == false, showGenerated == false, listing.hidden > 0 {
                reached.insert(dir)
                await read(holder)
            }
            expanded.insert(dir)
            await read(dir)
            // a folder that is not there takes its row out of the tree; the file is asked for all the same, and the preview says why it is not drawn
            guard folders[dir] != nil else {
                shown = false
                break
            }
            holder = dir
        }
        if shown { selected = path }
        guard folder == false else { return }
        if path != openFile || previewsFolder {
            closeFile()
            openFile = path
        }
        focus = line.map { LineFocus(line: $0, count: (focus?.count ?? 0) + 1) }
        recordVisit()
        await readFile()
    }

    /// The generated folders of `path` that a link led into, which the host left out, put in their place among the entries.
    func including(reachedIn path: String, _ listing: SessionFolder, host: SessionsHost) async -> SessionFolder {
        let wanted = Set(reached.compactMap { dir -> String? in
            let parts = dir.split(separator: "/").map(String.init)
            return parts.dropLast().joined(separator: "/") == path ? parts.last : nil
        })
        guard wanted.isEmpty == false, let all = try? await host.sessionFolder(key.id, path: path, generated: true) else { return listing }
        let shown = Set(listing.entries.map(\.name))
        let extra = all.entries.filter { wanted.contains($0.name) && shown.contains($0.name) == false }
        guard extra.isEmpty == false else { return listing }
        // the host's order: what opens first, then by name without regard to case
        let entries = (listing.entries + extra).sorted { ($0.opens ? 0 : 1, $0.name.lowercased(), $0.name) < ($1.opens ? 0 : 1, $1.name.lowercased(), $1.name) }
        return SessionFolder(entries: entries, truncated: listing.truncated, hidden: listing.hidden - extra.count)
    }
}
