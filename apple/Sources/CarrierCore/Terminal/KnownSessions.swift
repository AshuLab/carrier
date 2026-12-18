import Foundation

/// The sessions each host listed the last time its list was read in full: what says a session is gone for good. A session is gone only when its host has such a list and the list does
/// not hold it, so a host that never answered, or that is not answering now, never makes the terminals of its sessions disappear (docs/adr/server/0077).
public struct KnownSessions: Equatable, Sendable {
    private var lists: [String: Set<String>]

    public init(_ lists: [String: Set<String>] = [:]) { self.lists = lists }

    /// The list of a host: `host` is This Mac's unless said.
    public init(host: String = ServerChoice.thisMacID, ids: Set<String>) { self.init([host: ids]) }

    /// Takes the full list a host just gave.
    public mutating func record(_ ids: Set<String>, host: String) { lists[host] = ids }

    public func isGone(_ key: SessionKey) -> Bool { lists[key.host].map { $0.contains(key.id) == false } ?? false }
}
