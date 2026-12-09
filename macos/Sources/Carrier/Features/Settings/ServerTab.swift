import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page of Settings (docs/macos/settings-server.md): the server of this Mac, the first thing in the sidebar since nothing in the app works without
/// it. Whether it runs, Start and Stop, the version it reports and whether that is the app's, and, last, what the app chooses about starting and stopping it. The words are `ServerPage.swift`'s; what is read is `ServerStatusModel`.
struct ServerTabView: View {
    @ObservedObject var setup: SetupController
    private let model = ServerStatusModel.shared
    private let share = ServerShareModel.shared
    @State private var confirmingStop = false
    private static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    var body: some View {
        let status = model.status
        SettingsPageBody {
            SettingsGroup(id: "status", title: Copy.serverGroupStatus()) {
                SettingsTabRow(
                    id: "server", title: Copy.serverName(), detail: statusDetail(status), first: true, problem: model.failure,
                    leading: AnyView(ServerTile(tone: serverTone(status))),
                    titleAccessory: share.status.flatMap { serverDetailsText($0) }.map { AnyView(InfoTip(text: $0)) }
                ) { action(status) }
                SettingsTabRow(id: "sessions", title: Copy.serverSessionsTitle(), detail: Copy.serverSessionsDetail()) {
                    Text(serverSessionsValue(working: model.counts?.working, total: model.counts?.total)).foregroundStyle(.secondary)
                }
            }
            ServerStartupGroup()
            ServerShareGroup()
            ServerTailscaleGroup()
            ServerSSHGroup()
            ServerTokenGroup()
            SettingsGroup(id: "version", title: Copy.serverGroupVersion(), footer: Copy.serverVersionFooter()) {
                SettingsTabRow(id: "installed", title: Copy.serverInstalledTitle(), detail: Copy.serverInstalledDetail(), first: true) {
                    Text(serverInstalledValue(model.version)).monospacedDigit().foregroundStyle(.secondary)
                }
                SettingsTabRow(id: "compatibility", title: Copy.serverCompatibilityTitle(), detail: Copy.serverCompatibilityDetail()) {
                    Text(serverCompatibilityWord(serverCompatibility(hostVersion: model.version, appVersion: Self.appVersion))).foregroundStyle(.secondary)
                }
            }
            // the app's own choices about starting and stopping This Mac's server and the programs it runs (they are not the server's: ADR 0080)
            EngineTabView(setup: setup, theApps: true)
        }
        // the page looks again every few seconds while it is open; the task goes with the page
        .task {
            while Task.isCancelled == false {
                await model.refresh()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .confirmationDialog(Copy.serverStopTitle(), isPresented: $confirmingStop, titleVisibility: .visible) {
            Button(Copy.serverStopConfirm(), role: .destructive) { model.stop() }
            Button(Copy.serverCancel(), role: .cancel) {}
        } message: { Text(Copy.serverStopMessage()) }
    }

    /// How the server stands, and, when the server's remote connection says since when it listens, for how long it has been up.
    private func statusDetail(_ status: ServerStatus) -> String {
        guard status == .running, let started = share.status?.startedAt, share.status?.running == true else { return serverStatusDetail(status) }
        return serverUptime(since: Date(timeIntervalSince1970: started / 1000))
    }

    /// Stop while it runs (it asks first), Start while it is stopped, and a spinner while something is going on.
    @ViewBuilder private func action(_ status: ServerStatus) -> some View {
        switch status {
        case .running:
            Button { confirmingStop = true } label: { Text(Copy.serverStop()) }.buttonStyle(SecondaryCapsuleButtonStyle())
        case .stopped:
            Button { model.start() } label: { Text(Copy.serverStart()) }.buttonStyle(PrimaryCapsuleButtonStyle())
        case .reading, .starting, .stopping:
            ProgressView().controlSize(.small).accessibilityLabel(serverStatusWord(status))
        }
    }
}
