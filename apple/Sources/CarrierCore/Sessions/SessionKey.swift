import Foundation

/// What names a session across hosts (docs/adr/server/0077): the host that owns it and the id that host gave it. A session id is unique for its sessions service and says nothing
/// of any other, so with more than one host connected the id alone can name two sessions; the key cannot.
public struct SessionKey: Hashable, Sendable, Codable, Comparable {
    /// `ServerChoice.id` of the host: `thisMacID` or a remote host's UUID.
    public let host: String
    /// The id the host's sessions service gave the session.
    public let id: String

    public init(host: String, id: String) { (self.host, self.id) = (host, id) }

    /// A session of This Mac.
    public init(thisMac id: String) { self.init(host: ServerChoice.thisMacID, id: id) }

    public static func < (lhs: SessionKey, rhs: SessionKey) -> Bool { lhs.stored < rhs.stored }

    /// The form kept in user defaults and in text: `host/id`. A host id (This Mac's `this-mac`, a UUID) and a session id (letters, digits, `-` and `_`) never hold a `/`.
    public var stored: String { "\(host)/\(id)" }

    /// Reads the stored form. A bare id, as everything stored before sessions had a host, is a session of This Mac; nil for an empty one.
    public init?(stored: String) {
        if let slash = stored.firstIndex(of: "/") {
            let host = String(stored[..<slash]), id = String(stored[stored.index(after: slash)...])
            guard host.isEmpty == false, id.isEmpty == false else { return nil }
            self.init(host: host, id: id)
        } else {
            guard stored.isEmpty == false else { return nil }
            self.init(thisMac: stored)
        }
    }
}
