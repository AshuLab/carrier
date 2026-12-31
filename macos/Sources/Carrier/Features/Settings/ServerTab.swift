import CarrierCore
import CarrierUI
import SwiftUI

/// The screens of the Server page, by the word in the place's path.
enum ServerScreen: String {
    case mobile, ssh, devices, map, programs

    var title: String {
        switch self {
        case .mobile: Copy.serverMobileTitle()
        case .ssh: Copy.serverSSHTitle()
        case .devices: Copy.serverDevicesTitle()
        case .map: Copy.serverMapTitle()
        case .programs: Copy.engineGroupPrograms()
        }
    }
}

/// The Server page of Settings (docs/macos/settings-server.md): the server of this Mac, the first thing in the sidebar since nothing in the app works without
/// it. In the order of use: Status and Startup, Connect from another device with its two ways in, who is there (Devices and the network map), and Programs. What is not needed at each visit is a screen of its own (`ServerScreen`).
struct ServerTabView: View {
    let place: SettingsPlace
    let go: (SettingsPlace) -> Void
    @ObservedObject var setup: SetupController
    @Environment(Viewing.self) private var viewing: Viewing?
    private let model = ServerStatusModel.shared
    private let share = ServerShareModel.shared
    @State private var confirmingStop = false
    @State private var tools = OnboardingTools(includeAgents: false)
    @State private var versions: ProgramVersions?
    private static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    private var screen: ServerScreen? { place.path.first.flatMap(ServerScreen.init) }
    private var showsWhoIsThere: Bool { screen == .devices || screen == .map }
    private var seen: Bool { viewing?.animates ?? true }
    private var versionsKey: String { "\(setup.carrier ?? "")|\(setup.settings.node)|\(setup.settings.path)|\(setup.detecting)" }

    var body: some View {
        let status = model.status
        let summary = serverProgramsRowSummary(
            carrier: setup.carrier, carrierRuns: setup.carrierRuns, carrierVersion: versions?.carrier, setup: setup.settings, nodeVersion: versions?.node, tools: tools.programs)
        SettingsPageBody {
            switch screen {
            case .programs: ServerProgramsView(setup: setup, tools: tools, versions: $versions)
            case .devices: ServerDevicesView()
            case .map: NetworkMapView(go: go)
            case .mobile: whileShared { ServerCodeView() }
            case .ssh: whileShared { ServerSSHView() }
            case nil:
                SettingsGroup(id: "status", title: Copy.serverGroupStatus()) {
                    SettingsTabRow(
                        id: "server", title: Copy.serverName(), detail: statusDetail(status), first: true, problem: model.failure,
                        leading: AnyView(ServerTile(tone: serverTone(status))),
                        titleAccessory: share.status.flatMap { serverDetailsText($0) }.map { AnyView(InfoTip(text: $0)) }
                    ) { action(status) }
                }
                ServerStartupGroup()
                ServerShareGroup()
                ServerTailscaleGroup(mobile: { open(.mobile) })
                if share.running {
                    SettingsGroup(id: "without-tailscale", title: Copy.serverGroupSSH()) {
                        NavigationRow(id: "over-ssh", title: Copy.serverSSHTitle(), detail: Copy.serverSSHDetail(), leading: ShareTile(tone: nil) { Glyph(.squareTerminal, size: 18).foregroundStyle(.secondary) }, first: true, action: { open(.ssh) }) {}
                    }
                }
                network
                SettingsGroup(id: "programs", title: Copy.serverGroupTools()) {
                    NavigationRow(
                        id: "programs", title: Copy.engineGroupPrograms(), detail: summary.detail,
                        leading: ShareTile(tone: nil) { Glyph(.terminal, size: 18).foregroundStyle(.secondary) }, first: true,
                        action: { open(.programs) }
                    ) {
                        Badge(summary.needsAttention ? Copy.serverProgramsNeedsAttention() : Copy.onboardingToolState(which: .ready),
                            tone: summary.needsAttention ? .warning : .success
                        )
                    }
                }
            }
        }
        .id(screen)
        .preference(key: SettingsTitleKey.self, value: screen.map { SettingsTitle(text: $0.title, subtitle: subtitle($0, programs: summary.detail)) })
        // the page looks again every few seconds while someone can see it: the window is kept when it closes, and its tasks with it
        .task(id: seen) {
            while seen, Task.isCancelled == false {
                await model.refresh()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        // who is connected changes under the person's eyes: the two screens that show it look at once and more often. By id, since a task keeps the place it started with
        .task(id: [showsWhoIsThere, seen]) {
            while seen, Task.isCancelled == false {
                await share.refresh()
                try? await Task.sleep(for: .seconds(showsWhoIsThere ? 3 : 10))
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

    private func open(_ screen: ServerScreen) { go(SettingsPlace(.server, path: [screen.rawValue])) }

    private func subtitle(_ screen: ServerScreen, programs: String) -> String {
        switch screen {
        case .mobile: Copy.serverMobileDetail()
        case .ssh: Copy.serverSSHSubtitle()
        case .devices: Copy.serverDevicesSubtitle()
        case .map: mapSummary
        case .programs: programs
        }
    }

    private var mapSummary: String {
        let hosts = HostConnections.shared.shown.count { $0.isLocal == false }
        let devices = share.running ? share.status?.connectedDevices.count ?? 0 : 0
        return Copy.serverMapConnected(count: devices) + " · " + Copy.serverMapHosts(count: hosts)
    }

    /// Who is there: the devices while there is something to see or undo, and the map always, since a Mac that only connects to others has one too.
    private var network: some View {
        let shows = share.status?.showsDevices == true
        return SettingsGroup(id: "network", title: Copy.serverGroupNetwork()) {
            if shows, let status = share.status {
                NavigationRow(
                    id: "devices", title: Copy.serverDevicesTitle(), detail: Copy.serverDevicesConnected(count: status.connectedDevices.count),
                    leading: ShareTile(tone: nil) { Glyph(.users, size: 18).foregroundStyle(.secondary) }, first: true, problem: status.devicesProblem(), action: { open(.devices) }
                ) {}
            }
            NavigationRow(id: "map", title: Copy.serverMapView(), detail: mapSummary, leading: ShareTile(tone: nil) { Glyph(.world, size: 18).foregroundStyle(.secondary) }, first: shows == false, action: { open(.map) }) {}
        }
    }

    /// A screen that says how to connect has nothing to say while nobody may: the search can still open it, so it offers the switch.
    @ViewBuilder private func whileShared(@ViewBuilder _ content: () -> some View) -> some View {
        if share.running {
            content()
        } else if share.status != nil {
            SettingsGroup(title: "") {
                EmptyStateView(icon: .plug, title: Copy.serverShareOff(), line: Copy.serverShareFooter(), action: (Copy.serverShareTitle(), { Task { await share.setSharing(true) } }), size: .compact)
            }
        }
    }

    /// How the server stands, with uptime and version/compatibility inline: all of it the sessions service's, the process Stop and Start act on.
    private func statusDetail(_ status: ServerStatus) -> String {
        serverStatusLine(status, uptime: model.startedAt, version: model.version, appVersion: Self.appVersion)
    }

    /// Stop while it runs (it asks first), Start while it is stopped, and a spinner while something is going on.
    @ViewBuilder private func action(_ status: ServerStatus) -> some View {
        switch status {
        case .running:
            Button { confirmingStop = true } label: { Text(Copy.serverStop()) }.buttonStyle(CarrierButtonStyle())
        case .stopped:
            Button { model.start() } label: { Text(Copy.serverStart()) }.buttonStyle(CarrierButtonStyle(.primary))
        case .reading, .starting, .stopping:
            ProgressView().controlSize(.small).accessibilityLabel(serverStatusWord(status))
        }
    }
}
