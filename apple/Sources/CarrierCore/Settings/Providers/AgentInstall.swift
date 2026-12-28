import Foundation

/// How a person installs an agent that is not on this Mac: Carrier shows it and never runs it.
public struct AgentInstall: Equatable, Decodable, Sendable {
    /// The line its maker gives; nil when it gives none, and its page says how.
    public let command: String?
    public let page: URL
}

/// The makers' own install lines and pages, or the npm package the ACP registry names (read 2026-12-28); nothing a host or a file says is ever part of one.
/// The web client reads the same file (`web/src/features/settings/providers/account-words.ts`).
private let installs: [String: AgentInstall] = carrierResources.url(forResource: "agent-installs", withExtension: "json")
    .flatMap { try? JSONDecoder().decode([String: AgentInstall].self, from: Data(contentsOf: $0)) } ?? [:]

/// How to install an agent, by its harness; nil for an `acp` account, which is whatever its person wrote.
public func agentInstall(_ harness: String) -> AgentInstall? { installs[harness] }
