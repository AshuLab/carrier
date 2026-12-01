import Foundation
import Observation

/// The shells a terminal starts, which a prompt is and a program is not (`login` and `ps` come with them).
private let shellNames: Set<String> = ["login", "zsh", "bash", "fish", "sh", "nu", "ksh", "dash", "tcsh", "csh", "pwsh", "ps"]

extension TTYProcesses {
    /// The programs on the tty that are not a shell, each once: what a close would end.
    public var commands: [String] {
        var seen: Set<String> = []
        return processes.map(\.name).filter { shellNames.contains($0) == false && seen.insert($0).inserted }
    }

    /// The program in the foreground, nil at a prompt.
    var running: SampledProcess? { processes.first { $0.foreground && shellNames.contains($0.name) == false } }
}

/// What a row says of one pane from its tty: the program in the foreground (its name, its pid and since when it runs), the ports the pane serves and the host when
/// that program is ssh.
public struct PaneProcess: Equatable, Sendable {
    public var runningSince: Date?
    public var ports: [Int]
    public var sshHost: String?
    public var program: String?
    public var pid: Int32?
    /// The pid of the Claude Code in the foreground, which `claude agents --json` names its session by.
    public var claudePid: Int32?

    public init(runningSince: Date? = nil, ports: [Int] = [], sshHost: String? = nil, program: String? = nil, pid: Int32? = nil, claudePid: Int32? = nil) {
        (self.runningSince, self.ports, self.sshHost, self.program, self.pid, self.claudePid) = (runningSince, ports, sshHost, program, pid, claudePid)
    }

    public init(_ tty: TTYProcesses) {
        let running = tty.running
        self.init(
            runningSince: running?.startedAt, ports: tty.ports,
            sshHost: running.flatMap { $0.name == "ssh" ? typedSSHHost(arguments: $0.arguments) : nil },
            program: running?.name, pid: running.flatMap { $0.pid > 0 ? $0.pid : nil },
            claudePid: running.flatMap { $0.isClaude && $0.pid > 0 ? $0.pid : nil })
    }
}

/// The host of an `ssh` command line as it was typed (`argv`, the program first): the first operand that is not an option or an option's value, without its
/// `user@`, its `ssh://` and its port. `ssh -G` is never run: it executes the person's `Match exec` lines.
public func typedSSHHost(arguments: [String]) -> String? {
    // from `man ssh`: these options take a value, the rest are flags that may be bundled (`-tt`)
    let withValue: Set<Character> = ["B", "b", "c", "D", "E", "e", "F", "I", "i", "J", "L", "l", "m", "O", "o", "P", "p", "R", "S", "W", "w"]
    var rest = arguments.dropFirst()
    while let argument = rest.popFirst() {
        if argument == "--" { return rest.first.flatMap(destinationHost) }
        guard argument.hasPrefix("-"), argument.count > 1 else { return destinationHost(argument) }
        // the value is the rest of the bundle (`-p22`) or, when the option ends it, the next argument (`-p 22`, `-J jump`, `-o Port=22`)
        let flags = argument.dropFirst()
        if let option = flags.firstIndex(where: withValue.contains), flags.index(after: option) == flags.endIndex { _ = rest.popFirst() }
    }
    return nil
}

private func destinationHost(_ destination: String) -> String? {
    var host = Substring(destination)
    let url = host.hasPrefix("ssh://")
    if url { host = host.dropFirst(6) }
    if let at = host.lastIndex(of: "@") { host = host[host.index(after: at)...] }
    if url {
        host = host.prefix { $0 != "/" }
        // `ssh://[fe80::1]:22` keeps its brackets' content, `ssh://host:22` loses the port
        if host.hasPrefix("[") { host = host.dropFirst().prefix { $0 != "]" } } else { host = host.prefix { $0 != ":" } }
    }
    return host.isEmpty ? nil : String(host)
}

/// What the rows read of each pane's tty, sampled while a row is on screen. The facts of a pane without a tty, of a tty with nothing and of a machine that
/// cannot be read are the same: none, with no error to show.
@MainActor @Observable
public final class TerminalProcessModel {
    public private(set) var panes: [UUID: PaneProcess] = [:]
    @ObservationIgnored private let sampler: any ProcessSampler
    @ObservationIgnored private let ttyName: @MainActor (UUID) -> String?
    @ObservationIgnored private let status: TerminalStatusModel
    @ObservationIgnored private let tick: Duration
    @ObservationIgnored private let agents: TerminalAgentModel?

    /// `ttyName` is the tty of a pane, nil while it has no shell; `status` is told which panes run something, since the line of a row weighs it with the rest.
    /// `agents` is told which panes have a Claude in the foreground, and polls `claude agents --json` while any does.
    public init(
        sampler: any ProcessSampler, status: TerminalStatusModel, agents: TerminalAgentModel? = nil, tick: Duration = .seconds(2),
        ttyName: @escaping @MainActor (UUID) -> String?
    ) {
        self.sampler = sampler
        self.status = status
        self.agents = agents
        self.tick = tick
        self.ttyName = ttyName
    }

    /// The ports of a terminal's panes, its active one first, each once.
    public func ports(of summary: StandaloneTerminalSummary) -> [Int] {
        var seen: Set<Int> = []
        return ordered(summary).flatMap { panes[$0.id]?.ports ?? [] }.filter { seen.insert($0).inserted }
    }

    /// The host of the first pane, the active one first, whose foreground program is ssh.
    public func sshHost(of summary: StandaloneTerminalSummary) -> String? {
        ordered(summary).lazy.compactMap { self.panes[$0.id]?.sshHost }.first
    }

    /// What the first pane, the active one first, that has a program in its foreground runs: its name, pid and start.
    public func running(of summary: StandaloneTerminalSummary) -> PaneProcess? {
        ordered(summary).lazy.compactMap { self.panes[$0.id] }.first { $0.program != nil }
    }

    private func ordered(_ summary: StandaloneTerminalSummary) -> [TerminalPane] {
        let active = summary.activeTab.activePaneId
        return summary.panes.filter { $0.id == active } + summary.panes.filter { $0.id != active }
    }

    /// Reads the ttys of these panes now.
    public func refresh(_ ids: [UUID]) {
        let ttys = ids.compactMap { id in ttyName(id).map { (id, $0) } }
        let found = ttys.isEmpty ? [:] : (try? sampler.sample(ttys: ttys.map(\.1))) ?? [:]
        for id in ids {
            let tty = ttys.first { $0.0 == id }?.1
            let pane = tty.flatMap { found[$0] }.map(PaneProcess.init) ?? PaneProcess()
            if panes[id] != pane { panes[id] = pane }
            status.setRunning(since: pane.runningSince, pane: id)
            agents?.sawClaude(pid: pane.claudePid, pane: id)
        }
        agents?.pollIfDue()
    }

    /// Reads them now and then on every tick until cancelled, which is when the row goes off screen or its panes change.
    public func watch(_ ids: [UUID]) async {
        while Task.isCancelled == false {
            refresh(ids)
            try? await Task.sleep(for: tick)
        }
    }
}
