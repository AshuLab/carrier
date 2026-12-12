import CarrierCore
import Foundation
import Observation

/// What each server the person added answered, for the Remote Hosts page and the host menus (docs/macos/settings-servers.md): read from the app's host connections
/// (`HostConnections`, docs/adr/server/0075), which look at every host all the time, and not asked here. A server that does not answer is an expected thing (the other Mac is
/// asleep), so it is a state of the row and not an error; the token is never logged.
@MainActor @Observable final class RemoteHostsModel {
    static let shared = RemoteHostsModel()

    private let hosts = HostConnections.shared

    /// What each remote host last answered; one the connection has not heard from yet is `reading`.
    var reach: [UUID: HostReach] { remote.reduce(into: [:]) { $0[$1.0] = $1.1.reach } }
    /// The id each server that answered says in its `/info`, for the View sheet.
    var serverIds: [UUID: String] { remote.reduce(into: [:]) { if let said = $1.1.serverId { $0[$1.0] = said } } }

    /// Which earlier host each remote host that is the same server is (`HostConnections.sameServerNames`); the app shows those hosts once, and Remote Hosts says so on their row.
    var sameAs: [UUID: String] { hosts.sameServerNames() }

    private var remote: [(UUID, HostConnection)] {
        hosts.connections.compactMap { connection in
            guard case .remote(let record) = connection.choice else { return nil }
            return (record.id, connection)
        }
    }

    /// Looks at one record again, showing it as being read meanwhile: what Check again in the View sheet asks.
    func check(_ record: ServerRecord) async { await hosts.connection(for: record.id.uuidString)?.check() }

    /// Opens the sessions service of the server at `url` with `token` and returns the version its hello said, throwing why it did not open (the server's refusal of the
    /// token, a timeout, a closed connection). What Add Remote Host asks before keeping a server, which has no connection yet.
    nonisolated static func verify(url: URL, token: String) async throws -> String? {
        let connection = try await ServiceConnection.open(.remote(url, token: token.trimmingCharacters(in: .whitespacesAndNewlines), service: .sessions), timeout: .seconds(5))
        let version = await connection.hello.version
        await connection.close()
        return version
    }
}
