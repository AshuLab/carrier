import Foundation

// Starting the sessions service from the app, the way `StartCarrier.swift` starts the engine: same command shape, same `PATH`, same
// outcome and alert. The app opening asks for it, and so does a session being started. The spawn lives in the shell.

/// `carrier sessions-host` (`node <carrier> sessions-host` for a script) with `CARRIER_HOME` set to the Carrier folder, its log in `<folder>/sessions/logs/app-start.log`.
/// nil when `startMissing` is not empty.
public func startSessionsHostCommand(settings: SetupSettings, carrier: String?, environment: [String: String], home: String = NSHomeDirectory()) -> StartCommand? {
    serviceCommand("sessions-host", settings: settings, carrier: carrier, environment: environment, home: home) { ($0.sessions, $0.sessionsStartLog, $0.sessionsSocket) }
}

/// The same for `carrier audio-host`, the audio core.
public func startAudioHostCommand(settings: SetupSettings, carrier: String?, environment: [String: String], home: String = NSHomeDirectory()) -> StartCommand? {
    serviceCommand("audio-host", settings: settings, carrier: carrier, environment: environment, home: home) { ($0.audio, $0.audioStartLog, $0.audioSocket) }
}

private func serviceCommand(
    _ service: String, settings: SetupSettings, carrier: String?, environment: [String: String], home: String, places: (CarrierPlaces) -> (dir: String, log: String, socket: String)
) -> StartCommand? {
    guard let carrier, startMissing(settings, carrier: carrier).isEmpty else { return nil }
    let folder = carrierFolder(environment: environment, home: home)
    var environment = environment
    environment["PATH"] = enginePath(detected: settings.path, node: settings.node)
    environment["CARRIER_HOME"] = folder
    let at = places(CarrierPlaces(folder: folder))
    let run = carrierProgram(carrier: carrier, node: settings.node, arguments: [service])
    return StartCommand(
        program: run.program, arguments: run.arguments, environment: environment,
        processDir: at.dir, logPath: at.log, socketPath: at.socket, node: carrierNeedsNode(carrier) ? settings.node : nil
    )
}

/// What the app does about the sessions service when it opens, and when a session is being started: nothing (it answers, a start is
/// running, the app is under `--fixture`, whose fake host answers and a real one must never start there, or the app was asked not to start it: `startAllowed` is false when it only opens
/// and the person turned off `server.startOnOpen`, and true when a session or the Server page asks for it), start it, or say what the settings lack.
public enum SessionsHostAtOpen: Equatable {
    case leave, start, missing([String])
}

public func sessionsHostAtOpen(settings: SetupSettings, carrier: String?, hostAnswers: Bool, startRunning: Bool, fixture: Bool, startAllowed: Bool) -> SessionsHostAtOpen {
    guard hostAnswers == false, startRunning == false, fixture == false, startAllowed else { return .leave }
    let missing = startMissing(settings, carrier: carrier)
    return missing.isEmpty ? .start : .missing(missing)
}

/// What the Sessions section and the Sessions home say while the host cannot be started for lack of `node` or `carrier`.
public struct SessionsHostNotice: Equatable {
    public var title: String
    public var line: String
}

/// How `carrier` is installed (docs/adr/0017); the Sessions notice names it.
public let carrierInstallCommand = ["brew", "install", "ashulab/tap/carrier"]

/// nil when nothing is missing.
public func sessionsHostNotice(missing: [String], bundle: Bundle? = nil, locale: Locale = .current) -> SessionsHostNotice? {
    guard missing.isEmpty == false else { return nil }
    // the names are the tools' own, joined with the word "and" of the language
    let names = missing.formatted(.list(type: .and).locale(locale))
    let line = missing.contains("carrier")
        ? Copy.lifecycleSessionsServiceMissingCarrier(names: names, command: carrierInstallCommand.joined(separator: " "), bundle: bundle, locale: locale)
        : Copy.lifecycleSessionsServiceMissingNode(names: names, minimum: nodeMinimumMajor, bundle: bundle, locale: locale)
    return SessionsHostNotice(title: Copy.lifecycleSessionsServiceCannotStart(bundle: bundle, locale: locale), line: line)
}
