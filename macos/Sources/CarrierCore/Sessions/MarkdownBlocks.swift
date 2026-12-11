import Foundation

/// An agent's message as Markdown, a block per line: headings, lists with their boxes and what goes on under an item, quotes and alerts (read again as blocks),
/// fenced and indented code, tables of pipes, rules, `<details>`, formulas and footnotes. Inside a line it is `MarkdownInline`. A block still open, as in a
/// message being written, runs to the end. Other HTML stays as written.
public func markdownBlocks(_ text: String) -> [MarkdownBlock] {
    var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    let inline = MarkdownInline(taking: &lines)
    var blocks = parse(lines[...], inline, depth: 0)
    while blocks.last == .gap { blocks.removeLast() }
    return blocks + inline.footnotes()
}

/// How deep quotes and details are read as blocks: the agent writes the text, and a line of a thousand `>` must not run out of stack.
private let deepest = 4

/// The opening line of a fenced block: ``` or ~~~, which only a line of the same mark, as long or longer and with nothing after it, closes.
struct MarkdownFence {
    let mark: Character
    let length: Int
    let indent: Int
    let info: String

    init?(_ line: String) {
        let trimmed = line.drop { $0 == " " }
        guard let mark = trimmed.first, mark == "`" || mark == "~" else { return nil }
        let length = trimmed.prefix { $0 == mark }.count
        let info = String(trimmed.dropFirst(length))
        guard length >= 3, mark == "~" || info.contains("`") == false else { return nil }
        (self.mark, self.length, indent, self.info) = (mark, length, line.count - trimmed.count, info)
    }

    func isClosed(by line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.count >= length && trimmed.allSatisfy { $0 == mark }
    }
}

private func parse(_ lines: ArraySlice<String>, _ inline: MarkdownInline, depth: Int) -> [MarkdownBlock] {
    var blocks: [MarkdownBlock] = []
    var index = lines.startIndex
    /// The level of the list item the blocks end in, nil outside a list: a blank line does not leave it.
    func listLevel() -> Int? {
        switch blocks.last(where: { $0 != .gap }) {
        case .bullet(let level, _)?, .task(let level, _, _)?, .numbered(let level, _, _)?: level
        case .code(_, _, _, let level)? where level > 0: level - 1
        case .mermaid(_, let level)? where level > 0: level - 1
        default: nil
        }
    }
    while index < lines.endIndex {
        let line = lines[index]
        index += 1
        let trimmed = String(line.drop { $0 == " " })
        let indent = line.count - trimmed.count
        if let fence = MarkdownFence(line) {
            var code: [String] = []
            while index < lines.endIndex, fence.isClosed(by: lines[index]) == false {
                code.append(String(lines[index].dropFirst(min(fence.indent, lines[index].prefix { $0 == " " }.count))))
                index += 1
            }
            let closed = index < lines.endIndex
            if closed { index += 1 }
            let info = fenceInfo(fence.info)
            let level = fence.indent >= 2 ? listLevel().map { $0 + 1 } ?? 0 : 0
            let body = code.joined(separator: "\n")
            blocks.append(closed && info.language?.lowercased() == "mermaid" ? .mermaid(body, level: level) : .code(language: info.language, file: info.file, body, level: level))
        } else if trimmed.allSatisfy(\.isWhitespace) {
            if blocks.isEmpty == false, blocks.last != .gap { blocks.append(.gap) }
        } else if indent >= 4, blocks.isEmpty || blocks.last == .gap, listLevel() == nil {
            var code = [String(line.dropFirst(4))]
            while index < lines.endIndex, lines[index].hasPrefix("    ") || lines[index].allSatisfy(\.isWhitespace) {
                code.append(String(lines[index].dropFirst(4)))
                index += 1
            }
            while code.last?.allSatisfy(\.isWhitespace) == true { code.removeLast() }
            blocks.append(.code(language: nil, code.joined(separator: "\n")))
        } else if trimmed.lowercased().hasPrefix("<details"), depth < deepest {
            var inside = [trimmed]
            var open = count("<details", in: trimmed) - count("</details>", in: trimmed)
            while open > 0, index < lines.endIndex {
                inside.append(lines[index])
                open += count("<details", in: lines[index]) - count("</details>", in: lines[index])
                index += 1
            }
            blocks.append(details(inside.joined(separator: "\n"), inline, depth: depth))
        } else if trimmed.hasPrefix("$$") || trimmed.trimmingCharacters(in: .whitespaces) == "\\[" {
            let closing = trimmed.hasPrefix("$$") ? "$$" : "\\]"
            var formula = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if formula.hasSuffix(closing) {
                formula.removeLast(2)
            } else {
                var parts = formula.isEmpty ? [] : [formula]
                while index < lines.endIndex {
                    let part = lines[index].trimmingCharacters(in: .whitespaces)
                    index += 1
                    if part.hasSuffix(closing) {
                        if part.count > 2 { parts.append(String(part.dropLast(2))) }
                        break
                    }
                    parts.append(part)
                }
                formula = parts.joined(separator: "\n")
            }
            blocks.append(.math(mathText(formula)))
        } else if trimmed.contains("|"), index < lines.endIndex, trimmed.hasPrefix("|") || lines[index].contains("|"), let aligns = tableAligns(Substring(lines[index])),
                  case let header = tableCells(Substring(trimmed)), header.count == aligns.count, trimmed.hasPrefix("|") || header.count > 1 {
            // the rows run while the lines have a pipe; a table still being written has the rows it has so far
            var rows: [[AttributedString]] = []
            index += 1
            while index < lines.endIndex, lines[index].contains("|"), lines[index].allSatisfy(\.isWhitespace) == false {
                let cells = tableCells(lines[index].drop { $0 == " " })
                rows.append((0..<header.count).map { inline.text($0 < cells.count ? cells[$0] : "") })
                index += 1
            }
            blocks.append(.table(MarkdownTable(header: header.map(inline.text), aligns: aligns, rows: rows)))
        } else if trimmed.count >= 3, trimmed.allSatisfy({ "-*_ ".contains($0) }), Set(trimmed.filter { $0 != " " }).count == 1 {
            blocks.append(.rule)
        } else if trimmed.hasPrefix(">"), depth < deepest {
            var quoted = [unquoted(trimmed)]
            while index < lines.endIndex, case let next = lines[index].drop(while: { $0 == " " }), next.hasPrefix(">") {
                quoted.append(unquoted(String(next)))
                index += 1
            }
            let first = quoted[0].trimmingCharacters(in: .whitespaces).lowercased()
            if let alert = MarkdownAlert.allCases.first(where: { first == "[!\($0.rawValue)]" }) {
                blocks.append(.alert(alert, parse(quoted.dropFirst(), inline, depth: depth + 1)))
            } else {
                blocks.append(.quote(parse(quoted[...], inline, depth: depth + 1)))
            }
        } else if case let digits = trimmed.prefix(while: \.isNumber), digits.isEmpty == false, digits.count <= 9, let number = Int(digits),
                  case let rest = trimmed.dropFirst(digits.count), rest.hasPrefix(". ") || rest.hasPrefix(") ") {
            blocks.append(item(String(rest.dropFirst(2)), level: indent / 2, number: number, inline))
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") {
            blocks.append(item(String(trimmed.dropFirst(2)), level: indent / 2, number: nil, inline))
        } else if case let marks = trimmed.prefix(while: { $0 == "#" }).count, (1...6).contains(marks), trimmed.dropFirst(marks).hasPrefix(" "),
                  case let title = trimmed.dropFirst(marks).trimmingCharacters(in: .whitespaces), title.isEmpty == false {
            blocks.append(.heading(level: marks, inline.text(title)))
        } else if indent >= 2, let last = blocks.last, let longer = continued(last, with: inline.text(trimmed)) {
            blocks[blocks.count - 1] = longer
        } else {
            blocks.append(.line(inline.text(line)))
        }
    }
    return blocks
}

private func item(_ text: String, level: Int, number: Int?, _ inline: MarkdownInline) -> MarkdownBlock {
    let box = text.prefix(4).lowercased()
    if box == "[ ] " || box == "[x] " { return .task(level: level, done: box == "[x] ", inline.text(String(text.dropFirst(4)))) }
    return number.map { .numbered(level: level, number: $0, inline.text(text)) } ?? .bullet(level: level, inline.text(text))
}

/// A list item with one more line of its text, nil for a block that is not an item.
private func continued(_ block: MarkdownBlock, with more: AttributedString) -> MarkdownBlock? {
    func longer(_ text: AttributedString) -> AttributedString { text + AttributedString("\n") + more }
    return switch block {
    case .bullet(let level, let text): .bullet(level: level, longer(text))
    case .task(let level, let done, let text): .task(level: level, done: done, longer(text))
    case .numbered(let level, let number, let text): .numbered(level: level, number: number, longer(text))
    default: nil
    }
}

private func unquoted(_ line: String) -> String {
    let rest = line.dropFirst()
    return String(rest.hasPrefix(" ") ? rest.dropFirst() : rest)
}

private func count(_ tag: String, in line: String) -> Int { line.lowercased().components(separatedBy: tag).count - 1 }

/// `<details><summary>…</summary>…</details>`, with whatever of it has arrived.
private func details(_ text: String, _ inline: MarkdownInline, depth: Int) -> MarkdownBlock {
    var body = text[...]
    if let open = body.range(of: ">") { body = body[open.upperBound...] }
    if let close = body.range(of: "</details>", options: [.backwards, .caseInsensitive]) { body = body[..<close.lowerBound] }
    var summary = ""
    if let start = body.range(of: "<summary>", options: .caseInsensitive), let end = body.range(of: "</summary>", options: .caseInsensitive), start.upperBound <= end.lowerBound {
        summary = body[start.upperBound..<end.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        body = body[end.upperBound...]
    }
    var lines = body.trimmingCharacters(in: .newlines).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    while lines.last?.allSatisfy(\.isWhitespace) == true { lines.removeLast() }
    return .details(summary: inline.text(summary), parse(lines[...], inline, depth: depth + 1))
}
