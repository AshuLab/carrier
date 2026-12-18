import CarrierCore
import CarrierUI
import SwiftUI

/// A debug list of the servers and what each one says, so fixture mode and the connections can be seen before the real screens (the Servers view and the onboarding) exist. Its words are not the app's copy and go with it.
struct ServersDebug: View {
    let connections: HostConnections

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            if connections.connections.isEmpty { Text("No servers").foregroundStyle(.secondary) }
            ForEach(connections.connections) { ServerRow(connection: $0) }
        }
    }
}

private struct ServerRow: View {
    let connection: HostConnection
    @State private var check: ServerCheck?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(connection.name).scaledFont(15, weight: .semibold)
                Spacer()
                Text(reach).scaledFont(13).foregroundStyle(.secondary)
            }
            if case .remote(let record) = connection.choice {
                Text(record.url.absoluteString).scaledFont(12).foregroundStyle(.secondary)
                Text("/info: \(info)").scaledFont(12).foregroundStyle(.secondary)
                    // each address is looked at when it appears and again when the host's state changes
                    .task(id: connection.reach) { check = await checkServer(record.url, token: token(of: record)) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var reach: String {
        switch connection.reach {
        case .reading: "reading"
        case .connected(let version): "connected" + (version.map { " " + $0 } ?? "")
        case .unreachable: "not answering"
        case .refused: "needs a token"
        case .sessionsDown: "sessions down"
        }
    }

    private var info: String {
        switch check {
        case nil: "checking"
        case .answered(let info)?: "answered, protocol \(info.protocolVersion), \(info.version)"
        case .needsToken?: "asks for a token"
        case .noAnswer?: "no answer"
        case .differentVersion(let match, _)?: "different version (\(match))"
        case .unexpectedStatus(let status)?: "answered \(status)"
        }
    }

    private func token(of record: ServerRecord) -> String {
        guard case .webSocket(_, let token) = ServerRegistry.shared.address(of: record, for: .sessions) else { return "" }
        return token
    }
}
