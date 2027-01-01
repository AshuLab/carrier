import Foundation
import Network
import Observation
import Synchronization

/// Calls `changed` each time the network changes to one that works, until the closure it returns is called.
typealias NetworkWatch = @Sendable (_ changed: @escaping @Sendable () -> Void) -> @Sendable () -> Void

/// The machine's own watch: a new monitor each time, as a cancelled one cannot be started again.
private let watchNetworkPath: NetworkWatch = { changed in
    let monitor = NWPathMonitor()
    // the first update is the path as it is, not a change
    let first = Mutex(true)
    monitor.pathUpdateHandler = { path in
        let isFirst = first.withLock { value in
            defer { value = false }
            return value
        }
        if isFirst == false, path.status == .satisfied { changed() }
    }
    monitor.start(queue: DispatchQueue(label: "carrier.network-path"))
    return { monitor.cancel() }
}

/// The app's host connections (docs/adr/server/0075): one `HostConnection` for each server the registry lists, This Mac's first (the iPhone's registry has none, and `thisMac` is then not one of the connections), all held at the same time and kept in step with
/// the registry: a host that is added is connected, one that is edited (address, token, name, icon) is changed in place, one that is removed is dropped. It owns the lifecycle
/// (`start` at launch, `stop` at quit, `recover` after a wake or a change of network). Whatever acts names its host (docs/adr/server/0080).
@MainActor @Observable public final class HostConnections {
    public static let shared = HostConnections()

    /// This Mac's, always there and always first.
    public let thisMac: HostConnection
    /// This Mac, then each remote host in the order they were added.
    public private(set) var connections: [HostConnection] = []

    /// A removed host whose permissions some servers kept, until the screen has told it (`remove`, `toldKeptPermissions`).
    public internal(set) var keptPermissions: KeptPermissions?
    /// Those of the hosts removed meanwhile, each told after the one before.
    @ObservationIgnored var keptWaiting: [KeptPermissions] = []

    @ObservationIgnored let registry: ServerRegistry
    @ObservationIgnored private let links: @Sendable (ServiceAddress) -> SessionsLink
    @ObservationIgnored private let offerStore: AgentOfferStore
    @ObservationIgnored private let offersSafety: @Sendable (Bool) -> TimeInterval
    @ObservationIgnored private var observation: RegistryObservation?
    @ObservationIgnored private var started = false
    /// The cache folder the hosts' lists are kept in; nil keeps none.
    @ObservationIgnored private var listsRoot: URL?
    @ObservationIgnored private var wasStopped = false
    @ObservationIgnored private let watchNetwork: NetworkWatch
    @ObservationIgnored private var unwatch: (@Sendable () -> Void)?

    public convenience init(registry: ServerRegistry = .shared) {
        self.init(registry: registry, links: { SessionsLink.link(for: $0) }, offerStore: .shared, watchNetwork: watchNetworkPath)
    }

    /// `links` gives the reader of an address: the tests bring their own, with the wait between two reads in their hands. `offerStore` keeps what each host's agents offered, by host (a store of its own, in memory, when none is given); `offersSafety` is the wait between two safety reads
    /// of a host's offers.
    init(
        registry: ServerRegistry, links: @escaping @Sendable (ServiceAddress) -> SessionsLink, offerStore: AgentOfferStore? = nil,
        offersSafety: @escaping @Sendable (Bool) -> TimeInterval = { PollPace.safetySeconds(looking: $0) },
        watchNetwork: @escaping NetworkWatch = { _ in {} }
    ) {
        self.registry = registry
        self.links = links
        let offerStore = offerStore ?? AgentOfferStore()
        self.offerStore = offerStore
        self.offersSafety = offersSafety
        self.watchNetwork = watchNetwork
        thisMac = HostConnection(
            choice: .thisMac, address: HostAddress(remote: nil, local: { registry.address(of: .thisMac, for: .sessions) }), links: links, offerStore: offerStore,
            offersSafety: offersSafety, engine: .shared)
        connections = [thisMac]
        sync()
        observation = registry.observe { [weak self] in
            // the registry is changed from the main thread by the screens; anything else is brought there
            if Thread.isMainThread { MainActor.assumeIsolated { self?.sync() } } else { Task { @MainActor in self?.sync() } }
        }
    }

    public func connection(for id: String) -> HostConnection? { connections.first { $0.id == id } }

    /// The hosts that are a server an earlier host already is, each with the id of that earlier host (`sameServerHosts`). Every connection stays open and its own screens (Remote Hosts) still list it,
    /// but no list that draws or counts hosts takes it: they go through `shown` or `showing`.
    public var duplicates: [String: String] { sameServerHosts(connections.map { (id: $0.id, serverId: $0.serverId) }) }

    /// The connections the app draws and counts, in order: all but the duplicates.
    public var shown: [HostConnection] {
        let duplicates = duplicates
        return connections.filter { duplicates[$0.id] == nil }
    }

    /// `choices` without the duplicates.
    public func showing(_ choices: [ServerChoice]) -> [ServerChoice] {
        let duplicates = duplicates
        return choices.filter { duplicates[$0.id] == nil }
    }

    /// For each remote host that is a duplicate (by its record id), the name of the host it repeats: This Mac's (`Copy.serversThisMac`) or the earlier host's own. What Remote Hosts says on its row.
    public func sameServerNames(bundle: Bundle? = nil, locale: Locale = .current) -> [UUID: String] {
        var names: [UUID: String] = [:]
        for (id, keptId) in duplicates {
            guard let uuid = UUID(uuidString: id), let kept = connection(for: keptId) else { continue }
            names[uuid] = kept.isLocal ? Copy.serversThisMac(bundle: bundle, locale: locale) : kept.name
        }
        return names
    }

    /// What the host `id` says it offers (its chat agents and accounts), nil while it has not said or when the host is gone: what a session of that host is drawn from (docs/adr/server/0079).
    public func offers(of id: String) -> HostOffers? { connection(for: id)?.offers }

    /// Whether This Mac's host says it has scratch sessions (docs/adr/sessions/0105): what Settings › Sessions shows the Scratch group for, since an older host's `sessions.json` refuses its keys.
    public var thisMacOffersScratch: Bool { offers(of: thisMac.id)?.scratch ?? false }

    /// The client of the host `id`, bound to that host: what a session action, a chat or a New session is given for its host.
    public func host(for id: String) -> SessionsClient? { connection(for: id)?.client }

    /// Hides a server from the sessions' list or shows it again, as the Remote Hosts view does; This Mac and a host the registry does not list are ignored.
    public func setHidden(_ hidden: Bool, forHost id: String) {
        if case .remote(let record)? = connection(for: id)?.choice { registry.setHidden(hidden, for: record) }
    }

    /// The client of the host that owns a session, bound to that host; nil when that host is gone. What a session action is given, in the step that routes them (docs/adr/server/0077).
    public func client(for key: SessionKey) -> SessionsClient? { host(for: key.host) }

    /// The client of a host a screen still holds: its connection's, or, for one the registry no longer lists, a client of the address it had.
    public func client(for choice: ServerChoice) -> SessionsClient {
        if let known = host(for: choice.id) { return known }
        let address = registry.address(of: choice, for: .sessions)
        return SessionsClient(address: { address }, links: links)
    }

    /// The sender of the changes of `engine.json` for This Mac's server, the one the Settings pages write through: it asks This Mac's sessions service, and when
    /// that does not answer it runs `carrier config` through `launcher` (the app's), never anything for a remote host (docs/adr/server/0080).
    public func thisMacConfigSender(launcher: CarrierConfigLauncher? = nil) -> EngineConfigSender {
        let (id, client) = (thisMac.id, thisMac.client)
        return EngineConfigSender(hostAddress: client.address, launcher: launcher, afterSave: { await EngineConfigStore.shared.refresh(host: id, client: client) })
    }

    /// Reads every host's sessions list now and not at the end of the wait.
    public func refreshSessions() {
        for connection in connections { connection.client.refreshSessions(archived: false) }
    }

    /// Keeps each host's last lists and offers under `root`, and shows them until the host answers, for the hosts there are and each one added.
    public func keepLists(in root: URL) {
        listsRoot = root
        connections.forEach { $0.keep(in: HostListsCache(root: root, host: $0.listsName)) }
    }

    /// Begins reading every host, and each one added from now on. A second call does nothing.
    public func start() {
        guard started == false else { return }
        started = true
        connections.forEach { $0.start() }
        unwatch = watchNetwork { [weak self] in Task { @MainActor in self?.recover() } }
    }

    /// Stops reading every host. A second call does nothing.
    public func stop() {
        guard started else { return }
        started = false
        wasStopped = true
        unwatch?()
        unwatch = nil
        connections.forEach { $0.stop() }
    }

    /// The network changed or the Mac woke: every remote host's socket may have died unseen, so each is probed and read again. This Mac's Unix socket says for itself.
    public func recover() {
        for connection in connections where connection.isLocal == false { connection.recover(replacing: false) }
    }

    /// The phone's scene: a WebSocket does not survive the background, so every host is let go only when the scene reaches `.background` (`active` false) and read again, at once, when it leaves it (`active` true).
    /// The scene's `.inactive` (app switcher, Notification or Control Center, a call banner, the Face ID prompt) is not the background: the caller keeps `active` true there, so no socket drops and reconnects.
    /// What the screens read is each connection's own state and `updates()`, never the transport, so what brings a change (the WebSocket now, a push later) can change without them.
    /// Coming back after a stop, the remote sockets are not probed but replaced.
    public func foreground(_ active: Bool) {
        guard active else { return stop() }
        if started == false, wasStopped {
            for connection in connections where connection.isLocal == false {
                connection.forgetSilence()
                connection.recover(replacing: true)
            }
        }
        start()
    }

    /// Takes the registry's list: connections for the hosts that are new, the changes of the ones that stay, and the end of the ones that went.
    func sync() {
        let choices = registry.choices
        var next: [HostConnection] = []
        for choice in choices {
            let remote: ServiceAddress? = if case .remote(let record) = choice { registry.address(of: record, for: .sessions) } else { nil }
            if let known = connection(for: choice.id) {
                known.update(choice, remote: remote)
                next.append(known)
            } else if case .remote = choice, let remote {
                let made = HostConnection(
                    choice: choice, address: HostAddress(remote: remote, local: { remote }), links: links, offerStore: offerStore, offersSafety: offersSafety)
                // kept with the record, so a host that is down at launch is still known by it when it is removed
                made.saidServerId = { [registry, weak made] said in
                    if case .remote(let record)? = made?.choice, record.serverId != said { registry.setServerId(said, for: record) }
                }
                if let listsRoot { made.keep(in: HostListsCache(root: listsRoot, host: made.id)) }
                if started { made.start() }
                next.append(made)
            }
        }
        let kept = Set(next.map(\.id))
        connections.filter { kept.contains($0.id) == false }.forEach { $0.finish() }
        if connections.map(\.id) != next.map(\.id) { connections = next }
        // what was kept of the agents of a host that was removed goes with it
        offerStore.keep(hosts: kept)
    }
}
