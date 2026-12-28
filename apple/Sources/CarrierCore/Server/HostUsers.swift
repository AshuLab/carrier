import Foundation

// Who may use a linked host (docs/adr/server/0120): what Remote Hosts lists under it, and what removing the host takes back.

/// The servers that may use a host, and those that could not be asked.
public struct HostUsers: Equatable, Sendable {
    public struct Server: Equatable, Identifiable, Sendable {
        /// The app's own id of the server: `ServerChoice.id`.
        public let id: String
        public let name: String
    }

    public var allowed: [Server] = []
    public var unasked: [Server] = []

    public func unaskedWords(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        unasked.isEmpty ? nil : Copy.hostUsersUnasked(servers: unasked.map(\.name).formatted(.list(type: .and).locale(locale)), bundle: bundle, locale: locale)
    }
}

/// The servers that did not answer while a removed host's permissions were taken back.
public struct KeptPermissions: Equatable, Sendable {
    public let host: String
    public let servers: [String]

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String { Copy.hostUsersKeptTitle(host: host, bundle: bundle, locale: locale) }

    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.hostUsersKept(count: servers.count, servers: servers.formatted(.list(type: .and).locale(locale)), host: host, bundle: bundle, locale: locale)
    }
}

extension HostConnections {
    /// The server id of a linked host, as it says it or said it last; nil for one that never did, which no server can have been given.
    public func serverId(of record: ServerRecord) -> String? { connection(for: record.id.uuidString).flatMap { HostChoice($0).serverId } ?? record.serverId }

    public func users(of serverId: String) async -> HostUsers {
        let asked = await askServers(about: serverId) { try await $0.allowedHosts() }
        return HostUsers(allowed: asked.answered.filter { $0.hosts.contains { $0.serverId == serverId } }.map(\.server), unasked: asked.unasked)
    }

    /// Takes one server's permission to use the host. False when the server could not be told, and so keeps it.
    public func disallow(_ server: HostUsers.Server, using serverId: String) async -> Bool {
        do {
            _ = try await connection(for: server.id)?.client.removeAllowedHost(serverId)
            return true
        } catch {
            NSLog("Carrier: %@ could not remove an allowed host: %@", server.name, String(describing: error))
            return false
        }
    }

    /// Removes the host from the app at once, then takes the permission to use it from every server that answers; `keptPermissions` names the others.
    @discardableResult
    public func remove(_ record: ServerRecord) -> Task<Void, Never> {
        let serverId = serverId(of: record)
        registry.remove(record)
        // the same server under another entry is still a linked host
        guard let serverId, connections.allSatisfy({ HostChoice($0).serverId != serverId }) else { return Task {} }
        return Task {
            let kept = await askServers(about: serverId) { try await $0.removeAllowedHost(serverId) }.unasked
            if kept.isEmpty == false { keptPermissions = KeptPermissions(host: record.name, servers: kept.map(\.name)) }
        }
    }

    /// Asks every server but the host itself, all at once, so one that does not answer holds up no other.
    /// One that takes no allowed hosts was never given one: it is in neither list, answering or not.
    private func askServers(
        about serverId: String, _ ask: @escaping @Sendable (SessionsClient) async throws -> [AllowedHost]?
    ) async -> (answered: [(server: HostUsers.Server, hosts: [AllowedHost])], unasked: [HostUsers.Server]) {
        let servers = shown.filter { HostChoice($0).serverId != serverId }
        let replies = await withTaskGroup(of: (Int, Result<[AllowedHost]?, any Error>).self) { group in
            for (index, connection) in servers.enumerated() {
                let client = connection.client
                group.addTask {
                    do { return (index, .success(try await ask(client))) } catch { return (index, .failure(error)) }
                }
            }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        var answered: [(server: HostUsers.Server, hosts: [AllowedHost])] = []
        var unasked: [HostUsers.Server] = []
        for (index, connection) in servers.enumerated() {
            let server = HostUsers.Server(id: connection.id, name: connection.name)
            switch replies[index] {
            case .success(let hosts?): answered.append((server, hosts))
            case .failure(let error) where connection.offers?.allowsHosts != false:
                NSLog("Carrier: %@ did not answer about its allowed hosts: %@", server.name, String(describing: error))
                unasked.append(server)
            default: break
            }
        }
        return (answered, unasked)
    }
}
