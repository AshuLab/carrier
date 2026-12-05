import CarrierCore
import Foundation
import Observation

/// Whether each server the person added answers, for the Remote Hosts page (docs/macos/settings-servers.md): its sessions service is opened, the hello is read and
/// the connection closed. A server that does not answer is an expected thing (the other Mac is asleep), so it is a state of the row and not an error; the token is
/// never logged.
@MainActor @Observable final class RemoteHostsModel {
    static let shared = RemoteHostsModel()

    private(set) var reach: [UUID: HostReach] = [:]

    /// Looks at every record at once; one that is gone from the list is forgotten, and a new one is `reading` until it has answered or timed out.
    func refresh(_ records: [ServerRecord]) async {
        let ids = Set(records.map(\.id))
        reach = reach.filter { ids.contains($0.key) }
        let asked = records.map { ($0.id, ServerRegistry.shared.address(of: $0, for: .sessions)) }
        await withTaskGroup(of: (UUID, HostReach).self) { group in
            for (id, address) in asked { group.addTask { (id, await Self.look(at: address)) } }
            for await (id, answer) in group where ids.contains(id) { reach[id] = answer }
        }
    }

    private nonisolated static func look(at address: ServiceAddress) async -> HostReach {
        guard let version = try? await open(address, timeout: .seconds(4)) else { return .unreachable }
        return .connected(version: version)
    }

    /// Opens the sessions service of the server at `url` with `token` and returns the version its hello said, throwing why it did not open (the server's refusal of the
    /// token, a timeout, a closed connection). What Add Remote Host asks before keeping a server.
    nonisolated static func verify(url: URL, token: String) async throws -> String? {
        try await open(.remote(url, token: token.trimmingCharacters(in: .whitespacesAndNewlines), service: .sessions), timeout: .seconds(5))
    }

    private nonisolated static func open(_ address: ServiceAddress, timeout: Duration) async throws -> String? {
        let connection = try await ServiceConnection.open(address, timeout: timeout)
        let version = await connection.hello.version
        await connection.close()
        return version
    }
}
