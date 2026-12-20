import AppKit
import CarrierCore
import Observation

/// Starts This Mac's sessions service when the app opens and when a session is being started, the way `StartController` starts the engine
/// (and through its spawn, wait and alert). It is the app's own business with This Mac's server and does not depend on which host the app is looking at: a remote host is not this app's to start, replace or stop
/// (docs/adr/server/0080). Called on the main thread; a second call while a start runs does nothing.
@MainActor @Observable final class SessionsHostStarter {
    static let shared = SessionsHostStarter()

    private var starting = false
    /// What the settings lack while the host could not be started for it, which the Sessions section and the Sessions home say.
    private(set) var missing: [String] = []
    /// An older host is left running because a session is working: the Sessions section, the Sessions home and Settings say to restart it.
    private(set) var restartAdvised = false
    /// Where the upgrade of the installed `carrier` stands. A failure changed nothing and is not retried by itself: the Updates page has a button.
    private(set) var engineUpdate = EngineUpdateState.unknown
    /// What the last version check used, so the button can look again.
    private var lastCheck: (command: StartCommand, homebrews: Bool)?
    /// The installed `carrier` is asked its version once per launch, and its Homebrew file is not run again while it is the same one.
    private var versionChecked = false

    /// At open, and again when the Settings window closes: starts This Mac's host if it does not answer, whichever host the app is looking at, and only while "Start this Mac's server when the app opens" (`server.startOnOpen`) is on;
    /// with it off the host is only asked. With `node` or `carrier` missing there is no alert, only `missing`; a start that fails keeps the alert.
    func checkAtOpen(done: @escaping (Bool) -> Void = { _ in }) {
        run(alertWhenMissing: false, alertOnFailure: true, startAllowed: AppPreferences().value(Preference.serverStartOnOpen), done: done)
    }

    /// The check at open for a caller that says what it found in its own place (the first-run flow's step 3): the same start under the same preference, but nothing is ever shown over the window.
    /// A start that fails is in the log and `done` says false.
    func checkWithoutAlerts(done: @escaping (Bool) -> Void) {
        run(alertWhenMissing: false, alertOnFailure: false, startAllowed: AppPreferences().value(Preference.serverStartOnOpen), done: done)
    }

    /// A session is being started on the host `host`: `done` is called on the main thread with whether that host answers, so the session can go on. This Mac's service is started when it does not run (false after the alert
    /// when `carrier` or `node` is missing); a draft for another host only asks its connection whether it answers, and nothing of that host is started.
    func ensureRunning(host: String, done: @escaping (Bool) -> Void) {
        guard host == ServerChoice.thisMacID else { return checkRemote(host, done: done) }
        run(alertWhenMissing: true, alertOnFailure: true, startAllowed: true, done: done)
    }

    /// The Server page's Start: This Mac's server, with the alert if it cannot be started.
    /// The remote connection is brought up to the installed version too: the first check of a launch does it with the host's, a later Stop and Start does it here.
    func startThisMac(done: @escaping (Bool) -> Void) {
        let checkedBefore = versionChecked
        run(alertWhenMissing: true, alertOnFailure: true, startAllowed: true) { started in
            done(started)
            if started, checkedBefore { self.updateRemoteServer() }
        }
    }

    private func updateRemoteServer() {
        guard CommandLine.arguments.contains("--fixture") == false else { return }
        let carrier = SetupController.shared.carrier
        guard let command = startSessionsHostCommand(settings: SetupController.shared.settings, carrier: carrier, environment: ProcessInfo.processInfo.environment) else { return }
        let homebrews = carrier == homebrewCarrier
        Task.detached {
            guard let installed = await HostProbe.app.installedVersion(command, remembered: homebrews) else { return }
            await self.replaceRemoteServerIfOlder(command, installed: installed)
        }
    }

    private func run(alertWhenMissing: Bool, alertOnFailure: Bool, startAllowed: Bool, done: @escaping (Bool) -> Void) {
        let settings = SetupController.shared.settings, carrier = SetupController.shared.carrier
        let command = startSessionsHostCommand(settings: settings, carrier: carrier, environment: ProcessInfo.processInfo.environment)
        // the socket asked here and the one the start waits on are the same: the Carrier folder decides both
        let socket = command?.socketPath ?? sessionsSocketPath()
        let fixture = CommandLine.arguments.contains("--fixture")
        // only the Homebrew `carrier` is upgraded by the app; the engine inside the app is the app's own version and comes with it
        let homebrews = carrier == homebrewCarrier
        if SetupController.shared.source == .embedded { engineUpdate = .inApp } else if engineUpdate == .inApp { engineUpdate = .unknown }
        DispatchQueue.global().async {
            let answers = ControlClient.connect(path: socket) != nil
            DispatchQueue.main.async {
                let decision = sessionsHostAtOpen(
                    settings: settings, carrier: carrier, hostAnswers: answers, startRunning: self.starting, fixture: fixture, startAllowed: startAllowed
                )
                self.missing = if case .missing(let names) = decision { names } else { [] }
                if answers == false { self.restartAdvised = false }
                switch decision {
                case .leave:
                    if answers, self.versionChecked == false, self.starting == false, fixture == false, let command {
                        self.versionChecked = true
                        self.replaceIfOlder(command, homebrews: homebrews)
                    }
                    done(answers)
                case .missing(let names):
                    if alertWhenMissing {
                        let notice = sessionsHostNotice(missing: names)
                        FileHandle.standardError.write(Data("carrier: the sessions service was not started, missing: \(names.joined(separator: ", "))\n".utf8))
                        StartController.showAlert(title: Copy.lifecycleAlertSessionsServiceTitle(), reason: notice?.line ?? "", tail: "")
                    }
                    done(false)
                case .start:
                    guard let command else { done(false); return }
                    self.starting = true
                    Task {
                        let failure = await StartController.launcher.launch(command, name: Copy.lifecycleSessionsServiceName())
                        DispatchQueue.main.async {
                            self.starting = false
                            if let failure { Self.report(failure, alerting: alertOnFailure) } else {
                                // the sidebar's reads back off while the host is down: it is up now, so they need not wait
                                HostConnections.shared.thisMac.client.refreshSessions(archived: false)
                            }
                            // a host the app just started runs the installed `carrier`, which may be the one to upgrade
                            if failure == nil, self.versionChecked == false, fixture == false {
                                self.versionChecked = true
                                self.replaceIfOlder(command, homebrews: homebrews)
                            }
                            done(failure == nil)
                        }
                    }
                }
            }
        }
    }

    /// A start that did not come up is always in the log; the alert is for the callers that ask for it.
    static func report(
        _ failure: LaunchFailure, alerting: Bool, log: (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) },
        alert: (LaunchFailure) -> Void = { StartController.showAlert(title: Copy.lifecycleAlertSessionsServiceTitle(), reason: $0.reason, tail: $0.tail) }
    ) {
        log("the sessions service did not start: \(failure.reason)")
        if alerting { alert(failure) }
    }

    /// Whether the host `id`, which is on another machine, answers: its hello is read and the connection closed. Nothing is started and nothing is said, since what
    /// a person can do about a server that is down is not in this app. A host the app no longer holds does not answer.
    private func checkRemote(_ id: String, done: @escaping (Bool) -> Void) {
        guard let choice = ServerRegistry.shared.choices.first(where: { $0.id == id }) else { return done(false) }
        let address = ServerRegistry.shared.address(of: choice, for: .sessions)
        Task {
            let answers: Bool
            if let connection = try? await ServiceConnection.open(address) {
                answers = true
                await connection.close()
            } else {
                answers = false
            }
            await MainActor.run { done(answers) }
        }
    }

    /// A host that answers while the installed `carrier` is newer is replaced when no session is working or waiting, and otherwise
    /// left running with a notice. Anything that cannot be read leaves it alone, and says so in the log. Before that, a Homebrew
    /// `carrier` older than the app is upgraded and its version read again. After the host, the engine gets the same comparison.
    private func replaceIfOlder(_ command: StartCommand, homebrews: Bool) {
        lastCheck = (command, homebrews)
        Task.detached {
            guard var installed = await HostProbe.app.installedVersion(command, remembered: homebrews) else { return }
            let app = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
            if homebrews, CommandLine.arguments.contains("--selftest") == false {
                if carrierIsOlder(installed: installed, app: app) {
                    await MainActor.run { self.engineUpdate = .running }
                    BrewRunner.startLog()
                    switch upgradeCarrier(installed: installed, app: app, brew: BrewRunner.run) {
                    case .notNeeded: await MainActor.run { self.engineUpdate = .upToDate }
                    case .upgraded:
                        guard let again = await HostProbe.app.installedVersion(command, remembered: homebrews) else { return }
                        installed = again
                        await MainActor.run { self.engineUpdate = .updated }
                    case .failed(let notice):
                        FileHandle.standardError.write(Data("carrier: the installed carrier was not upgraded, see \(BrewRunner.logPath)\n".utf8))
                        await MainActor.run { self.engineUpdate = .failed(notice) }
                        return
                    }
                } else {
                    await MainActor.run { self.engineUpdate = .upToDate }
                }
            }
            await self.replaceHostIfOlder(command, installed: installed)
            await self.replaceRemoteServerIfOlder(command, installed: installed)
            await self.replaceEngineIfOlder(installed: installed)
        }
    }

    /// The remote connection (`carrier server`) is its own process and outlives the app, so it can be left on an old version for days: when it runs older than the installed `carrier`
    /// and no session is working it is stopped and started again where the Server page's switch would start it (that switch, off and on). A session that is working leaves it alone until the next check.
    private func replaceRemoteServerIfOlder(_ command: StartCommand, installed: String) async {
        let sessions: [SessionRecord]
        do { sessions = try await SessionsClient(socketPath: { command.socketPath }).list(archived: false) } catch {
            FileHandle.standardError.write(Data("carrier: the remote connection was left alone, the sessions could not be listed: \(error)\n".utf8))
            return
        }
        await ServerShareModel.shared.restartIfOlder(installed: installed, working: sessions.contains { $0.state != .idle })
    }

    /// The Updates page's button after a failure: looks at the installed `carrier` again and upgrades it if it is still older.
    /// Nothing happens while an upgrade runs.
    func retryUpgrade() {
        guard engineUpdate.canRetry, let lastCheck else { return }
        replaceIfOlder(lastCheck.command, homebrews: lastCheck.homebrews)
    }

    private func replaceHostIfOlder(_ command: StartCommand, installed: String) async {
        guard let client = ControlClient.connect(path: command.socketPath) else { return }
        let running = (try? client.hello())?.version ?? ""
        client.close()
        let sessions: [SessionRecord]
        do { sessions = try await SessionsClient(socketPath: { command.socketPath }).list(archived: false) } catch {
            FileHandle.standardError.write(Data("carrier: the sessions service was left alone, its sessions could not be listed: \(error)\n".utf8))
            return
        }
        // ponytail: a session that starts working between the list and the stop is closed with the host; a guard in the host if it bites
        switch hostReplacement(running: running, installed: installed, working: sessions.contains { $0.state != .idle }) {
        case .keep: break
        case .askRestart: await MainActor.run { restartAdvised = true }
        case .replace: await replace(command)
        }
    }

    /// An engine that is running and older than the installed `carrier` is replaced once it is free; one that is stopped stays so.
    /// A failed start shows the engine's own alert.
    private func replaceEngineIfOlder(installed: String) async {
        let result = await replaceEngine(
            socketPath: controlSocketPath(), installed: installed,
            beforeStop: { AppNotifications.engine.expectStop() },
            start: { await withCheckedContinuation { next in DispatchQueue.main.async { StartController.shared.start { next.resume(returning: $0) } } } }
        )
        if case .failed(let reason) = result { FileHandle.standardError.write(Data("carrier: the older engine was not replaced: \(reason)\n".utf8)) }
    }

    /// Stops the host, waits for its socket to go, starts the installed one; a failed start keeps the alert. A start that is already
    /// running (the host went away while the version was read) leaves nothing to replace.
    private func replace(_ command: StartCommand) async {
        let free = await MainActor.run { () -> Bool in
            guard self.starting == false else { return false }
            self.starting = true
            return true
        }
        guard free else { return }
        var failure: LaunchFailure?
        do {
            try send(.stop, socketPath: command.socketPath)
            // ponytail: polls the socket for 15 s, as the engine's restart does
            let deadline = Date().addingTimeInterval(15)
            while ControlClient.connect(path: command.socketPath) != nil, Date() < deadline { try await Task.sleep(for: .milliseconds(250)) }
            failure = await StartController.launcher.launch(command, name: Copy.lifecycleSessionsServiceName())
        } catch {
            FileHandle.standardError.write(Data("carrier: the older sessions service was not replaced: \(error)\n".utf8))
        }
        let failed = failure
        await MainActor.run {
            self.starting = false
            if let failure = failed {
                StartController.showAlert(title: Copy.lifecycleAlertSessionsServiceTitle(), reason: failure.reason, tail: failure.tail)
            } else {
                // the sidebar's reads back off while the host is down: the new one is up, so they need not wait
                HostConnections.shared.thisMac.client.refreshSessions(archived: false)
            }
        }
    }
}

extension HostProbe {
    /// The probe on the app's own runner and socket.
    static var app: HostProbe { HostProbe(runner: SystemProcessRunner(), socket: ControlSocket()) }
}
