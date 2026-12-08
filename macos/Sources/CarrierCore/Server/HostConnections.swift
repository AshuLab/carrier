import Foundation
import Observation

/// The app's host connections (docs/adr/server/0075): one `HostConnection` for each server the registry lists, This Mac's first, all held at the same time and kept in step with
/// the registry: a host that is added is connected, one that is edited (address, token, name, icon) is changed in place, one that is removed is dropped. It owns the lifecycle
/// (`start` at launch, `stop` at quit). The server in use is only the default host for what has no host of its own yet: nothing here follows it.
@MainActor @Observable public final class HostConnections {
    public static let shared = HostConnections()

    /// This Mac's, always there and always first.
    public let thisMac: HostConnection
    /// This Mac, then each remote host in the order they were added.
    public private(set) var connections: [HostConnection] = []
    /// The id of the registry's active server, the default host for now.
    // step 2: goes with `ServerRegistry.active`, once New session, Add project, the sidebar's `+`, Usage and the model pickers name their host.
    public private(set) var inUseId: String

    @ObservationIgnored private let registry: ServerRegistry
    @ObservationIgnored private let links: @Sendable (ServiceAddress) -> SessionsLink
    @ObservationIgnored private let offerStore: AgentOfferStore
    @ObservationIgnored private let offersSafety: @Sendable (Bool) -> TimeInterval
    @ObservationIgnored private var observation: RegistryObservation?
    @ObservationIgnored private var started = false

    public convenience init(registry: ServerRegistry = .shared) {
        self.init(registry: registry, links: { SessionsLink.link(for: $0) }, offerStore: .shared)
    }

    /// `links` gives the reader of an address: the tests bring their own, with the wait between two reads in their hands. `offerStore` keeps what each host's agents offered, by host (a store of its own, in memory, when none is given); `offersSafety` is the wait between two safety reads
    /// of a host's offers.
    init(
        registry: ServerRegistry, links: @escaping @Sendable (ServiceAddress) -> SessionsLink, offerStore: AgentOfferStore? = nil,
        offersSafety: @escaping @Sendable (Bool) -> TimeInterval = { PollPace.safetySeconds(looking: $0) }
    ) {
        self.registry = registry
        self.links = links
        let offerStore = offerStore ?? AgentOfferStore()
        self.offerStore = offerStore
        self.offersSafety = offersSafety
        thisMac = HostConnection(
            choice: .thisMac, address: HostAddress(remote: nil, local: { registry.address(of: .thisMac, for: .sessions) }), links: links, offerStore: offerStore,
            offersSafety: offersSafety)
        inUseId = registry.active.id
        connections = [thisMac]
        sync()
        observation = registry.observe { [weak self] in
            // the registry is changed from the main thread by the screens; anything else is brought there
            if Thread.isMainThread { MainActor.assumeIsolated { self?.sync() } } else { Task { @MainActor in self?.sync() } }
        }
    }

    public func connection(for id: String) -> HostConnection? { connections.first { $0.id == id } }

    /// The default host for what has no host of its own yet: the registry's active server. No Settings page reads it: they are This Mac's server's (docs/adr/server/0080).
    // step 2: deleted with `inUseId`.
    public var inUse: HostConnection { connection(for: inUseId) ?? thisMac }

    /// What the host `id` says it offers (its chat agents and accounts), nil while it has not said or when the host is gone: what a session of that host is drawn from, never the server in use's (docs/adr/server/0079).
    public func offers(of id: String) -> HostOffers? { connection(for: id)?.offers }

    /// The client of the host `id`, bound to that host and never to the server in use: what a session action, a chat or a New session of a later step is given for its host.
    public func host(for id: String) -> SessionsClient? { connection(for: id)?.client }

    /// The client of the host that owns a session, bound to that host and never to the server in use; nil when that host is gone. What a session action is given, in the step that routes them (docs/adr/server/0077).
    public func client(for key: SessionKey) -> SessionsClient? { host(for: key.host) }

    /// The client of a host a screen still holds: its connection's, or, for one the registry no longer lists, a client of the address it had, never of the server in use.
    public func client(for choice: ServerChoice) -> SessionsClient {
        if let known = host(for: choice.id) { return known }
        let address = registry.address(of: choice, for: .sessions)
        return SessionsClient(address: { address }, links: links)
    }

    /// The sender of the changes of `engine.json` for This Mac's server, the one the Settings pages write through: it asks This Mac's sessions service whichever server is in use, and when
    /// that does not answer it runs `carrier config` through `launcher` (the app's), never anything for a remote host (docs/adr/server/0080).
    public func thisMacConfigSender(launcher: CarrierConfigLauncher? = nil) -> EngineConfigSender {
        let address = thisMac.client.address
        return EngineConfigSender(hostAddress: address, launcher: launcher)
    }

    /// Reads every host's sessions list now and not at the end of the wait.
    public func refreshSessions() {
        for connection in connections { connection.client.refreshSessions(archived: false) }
    }

    /// Begins reading every host, and each one added from now on. A second call does nothing.
    public func start() {
        guard started == false else { return }
        started = true
        connections.forEach { $0.start() }
    }

    /// Stops reading every host. A second call does nothing.
    public func stop() {
        guard started else { return }
        started = false
        connections.forEach { $0.stop() }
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
                if started { made.start() }
                next.append(made)
            }
        }
        let kept = Set(next.map(\.id))
        connections.filter { kept.contains($0.id) == false }.forEach { $0.finish() }
        if connections.map(\.id) != next.map(\.id) { connections = next }
        // what was kept of the agents of a host that was removed goes with it
        offerStore.keep(hosts: kept)
        let active = registry.active.id
        if inUseId != active { inUseId = active }
    }
}
