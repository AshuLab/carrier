import CarrierCore
import CarrierUI
import SwiftUI

// Where the shared sheet works: the host select beside the search field and the line that heads the results. The sheet shows the server in use (ADR 0069), so
// choosing another host in the menu makes it the one in use, as in Remote Hosts, and the sheet reads it again.

// step 2: the sheet acts on the server in use (`ServerRow.isChosen`, `ServerRegistry.shared.active` for the names, `select` in `useHost` and below, `SessionsClient()` for the refreshes); it takes the host the person picks in the sheet, with no global select.
extension AddProjectSheet {
    /// The hosts as Remote Hosts lists them, with what each last said.
    var hostRows: [ServerRow] { Self.hostRowsNow() }

    @MainActor static func hostRowsNow() -> [ServerRow] {
        let local = ServerStatusModel.shared
        return serverRows(choices: ServerRegistry.shared.choices, active: ServerRegistry.shared.active, thisMac: (local.status, local.version), reach: RemoteHostsModel.shared.reach)
    }

    /// The select beside the search field, the app's own (`ChoicePopUp`): with several hosts, All hosts and each host by its icon and name (one that cannot be reached says so after its
    /// name and cannot be chosen), then Add Remote Host… under a line (an action of the select, not a choice), which opens the sheet of Settings › Remote Hosts; with one host it names it.
    var hostSelect: some View {
        let rows = hostRows
        let chosen = rows.first(where: \.isChosen)
        let all = showAll && rows.count > 1
        var options = rows.map { row -> (value: String, title: String) in
            let down = row.tone == .bad && row.record != nil
            return (row.id, down ? "\(row.title) · \(row.detail.components(separatedBy: " · ").first ?? "")" : row.title)
        }
        var icons = rows.map { Optional(hostMenuIconImage($0.icon, side: 14, theme: theme)) }
        if rows.count > 1 {
            options.insert((Self.allHostsId, Copy.projectsAllHosts()), at: 0)
            icons.insert(hostMenuIconImage(.server, side: 14, theme: theme), at: 0)
        }
        let plus = IconImages.inline(.plus, side: 14, set: theme.iconSet, weight: theme.iconWeight).tinted(.labelColor, size: NSSize(width: 14, height: 14))
        return ChoicePopUp(
            label: Copy.projectsHostMenuLabel(), options: options, icons: icons,
            action: SelectMenu.Action(title: Copy.serversAddHost(), icon: Image(nsImage: plus)) { addingHost = true },
            selection: Binding(
                get: { all ? Self.allHostsId : (chosen?.id ?? ServerRegistry.shared.active.id) },
                set: { id in
                    if id == Self.allHostsId {
                        showAll = true
                    } else if let row = rows.first(where: { $0.id == id }), row.tone != .bad || row.record == nil {
                        showAll = false
                        useHost(row)
                    }
                })
        )
        .fixedSize()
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

    /// A host was added: the menu lists it as its connection hears from it.
    func addedHost() {
        Task { await loadOtherHosts() }
    }

    /// The sections of the other hosts' projects, for what is typed, each as that host's rows; a host that did not answer has none (its heading line says why).
    var otherSections: [ProjectSheetSection] {
        hostRows.filter { $0.isChosen == false }.flatMap { row -> [ProjectSheetSection] in
            guard let read = others[row.id], read.problem == nil else { return [] }
            let state = projectSheetState(mode: mode, query: query, projects: read.rows, home: read.home)
            return ProjectSheetSection.projects(of: row.id, in: state)
        }
    }

    /// Asks each host the sheet does not act on for its projects, each through the client of its own host connection, so the list can show them all.
    func loadOtherHosts() async {
        let rows = hostRows.filter { $0.isChosen == false }
        var read: [String: OtherHost] = [:]
        await withTaskGroup(of: (String, OtherHost).self) { group in
            for row in rows { group.addTask { (row.id, await Self.read(row)) } }
            for await (id, host) in group { read[id] = host }
        }
        others = read
    }

    /// What `row`'s host says of its projects, asked through its own connection; a host the menu already says does not answer is not asked.
    @MainActor static func read(_ row: ServerRow) async -> OtherHost {
        guard row.tone != .bad || row.record == nil else { return OtherHost(rows: [], home: "", problem: .unreachable(detail: row.detail)) }
        let choice = row.choice
        let model = ProjectsModel(host: HostConnections.shared.client(for: choice), isLocal: { choice.isLocal }, name: { choice.displayName() })
        await model.refresh()
        return OtherHost(rows: model.rows, home: model.home, problem: model.hostReadProblem)
    }

    /// The name of the host a heading or a card is of: the host the sheet acts on when `id` is nil.
    func hostName(_ id: String?) -> String {
        let rows = hostRows
        return (id.flatMap { id in rows.first(where: { $0.id == id }) } ?? rows.first(where: \.isChosen))?.title ?? ServerRegistry.shared.active.displayName()
    }

    /// What the card's button of another host does: Reconnect looks at its connection again, as the sidebar's Reconnect does, and then its projects are read again.
    func retryOtherHost(_ id: String, reconnect: Bool) async {
        if reconnect { await HostConnections.shared.connection(for: id)?.check() }
        guard let row = hostRows.first(where: { $0.id == id }) else { return }
        others[id] = await Self.read(row)
    }

    /// The same for the host the sheet acts on, whose projects are the model's.
    func retryChosenHost(reconnect: Bool) async {
        if reconnect, let id = hostRows.first(where: \.isChosen)?.id { await HostConnections.shared.connection(for: id)?.check() }
        await model.refresh()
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
    /// Why it could not be read; nil when it answered.
    var problem: HostReadProblem?
}
