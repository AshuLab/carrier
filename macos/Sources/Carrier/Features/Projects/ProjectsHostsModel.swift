import CarrierCore
import Foundation
import Observation

/// What the Projects page reads of the hosts that are not the one in use, one `ProjectsModel` each through a connection of its own (as the project sheet does, `loadOtherHosts`), so the
/// page can list every host's projects at once; the host in use is `ProjectsModel.shared`. Each host is read on its own and says so as soon as it has (`reading`, `loaded`), so a
/// fast host shows its rows while a slow one still shows its skeleton, and a host read again keeps its rows meanwhile. A server that cannot be reached is not asked (its section says
/// so); the figures are the ones it last measured, never a new measuring.
@MainActor @Observable final class ProjectsHostsModel {
    static let shared = ProjectsHostsModel()

    private(set) var models: [String: ProjectsModel] = [:]
    /// The hosts being asked now.
    private(set) var reading: Set<String> = []

    /// Whether the host has said something (its projects, or why not) at least once, which is what makes a new read a refresh.
    func loaded(_ id: String) -> Bool { models[id]?.loaded == true }

    /// Reads each host but the one in use that answers, or was not given up on (`reach` says a server did not answer), all at once and each marked as it finishes; a host that is gone
    /// from the list is forgotten.
    func refresh(_ choices: [ServerChoice], inUse: ServerChoice, reach: [UUID: HostReach]) async {
        let others = choices.filter { $0.id != inUse.id }
        let ids = Set(others.map(\.id))
        models = models.filter { ids.contains($0.key) }
        reading = reading.filter { ids.contains($0) }
        var asked: [(id: String, model: ProjectsModel)] = []
        for choice in others {
            if case .remote(let record) = choice, reach[record.id] == .unreachable { continue }
            if models[choice.id] == nil {
                models[choice.id] = ProjectsModel(host: SessionsClient(address: { ServerRegistry.shared.address(of: choice, for: .sessions) }), isLocal: { choice.isLocal })
            }
            if let model = models[choice.id] { asked.append((choice.id, model)) }
        }
        reading.formUnion(asked.map(\.id))
        await withTaskGroup(of: Void.self) { group in
            for (id, model) in asked {
                group.addTask { @MainActor in
                    await model.refresh()
                    await model.refreshDisk(.read)
                    self.reading.remove(id)
                }
            }
        }
    }
}
