import Foundation

/// A piece of code inside a line a person wrote, between backticks.
public struct CodeSpan: Equatable, Sendable {
    /// All of it, the backticks included.
    public let range: NSRange
    /// What is between the backticks.
    public let inner: NSRange
}

private let codeSpanPattern = try! NSRegularExpression(pattern: "(`+)(?:(?!\\1).)+\\1")

/// The code spans of `text`, in order: a run of backticks, what is inside and the same run again, in one line (so `` `a` `` and ``` ``a`b`` ```, not a lone backtick).
/// The same reading as the agent's messages have, so a message looks the same where it is written, where it is sent and where it is answered.
public func codeSpans(in text: String) -> [CodeSpan] {
    guard text.contains("`") else { return [] }
    let ns = text as NSString
    return codeSpanPattern.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match in
        var ticks = 0
        while ticks < match.range.length, ns.character(at: match.range.location + ticks) == 0x60 { ticks += 1 }
        return CodeSpan(range: match.range, inner: NSRange(location: match.range.location + ticks, length: match.range.length - 2 * ticks))
    }
}
