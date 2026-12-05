import CarrierCore
import CarrierUI
import SwiftUI

/// The Remote Hosts page of Settings (docs/macos/settings-servers.md): This Mac and the servers of other Macs the person added, each with whether it answers and
/// its version, which one the app shows sessions from, and how to add another. The rows and the words are `serverRows` and `serverAddProblem`; what is kept is
/// `ServerRegistry.shared` (docs/adr/server/0069). Choosing a server moves the sessions and their chat at once: the list is asked again and the sessions service is
/// looked at again.
struct ServersTabView: View {
    private let local = ServerStatusModel.shared
    private let hosts = RemoteHostsModel.shared
    @State private var choices = ServerRegistry.shared.choices
    @State private var adding = false
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        let rows = serverRows(
            choices: choices, active: ServerRegistry.shared.active, thisMac: (local.status, local.version), reach: hosts.reach)
        SettingsPageBody {
            SettingsGroup(id: "hosts", title: Copy.serversGroupHosts(), footer: Copy.serversInUseFooter(), accessory: {
                Button { adding = true } label: { Text(Copy.serversAddHost()) }
                    .buttonStyle(SecondaryCapsuleButtonStyle())
            }) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in hostRow(row, first: index == 0) }
            }
            SettingsGroup(id: "use-another-mac", title: Copy.serversGroupHowTo()) {
                SettingsTabRow(title: Copy.serversStep1Title(), detail: Copy.serversStep1Detail(), first: true) { EmptyView() }
                SettingsTabRow(title: Copy.serversStep2Title(), detail: Copy.serversStep2Detail()) { EmptyView() }
                SettingsTabRow(title: Copy.serversStep3Title(), detail: Copy.serversStep3Detail()) { EmptyView() }
            }
        }
        // the page looks again at each server while it is open, and at this Mac's; the task goes with the page
        .task {
            while Task.isCancelled == false {
                async let thisMac: Void = local.refresh()
                await hosts.refresh(ServerRegistry.shared.choices.compactMap { if case .remote(let record) = $0 { record } else { nil } })
                await thisMac
                try? await Task.sleep(for: .seconds(8))
            }
        }
        .onAppear { choices = ServerRegistry.shared.choices }
        .sheet(isPresented: $adding) {
            AddRemoteHostSheet {
                choices = ServerRegistry.shared.choices
                Task { await hosts.refresh(remoteRecords) }
            }
            .themed()
        }
    }

    private var remoteRecords: [ServerRecord] { ServerRegistry.shared.choices.compactMap { if case .remote(let record) = $0 { record } else { nil } } }

    /// A row is clickable all over and chooses its server; Remove inside it keeps its own click. The server in use has the mark.
    private func hostRow(_ row: ServerRow, first: Bool) -> some View {
        SettingsTabRow(title: row.title, detail: row.detail, first: first, leading: AnyView(ServerTile(tone: row.tone, icon: row.icon, remote: row.record != nil))) {
            HStack(spacing: Tokens.Space.s10) {
                if let record = row.record {
                    IconButton(icon: .trash, name: Copy.serversRemoveNamed(server: row.title)) { remove(record, wasInUse: row.isChosen) }
                }
                // the same slot in every row: the host the sessions come from says so, and each other host has the button that makes it so
                Group {
                    if row.isChosen {
                        StatusChip(text: Copy.serversShowingSessions(), tint: .green)
                    } else {
                        Button { choose(row) } label: { Text(Copy.serversShowSessions()) }
                            .buttonStyle(SecondaryCapsuleButtonStyle()).disabled(row.tone == .bad && row.record != nil)
                    }
                }
                .frame(width: 150, alignment: .trailing)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { choose(row) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(row.isChosen ? .isSelected : [])
        .accessibilityAction(named: Copy.serversUseHint()) { choose(row) }
        // the icon of a server added is changed here, with a click of the secondary button: the sheet is only for adding
        .contextMenu {
            if let record = row.record {
                Picker(Copy.serversIconTitle(), selection: Binding(get: { record.icon }, set: { setIcon($0, of: record) })) {
                    ForEach(HostIcon.allCases, id: \.self) { choice in Label { Text(choice.title()) } icon: { hostIconImage(choice, side: 14, theme: theme) }.tag(choice) }
                }
            }
        }
    }

    private func setIcon(_ icon: HostIcon, of record: ServerRecord) {
        ServerRegistry.shared.setIcon(icon, for: record)
        choices = ServerRegistry.shared.choices
    }

    private func choose(_ row: ServerRow) {
        guard row.isChosen == false else { return }
        ServerRegistry.shared.select(row.choice)
        changedServer()
    }

    private func remove(_ record: ServerRecord, wasInUse: Bool) {
        ServerRegistry.shared.remove(record)
        if wasInUse { changedServer() } else { choices = ServerRegistry.shared.choices }
    }

    /// The server in use is another: show it, ask it for the sessions and look at its sessions service.
    private func changedServer() {
        choices = ServerRegistry.shared.choices
        SessionsClient().refreshSessions(archived: false)
        SessionsHostStarter.shared.checkAtOpen()
    }
}
