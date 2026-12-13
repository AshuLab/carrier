import CarrierCore
import CarrierUI
import SwiftUI

/// The Remote Hosts page of Settings (docs/macos/settings-servers.md): only the connection flow. The servers of other Macs the person added, each with whether it answers
/// and a View button that opens its sheet (`HostSheet`: what it said, its details, remove), and Add Remote Host below the list. This Mac is not here, it is the Server page's,
/// and nothing here picks a host to use: the app keeps a connection to every host at once, so editing or removing one touches its own connection and no other. The rows and the words are
/// `remoteHostRows` and `serverAddProblem`; what is kept is `ServerRegistry.shared` (docs/adr/server/0069).
struct ServersTabView: View {
    private let hosts = RemoteHostsModel.shared
    @State private var choices = ServerRegistry.shared.choices
    @State private var adding = false
    @State private var viewing: ServerRecord?
    @Environment(\.pieceTheme) private var theme
    private static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    var body: some View {
        let rows = remoteHostRows(records: remoteRecords, reach: hosts.reach, appVersion: Self.appVersion, sameAs: hosts.sameAs)
        SettingsPageBody {
            SettingsGroup(id: "hosts", title: Copy.serversGroupHosts()) {
                if rows.isEmpty {
                    emptyState
                } else {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in hostRow(row, first: index == 0) }
                }
            }
            .below { if rows.isEmpty == false { Button { adding = true } label: { Text(Copy.serversAddHost()) }.buttonStyle(SecondaryCapsuleButtonStyle()) } }
        }
        .onAppear { choices = ServerRegistry.shared.choices }
        .sheet(isPresented: $adding) {
            AddRemoteHostSheet { choices = ServerRegistry.shared.choices }.themed()
        }
        .sheet(item: $viewing) { record in
            HostSheet(record: record, saved: { choices = ServerRegistry.shared.choices }, removed: { choices = ServerRegistry.shared.choices }).themed()
        }
    }

    private var remoteRecords: [ServerRecord] { choices.compactMap { if case .remote(let record) = $0 { record } else { nil } } }

    /// One server: its tile with the state's dot, its name (with an info button that says what to do when it is not connected), one line of its state, and View. A state that needs
    /// doing is the row's orange line, as any row's problem; a server being looked at shows a spinner beside View.
    private func hostRow(_ row: RemoteHostRow, first: Bool) -> some View {
        SettingsTabRow(
            title: row.title, detail: row.problem == nil ? row.detail : "", first: first, problem: row.problem == nil ? nil : row.detail, wrapsDetail: true,
            leading: AnyView(ServerTile(tone: row.tone, icon: row.icon, remote: true)),
            titleAccessory: row.problem.map { AnyView(InfoTip(text: $0)) }
        ) {
            HStack(spacing: Tokens.Space.s8) {
                if row.state == .checking { ProgressView().controlSize(.small) }
                Button { viewing = row.record } label: { Text(Copy.serversViewButton()) }
                    .buttonStyle(SecondaryCapsuleButtonStyle()).accessibilityLabel(Copy.serversViewNamed(server: row.title))
            }
        }
    }

    /// No server added: a globe, what the page is for, and the way in; the info button has the steps on the other Mac.
    private var emptyState: some View {
        EmptyStateView(icon: .world, title: Copy.serversEmptyTitle(), line: Copy.serversEmptyDetail(), action: (Copy.serversAddHost(), { adding = true }), size: .compact)
            .footer { InfoTip(text: [Copy.serversEmptyHowTitle(), Copy.serversEmptyHow1(), Copy.serversEmptyHow2(), Copy.serversEmptyHow3()].joined(separator: "\n")) }
    }
}
