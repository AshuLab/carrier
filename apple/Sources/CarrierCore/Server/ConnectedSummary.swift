import Foundation

/// What the iPhone's "You're connected" screen says of the server just added: only what the server has said, nil for what it has not.
public struct ConnectedSummary: Equatable {
    /// A session that waits for the person, as the card under the numbers names it.
    public struct Waiting: Equatable {
        public let title: String
        /// Its project and its agent.
        public let detail: String
    }

    /// The sessions that are not archived; nil while the server has not answered a list.
    public let sessions: Int?
    /// The agents whose program the server found; nil until it says what it offers.
    public let agents: Int?
    /// The latest session that waits for the person and is not snoozed.
    public let waiting: Waiting?

    public init(_ update: SessionsUpdate?, offers: HostOffers?, now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) {
        let read = update.flatMap { $0.stale ? nil : $0 }
        sessions = read?.active.count
        agents = offers.map { $0.agents.filter(\.found).count }
        let row = sessionRows(read?.active ?? [], bundle: bundle, locale: locale)
            .filter { row in row.state == .waiting && (row.snoozedUntil.map { $0 <= now } ?? true) }
            .max { $0.updatedAt < $1.updatedAt }
        waiting = row.map { row in
            let account = offers?.accounts[offers?.account(of: row.agent) ?? row.agent]
            let agent = account?.identity.label ?? account?.displayName ?? agentName(offers?.harness(of: row.agent) ?? row.agent)
            return Waiting(title: row.title, detail: [row.workspace, agent].filter { $0.isEmpty == false }.joined(separator: " · "))
        }
    }
}

extension HostConnection {
    /// How many projects the host has, for that screen; nil while it cannot say.
    public func projectCount() async -> Int? { try? await client.listProjects().count }
}
