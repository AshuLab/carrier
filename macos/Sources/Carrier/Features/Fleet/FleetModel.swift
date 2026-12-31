import CarrierCore
import Foundation
import Observation

/// What the views of Fleet read: the facts of This Mac's server (`FleetFacts`) and where Fleet stands (`FleetState`), from the stores the Settings pages already keep. The only thing it asks that they do not
/// is `getEngineSetup` (the `gh` login and the Agent Forge bots), kept here; a failed ask keeps the last answer, as the other stores do. The rules are in `CarrierCore/Fleet/`.
@MainActor @Observable final class FleetModel {
    static let shared = FleetModel()

    /// What `getEngineSetup` last said; nil until it did.
    private(set) var setup: EngineSetupRead?
    /// A look at the host is running (the Check again buttons say so).
    private(set) var looking = false

    /// The last snapshot, in the Carrier folder; read on first use, which is after `--fixture` chose its folder.
    @ObservationIgnored private lazy var keeper = SnapshotKeeper(places: CarrierPlaces())

    func hear(_ state: ConnectionState) { keeper.hear(state) }

    /// What the window draws: the live snapshot, or the kept one while the engine is off.
    func shown(_ state: ConnectionState?) -> ShownSnapshot? { keeper.shown(state) }

    private var host: HostConnection { HostConnections.shared.thisMac }

    var facts: FleetFacts {
        let providers: HostProviders? = if case .reply(let reply) = ThisMacStores.providers.outcome { reply } else { nil }
        return FleetFacts(setup: setup, providers: providers, projects: ProjectsModel.thisMac.rows, config: EngineConfigStore.shared.read(host: host.id))
    }

    /// Where Fleet stands. It reads only the file and the login and bots, not the accounts or the projects, so a window that draws from it is not drawn again each time those change.
    func state(_ connection: ConnectionState?) -> FleetState {
        let facts = FleetFacts(setup: setup, providers: nil, projects: [], config: EngineConfigStore.shared.read(host: host.id))
        return FleetState(
            connection: connection, facts: facts, configExisted: EngineConfigStore.shared.configExists(host: host.id), missingTools: SetupController.shared.missing)
    }

    /// Asks the server for what Fleet's views draw from, and the projects when `projects` (the wizard's repositories; the app follows them anyway).
    func refresh(projects: Bool = false) async {
        looking = true
        defer { looking = false }
        let client = host.client
        async let config = EngineConfigStore.shared.refresh(host: host.id, client: client)
        async let providers: Void = ThisMacStores.providers.load()
        async let projectRows: Void = projects ? ProjectsModel.thisMac.refresh() : ()
        do { setup = try await client.engineSetup() } catch {
            // a host that does not answer or is older than the app is expected; the views say what is missing in words
            if case ControlError.remote = error {} else if case ControlError.closed = error {} else if case ControlError.timeout = error {} else if case ControlError.unanswered = error {} else {
                FileHandle.standardError.write(Data("carrier: reading what Fleet's setup needs from the server: \(error)\n".utf8))
            }
        }
        _ = await (config, providers, projectRows)
    }
}
