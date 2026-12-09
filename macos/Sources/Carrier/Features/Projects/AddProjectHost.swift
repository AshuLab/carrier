import CarrierCore
import CarrierUI
import SwiftUI

// Where the shared sheet works: the host select beside the search field and the line that heads the results (docs/adr/server/0080). Add project is This Mac's and has no select; in New session the sheet acts
// on the draft's host, and choosing another host in the select changes the host of that draft alone: no host becomes "the one in use", and the sheet reads the new one again.

extension AddProjectSheet {
    /// The hosts as Remote Hosts lists them, with what each last said.
    var hostRows: [ServerRow] { Self.hostRowsNow() }

    @MainActor static func hostRowsNow() -> [ServerRow] {
        let local = ServerStatusModel.shared
        return serverRows(choices: HostConnections.shared.showing(ServerRegistry.shared.choices), thisMac: (local.status, local.version), reach: RemoteHostsModel.shared.reach)
    }

    /// The hosts this use of the sheet talks to (`projectSheetHosts`).
    var hosts: ProjectSheetHosts { projectSheetHosts(mode: mode, draftHost: newSession?.hostId, hosts: hostRows.map(\.id), showAll: showAll) }

    /// The host the sheet acts on: This Mac in Add project, the draft's host in New session.
    var actingHost: String { hosts.acts }

    /// The client of the host the sheet acts on, for what the model of its projects does not ask: the sessions, GitHub and the branches of a repository. nil when the app no longer holds the host.
    var client: SessionsClient? { HostConnections.shared.host(for: actingHost) }

    /// The name of the host the sheet acts on as the person knows it.
    var actingHostName: String { hostRows.first { $0.id == actingHost }?.title ?? actingHost }

    /// The select beside the search field, the app's own (`ChoicePopUp`): with several hosts, All hosts and each host by its icon and name (one that cannot be reached says so after its
    /// name and cannot be chosen), then Add Remote Host… under a line (an action of the select, not a choice), which opens the sheet of Settings › Remote Hosts; with one host it names it.
    @ViewBuilder var hostSelect: some View {
        if hosts.showsHostSelect { hostChoices }
    }

    private var hostChoices: some View {
        let rows = hostRows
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
                get: { all ? Self.allHostsId : actingHost },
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
        let id = host ?? actingHost
        let shown = rows.first(where: { $0.id == id })
        return HStack(spacing: Tokens.Space.s6) {
            hostIconImage(shown?.icon ?? .carrier, side: 12, theme: theme).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(shown?.title ?? id).sectionLabel()
        }
        .padding(.horizontal, Tokens.Space.s10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// The host the sheet works on as a quiet line (its icon and name), for the places that act on it: New project.
    var hostLine: some View {
        let chosen = hostRows.first(where: { $0.id == actingHost })
        return HStack(spacing: Tokens.Space.s6) {
            hostIconImage(chosen?.icon ?? .carrier, side: 14, theme: theme).accessibilityHidden(true)
            Text(chosen?.title ?? actingHost).scaledFont(13)
        }
        .accessibilityElement(children: .combine)
    }

    /// What the group of repositories says under its title: the folder a clone goes in, on the host the sheet acts on.
    var reposNote: String {
        let home = model.home
        return Copy.projectsSheetReposNote(path: abbreviatedSheetPath(defaultParent, home: home), host: actingHostName)
    }

    /// The host chosen is the draft's host and no one else's: what was read from the other is dropped and the sheet reads this one (`hostEpoch` restarts its task).
    func useHost(_ row: ServerRow) {
        guard let newSession, row.id != actingHost else { return }
        newSession.choose(host: row.id)
        resetForHost()
    }

    /// A host was added: the menu lists it as its connection hears from it.
    func addedHost() {
        Task { await loadOtherHosts() }
    }

    /// The sections of the other hosts' projects, for what is typed, each as that host's rows; a host that did not answer has none (its heading line says why). Only New session lists other hosts.
    var otherSections: [ProjectSheetSection] {
        hosts.listed.flatMap { id -> [ProjectSheetSection] in
            guard let read = others[id], read.problem == nil else { return [] }
            let state = projectSheetState(mode: mode, query: query, projects: read.rows, home: read.home)
            return ProjectSheetSection.projects(of: id, in: state)
        }
    }

    /// Asks each host the sheet lists besides the one it acts on for its projects, each through the model of its own host, so the list can show them all. Add project lists none and asks none.
    func loadOtherHosts() async {
        let rows = hostRows.filter { hosts.listed.contains($0.id) }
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
        let model = ProjectsHostsModel.shared.model(for: row.choice)
        await model.refresh()
        return OtherHost(rows: model.rows, home: model.home, problem: model.hostReadProblem)
    }

    /// The name of the host a heading or a card is of: the host the sheet acts on when `id` is nil.
    func hostName(_ id: String?) -> String {
        let id = id ?? actingHost
        return hostRows.first(where: { $0.id == id })?.title ?? id
    }

    /// What the card's button of another host does: Reconnect looks at its connection again, as the sidebar's Reconnect does, and then its projects are read again.
    func retryOtherHost(_ id: String, reconnect: Bool) async {
        if reconnect { await HostConnections.shared.connection(for: id)?.check() }
        guard let row = hostRows.first(where: { $0.id == id }) else { return }
        others[id] = await Self.read(row)
    }

    /// The same for the host the sheet acts on, whose projects are the model's.
    func retryChosenHost(reconnect: Bool) async {
        if reconnect { await HostConnections.shared.connection(for: actingHost)?.check() }
        await model.refresh()
    }

    /// A project of a host other than the one the sheet acts on is chosen (New session only): that host becomes the draft's, and the project is chosen on it once the draft has loaded for it.
    func openOnOtherHost(_ item: ProjectSheetResult) {
        guard item.isMissing == false, let id = item.host, let newSession else { return }
        dismiss()
        newSession.choose(host: id, folder: item.path)
    }

    private func resetForHost() {
        others = [:]
        github = ProjectSheetGithub(defaultParent: "")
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
