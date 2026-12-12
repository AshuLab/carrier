import Foundation

/// When the person last saw each session, so a session that answered since is `unread`. The host does not know what the person looked at:
/// the app keeps, per session, the last activity it had seen, in user defaults. A session met for the first time counts as seen (an old
/// list does not all turn unread the day this arrives), and the one being looked at is seen as it moves.
public struct SessionSeen: Equatable {
    /// The last activity seen, by session key, in seconds since 1970.
    private var seen: [SessionKey: Double]

    public init(seen: [SessionKey: Double] = [:]) { self.seen = seen }

    /// What user defaults hold, keyed as `SessionKey.stored` says; an entry that is a bare id, as it was stored before sessions had a host, is This Mac's.
    public static func stored(in defaults: UserDefaults = .standard) -> SessionSeen {
        let raw = defaults.dictionary(forKey: Preference.sessionsSeen.name) as? [String: Double] ?? [:]
        var seen: [SessionKey: Double] = [:]
        for (stored, at) in raw { if let key = SessionKey(stored: stored) { seen[key] = max(seen[key] ?? 0, at) } }
        return SessionSeen(seen: seen)
    }

    public func store(in defaults: UserDefaults = .standard) {
        defaults.set(Dictionary(uniqueKeysWithValues: seen.map { ($0.key.stored, $0.value) }), forKey: Preference.sessionsSeen.name)
    }

    /// The rows with `unread` set: an idle session whose last activity is later than the one seen. `viewing` is the session open on screen;
    /// it and the sessions met for the first time are taken as seen now. What was seen of a session that is gone is forgotten only for the hosts in
    /// `pruning`: the hosts whose list was read in full this time (authoritative and not stale), so a host that does not answer never makes a mark disappear. Returns whether
    /// what was seen changed, for the caller to store it.
    public mutating func apply(to rows: inout [SessionRow], viewing: SessionKey?, pruning hosts: Set<String> = []) -> Bool {
        let before = seen
        let present = Set(rows.map(\.key))
        seen = seen.filter { hosts.contains($0.key.host) == false || present.contains($0.key) }
        for index in rows.indices {
            let key = rows[index].key, updated = rows[index].updatedAt.timeIntervalSince1970
            if key == viewing || seen[key] == nil { seen[key] = max(seen[key] ?? 0, updated) }
            rows[index].unread = rows[index].state == .idle && updated > (seen[key] ?? updated)
        }
        return seen != before
    }

    /// Forgets what was seen of these sessions, so each is unread while its activity is later than the epoch: for a fixture's list.
    public mutating func markUnread(_ keys: [SessionKey]) { for key in keys { seen[key] = 0 } }

    /// Takes the session as seen at the activity the app last read, as when the person leaves it.
    public mutating func markSeen(_ key: SessionKey, in rows: [SessionRow]) {
        guard let row = rows.first(where: { $0.key == key }) else { return }
        seen[key] = max(seen[key] ?? 0, row.updatedAt.timeIntervalSince1970)
    }
}
