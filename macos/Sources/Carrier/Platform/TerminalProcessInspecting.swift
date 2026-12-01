import CarrierCore
import Foundation
import GhosttyTerminal

/// Input snapshot describing one terminal pane to inspect for running child commands.
struct TerminalPaneInspectionInput {
    let paneId: UUID
    let state: TerminalViewState
    let platformView: TerminalView?
}

/// Batch inspection outcome mapping pane ids to active non-shell commands and any inspection error.
struct TerminalProcessInspectionResult: Equatable, Sendable {
    let commandsByPane: [UUID: [String]]
    let inspectionError: String?

    init(commandsByPane: [UUID: [String]] = [:], inspectionError: String? = nil) {
        self.commandsByPane = commandsByPane
        self.inspectionError = inspectionError
    }
}

/// Seam for inspecting live child commands inside terminal panes without tying unit tests to real TTYs.
@MainActor
protocol TerminalProcessInspecting {
    func inspectActiveCommands(in panes: [TerminalPaneInspectionInput]) async -> TerminalProcessInspectionResult
}

/// The tty of a pane, as Ghostty names it (`/dev/ttys003`): the short name the sampler takes, nil while the pane has no shell.
@MainActor
func shortTTYName(of pane: TerminalPaneInspectionInput) -> String? {
    guard let raw = pane.platformView?.ttyName ?? pane.state.attachedPlatformView?.ttyName else { return nil }
    return shortTTYName(raw)
}

func shortTTYName(_ raw: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let short = trimmed.hasPrefix("/dev/") ? String(trimmed.dropFirst(5)) : trimmed
    return short.isEmpty ? nil : short
}

/// The close confirmation's view of the one process sampler: which programs, not a shell, run on each pane's tty.
@MainActor
struct SamplerProcessInspector: TerminalProcessInspecting {
    let sampler: any ProcessSampler
    /// The tty of a pane, as the sampler names it.
    var tty: @MainActor (TerminalPaneInspectionInput) -> String? = { shortTTYName(of: $0) }
    var log: @Sendable (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }

    func inspectActiveCommands(in panes: [TerminalPaneInspectionInput]) async -> TerminalProcessInspectionResult {
        let ttys = panes.compactMap { pane in tty(pane).map { (pane.paneId, $0) } }
        guard ttys.isEmpty == false else { return TerminalProcessInspectionResult() }
        do {
            let found = try sampler.sample(ttys: ttys.map(\.1))
            return TerminalProcessInspectionResult(commandsByPane: Dictionary(uniqueKeysWithValues: ttys.compactMap { id, tty in
                found[tty].map { ($0.commands) }.flatMap { $0.isEmpty ? nil : (id, $0) }
            }))
        } catch {
            log("could not list terminal processes")
            return TerminalProcessInspectionResult(inspectionError: "the processes of the terminals could not be listed")
        }
    }
}
