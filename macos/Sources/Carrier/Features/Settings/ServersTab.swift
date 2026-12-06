import CarrierCore
import CarrierUI
import SwiftUI

/// The Remote Hosts page of Settings (docs/macos/settings-servers.md): only the connection flow. The servers of other Macs the person added, each with whether it answers
/// and a View button that opens its sheet (`HostSheet`: what it said, its details, remove), and Add Remote Host below the list. This Mac is not here, it is the Server page's,
/// and nothing here changes the server in use: a connected host is used wherever the app lists servers, like the project sheet. The rows and the words are `remoteHostRows`
/// and `serverAddProblem`; what is kept is `ServerRegistry.shared` (docs/adr/server/0069).
struct ServersTabView: View {
    private let hosts = RemoteHostsModel.shared
    @State private var choices = ServerRegistry.shared.choices
    @State private var adding = false
    @State private var viewing: ServerRecord?
    @Environment(\.pieceTheme) private var theme
    private static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    var body: some View {
        let rows = remoteHostRows(records: remoteRecords, reach: hosts.reach, appVersion: Self.appVersion)
        SettingsPageBody {
            SettingsGroup(id: "hosts", title: Copy.serversGroupHosts(), footer: rows.isEmpty ? nil : Copy.serversInUseFooter()) {
                if rows.isEmpty {
                    emptyState
                } else {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in hostRow(row, first: index == 0) }
                }
            }
            .below { if rows.isEmpty == false { Button { adding = true } label: { Text(Copy.serversAddHost()) }.buttonStyle(SecondaryCapsuleButtonStyle()) } }
        }
        // the page looks again at each server while it is open; the task goes with the page
        .task {
            while Task.isCancelled == false {
                await hosts.refresh(remoteRecords)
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
        .sheet(item: $viewing) { record in
            HostSheet(record: record, saved: { saved($0) }, removed: { removed(wasInUse: $0) }).themed()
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
        VStack(spacing: Tokens.Space.s10) {
            Glyph(.world, size: 28).foregroundStyle(theme.accent)
                .frame(width: 56, height: 56).background(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous).fill(Color.primary.opacity(0.07)))
                .accessibilityHidden(true)
            Text(Copy.serversEmptyTitle()).scaledFont(14, weight: .semibold)
            Text(Copy.serversEmptyDetail()).scaledFont(12).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: 460).fixedSize(horizontal: false, vertical: true)
            Button { adding = true } label: { Text(Copy.serversAddHost()) }.buttonStyle(SecondaryCapsuleButtonStyle())
            InfoTip(text: [Copy.serversEmptyHowTitle(), Copy.serversEmptyHow1(), Copy.serversEmptyHow2(), Copy.serversEmptyHow3()].joined(separator: "\n"))
        }
        .frame(maxWidth: .infinity).padding(.vertical, Tokens.Space.s24).padding(.horizontal, Tokens.Space.s20)
    }

    /// A server was edited: the list is read again, and when it is the one in use the sessions come from its new address.
    private func saved(_ record: ServerRecord) {
        choices = ServerRegistry.shared.choices
        if ServerRegistry.shared.active.id == record.id.uuidString { changedServer() }
        Task { await hosts.refresh(remoteRecords) }
    }

    private func removed(wasInUse: Bool) {
        if wasInUse { changedServer() } else { choices = ServerRegistry.shared.choices }
    }

    /// The server in use is another: show it, ask it for the sessions and look at its sessions service.
    private func changedServer() {
        choices = ServerRegistry.shared.choices
        SessionsClient().refreshSessions(archived: false)
        SessionsHostStarter.shared.checkAtOpen()
    }
}
