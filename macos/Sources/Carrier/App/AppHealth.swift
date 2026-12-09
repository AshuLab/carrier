import Foundation
import CarrierCore

/// What the Settings pages of This Mac's server hold. Every client here is This Mac's host connection's (docs/adr/server/0080): with a remote host in view they
/// still ask and write This Mac, and with This Mac not answering a write is refused in words, never sent to another host.
enum AppHealth {
    /// This Mac's health (the Health page's git, `gh` and agents), asked when the app opens, when it comes forward and on Check again.
    @MainActor static let store = HealthStore(host: HostConnections.shared.thisMac.client)
    /// The health a New session draft reads for the host it starts on: This Mac's is the Health page's, another host's is its own, made when a draft first starts there.
    @MainActor private static var remoteDrafts: [String: HealthStore] = [:]
    @MainActor static func draftHealth(of host: String) -> HealthStore? {
        if host == ServerChoice.thisMacID { return store }
        if let known = remoteDrafts[host] { return known }
        guard let client = HostConnections.shared.host(for: host) else { return nil }
        let made = HealthStore(host: client)
        remoteDrafts[host] = made
        // its first answer: the draft shows what is missing on that host as soon as it starts there
        Task { await made.check(.open) }
        return made
    }
    /// Asks the health the app holds: This Mac's and each remote host a draft has started on.
    @MainActor static func check(_ moment: HealthMoment) async {
        await store.check(moment)
        for draft in remoteDrafts.values { await draft.check(moment) }
    }
    /// The Providers page's state: asked when the app opens too, to write `providers.json` the first time.
    @MainActor static let providers = ProvidersStore(host: HostConnections.shared.thisMac.client.launching(config: .app))
    /// The engine's setup: runs only when the Health tab opens and on Check again.
    @MainActor static let doctor = DoctorStore(run: runProcess)
    /// The skills each role's account has, as its harness lists them: asked when Roles opens and when the person asks again.
    @MainActor static let skillLists = SkillLists(fetch: SkillLists.hostFetch(host: settingsHost))
    /// The host the Settings pages read and write: This Mac's.
    @MainActor static func settingsHost() -> SessionsClient { HostConnections.shared.thisMac.client }
}

/// Runs `command` (`carrier ...` with its environment) off the main thread and returns what it printed; ended after `doctorTimeout`
/// (killed a second later). The output of the doctor is the JSON on stdout; stderr is kept for the reason it gives when it refuses the config.
@Sendable func runProcess(_ command: StartCommand) async -> ProcessOutcome {
    // `--fixture` has no engine: the doctor answers with the golden output the fixture home holds
    if CommandLine.arguments.contains("--fixture") {
        return ProcessOutcome(exitCode: 1, stdout: command.environment["CARRIER_HOME"].flatMap { doctorFixtureOutput(home: $0) } ?? "")
    }
    return await Task.detached { () -> ProcessOutcome in
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command.program)
        process.arguments = command.arguments
        process.environment = command.environment
        let output = Pipe()
        process.standardOutput = output
        // stderr goes to a file, not a pipe: a doctor that logs a lot must not block on a pipe nobody reads yet
        let errorURL = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-doctor-\(UUID().uuidString).err")
        FileManager.default.createFile(atPath: errorURL.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: errorURL) }
        process.standardError = try? FileHandle(forWritingTo: errorURL)
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return ProcessOutcome(startError: "\(error)") }
        // ponytail: a grandchild holding the pipe open could still block the read past the limit
        let timedOut = Atomic()
        DispatchQueue.global().asyncAfter(deadline: .now() + doctorTimeout) {
            guard process.isRunning else { return }
            timedOut.set()
            process.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 1) { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
        }
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        let errors = (try? String(contentsOf: errorURL, encoding: .utf8)) ?? ""
        return ProcessOutcome(exitCode: process.terminationStatus, stdout: text, stderr: errors, timedOut: timedOut.value)
    }.value
}

private final class Atomic: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    func set() { lock.withLock { flag = true } }
    var value: Bool { lock.withLock { flag } }
}
