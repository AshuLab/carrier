import Foundation

// The conversation and the session cache (ADR 0094): opening draws the newest events of the session's file before the host is asked anything, a session the app
// holds nothing of reads the host's tail, every event read is added to the file, and scrolling up reads older ones from the file and then from the host.

extension ConversationModel {
    /// Draws the newest events of the session's file, with no loading row, before any request: the round that follows asks only for what came after the last one.
    func openFromCache() async {
        guard let cacheRoot, events.isEmpty, let dbId = SessionCache.database(of: sessionId, in: cacheRoot), let store = try? SessionCache.shared(root: cacheRoot, dbId: dbId) else { return }
        let held: [ChatEvent]
        do {
            held = try await store.tail(of: sessionId, count: Self.cached)
        } catch {
            // a file that does not read is dropped and read again from the host
            log("session \(sessionId): its cache did not read, it is dropped: \(error)")
            try? await store.remove(sessionId)
            return
        }
        guard let last = held.last else { return }
        cache = (store, dbId)
        events = held
        cursor = last.id
        hasOlder = true
        trimToCut()
        if let user = events.last(where: { $0.kind == "user" }) { lastUserText = user.text }
        await remake()
        loaded = true
    }

    /// One read of the host: the tail of a session the model holds nothing of, else the events after the cursor. A reply of another database than the cache's
    /// drops the cache, and the session is read as one never seen.
    func readPage() async throws -> ChatEvents {
        let host = try owner()
        let reply = events.isEmpty ? try await host.eventsBefore(sessionId, before: nil, limit: Self.tail) : try await host.events(sessionId, after: cursor, limit: Self.page)
        guard let held = cache, reply.dbId.isEmpty == false else { return reply }
        // a cursor below the one held means the database was restored (the same id, older ids reused): what the file holds is not this session's any more
        if reply.dbId != held.dbId {
            await drop(held)
        } else if reply.cursor < cursor {
            await drop(held, wholeDatabase: false)
        } else {
            return reply
        }
        return try await readPage()
    }

    private func drop(_ held: (store: SessionCache, dbId: String), wholeDatabase: Bool = true) async {
        do {
            if wholeDatabase { try await held.store.removeDatabase(held.dbId) } else { try await held.store.remove(sessionId) }
        } catch {
            log("session \(sessionId): the cache was not removed: \(error)")
        }
        (cache, events, cursor, rows, loaded, hasOlder, atStart) = (nil, [], 0, [], false, false, false)
        resetSealed()
    }

    /// Adds what a read brought to the file, and says what the first read of a session says of its past.
    func keep(_ fresh: [ChatEvent], from reply: ChatEvents, tail: Bool) async {
        if tail {
            hasOlder = reply.more
            atStart = reply.more == false
            trimToCut()
        }
        guard let cacheRoot else { return }
        if cache == nil, reply.dbId.isEmpty == false, let store = try? SessionCache.shared(root: cacheRoot, dbId: reply.dbId) { cache = (store, reply.dbId) }
        guard let held = cache, fresh.isEmpty == false else { return }
        do {
            try await held.store.append(fresh, to: sessionId)
        } catch {
            // a file that cannot take what follows it is dropped, and filled again from the next read
            log("session \(sessionId): its cache refused new events, it is dropped: \(error)")
            try? await held.store.remove(sessionId)
        }
    }

    /// Reads older events, from the file and then from the host, until the feed can start at a message of the person (a feed made from the middle of a turn
    /// would draw orphans) or there is nothing older. The feed of the events held is made again.
    public func loadOlder() async {
        guard hasOlder, loadingOlder == false else { return }
        loadingOlder = true
        defer { loadingOlder = false }
        var gathered: [ChatEvent] = []
        var exhausted = false
        let started = cache?.dbId
        do {
            while let first = gathered.first?.id ?? events.first?.id {
                var older = try await cache?.store.before(first, in: sessionId, count: Self.tail) ?? []
                if older.isEmpty && atStart == false {
                    let reply = try await owner().eventsBefore(sessionId, before: first, limit: Self.tail)
                    // a round that dropped the cache while the host answered emptied the events: this page is of the database that went
                    if let started, cache?.dbId != started { return }
                    if let held = cache, reply.dbId.isEmpty == false, reply.dbId != held.dbId {
                        await drop(held)
                        await poll()
                        return
                    }
                    older = reply.events.filter { $0.id < first }
                    atStart = reply.more == false
                    // the file takes them only when they end where it begins: a stretch with a gap in it would lose rows
                    if let store = cache?.store, older.isEmpty == false, try await store.ids(of: sessionId)?.lowerBound == first {
                        try await store.prepend(older, to: sessionId)
                    }
                }
                gathered = older + gathered
                exhausted = older.isEmpty && atStart
                if older.isEmpty || older.contains(where: isMessageOfThePerson) { break }
            }
        } catch {
            log("session \(sessionId): older events were not read: \(Self.words(error))")
        }
        hasOlder = exhausted == false
        guard gathered.isEmpty == false else { return }
        events = gathered + events
        resetSealed()
        trimToCut()
        await remake()
    }

    /// The feed starts at a message of the person: older events of a turn that began before are in the file and are read when the person scrolls up.
    private func trimToCut() {
        guard hasOlder, let cut = events.firstIndex(where: isMessageOfThePerson), cut > 0 else { return }
        events.removeFirst(cut)
        resetSealed()
    }

    private func isMessageOfThePerson(_ event: ChatEvent) -> Bool { event.kind == "user" && event.parentCallId == nil }
}
