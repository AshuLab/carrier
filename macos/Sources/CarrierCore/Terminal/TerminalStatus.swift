import Foundation
import Observation

/// What Ghostty said the last command of a pane did, from its shell integration's marks: `exitCode` is nil when the shell gave none, `command` is the
/// title the shell had set for it (nil when it is the folder or empty) and `endedAt` is when the app heard of it.
public struct TerminalLastCommand: Equatable, Sendable {
    public var command: String?
    public var exitCode: Int?
    public var durationNanos: UInt64
    public var endedAt: Date

    public init(command: String?, exitCode: Int?, durationNanos: UInt64, endedAt: Date) {
        (self.command, self.exitCode, self.durationNanos, self.endedAt) = (command, exitCode, durationNanos, endedAt)
    }
}

/// What the tooltips read of what the shells said: the last command of each pane. Nothing here is saved, since a shell is new on relaunch.
@MainActor @Observable
public final class TerminalStatusModel {
    /// By pane id.
    public private(set) var lastCommands: [UUID: TerminalLastCommand] = [:]

    public init() {}

    /// A command ended in `pane`. Ghostty has only said so when the pane's shell has its integration, so a pane that runs a command of its own never arrives
    /// here with an exit code and a pane that is not a terminal's is not listed.
    public func commandFinished(pane: UUID, exitCode: Int?, durationNanos: UInt64, command: String?, at date: Date = Date()) {
        lastCommands[pane] = TerminalLastCommand(command: command, exitCode: exitCode, durationNanos: durationNanos, endedAt: date)
    }

    public func forget(pane: UUID) { lastCommands.removeValue(forKey: pane) }

    /// Leaves what belongs to the panes that still exist.
    public func keep(panes: Set<UUID>) { lastCommands = lastCommands.filter { panes.contains($0.key) } }

    /// For `--fixture`: commands made up, since no shell starts for its terminals.
    public func seed(lastCommands: [UUID: TerminalLastCommand]) { self.lastCommands = lastCommands }
}
