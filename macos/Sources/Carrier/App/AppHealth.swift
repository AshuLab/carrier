import Foundation
import CarrierCore

/// What the Settings pages of This Mac's server hold. Every client here is This Mac's host connection's (docs/adr/server/0080): with a remote host in view they
/// still ask and write This Mac, and with This Mac not answering a write is refused in words, never sent to another host.
enum AppHealth {
    /// This Mac's health (the Health page's git, `gh` and agents), asked when the app opens, when it comes forward and on Check again.
    @MainActor static let store = HealthStore(host: HostConnections.shared.thisMac.client)
    /// The health a New session draft reads for the host it starts on: This Mac's is the Health page's, another host's is its own, made when a draft first starts there.
    @MainActor private static var remoteDrafts: [String: HealthStore] = [:]
    @MainActor static func draftHealth(of host: String) -> HealthStore? {
        if host == ServerChoice.thisMacID { return store }
        if let known = remoteDrafts[host] { return known }
        guard let client = HostConnections.shared.host(for: host) else { return nil }
        let made = HealthStore(host: client)
        remoteDrafts[host] = made
        // its first answer: the draft shows what is missing on that host as soon as it starts there
        Task { await made.check(.open) }
        return made
    }
    /// Asks the health the app holds: This Mac's and each remote host a draft has started on.
    @MainActor static func check(_ moment: HealthMoment) async {
        await store.check(moment)
        for draft in remoteDrafts.values { await draft.check(moment) }
    }
    /// The Providers page's state: asked when the app opens too, to write `providers.json` the first time.
    @MainActor static let providers = ProvidersStore(host: HostConnections.shared.thisMac.client.launching(config: .app))
    /// The engine's setup, the checks This Mac's server's doctor makes (`listDoctorChecks`): asked only when the Health tab opens and on Check again.
    @MainActor static let doctor = DoctorStore(host: HostConnections.shared.thisMac.client)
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
