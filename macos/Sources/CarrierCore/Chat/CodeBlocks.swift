import Foundation

/// A fenced block of code in a text: its opening line, what is between the fences and its closing line.
public struct CodeBlock: Equatable {
    /// All of it, from the start of the opening fence to the end of the closing one, in UTF-16 units of the text.
    public let range: NSRange
    /// The opening line (the fence and the word after it) and the closing line.
    public let opening: NSRange
    public let closing: NSRange
    /// The word after the opening fence, nil when there is none.
    public let language: String?
    /// The range of that word in the text (empty, at the end of the opening line, when there is none).
    public let languageRange: NSRange
    /// The lines between the fences, as they are; the range covers them without the line breaks that join them to the fences (empty for a block with no lines).
    public let body: NSRange
    public let code: String
}

/// The closed blocks of code in `text`, in order: a line of three backticks or more, with a word after them or none, and a line of as many after some lines. A
/// block marked `pasted` is a pasted text (`pastedBlocks(in:)`) and is not one of these, and one that is not closed is only text.
public func codeBlocks(in text: String) -> [CodeBlock] {
    guard text.contains("```") else { return [] }
    let pasted = pastedBlocks(in: text).map(\.range)
    let ns = text as NSString
    let lines = text.components(separatedBy: "\n")
    var starts: [Int] = []
    var at = 0
    for line in lines {
        starts.append(at)
        at += line.utf16.count + 1
    }
    func inPasted(_ index: Int) -> Bool { pasted.contains { NSLocationInRange(starts[index], $0) } }
    var blocks: [CodeBlock] = []
    var index = 0
    while index < lines.count {
        let line = lines[index]
        guard inPasted(index) == false, line.hasPrefix("```"), let fence = MarkdownFence(line), fence.mark == "`", fence.indent == 0,
              let close = lines[(index + 1)...].indices.first(where: { inPasted($0) == false && fence.isClosed(by: lines[$0]) && lines[$0].hasPrefix("```") })
        else {
            index += 1
            continue
        }
        let word = fence.info.trimmingCharacters(in: .whitespaces)
        let ticks = line.prefix { $0 == "`" }.count
        let opening = NSRange(location: starts[index], length: line.utf16.count)
        let closing = NSRange(location: starts[close], length: lines[close].utf16.count)
        let bodyStart = close > index + 1 ? starts[index + 1] : NSMaxRange(opening)
        let bodyEnd = close > index + 1 ? starts[close] - 1 : bodyStart
        let body = NSRange(location: bodyStart, length: bodyEnd - bodyStart)
        // the word's place: after the fence and the blank space that may follow it
        let afterTicks = starts[index] + ticks
        let blanks = (line as NSString).substring(from: ticks).prefix { $0 == " " }.count
        let wordRange = NSRange(location: afterTicks + blanks, length: word.utf16.count)
        blocks.append(CodeBlock(
            range: NSRange(location: opening.location, length: NSMaxRange(closing) - opening.location), opening: opening, closing: closing,
            language: word.isEmpty ? nil : word, languageRange: word.isEmpty ? NSRange(location: NSMaxRange(opening), length: 0) : wordRange, body: body,
            code: close > index + 1 ? ns.substring(with: body) : ""
        ))
        index = close + 1
    }
    return blocks
}

/// When the caret has just typed the third backtick of a line that holds only those, what to put after the caret to make it a block: a line for the code and the
/// closing fence, and a line after them when the text ends there, so there is somewhere to go on; and how far the caret moves then, into the code's line. Nil when
/// the line is anything else.
public func openedCodeBlock(in text: String, caret: Int) -> (insert: String, caretMove: Int)? {
    let ns = text as NSString
    guard caret >= 3, caret <= ns.length, ns.substring(with: NSRange(location: caret - 3, length: 3)) == "```" else { return nil }
    // only the fence on its line, and not already the start of a block that is closed
    let line = ns.lineRange(for: NSRange(location: caret - 3, length: 0))
    guard line.location == caret - 3, ns.substring(with: line).trimmingCharacters(in: .newlines) == "```",
          codeBlocks(in: text).contains(where: { NSLocationInRange(caret - 3, $0.range) }) == false
    else { return nil }
    return ("\n\n```" + (caret == ns.length ? "\n" : ""), 1)
}

private let sampleFiles: [String: String] = [
    "javascript": "x.js", "typescript": "x.ts", "python": "x.py", "swift": "x.swift", "go": "x.go", "rust": "x.rs", "shell": "x.sh", "json": "x.json",
    "yaml": "x.yaml", "sql": "x.sql", "java": "x.java", "kotlin": "x.kt", "ruby": "x.rb", "c": "x.c", "cpp": "x.cpp", "diff": "x.diff",
]

/// A file name that has the icon of the language `info` names (what follows an opening fence), to draw it with the file icons of the app: that of a known language,
/// the fence's own word as an extension when it is not one, and a text file's for none.
public func codeLanguageFile(_ info: String?) -> String {
    guard let word = info.flatMap({ fenceInfo($0).language }) else { return "x.txt" }
    return codeLanguage(word).flatMap { sampleFiles[$0] } ?? "x.\(word)"
}

/// What a fence can name, for the person to pick: the word that goes after the fence (empty for a plain text), how it is called and a file name with its icon.
public func codeLanguageChoices(bundle: Bundle? = nil, locale: Locale = .current) -> [(fence: String, name: String, file: String)] {
    let named: [(String, String)] = [
        ("", Copy.composerPlainText(bundle: bundle, locale: locale)),
        ("javascript", "JavaScript"), ("typescript", "TypeScript"), ("python", "Python"), ("swift", "Swift"), ("go", "Go"), ("rust", "Rust"), ("bash", "Shell"),
        ("json", "JSON"), ("yaml", "YAML"), ("sql", "SQL"), ("java", "Java"), ("kotlin", "Kotlin"), ("ruby", "Ruby"), ("c", "C"), ("cpp", "C++"), ("diff", "Diff"),
    ]
    return named.map { ($0.0, $0.1, codeLanguageFile($0.0.isEmpty ? nil : $0.0)) }
}

// MARK: keeping the fences

/// Where the person can write in a block: from the start of its first line to the end of its last (the line breaks that join them to the fences are the
/// fences'); nil for a block with no line between them.
private func editable(_ block: CodeBlock) -> NSRange? {
    let start = NSMaxRange(block.opening) + 1
    let end = block.closing.location - 1
    return end >= start ? NSRange(location: start, length: end - start) : nil
}

/// Whether replacing `range` of `text` leaves every block of code with its fences: an edit is inside the lines of a block, or takes the whole block away, or is
/// outside it and not against it (a line break that joins a fence to a line before it, or what follows the closing fence on its own line, is part of it).
public func editKeepsCodeBlocks(_ range: NSRange, in text: String) -> Bool {
    for block in codeBlocks(in: text) {
        if range.location <= block.range.location, NSMaxRange(range) >= NSMaxRange(block.range) { continue }
        if let lines = editable(block), range.location >= lines.location, NSMaxRange(range) <= NSMaxRange(lines) { continue }
        // the break before the opening fence stays: an edit may end at the end of the line before it, and start after the closing fence's own
        let before = max(0, block.range.location - 1)
        let touches = range.length > 0
            ? range.location <= NSMaxRange(block.range) && NSMaxRange(range) > before
            : range.location > before && range.location <= NSMaxRange(block.range)
        if touches { return false }
    }
    return true
}

/// The block of code whose lines hold `range` (after its opening fence and no further than the start of its closing one), nil outside any block.
public func codeBlock(containing range: NSRange, in text: String) -> CodeBlock? {
    codeBlocks(in: text).first { range.location > NSMaxRange($0.opening) && NSMaxRange(range) <= $0.closing.location }
}

/// When `pasted` contains a run of backticks as long as `block`'s fences or longer, widens `block`'s fences beyond it and puts `pasted` in place of `selection`.
/// Returns nil when `block`'s existing fences already outlast every backtick run in `pasted`.
public func widenedCodeBlockPaste(
    _ pasted: String, over selection: NSRange, into block: CodeBlock, of text: String
) -> (range: NSRange, replacement: String, caret: Int)? {
    let needed = max(3, longestBacktickRun(in: pasted) + 1)
    let ns = text as NSString
    let openingTicks = ns.substring(with: block.opening).prefix { $0 == "`" }.count
    let closingTicks = ns.substring(with: block.closing).prefix { $0 == "`" }.count
    guard needed > openingTicks || needed > closingTicks else { return nil }
    let target = max(needed, openingTicks, closingTicks)
    let openingExtra = String(repeating: "`", count: target - openingTicks)
    let closingExtra = String(repeating: "`", count: target - closingTicks)
    let before = ns.substring(with: NSRange(location: block.range.location, length: selection.location - block.range.location))
    let afterStart = NSMaxRange(selection)
    let after = ns.substring(with: NSRange(location: afterStart, length: block.closing.location - afterStart))
    let replacement = openingExtra + before + pasted + after + closingExtra + ns.substring(with: block.closing)
    let caret = selection.location + (openingExtra as NSString).length + (pasted as NSString).length
    return (block.range, replacement, caret)
}

/// Where a caret that has moved from `old` to `new` is left: a fence line is not a place to be, so a caret that lands on one goes on past it, into the lines
/// of the block from the opening one and out of it after the closing one, and the other way when it was coming back.
public func caretOutsideFences(_ new: Int, from old: Int, in text: String) -> Int {
    let length = (text as NSString).length
    for block in codeBlocks(in: text) {
        let forward = new >= old
        if new >= block.range.location, new <= NSMaxRange(block.opening) {
            if forward { return editable(block).map(\.location) ?? min(NSMaxRange(block.range) + 1, length) }
            return block.range.location > 0 ? block.range.location - 1 : editable(block)?.location ?? new
        }
        if new >= block.closing.location, new <= NSMaxRange(block.closing) {
            if forward { return min(NSMaxRange(block.closing) + 1, length) }
            return editable(block).map(NSMaxRange) ?? max(0, block.range.location - 1)
        }
    }
    return new
}
