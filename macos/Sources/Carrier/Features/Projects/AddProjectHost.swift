import CarrierCore
import CarrierUI
import SwiftUI

// Where the shared sheet works: the host select beside the search field and what says which host a screen or a problem is of (docs/adr/server/0080). Add project is of the host it was opened for and has no select; in New session the sheet acts
// on the draft's host, and choosing another host in the select changes the host of that draft alone: no host becomes "the one in use", and the sheet reads the new one again.

extension AddProjectSheet {
    /// The hosts as Remote Hosts lists them, with what each last said.
    var hostRows: [ServerRow] { Self.hostRowsNow() }

    @MainActor static func hostRowsNow() -> [ServerRow] {
        let local = ServerStatusModel.shared
        return serverRows(choices: HostConnections.shared.showing(ServerRegistry.shared.choices), thisMac: (local.status, local.version), reach: RemoteHostsModel.shared.reach)
    }

    /// The hosts this use of the sheet talks to (`projectSheetHosts`).
    var hosts: ProjectSheetHosts { projectSheetHosts(mode: mode, draftHost: mode == .settings ? settingsHost : newSession?.hostId, hosts: hostRows.map(\.id), showAll: showAll) }

    /// The host the sheet acts on: the one it was opened for in Add project, the draft's host in New session.
    var actingHost: String { hosts.acts }

    /// The client of the host the sheet acts on, for what the model of its projects does not ask: the sessions, GitHub and the branches of a repository. nil when the app no longer holds the host.
    var client: SessionsClient? { HostConnections.shared.host(for: actingHost) }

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
            capsule: 40,
            selection: Binding(
                get: { all ? Self.allHostsId : actingHost },
                set: { id in
                    if id == Self.allHostsId {
                        showAll = true
                        // picking one host dropped what the others had said
                        Task { await loadOtherHosts() }
                    } else if let row = rows.first(where: { $0.id == id }), row.tone != .bad || row.record == nil {
                        showAll = false
                        useHost(row)
                    }
                })
        )
        .fixedSize()
    }

    static let allHostsId = "all-hosts"

    /// The title over what the list says of one host when it could not be read: its icon and name. `host` is nil for the host the sheet acts on.
    func hostHeading(_ host: String?) -> some View {
        let id = host ?? actingHost
        let shown = hostRows.first(where: { $0.id == id })
        return PickerSectionLabel(title: shown?.title ?? id) {
            hostIconImage(shown?.icon ?? .carrier, side: 12, theme: theme).foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }

    /// The host the sheet works on as a quiet line (its icon and name), where the list has its select, at the head of the screens that act on it.
    var hostLine: some View {
        let chosen = hostRows.first(where: { $0.id == actingHost })
        return HStack(spacing: Tokens.Space.s6) {
            hostIconImage(chosen?.icon ?? .carrier, side: 12, theme: theme).accessibilityHidden(true)
            Text(chosen?.title ?? actingHost).scaledFont(13).lineLimit(1)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, Tokens.Space.s8)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    /// `hostLine` where the person can tell hosts apart; nothing with one.
    @ViewBuilder var place: some View {
        if hosts.offered.count > 1 { hostLine }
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

    /// Asks each host the sheet lists besides the one it acts on for its projects, each through the model of its own host, so the list can show them all. Add project lists none and asks none.
    func loadOtherHosts() async {
        let rows = hostRows.filter { hosts.listed.contains($0.id) }
        await withTaskGroup(of: (String, OtherHost).self) { group in
            for row in rows {
                let held = sessions[row.id] ?? []
                group.addTask { (row.id, await Self.read(row, sessions: held)) }
            }
            // each host's projects as it answers: a slow one holds nothing back
            for await (id, host) in group { others[id] = host }
        }
    }

    /// What `row`'s host says of its projects, asked through its own connection, with `sessions` for when each was last worked in; a host the menu already says does not answer is not asked.
    @MainActor static func read(_ row: ServerRow, sessions: [SessionRow] = []) async -> OtherHost {
        guard row.tone != .bad || row.record == nil else { return OtherHost(rows: [], home: "", problem: .unreachable(detail: row.detail)) }
        let model = ProjectsHostsModel.shared.model(for: row.choice)
        await model.refresh()
        return OtherHost(rows: model.sheetRows(sessions: sessions), home: model.home, problem: model.hostReadProblem)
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
        others[id] = await Self.read(row, sessions: sessions[id] ?? [])
    }

    /// The same for the host the sheet acts on, whose projects are the model's.
    func retryChosenHost(reconnect: Bool) async {
        if reconnect { await HostConnections.shared.connection(for: actingHost)?.check() }
        await model.refresh()
        await readRepositories()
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
        (repositoriesAsked, allRepositories) = (false, false)
        problem = nil
        highlight = ProjectSheetHighlight()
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
