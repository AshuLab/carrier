import Foundation

// The mark of the provider behind an agent (Claude, Codex, Antigravity, OpenCode, Copilot): LobeHub Icons (MIT) bundled as SVGs in
// `Resources/ProviderIcons`. A provider without one keeps its letter.

/// The bundled SVG for an agent's display name (`agentName`) or for a harness (`agy` is Antigravity's), or nil when there is none.
public func providerIconURL(_ agent: String) -> URL? {
    let name = agent.lowercased()
    return carrierResources.url(forResource: name == "agy" ? "antigravity" : name, withExtension: "svg", subdirectory: "ProviderIcons")
}
