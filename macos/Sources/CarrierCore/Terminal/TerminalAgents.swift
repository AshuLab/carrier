import Foundation
import Observation

// What a terminal row says of a Claude Code left waiting for the person: `claude agents --json` lists the interactive sessions with their pid, status
// (busy, waiting, idle) and what they wait for, and the pid is matched to a pane by the sampler's tty
// ([research](../../../../docs/research/terminal-command-finished-and-agent-waiting.md), its spike at the end).

/// One session of the answer of `claude agents --json`.
public struct ClaudeAgent: Equatable, Sendable {
    public enum State: Equatable, Sendable { case busy, waiting, idle, other }

    public var pid: Int32
    public var state: State
    /// What it waits for (`permission prompt`), only while `state` is `waiting`.
    public var waitingFor: String?
}

/// The sessions in the output of `claude agents --json`, nil when the output is not a list of them, so a poll that fails or says something else changes nothing.
/// An entry that is not an object or has no pid is left out; a status it does not know is `other`; what it waits for is text from another program, so it is cut to one line.
public func parseClaudeAgents(_ output: String) -> [ClaudeAgent]? {
    guard let data = output.data(using: .utf8), let entries = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else { return nil }
    return entries.compactMap { entry in
        guard let object = entry as? [String: Any], let number = object["pid"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              let pid = Int32(exactly: number.int64Value), pid > 0
        else { return nil }
        let state: ClaudeAgent.State =
            switch object["status"] as? String {
            case "busy": .busy
            case "waiting": .waiting
            case "idle": .idle
            default: .other
            }
        return ClaudeAgent(pid: pid, state: state, waitingFor: state == .waiting ? (object["waitingFor"] as? String).flatMap(oneLineReason) : nil)
    }
}

/// The reason as one short line: control characters and line breaks become spaces, runs of spaces one, the end cut at 60 characters. Nil when nothing is left.
func oneLineReason(_ text: String) -> String? {
    let line = text.unicodeScalars.map { $0.properties.generalCategory == .control ? " " : String($0) }.joined()
        .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    guard line.isEmpty == false else { return nil }
    return line.count > 60 ? String(line.prefix(59)) + "…" : line
}

extension SampledProcess {
    /// Whether this is a Claude Code: its executable is `claude`, or its `argv[0]` is (the native one's executable is a version number), or `node` runs a script of that name.
    var isClaude: Bool {
        func base(_ path: String?) -> String? { path.map { String($0.split(separator: "/").last ?? "") } }
        if name == "claude" || base(arguments.first) == "claude" { return true }
        return name == "node" && base(arguments.dropFirst().first) == "claude"
    }
}

/// The variables a Claude Code puts in the environment of what it starts. A Claude started with them is never registered nor listed, so a shell the app spawns
/// must not carry them when the app itself was started from a Claude session.
public enum ClaudeSessionEnvironment {
    /// Those of `environment` that belong to another Claude session: none unless `CLAUDECODE` or a session id is there, since otherwise a `CLAUDE_*` is the person's own
    /// setting. `CLAUDE_CONFIG_DIR` is a setting and stays.
    public static func variables(in environment: [String: String]) -> [String] {
        guard environment["CLAUDECODE"] != nil || environment["CLAUDE_CODE_SESSION_ID"] != nil else { return [] }
        return environment.keys.filter { ($0 == "CLAUDECODE" || $0.hasPrefix("CLAUDE_")) && $0 != "CLAUDE_CONFIG_DIR" }.sorted()
    }

    public static func stripped(_ environment: [String: String]) -> [String: String] {
        environment.filter { variables(in: environment).contains($0.key) == false }
    }

    /// The first `claude` of the places it is installed (the native installer's, the older local one and the package managers'), never a search of the shell's
    /// `PATH`, which the app does not have. Nil on a Mac with none: no terminal then needs anyone.
    public static func installed(home: String = NSHomeDirectory(), fileExists: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }) -> String? {
        [home + "/.local/bin/claude", home + "/.claude/local/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"].first(where: fileExists)
    }
}

/// Polls `claude agents --json` while some pane's foreground program is a Claude Code, and tells `status` which panes' Claude waits for the person and what for.
/// It never runs otherwise, and a poll that cannot start, times out, fails or does not parse changes nothing and shows no error.
@MainActor @Observable
public final class TerminalAgentModel {
    @ObservationIgnored private let runner: any ProcessRunner
    @ObservationIgnored private let claude: String?
    @ObservationIgnored private let status: TerminalStatusModel
    @ObservationIgnored private let interval: TimeInterval
    @ObservationIgnored private let environment: [String: String]
    @ObservationIgnored private let now: @Sendable () -> Date
    /// The pid of the Claude in the foreground of each pane that has one.
    @ObservationIgnored private var pids: [UUID: Int32] = [:]
    @ObservationIgnored private var lastPoll: Date?
    @ObservationIgnored private var polling = false

    /// `claude` is the program to run, nil on a Mac that has none. `environment` is what the program is given (the app's, without a Claude session's variables).
    public init(
        runner: any ProcessRunner, claude: String? = ClaudeSessionEnvironment.installed(), status: TerminalStatusModel, interval: TimeInterval = 3,
        environment: [String: String] = ProcessInfo.processInfo.environment, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.runner = runner
        self.claude = claude
        self.status = status
        self.interval = interval
        self.environment = ClaudeSessionEnvironment.stripped(environment)
        self.now = now
    }

    /// Whether any pane has a Claude in its foreground now.
    public var hasClaude: Bool { pids.isEmpty == false }

    /// The sampler's word on `pane`: the pid of the Claude in its foreground, nil when it has none (which also takes back what it was waiting for).
    public func sawClaude(pid: Int32?, pane: UUID) {
        guard let pid else {
            if pids.removeValue(forKey: pane) != nil { status.setClaudeWait(nil, pane: pane) }
            return
        }
        pids[pane] = pid
    }

    /// Starts a poll when a Claude is in some foreground and the last one is older than the interval; one at a time.
    public func pollIfDue() {
        guard hasClaude, polling == false, lastPoll.map({ now().timeIntervalSince($0) >= interval }) ?? true else { return }
        polling = true
        lastPoll = now()
        Task {
            await poll()
            polling = false
        }
    }

    /// Asks `claude agents --json` now and gives each pane's Claude its state; nothing changes when it does not answer.
    public func poll() async {
        guard let claude, hasClaude,
              let result = try? await runner.run(ProcessCommand(program: claude, arguments: ["agents", "--json"], environment: environment, limit: 5)),
              result.timedOut == false, result.status == 0, let agents = parseClaudeAgents(result.output)
        else { return }
        for (pane, pid) in pids {
            let waiting = agents.first { $0.pid == pid && $0.state == .waiting }
            status.setClaudeWait(waiting.map { ClaudeWait(reason: $0.waitingFor) }, pane: pane)
        }
    }
}
