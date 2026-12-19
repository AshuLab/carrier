import Foundation

/// Sends the servers the `seen` they are owed (`seenToSend`), for the Mac's lists and the iPhone's: each once, one at a time per server so a long list is not a burst of requests and a server that hangs does not hold
/// the others' back. A server that refuses one is not asked again; one that could not be reached is, the next time its list is read.
@MainActor public final class SeenMarks {
    private let actions: SessionActions
    /// The time last asked of the server for each session (ms).
    private var sent: [SessionKey: Int] = [:]
    private var owed: [String: [SessionKey: Date]] = [:]
    private var failed: [SessionKey: Date] = [:]
    private var drains: [String: Task<Void, Never>] = [:]

    public init(actions: SessionActions) { self.actions = actions }

    /// The person marked the session themselves (Mark as unread or as read): what was owed for it no longer counts.
    public func marked(_ key: SessionKey, at: Date) {
        sent[key] = at.epochMilliseconds
        owed[key.host]?[key] = nil
        failed[key] = nil
    }

    /// Sends what is owed now and answers it, so the caller shows it at once.
    public func send(_ rows: [SessionRow], viewing: SessionKey?, leaving: SessionKey? = nil) -> [(key: SessionKey, at: Date)] {
        let present = Set(rows.map(\.key))
        if sent.keys.contains(where: { present.contains($0) == false }) { sent = sent.filter { present.contains($0.key) } }
        var due = seenToSend(rows, viewing: viewing, leaving: leaving, sent: sent)
        for (key, _) in due { failed[key] = nil }
        if failed.isEmpty == false {
            due += rows.compactMap { row in row.stale ? nil : failed.removeValue(forKey: row.key).map { (row.key, $0) } }
            failed = failed.filter { present.contains($0.key) }
        }
        for (key, at) in due {
            sent[key] = at.epochMilliseconds
            owed[key.host, default: [:]][key] = at
        }
        for host in Set(due.map(\.key.host)) { drain(host) }
        return due
    }

    private func drain(_ host: String) {
        guard drains[host] == nil else { return }
        drains[host] = Task { [weak self, actions] in
            while let (key, at) = self?.owed[host]?.popFirst() {
                let answered = await actions.markSeen(key, at: at)
                // a later mark of the session replaces this one
                if answered == false, self?.sent[key] == at.epochMilliseconds { self?.failed[key] = at }
            }
            self?.drains[host] = nil
        }
    }
}
