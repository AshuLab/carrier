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

    /// The chip: the icon and the name of the host in use; it opens the menu.
    var hostChip: some View {
        let rows = hostRows
        let chosen = rows.first(where: \.isChosen)
        return HostChip(
            icon: hostIconImage(chosen?.icon ?? .carrier, side: 14, theme: theme),
            name: chosen?.title ?? ServerRegistry.shared.active.displayName(),
            isOpen: hostMenuOpen
        ) { hostMenuOpen.toggle() }
        .help(Copy.projectsHostMenuLabel())
        .hostMenu(
            isPresented: $hostMenuOpen, label: Copy.projectsHostMenuLabel(),
            items: rows.map { HostMenuItem(id: $0.id, icon: hostIconImage($0.icon, side: 16, theme: theme), title: $0.title, detail: $0.detail, isEnabled: $0.tone != .bad || $0.record == nil) },
            chosen: chosen?.id, addTitle: Copy.serversAddHost(),
            choose: { id in if let row = rows.first(where: { $0.id == id }) { useHost(row) } },
            add: { addingHost = true }
        )
    }

    /// The line over the results that says whose projects they are: the host's icon and name, and its state in words.
    var hostHeading: some View {
        let chosen = hostRows.first(where: \.isChosen)
        return HStack(spacing: Tokens.Space.s6) {
            hostIconImage(chosen?.icon ?? .carrier, side: 12, theme: theme).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(chosen?.title ?? ServerRegistry.shared.active.displayName()).sectionLabel()
        }
        .padding(.horizontal, Tokens.Space.s10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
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
        Task { await RemoteHostsModel.shared.refresh(ServerRegistry.shared.choices.compactMap { if case .remote(let record) = $0 { record } else { nil } }) }
    }

    private func resetForHost() {
        github = ProjectSheetGithub(defaultParent: "")
        capabilities = []
        sessions = []
        problem = nil
        highlightedId = nil
        hostEpoch += 1
    }
}
