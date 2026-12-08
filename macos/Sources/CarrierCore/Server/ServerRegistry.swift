import Foundation
import Synchronization

/// A server of another machine the person added. The token is not here: it is in the Keychain under `id` (`TokenStore`).
public struct ServerRecord: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    /// The server's base address (`ws://host:47770`); the service paths are added by `ServiceAddress.remote`.
    public var url: URL
    public var icon: HostIcon

    public init(id: UUID = UUID(), name: String, url: URL, icon: HostIcon = .carrier) { (self.id, self.name, self.url, self.icon) = (id, name, url, icon) }

    /// A server kept before it had an icon, or with one this version does not know (written by a newer one), reads as the Carrier mark.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        url = try values.decode(URL.self, forKey: .url)
        icon = (try? values.decodeIfPresent(HostIcon.self, forKey: .icon)) ?? .carrier
    }
}

/// The server the app talks to: this Mac's own, or one the person added.
public enum ServerChoice: Equatable, Identifiable, Sendable {
    case thisMac
    case remote(ServerRecord)

    /// The id of This Mac, which is also the host id of everything the app stored before sessions had a host.
    public static let thisMacID = "this-mac"

    public var id: String {
        switch self {
        case .thisMac: Self.thisMacID
        case .remote(let record): record.id.uuidString
        }
    }

    public var isLocal: Bool {
        if case .thisMac = self { true } else { false }
    }
}

/// Where a token is kept, by the id of its server: the Keychain in the app, a dictionary in the tests.
public protocol TokenStore: Sendable {
    func token(for id: UUID) -> String?
    /// Throws when the token could not be kept: a server is not added without its token.
    func set(_ token: String, for id: UUID) throws
    func remove(_ id: UUID)
}

/// What is written to `servers.json`.
public struct ServersState: VersionedState, Equatable {
    public static let currentSchemaVersion = 1
    public var schemaVersion = ServersState.currentSchemaVersion
    var servers: [ServerRecord] = []
    var active: UUID?

    public init() {}
}

/// The servers the app knows and the one it talks to (docs/adr/server/0069): "This Mac" always, and the remote ones the person added.
/// Which door a server uses is its configuration: this Mac is the local connection and a remote server the WebSocket, never found out by trying.
/// Every client in the app asks `address(for:)` at each request, so choosing another server moves all of them at once.
public final class ServerRegistry: Sendable {
    /// What the app's clients read. It holds nothing until the app calls `use(file:tokens:)` at launch, so a test that makes no registry reads this Mac.
    public static let shared = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore())

    private struct Backing {
        var file: StateFile<ServersState>
        var tokens: any TokenStore
        var state = ServersState()
    }

    private let backing: Mutex<Backing>
    private let observers = Mutex<[UUID: @Sendable () -> Void]>([:])
    private let places: @Sendable () -> CarrierPlaces

    public init(
        file: StateFile<ServersState>, tokens: any TokenStore, places: @escaping @Sendable () -> CarrierPlaces = { CarrierPlaces() }
    ) {
        backing = Mutex(Backing(file: file, tokens: tokens))
        self.places = places
        load()
    }

    /// Points the shared registry at its file and Keychain, once at launch, before any client asks for an address.
    public func use(file: StateFile<ServersState>, tokens: any TokenStore) {
        backing.withLock { $0.file = file; $0.tokens = tokens; $0.state = ServersState() }
        load()
        changed()
    }

    /// Calls `handler` after each change to the servers, their details or the one in use, on the thread that made it, until the returned observation is let go.
    /// What keeps something else in step with the list (`HostConnections`).
    public func observe(_ handler: @escaping @Sendable () -> Void) -> RegistryObservation {
        let id = UUID()
        observers.withLock { $0[id] = handler }
        return RegistryObservation { [weak self] in _ = self?.observers.withLock { $0.removeValue(forKey: id) } }
    }

    private func changed() {
        for handler in observers.withLock({ Array($0.values) }) { handler() }
    }

    private func load() {
        backing.withLock { backing in
            if case .loaded(let state) = backing.file.loadResult() { backing.state = state }
        }
    }

    /// This Mac first, then the remote servers in the order they were added.
    public var choices: [ServerChoice] { backing.withLock { [.thisMac] + $0.state.servers.map(ServerChoice.remote) } }

    /// The server in use; this Mac when none was chosen or the chosen one was removed.
    // step 2: `active`, `activeIsLocal`, `address(for:)` and `select` are deleted, and the `active` of `servers.json` with them.
    public var active: ServerChoice {
        backing.withLock { backing in
            guard let id = backing.state.active, let record = backing.state.servers.first(where: { $0.id == id }) else { return .thisMac }
            return .remote(record)
        }
    }

    public var activeIsLocal: Bool { active.isLocal }

    /// Where the service `service` of the active server is: its Unix socket on this Mac, its WebSocket with the token of the server otherwise.
    public func address(for service: ServiceName) -> ServiceAddress {
        switch active {
        case .thisMac:
            let places = places()
            return .unix(path: service == .engine ? places.controlSocket : places.sessionsSocket)
        case .remote(let record):
            let token = backing.withLock { $0.tokens.token(for: record.id) } ?? ""
            return .remote(record.url, token: token, service: service)
        }
    }

    /// Where the service `service` of `choice` is, whether or not it is the one in use: This Mac's Unix socket or the server's WebSocket. What lets a screen read from several servers at once.
    public func address(of choice: ServerChoice, for service: ServiceName) -> ServiceAddress {
        switch choice {
        case .thisMac:
            let places = places()
            return .unix(path: service == .engine ? places.controlSocket : places.sessionsSocket)
        case .remote(let record): return address(of: record, for: service)
        }
    }

    /// Where the service `service` of `record` is, with its token, whether or not it is the one in use: what the Remote Hosts page asks to see if each answers.
    public func address(of record: ServerRecord, for service: ServiceName) -> ServiceAddress {
        let token = backing.withLock { $0.tokens.token(for: record.id) } ?? ""
        return .remote(record.url, token: token, service: service)
    }

    /// Adds a server and keeps its token, when it has one (a server of the person's own Tailscale account lets this Mac in with none); the new one is not made active. The name is optional: without one the server is called by its host. Throws what is wrong
    /// with what was typed, with nothing kept.
    @discardableResult
    public func add(name: String, address: String, token: String, icon: HostIcon = .carrier) throws -> ServerRecord {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed.count <= 100 else { throw ServerProblem.nameTooLong }
        let url = try serverURL(address).get()
        let record = ServerRecord(name: typed.isEmpty ? (url.host ?? address) : typed, url: url, icon: icon)
        try backing.withLock { backing in
            if token.isEmpty == false { try backing.tokens.set(token, for: record.id) }
            backing.state.servers.append(record)
            backing.file.save(backing.state)
        }
        changed()
        return record
    }

    /// Whether the Keychain has a token for `record`.
    public func hasToken(for record: ServerRecord) -> Bool { backing.withLock { $0.tokens.token(for: record.id) != nil } }

    /// Changes what a server added is called, where it is and its icon; a `token` that is not empty replaces the one kept, an empty one keeps it. An empty name is the host
    /// of the address, as in `add`. Throws what `add` throws, and changes nothing then. A server that is not in the list is ignored. It stays the one in use when it was.
    @discardableResult
    public func update(_ record: ServerRecord, name: String, address: String, token: String, icon: HostIcon) throws -> ServerRecord? {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed.count <= 100 else { throw ServerProblem.nameTooLong }
        let url = try serverURL(address).get()
        let kept = try backing.withLock { backing in
            guard let index = backing.state.servers.firstIndex(where: { $0.id == record.id }) else { return nil as ServerRecord? }
            if token.isEmpty == false { try backing.tokens.set(token, for: record.id) }
            backing.state.servers[index].name = typed.isEmpty ? (url.host ?? address) : typed
            backing.state.servers[index].url = url
            backing.state.servers[index].icon = icon
            backing.file.save(backing.state)
            return backing.state.servers[index]
        }
        if kept != nil { changed() }
        return kept
    }

    /// Uses `choice` from now on. A server that is not in the list is ignored.
    public func select(_ choice: ServerChoice) {
        backing.withLock { backing in
            switch choice {
            case .thisMac: backing.state.active = nil
            case .remote(let record):
                guard backing.state.servers.contains(where: { $0.id == record.id }) else { return }
                backing.state.active = record.id
            }
            backing.file.save(backing.state)
        }
        changed()
    }

    /// Gives a server another icon. A server that is not in the list is ignored.
    public func setIcon(_ icon: HostIcon, for record: ServerRecord) {
        backing.withLock { backing in
            guard let index = backing.state.servers.firstIndex(where: { $0.id == record.id }) else { return }
            backing.state.servers[index].icon = icon
            backing.file.save(backing.state)
        }
        changed()
    }

    /// Forgets a server and its token; the app goes back to this Mac when it was the active one.
    public func remove(_ record: ServerRecord) {
        backing.withLock { backing in
            backing.state.servers.removeAll { $0.id == record.id }
            if backing.state.active == record.id { backing.state.active = nil }
            backing.tokens.remove(record.id)
            backing.file.save(backing.state)
        }
        changed()
    }
}

/// What `ServerRegistry.observe` gives back: the handler is called until this is let go.
public final class RegistryObservation: Sendable {
    private let cancel: @Sendable () -> Void
    init(cancel: @escaping @Sendable () -> Void) { self.cancel = cancel }
    deinit { cancel() }
}

/// A `TokenStore` in memory: the shared registry before the app points it at the Keychain, and the tests'.
public final class MemoryTokenStore: TokenStore, Sendable {
    private let tokens = Mutex<[UUID: String]>([:])

    public init() {}

    public func token(for id: UUID) -> String? { tokens.withLock { $0[id] } }
    public func set(_ token: String, for id: UUID) throws { tokens.withLock { $0[id] = token } }
    public func remove(_ id: UUID) { _ = tokens.withLock { $0.removeValue(forKey: id) } }
}
