import Foundation

// The lines of the open file the person selects and attaches to the message (docs/specs/file-explorer.md, "Around the preview"): which lines a click or a key selects, the text
// of the chip they become and the text they copy. Pure; the code view draws the selection and the model holds it.

/// The lines selected: from where the person clicked first (`anchor`) to where they went (`head`), in either order. Numbers are the file's own, from 1.
public struct LineSelection: Equatable, Sendable {
    public var anchor: Int
    public var head: Int

    public init(anchor: Int, head: Int) { (self.anchor, self.head) = (anchor, head) }

    public var first: Int { min(anchor, head) }
    public var last: Int { max(anchor, head) }
    public var count: Int { last - first + 1 }

    public func contains(_ line: Int) -> Bool { first <= line && line <= last }
}

/// A key of the keyboard's way to select: a line up or down.
public enum LineStep: Sendable { case up, down }

/// The selection after a click on the number of `line`: a click selects the line, ⇧-click goes on from where the last one began, and a click on the one line selected clears it.
public func lineSelection(afterClickOn line: Int, extending: Bool, from current: LineSelection?) -> LineSelection? {
    if extending, let current { return LineSelection(anchor: current.anchor, head: line) }
    if current == LineSelection(anchor: line, head: line) { return nil }
    return LineSelection(anchor: line, head: line)
}

/// The selection after an arrow, of a file of `count` lines. With a selection, an arrow moves it a line (⇧ moves only its end, so the range grows or shrinks); with none, it selects
/// `start` (the line a link took the person to) or the first line.
public func lineSelection(after step: LineStep, extending: Bool, from current: LineSelection?, count: Int, start: Int? = nil) -> LineSelection? {
    guard count > 0 else { return nil }
    guard let current else {
        let line = min(max(start ?? 1, 1), count)
        return LineSelection(anchor: line, head: line)
    }
    let head = min(max(current.head + (step == .down ? 1 : -1), 1), count)
    return extending ? LineSelection(anchor: current.anchor, head: head) : LineSelection(anchor: head, head: head)
}

/// The selection as far as the file goes: a file that changed under it may have fewer lines now. Nil when none of it is left.
public func lineSelection(_ selection: LineSelection?, within count: Int) -> LineSelection? {
    guard let selection, selection.first <= count else { return nil }
    return LineSelection(anchor: min(selection.anchor, count), head: min(selection.head, count))
}

/// What the message says of a file: its path, and after a colon the line, or the first and the last (`src/a.ts:36-38`). The path is as the session's folder holds it and goes
/// as it is: the text of the chip is the whole of what the host is told (docs/specs/file-explorer.md, "The app").
public func lineReference(path: String, selection: LineSelection? = nil) -> String {
    guard let selection else { return path }
    return selection.count == 1 ? "\(path):\(selection.first)" : "\(path):\(selection.first)-\(selection.last)"
}

/// The number of the last line of `rows`; 0 for no text.
public func lastLine(of rows: [CodeLine]) -> Int { rows.last { $0.number != nil }?.number ?? 0 }

/// The text of the selected lines, one to a line as the file has them: the rows a long line went on in are joined back.
public func selectedLinesText(of rows: [CodeLine], _ selection: LineSelection) -> String {
    var lines: [String] = []
    var number = 0
    for row in rows {
        if let own = row.number { number = own }
        guard selection.contains(number) else { continue }
        let text = row.tokens.map(\.text).joined()
        if row.number == nil, lines.isEmpty == false { lines[lines.count - 1] += text } else { lines.append(text) }
    }
    return lines.joined(separator: "\n")
}

/// The ids of the rows that belong to the selected lines: a line that went on in several rows is selected as a whole.
public func selectedRows(of rows: [CodeLine], _ selection: LineSelection?) -> Set<Int> {
    guard let selection else { return [] }
    var ids: Set<Int> = []
    var number = 0
    for row in rows {
        if let own = row.number { number = own }
        if selection.contains(number) { ids.insert(row.id) }
    }
    return ids
}
