import Foundation

/// What is inside a line: bold, italics, strikethrough, code and links are `AttributedString`'s own reading; before it, outside the code spans, reference links,
/// footnote marks, images (a link to open, never loaded: the address is the agent's), `<br>`, `<kbd>`, emoji by name and `$…$` formulas are put in what it reads.
struct MarkdownInline {
    private var references: [String: String] = [:]
    private var notes: [(id: String, text: String)] = []

    /// Takes the definitions (`[id]: https://…` and `[^id]: …`) out of the lines, wherever they are but in a fenced block.
    init(taking lines: inout [String]) {
        var fence: MarkdownFence?
        lines = lines.filter { line in
            if let open = fence {
                if open.isClosed(by: line) { fence = nil }
                return true
            }
            if let opened = MarkdownFence(line) {
                fence = opened
                return true
            }
            if let found = Self.noteDefinition.groups(of: line) {
                notes.append((found[1], found[2]))
                return false
            }
            if let found = Self.referenceDefinition.groups(of: line) {
                references[found[1].lowercased()] = found[2]
                return false
            }
            return true
        }
    }

    func footnotes() -> [MarkdownBlock] {
        notes.isEmpty ? [] : [.rule] + notes.enumerated().map { .footnote(number: $0.offset + 1, text($0.element.text)) }
    }

    func text(_ line: String) -> AttributedString {
        // a backslash at the end only says the line breaks here, which it does anyway
        let line = line.hasSuffix("\\") && line.hasSuffix("\\\\") == false ? String(line.dropLast()) : line
        var source = ""
        var from = line.startIndex
        for span in Self.codeSpan.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
            guard let range = Range(span.range, in: line) else { continue }
            source += prepared(String(line[from..<range.lowerBound])) + line[range]
            from = range.upperBound
        }
        source += prepared(String(line[from...]))
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var read = (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
        // a link to a file of the project cannot be opened: its name is drawn as the code it names
        for run in read.runs where run.link != nil && run.link?.scheme == nil {
            read[run.range].inlinePresentationIntent = (run.inlinePresentationIntent ?? []).union(.code)
        }
        while let start = read.characters.firstIndex(of: Self.keyStart) {
            read.characters.remove(at: start)
            guard let end = read.characters.firstIndex(of: Self.keyEnd), end >= start else { continue }
            read[start..<end][KeyboardAttribute.self] = true
            read.characters.remove(at: end)
        }
        return withWebLinks(read)
    }

    private func prepared(_ text: String) -> String {
        var text = text
        if text.contains("![") {
            text = Self.image.replacing(in: text) { found in
                let label = found[1].isEmpty ? "image" : found[1]
                guard let url = browserURL(found[2]), let host = url.host() else { return "🖼 \(label)" }
                return "[🖼 \(label) · \(host)](\(found[2]))"
            }
        }
        if text.contains("[") {
            text = Self.noteMark.replacing(in: text) { found in
                notes.firstIndex { $0.id == found[1] }.map { superscript(String($0 + 1)) } ?? found[0]
            }
            text = Self.referenceLink.replacing(in: text) { found in
                references[(found[2].isEmpty ? found[1] : found[2]).lowercased()].map { "[\(found[1])](\($0))" } ?? found[0]
            }
        }
        if text.contains("<") {
            text = Self.lineBreak.replacing(in: text) { _ in "\n" }
            text = Self.key.replacing(in: text) { "\(Self.keyStart)\($0[1])\(Self.keyEnd)" }
        }
        if text.contains(":") { text = Self.emojiName.replacing(in: text) { Self.emoji[$0[1]] ?? $0[0] } }
        if text.contains("$") {
            text = Self.formula.replacing(in: text) { found in
                // what the formula came to is words, not marks
                mathText(found[1]).map { "*_`[".contains($0) ? "\\\($0)" : String($0) }.joined()
            }
        }
        return text
    }

    private static let keyStart: Character = "\u{E000}"
    private static let keyEnd: Character = "\u{E001}"
    private static let codeSpan = pattern("(`+)(?:(?!\\1).)+\\1")
    private static let noteDefinition = pattern("^ {0,3}\\[\\^([^\\]]+)\\]:\\s*(.+)$")
    private static let referenceDefinition = pattern("^ {0,3}\\[([^\\]^][^\\]]*)\\]:\\s*<?(https?://[^\\s>]+)>?(?:\\s+.*)?$")
    private static let image = pattern("!\\[([^\\]]*)\\]\\(([^)\\s]+)[^)]*\\)")
    private static let noteMark = pattern("\\[\\^([^\\]]+)\\]")
    private static let referenceLink = pattern("\\[([^\\]]+)\\]\\[([^\\]]*)\\]")
    private static let lineBreak = pattern("<br\\s*/?>")
    private static let key = pattern("<kbd>(.*?)</kbd>")
    private static let emojiName = pattern(":([a-z0-9_+-]+):")
    // only what is surely a formula (a command, a power or a braced index), so a price or a `$HOME` stays as written
    private static let formula = pattern("(?<![\\\\$\\w])\\$(?![\\s$])([^$\\n]*?(?:\\\\[a-zA-Z]+|\\^|_\\{)[^$\\n]*?)(?<![\\s\\\\])\\$(?![\\w])")

    // the names agents and GitHub use most; any other stays as written
    private static let emoji = [
        "+1": "👍", "-1": "👎", "thumbsup": "👍", "thumbsdown": "👎", "smile": "😄", "slightly_smiling_face": "🙂", "wink": "😉", "joy": "😂", "thinking": "🤔", "eyes": "👀",
        "tada": "🎉", "rocket": "🚀", "fire": "🔥", "sparkles": "✨", "star": "⭐", "zap": "⚡", "boom": "💥", "100": "💯", "clap": "👏", "pray": "🙏", "muscle": "💪",
        "white_check_mark": "✅", "heavy_check_mark": "✔️", "x": "❌", "warning": "⚠️", "no_entry": "⛔", "question": "❓", "exclamation": "❗", "bulb": "💡", "memo": "📝",
        "bug": "🐛", "wrench": "🔧", "hammer": "🔨", "gear": "⚙️", "package": "📦", "lock": "🔒", "key": "🔑", "mag": "🔍", "link": "🔗", "pushpin": "📌", "book": "📖",
        "hourglass": "⏳", "clock": "🕒", "calendar": "📅", "chart_with_upwards_trend": "📈", "construction": "🚧", "rotating_light": "🚨", "recycle": "♻️", "art": "🎨",
        "heart": "❤️", "wave": "👋", "point_right": "👉", "arrow_right": "➡️", "red_circle": "🔴", "green_circle": "🟢", "yellow_circle": "🟡", "robot": "🤖",
    ]
}

private func pattern(_ source: String) -> NSRegularExpression {
    // the patterns are the ones written above: one that does not compile is a bug the first test finds
    try! NSRegularExpression(pattern: source)
}

private extension NSRegularExpression {
    /// The whole match and its groups, nil when the text does not match.
    func groups(of text: String) -> [String]? {
        firstMatch(in: text, range: NSRange(text.startIndex..., in: text)).map { Self.groups($0, in: text) }
    }

    func replacing(in text: String, with replacement: ([String]) -> String) -> String {
        var out = text
        for match in matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: out) else { continue }
            out.replaceSubrange(range, with: replacement(Self.groups(match, in: text)))
        }
        return out
    }

    private static func groups(_ match: NSTextCheckingResult, in text: String) -> [String] {
        (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }
}
