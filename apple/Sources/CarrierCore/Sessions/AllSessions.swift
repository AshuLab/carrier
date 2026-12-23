import Foundation
import Observation
import Synchronization

/// One host's sessions as the app holds them (docs/adr/server/0077): its rows, each carrying the host, and what is known of how good they are.
public struct HostSessions: Equatable {
    /// `ServerChoice.id` of the host.
    public let host: String
    /// What the host answered at its last look.
    public var reach: HostReach
    /// Whether the host has given a list at least once: until then the lists are empty because nothing was read, not because the host has no sessions.
    public var read: Bool
    /// The host did not answer at its last read: the rows are the last good ones, and no more than that.
    public var stale: Bool
    /// The update that brought these rows read both lists in one cycle and the host answered, which is what says a session is gone for good.
    public var authoritative: Bool
    public var active: [SessionRow]
    public var archived: [SessionRow]
    /// Unsent New session drafts kept on this host (ADR 0110), newest first.
    public var newDrafts: [NewSessionDraftRow]
    /// When the rows were last read from the host; nil while none was.
    public var answeredAt: Date?
    /// Which address of the host the rows were read at (`HostConnection.addressEpoch`): a change says that what was kept of the host before is not its list now.
    public var epoch: Int
    /// The rows are the ones kept on disk: the host has not answered a list in this run.
    public var kept: Bool

    public init(
        host: String, reach: HostReach = .reading, read: Bool = false, stale: Bool = false, authoritative: Bool = false, active: [SessionRow] = [], archived: [SessionRow] = [],
        newDrafts: [NewSessionDraftRow] = [], answeredAt: Date? = nil, epoch: Int = 0, kept: Bool = false
    ) {
        (self.host, self.reach, self.read, self.stale, self.authoritative, self.active, self.archived, self.newDrafts) = (host, reach, read, stale, authoritative, active, archived, newDrafts)
        self.answeredAt = answeredAt
        self.epoch = epoch
        self.kept = kept
    }

    /// Active, then archived.
    public var rows: [SessionRow] { active + archived }

    /// Whether what is missing from these rows may be forgotten (a terminal, a mark of what was seen): only a list that was read in full and is not stale says a session is gone. A host that does not answer never does.
    public var canPrune: Bool { read && authoritative && stale == false }
}

/// The sessions of every host, each row with its host (docs/adr/server/0077): built on the app's host connections, it keeps each host's last list, so a host that fails keeps its last good rows (marked
/// stale) and never blanks another, and a host that is removed takes its rows with it. It starts nothing: the connections are started by the app.
@MainActor @Observable public final class AllSessions {
    public static let shared = AllSessions(connections: .shared)

    private struct Held {
        var active: [SessionRow]
        var archived: [SessionRow]
        var newDrafts: [NewSessionDraftRow]
        var read: Bool
        var stale: Bool
        var authoritative: Bool
        var answeredAt: Date?
        var epoch = 0
        var kept = false
    }

    @ObservationIgnored private let connections: HostConnections
    private var held: [String: Held] = [:]
    @ObservationIgnored private let feeds = Mutex<[String: Task<Void, Never>]>([:])
    @ObservationIgnored private var listeners: [Int: AsyncStream<HostSessions>.Continuation] = [:]
    @ObservationIgnored private var listenerCount = 0
    /// The hosts the listeners were last told have no list because they are a duplicate (`HostConnections.duplicates`).
    @ObservationIgnored private var told: Set<String> = []

    public init(connections: HostConnections) {
        self.connections = connections
        follow()
    }

    deinit { feeds.withLock { $0.values.forEach { $0.cancel() } } }

    // MARK: - What is held

    /// Every host's sessions, This Mac first: the order of the connections, a host that is the same server as an earlier one left out (`HostConnections.shown`).
    public var hosts: [HostSessions] { connections.shown.map(state(of:)) }

    /// The sessions of one host; nil for a host that is not connected or is the same server as an earlier one.
    public func host(_ id: String) -> HostSessions? { connections.shown.first { $0.id == id }.map(state(of:)) }

    /// The rows of one host, active then archived; none for a host that is not connected or has not answered.
    public func entries(forHost id: String) -> [SessionRow] { host(id)?.rows ?? [] }

    /// How each host stands, for the lists that draw it (docs/adr/server/0078): This Mac first, then the registry's order.
    public var labels: [HostLabel] {
        connections.shown.map { connection in
            let held = state(of: connection)
            // a server the app does not talk to (its protocol) or that wants a token does not answer, and says why
            let standing = ServerStanding(of: connection)
            let problem: ServerStanding? = switch standing {
            case .needsToken, .blocked, .needsUpdate: standing
            default: nil
            }
            return HostLabel(
                id: connection.id, name: connection.name, icon: connection.icon, status: HostLabel.status(reach: connection.reach, stale: held.stale), answeredAt: held.answeredAt, hidden: connection.isHidden, problem: problem
            )
        }
    }

    /// The active sessions of every host, newest first; a tie goes to the host listed first.
    public var active: [SessionRow] { merged(hosts.map(\.active)) }

    /// The archived sessions of every host, in the same order.
    public var archived: [SessionRow] { merged(hosts.map(\.archived)) }

    /// The unsent New session drafts of every host, newest first (ADR 0110).
    public var newDrafts: [NewSessionDraftRow] {
        let tagged = hosts.enumerated().flatMap { place, host in host.newDrafts.enumerated().map { (place, $0.offset, $0.element) } }
        return tagged.sorted { ($0.2.updatedAt, $1.0, $1.1) > ($1.2.updatedAt, $0.0, $0.1) }.map(\.2)
    }

    /// A New session draft by its key; nil when its host is not connected or does not list it.
    public func newDraft(for key: DraftKey) -> NewSessionDraftRow? {
        host(key.host)?.newDrafts.first { $0.record.id == key.id }
    }

    /// A session by its key; nil when its host is not connected or does not list it.
    public func row(for key: SessionKey) -> SessionRow? {
        host(key.host)?.rows.first { $0.id == key.id }
    }

    private func merged(_ lists: [[SessionRow]]) -> [SessionRow] {
        let tagged = lists.enumerated().flatMap { place, rows in rows.enumerated().map { (place, $0.offset, $0.element) } }
        return tagged.sorted { ($0.2.sortedAt, $1.0, $1.1) > ($1.2.sortedAt, $0.0, $0.1) }.map(\.2)
    }

    private func state(of connection: HostConnection) -> HostSessions {
        // a host that was given a new address forgot what it had read: what was held of the old address is not its list
        let kept = connection.sessions == nil ? nil : held[connection.id]
        return HostSessions(
            host: connection.id, reach: connection.reach, read: kept?.read ?? false, stale: kept?.stale ?? false, authoritative: kept?.authoritative ?? false,
            active: kept?.active ?? [], archived: kept?.archived ?? [], newDrafts: kept?.newDrafts ?? [], answeredAt: kept?.answeredAt, epoch: connection.addressEpoch, kept: kept?.kept ?? false
        )
    }

    // MARK: - What changed

    /// What each host that has been read holds now (not authoritative: nothing was read for the listener), then each change of a host's sessions as it happened (a stale one included, and with the
    /// `authoritative` of that update). What acts on a read (the pruning) listens here, since the state alone cannot say which update was
    /// authoritative. What a host stops being is told at once too, as a change with `read` false and no rows: a host that was removed (`HostSessions(host:)`, as the connections no longer hold it) and a host
    /// given a new address (its `epoch` is the new one), so a listener that keeps a memory of the host (the notification watcher) forgets it when it happens and not at the next update of some host.
    public func updates() -> AsyncStream<HostSessions> {
        let (stream, continuation) = AsyncStream.makeStream(of: HostSessions.self, bufferingPolicy: .unbounded)
        let key = listenerCount
        listenerCount += 1
        listeners[key] = continuation
        continuation.onTermination = { [weak self] _ in Task { @MainActor in self?.listeners[key] = nil } }
        for host in hosts where host.read {
            var replayed = host
            replayed.authoritative = false
            continuation.yield(replayed)
        }
        return stream
    }

    private func follow() {
        sync()
        withObservationTracking {
            _ = connections.connections
            // a new address is told as it happens, not at the host's next read
            for connection in connections.connections { _ = connection.addressEpoch }
            // the id of a host that arrives late, or changes, makes it a duplicate or not
            _ = connections.duplicates
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow() }
        }
    }

    /// Follows each connection there is and lets go of the ones that went, with their rows.
    private func sync() {
        let present = Set(connections.connections.map(\.id))
        for connection in connections.connections where feeds.withLock({ $0[connection.id] }) == nil {
            let id = connection.id
            let task = Task { @MainActor [weak self, weak connection] in
                guard let stream = connection?.updates() else { return }
                for await update in stream {
                    guard let self else { return }
                    apply(update, host: id)
                }
            }
            feeds.withLock { $0[id] = task }
        }
        for (id, task) in feeds.withLock({ $0 }) where present.contains(id) == false {
            task.cancel()
            feeds.withLock { $0[id] = nil }
            held[id] = nil
            // a host that is gone says nothing more: its listeners are told it has no list now
            publish(HostSessions(host: id))
        }
        // what was read at a host's old address is not its list at the new one: start over and say so
        for connection in connections.connections where held[connection.id].map({ $0.epoch != connection.addressEpoch }) ?? false {
            held[connection.id] = nil
            if connections.duplicates[connection.id] == nil { publish(state(of: connection)) }
        }
        // a host that turned out to be the same server as an earlier one is told to the listeners as gone, and one that stops being it gets its rows back
        let hidden = Set(connections.duplicates.keys)
        for id in hidden.subtracting(told) where present.contains(id) { publish(HostSessions(host: id)) }
        for id in told.subtracting(hidden) {
            if let connection = connections.connection(for: id), held[id] != nil { publish(state(of: connection)) }
        }
        told = hidden
    }

    private func apply(_ update: SessionsUpdate, host id: String) {
        // an update at a new address starts the host's list over: nothing read at the old one is kept, so a stale answer does not pass for a good list
        if let connection = connections.connection(for: id), held[id]?.epoch != connection.addressEpoch { held[id] = nil }
        var rows = sessionRows(update.active + update.archived, host: id)
        // the rows of a host that did not answer are the last good ones, and say so
        for index in rows.indices { rows[index].stale = update.stale }
        let known = held[id]?.read ?? false
        // rows from disk that nothing has been asked about are no failure of the host: its status is the connection's
        let failed = update.stale && (update.kept == false || update.miss != nil)
        let drafts = update.newDrafts.map { NewSessionDraftRow(host: id, record: $0, stale: update.stale) }
        held[id] = Held(
            active: Array(rows.prefix(update.active.count)), archived: Array(rows.dropFirst(update.active.count)), newDrafts: drafts, read: known || update.stale == false || update.kept, stale: failed,
            authoritative: update.authoritative && update.stale == false, answeredAt: update.stale && update.kept == false ? held[id]?.answeredAt : update.readAt,
            epoch: connections.connection(for: id)?.addressEpoch ?? 0, kept: update.kept
        )
        if let connection = connections.connection(for: id), connections.duplicates[id] == nil { publish(state(of: connection)) }
    }

    private func publish(_ change: HostSessions) {
        for listener in listeners.values { listener.yield(change) }
    }
}
