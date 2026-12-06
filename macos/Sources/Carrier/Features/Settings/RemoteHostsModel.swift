import CarrierCore
import Foundation
import Observation

/// Whether each server the person added answers, for the Remote Hosts page (docs/macos/settings-servers.md): its sessions service is opened, the hello is read and
/// the connection closed. A server that does not answer is an expected thing (the other Mac is asleep), so it is a state of the row and not an error; the token is
/// never logged.
@MainActor @Observable final class RemoteHostsModel {
    static let shared = RemoteHostsModel()

    private(set) var reach: [UUID: HostReach] = [:]
    /// The id each server that answered says in its `/info`, for the View sheet.
    private(set) var serverIds: [UUID: String] = [:]

    /// Looks at every record at once; one that is gone from the list is forgotten, and a new one is `reading` until it has answered or timed out.
    func refresh(_ records: [ServerRecord]) async {
        let ids = Set(records.map(\.id))
        reach = reach.filter { ids.contains($0.key) }
        serverIds = serverIds.filter { ids.contains($0.key) }
        let asked = records.map { ($0.id, ServerRegistry.shared.address(of: $0, for: .sessions), $0.url) }
        await withTaskGroup(of: (UUID, HostReach, String?).self) { group in
            for (id, address, url) in asked { group.addTask { let (answer, serverId) = await Self.look(at: address, url: url); return (id, answer, serverId) } }
            for await (id, answer, serverId) in group where ids.contains(id) {
                reach[id] = answer
                serverIds[id] = serverId
            }
        }
    }

    /// Looks at one record again, showing it as being read meanwhile: what Check again in the View sheet asks.
    func check(_ record: ServerRecord) async {
        reach[record.id] = .reading
        let (answer, serverId) = await Self.look(at: ServerRegistry.shared.address(of: record, for: .sessions), url: record.url)
        guard ServerRegistry.shared.choices.contains(where: { $0.id == record.id.uuidString }) else { return }
        reach[record.id] = answer
        serverIds[record.id] = serverId
    }

    /// What the server said: it did not answer (asleep, not running, Tailscale down), did not accept this Mac, has no sessions service running, or opened. The refusals are
    /// expected states of the row, so they are not logged; the token never is.
    private nonisolated static func look(at address: ServiceAddress, url: URL) async -> (HostReach, String?) {
        do {
            let version = try await open(address, timeout: .seconds(4))
            return (.connected(version: version), await serverId(of: address, url: url))
        } catch {
            return (hostReach(failedWith: error), nil)
        }
    }

    /// The `serverId` of `GET /info`, with the token of `address` as the bearer when it has one; nil when it is not said.
    private nonisolated static func serverId(of address: ServiceAddress, url: URL) async -> String? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.scheme = parts.scheme == "wss" ? "https" : "http"
        parts.path = "/info"
        guard let info = parts.url else { return nil }
        var request = URLRequest(url: info, timeoutInterval: 4)
        if case .webSocket(_, let token) = address, token.isEmpty == false { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["serverId"] as? String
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
