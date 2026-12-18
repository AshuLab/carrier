import Foundation

/// What a row's tooltip is made from: the facts of one terminal or of one split, each nil or empty when it is not known.
public struct TerminalTooltipFacts: Equatable, Sendable {
    public var folder: String
    /// The program in the foreground (its name, pid and start); nil at a prompt.
    public var process: PaneProcess?
    public var last: TerminalLastCommand?
    public var host: String?
    /// The names of the splits of a terminal that has more than one; empty for a terminal with one and for a split's own row.
    public var splits: [String]
    /// What each of the splits runs, in the same order, for the icon before its name; fewer than the names draws the rest with the terminal's own.
    public var splitProcesses: [TerminalProcess]

    public init(
        folder: String, process: PaneProcess? = nil, last: TerminalLastCommand? = nil, host: String? = nil, splits: [String] = [],
        splitProcesses: [TerminalProcess] = []
    ) {
        (self.folder, self.process, self.last, self.host, self.splits, self.splitProcesses) = (folder, process, last, host, splits, splitProcesses)
    }
}

/// One line of the tooltip: a label and what it says, with a smaller line under it for what belongs to it (a branch's changes, a command's exit code).
public struct TerminalTooltipLine: Equatable, Sendable {
    /// The order of the lines, which is the order they are listed in.
    public enum Kind: Int, CaseIterable, Sendable { case folder, process, lastCommand, host, panes }

    public let kind: Kind
    public let label: String
    public let value: String
    public let detail: String?
}

/// The lines of a row's tooltip, in a fixed order, only those whose fact is known: a line with nothing to say is left out, so no label ever stands alone.
public func terminalTooltipLines(
    _ facts: TerminalTooltipFacts, now: Date, bundle: Bundle? = nil, locale: Locale = .current
) -> [TerminalTooltipLine] {
    func clean(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), trimmed.isEmpty == false else { return nil }
        return trimmed
    }
    var lines: [TerminalTooltipLine] = []
    func add(_ kind: TerminalTooltipLine.Kind, _ label: String, _ value: String?, detail: String? = nil) {
        if let value = clean(value) { lines.append(TerminalTooltipLine(kind: kind, label: label, value: value, detail: clean(detail))) }
    }

    add(.folder, Copy.terminalTooltipFolder(bundle: bundle, locale: locale), facts.folder)
    if let process = facts.process, let program = clean(process.program) {
        let parts = [
            program,
            process.pid.map { Copy.terminalTooltipPid(pid: String($0), bundle: bundle, locale: locale) },
            process.runningSince.map {
                Copy.terminalTooltipRunningFor(duration: formatDuration(Int(max(0, now.timeIntervalSince($0)) * 1000)), bundle: bundle, locale: locale)
            },
        ]
        add(.process, Copy.terminalTooltipProcess(bundle: bundle, locale: locale), parts.compactMap { $0 }.joined(separator: " · "))
    }
    if let last = facts.last {
        let details = [
            last.exitCode.map { Copy.terminalTooltipExit(code: String($0), bundle: bundle, locale: locale) },
            formatDuration(Int(last.durationNanos / 1_000_000)),
        ]
        add(
            .lastCommand, Copy.terminalTooltipLast(bundle: bundle, locale: locale),
            clean(last.command) ?? Copy.terminalStatusLastUnnamed(bundle: bundle, locale: locale), detail: details.compactMap { $0 }.joined(separator: " · "))
    }
    add(.host, Copy.terminalTooltipHost(bundle: bundle, locale: locale), facts.host)
    let names = facts.splits.compactMap(clean)
    add(.panes, Copy.terminalTooltipPanes(bundle: bundle, locale: locale), names.count > 1 ? names.joined(separator: "\n") : nil)
    return lines
}

extension TerminalTooltipFacts {
    /// A terminal's: its active pane's folder, the program of its first pane that runs one, the latest command of any pane, the host of any and its panes' names.
    @MainActor public init(
        summary: StandaloneTerminalSummary, status: TerminalStatusModel, process: TerminalProcessModel, bundle: Bundle? = nil
    ) {
        let panes = summary.panes
        self.init(
            folder: summary.workingDirectory, process: process.running(of: summary),
            last: panes.compactMap { status.lastCommands[$0.id] }.max { $0.endedAt < $1.endedAt }, host: process.sshHost(of: summary),
            splits: panes.count > 1 ? panes.map { $0.displayTitle(bundle: bundle) } : [],
            splitProcesses: panes.count > 1 ? panes.map { process.kind(of: $0) } : [])
    }

    /// A split's own: its folder, program, last command and host.
    @MainActor public init(pane: TerminalPane, status: TerminalStatusModel, process: TerminalProcessModel) {
        let sampled = process.panes[pane.id]
        self.init(
            folder: pane.workingDirectory, process: sampled?.program == nil ? nil : sampled,
            last: status.lastCommands[pane.id], host: sampled?.sshHost)
    }
}
