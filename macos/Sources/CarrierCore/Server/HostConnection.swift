import Foundation
import Observation
import Synchronization

/// Where a host's sessions service is, for the client of its connection: a remote host's address is fixed when the connection is made or edited (the token read once, not at
/// each request) and This Mac's is worked out at each request, as the Carrier folder may change. Neither reads which server is in use.
final class HostAddress: Sendable {
    private let remote = Mutex<ServiceAddress?>(nil)
    private let local: @Sendable () -> ServiceAddress

    init(remote: ServiceAddress?, local: @escaping @Sendable () -> ServiceAddress) {
        self.local = local
        self.remote.withLock { $0 = remote }
    }

    var current: ServiceAddress { remote.withLock { $0 } ?? local() }
    var isRemote: Bool { remote.withLock { $0 != nil } }

    func set(remote address: ServiceAddress) { remote.withLock { $0 = address } }
}

/// What the app keeps of one registered host (docs/adr/server/0075): a client bound to that host's address and to no other, what the host last answered, and its sessions as of the
/// last read. The sessions are read by the one reader the address has (`SessionsLink`) at the app's pace (`PollPace`, with the back-off of `sessionsPollWait` while the host does
/// not answer), so a host that is down, refuses the token or is older is told for itself and costs another host nothing. It starts nothing on a remote host; This Mac's service is
/// started by the app's launcher, which this reads and does not replace.
@MainActor @Observable public final class HostConnection: Identifiable {
    /// The registry's id of the host: `ServerChoice.id`.
    public nonisolated let id: String
    /// The registry's record of the host as it is now; a rename or a new icon changes it in place.
    public private(set) var choice: ServerChoice
    /// What the host answered; `reading` until it has.
    public private(set) var reach = HostReach.reading
    /// The sessions as of the last read, with `stale` set when the host did not answer that time; nil until the first read.
    public private(set) var sessions: SessionsUpdate?
    /// The `serverId` of the host's `GET /info`, read when it connects; nil for This Mac and while it is not said.
    public private(set) var serverId: String?
    /// The client of this host's sessions service: it talks to this host whichever server is in use.
    @ObservationIgnored public let client: SessionsClient

    @ObservationIgnored private let address: HostAddress
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var asking: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var listeners: [Int: AsyncStream<SessionsUpdate>.Continuation] = [:]
    @ObservationIgnored private var listenerCount = 0

    init(choice: ServerChoice, address: HostAddress, links: @escaping @Sendable (ServiceAddress) -> SessionsLink) {
        id = choice.id
        self.choice = choice
        self.address = address
        client = SessionsClient(address: { address.current }, links: links)
    }

    /// The key of a session of this host (docs/adr/server/0077).
    public func key(for sessionId: String) -> SessionKey { SessionKey(host: id, id: sessionId) }

    public var isLocal: Bool { choice.isLocal }
    public var name: String { choice.displayName() }

    /// The icon the person gave a remote host; This Mac's is the Carrier mark.
    public var icon: HostIcon {
        if case .remote(let record) = choice { record.icon } else { .carrier }
    }

    /// Whether `start` was called and `stop` was not.
    public var isStarted: Bool { started }

    /// The sessions as of the last read now and after each read, until the task that iterates ends: the connection's own stream, which outlives a change of the host's address.
    public func updates() -> AsyncStream<SessionsUpdate> {
        let (stream, continuation) = AsyncStream.makeStream(of: SessionsUpdate.self, bufferingPolicy: .bufferingNewest(1))
        let key = listenerCount
        listenerCount += 1
        listeners[key] = continuation
        continuation.onTermination = { [weak self] _ in Task { @MainActor in self?.listeners[key] = nil } }
        if let sessions { continuation.yield(sessions.replayedCopy) }
        return stream
    }

    /// Begins reading the host's sessions. A second call does nothing.
    public func start() {
        started = true
        guard reading == nil else { return }
        let client = client
        reading = Task { [weak self] in
            for await update in await client.sessionUpdates() {
                guard let self else { return }
                await apply(update)
            }
        }
    }

    /// Stops reading; what was last read stays. A second call does nothing.
    public func stop() {
        started = false
        reading?.cancel()
        reading = nil
        asking?.cancel()
        asking = nil
    }

    /// Looks at the host again now, showing it as being read meanwhile: what Check again asks. The host answers a list, so this is a real round trip and not the hello kept from before.
    public func check() async {
        let target = address.current
        reach = .reading
        let answer = await look()
        guard target == address.current else { return }
        reach = answer
        if case .connected = answer { readServerId() }
        client.refreshSessions(archived: false)
    }

    private func look() async -> HostReach {
        do {
            _ = try await client.list(archived: false)
            return .connected(version: try await client.hostVersion())
        } catch {
            return hostReach(failedWith: error)
        }
    }

    /// The registry changed this host: a new name or icon is taken in place, and a new address or token makes it a host that has not answered yet.
    func update(_ choice: ServerChoice, remote: ServiceAddress?) {
        if self.choice != choice { self.choice = choice }
        guard let remote, remote != address.current else { return }
        address.set(remote: remote)
        reach = .reading
        sessions = nil
        serverId = nil
        if started {
            stop()
            start()
        }
    }

    /// The host is gone from the registry: its listeners end.
    func finish() {
        stop()
        listeners.values.forEach { $0.finish() }
        listeners = [:]
    }

    private func apply(_ update: SessionsUpdate) async {
        let before = reach
        sessions = update
        if update.stale {
            reach = update.miss ?? .unreachable
        } else {
            var version: String?
            if case .connected(let known) = before { version = known }
            do { version = try await client.hostVersion() } catch { /* the hello said it once; the next read says it again */ }
            reach = .connected(version: version)
            if case .connected = before {} else { readServerId() }
        }
        for listener in listeners.values { listener.yield(update) }
    }

    /// The server's own id, asked once each time the host connects; a host that does not say it has none.
    private func readServerId() {
        guard address.isRemote, case .remote(let record) = choice else { return }
        asking?.cancel()
        let target = address.current
        asking = Task { [weak self] in
            let said = await fetchServerId(of: target, url: record.url)
            guard let self, Task.isCancelled == false, target == address.current else { return }
            serverId = said
        }
    }
}
