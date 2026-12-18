import CarrierCore
import Foundation
import Observation

/// The app's servers and its connections to them: the servers the person added, kept in the app's own Application Support with each token in the Keychain, or, with `--fixture`, the fake servers of `Fixtures/hosts.json` and nothing on disk.
/// There is no This Mac on the phone: the connections are the servers and nothing else. Every screen reads `connections`; none of them knows what brings a change.
@MainActor @Observable final class PhoneServers {
    /// Launched with `--fixture`: the servers are fake ones on loopback, with no Keychain and no file.
    let fixtureMode = CommandLine.arguments.contains("--fixture")
    let connections = HostConnections.shared
    @ObservationIgnored private var fixtureHosts: FixtureHosts?

    init() {
        let registry = ServerRegistry.shared
        guard fixtureMode else {
            let places = CarrierPlaces(folder: URL.applicationSupportDirectory.appendingPathComponent("Carrier").path)
            registry.use(file: StateFile(fileURL: URL(fileURLWithPath: places.servers), label: "servers"), tokens: KeychainTokenStore(), thisMac: false)
            return
        }
        registry.use(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
        do {
            guard let hosts = Bundle.main.url(forResource: "hosts", withExtension: "json") else { throw FixtureError.unreadable("hosts.json") }
            fixtureHosts = try FixtureHosts(plan: FixtureHosts.Plan(fixtures: hosts.deletingLastPathComponent().path), registry: registry, down: false, reading: false)
        } catch {
            FileHandle.standardError.write(Data("carrier: --fixture failed: \(error)\n".utf8))
            exit(1)
        }
    }
}
