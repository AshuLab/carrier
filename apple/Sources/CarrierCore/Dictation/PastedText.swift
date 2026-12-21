import Foundation

// A text pasted into the message box that is too long to keep in it: it is a card with what it holds, in the text where it was pasted, and it is in the
// message as a fenced block marked `pasted` in that same place, which the box and the conversation read back to show the card again.

/// A paste with more characters than this is not typed into the box.
public let pastedTextThreshold = 2000

/// What a paste's card says of it, worked out once per text: the stats line and the number of lines, so a long paste is not split again at each draw.
public struct PasteSummary: Equatable {
    public let stats: String
    public let lines: Int

    public init(_ text: String, bundle: Bundle? = nil, locale: Locale = .current) {
        let chars = text.utf16.count
        lines = text.split(separator: "\n", omittingEmptySubsequences: false).count
        stats = Copy.dictationPasteStats(chars: chars, lines: lines, tokens: tokenCount((chars + 3) / 4, bundle: bundle, locale: locale), bundle: bundle, locale: locale)
    }
}

/// The longest consecutive run of backticks in `text`.
public func longestBacktickRun(in text: String) -> Int {
    var run = 0, longest = 0
    for character in text {
        run = character == "`" ? run + 1 : 0
        longest = max(longest, run)
    }
    return longest
}

/// One pasted text as the fenced block marked `pasted` it goes as, whose fence is longer than any run of backticks inside it.
public func pastedBlock(_ pasted: String) -> String {
    let fence = String(repeating: "`", count: max(3, longestBacktickRun(in: pasted) + 1))
    return fence + "pasted\n" + pasted.trimmingCharacters(in: .newlines) + "\n" + fence
}

/// A pasted text in a text: its block, fences included, and what it holds.
public struct PastedBlock: Equatable {
    /// In UTF-16 units of the text, from the first fence to the end of the last one.
    public let range: NSRange
    public let text: String
}

/// The blocks marked `pasted` of a text that are closed, in order: a fence of three backticks or more alone on its line with `pasted` after it, and the same fence after.
public func pastedBlocks(in text: String) -> [PastedBlock] {
    guard text.contains("pasted") else { return [] }
    let lines = text.components(separatedBy: "\n")
    // where each line starts, in UTF-16 units
    var starts: [Int] = []
    var at = 0
    for line in lines {
        starts.append(at)
        at += line.utf16.count + 1
    }
    var blocks: [PastedBlock] = []
    var index = 0
    while index < lines.count {
        let line = lines[index]
        let ticks = line.prefix { $0 == "`" }
        guard ticks.count >= 3, line.dropFirst(ticks.count) == "pasted", let close = lines[(index + 1)...].firstIndex(where: { $0 == String(ticks) }) else {
            index += 1
            continue
        }
        let end = starts[close] + lines[close].utf16.count
        blocks.append(PastedBlock(range: NSRange(location: starts[index], length: end - starts[index]), text: lines[(index + 1)..<close].joined(separator: "\n")))
        index = close + 1
    }
    return blocks
}

/// A piece of a message in the order it was written: what was typed, or a text that was pasted.
public enum MessagePart: Equatable {
    case typed(String)
    case pasted(String)
    /// A fenced block of code and the word after its fence, if any.
    case code(language: String?, String)
}

/// The message as its pieces in order, the typed ones with the blank space at their ends taken off and none that is empty.
public func messageParts(_ text: String) -> [MessagePart] {
    let ns = text as NSString
    var parts: [MessagePart] = []
    var from = 0
    func typed(_ range: NSRange) {
        let words = ns.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
        if words.isEmpty == false { parts.append(.typed(words)) }
    }
    let found = (pastedBlocks(in: text).map { (range: $0.range, part: MessagePart.pasted($0.text)) }
        + codeBlocks(in: text).map { (range: $0.range, part: MessagePart.code(language: $0.language, $0.code)) }).sorted { $0.range.location < $1.range.location }
    for block in found where block.range.location >= from {
        typed(NSRange(location: from, length: block.range.location - from))
        parts.append(block.part)
        from = NSMaxRange(block.range)
    }
    typed(NSRange(location: from, length: ns.length - from))
    return parts
}
/// The message as the person wrote it and the texts pasted into it; the text itself when it has no fenced block marked `pasted` that is closed.
public func splitPastes(_ text: String) -> (text: String, pastes: [String]) {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    var kept: [Substring] = []
    var pastes: [String] = []
    var index = 0
    while index < lines.count {
        let line = lines[index]
        index += 1
        let ticks = line.prefix { $0 == "`" }
        guard ticks.count >= 3, line.dropFirst(ticks.count) == "pasted",
              let close = lines[index...].firstIndex(where: { $0 == ticks })
        else {
            kept.append(line)
            continue
        }
        pastes.append(lines[index..<close].joined(separator: "\n"))
        index = close + 1
    }
    guard pastes.isEmpty == false else { return (text, []) }
    return (kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines), pastes)
}

/// A message as a line or two says it (the queued one, a notice): what was typed, then a few words for each pasted text.
public func messagePreview(_ text: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    // a reply starts with the lines of its quote: what the person wrote is what says what the message is
    let replied = splitQuote(text)
    if replied.quote != nil, replied.rest.isEmpty == false { return messagePreview(replied.rest, bundle: bundle, locale: locale) }
    let split = splitPastes(text)
    guard split.pastes.isEmpty == false else { return text }
    let notes = split.pastes.map { pasted -> String in
        let lines = pasted.split(separator: "\n", omittingEmptySubsequences: false).count
        return Copy.dictationPastePreview(lines: lines, bundle: bundle, locale: locale)
    }
    return ((split.text.isEmpty ? [] : [split.text]) + notes).joined(separator: "\n")
}
