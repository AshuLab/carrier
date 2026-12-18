import Foundation

// Where a quote came from. The message carries only the quote's words, so the source is found by looking for them: in the rows before the reply, nearest first, and then in the
// text the row draws. The words are compared as the eye reads them (Markdown marks, bullets and the kind of white space left out), so what was selected on the screen is found in the
// Markdown the agent wrote and in the text the view drew.

/// A quote to light up in a row: the words and a token that tells one click from the next, so the same quote clicked again lights up again.
public struct QuoteFlash: Equatable, Sendable {
    public let quote: String
    public let token = UUID()

    public init(quote: String) { self.quote = quote }
}

/// `text` as it is compared: only its letters and digits, so what the view draws around the words (bullets and their tabs, the arrow after a tag, the kinds of white space and
/// line break, punctuation) does not matter; and where each unit of the result was in `text` (UTF-16).
func quoteKey(_ text: String) -> (key: String, offsets: [Int]) {
    let ns = text as NSString
    var units: [unichar] = []
    var offsets: [Int] = []
    for index in 0..<ns.length {
        let unit = ns.character(at: index)
        // (not the character sets: they take marks in, such as the selector that turns an arrow into text)
        guard let scalar = UnicodeScalar(unit), scalar.properties.isAlphabetic || scalar.properties.numericType == .decimal else { continue }
        units.append(unit)
        offsets.append(index)
    }
    return (String(utf16CodeUnits: units, count: units.count), offsets)
}

/// Where `quote` is in `text`, in UTF-16 units of `text`; nil when it is not. A quote cut with an ellipsis (a whole message) is found by its start. A long quote that does not
/// match whole (the view draws a word or two its source does not) is found from its start to its end, each by a stretch of its words.
public func findQuote(_ quote: String, in text: String) -> NSRange? {
    var words = quote.trimmingCharacters(in: .whitespacesAndNewlines)
    var cut = false
    if words.hasSuffix("…") {
        words.removeLast()
        cut = true
    }
    let wanted = quoteKey(words).key
    let held = quoteKey(text)
    guard wanted.isEmpty == false, held.key.isEmpty == false else { return nil }
    let ns = held.key as NSString
    var found = firstWholeMatch(of: wanted, in: ns, offsets: held.offsets)
    if found.location == NSNotFound, wanted.count > 80 {
        let head = ns.range(of: String(wanted.prefix(40)))
        if head.location != NSNotFound {
            let after = NSRange(location: head.location, length: ns.length - head.location)
            let tail = cut ? NSRange(location: NSNotFound, length: 0) : ns.range(of: String(wanted.suffix(40)), options: [], range: after)
            found = tail.location == NSNotFound
                ? NSRange(location: head.location, length: min(ns.length - head.location, wanted.count))
                : NSRange(location: head.location, length: NSMaxRange(tail) - head.location)
        }
    }
    guard found.location != NSNotFound, found.length > 0 else { return nil }
    let start = held.offsets[found.location]
    let end = held.offsets[found.location + found.length - 1] + 1
    return NSRange(location: start, length: end - start)
}

/// The first place `wanted` is in the key `ns`. A short quote is a whole word or more ("use" is not in "because", but is in "we use it" after it); a long one may start or end inside
/// a word, as a selection does. `offsets` say where each unit of the key was in the text: units that were side by side there are in the same word.
private func firstWholeMatch(of wanted: String, in ns: NSString, offsets: [Int]) -> NSRange {
    var from = 0
    while from < ns.length {
        let found = ns.range(of: wanted, options: [], range: NSRange(location: from, length: ns.length - from))
        guard found.location != NSNotFound else { break }
        if wanted.count >= 12 { return found }
        let after = found.location + found.length
        let inside = found.location > 0 && offsets[found.location - 1] == offsets[found.location] - 1
        let outside = after < offsets.count && offsets[after] == offsets[after - 1] + 1
        if inside == false, outside == false { return found }
        from = found.location + 1
    }
    return NSRange(location: NSNotFound, length: 0)
}

/// A message's Markdown as it reads on the screen: the marks of a line (heading, bullet, number, quote) and of its words (bold, code, links) taken out.
public func plainForQuote(_ markdown: String) -> String {
    let lines = markdown.components(separatedBy: "\n").map { line -> String in
        line.replacingOccurrences(of: #"^\s{0,3}(#{1,6}\s+|[-*+]\s+|\d+[.)]\s+|>\s?)"#, with: "", options: .regularExpression)
    }.joined(separator: "\n")
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: lines, options: options)).map { String($0.characters) } ?? lines
}

/// The id of the row a quote was taken from: the nearest row before `rowId` whose words hold it; nil when none does (the quote is of another session, or of older messages not read).
public func quoteSource(of quote: String, before rowId: String, in rows: [FeedRow]) -> String? {
    guard let index = rows.firstIndex(where: { $0.id == rowId }) else { return nil }
    for row in rows[..<index].reversed() {
        let words: String
        switch row {
        case .agent(_, let text, false): words = plainForQuote(text)
        case .user(_, let text): words = plainForQuote(splitQuote(text).rest)
        case .handedBack(_, let back): words = plainForQuote(back.answer)
        default: continue
        }
        if findQuote(quote, in: words) != nil { return row.id }
    }
    return nil
}
