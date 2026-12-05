import CarrierCore
import CarrierUI
import SwiftUI

// Where the shared sheet works: the host chip beside the search field, its glass menu and the line that heads the results. The sheet shows the server in use (ADR 0069), so
// choosing another host in the menu makes it the one in use, as in Remote Hosts, and the sheet reads it again.

extension AddProjectSheet {
    /// The hosts as Remote Hosts lists them, with what each last said.
    var hostRows: [ServerRow] {
        let local = ServerStatusModel.shared
        return serverRows(choices: ServerRegistry.shared.choices, active: ServerRegistry.shared.active, thisMac: (local.status, local.version), reach: RemoteHostsModel.shared.reach)
    }

    /// The chip: with several hosts, what the list shows (All hosts, or one host's icon and name); it opens the menu.
    var hostChip: some View {
        let rows = hostRows
        let chosen = rows.first(where: \.isChosen)
        let all = showAll && rows.count > 1
        var items = rows.map { HostMenuItem(id: $0.id, icon: hostIconImage($0.icon, side: 16, theme: theme), title: $0.title, detail: $0.detail, isEnabled: $0.tone != .bad || $0.record == nil) }
        if rows.count > 1 { items.insert(HostMenuItem(id: Self.allHostsId, icon: hostIconImage(.server, side: 16, theme: theme), title: Copy.projectsAllHosts(), detail: Copy.projectsAllHostsDetail()), at: 0) }
        return HostChip(
            icon: hostIconImage(all ? .server : (chosen?.icon ?? .carrier), side: 14, theme: theme),
            name: all ? Copy.projectsAllHosts() : (chosen?.title ?? ServerRegistry.shared.active.displayName()),
            isOpen: hostMenuOpen
        ) { hostMenuOpen.toggle() }
        .help(Copy.projectsHostMenuLabel())
        .hostMenu(
            isPresented: $hostMenuOpen, label: Copy.projectsHostMenuLabel(), items: items, chosen: all ? Self.allHostsId : chosen?.id,
            addTitle: Copy.serversAddHost(),
            choose: { id in
                if id == Self.allHostsId {
                    showAll = true
                } else if let row = rows.first(where: { $0.id == id }) {
                    showAll = false
                    useHost(row)
                }
            },
            add: { addingHost = true }
        )
    }

    static let allHostsId = "all-hosts"

    /// The line over a host's results that says whose projects they are: its icon and name. `host` is nil for the host the sheet acts on.
    func hostHeading(_ host: String?) -> some View {
        let rows = hostRows
        let shown = host.flatMap { id in rows.first(where: { $0.id == id }) } ?? rows.first(where: \.isChosen)
        return HStack(spacing: Tokens.Space.s6) {
            hostIconImage(shown?.icon ?? .carrier, side: 12, theme: theme).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(shown?.title ?? ServerRegistry.shared.active.displayName()).sectionLabel()
        }
        .padding(.horizontal, Tokens.Space.s10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// The host the sheet works on as a quiet line (its icon and name), for the places that act on it: New project.
    var hostLine: some View {
        let chosen = hostRows.first(where: \.isChosen)
        return HStack(spacing: Tokens.Space.s6) {
            hostIconImage(chosen?.icon ?? .carrier, side: 14, theme: theme).accessibilityHidden(true)
            Text(chosen?.title ?? ServerRegistry.shared.active.displayName()).scaledFont(13)
        }
        .accessibilityElement(children: .combine)
    }

    /// What the group of repositories says under its title: the folder a clone goes in, on the host in use.
    var reposNote: String {
        let home = model.home
        return Copy.projectsSheetReposNote(path: abbreviatedSheetPath(defaultParent, home: home), host: ServerRegistry.shared.active.displayName())
    }

    /// The host chosen becomes the one in use: what was read from the other is dropped and the sheet reads this one (`hostEpoch` restarts its task).
    func useHost(_ row: ServerRow) {
        guard row.isChosen == false else { return }
        ServerRegistry.shared.select(row.choice)
        SessionsClient().refreshSessions(archived: false)
        SessionsHostStarter.shared.checkAtOpen()
        resetForHost()
    }

    /// A host was added: the menu lists it once it has been looked at.
    func addedHost() {
        Task {
            await RemoteHostsModel.shared.refresh(ServerRegistry.shared.choices.compactMap { if case .remote(let record) = $0 { record } else { nil } })
            await loadOtherHosts()
        }
    }

    /// The sections of the other hosts' projects, for what is typed, each as that host's rows; a host that did not answer has none (its heading line says why).
    var otherSections: [ProjectSheetSection] {
        hostRows.filter { $0.isChosen == false }.flatMap { row -> [ProjectSheetSection] in
            guard let read = others[row.id], read.problem == nil else { return [] }
            let state = projectSheetState(mode: mode, query: query, projects: read.rows, home: read.home)
            return ProjectSheetSection.projects(of: row.id, in: state)
        }
    }

    /// Asks each host the sheet does not act on for its projects, each through a connection of its own, so the list can show them all.
    func loadOtherHosts() async {
        let rows = hostRows.filter { $0.isChosen == false }
        var read: [String: OtherHost] = [:]
        await withTaskGroup(of: (String, OtherHost).self) { group in
            for row in rows { group.addTask { (row.id, await Self.read(row)) } }
            for await (id, host) in group { read[id] = host }
        }
        others = read
    }

    @MainActor private static func read(_ row: ServerRow) async -> OtherHost {
        guard row.tone != .bad || row.record == nil else { return OtherHost(rows: [], home: "", problem: row.detail) }
        let choice = row.choice
        let model = ProjectsModel(host: SessionsClient(address: { ServerRegistry.shared.address(of: choice, for: .sessions) }), isLocal: { choice.isLocal })
        await model.refresh()
        return OtherHost(rows: model.rows, home: model.home, problem: model.hostProblem)
    }

    /// A project of a host other than the one the sheet acts on is chosen: that host becomes the one in use (its sessions are shown and the plan is made on it), and then the project is used there.
    func openOnOtherHost(_ item: ProjectSheetResult) {
        guard item.isMissing == false, let id = item.host, let row = hostRows.first(where: { $0.id == id }) else { return }
        ServerRegistry.shared.select(row.choice)
        SessionsClient().refreshSessions(archived: false)
        SessionsHostStarter.shared.checkAtOpen()
        dismiss()
        let path = item.path
        if let newSession {
            Task {
                await newSession.load()
                await newSession.choose(folder: path)
            }
        } else {
            Task {
                await model.refresh()
                openProject(path)
            }
        }
    }

    private func resetForHost() {
        others = [:]
        github = ProjectSheetGithub(defaultParent: "")
        capabilities = []
        sessions = []
        problem = nil
        highlightedId = nil
        hostEpoch += 1
    }
}

/// What another host said when the sheet asked it for its projects.
struct OtherHost {
    var rows: [ProjectRow]
    var home: String
    /// Why it could not be read, in words; nil when it answered.
    var problem: String?
}
