import Foundation
import Observation
import Synchronization

/// Where a host's sessions service is, for the client of its connection: a remote host's address is fixed when the connection is made or edited (the token read once, not at
/// each request) and This Mac's is worked out at each request, as the Carrier folder may change. Neither depends on which host the app looks at.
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
/// not answer), so a host that is down or refuses the token is told for itself and costs another host nothing. It starts nothing on a remote host; This Mac's service is
/// started by the app's launcher, which this reads and does not replace.
@MainActor @Observable public final class HostConnection: Identifiable {
    /// The registry's id of the host: `ServerChoice.id`.
    public nonisolated let id: String
    /// The registry's record of the host as it is now; a rename or a new icon changes it in place.
    public private(set) var choice: ServerChoice
    /// What the host answered; `reading` until it has.
    public private(set) var reach = HostReach.reading
    /// When the host stopped answering, having answered before in this run (to the second read that missed): what "Not answering · 2 m ago" counts from. Nil while it has not answered yet, and it is not touched while the host answers.
    public private(set) var answeredAt: Date?
    /// The sessions as of the last read, with `stale` set when the host did not answer that time; nil until the first read.
    public private(set) var sessions: SessionsUpdate?
    /// The id the host's server says in `hostInfo` (the one of its `GET /info`), read when it connects and again on the slow safety read while it is nil; This Mac's too. Nil while it is not said:
    /// a host whose `carrier server` never ran has none, and nil is never equal to anything (`sameServerHosts`).
    public private(set) var serverId: String?
    /// How many times the host was given a new address or token: what was read before a change is not this host's list at its new address.
    public private(set) var addressEpoch = 0
    /// What the host says it offers: its chat agents and its accounts with the name and look each has (docs/adr/server/0079). Asked when the host connects, when it says they changed and on a slow safety read;
    /// the last answer stays while the host does not answer, and it is nil until it has. It is what the app draws a session of this host from, never another host's.
    public private(set) var offers: HostOffers?
    /// The look at the server's `/info` that said its protocol is not one the app speaks (`ServerCheck.differentVersion`), nil otherwise. While it is set the connection talks to nothing of the server:
    /// no WebSocket, no list, no check, and the screens say "needs an update" and not "not answering".
    public private(set) var versionCheck: ServerCheck?
    /// Looks at the server's `/info` before this connection talks to it, so a server on a protocol the app does not speak is never talked to. Nil (the Mac's: its server ships with it, This Mac never) talks at once.
    @ObservationIgnored var gate: (@Sendable (ServerRecord) async -> ServerCheck)?
    /// The client of this host's sessions service: it talks to this host and no other.
    @ObservationIgnored public let client: SessionsClient
    /// What this host's `usage` last answered: its accounts' limits and its consumption. The context button of a session of this host reads this one and no other host's (docs/adr/server/0080).
    @ObservationIgnored public let usage: UsageStore

    @ObservationIgnored private let address: HostAddress
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var asking: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var listeners: [Int: AsyncStream<SessionsUpdate>.Continuation] = [:]
    @ObservationIgnored private var listenerCount = 0
    /// Where the offers of every host are kept by host and agent; this host's are dropped when its revision changes.
    @ObservationIgnored private let offerStore: AgentOfferStore
    /// The wait between two safety reads of the offers, as the sessions' own (a notice is at most once and may be lost).
    @ObservationIgnored private let offersSafety: @Sendable (Bool) -> TimeInterval
    @ObservationIgnored private var offersTask: Task<Void, Never>?
    @ObservationIgnored private var offersAgain = false
    @ObservationIgnored private var offerWatch: Task<Void, Never>?
    @ObservationIgnored private var warming: Task<Void, Never>?
    @ObservationIgnored private var offersReadAt: Date?

    init(
        choice: ServerChoice, address: HostAddress, links: @escaping @Sendable (ServiceAddress) -> SessionsLink, offerStore: AgentOfferStore,
        offersSafety: @escaping @Sendable (Bool) -> TimeInterval
    ) {
        id = choice.id
        self.choice = choice
        self.address = address
        self.offerStore = offerStore
        self.offersSafety = offersSafety
        let client = SessionsClient(address: { address.current }, links: links)
        self.client = client
        usage = UsageStore(host: client)
    }

    /// The key of a session of this host (docs/adr/server/0077).
    public func key(for sessionId: String) -> SessionKey { SessionKey(host: id, id: sessionId) }

    public var isLocal: Bool { choice.isLocal }
    public var name: String { choice.displayName() }

    /// The icon the person gave a remote host; This Mac's is the Carrier mark.
    public var icon: HostIcon {
        if case .remote(let record) = choice { record.icon } else { .carrier }
    }

    /// The person hid this server from the sessions' list (`ServerRecord.hidden`); This Mac cannot be hidden here.
    public var isHidden: Bool {
        if case .remote(let record) = choice { record.hidden } else { false }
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
            guard await self?.speaksProtocol() == true else { return }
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
        offersTask?.cancel()
        offersTask = nil
        offerWatch?.cancel()
        offerWatch = nil
        warming?.cancel()
        warming = nil
    }

    /// Looks at the host again now, showing it as being read meanwhile: what Check again asks. The host answers a list, so this is a real round trip and not the hello kept from before.
    public func check() async {
        let held = versionCheck != nil
        guard await speaksProtocol() else { return }
        // the server was updated since: its sessions are read again from the start
        if held, started {
            stop()
            start()
        }
        let target = address.current
        if reach.answers { answeredAt = Date() }
        reach = .reading
        let answer = await look()
        guard target == address.current else { return }
        reach = answer
        if case .connected = answer {
            readServerId()
            askOffers()
        }
        client.refreshSessions(archived: false)
    }

    /// Whether the server speaks a protocol the app does, by a look at its `/info` (`gate`); one that does not is kept in `versionCheck` and not talked to. A server that does not answer the look is talked to as before: reading says why.
    private func speaksProtocol() async -> Bool {
        guard let gate, case .remote(let record) = choice else { return true }
        let found = await gate(record)
        guard Task.isCancelled == false else { return false }
        if case .differentVersion = found {
            versionCheck = found
            return false
        }
        versionCheck = nil
        return true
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
        addressEpoch += 1
        reach = .reading
        versionCheck = nil
        sessions = nil
        serverId = nil
        answeredAt = nil
        offers = nil
        offersReadAt = nil
        usage.forget()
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
            if before.answers { answeredAt = Date() }
            reach = update.miss ?? .unreachable
        } else {
            var version: String?
            if case .connected(let known) = before { version = known }
            do { version = try await client.hostVersion() } catch { /* the hello said it once; the next read says it again */ }
            reach = .connected(version: version)
            if case .connected = before {
                // the offers are read again on the slow safety read, as the sessions are: a notice is at most once
                if offersDue() {
                    askOffers()
                    if serverId == nil { readServerId() }
                }
            } else {
                readServerId()
                askOffers()
            }
        }
        for listener in listeners.values { listener.yield(update) }
    }

    /// The server's own id, asked each time the host connects (and on the safety read while it is nil: `carrier server` may start after the app); a host that does not say it has none.
    private func readServerId() {
        asking?.cancel()
        let (target, client) = (address.current, client)
        asking = Task { [weak self] in
            let said = try? await client.hostInfo().serverId
            guard let self, Task.isCancelled == false, target == address.current else { return }
            if serverId != said { serverId = said }
        }
    }
}

// What the host says it offers (docs/adr/server/0079): read when the host connects, when it says it changed, and on a slow safety read; this host's own connection does it, so This Mac is no special case.
extension HostConnection {
    /// The safety read is due: the last answer is older than the wait between two reads of a host that pushes.
    fileprivate func offersDue() -> Bool {
        guard let readAt = offersReadAt else { return true }
        return Date().timeIntervalSince(readAt) >= offersSafety(PollPace.shared.looking)
    }

    /// Reads the host's offers now: what the Providers page asks after it saved an account. Asks made while one is under way make exactly one more read after it, so a notice that
    /// comes during a read is never lost.
    public func refreshOffers() { askOffers() }

    fileprivate func askOffers() {
        offersAgain = true
        guard offersTask == nil else { return }
        offersTask = Task { [weak self] in
            while let self, self.offersAgain, Task.isCancelled == false {
                self.offersAgain = false
                await self.readOffers()
            }
            self?.offersTask = nil
        }
    }

    private func readOffers() async {
        let target = address.current
        do {
            let read = try await client.offers()
            guard target == address.current, Task.isCancelled == false else { return }
            offersReadAt = Date()
            if offers != read { offers = read }
            offerStore.told(host: id, rev: read.rev)
            warming?.cancel()
            let (store, client, id) = (offerStore, client, id)
            warming = Task { await store.warm(host: id, client: client, offers: read) }
            watchOffers()
        } catch ControlError.remote(let reason) {
            // the host answered and refused (a providers.json that does not match): what it said before stays, and it is read again when the host says it changed
            NSLog("Carrier: the host %@ refused to say what it offers: %@", id, "\(reason)")
        } catch {
            // the host did not answer: the sessions' own read says so, and the next connect reads again
        }
    }

    /// Listens for the host's notices of a change of its offers, on the connection the sessions are read on; a notice for a revision other than the one held reads them again.
    private func watchOffers() {
        guard offerWatch == nil else { return }
        let client = client
        offerWatch = Task { [weak self] in
            if let notices = await client.offerNotices() {
                for await rev in notices {
                    guard let self, Task.isCancelled == false else { return }
                    if rev != offers?.rev { askOffers() }
                }
            }
            self?.offerWatch = nil
        }
    }
}
