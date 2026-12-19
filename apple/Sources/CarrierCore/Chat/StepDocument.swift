import Foundation

// The whole of a step on the phone (the view that opens from "See all"): the lines of its output or of its diff as the view draws them, with their numbers, how wide they are and where the server cut the text.
// It is made off the main thread and holds nothing but values, so the view only reads it.

/// How a line of a step's text is drawn.
public enum StepLineKind: Equatable, Sendable {
    case plain
    /// The lines of a diff: what it added, what it removed, the range of a hunk (`@@ -a,b +c,d @@`) and the file headers above the first one.
    case added, removed, hunk, meta
    /// Where the server left the middle of the text out: one line that says so, in place of the one it wrote (`…`).
    case gap
}

public struct StepLine: Equatable, Sendable {
    /// What is drawn: tabs are spaces, so a column is a column; a diff's line has no sign (`kind` says it).
    public var text: String
    public var kind: StepLineKind
    /// The number of the line on the old side of a diff; nil on an added line, on what is no line of the file and in an output.
    public var old: Int?
    /// The number of the line: on the new side of a diff, or its own in an output; nil on a removed line and on what is no line.
    public var new: Int?

    public init(text: String, kind: StepLineKind, old: Int?, new: Int?) {
        (self.text, self.kind, self.old, self.new) = (text, kind, old, new)
    }
}

public struct StepDocument: Equatable, Sendable {
    public let lines: [StepLine]
    /// Whether it is a diff: two columns of numbers (old and new) and a sign of each line, where an output has the one.
    public let isDiff: Bool
    /// The widest line, in columns of a monospaced font: a wide character (CJK, emoji) counts as two, so a line's end is never past the scroll's end.
    public let columns: Int
    /// The digits of the largest number, for the column of numbers to be as wide as that.
    public let digits: Int
    /// The server kept the start and the end of the text and left this line where the middle was.
    public let cutAt: Int?

    public init(lines: [StepLine], isDiff: Bool, cutAt: Int? = nil) {
        self.lines = lines
        self.isDiff = isDiff
        self.cutAt = cutAt
        columns = lines.reduce(0) { max($0, Self.columns(of: $1.text)) }
        digits = String(lines.reduce(0) { max($0, $1.old ?? 0, $1.new ?? 0) }).count
    }

    public var isCut: Bool { cutAt != nil }

    /// A text of lines as an output: numbered from 1, tabs as spaces. `cutAt` is the line the server left a gap in (`hostCut(in:)`).
    public static func output(_ text: [String], cutAt: Int? = nil) -> StepDocument {
        var lines: [StepLine] = []
        lines.reserveCapacity(text.count)
        for (index, line) in text.enumerated() {
            if index == cutAt {
                lines.append(StepLine(text: line, kind: .gap, old: nil, new: nil))
            } else {
                lines.append(StepLine(text: expandingTabs(line), kind: .plain, old: nil, new: index + 1))
            }
        }
        return StepDocument(lines: lines, isDiff: false, cutAt: cutAt)
    }

    /// The rows of a diff as `ToolCall.diff` makes them, with the numbers of both sides taken from the hunk headers: a header sets where the old and the new side count from, a line of context moves both,
    /// a removed one the old and an added one the new. Before any header they count from 1.
    public static func diff(_ rows: [DiffRow], cutAt: Int? = nil) -> StepDocument {
        var lines: [StepLine] = []
        lines.reserveCapacity(rows.count)
        var (old, new) = (1, 1)
        for (index, row) in rows.enumerated() {
            let text = expandingTabs(row.text)
            if index == cutAt {
                lines.append(StepLine(text: row.text, kind: .gap, old: nil, new: nil))
                continue
            }
            switch row.sign {
            case .hunk:
                if let start = hunkStart(row.text) {
                    (old, new) = start
                    lines.append(StepLine(text: text, kind: .hunk, old: nil, new: nil))
                } else {
                    lines.append(StepLine(text: text, kind: .meta, old: nil, new: nil))
                }
            case .added:
                lines.append(StepLine(text: text, kind: .added, old: nil, new: new))
                new += 1
            case .removed:
                lines.append(StepLine(text: text, kind: .removed, old: old, new: nil))
                old += 1
            case .context:
                // git's "\ No newline at end of file" is a note on the line above, not a line
                if text.hasPrefix("\\") {
                    lines.append(StepLine(text: text, kind: .meta, old: nil, new: nil))
                } else {
                    // the line comes whole, with the space git puts where the sign is
                    lines.append(StepLine(text: text.hasPrefix(" ") ? String(text.dropFirst()) : text, kind: .plain, old: old, new: new))
                    old += 1
                    new += 1
                }
            }
        }
        return StepDocument(lines: lines, isDiff: true, cutAt: cutAt)
    }

    /// Where a hunk's header says the old and the new side begin: `@@ -12,8 +12,22 @@ struct X` is (12, 12), and the counts after the commas may be left out (`@@ -1 +1 @@`). Nil for anything that is not a hunk header.
    public static func hunkStart(_ header: String) -> (old: Int, new: Int)? {
        guard header.hasPrefix("@@ -") else { return nil }
        let rest = header.dropFirst(4)
        guard let old = leadingNumber(rest), let plus = rest.firstIndex(of: "+") else { return nil }
        guard let new = leadingNumber(rest[rest.index(after: plus)...]) else { return nil }
        return (old, new)
    }

    private static func leadingNumber(_ text: Substring) -> Int? {
        Int(text.prefix { $0 >= "0" && $0 <= "9" })
    }

    /// The columns a line takes in a monospaced font. A character the font does not have takes the room of two at most, which is more than it takes in any font: the scroll is never short of a line's end.
    public static func columns(of text: String) -> Int {
        var count = 0
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if value < 0x300 {
                count += 1
            } else if (0x300...0x36F).contains(value) || (0x200B...0x200F).contains(value) || value == 0xFE0F {
                // a mark on the character before it, a space that has no width
                continue
            } else {
                count += 2
            }
        }
        return count
    }

    /// A tab is the spaces up to the next multiple of four; most lines have none, and they are returned as they are.
    public static func expandingTabs(_ line: String) -> String {
        guard line.utf8.contains(9) else { return line }
        var out = ""
        var column = 0
        for character in line {
            if character == "\t" {
                let spaces = 4 - column % 4
                out += String(repeating: " ", count: spaces)
                column += spaces
            } else {
                out.append(character)
                column += 1
            }
        }
        return out
    }

    /// The line the server left its gap in, when it did. The server keeps at most 4,096 characters of an output: its first half, a line with `…`, and its last half, so a text of that size with one such line is a cut one.
    public static func hostCut(in lines: [String]) -> Int? {
        let gaps = lines.indices.filter { lines[$0] == "…" }
        guard gaps.count == 1, let gap = gaps.first, gap > 0, gap < lines.count - 1 else { return nil }
        let size = lines.reduce(0) { $0 + $1.utf16.count } + lines.count - 1
        return (4_080...4_096).contains(size) ? gap : nil
    }

    /// The text of a step's output or diff as the phone draws it: a diff when the call has one, the words of a call on a session, or the provider's output. Takes the values it reads (not the call), so it can be made off the main thread.
    public static func make(output: [String], diff: [DiffRow], session: String?) -> StepDocument {
        let cutAt = hostCut(in: output)
        if diff.isEmpty == false { return Self.diff(diff, cutAt: cutAt) }
        if let session { return Self.output(session.isEmpty ? [] : session.components(separatedBy: "\n")) }
        return Self.output(output, cutAt: cutAt)
    }

    public init(_ call: ToolCall) {
        self = Self.make(output: call.output, diff: call.diff, session: call.session == nil ? nil : call.sessionDetail ?? "")
    }
}
