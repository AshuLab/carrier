import Foundation

// Selecting lines of the open file and attaching them to the message (docs/specs/file-explorer.md, "Around the preview"). The selection is of the file on view and goes with it. What
// is attached is a reference, `path:36-38`, and never the text of the lines, so a file the panel withholds (a probable secret) is attached as any other, and the text of the lines
// is only copied when the person asks.

extension FileExplorerModel {
    /// Whether the open item has lines to select: a file of text on its File tab, which a secret has once the person asked for it.
    private var hasLines: Bool { shownTab == .file && folderPreview == nil && file?.state == .text }

    /// The selection as far as the file reaches now (a file that changed may be shorter).
    public var selectedLines: LineSelection? { hasLines ? lineSelection(selection, within: lastLine(of: lines)) : nil }

    /// A click on the number of `line`, or ⇧-click.
    public func selectLine(_ line: Int, extending: Bool) {
        guard hasLines, line >= 1, line <= lastLine(of: lines) else { return }
        selection = lineSelection(afterClickOn: line, extending: extending, from: selectedLines)
    }

    /// An arrow of the keyboard's way to select.
    public func moveSelection(_ step: LineStep, extending: Bool) {
        guard hasLines else { return }
        selection = lineSelection(after: step, extending: extending, from: selectedLines, count: lastLine(of: lines), start: focus?.line)
    }

    public func clearSelection() { selection = nil }

    /// The text of the selected lines, for the pasteboard.
    public var selectedText: String? { selectedLines.map { selectedLinesText(of: lines, $0) } }

    /// What the message says of the selected lines.
    public var selectedReference: String? {
        guard let openFile, let selectedLines else { return nil }
        return lineReference(path: openFile, selection: selectedLines)
    }

    /// Attaches the selected lines to the message and lets go of the selection. False when there is no selection or no box to take it.
    @discardableResult public func attachSelection() -> Bool {
        guard let chip = selectedReference, attach(chip) else { return false }
        selection = nil
        return true
    }

    /// Attaches a file of the tree, by its path.
    @discardableResult public func attach(path: String) -> Bool { attach(lineReference(path: path)) }

    private func attach(_ chip: String) -> Bool {
        guard let message else { return false }
        message.attach(chip: chip)
        return true
    }
}
