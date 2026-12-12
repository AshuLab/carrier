import Foundation

/// The text with each web address in it as a link; only http and https survive `browserURL`.
public func linkedText(_ text: String) -> AttributedString { withWebLinks(AttributedString(text)) }

/// `text` with its web addresses as links, and any other link it already had (a Markdown one) taken away: the agent writes
/// this text, so only http and https may open.
func withWebLinks(_ text: AttributedString) -> AttributedString {
    var linked = text
    for run in text.runs {
        if let link = run.link, browserURL(link.absoluteString) == nil { linked[run.range].link = nil }
    }
    let plain = String(text.characters)
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    for match in detector?.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) ?? [] {
        guard let url = match.url, let link = browserURL(url.absoluteString), let range = Range(match.range, in: plain),
              let start = AttributedString.Index(range.lowerBound, within: linked), let end = AttributedString.Index(range.upperBound, within: linked)
        else { continue }
        // a link the text already has keeps its address, whatever its words look like
        if linked[start..<end].runs.contains(where: { $0.link != nil }) { continue }
        linked[start..<end].link = link
    }
    return linked
}

/// A block of an agent's message as the view lays it out. `level` is how many lists deep it is.
public enum MarkdownBlock: Equatable {
    case line(AttributedString)
    case heading(level: Int, AttributedString)
    /// A `- `, `* ` or `+ ` list item; `level` is how many steps of two spaces it is indented. What goes on under it is in the same text, on lines of its own.
    case bullet(level: Int, AttributedString)
    /// A list item with a box: `- [ ] ` or `- [x] `.
    case task(level: Int, done: Bool, AttributedString)
    /// A `1. ` list item, with the number it was written with.
    case numbered(level: Int, number: Int, AttributedString)
    /// A fenced or indented block: `language` is what follows the opening fence, nil when nothing does, and `file` the path the fence gives
    /// ("ts src/a.ts"). Its text is kept as written, less the indentation of the list it is in.
    case code(language: String?, file: String? = nil, String, level: Int = 0)
    /// A `mermaid` fence that has closed: a diagram to draw. One still open, as in a message being written, is `.code`.
    case mermaid(String, level: Int = 0)
    /// A blank line, once however many there were.
    case gap
    /// Lines that start with `>`, read as blocks of their own.
    case quote([MarkdownBlock])
    /// A quote that starts with `[!NOTE]` or the like.
    case alert(MarkdownAlert, [MarkdownBlock])
    /// `<details>`: its summary, and what shows when it is opened.
    case details(summary: AttributedString, [MarkdownBlock])
    /// A formula on lines of its own (`$$ … $$`), already written with Unicode signs.
    case math(String)
    /// What a `[^1]` of the text says, at the end of the message.
    case footnote(number: Int, AttributedString)
    /// A line of only `---`, `***` or `___`.
    case rule
    /// A table of pipes (`| a | b |` over `|---|---|`): its header, a row of cells per line after it, and how each column aligns.
    case table(MarkdownTable)
}

public enum MarkdownAlert: String, Equatable, CaseIterable {
    case note, tip, important, warning, caution

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .note: Copy.chatAlertNote(bundle: bundle, locale: locale)
        case .tip: Copy.chatAlertTip(bundle: bundle, locale: locale)
        case .important: Copy.chatAlertImportant(bundle: bundle, locale: locale)
        case .warning: Copy.chatAlertWarning(bundle: bundle, locale: locale)
        case .caution: Copy.chatAlertCaution(bundle: bundle, locale: locale)
        }
    }
}

/// A key of `<kbd>`: the view draws it as one.
public enum KeyboardAttribute: AttributedStringKey {
    public typealias Value = Bool
    public static let name = "carrier.keyboard"
}

public struct MarkdownTable: Equatable {
    public enum Align: Equatable { case leading, center, trailing }
    public var header: [AttributedString]
    public var aligns: [Align]
    /// Every row has as many cells as the header: short ones are completed, long ones cut.
    public var rows: [[AttributedString]]

    private var plain: [[String]] { ([header] + rows).map { $0.map { String($0.characters) } } }

    /// Tab-separated, one line per row: what a spreadsheet takes when pasted.
    public var tsv: String {
        plain.map { $0.map { $0.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ") }.joined(separator: "\t") }.joined(separator: "\n")
    }

    /// As the pipes it was written with, the alignments in its separator line.
    public var markdown: String {
        func line(_ cells: [String]) -> String { "| " + cells.map { $0.replacingOccurrences(of: "|", with: "\\|") }.joined(separator: " | ") + " |" }
        let marks = aligns.map { align -> String in
            switch align {
            case .leading: "---"
            case .center: ":---:"
            case .trailing: "---:"
            }
        }
        return ([line(plain[0]), line(marks)] + plain.dropFirst().map(line)).joined(separator: "\n")
    }
}

/// The cells of a table line, without the pipes at its ends; `\|` is a pipe inside a cell.
func tableCells(_ line: Substring) -> [String] {
    var text = line.trimmingCharacters(in: .whitespaces)
    if text.hasPrefix("|") { text.removeFirst() }
    if text.hasSuffix("|"), text.hasSuffix("\\|") == false { text.removeLast() }
    return text.replacingOccurrences(of: "\\|", with: "\u{0}").split(separator: "|", omittingEmptySubsequences: false)
        .map { $0.replacingOccurrences(of: "\u{0}", with: "|").trimmingCharacters(in: .whitespaces) }
}

/// The alignments a table's separator line says (`|---|:--:|--:|`), nil when the line is not a separator.
func tableAligns(_ line: Substring) -> [MarkdownTable.Align]? {
    guard line.contains("|") || line.contains("---") else { return nil }
    var aligns: [MarkdownTable.Align] = []
    for cell in tableCells(line.drop { $0 == " " }) {
        let core = cell.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
        guard core.isEmpty == false, core.allSatisfy({ $0 == "-" }) else { return nil }
        aligns.append(cell.hasPrefix(":") && cell.hasSuffix(":") ? .center : cell.hasSuffix(":") ? .trailing : .leading)
    }
    return aligns.isEmpty ? nil : aligns
}
