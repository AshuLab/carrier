/// What the preview of Settings › Terminal › Command line shows (docs/specs/terminal-settings-by-type.md): its mode, the list its Lists mode draws and the two simulations. It has no
/// control: it is worked out from the row the person last changed or focused (`init(touching:)`), so it always shows what that row edits, and the plain Line mode when no row was touched or the row shows in no preview.
public struct TerminalCommandLinePreviewState: Equatable, Sendable {
    /// Line (the editor, the chips and Stop), Lists (the history or the completion list over a one-line editor) or Search (a pane with highlighted matches and the ⌘F find bar).
    public enum Mode: Sendable { case line, lists, search }
    public enum List: Sendable { case history, completion }

    public private(set) var mode = Mode.line
    public private(set) var list = List.history
    /// The chips dimmed, the editor inactive, Stop shown: for the rows of Stop, the dimmed chip and the busy line.
    public private(set) var runningCommand = false
    /// The list shows its empty message: for the row of the empty list's opacity.
    public private(set) var emptyList = false

    /// The state a row shows in: the mode of its row, the list its rows pick (the rows of both leave the history) and the simulation it needs. nil, or a row that shows in no preview (the history's
    /// size and the part of its file that is read), is the plain Line mode.
    public init(touching id: String? = nil, in rows: [TerminalSettingsRow] = TerminalSettingsTable.rows) {
        guard let id, let mode = Self.mode(ofRow: id, in: rows) else { return }
        self.mode = mode
        if TerminalSettingsTable.choosesCompletionList.contains(id) { list = .completion }
        runningCommand = TerminalSettingsTable.simulatesRunningCommand.contains(id)
        emptyList = id == "menu-empty-opacity"
    }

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
}
