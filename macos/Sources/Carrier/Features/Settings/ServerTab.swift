import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page of Settings (docs/macos/settings-server.md): the server of this Mac, the first thing in the sidebar since nothing in the app works without
/// it. Status (with version and compatibility inline), Startup, Connect from another device, and a navigation row to the Programs sub-page.
struct ServerTabView: View {
    let place: SettingsPlace
    let go: (SettingsPlace) -> Void
    @ObservedObject var setup: SetupController
    private let model = ServerStatusModel.shared
    private let share = ServerShareModel.shared
    @State private var confirmingStop = false
    @State private var tools = OnboardingTools(includeAgents: false)
    @State private var versions: ProgramVersions?
    private static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    private var isPrograms: Bool { place.path.first == "programs" }
    private var versionsKey: String { "\(setup.carrier ?? "")|\(setup.settings.node)|\(setup.settings.path)|\(setup.detecting)" }

    var body: some View {
        let status = model.status
        let summary = serverProgramsRowSummary(
            carrier: setup.carrier, carrierRuns: setup.carrierRuns, carrierVersion: versions?.carrier, tools: tools.programs)
        SettingsPageBody {
            if isPrograms {
                ServerProgramsView(setup: setup, tools: tools, versions: $versions)
            } else {
                SettingsGroup(id: "status", title: Copy.serverGroupStatus()) {
                    SettingsTabRow(
                        id: "server", title: Copy.serverName(), detail: statusDetail(status), first: true, problem: model.failure,
                        leading: AnyView(ServerTile(tone: serverTone(status))),
                        titleAccessory: share.status.flatMap { serverDetailsText($0) }.map { AnyView(InfoTip(text: $0)) }
                    ) { action(status) }
                }
                ServerStartupGroup()
                ServerShareGroup()
                ServerTailscaleGroup()
                ServerSSHGroup()
                ServerTokenGroup()
                SettingsGroup(id: "programs", title: "") {
                    NavigationRow(
                        id: "programs", title: Copy.engineGroupPrograms(), detail: summary.detail,
                        leading: OnboardingTile { Glyph(.terminal, size: 15) }, first: true,
                        action: { go(SettingsPlace(.server, path: ["programs"])) }
                    ) {
                        StatusChip(
                            text: summary.needsAttention ? Copy.serverProgramsNeedsAttention() : Copy.onboardingToolState(which: .ready),
                            tint: summary.needsAttention ? .orange : .green
                        )
                    }
                }
            }
        }
        .id(isPrograms)
        .preference(key: SettingsTitleKey.self, value: isPrograms ? SettingsTitle(text: Copy.engineGroupPrograms(), subtitle: summary.detail) : nil)
        // the page looks again every few seconds while it is open; the task goes with the page
        .task {
            while Task.isCancelled == false {
                await model.refresh()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .task(id: versionsKey) {
            versions = nil
            versions = await ProgramVersions.read(setup)
        }
        .onAppear { tools.start() }
        .onDisappear { tools.stop() }
        .confirmationDialog(Copy.serverStopTitle(), isPresented: $confirmingStop, titleVisibility: .visible) {
            Button(Copy.serverStopConfirm(), role: .destructive) { model.stop() }
            Button(Copy.serverCancel(), role: .cancel) {}
        } message: { Text(Copy.serverStopMessage()) }
    }

    /// How the server stands, with uptime when sharing and version/compatibility inline.
    private func statusDetail(_ status: ServerStatus) -> String {
        let uptime: Date? = if status == .running, let started = share.status?.startedAt, share.status?.running == true {
            Date(timeIntervalSince1970: started / 1000)
        } else {
            nil
        }
        return serverStatusLine(status, uptime: uptime, version: model.version, appVersion: Self.appVersion)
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
