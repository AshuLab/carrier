import Foundation

/// Cuts an answer that is still being written into sentences to say aloud, each given once.
public struct SpokenText {
    private var taken = 0

    public init() {}

    /// The sentences that are complete in `text` and were not given yet; with `done`, also what is left without a full stop.
    public mutating func take(_ text: String, done: Bool) -> [String] {
        let all = Array(text)
        guard taken < all.count else { return [] }
        var sentences: [String] = []
        var start = taken
        for index in taken..<all.count {
            let last = index == all.count - 1
            let ends = all[index].isNewline || (".!?…:".contains(all[index]) && last == false && all[index + 1].isWhitespace)
            guard ends || (last && done) else { continue }
            let raw = String(all[start...index])
            // a code block is one piece: it is not cut until it closes
            guard (last && done) || raw.components(separatedBy: "```").count % 2 == 1 else { continue }
            let words = Self.plain(raw)
            if words.contains(where: \.isLetter) || words.contains(where: \.isNumber) { sentences.append(words) }
            start = index + 1
        }
        taken = start
        return sentences
    }

    /// Markdown as a person would read it aloud: no code blocks, no marks, a link by its words.
    static func plain(_ text: String) -> String {
        var words = text
        for (pattern, with) in [
            ("(?s)```.*?(```|$)", " "), (#"!?\[([^\]]*)\]\([^)]*\)"#, "$1"), (#"https?://\S+"#, " "), (#"(?m)^\s*(#{1,6}|[-*+>]|\|)\s+"#, ""), ("[*`|]|__", ""), (#"\s+"#, " "),
        ] { words = words.replacingOccurrences(of: pattern, with: with, options: .regularExpression) }
        return words.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Whether what was heard is only an order to stop the agent; anything longer is a message.
public func isStopOrder(_ heard: String) -> Bool {
    stopOrders.contains(plainWords(heard).joined(separator: " "))
}

private let stopOrders = Set([
    "para", "para para", "stop", "basta", "frena", "cancela", "cancelar", "detente", "cancel", "arrête", "arrête toi", "annule", "stopp", "halt", "hör auf", "abbrechen",
    "ferma", "fermati", "annulla", "pare", "parar", "chega", "стоп", "стой", "хватит", "отмена",
].map { plainWords($0).joined(separator: " ") })
