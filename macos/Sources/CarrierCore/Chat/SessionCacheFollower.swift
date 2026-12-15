import Foundation

/// Keeps the events of the sessions that work in the background in the session cache while no view of them is open (ADR 0094): a session its host's list says is working or waits for
/// an approval is followed (the host pushes its notices, as for an open conversation) and each notice adds what came after the file's last event to the file; when it stops, it is read once
/// more, so its end is kept; an idle session is not followed and is caught up when it is opened. At most `limit` sessions of a host are followed, a slot short of the 50 a connection takes
/// so an open conversation always finds one. Everything runs on this actor and the cache's, off the main thread.
public actor SessionCacheFollower {
    static let limit = maxSubscribedSessions - 1
    /// What the host takes in one `events` read, and the tail a session the app holds nothing of starts with (`Self.page`, `.tail`).
    private static let page = 200, tail = 100

    private let root: URL
    private let hosts: @MainActor (String) -> SessionsHost?
    private let pause: Duration
    private let log: @Sendable (String) -> Void
    private var followed: [SessionKey: (token: Int, task: Task<Void, Never>)] = [:]
    private var tokens = 0

    /// `hosts` finds a host by its id (`nil` when it is gone). `pause` is the least wait between two reads of a session: the notices of a session that streams come many times a second and are read as one.
    public init(
        root: URL, hosts: @escaping @MainActor (String) -> SessionsHost?, pause: Duration = .seconds(1),
        log: @escaping @Sendable (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }
    ) {
        (self.root, self.hosts, self.pause, self.log) = (root, hosts, pause, log)
    }

    /// A change of one host's list: follows the sessions it says work or wait, and lets go of the others (the ones still listed are read once more). A list that was not read says nothing; one the host did not answer changes nothing.
    public func adopt(_ list: HostSessions) {
        guard list.read else { return stop(host: list.host) }
        guard list.stale == false else { return }
        // the ones already followed keep their slot, so a list that reorders its working sessions does not make them let go and be read again
        let working = list.active.filter { $0.state == .working || $0.state == .waiting }.map { SessionKey(host: list.host, id: $0.id) }
        let (kept, others) = (working.filter { followed[$0] != nil }, working.filter { followed[$0] == nil })
        let wanted = Set((kept + others).prefix(Self.limit))
        for (key, running) in followed where key.host == list.host && wanted.contains(key) == false {
            running.task.cancel()
            followed[key] = nil
            if list.rows.contains(where: { $0.id == key.id }) { Task { await self.read(key) } }
        }
        for key in wanted where followed[key] == nil {
            tokens += 1
            let token = tokens
            followed[key] = (token, Task { await self.follow(key, token) })
        }
    }

    /// The host is gone (removed in Settings, or at another address): nothing of it is followed.
    public func stop(host: String) {
        for (key, running) in followed where key.host == host {
            running.task.cancel()
            followed[key] = nil
        }
    }

    private func follow(_ key: SessionKey, _ token: Int) async {
        if let host = await hosts(key.host), let notices = await host.liveEvents(of: key.id) {
            await read(key)
            for await _ in notices {
                await read(key)
                try? await Task.sleep(for: pause)
            }
        }
        // a stream that ended (the host dropped, refused or has no slot) leaves the session to be followed again at the next list
        if followed[key]?.token == token { followed[key] = nil }
    }

    /// Adds to the session's file what the host has after its last event; a session the app holds nothing of keeps its tail.
    private func read(_ key: SessionKey) async {
        var held: String?
        do {
            guard let host = await hosts(key.host) else { return }
            held = SessionCache.database(of: key.id, in: root)
            var after = try await held.map { try SessionCache.shared(root: root, dbId: $0) }?.lastId(of: key.id)
            while true {
                let reply: ChatEvents
                if let cursor = after {
                    reply = try await host.events(key.id, after: cursor, limit: Self.page)
                } else {
                    reply = try await host.eventsBefore(key.id, before: nil, limit: Self.tail)
                }
                // a host that does not say which database it is leaves nothing that could be checked later
                guard reply.dbId.isEmpty == false else { return }
                if let old = held, old != reply.dbId {
                    try await SessionCache.shared(root: root, dbId: old).removeDatabase(old)
                    (held, after) = (nil, nil)
                    continue
                }
                // the same database below the file's cursor: it was restored from a backup, and the file is not this session's any more
                if let cursor = after, reply.events.isEmpty, reply.cursor < cursor {
                    try await SessionCache.shared(root: root, dbId: reply.dbId).remove(key.id)
                    (held, after) = (nil, nil)
                    continue
                }
                held = reply.dbId
                try await SessionCache.shared(root: root, dbId: reply.dbId).append(reply.events, to: key.id)
                guard after != nil, reply.events.count >= Self.page, let last = reply.events.last else { return }
                after = last.id
            }
        } catch {
            // a read cut short because the session is let go says nothing
            guard Task.isCancelled == false else { return }
            log("session \(key.id): its events were not kept in the cache: \(error)")
            // a line that does not decode never heals by itself: the file goes, and the next notice reads the tail again
            if error is DecodingError, let held, let store = try? SessionCache.shared(root: root, dbId: held) { try? await store.remove(key.id) }
        }
    }
}
