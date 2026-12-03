import Foundation

/// What the pinned preview of Settings › Terminal › Command line shows (docs/specs/terminal-settings-by-type.md): its mode, the list its Lists mode draws, the two
/// simulations and the pane width of its Search mode. The person sets it by hand, and `touch` moves it to what a row edits when the person changes or focuses that row (never when the pointer is over it).
public struct TerminalCommandLinePreviewState: Equatable, Sendable {
    /// Line (the editor, the chips and Stop), Lists (the history or the completion list over a one-line editor) or Search (a pane with highlighted matches and the ⌘F find bar).
    public enum Mode: Sendable { case line, lists, search }
    public enum List: Sendable { case history, completion }

    public var mode = Mode.line
    public var list = List.history
    /// "Simulate: running command": the chips dimmed, the editor inactive, Stop shown.
    public var runningCommand = false
    /// "Simulate: empty list": the list shows its empty message.
    public var emptyList = false
    /// "Pane width" of the Search mode, in points: how much room the find bar has, from 280 to 640 (the package's `PreviewSimulation.paneWidthRange`).
    public static let paneWidthRange: ClosedRange<Double> = 280...640
    public var paneWidth = Self.paneWidthRange.upperBound

    public init() {}

    /// The mode the preview draws while `causes` hide the screen: Search alone, because the find bar is what the screen still has; otherwise the person's.
    public func shownMode(hidden causes: [TerminalHiddenCause]) -> Mode { causes.isEmpty ? mode : .search }

    /// The mode a row's setting shows in: Lists for the rows of History and completion lists and for Tab completion, Search for the find bar's, Line for the rest, and none for a row
    /// that shows in no preview (the history's size and the part of its file that is read).
    public static func mode(ofRow id: String, in rows: [TerminalSettingsRow] = TerminalSettingsTable.rows) -> Mode? {
        guard let row = rows.first(where: { $0.id == id }), id != "history-size", id != "history-file-size" else { return nil }
        if id == "tab-completion" { return .lists }
        switch row.subsection {
        case .commandContent, .commandSize, .commandChips, .suggestionsAndBusyLine: return .line
        case .historyAndCompletionLists: return .lists
        case .find: return .search
        default: return nil
        }
    }

    /// The person changed or focused the row `id`: the mode of its row, and what it needs turned on. A row that shows in no preview changes nothing, and a simulation the row
    /// does not need stays as it is (the person turns it off by hand).
    public mutating func touch(rowID id: String, in rows: [TerminalSettingsRow] = TerminalSettingsTable.rows) {
        guard let mode = Self.mode(ofRow: id, in: rows) else { return }
        self.mode = mode
        // the rows of one list pick it; the rows of both (the number of rows, the look) leave the person's choice
        if TerminalSettingsTable.choosesCompletionList.contains(id) { list = .completion }
        if id == "history-menu-matches" { list = .history }
        if TerminalSettingsTable.simulatesRunningCommand.contains(id) { runningCommand = true }
        if id == "menu-empty-opacity" { emptyList = true }
    }
}
