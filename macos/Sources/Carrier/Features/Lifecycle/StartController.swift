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
    /// Why the last start did not come up, until the next one.
    @Published private(set) var failure: LaunchFailure?
    private var attempt: Task<Void, Never>?

    var missing: [String] { SetupController.shared.missing }

    /// Whether This Mac's server has an `engine.json`, as it last said (`getEngineConfig`; a file with a problem is there); without it the engine does not start. The app reads no file for it: the views that read it follow the store, which is asked
    /// when the app opens and comes forward, when a page opens, after each save and when the sessions service is checked, and keeps its answer while the server does not answer.
    var configExists: Bool { MainActor.assumeIsolated { EngineConfigStore.shared.configExists(host: HostConnections.shared.thisMac.id) } }

    private init() {}

    /// A running engine, however it was started, leaves no failed start behind.
    func heard(_ state: ConnectionState) {
        if case .running = state, failure != nil { failure = nil }
    }

    /// Asks This Mac's server for its `engine.json` again and says whether it has one.
    @MainActor @discardableResult func refreshConfig() async -> Bool {
        let thisMac = HostConnections.shared.thisMac
        await EngineConfigStore.shared.refresh(host: thisMac.id, client: thisMac.client)
        return configExists
    }

    /// `done` is called on the main thread with whether Carrier came up (also false when nothing was started).
    /// `alert` is off for the Fleet home, which says a failure in its own block.
    func start(alert: Bool = true, done: ((Bool) -> Void)? = nil) {
        guard starting == false else { done?(false); return }
        failure = nil
        // now and not when the task runs: a second press must not replace the attempt Cancel ends
        starting = true
        let carrier = SetupController.shared.carrier, environment = ProcessInfo.processInfo.environment
        let command = startCommand(settings: SetupController.shared.settings, carrier: carrier, environment: environment)
        // a tool the PATH lacks: the shell is asked again and the start tried once more (`CarrierLauncher.launch`); the settings live on the main thread
        let retry = StartRetry(
            settings: { await MainActor.run { SetupController.shared.settings } },
            command: { startCommand(settings: $0, carrier: carrier, environment: environment) },
            save: { fresh in await MainActor.run { SetupController.shared.settings = fresh } }
        )
        attempt = Task {
            // the server's own answer now, so a press never acts on one up to a page old
            let exists = await refreshConfig()
            let result = Task.isCancelled ? .notStarted : await core.start(command, configExists: exists, retry: retry)
            await MainActor.run {
                self.starting = false
                if case .failed(let failure) = result {
                    self.failure = failure
                    if alert { Self.showAlert(reason: failure.reason, tail: failure.tail) }
                }
                done?(result == .up)
            }
        }
    }

    /// Ends the process this start spawned, and only that one.
    func cancel() { attempt?.cancel() }

    /// `--fixture-start <starting|failed>`: a state of the block with nothing started.
    func showForFixture(_ state: String) {
        if state == "starting" { starting = true }
        if state == "failed" {
            failure = LaunchFailure(reason: startFailureText(.exited(1)), tail: "carrier: gh: authentication failed for acme-reviewer")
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
