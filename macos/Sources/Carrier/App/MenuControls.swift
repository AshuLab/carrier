import AppKit
import CarrierCore

/// The menu's controls: pause or resume intake, check GitHub now, stop Carrier. All on the main thread, except the
/// sending, which blocks on the socket and so runs on a queue of its own.
final class MenuControls: NSObject, NSMenuItemValidation {
    static let shared = MenuControls()

    /// What sends a command to the engine, the confirmation before stopping and the preference that asks for it: the tests put their own.
    var deliver: (Command) -> Void = { command in
        MenuControls.deliver(command, socketPath: controlSocketPath()) { alert in StartController.showAlert(title: alert.title, reason: alert.message ?? "", tail: "") }
    }

    /// Sends off the main thread. A Keep running that fails is shown, as Fleet may then stop.
    static func deliver(_ command: Command, socketPath: String, show: @escaping (AlertText) -> Void) {
        DispatchQueue.global().async {
            do { try send(command, socketPath: socketPath) } catch {
                FileHandle.standardError.write(Data("carrier: \(command.rawValue) failed: \(error)\n".utf8))
                if command == .keepRunning { DispatchQueue.main.async { show(keepRunningFailedAlert(error)) } }
            }
        }
    }
    var confirm: (_ agents: Int, _ canWait: Bool) -> StopAnswer = MenuControls.confirmStop
    var preferences = AppPreferences()
    private var socketPath: String { controlSocketPath() }
    convenience override init() { self.init(bundle: nil, locale: .current) }

    init(bundle: Bundle?, locale: Locale) {
        (self.bundle, self.locale) = (bundle, locale)
        pauseItem = NSMenuItem(title: Copy.epicsToolbarPauseIntake(bundle: bundle, locale: locale), action: #selector(pauseOrResume), keyEquivalent: "")
        checkItem = NSMenuItem(title: Copy.epicsToolbarCheckGithub(bundle: bundle, locale: locale), action: #selector(checkNow), keyEquivalent: "")
        stopItem = NSMenuItem(title: Copy.epicsToolbarStopCarrier(bundle: bundle, locale: locale), action: #selector(stopCarrier), keyEquivalent: "")
        startMenuItem = NSMenuItem(title: Copy.lifecycleStart(bundle: bundle, locale: locale), action: #selector(startCarrier), keyEquivalent: "")
        keepItem = NSMenuItem(title: Copy.fleetControlKeepRunning(bundle: bundle, locale: locale), action: #selector(keepRunning), keyEquivalent: "")
        super.init()
    }
    /// The language of the items' words: the app's, and a test's own.
    private let bundle: Bundle?
    private let locale: Locale
    private let pauseItem: NSMenuItem
    private let checkItem: NSMenuItem
    private let stopItem: NSMenuItem
    private let startMenuItem: NSMenuItem
    private let keepItem: NSMenuItem
    private var state = ConnectionState.stopped
    private var wasPausedAtSelfTest = false
    private var reviewTabCheck = CheckThrottle()

    /// Adds the five items at the end of `menu`; `react` shows the ones that make sense.
    func install(in menu: NSMenu) {
        for (item, symbol) in [(startMenuItem, "play.fill"), (keepItem, "play.fill"), (pauseItem, "pause.fill"), (checkItem, "arrow.clockwise"), (stopItem, "stop.fill")] {
            item.target = self
            showIcon(symbol, on: item)
            menu.addItem(item)
        }
        react(to: state)
    }

    /// The latest state of Carrier: Start shows while it is not running, the other three while it is, and the pause item says
    /// what clicking it would do.
    func react(to state: ConnectionState) {
        self.state = state
        let running = isRunning
        startMenuItem.isHidden = running
        stopItem.isHidden = running == false
        for item in [pauseItem, checkItem] { item.isHidden = running == false || stopping }
        keepItem.isHidden = stopping == false
        stopItem.title = stopping ? Copy.stopChoiceNow(bundle: bundle, locale: locale) : Copy.epicsToolbarStopCarrier(bundle: bundle, locale: locale)
        pauseItem.title = paused ? Copy.epicsToolbarResumeIntake(bundle: bundle, locale: locale) : Copy.epicsToolbarPauseIntake(bundle: bundle, locale: locale)
        showIcon(paused ? "play.fill" : "pause.fill", on: pauseItem)
    }

    /// Enabled only while Carrier is running and compatible; a stopped or incompatible one has nothing to listen.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item === startMenuItem {
            // the settings can change while the menu is closed, so the title is worked out each time it opens
            let start = startState
            item.title = start.title
            return start.enabled
        }
        // the main menu's start or stop item: Stop while Carrier runs, Start when it can be started
        if item.action == #selector(startOrStop) {
            if isRunning == false { return startState.enabled }
            if stopping { item.title = Copy.stopChoiceNow(bundle: bundle, locale: locale) } else if item !== stopItem { item.title = ShortcutCommand.startOrStop.title(bundle: bundle, locale: locale) }
        }
        if stopping, item.action == #selector(pauseOrResume) || item.action == #selector(checkNow) { return false }
        if case .running = state { return true }
        return false
    }

    private var startState: (title: String, enabled: Bool) {
        // what the server last said of its `engine.json`; the next time the menu opens has the answer to this ask
        Task { @MainActor in await StartController.shared.refreshConfig() }
        let fleet = MainActor.assumeIsolated { FleetModel.shared.state(state) }
        return fleetStartMenuState(connection: state, fleet: fleet, starting: StartController.shared.starting, bundle: bundle, locale: locale)
    }

    private var isRunning: Bool {
        if case .running = state { return true }
        return false
    }

    /// What the palette words its Carrier controls by.
    var paletteState: PaletteCarrier { stopping ? .stopping : isRunning ? .running(paused: paused) : .stopped }

    private var stopping: Bool {
        if case .running(let snapshot) = state { return snapshot.isStopping }
        return false
    }

    private var paused: Bool {
        if case .running(let snapshot) = state { return snapshot.paused }
        return false
    }

    @objc private func startCarrier() { StartController.shared.start() }

    @objc func startOrStop() { isRunning ? stopCarrier() : startCarrier() }

    @objc func pauseOrResume() {
        if stopping == false { deliver(paused ? .resume : .pause) }
    }

    @objc func checkNow() {
        if stopping == false { deliver(.checkNow) }
    }

    @objc func keepRunning() {
        AppNotifications.engine.expectRunning()
        deliver(.keepRunning)
    }

    /// The Review tab opened: its threads are as old as the last poll, so GitHub is checked now (at most every thirty seconds).
    func reviewTabOpened() {
        guard case .running = state, reviewTabCheck.take() else { return }
        checkNow()
    }

    /// Every Stop of the app comes here. While Fleet already waits for its agents, it is Stop now and asks nothing.
    @objc func stopCarrier() {
        guard case .running(let snapshot) = state else { return }
        var command = Command.stop
        if snapshot.isStopping == false, preferences.confirmStop, let cut = snapshot.stopInterrupts {
            let canWait = snapshot.canStopWhenFinished == true
            switch confirm(canWait ? cut.agents : cut.epics, canWait) {
            case .whenFinished: command = .stopWhenFinished
            case .now: break
            case .cancel: return
            }
        }
        AppNotifications.engine.expectStop()
        deliver(command)
    }

    private static func confirmStop(agents: Int, canWait: Bool) -> StopAnswer {
        let text = stopCarrierAlert(interrupting: agents, canWait: canWait)
        let alert = NSAlert()
        alert.messageText = text.title
        alert.informativeText = text.message ?? ""
        for button in text.buttons { alert.addButton(withTitle: button) }
        // an accessory app is not frontmost, and its alert would open behind the other windows
        NSApp.activate(ignoringOtherApps: true)
        return StopAnswer(button: alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue, canWait: canWait)
    }

    /// What the self-test logs for one action. Pause and resume are sent, resume putting back what was there before the
    /// test; check now is sent; stop is only checked, like Quit: sent, it would end the Carrier under test.
    func selfTest(_ command: Command) -> String {
        // the start is only checked, like stop: pressing it would start the real Carrier
        let start = command == .stop ? "; " + StartController.shared.selfTest(state: state) : ""
        guard case .running(let snapshot) = state else { return "disabled, Carrier is not running" + start }
        var command = command
        switch command {
        case .pause: wasPausedAtSelfTest = snapshot.paused
        case .resume: command = wasPausedAtSelfTest ? .pause : .resume
        case .stopWhenFinished, .keepRunning: return "not tried"
        case .stop: return "enabled, would ask first: \(snapshot.stopNeedsConfirmation), epics running: \(snapshot.runningEpics)" + start
        case .checkNow: break
        }
        do {
            try send(command, socketPath: socketPath)
            return "sent \(command.rawValue)"
        } catch {
            return "\(command.rawValue) failed: \(error)"
        }
    }
}
