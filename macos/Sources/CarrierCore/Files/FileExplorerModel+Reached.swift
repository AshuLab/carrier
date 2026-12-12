import Foundation

extension FileExplorerModel {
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
