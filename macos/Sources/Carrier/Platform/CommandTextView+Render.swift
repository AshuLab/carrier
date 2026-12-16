import AppKit
import CarrierCore

extension CommandTextView {
    /// The text with each pasted block as a card, and as a pill each reference and each command written whole and followed by a space.
    @MainActor func render(_ text: String, commands: [ChatCommand]) -> NSAttributedString {
        let ns = text as NSString
        let out = NSMutableAttributedString()
        // what is typed: its commands and references are pills
        func typed(_ range: NSRange) {
            let part = ns.substring(with: range)
            let words = part as NSString
            var spans: [(range: NSRange, attachment: @MainActor () -> PillAttachment)] = commandSpans(in: part, among: commands).map { span in (span.range, { PillAttachment(span.command) }) }
            for span in referenceSpans(in: part, among: pills.map(\.reference)) {
                guard let pill = pills.last(where: { $0.reference.token == span.reference.token }) else { continue }
                spans.append((span.range, { PillAttachment(pill) }))
            }
            for span in tokenSpans(in: part, tokens: chips) { spans.append((span.range, { PillAttachment(chip: span.token) })) }
            var from = 0
            for span in spans.sorted(by: { $0.range.location < $1.range.location }) where span.range.location >= from {
                out.append(NSAttributedString(string: words.substring(with: NSRange(location: from, length: span.range.location - from))))
                out.append(NSAttributedString(attachment: span.attachment()))
                from = NSMaxRange(span.range)
            }
            out.append(NSAttributedString(string: words.substring(from: from)))
        }
        enum Block {
            case pasted(PastedBlock)
            case code(CodeBlock)

            var range: NSRange {
                switch self {
                case .pasted(let block): block.range
                case .code(let block): block.range
                }
            }
        }
        let blocks = (pastedBlocks(in: text).map(Block.pasted) + codeBlocks(in: text).map(Block.code))
            .sorted { $0.range.location < $1.range.location }
        var from = 0
        for block in blocks where block.range.location >= from {
            typed(NSRange(location: from, length: block.range.location - from))
            switch block {
            case .pasted(let pasted):
                out.append(NSAttributedString(attachment: PasteAttachment(block: ns.substring(with: pasted.range), pasted: pasted.text)))
            case .code(let code):
                out.append(NSAttributedString(string: ns.substring(with: code.range)))
            }
            from = NSMaxRange(block.range)
        }
        typed(NSRange(location: from, length: ns.length - from))
        out.addAttributes(Self.attributes, range: NSRange(location: 0, length: out.length))
        styleCards(in: out)
        return out
    }
}
