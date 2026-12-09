import Foundation
import Synchronization

// The app's reads of the sessions service (docs/macos/sessions.md#how-the-app-reads-the-sessions-service): one connection kept for the socket, one place where a miss is told, and the sessions
// list read once for everyone who wants it.

/// The sessions as of one read of the host.
public struct SessionsUpdate: Equatable, Sendable {
    public let active: [SessionRecord]
    public let archived: [SessionRecord]
    /// The host did not answer this time: the lists are the last good ones (empty when none was ever read), never an empty list the host did not say.
    public let stale: Bool
    /// Both lists were read in this cycle and the host answered: what the terminals' pruning needs to see a session gone for good.
    public let authoritative: Bool
    /// The last update, given again to someone who just began to listen: not a read made for them, so it is not authoritative.
    public let replayed: Bool
    /// When the read began: a list read before something happened cannot say how it came out.
    public let readAt: Date
    /// What the miss of a stale update was (the host did not answer, refused the token, has no sessions service running); nil for an update the host answered.
    public let miss: HostReach?

    public init(
        active: [SessionRecord], archived: [SessionRecord], stale: Bool = false, authoritative: Bool = false, replayed: Bool = false, readAt: Date = Date(), miss: HostReach? = nil
    ) {
        (self.active, self.archived, self.stale, self.authoritative, self.replayed, self.readAt, self.miss) = (active, archived, stale, authoritative, replayed, readAt, miss)
    }

    /// This update given again to someone who just began to listen: not a read made for them, so it is not authoritative.
    public var replayedCopy: SessionsUpdate { SessionsUpdate(active: active, archived: archived, stale: stale, replayed: true, readAt: readAt, miss: miss) }
}

/// The wait before the next read of the sessions: the pace while the host answers, and once for each read in a row that failed, double the last wait
/// (the first miss waits twice the pace: 4 seconds at a pace of 2), up to 10 seconds while someone can see the window (a host restarted by hand shows
/// within that, as the window's own poll did) and up to 30 when nobody can.
func sessionsPollWait(pace: TimeInterval, failures: Int, looking: Bool) -> TimeInterval {
    failures == 0 ? pace : min(pace * Double(1 << min(failures, 5)), looking ? 10 : 30)
}

/// The rules for reading the sessions. The active list is read every time. The archived one every `archivedEvery` seconds (the host builds all of
/// it each time), at once after an archive, a restore or a delete of the app's own (`invalidateArchived`), and when a session leaves the active list
/// without being in the archived one (something other than the app archived or deleted it: the terminals of a session are pruned only once the
/// archived list has answered for it). A host that does not answer changes nothing: the lists stay as they were, and the archived one is read
/// again when it answers; one that fails only on the archived list keeps the archived rows it had.
final class SessionsReader: Sendable {
    private struct State {
        var active: [SessionRecord] = []
        var archived: [SessionRecord] = []
        var archivedAt: Date?
        /// The ids the last active list had: one that is gone from it and is not in the archived list was archived or deleted by something other than the app.
        var activeIds: Set<String> = []
        var invalidated = false
    }

    private let archivedEvery: TimeInterval
    private let now: @Sendable () -> Date
    private let state = Mutex(State())

    init(archivedEvery: TimeInterval = 60, now: @escaping @Sendable () -> Date = { Date() }) {
        self.archivedEvery = archivedEvery
        self.now = now
    }

    /// The archived list is read again at the next `read`, whatever its age. Callable from any thread.
    func invalidateArchived() { state.withLock { $0.invalidated = true } }

    /// One cycle through `list`; the failure is what the host's miss was, for whoever tells it.
    func read(_ list: (Bool) async throws -> [SessionRecord]) async -> (update: SessionsUpdate, failure: Error?) {
        let signpost = Signposts.poll.beginInterval("sessions poll", id: Signposts.poll.makeSignpostID())
        var outcome = "failed"
        defer { Signposts.poll.endInterval("sessions poll", signpost, "\(outcome, privacy: .public)") }
        let started = now()
        let active: [SessionRecord]
        do { active = try await list(false) } catch {
            let last = state.withLock { state in
                state.archivedAt = nil
                return state
            }
            return (SessionsUpdate(active: last.active, archived: last.archived, stale: true, readAt: started), error)
        }
        let (due, invalidated, gone) = state.withLock { state in
            let invalidated = state.invalidated
            state.invalidated = false
            let gone = state.activeIds.subtracting(active.map(\.id)).subtracting(state.archived.map(\.id))
            let aged = state.archivedAt.map { now().timeIntervalSince($0) >= archivedEvery } ?? true
            return (invalidated || !gone.isEmpty || aged, invalidated, gone)
        }
        var refreshed = false
        if due {
            if let listed = try? await list(true) {
                state.withLock {
                    $0.archived = listed
                    $0.archivedAt = now()
                }
                refreshed = true
            } else if invalidated {
                invalidateArchived() // the app asked for a read and it failed: asked again at the next cycle
            }
        }
        let archived = state.withLock { state in
            state.active = active
            // what left the active list is remembered until the archived list has answered for it
            if refreshed || gone.isEmpty { state.activeIds = Set(active.map(\.id)) }
            return state.archived
        }
        outcome = "ok"
        return (SessionsUpdate(active: active, archived: archived, authoritative: refreshed, readAt: started), nil)
    }
}

/// The app's one reader of a sessions service, over the connection its address says (local or remote).
/// One connection is kept for what the app asks again and again (the sessions, a conversation's `events`, the hello's capabilities), so a poll
/// opens no connection and a hello is read once; only requests that return at once go here (the host answers a connection one request at a time): anything that can take long (`send`, `resume`, `usage`, a clone) is an action and keeps its own connection (`SessionsClient`).
/// The sessions are read by one loop for everyone who listens (`sessions()`) and a miss is told once, here. A host that lists `liveUpdates` is subscribed on this connection (to the sessions list while
/// someone listens, and to each session a conversation `follow`s) and pushes a notice when something changed: the loop waits for one and reads when it comes, and otherwise reads every
/// `PollPace.safetySeconds` (a notice is at most once). A host that does not is read at the pace of `PollPace`, as before.
/// The loop does not renew the keep-alive of any session (the host closes an idle one that no request names for ten minutes): a conversation's own `events` do, or its subscription, which names the session for as long as it holds.
public actor SessionsLink {
    private static let links = Mutex<[ServiceAddress: SessionsLink]>([:])

    /// The link for the service at `address`.
    public static func link(for address: ServiceAddress) -> SessionsLink {
        links.withLock { links in
            if let link = links[address] { return link }
            let link = SessionsLink(address: address)
            links[address] = link
            return link
        }
    }

    private let address: ServiceAddress
    private let connection = KeptConnection()
    private let reader: SessionsReader
    private let nap = PollNap()
    private let board: NoticeBoard
    private let subscribing = Serial()
    private let pace: @Sendable () -> TimeInterval
    private let looking: @Sendable () -> Bool
    private let safety: @Sendable (Bool) -> TimeInterval
    private let sleep: (@Sendable (TimeInterval) async -> Void)?
    private let log: @Sendable (String) -> Void
    private var reads: [Bool: (generation: Int, task: Task<[SessionRecord], Error>)] = [:]
    /// Bumped by each `refresh`: a read that began under an older one cannot say how things are after what the refresh was told of.
    private nonisolated let refreshes = Mutex(0)
    private var listeners: [Int: AsyncStream<SessionsUpdate>.Continuation] = [:]
    private var listenerCount = 0
    private var latest: SessionsUpdate?
    private var loop: Task<Void, Never>?
    private var answering = true
    /// The connection the host has been told what to push on, and what it was told; nil when there is none or the host does not push.
    private var live: (connection: ServiceConnection, sent: Subscription)?
    /// A connection whose host refused `subscribe`: its reads go on as polls and it is not asked again.
    private var refused: ServiceConnection?

    /// `sleep` replaces the wait between two reads of the sessions (the tests'); without it the wait is a nap that `refresh` and a notice cut short. `safety` is the wait between two reads of a host that pushes.
    init(
        address: ServiceAddress, archivedEvery: TimeInterval = 60, now: @escaping @Sendable () -> Date = { Date() },
        pace: @escaping @Sendable () -> TimeInterval = { PollPace.shared.seconds }, looking: @escaping @Sendable () -> Bool = { PollPace.shared.looking },
        safety: @escaping @Sendable (Bool) -> TimeInterval = { PollPace.safetySeconds(looking: $0) }, sleep: (@Sendable (TimeInterval) async -> Void)? = nil,
        log: @escaping @Sendable (String) -> Void = { NSLog("Carrier: %@", $0) }
    ) {
        self.address = address
        reader = SessionsReader(archivedEvery: archivedEvery, now: now)
        self.pace = pace
        self.looking = looking
        self.safety = safety
        self.sleep = sleep
        self.log = log
        board = NoticeBoard(nap: nap)
    }

    /// What the sessions were at the last read, then each read after it, until the task that iterates ends. The first one listening starts the reads
    /// and the last one stops them.
    public func sessions() -> AsyncStream<SessionsUpdate> {
        let (stream, continuation) = AsyncStream.makeStream(of: SessionsUpdate.self, bufferingPolicy: .bufferingNewest(1))
        let id = listenerCount
        listenerCount += 1
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.stopListening(id) } }
        if let latest { continuation.yield(latest.replayedCopy) }
        if loop == nil { loop = Task { await self.run() } }
        return stream
    }

    private func stopListening(_ id: Int) {
        listeners[id] = nil
        if listeners.isEmpty {
            loop?.cancel()
            loop = nil
            nap.wake()
            Task { await resubscribe() }
        }
    }

    /// Reads the sessions now and not at the end of the wait; with `archived`, the archived list too (after an archive, a restore or a delete).
    /// A wake that comes while a read is under way makes the next wait return at once.
    public nonisolated func refresh(archived: Bool) {
        refreshes.withLock { $0 += 1 }
        if archived { reader.invalidateArchived() }
        nap.wake()
    }

    private func run() async {
        var failures = 0
        while Task.isCancelled == false {
            var (update, failure) = await reader.read { try await self.list(archived: $0) }
            if Task.isCancelled { return }
            if update.stale {
                update = SessionsUpdate(active: update.active, archived: update.archived, stale: true, readAt: update.readAt, miss: failure.map(hostReach(failedWith:)) ?? .unreachable)
            }
            if update.stale {
                failures += 1
                // a host that is not there yet, or goes away, is not an event: the first miss after an answer is said, the rest are not
                if answering, let failure { log("the sessions service does not answer, asking again in a while: \(failure)") }
                answering = false
            } else {
                failures = 0
                answering = true
            }
            publish(update)
            // a host that pushes is waited for, and a read that failed backs off as before: its connection is gone, and the next read opens one and subscribes again
            var waitsForNotices = false
            if failures == 0 { waitsForNotices = await isLive(sessions: true) }
            let wait = waitsForNotices ? safety(looking()) : sessionsPollWait(pace: pace(), failures: failures, looking: looking())
            board.setIdleLive(waitsForNotices)
            if let sleep { await sleep(wait) } else { await nap.sleep(seconds: wait) }
            board.setIdleLive(false)
        }
    }

    /// A miss is told once, with the last lists that were good: the ones after it add nothing (unless the host now says something else, as a refusal after silence), and what is told is never an empty list for a host that did not answer.
    private func publish(_ update: SessionsUpdate) {
        if update.stale, latest?.stale == true, latest?.miss == update.miss { return }
        latest = update
        for listener in listeners.values { listener.yield(update) }
    }

    /// The sessions the host lists, active or archived. Two asks at the same time share one request, unless a `refresh` came between them: the read
    /// that began before it still answers its own callers, and the ask after it makes a read of its own.
    public func list(archived: Bool) async throws -> [SessionRecord] {
        let generation = refreshes.withLock { $0 }
        if let read = reads[archived], read.generation == generation { return try await read.task.value }
        let read = Task<[SessionRecord], Error> {
            defer { if reads[archived]?.generation == generation { reads[archived] = nil } }
            let reply: SessionsListReply = try await self.read("list", requires: .list, fields: ",\"archived\":\(archived)")
            return reply.sessions
        }
        reads[archived] = (generation, read)
        return try await read.value
    }

    /// One request the host said it can answer, on the kept connection, decoded into `Reply`.
    public func read<Reply: Decodable & Sendable>(
        _ command: String, requires capability: Capability, fields: String = "", also: [(capability: Capability, fields: String)] = [], timeout: TimeInterval = 5
    ) async throws -> Reply {
        try await connection.perform(address) { connection in
            try await self.prepare(connection)
            return try await sessionsExchange(connection, command, requires: capability, fields: fields, also: also, timeout: timeout)
        }
    }

    /// What the hello of the kept connection said the host can do: read once, when the connection was opened.
    public func capabilities() async throws -> Set<Capability> {
        try await connection.perform(address) { await $0.capabilities }
    }

    /// The version the hello of the kept connection said, if it said one: read once, when the connection was opened.
    public func hostVersion() async throws -> String? {
        try await connection.perform(address) { await $0.hello.version }
    }

    // MARK: live updates (capability `liveUpdates`)

    /// What a connection is told to push: the sessions list's changes while someone listens, and the new events of each session a conversation follows.
    struct Subscription: Equatable {
        var sessions: Bool
        var ids: [String]
        /// The host's offers (capability `offers`): left out of the request, which a host that lacks the capability would refuse, unless wanted.
        var offers = false
        /// The host's projects list (capability `projectsNotices`): left out of the request, which a host that lacks the capability would refuse, unless wanted.
        var projects = false

        var fields: String { ",\"sessions\":\(sessions),\"sessionIds\":[" + ids.map(jsonString).joined(separator: ",") + "]" + (offers ? ",\"offers\":true" : "") + (projects ? ",\"projects\":true" : "") }
    }

    private func wanted(on connection: ServiceConnection) async -> Subscription {
        let capabilities = await connection.capabilities
        return Subscription(sessions: loop != nil, ids: board.ids, offers: board.watchesOffers && capabilities.contains(.offers), projects: board.watchesProjects && capabilities.contains(.projectsNotices))
    }

    /// Whether the host pushes on the connection in use (the one it was told what to push on, still open), and, with `sessions`, pushes the sessions list's changes.
    private func isLive(sessions: Bool) async -> Bool {
        guard let live, sessions == false || live.sent.sessions else { return false }
        return await live.connection.isOpen
    }

    /// Before each read: a host that lists `liveUpdates` is told what to push on this connection, when it is a new one (the host forgets the set with the connection) or when the set changed.
    /// A host that does not list it ends the streams of the conversations that follow, so they read on a timer again.
    private func prepare(_ connection: ServiceConnection) async throws {
        guard await connection.capabilities.contains(.liveUpdates) else {
            live = nil
            board.finishAll()
            return
        }
        try await subscribing.run { try await self.subscribe(on: connection) }
    }

    private func subscribe(on connection: ServiceConnection) async throws {
        let wanted = await wanted(on: connection)
        let sent = live?.connection === connection ? live?.sent : nil
        guard sent != wanted, connection !== refused else { return }
        // a connection nobody asked anything of has nothing to push
        if sent == nil, wanted.sessions == false, wanted.ids.isEmpty, wanted.offers == false, wanted.projects == false { return }
        if sent == nil {
            await connection.observe(notice: { [board] in board.route($0) }, ended: { [board] in board.connectionEnded() })
        }
        do {
            let reply: SubscribeReply = try await sessionsExchange(connection, "subscribe", requires: .liveUpdates, fields: wanted.fields)
            live = (connection, wanted)
            // for a session that was not subscribed on this connection before, the answer closes the gap between its conversation's last read and now (the rev of the list is not used: it restarts with the service)
            board.deliver(reply.cursors.filter { sent?.ids.contains($0.key) != true })
            // the same for the projects: what the host holds now closes the gap since the watcher's last read, and is nothing to read when it is the revision the watcher holds
            if wanted.projects, sent?.projects != true, let rev = reply.projectsRev { board.deliver(projects: rev) }
        } catch ControlError.remote(let reason) {
            log("the sessions service refused to push changes, reading on a timer: \(reason)")
            refused = connection
            live = nil
        }
    }

    /// After the set changed (a conversation closed, the last listener left): tells the host, when it is pushing.
    private func resubscribe() async {
        guard live != nil else { return }
        do { try await connection.perform(address) { try await self.prepare($0) } } catch {
            log("could not change what the sessions service pushes: \(error)")
        }
    }

    /// One element (the session's latest event cursor, which may repeat) each time its host says the session changed, for as long as the stream is iterated; the subscription names the session in the host, so a
    /// conversation that follows reads no `events` to keep it awake. nil for a host that does not push, one that refuses, a session beyond the 50 a connection takes, or one that cannot be asked now:
    /// the conversation then reads on a timer. The stream ends when the host stops pushing.
    public func follow(_ id: String) async -> AsyncStream<Int>? {
        guard (try? await capabilities())?.contains(.liveUpdates) == true else { return nil }
        let (stream, continuation) = AsyncStream.makeStream(of: Int.self, bufferingPolicy: .bufferingNewest(1))
        guard let token = board.add(id, continuation) else { return nil }
        continuation.onTermination = { [weak self] _ in Task { await self?.unfollow(id, token) } }
        do { try await connection.perform(address) { try await self.prepare($0) } } catch {
            continuation.finish()
            return nil
        }
        guard await isLive(sessions: false), live?.sent.ids.contains(id) == true else {
            continuation.finish()
            return nil
        }
        return stream
    }

    private func unfollow(_ id: String, _ token: Int) async {
        board.remove(id, token)
        await resubscribe()
    }

    /// One element (the revision the host's offers now have) each time the host says its agents or accounts changed, for as long as the stream is iterated: the host is told on this connection, as for the sessions.
    /// nil for a host that does not push them, one that refuses, or one that cannot be asked now; the caller then reads `offers` on a timer. The stream ends when the host stops pushing.
    public func offerNotices() async -> AsyncStream<String>? {
        await revisions(of: .offers, wanted: \.offers, watch: { board.watchOffers($0) }, unwatch: { [board] in board.unwatchOffers($0) })
    }

    /// One element (the revision the host's projects list has) each time the host says it changed, and when a connection is subscribed to it, for as long as the stream is iterated: the caller reads `listProjects` when it is not the
    /// revision it holds. The host is told on this connection, as for the sessions and the offers. nil for a host that does not push them (its hello lacks `projectsNotices` or `liveUpdates`), one that refuses, or one that cannot be
    /// asked now; the caller then reads on a timer. The stream ends when the host stops pushing.
    public func projectNotices() async -> AsyncStream<String>? {
        await revisions(of: .projectsNotices, wanted: \.projects, watch: { board.watchProjects($0) }, unwatch: { [board] in board.unwatchProjects($0) })
    }

    /// The stream of the revisions a topic says, for a host that lists `liveUpdates` and `capability`; `watch` registers it on the board and `unwatch` takes it off when it ends, and the host is told what to push before it is returned.
    private func revisions(of capability: Capability, wanted: KeyPath<Subscription, Bool>, watch: (AsyncStream<String>.Continuation) -> Int, unwatch: @escaping @Sendable (Int) -> Void) async -> AsyncStream<String>? {
        guard let capabilities = try? await capabilities(), capabilities.contains(.liveUpdates), capabilities.contains(capability) else { return nil }
        let (stream, continuation) = AsyncStream.makeStream(of: String.self, bufferingPolicy: .bufferingNewest(1))
        let token = watch(continuation)
        continuation.onTermination = { [weak self] _ in
            unwatch(token)
            Task { await self?.resubscribe() }
        }
        do { try await connection.perform(address) { try await self.prepare($0) } } catch {
            continuation.finish()
            return nil
        }
        guard await isLive(sessions: false), live?.sent[keyPath: wanted] == true else {
            continuation.finish()
            return nil
        }
        return stream
    }
}
