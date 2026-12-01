import Foundation

// What runs on a terminal's tty is a thing only the machine knows (libproc, in `Carrier/Platform/SystemProcessSampler.swift`): the model of the rows and the
// confirmation before a close take this protocol and their tests take a fake. `libproc.h` calls its interfaces private, so nothing else may touch them.

/// One process on a terminal's tty. `arguments` are its argv (the program first) and are read for the foreground process only.
public struct SampledProcess: Equatable, Sendable {
    /// The executable's name, never `argv[0]` (a login shell's is `-zsh`).
    public var name: String
    public var startedAt: Date
    /// Whether it is in the tty's foreground process group: the job the person typed, or the shell itself at a prompt.
    public var foreground: Bool
    public var arguments: [String]
    /// The process id, which `claude agents --json` names its sessions by; 0 when it is not known.
    public var pid: Int32

    public init(name: String, startedAt: Date, foreground: Bool, arguments: [String] = [], pid: Int32 = 0) {
        (self.name, self.startedAt, self.foreground, self.arguments, self.pid) = (name, startedAt, foreground, arguments, pid)
    }
}

/// Everything found on one tty: its processes and the TCP ports any of them listens on, ascending.
public struct TTYProcesses: Equatable, Sendable {
    public var processes: [SampledProcess]
    public var ports: [Int]

    public init(processes: [SampledProcess] = [], ports: [Int] = []) {
        (self.processes, self.ports) = (processes, ports)
    }
}

public protocol ProcessSampler: Sendable {
    /// What runs on each of the ttys (`ttys001`, no `/dev/`), keyed by the same name; a tty that is gone or has nothing is left out.
    /// Throws when the machine cannot list processes at all, which the close confirmation must not take for an empty terminal.
    func sample(ttys: [String]) throws -> [String: TTYProcesses]
}
