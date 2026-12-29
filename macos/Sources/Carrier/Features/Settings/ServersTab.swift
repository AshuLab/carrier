import CarrierCore
import CarrierUI
import SwiftUI

/// The Remote Hosts page of Settings (docs/macos/settings-servers.md): only the connection flow. The servers of other Macs the person added, each with whether it answers;
/// a row opens its sheet (`HostSheet`: what it said, its details, remove), and Add Remote Host below the list. This Mac is not here, it is the Server page's,
/// and nothing here picks a host to use: the app keeps a connection to every host at once, so editing or removing one touches its own connection and no other. The rows and the words are
/// `remoteHostRows` and `serverAddProblem`; what is kept is `ServerRegistry.shared` (docs/adr/server/0069).
struct ServersTabView: View {
    private let hosts = RemoteHostsModel.shared
    @State private var choices = ServerRegistry.shared.choices
    @State private var adding = false
    @State private var viewing: ServerRecord?
    private static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    var body: some View {
        let rows = remoteHostRows(records: remoteRecords, reach: hosts.reach, appVersion: Self.appVersion, sameAs: hosts.sameAs)
        SettingsPageBody {
            SettingsGroup(id: "hosts", title: Copy.serversGroupHosts(), footer: Copy.serversFooter()) {
                if rows.isEmpty {
                    EmptyStateView(icon: .world, title: Copy.serversEmptyTitle(), line: Copy.serversEmptyDetail(), action: (Copy.serversAddHost(), { adding = true }), size: .compact)
                } else {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in hostRow(row, first: index == 0) }
                }
            }
            .below { if rows.isEmpty == false { Button { adding = true } label: { Text(Copy.serversAddHost()) }.buttonStyle(CarrierButtonStyle()) } }
        }
        .onAppear { choices = ServerRegistry.shared.choices }
        .keptPermissionsAlert()
        .sheet(isPresented: $adding) {
            AddRemoteHostSheet { choices = ServerRegistry.shared.choices }.themed()
        }
        .sheet(item: $viewing) { record in
            HostSheet(record: record, saved: { choices = ServerRegistry.shared.choices }, removed: { choices = ServerRegistry.shared.choices }).themed()
        }
    }

    private var remoteRecords: [ServerRecord] { choices.compactMap { if case .remote(let record) = $0 { record } else { nil } } }

    /// One host: its tile with the state's dot, its name and one line of its state; the row opens it. A state that needs doing is the row's orange line, and the sheet says what to do.
    private func hostRow(_ row: RemoteHostRow, first: Bool) -> some View {
        NavigationRow(
            title: row.title, detail: row.detail, leading: ServerTile(tone: row.tone, icon: row.icon, remote: true), first: first,
            problem: row.problem == nil ? nil : row.detail, action: { viewing = row.record }
        ) {
            if row.state == .checking { ProgressView().controlSize(.small) }
        }
    }
}
