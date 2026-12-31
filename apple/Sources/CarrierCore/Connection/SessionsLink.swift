import Foundation
import Synchronization

// The app's reads of the sessions service (docs/macos/sessions.md#how-the-app-reads-the-sessions-service): one connection kept for the socket, one place where a miss is told, and the sessions
// list read once for everyone who wants it.

/// The app's one reader of a sessions service, over the connection its address says (local or remote).
/// One connection is kept for what the app asks again and again (the sessions, a conversation's `events`, the hello's version), so a read
/// opens no connection and a hello is read once; only requests that return at once go here (the host answers a connection one request at a time): anything that can take long (`send`, `resume`, `usage`, a clone) is an action and keeps its own connection (`SessionsClient`). A file goes here too, in chunks that return at once (`upload`).
/// The sessions are read by one loop for everyone who listens (`sessions()`) and a miss is told once, here. The host is subscribed on this connection (to the sessions list while
/// someone listens, and to each session a conversation `follow`s) and pushes a notice when something changed: the loop waits for one and reads when it comes, and otherwise reads every
/// `PollPace.safetySeconds` (a notice is at most once). While the host is not pushing on the connection (it is new, it dropped or the host did not answer), the read waits at the pace of `PollPace` and backs off while the host does not answer.
/// A read that fails in under 10 s, once, after the host was answering is made again at once, and only a second failure is told. `recover` is for what may have killed the socket unseen (a wake, a change of network, the phone back from the background).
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

    private nonisolated let heldOffers = Mutex<HostOffers?>(nil)
    nonisolated var offers: HostOffers? { heldOffers.withLock { $0 } }

    func hold(_ offers: HostOffers) { heldOffers.withLock { $0 = offers } }

    func keep(in lists: HostListsCache?) {
        self.lists = lists
        keptLists = [:]
    }

    /// Reads `offers`, and keeps the line.
    func readOffers() async throws -> HostOffers {
        let read: Lined<OffersReply> = try await self.read("offers")
        if let line = read.line { lists?.save(line, as: .offers) }
        hold(read.reply.offers)
        return read.reply.offers
    }

    private func keepList(_ read: Lined<SessionsListReply>, as name: HostListsCache.Name) {
        guard let lists, let line = read.line else { return }
        if keptLists[name] == read.reply, lists.touch(name) { return }
        keptLists[name] = read.reply
        lists.save(line, as: name)
    }

    let address: ServiceAddress
    let connection = KeptConnection()
    private let reader: SessionsReader
    private let nap = PollNap()
    let board: NoticeBoard
    private let subscribing = Serial()
    let uploads = Serial()
    private let now: @Sendable () -> Date
    private let pace: @Sendable () -> TimeInterval
    private let looking: @Sendable () -> Bool
    private let safety: @Sendable (Bool) -> TimeInterval
    private let sleep: (@Sendable (TimeInterval) async -> Void)?
    private let log: @Sendable (String) -> Void
    private var reads: [Bool: (generation: Int, task: Task<(sessions: [SessionRecord], newDrafts: [NewSessionDraftRecord]), Error>)] = [:]
    /// Bumped by each `refresh`: a read that began under an older one cannot say how things are after what the refresh was told of.
    private nonisolated let refreshes = Mutex(0)
    private var listeners: [Int: AsyncStream<SessionsUpdate>.Continuation] = [:]
    private var listenerCount = 0
    private var latest: SessionsUpdate?
    /// Where what this host answers is kept; nil unless the app asked (`HostConnections.keepLists`).
    private var lists: HostListsCache?
    private var keptLists: [HostListsCache.Name: SessionsListReply] = [:]
    private var loop: Task<Void, Never>?
    private var answering = true
    /// The reads in a row that were told as missed: what the back-off doubles on.
    private var failures = 0
    /// The connection the host has been told what to push on, and what it was told; nil when there is none or the host does not push.
    var live: (connection: ServiceConnection, sent: Subscription)?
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
        self.now = now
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

    /// Cuts the current wait short and starts the back-off again. The kept connection is probed, or with `replacing` ended, so that the next read opens another.
    public func recover(replacing: Bool) async {
        failures = 0
        if replacing { await connection.reset() } else { await connection.probe() }
        nap.wake()
    }

    /// Ends the connection of a host the app no longer has at this address; what still waits on it opens no other.
    public func letGo() async { await connection.letGo() }

    private func pause(_ seconds: TimeInterval) async {
        if let sleep { await sleep(seconds) } else { await nap.sleep(seconds: seconds) }
    }

    private func run() async {
        failures = 0
        var retried = false
        while Task.isCancelled == false {
            var (update, failure) = await reader.readWithDrafts { try await self.listPage(archived: $0) }
            if Task.isCancelled { return }
            // one broken connection or slow answer is not yet a host that does not answer; a hello that ran out of its 15 s is told at once, or a dead host takes twice as long to be told
            if retried == false, latest?.stale == false, now().timeIntervalSince(update.readAt) < 10, let error = failure as? ControlError, error == .closed || error == .timeout || error == .remote(.serverUnanswered) {
                retried = true
                await pause(0.25)
                continue
            }
            retried = false
            if update.stale {
                update = SessionsUpdate(active: update.active, archived: update.archived, newDrafts: update.newDrafts, stale: true, readAt: update.readAt, miss: failure.map(hostReach(failedWith:)) ?? .unreachable)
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
            board.setIdleLive(waitsForNotices)
            // the connection can end between the look and the flag, and its end then wakes nobody: it is looked at again once the flag is up, so that an end from now on wakes the wait and an end before it is seen here
            if waitsForNotices, await isLive(sessions: true) == false {
                waitsForNotices = false
                board.setIdleLive(false)
            }
            let wait = waitsForNotices ? safety(looking()) : sessionsPollWait(pace: pace(), failures: failures, looking: looking())
            await pause(wait)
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
        try await listPage(archived: archived).sessions
    }

    private func listPage(archived: Bool) async throws -> (sessions: [SessionRecord], newDrafts: [NewSessionDraftRecord]) {
        let generation = refreshes.withLock { $0 }
        if let read = reads[archived], read.generation == generation { return try await read.task.value }
        let read = Task<(sessions: [SessionRecord], newDrafts: [NewSessionDraftRecord]), Error> {
            defer { if reads[archived]?.generation == generation { reads[archived] = nil } }
            let read: Lined<SessionsListReply> = try await self.read("list", fields: ",\"archived\":\(archived)")
            keepList(read, as: archived ? .archived : .active)
            return (read.reply.sessions, read.reply.newDrafts)
        }
        reads[archived] = (generation, read)
        return try await read.value
    }

    /// One request on the kept connection, decoded into `Reply`.
    public func read<Reply: Decodable & Sendable>(_ command: String, fields: String = "", timeout: TimeInterval = 5) async throws -> Reply {
        try await connection.perform(address) { connection in
            try await self.prepare(connection)
            return try await sessionsExchange(connection, command, fields: fields, timeout: timeout)
        }
    }

    /// Whether the host answers: its hello can be read on the kept connection.
    public func answers() async -> Bool {
        (try? await connection.perform(address) { _ in true }) == true
    }

    /// The version the hello of the kept connection said, if it said one: read once, when the connection was opened.
    public func hostVersion() async throws -> String? {
        try await connection.perform(address) { await $0.hello.version }
    }

    // MARK: live updates

    /// What a connection is told to push: the sessions list's changes while someone listens, and the new events of each session a conversation follows.
    struct Subscription: Equatable {
        var sessions: Bool
        var ids: [String]
        /// The host's offers, left out of the request unless wanted.
        var offers = false
        /// The host's projects list, left out of the request unless wanted.
        var projects = false
        /// The host's `engine.json`, left out of the request unless wanted.
        var engineConfig = false
        /// The sessions whose folders the host says changes of: no session is kept awake for it.
        var files: [String] = []

        var fields: String {
            ",\"sessions\":\(sessions),\"sessionIds\":[" + ids.map(jsonString).joined(separator: ",") + "]" + (offers ? ",\"offers\":true" : "") + (projects ? ",\"projects\":true" : "") + (engineConfig ? ",\"engineConfig\":true" : "")
                + (files.isEmpty ? "" : ",\"fileSessionIds\":[" + files.map(jsonString).joined(separator: ",") + "]")
        }
    }

    private var wanted: Subscription {
        Subscription(sessions: loop != nil, ids: board.ids, offers: board.watchesOffers, projects: board.watchesProjects, engineConfig: board.watchesEngineConfig, files: board.fileIds)
    }

    /// Whether the host pushes on the connection in use (the one it was told what to push on, still open), and, with `sessions`, pushes the sessions list's changes.
    func isLive(sessions: Bool) async -> Bool {
        guard let live, sessions == false || live.sent.sessions else { return false }
        return await live.connection.isOpen
    }

    /// Before each read: the host is told what to push on this connection, when it is a new one (the host forgets the set with the connection) or when the set changed.
    func prepare(_ connection: ServiceConnection) async throws {
        try await subscribing.run { try await self.subscribe(on: connection) }
    }

    private func subscribe(on connection: ServiceConnection) async throws {
        let wanted = wanted
        let sent = live?.connection === connection ? live?.sent : nil
        guard sent != wanted, connection !== refused else { return }
        // a connection nobody asked anything of has nothing to push
        if sent == nil, wanted.sessions == false, wanted.ids.isEmpty, wanted.offers == false, wanted.projects == false, wanted.engineConfig == false, wanted.files.isEmpty { return }
        if sent == nil {
            await connection.observe(notice: { [board] in board.route($0) }, ended: { [board] in board.connectionEnded() })
        }
        let noticed = board.projectNotices
        let engineNoticed = board.engineConfigNotices
        do {
            let reply: SubscribeReply = try await sessionsExchange(connection, "subscribe", fields: wanted.fields)
            live = (connection, wanted)
            // for a session that was not subscribed on this connection before, the answer closes the gap between its conversation's last read and now (the rev of the list is not used: it restarts with the service)
            board.deliver(reply.cursors.filter { sent?.ids.contains($0.key) != true })
            // and the files: what changed since the explorer's last read, or while the connection was down, is read again
            board.deliver(files: wanted.files.filter { sent?.files.contains($0) != true })
            // the same for the projects: what the host holds now closes the gap since the watcher's last read, and is nothing to read when it is the revision the watcher holds
            // unless a notice came after the host answered (it is read before this runs, and its revision is newer than the answer's, which would take its place in the watcher's buffer)
            if wanted.projects, sent?.projects != true, let rev = reply.projectsRev, board.projectNotices == noticed { board.deliver(projects: rev) }
            // and the engine config, with the same rule
            if wanted.engineConfig, sent?.engineConfig != true, let rev = reply.engineConfigRev, board.engineConfigNotices == engineNoticed { board.deliver(engineConfig: rev) }
        } catch ControlError.remote(let reason) {
            log("the sessions service refused to push changes: \(reason)")
            refused = connection
            live = nil
        }
    }

    /// After the set changed (a conversation closed, the last listener left): tells the host, when it is pushing.
    func resubscribe() async {
        // on the live connection only: a host that was let go is not connected to again just to be told less
        guard let live, await live.connection.isOpen else { return }
        do { try await prepare(live.connection) } catch {
            log("could not change what the sessions service pushes: \(error)")
        }
    }

    /// One element (the session's latest event cursor, which may repeat) each time its host says the session changed, for as long as the stream is iterated; the subscription names the session in the host, so a
    /// conversation that follows reads no `events` to keep it awake. nil for a host that refuses, a session beyond the 50 a connection takes, or one that cannot be asked now:
    /// the conversation then asks again at its next round. The stream ends when the host stops pushing.
    public func follow(_ id: String) async -> AsyncStream<Int>? {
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
}
