import Foundation

// A reply to a part of the conversation. The quote goes in the message as Markdown blockquote lines at its start, `> ...`, a blank line, then what the person wrote: the agent
// reads it as the quote it is, and the feed reads the same lines back to draw the quote inside the bubble. Nothing of the host or its protocol knows about it.

/// The longest quote a reply carries. A whole message is cut much shorter (`quoteWholeMessageLimit`); a selection goes whole up to this, cut with an ellipsis after it.
public let quoteLimit = 4000

/// The longest quote of a whole message (Reply on a message, as opposed to a selection): the agent has the rest in its context already.
public let quoteWholeMessageLimit = 600

/// The quote as it goes in a message: each line behind `> `, and a blank line after, so what follows is not part of the quote.
public func quotedMessage(_ quote: String, reply: String) -> String {
    let lines = quote.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").map { $0.isEmpty ? ">" : "> " + $0 }
    return lines.joined(separator: "\n") + "\n\n" + reply
}

/// The message a send makes of the person's text and the quote they are replying to. A text that invokes a command is sent as it is: the host reads a command only at the start
/// of a message, and the quote would take that place.
public func replyMessage(quote: String?, text: String, among commands: [ChatCommand]) -> String {
    guard let quote, quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false,
          invokedCommand(in: text, among: commands) == nil
    else { return text }
    return quotedMessage(cutQuote(quote), reply: text)
}

/// A message split into the quote it starts with (nil when it starts with none, or is only quote) and what follows it.
public func splitQuote(_ text: String) -> (quote: String?, rest: String) {
    let lines = text.components(separatedBy: "\n")
    var taken = 0
    while taken < lines.count, lines[taken].hasPrefix(">") { taken += 1 }
    guard taken > 0, taken < lines.count else { return (nil, text) }
    let quote = lines[..<taken].map { line -> String in
        let body = line.dropFirst()
        return body.hasPrefix(" ") ? String(body.dropFirst()) : String(body)
    }.joined(separator: "\n")
    let rest = lines[taken...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    // a message made only of `>` lines (a pasted email or log) is not a reply: it is shown as it is
    return rest.isEmpty ? (nil, text) : (quote, rest)
}

/// A quote longer than `quoteLimit`, cut at a word with an ellipsis.
public func cutQuote(_ quote: String, limit: Int = quoteLimit) -> String {
    let trimmed = quote.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.count > limit else { return trimmed }
    let head = String(trimmed.prefix(limit))
    return (head.lastIndex(where: { $0 == " " || $0 == "\n" }).map { String(head[..<$0]) } ?? head) + "…"
}

/// A whole message as the quote Reply makes of it: its start, cut at a word with an ellipsis when it is long.
public func quoteExcerpt(ofMessage text: String, limit: Int = quoteWholeMessageLimit) -> String { cutQuote(text, limit: limit) }
