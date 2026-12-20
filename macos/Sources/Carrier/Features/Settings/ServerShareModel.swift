import CarrierCore
import Foundation
import Observation

/// What the Server page reads and does about letting other devices connect to this Mac's server (docs/macos/settings-server.md): it asks `carrier server status --json` whether
/// the remote connection runs and where, and turns it on or off with `carrier server start|stop`, the same commands a person types. The token is read from the file that status names,
/// only when it is shown. Under `--fixture` no process runs: the answer is a sample and the switch only moves it.
@MainActor @Observable final class ServerShareModel {
    static let shared = ServerShareModel()

    private(set) var status: ServerShareStatus?
    private(set) var busy = false
    /// Why the last change did not work, in words; cleared by the next one.
    private(set) var failure: String?
    /// The same for Keep the server running, said at its own row.
    private(set) var startupFailure: String?
    /// The status could not be asked: `carrier` or `node` is missing.
    private(set) var unavailable = false
    private(set) var token: String?
    /// The token while the server code carries it (the Include token switch of the Server code group); nil, and off, until the person turns it on, and again when the page goes.
    private(set) var codeToken: String?
    /// Whether macOS's Remote Login (`sshd`) is on, which an SSH tunnel to this Mac needs; nil until it was asked.
    private(set) var remoteLogin: Bool?

    private let fixture = CommandLine.arguments.contains("--fixture")
    private static let fixtureServerId = "0b9f2c1e-1d2a-4c3b-9a8e-123456789abc"
    private static let fixtureToken = "fixture-token-4f1c9a7e2b5d8a60c3e1f9b7d2a4c6e8"
    private static let sample = ServerShareStatus.Tailscale(installed: true, state: "Running", ips: ["100.101.102.103"], dnsName: "mac-casa.tail1234.ts.net")

    var running: Bool { status?.running == true }

    func refresh() async {
        guard busy == false else { return }
        remoteLogin = fixture ? true : await Self.remoteLoginIsOn()
        if fixture {
            status = status ?? ServerShareStatus(running: false, listen: nil, startup: .init(installed: false), tokenFile: "", tailscale: Self.sample)
            return
        }
        guard let result = await run(["status", "--json"]) else {
            unavailable = true
            return
        }
        unavailable = false
        if let decoded = decodeServerShare(result.output) { status = decoded } else { NSLog("Carrier: carrier server status gave something else: %@", result.error) }
    }

    /// Turns the remote connection on, listening where `serverShareListen` says, or off; then looks again.
    func setSharing(_ on: Bool) async {
        guard busy == false, let current = status else { return }
        busy = true
        (failure, startupFailure) = (nil, nil)
        defer { busy = false }
        if fixture {
            let listen = on ? ServerShareStatus.Listen(host: current.tailscale.address ?? "127.0.0.1", port: 47770) : nil
            let address = "mac-casa.tail1234.ts.net:47770"
            let code = on ? ServerShareStatus.Code(address: address, link: ServerCode(url: "ws://" + address, id: Self.fixtureServerId).link) : nil
            status = ServerShareStatus(running: on, listen: listen, pid: on ? 4242 : nil, startedAt: on ? Date().timeIntervalSince1970 * 1000 : nil, serverId: on ? Self.fixtureServerId : nil, version: on ? "0.27.0" : nil, startup: current.startup, tokenFile: "", tailscale: current.tailscale, code: code)
            return
        }
        let arguments = on ? serverShareStartArguments(current) : ["stop"]
        guard let result = await run(arguments) else {
            failure = Copy.serverShareNoCarrier()
            return
        }
        if result.status != 0 { failure = Copy.serverShareFailed(reason: result.error.isEmpty ? String(result.status) : result.error) }
        token = nil
        if let result = await run(["status", "--json"]), let decoded = decodeServerShare(result.output) { status = decoded }
    }

    /// The remote connection that runs a version older than `installed` is turned off and on again, which starts the installed one where the Server page's switch would; one that works for a person (`working`) is left.
    /// It is the one thing here the person does not see, so a step that fails is in the log, and a stop that failed is not followed by a start.
    func restartIfOlder(installed: String, working: Bool) async {
        guard fixture == false, busy == false else { return }
        await refresh()
        if let current = status, let arguments = serverJobInstall(current, working: working) { return await installJobAgain(arguments) }
        guard let version = status?.version, status?.running == true, hostReplacement(running: version, installed: installed, working: working) == .replace else { return }
        await setSharing(false)
        if let failure { return Self.logRestart("it was not stopped: \(failure)") }
        await setSharing(true)
        if let failure { Self.logRestart("it was stopped and not started again: \(failure)") }
    }

    /// `carrier server install` with no address keeps where the job listens and writes it for the app's `carrier`; launchd starts that server, unless `--at-login` says to wait for the next login.
    private func installJobAgain(_ arguments: [String]) async {
        busy = true
        defer { busy = false }
        guard let result = await run(arguments) else { return Self.logRestart("the login job was not installed again: carrier was not found") }
        if result.status != 0 { Self.logRestart("the login job was not installed again: \(result.error.isEmpty ? String(result.status) : result.error)") }
        if let result = await run(["status", "--json"]), let decoded = decodeServerShare(result.output) { status = decoded }
    }

    private static func logRestart(_ reason: String) {
        FileHandle.standardError.write(Data("carrier: the older remote connection was not replaced, \(reason)\n".utf8))
    }

    /// Makes the server start when the person logs in and again if it crashes (`carrier server install`, listening where `serverStartupListen` says), or stops doing that. Turning it off leaves
    /// the server running as it was, listening where it did: `uninstall` ends it, so it is started again by hand.
    func setStartup(_ on: Bool) async {
        guard busy == false, let current = status else { return }
        busy = true
        (failure, startupFailure) = (nil, nil)
        defer { busy = false }
        if fixture {
            status = current.with(startup: .init(installed: on, loaded: on))
            return
        }
        var steps = on ? [["install", "--listen", serverStartupListen(current.tailscale)]] : [["uninstall"]]
        if on == false, current.running, let listen = current.listen { steps.append(["start", "--listen", "\(listen.host):\(listen.port)"]) }
        for arguments in steps {
            guard let result = await run(arguments) else {
                startupFailure = Copy.serverShareNoCarrier()
                return
            }
            if result.status != 0 {
                startupFailure = Copy.serverShareFailed(reason: result.error.isEmpty ? String(result.status) : result.error)
                break
            }
        }
        if let result = await run(["status", "--json"]), let decoded = decodeServerShare(result.output) { status = decoded }
    }

    /// Reads the token from its file (this Mac's own); nil when it cannot be read.
    private func readToken() -> String? {
        guard let file = status?.tokenFile else { return nil }
        if fixture { return Self.fixtureToken }
        return (try? String(contentsOfFile: file, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func loadToken() { token = readToken() }

    func hideToken() { token = nil }

    /// Puts the token in the server code, or takes it out: it is read from its file only while the switch is on.
    func setIncludesToken(_ on: Bool) { codeToken = on ? readToken() : nil }

    /// The token for a copy: read from its file only now, and hidden again if it was hidden.
    func tokenForCopy() -> String? {
        let wasHidden = token == nil
        if wasHidden { loadToken() }
        defer { if wasHidden { hideToken() } }
        return token
    }

    /// `launchctl print system/com.openssh.sshd` finds the service only while Remote Login is on, and needs no administrator to ask.
    private static func remoteLoginIsOn() async -> Bool {
        await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            process.arguments = ["print", "system/com.openssh.sshd"]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do { try process.run() } catch { return false }
            process.waitUntilExit()
            return process.terminationStatus == 0
        }.value
    }

    private struct Ran { let status: Int32; let output: Data; let error: String }

    /// Runs `carrier server <arguments>` off the main thread. Nil while `carrier` or `node` is missing.
    private func run(_ arguments: [String]) async -> Ran? {
        guard let command = serverShareCommand(settings: SetupController.shared.settings, carrier: SetupController.shared.carrier, environment: ProcessInfo.processInfo.environment, arguments: arguments) else { return nil }
        return await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: command.program)
            process.arguments = command.arguments
            process.environment = command.environment
            let (out, err) = (Pipe(), Pipe())
            process.standardOutput = out
            process.standardError = err
            do { try process.run() } catch { return Ran(status: 127, output: Data(), error: error.localizedDescription) }
            // read both pipes before waiting, so a full pipe never holds the process
            let output = out.fileHandleForReading.readDataToEndOfFile()
            let error = err.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return Ran(status: process.terminationStatus, output: output, error: String(decoding: error, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
        }.value
    }
}
