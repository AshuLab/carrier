import Foundation

// The rows a file of text is drawn in, with its line numbers and the colours of code (docs/specs/file-explorer.md, "What can be read"), and the ways out of one that is not drawn.

/// One row of a file's text: a line, or what is left of one too long for a single row.
public struct CodeLine: Identifiable, Equatable, Sendable {
    public let id: Int
    /// The line's number; nil for the rest of a long line.
    public let number: Int?
    public let tokens: [CodeToken]
    /// How wide the row is in characters of a monospaced font, at most: a tab is taken as four and a character outside ASCII as two.
    public let columns: Int
}

/// The rows of `text`, coloured as the language of `path`'s extension says (plain when it names none). A line longer than `width` characters goes on in rows
/// of its own, so a minified file does not have to be laid out as one.
public func codeLines(_ text: String, path: String, width: Int = 2_000) -> [CodeLine] {
    // "\r\n" is one Character to Swift, which the scanner and the split would not see as the end of a line
    var text = text.replacingOccurrences(of: "\r\n", with: "\n")
    if text.hasSuffix("\n") { text.removeLast() }
    var lines: [CodeLine] = []
    var row: [CodeToken] = []
    var length = 0
    var columns = 0
    var number = 1
    var first = true
    func end() {
        lines.append(CodeLine(id: lines.count, number: first ? number : nil, tokens: row, columns: columns))
        (row, length, columns, first) = ([], 0, 0, false)
    }
    for token in codeTokens(text, language: codeLanguage((path as NSString).pathExtension)) {
        for (index, part) in token.text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            if index > 0 {
                end()
                number += 1
                first = true
            }
            var rest = part
            while rest.isEmpty == false {
                if length == width { end() }
                let piece = rest.prefix(width - length)
                rest = rest.dropFirst(piece.count)
                row.append(CodeToken(text: String(piece), kind: token.kind))
                length += piece.count
                columns += piece.reduce(0) { $0 + ($1 == "\t" ? 4 : $1.isASCII ? 1 : 2) }
            }
        }
    }
    end()
    return lines
}

/// What can be done with a file that is not drawn, for a session of This Mac: another host's files are not on this Mac's disk, so it offers neither.
public struct FileWaysOut: Equatable, Sendable {
    /// Show it in Finder.
    public var finder: URL?
    /// Open it with the system's app.
    public var open: URL?

    public init(finder: URL? = nil, open: URL? = nil) { (self.finder, self.open) = (finder, open) }
}

/// The ways out of the file at `path` of the folder `root`. Open is offered for a binary and a file too large to draw, and only when a click with ⌘ on its name
/// would open it (`fileClick`), so nothing that could run is opened from here.
public func fileWaysOut(_ state: SessionFile.State, path: String, root: String, host: String, opens: (URL) -> Bool = { fileClick($0, command: true) == .open }) -> FileWaysOut {
    guard host == ServerChoice.thisMacID, state != .text, state != .missing else { return FileWaysOut() }
    let url = URL(fileURLWithPath: root).appendingPathComponent(path)
    return FileWaysOut(finder: url, open: (state == .binary || state == .tooLarge) && opens(url) ? url : nil)
}

/// What the conversation keeps of the detail's width beside the explorer.
private let explorerConversationRoom: CGFloat = 440
/// The narrowest the explorer goes: the inspector's width.
private let explorerLeastWidth: CGFloat = 316

/// The explorer's width beside the conversation. With no choice of the person it is the inspector's with no file open and, with one, what the detail has left after the
/// conversation's own room; a width the person dragged to is kept between the narrowest and what leaves the conversation its room. `filled` takes the whole detail.
public func explorerWidth(detail: CGFloat, fileOpen: Bool, wanted: Double? = nil, filled: Bool = false) -> CGFloat {
    if filled { return max(detail, explorerLeastWidth) }
    let room = max(detail - explorerConversationRoom, explorerLeastWidth)
    guard let wanted else { return fileOpen ? min(room, 720) : explorerLeastWidth }
    return min(max(CGFloat(wanted), explorerLeastWidth), room)
}

private let explorerTreeDefault: CGFloat = 230
private let explorerTreeLeast: CGFloat = 160
private let explorerPreviewLeast: CGFloat = 240

/// The width of the tree beside the preview inside a panel of `panel` points: what the person dragged it to, or 230, kept between 160 and what leaves the preview its 240.
public func explorerTreeWidth(panel: CGFloat, wanted: Double? = nil) -> CGFloat {
    let most = max(panel - explorerPreviewLeast, explorerTreeLeast)
    return min(max(wanted.map { CGFloat($0) } ?? explorerTreeDefault, explorerTreeLeast), most)
}

/// Whether that width holds only one of the tree and the preview.
public func explorerIsNarrow(_ width: CGFloat) -> Bool { width < 560 }
