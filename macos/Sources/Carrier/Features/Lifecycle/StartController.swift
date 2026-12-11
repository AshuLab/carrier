import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// Starts Carrier detached and says why when it does not come up. A start is one at a time (`CarrierStart`): pressing again while one is
/// under way does nothing. Pressed and answered on the main thread; the spawn and the wait run off it.
final class StartController: ObservableObject {
    static let shared = StartController()

    /// The code that starts Carrier and the sessions service, on the app's own runner and socket.
    static let launcher = CarrierLauncher(runner: SystemProcessRunner(), socket: ControlSocket())
    private let core = CarrierStart(launcher: StartController.launcher)

    @Published private(set) var starting = false

    var missing: [String] { SetupController.shared.missing }

    /// Whether This Mac's server has an `engine.json`, as it last said (`getEngineConfig`; a file with a problem is there); without it the engine does not start. The app reads no file for it: the views that read it follow the store, which is asked
    /// when the app opens and comes forward, when a page opens, after each save and when the sessions service is checked, and keeps its answer while the server does not answer.
    var configExists: Bool { MainActor.assumeIsolated { EngineConfigStore.shared.configExists(host: HostConnections.shared.thisMac.id) } }

    private init() {
        core.onStartingChange = { [weak self] starting in DispatchQueue.main.async { self?.starting = starting } }
    }

    /// Asks This Mac's server for its `engine.json` again and says whether it has one.
    @MainActor @discardableResult func refreshConfig() async -> Bool {
        let thisMac = HostConnections.shared.thisMac
        await EngineConfigStore.shared.refresh(host: thisMac.id, client: thisMac.client)
        return configExists
    }

    /// `done` is called on the main thread with whether Carrier came up (also false when nothing was started).
    func start(done: ((Bool) -> Void)? = nil) {
        let carrier = SetupController.shared.carrier, environment = ProcessInfo.processInfo.environment
        let command = startCommand(settings: SetupController.shared.settings, carrier: carrier, environment: environment)
        // a tool the PATH lacks: the shell is asked again and the start tried once more (`CarrierLauncher.launch`); the settings live on the main thread
        let retry = StartRetry(
            settings: { await MainActor.run { SetupController.shared.settings } },
            command: { startCommand(settings: $0, carrier: carrier, environment: environment) },
            save: { fresh in await MainActor.run { SetupController.shared.settings = fresh } }
        )
        Task {
            // the server's own answer now, so a press never acts on one up to a page old
            let exists = await refreshConfig()
            let result = await core.start(command, configExists: exists, retry: retry)
            await MainActor.run {
                if case .failed(let failure) = result { Self.showAlert(reason: failure.reason, tail: failure.tail) }
                done?(result == .up)
            }
        }
    }

    /// For the self-test: what a press would do, without doing it (it would start the real Carrier).
    func selfTest(state: ConnectionState) -> String {
        let item = MainActor.assumeIsolated { fleetStartMenuState(connection: state, fleet: FleetModel.shared.state(state), starting: starting) }
        guard item.enabled, let command = startCommand(settings: SetupController.shared.settings, carrier: SetupController.shared.carrier, environment: [:]) else {
            return "start disabled: \(item.title)"
        }
        return "start enabled, would run \(command.program) \(command.arguments.joined(separator: " ")), log \(command.logPath)"
    }

    /// Alert with the reason and the end of the start log, readable and selectable.
    static func showAlert(title: String = Copy.lifecycleAlertCarrierTitle(), reason: String, tail: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = tail.isEmpty ? reason : Copy.lifecycleAlertLogTail(reason: reason)
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: 0, width: 520, height: 220)
        if let text = scroll.documentView as? NSTextView {
            text.isEditable = false
            text.font = NSFont.scaledMono(11)
            text.string = tail
        }
        if tail.isEmpty == false { alert.accessoryView = scroll }
        // an accessory app is not frontmost, and its alert would open behind the other windows
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

/// The window's Start Carrier button, shown while Carrier is stopped; disabled while there is no config or the settings lack something
/// (the stopped view says what).
struct StartCarrierButton: View {
    @Environment(\.pieceTheme) private var theme
    @ObservedObject private var start = StartController.shared
    @ObservedObject private var setup = SetupController.shared

    var body: some View {
        VStack(spacing: Tokens.Space.s6) {
            HStack {
                // shown while stopped: Fleet can start when no program is missing and `engine.json` is complete (`FleetState.canStart`)
                let blocked = FleetModel.shared.state(.stopped).canStart == false || start.starting
                Button { start.start() } label: {
                    Label(Copy.lifecycleStart(), icon: .playFilled).labelStyle(.titleAndIcon).scaledFont(14, weight: .semibold)
                        .foregroundStyle(blocked ? Color.secondary : .white)
                        .padding(.horizontal, Tokens.Space.s22).padding(.vertical, Tokens.Space.s10).contentShape(Capsule())
                }
                .buttonStyle(.plain)
                // the accent is a light pastel on the dark themes: darkened for the tint so the white label reads over any window behind it
                .glassSurface(blocked ? .regular : .regular.tint(theme.accent.mix(with: .black, by: 0.4)).interactive(), flat: blocked ? Color.primary.opacity(0.07) : theme.accent.mix(with: .black, by: 0.4), in: .capsule)
                .disabled(blocked)
                if start.starting {
                    ProgressView().controlSize(.small)
                    Text(Copy.lifecycleStarting()).foregroundStyle(.secondary)
                }
            }
        }
    }
}
