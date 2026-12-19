import CarrierCore
import Foundation
import Observation

extension ProjectsModel {
    /// This Mac's server's projects: This Mac's page of Settings reads and edits them (Watching, Add project, the Projects page's own section), whichever host the app is looking at (docs/adr/server/0080).
    static let thisMac = ProjectsModel(
        host: HostConnections.shared.thisMac.client.launching(config: .app), isLocal: { true }, name: { HostConnections.shared.thisMac.name })
}

/// The projects of each host, one `ProjectsModel` each through the client of that host's connection (`HostConnections`): This Mac's is `ProjectsModel.thisMac`, followed by the app, and a remote host's is made the first time
/// it is asked for. There is no list of "the" host's projects: whatever draws a project (the sidebar's tiles, the palette, a session's menu, the Projects page, the sheet of New session) asks for the list of the host the
/// session or project is on. Each remote host is read on its own and says so as soon as it has (`reading`, `loaded`), so a fast host shows its rows while a slow one still shows its skeleton, and a host read again keeps its
/// rows meanwhile. A server whose connection says it cannot be reached is not asked (its section says so); the figures are the ones it last measured, never a new measuring.
/// A host says when its projects change (docs/adr/server/0081): it is read when it does and on a slow safety read, by its own model; it is asked at a pace only while its model does not listen (it did not answer, or the connection dropped).
@MainActor @Observable final class ProjectsHostsModel {
    static let shared = ProjectsHostsModel()

    /// The remote hosts' models; This Mac's is `ProjectsModel.thisMac`.
    private(set) var models: [String: ProjectsModel] = [:]
    /// The hosts being asked now.
    private(set) var reading: Set<String> = []

    /// Whether the host has said something (its projects, or why not) at least once, which is what makes a new read a refresh.
    func loaded(_ id: String) -> Bool { existing(forHost: id)?.loaded == true }

    /// The model of a host, made the first time it is asked for: the Projects page's lists read through it, and so does the page of one of its projects.
    func model(for choice: ServerChoice) -> ProjectsModel {
        if choice.isLocal { return .thisMac }
        if let known = models[choice.id] { return known }
        let made = ProjectsModel(
            host: HostConnections.shared.client(for: choice), isLocal: { false }, name: { choice.displayName() },
            reachable: { HostConnections.shared.connection(for: choice.id)?.reach.isSilent != true })
        models[choice.id] = made
        return made
    }

    /// The model of a host that has one already; nil for a remote host that was never read. What a view reads while it draws, since it makes nothing.
    func existing(forHost id: String) -> ProjectsModel? {
        id == ServerChoice.thisMacID ? .thisMac : models[id]
    }

    /// The projects of the host `id`, for the lists that draw a session's or project's tile; none until the host has been read.
    func rows(ofHost id: String) -> [ProjectRow] { existing(forHost: id)?.rows ?? [] }

    /// Reads each remote host that answers, or was not given up on (its connection's `reach` says it did not answer), all at once and each marked as it finishes; a host that is gone from the list is forgotten.
    /// Each host's model is also told to listen for its notices. With `immediate` false a host whose model listens is not read here (its model reads it), unless it never was: the Projects page reads everything when
    /// it opens and then only the figures of the disk, and the app-wide read leaves a host that pushes alone.
    func refresh(_ choices: [ServerChoice], measuring: Bool = true, immediate: Bool = true) async {
        let remotes = choices.filter { $0.isLocal == false }
        let ids = Set(remotes.map(\.id))
        for (id, gone) in models where ids.contains(id) == false { gone.stopFollowing() }
        models = models.filter { ids.contains($0.key) }
        reading = reading.filter { ids.contains($0) }
        var asked: [(id: String, model: ProjectsModel)] = []
        for choice in remotes {
            if HostConnections.shared.connection(for: choice.id)?.reach.isSilent == true { continue }
            asked.append((choice.id, model(for: choice)))
        }
        reading.formUnion(asked.map(\.id))
        await withTaskGroup(of: Void.self) { group in
            for (id, model) in asked {
                group.addTask { @MainActor in
                    if immediate || model.loaded == false || model.isListening == false { await model.refresh() }
                    await model.followNotices()
                    if measuring { await model.refreshDisk(.read) }
                    self.reading.remove(id)
                }
            }
        }
    }

    /// The Projects pages open: they read the remote hosts themselves, figures included, so `followRemotes` leaves them to it.
    private(set) var pagesOpen = 0
    func pageOpened() { pagesOpen += 1 }
    func pageClosed() { pagesOpen = max(0, pagesOpen - 1) }

    /// Keeps the remote hosts' project lists for as long as the app lives, so the sidebar's tiles and the palette have them: a host is read by its own model on its notices and on a safety read
    /// (this only starts it, and reads a host the first time), and one whose model does not listen is read every 15 seconds (a remote host is never asked faster); the figures of the disk are the Projects page's (`pageOpened`).
    /// This Mac's list is followed on its own (`ProjectsModel.follow`).
    func followRemotes() async {
        while Task.isCancelled == false {
            if pagesOpen == 0 { await refresh(HostConnections.shared.showing(ServerRegistry.shared.choices), measuring: false, immediate: false) }
            try? await Task.sleep(for: .seconds(15))
        }
    }

    /// Reads what the views that draw projects depend on, so that a change of any host's projects (or a host added) is told to `withObservationTracking`.
    func trackRows() {
        _ = ProjectsModel.thisMac.rows
        _ = models
        for model in models.values { _ = model.rows }
    }
}
