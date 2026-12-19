import Foundation

// `pin`, `snooze` and `seen`: the person's marks on a session, which the fixture's sessions keep as the real service does (ADR 0103).
extension FixtureServer {
    /// The reply to a mark request: the last write wins; a request whose field is not of its type, or for a session that is not there, is refused.
    func markReply(_ id: Int, _ session: String, _ request: [String: Any]) -> Data {
        let answer: Data? = locked {
            guard let at = chatSessions.firstIndex(where: { $0["id"] as? String == session }) else { return Self.refused(id, "session.unknown", "unknown session") }
            return Self.mark(&chatSessions[at], by: request) ? nil : Self.refused(id, "request.invalid", "invalid request")
        }
        return answer ?? Self.line("{\"id\":\(id),\"ok\":true,\"data\":{}}")
    }

    /// What `pin`, `snooze` and `seen` set on a listed session, as the real service does (ADR 0103); false for a request whose field is not of its type.
    static func mark(_ session: inout [String: Any], by request: [String: Any]) -> Bool {
        switch request["cmd"] as? String {
        case "pin":
            guard let pinned = request["pinned"] as? Bool else { return false }
            session["pinned"] = pinned
        case "snooze":
            if request["until"] is NSNull { session.removeValue(forKey: "snoozedUntil") } else if let until = request["until"] as? Int { session["snoozedUntil"] = until } else { return false }
        case "seen":
            guard let at = request["at"] as? Int, at >= 0 else { return false }
            session["seenAt"] = at
        default: return false
        }
        return true
    }
}
