import Foundation
import Observation

/// What the session said the last command of a pane did, from its shell hooks' marks: `exitCode` is nil when the shell gave none, `command` is the
/// command as the shell reported it (nil when empty) and `endedAt` is when the app heard of it.
public struct TerminalLastCommand: Equatable, Sendable {
    public var command: String?
    public var exitCode: Int?
    public var durationNanos: UInt64
    public var endedAt: Date

    public init(command: String?, exitCode: Int?, durationNanos: UInt64, endedAt: Date) {
        (self.command, self.exitCode, self.durationNanos, self.endedAt) = (command, exitCode, durationNanos, endedAt)
    }
}

/// A desktop notification a program in a pane asked for (OSC 9, OSC 777), as the session gave it: text to show as text.
public struct TerminalNotice: Equatable, Sendable {
    public var title: String
    public var body: String
    public var at: Date

    public init(title: String, body: String, at: Date) {
        (self.title, self.body, self.at) = (title, body, at)
    }
}

/// What the tooltips and rows read of what the shells said: the last command, the last bell and the last notification of each pane.
/// Nothing here is saved, since a shell is new on relaunch.
@MainActor @Observable
public final class TerminalStatusModel {
    /// By pane id.
    public private(set) var lastCommands: [UUID: TerminalLastCommand] = [:]
    /// When a program last rang the bell of the pane, by pane id.
    public private(set) var lastBells: [UUID: Date] = [:]
    /// The last desktop notification of the pane, by pane id.
    public private(set) var lastNotices: [UUID: TerminalNotice] = [:]

    public init() {}

    /// A command ended in `pane`. The session has only said so when the pane's shell has the hooks, so a pane that runs a command of its own never arrives
    /// here with an exit code and a pane that is not a terminal's is not listed.
    public func commandFinished(pane: UUID, exitCode: Int?, durationNanos: UInt64, command: String?, at date: Date = Date()) {
        lastCommands[pane] = TerminalLastCommand(command: command, exitCode: exitCode, durationNanos: durationNanos, endedAt: date)
    }

    public func bell(pane: UUID, at date: Date) { lastBells[pane] = date }

    public func notice(pane: UUID, _ notice: TerminalNotice) { lastNotices[pane] = notice }

    public func forget(pane: UUID) {
        lastCommands.removeValue(forKey: pane)
        lastBells.removeValue(forKey: pane)
        lastNotices.removeValue(forKey: pane)
    }

    /// Leaves what belongs to the panes that still exist.
    public func keep(panes: Set<UUID>) {
        lastCommands = lastCommands.filter { panes.contains($0.key) }
        lastBells = lastBells.filter { panes.contains($0.key) }
        lastNotices = lastNotices.filter { panes.contains($0.key) }
    }

    /// For `--fixture`: commands made up, since no shell starts for its terminals.
    public func seed(lastCommands: [UUID: TerminalLastCommand]) { self.lastCommands = lastCommands }
}
