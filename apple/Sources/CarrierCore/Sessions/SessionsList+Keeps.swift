import Foundation

extension SessionsList {
    // MARK: - What the person keeps

    /// The sort in force: the person's, or By state, which the phone starts with; By server needs more than one server.
    public var sort: SessionSort {
        guard let chosen = store.sessionSortChoice, chosen != .host || hosts.count > 1 else { return .status }
        return chosen
    }

    /// The sorts the menu offers, By state first: By server only with more than one server.
    public var sorts: [SessionSort] { [.status, .workspace, .age] + offeredSessionSorts(hostCount: hosts.count).filter { $0 == .host } }

    public func setSort(_ sort: SessionSort) {
        store.sessionSort = sort
        refresh()
    }

    public func fold(_ host: String) {
        if folded.contains(host) { folded.remove(host) } else { folded.insert(host) }
        store.foldedHosts = folded
        refresh()
    }

    /// Hides a server from the list: the registry keeps it, so the Remote Hosts view says the same.
    public func hide(_ host: String) { setHidden(host, true) }

    public func show(host: String) { setHidden(host, false) }

    // MARK: - The last searches

    /// Keeps what was searched, when the person sends it or opens a result.
    public func keepSearch() {
        recents.add(query)
        recent = recents.items
    }

    public func clearRecent() {
        recents.clear()
        recent = []
    }
}
