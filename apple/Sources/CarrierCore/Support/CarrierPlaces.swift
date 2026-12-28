import Foundation

// Every path inside the Carrier folder is computed here and nowhere else (docs/adr/0034); no config file is read to find one.
// The top holds only the files a person edits; each process owns one subfolder, split inside by lifecycle.

/// The Carrier folder: `CARRIER_HOME` in the app's own environment, else `~/.carrier`.
public func carrierFolder(environment: [String: String], home: String) -> String {
    environment["CARRIER_HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? home + "/.carrier"
}

/// The places of one Carrier folder.
public struct CarrierPlaces: Sendable, Equatable {
    public let folder: String

    public init(folder: String) { self.folder = folder }
    public init(environment: [String: String] = ProcessInfo.processInfo.environment, home: String = NSHomeDirectory()) {
        folder = carrierFolder(environment: environment, home: home)
    }

    // The files a person edits.
    /// The engine's config, the file the Behavior and Watching tabs edit.
    public var engineConfig: String { folder + "/engine.json" }
    public var sessionsConfig: String { folder + "/sessions.json" }
    public var providers: String { folder + "/providers.json" }
    /// The person's projects, read by the app and the sessions service and written by both (docs/adr/0041).
    public var projects: String { folder + "/projects.json" }
    /// The default projects folder, at the top and owned by neither process (docs/adr/0062); `projectsFolder` in `sessions.json` changes it.
    public var projectsFolder: String { folder + "/projects" }

    // The engine's: its clones, review checkouts, state and logs.
    public var engine: String { folder + "/engine" }
    public var engineLogs: String { engine + "/logs" }
    /// What the app saw the last time it started the engine.
    public var engineStartLog: String { engineLogs + "/app-start.log" }
    /// What the last Homebrew upgrade run from the app wrote.
    public var engineUpgradeLog: String { engineLogs + "/app-upgrade.log" }
    public var engineState: String { engine + "/state" }
    public var controlSocket: String { engineState + "/control.sock" }

    // The sessions service's. It does not read the engine's config.
    public var sessions: String { folder + "/sessions" }
    public var sessionsState: String { sessions + "/state" }
    public var sessionsLogs: String { sessions + "/logs" }
    public var sessionsStartLog: String { sessionsLogs + "/app-start.log" }
    public var sessionsSocket: String { sessionsState + "/sessions.sock" }
    public var sessionsWorktrees: String { sessions + "/worktrees" }
    /// The folders of scratch sessions, one a session (`<uuid>`): never a project.
    public var sessionsScratch: String { sessions + "/scratch" }
    /// The folders of voice calls, one a call (`<uuid>`): never a project.
    public var sessionsCalls: String { sessions + "/calls" }
    /// The images of the projects' icons, which the sessions service keeps (`setProjectIconImage`).
    public var sessionsIcons: String { sessions + "/project-icons" }
    /// The app's copies of the files a person attaches, until the message goes: `<id>/<name>`. The host then moves each one into
    /// `sessions/data/<session>/attachments/` and sweeps what was never sent after a day.
    public var sessionsPending: String { sessions + "/pending" }
    /// Each session's own files: `<session>/attachments/` and `<session>/pages/`.
    public var sessionsData: String { sessions + "/data" }

    // The audio core's: its socket, models and log.
    public var audio: String { folder + "/audio" }
    public var audioStartLog: String { audio + "/logs/app-start.log" }
    public var audioSocket: String { audio + "/state/audio.sock" }
    /// The calls of phones.
    public var callSocket: String { folder + "/call/state/call.sock" }
    /// `<model>/`, and the speech detector's.
    public var audioModels: String { audio + "/models" }

    // The app's: state it keeps, its logs, and a cache that can be deleted and comes back.
    public var app: String { folder + "/app" }
    public var appState: String { app + "/state" }
    public var appLogs: String { app + "/logs" }
    /// The system's reports on how the app ran (`MetricsSink`), newest 30 kept.
    public var appMetrics: String { appLogs + "/metrics" }
    /// Kept out of Time Machine (`prepareAppCache`).
    public var appCache: String { app + "/cache" }
    /// The images a person uploads as the icon of a terminal or a terminal group: `<random>.png`, 64 px (ADR 0061).
    public var terminalIcons: String { app + "/terminal-icons" }
    /// The image chosen as the window background, one copy at a time: `<random>.jpg`.
    public var backgrounds: String { app + "/backgrounds" }
    public var terminals: String { appState + "/terminals.json" }
    /// The last snapshot of the engine, drawn while it is off (`SnapshotKeeper`).
    public var fleetSnapshot: String { appState + "/fleet-snapshot.json" }
    /// The servers the person added and which one is active (ADR 0069); the tokens are in the Keychain, never here.
    public var servers: String { appState + "/servers.json" }
    public var dictations: String { appState + "/dictations.jsonl" }
    public var dictationStatistics: String { appState + "/dictation-statistics.json" }
    public var dictationAudio: String { appState + "/audio" }
    /// The files of the messages saved as drafts (`PromptDrafts`): `<id>/<name>`.
    public var appDrafts: String { appState + "/drafts" }
    public var dictationLog: String { appLogs + "/dictation.log" }
    /// Downloaded speech models: `<recognizer>/<model>/`.
    public var speechModels: String { appCache + "/models" }
    /// The shell hooks of the app's terminals (blocks, folder, native command line), rewritten at each start.
    public var terminalShell: String { appCache + "/terminal-shell" }
}

/// Makes the app's cache folder and marks it excluded from backups, before anything is written in it: what is there downloads again.
@discardableResult
public func prepareAppCache(_ places: CarrierPlaces, fileManager: FileManager = .default) -> Bool {
    var url = URL(fileURLWithPath: places.appCache, isDirectory: true)
    do {
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
        return true
    } catch {
        FileHandle.standardError.write(Data("carrier: the app cache could not be kept out of backups: \(error)\n".utf8))
        return false
    }
}

/// The engine's config: `<folder>/engine.json`.
public func configFilePath(
    environment: [String: String] = ProcessInfo.processInfo.environment, home: String = NSHomeDirectory()
) -> String {
    CarrierPlaces(environment: environment, home: home).engineConfig
}

/// The engine's folder, `<folder>/engine`.
public func engineFolder(
    environment: [String: String] = ProcessInfo.processInfo.environment, home: String = NSHomeDirectory()
) -> String {
    CarrierPlaces(environment: environment, home: home).engine
}

/// The engine's control socket: `<folder>/engine/state/control.sock`.
public func controlSocketPath(
    environment: [String: String] = ProcessInfo.processInfo.environment, home: String = NSHomeDirectory()
) -> String {
    CarrierPlaces(environment: environment, home: home).controlSocket
}

/// The sessions service's socket: `<folder>/sessions/state/sessions.sock`.
public func sessionsSocketPath(
    environment: [String: String] = ProcessInfo.processInfo.environment, home: String = NSHomeDirectory()
) -> String {
    CarrierPlaces(environment: environment, home: home).sessionsSocket
}
