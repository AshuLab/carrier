import Foundation
import CarrierCore

/// What the Settings pages of This Mac's server hold. Every client here is This Mac's host connection's (docs/adr/server/0080): with a remote host in view they
/// still ask and write This Mac, and with This Mac not answering a write is refused in words, never sent to another host.
enum ThisMacStores {
    /// The Providers page's state: asked when the app opens too, to write `providers.json` the first time.
    @MainActor static let providers = ProvidersStore(host: HostConnections.shared.thisMac.client.launching(config: .app))
    /// The skills each role's account has, as its harness lists them: asked when Roles opens and when the person asks again.
    @MainActor static let skillLists = SkillLists(fetch: SkillLists.hostFetch(host: settingsHost))
    /// This Mac's `engine.json` as its server's engine loads it, asked again: a page that opens, the app coming forward, and each save the app sends (`EngineConfigSender`).
    @MainActor static func readEngineConfig() async { await EngineConfigStore.shared.refresh(host: HostConnections.shared.thisMac.id, client: settingsHost()) }
    /// This Mac's `engine.json`, as the server last said it.
    @MainActor static var engineConfig: ServerRead<EngineConfigRead> { EngineConfigStore.shared.read(host: HostConnections.shared.thisMac.id) }
    /// The bots of This Mac's Agent Forge registry, asked again.
    @MainActor static func readForgeAgents() async { await ForgeAgentsStore.shared.refresh(host: HostConnections.shared.thisMac.id, client: settingsHost()) }
    @MainActor static var forgeBots: ForgeBots { ForgeAgentsStore.shared.bots(host: HostConnections.shared.thisMac.id) }
    /// The host the Settings pages read and write: This Mac's.
    @MainActor static func settingsHost() -> SessionsClient { HostConnections.shared.thisMac.client }
}
