import Foundation

// What the person marked on a session is kept by its server (ADR 0103); these are the rules over the marks the rows carry: when a session reads unread,
// which `seen` the app owes the server, and a mark shown before the server's change notice brings it.

/// Whether a session answered since the person last saw it: idle, and its last activity later than `seenAt`. A session nothing was marked on (`seenAt` nil) reads as seen, so a list
/// that predates the marks does not all turn unread; `seenToSend` is what gives a session that works its first mark.
public func isUnread(state: SessionState, updatedAt: Date, seenAt: Date?) -> Bool {
    guard state == .idle, let seenAt else { return false }
    return updatedAt.epochMilliseconds > seenAt.epochMilliseconds
}

/// What the person did to a session's marks, to show it at once while the request goes.
public enum SessionMark: Equatable {
    case pinned(Bool)
    case snoozed(Date?)
    case seen(Date?)
}

extension SessionRow {
    /// The row as the mark leaves it: the same change the server makes.
    public mutating func apply(_ mark: SessionMark) {
        switch mark {
        case .pinned(let pinned): self.pinned = pinned
        case .snoozed(let until): snoozedUntil = until
        case .seen(let at):
            seenAt = at
            unread = isUnread(state: state, updatedAt: updatedAt, seenAt: at)
        }
    }
}

/// The `seen` the app owes the server now, each as the time of the activity read. `sent` is the time last asked for each session (in ms), so a request is made once and a host that refuses it is not asked again.
/// - the session on screen (`viewing`), once its turn ended: it is read as it moves, and the server learns when the view catches up, not with each event of a turn;
/// - a session the person leaves (`leaving`), whatever it does: what it did up to now is seen;
/// - a session that works and has no mark yet: the first mark, so its answer reads unread when it ends, as the app did when it first met a session.
/// A host that does not answer (`stale`) is not asked.
public func seenToSend(_ rows: [SessionRow], viewing: SessionKey?, leaving: SessionKey? = nil, sent: [SessionKey: Int]) -> [(key: SessionKey, at: Date)] {
    rows.compactMap { row in
        let at = row.updatedAt.epochMilliseconds
        guard row.stale == false, (sent[row.key] ?? -1) < at else { return nil }
        let behind = row.seenAt.map { $0.epochMilliseconds < at } ?? true
        let owed = switch row.key {
        case leaving: behind
        case viewing: behind && row.state == .idle
        default: row.seenAt == nil && row.state != .idle
        }
        return owed ? (row.key, row.updatedAt) : nil
    }
}
