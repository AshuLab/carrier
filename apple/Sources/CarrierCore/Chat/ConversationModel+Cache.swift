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
        // it only moves the session back in the line of what goes for room
        try? await store.touch(sessionId)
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
        endedWork = ([], nil)
        // its record was in what is dropped, and the ids start again
        outgoing = nil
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
    /// True when it read events; false when none was read, or another read is in progress (it asks nothing more).
    @discardableResult
    public func loadOlder() async -> Bool {
        guard hasOlder, holds.olderRead == nil else { return false }
        // a read that failed is not asked again at once: the feed asks at each scroll tick near its top
        if let failed = holds.olderFailed, ContinuousClock.now - failed < holds.olderPause { return false }
        readingOlder = true
        assign(\.olderFailed, false)
        let read = Task {
            let read = await readOlder()
            holds.olderRead = nil
            readingOlder = false
            return read
        }
        holds.olderRead = read
        return await read.value
    }

    /// Try again of the row at the top, which waits for no pause.
    public func retryOlder() async {
        holds.olderFailed = nil
        await loadOlder()
    }

    private func readOlder() async -> Bool {
        var gathered: [ChatEvent] = []
        var exhausted = false
        let started = cache?.dbId
        do {
            while let first = gathered.first?.id ?? events.first?.id {
                var older: [ChatEvent]
                do {
                    older = try await cache?.store.before(first, in: sessionId, count: Self.olderCached) ?? []
                } catch {
                    // a file that does not read is dropped, and what is older is asked of the host (which says again whether there is more)
                    log("session \(sessionId): its cache did not read older events, it is dropped: \(error)")
                    try? await cache?.store.remove(sessionId)
                    atStart = false
                    older = []
                }
                if older.isEmpty && atStart == false {
                    let reply = try await owner().eventsBefore(sessionId, before: first, limit: Self.tail)
                    // a round that dropped the cache while the host answered emptied the events: this page is of the database that went
                    if let started, cache?.dbId != started { return false }
                    if let held = cache, reply.dbId.isEmpty == false, reply.dbId != held.dbId {
                        await drop(held)
                        await poll()
                        return false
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
                if older.isEmpty || startsFeed(gathered, before: events) { break }
            }
        } catch {
            log("session \(sessionId): older events were not read: \(Self.words(error))")
            holds.olderFailed = .now
            olderFailed = true
        }
        hasOlder = exhausted == false
        guard gathered.isEmpty == false else {
            remakeGroups()
            return false
        }
        events = gathered + events
        resetSealed()
        trimToCut()
        remakeGroups()
        await remake()
        return true
    }

    /// The messages the person sent that the model holds (the feed's, oldest first), and the one held while a turn is open: what Up in the box walks back through.
    public var sentMessages: [String] {
        rows.compactMap { if case .user(_, let sent) = $0 { sent } else { nil } } + (queued.map { [$0] } ?? [])
    }

    /// The walk back through the messages sent reached the oldest held: reads older events (after the read that is in progress, if there is one), which bring at least one more message
    /// or all there is. False when nothing was read: there is nothing older, or the host did not answer.
    public func loadOlderMessages() async -> Bool {
        if let running = holds.olderRead { _ = await running.value }
        guard hasOlder else { return false }
        return await loadOlder()
    }

    /// The feed starts at a place it can be cut (`FeedPiece.cut`: a message of the person after a turn that ended, with no subagent running): older events of a turn that began
    /// before are in the file and are read when the person scrolls up.
    private func trimToCut() {
        guard hasOlder, startsAtMessage(events) == false, let cut = FeedPiece.cut(in: events, after: 0, oldest: true) else { return }
        events.removeFirst(cut)
        resetSealed()
    }

    /// Whether `gathered`, read in front of the events held, gives the feed a place to start at that is older than the one it has: it begins with a message of the person, or can be cut at one
    /// inside it (the join with `held` is a cut already, and starting there would bring nothing).
    private func startsFeed(_ gathered: [ChatEvent], before held: [ChatEvent]) -> Bool {
        if startsAtMessage(gathered) { return true }
        guard let cut = FeedPiece.cut(in: gathered + held, after: 0, oldest: true) else { return false }
        return cut < gathered.count
    }

    private func startsAtMessage(_ events: [ChatEvent]) -> Bool { events.first.map { $0.kind == "user" && $0.parentCallId == nil } ?? false }
}
