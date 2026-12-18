import Foundation

/// The sessions the status menu lists: the ones that wait for the person first, then the others by how recently they moved; an archived or
/// snoozed one never. `shown` fills the menu, and `more` (at most `moreLimit`) is what the "More sessions" submenu holds.
public func menuSessions(_ rows: [SessionRow], limit: Int = 4, moreLimit: Int = 12) -> (shown: [SessionRow], more: [SessionRow]) {
    let live = rows.filter(\.listed).sorted { $0.sortedAt > $1.sortedAt }
    // a session of a host that does not answer is not news: it does not go first for what it last said
    let first: (SessionRow) -> Bool = { $0.status == .needsYou && $0.stale == false }
    let ordered = live.filter(first) + live.filter { first($0) == false }
    return (Array(ordered.prefix(limit)), Array(ordered.dropFirst(limit).prefix(moreLimit)))
}
