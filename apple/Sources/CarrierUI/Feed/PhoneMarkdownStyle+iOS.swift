#if os(iOS) // iOS only: the text of a message as UIKit draws it; the Mac's own is `MarkdownStyle` of the app, which is AppKit
import CarrierCore
import UIKit

extension NSAttributedString.Key {
    /// A run drawn on a rounded box of this color: inline code, a link.
    static let chipFill = NSAttributedString.Key("carrier.chipFill")
    /// The box's edge, for a key of the keyboard.
    static let chipStroke = NSAttributedString.Key("carrier.chipStroke")
    /// Drawn and not written by the agent (an icon, the air of a box): a copy leaves it out.
    static let ornament = NSAttributedString.Key("carrier.ornament")
    /// Which chip a run belongs to (its air, its words, its arrow): one chip is one box on each line, whatever fonts it holds.
    static let chipBox = NSAttributedString.Key("carrier.chipBox")
}

/// What an agent's text is drawn with: the same values give the same text, so it is made once and kept (`PhoneMarkdownMemory`).
public struct PhoneMarkdownStyle: Hashable, Sendable {
    /// The size of a message's text, already scaled by the phone's text size; every other size keeps its proportion to it at 13.
    public var size: CGFloat
    /// The accent as numbers, for the inks of code and links.
    public var accent: RGBA
    public var dark: Bool
    /// The whole text quieter: a quote, a note under a report.
    public var dim = false

    /// The room between lines, as the person chose it in Settings.
    public var spacing: ChatLineSpacing

    public init(size: CGFloat, accent: RGBA, dark: Bool, dim: Bool = false, spacing: ChatLineSpacing = .normal) {
        (self.size, self.accent, self.dark, self.dim, self.spacing) = (size, accent, dark, dim, spacing)
    }

    private static let leaves = "\u{202F}\u{2197}\u{FE0E}"
    var lineSpacing: CGFloat { spacing.extra(forSize: size) }
    private var color: UIColor { dim ? .secondaryLabel : .label }
    private func points(_ atThirteen: CGFloat) -> CGFloat { size * atThirteen / 13 }
    /// How far each level of a list is from the one before it.
    public var step: CGFloat { points(18) }

    private var accentColor: UIColor { UIColor(red: accent.red, green: accent.green, blue: accent.blue, alpha: 1) }

    /// The colors of code and links, kept low on purpose: a message full of names and links is a lot of colour, so the tint is faint and the text only a little lighter than the accent.
    var ink: UIColor {
        let edge: Double = dark ? 1 : 0
        func blend(_ value: Double) -> Double { value * 0.88 + edge * 0.12 }
        return UIColor(red: blend(accent.red), green: blend(accent.green), blue: blend(accent.blue), alpha: 1)
    }

    var tint: UIColor { accentColor.withAlphaComponent(dark ? 0.15 : 0.10) }

    private func font(_ points: CGFloat, mono: Bool = false, weight: UIFont.Weight = .regular, bold: Bool = false, italic: Bool = false) -> UIFont {
        let base = UIFont.chat(points, mono: mono, weight: bold ? .semibold : weight)
        var traits: UIFontDescriptor.SymbolicTraits = []
        if italic { traits.insert(.traitItalic) }
        guard italic, let descriptor = base.fontDescriptor.withSymbolicTraits(traits) else { return base }
        return UIFont(descriptor: descriptor, size: points)
    }

    /// Bold, italics, struck, code, keys and links. Code and links sit on a box of the accent, with a little air at both ends. A file's name is text, not a link.
    public func inline(_ text: AttributedString, points: CGFloat? = nil, weight: UIFont.Weight = .regular, color: UIColor? = nil) -> NSMutableAttributedString {
        let points = points ?? size
        let out = NSMutableAttributedString()
        var chips = 0
        for run in text.runs {
            // a line break inside a paragraph keeps the paragraph's indentation
            var piece = String(text[run.range].characters).replacingOccurrences(of: "\n", with: "\u{2028}")
            let intent = run.inlinePresentationIntent ?? []
            let key = run[KeyboardAttribute.self] == true
            let code = key || intent.contains(.code)
            // what sits on a box is a size down, so it has room inside it and does not stand out of its sentence
            let boxed = code || run.link != nil
            let font = font(boxed ? points * 12 / 13 : points, mono: code, weight: weight, bold: intent.contains(.stronglyEmphasized), italic: intent.contains(.emphasized))
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color ?? self.color]
            if intent.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            if let link = run.link {
                // an arrow says it leaves the app
                piece += Self.leaves
                attributes[.link] = link
                attributes[.foregroundColor] = ink
                attributes[.chipFill] = tint
            } else if key {
                let edge: UIColor = dark ? .white : .black
                attributes[.chipFill] = edge.withAlphaComponent(0.07)
                attributes[.chipStroke] = edge.withAlphaComponent(0.28)
            } else if code {
                attributes[.foregroundColor] = ink
                attributes[.chipFill] = tint
            }
            guard attributes[.chipFill] != nil else {
                out.append(NSAttributedString(string: piece, attributes: attributes))
                continue
            }
            // the air at both ends of a box, in the text's font: in the code's, where every character is as wide, it is a whole letter
            chips += 1
            attributes[.chipBox] = chips
            var pad = attributes
            pad[.font] = UIFont.chat(points * 0.8)
            pad[.ornament] = true
            let air = NSAttributedString(string: "\u{00A0}", attributes: pad)
            out.append(air)
            out.append(NSAttributedString(string: piece, attributes: attributes))
            if run.link != nil {
                let arrow = Self.leaves.utf16.count
                out.addAttribute(.ornament, value: true, range: NSRange(location: out.length - arrow, length: arrow))
            }
            out.append(air)
        }
        return out
    }

    /// The blocks that are paragraphs of one text, so a drag selects across them.
    public func paragraphs(_ blocks: [MarkdownBlock]) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for (index, block) in blocks.enumerated() {
            let paragraph: NSMutableAttributedString
            let style: NSMutableParagraphStyle
            switch block {
            case .line(let text):
                (paragraph, style) = (inline(text), spaced())
            case .heading(let level, let text):
                paragraph = inline(text, points: points(level == 1 ? 19 : level == 2 ? 16 : 13.5), weight: .semibold)
                style = spaced()
                style.paragraphSpacingBefore = points(level == 1 ? 12 : level == 2 ? 10 : 7)
                style.paragraphSpacing = points(level == 1 ? 6 : level == 2 ? 4 : 2)
            case .bullet(let level, let text):
                (paragraph, style) = item(marker(level == 0 ? "•" : level == 1 ? "◦" : "▪"), inline(text), level: level)
            case .numbered(let level, let number, let text):
                (paragraph, style) = item(marker("\(number)."), inline(text), level: level)
            case .task(let level, let done, let text):
                (paragraph, style) = item(taskBox(done: done), inline(text, color: done ? .secondaryLabel : nil), level: level)
            case .footnote(let number, let text):
                paragraph = inline(AttributedString("\(number). ") + text, points: points(11.5), color: .secondaryLabel)
                style = spaced()
            case .gap:
                // a heading has its own room around it
                let beside = [index > 0 ? blocks[index - 1] : nil, index + 1 < blocks.count ? blocks[index + 1] : nil]
                if beside.contains(where: { if case .heading? = $0 { true } else { false } }) { continue }
                // an empty line a little shorter than a text one
                (paragraph, style) = (NSMutableAttributedString(string: " ", attributes: [.font: UIFont.chat(points(6))]), spaced())
            default:
                continue
            }
            if out.length > 0 {
                // the break belongs to the paragraph before it
                let kept = out.attributes(at: out.length - 1, effectiveRange: nil).filter { $0.key == .font || $0.key == .paragraphStyle }
                out.append(NSAttributedString(string: "\n", attributes: kept))
            }
            paragraph.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: paragraph.length))
            out.append(paragraph)
        }
        return out
    }

    private func spaced() -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        return style
    }

    private func marker(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: UIFont.chat(size), .foregroundColor: UIColor.secondaryLabel])
    }

    /// The box of a task, empty or ticked: the system's own squares, in the accent when done.
    private func taskBox(done: Bool) -> NSAttributedString {
        let configuration = UIImage.SymbolConfiguration(pointSize: size, weight: .regular)
        let tint = done ? accentColor : UIColor.secondaryLabel
        let image = UIImage(systemName: done ? "checkmark.square.fill" : "square", withConfiguration: configuration)?.withTintColor(tint, renderingMode: .alwaysOriginal)
        let attachment = NSTextAttachment()
        attachment.image = image
        let side = image?.size ?? CGSize(width: size, height: size)
        attachment.bounds = CGRect(x: 0, y: -size * 0.17, width: side.width, height: side.height)
        return NSAttributedString(string: "\u{FFFC}", attributes: [.attachment: attachment, .ornament: true])
    }

    /// A marker, and the text hanging after it: a line that wraps starts under the text, not under the marker.
    private func item(_ marker: NSAttributedString, _ text: NSAttributedString, level: Int) -> (NSMutableAttributedString, NSMutableParagraphStyle) {
        let paragraph = NSMutableAttributedString(attributedString: marker)
        paragraph.append(NSAttributedString(string: "\t", attributes: [.font: UIFont.chat(size)]))
        paragraph.append(text)
        let indent = CGFloat(level) * step
        let hang = max(step, ceil(marker.size().width) + points(6))
        let style = spaced()
        style.firstLineHeadIndent = indent
        style.headIndent = indent + hang
        style.tabStops = [NSTextTab(textAlignment: .left, location: indent + hang)]
        return (paragraph, style)
    }
}

/// What a message is drawn as: the stretches of text that run together (so a drag selects across them) and the blocks that are views of their own between them.
public indirect enum PhoneMarkdownSegment: @unchecked Sendable {
    case text(NSAttributedString)
    /// A code block, a diagram, a table, a formula or a rule: drawn by a view of its own.
    case block(MarkdownBlock)
    case quote([PhoneMarkdownSegment])
    case alert(MarkdownAlert, [PhoneMarkdownSegment])
    /// `<details>`: its summary (empty when it has none) and what shows when it is opened.
    case details(summary: NSAttributedString, [PhoneMarkdownSegment])
}

extension PhoneMarkdownStyle {
    /// The segments of `blocks`: lines, headings, lists and footnotes join in one text; code, tables, formulas and rules each stand alone, and a quote, an alert or details hold the segments of what is inside them.
    public func segments(of blocks: [MarkdownBlock]) -> [PhoneMarkdownSegment] {
        var made: [PhoneMarkdownSegment] = []
        var run: [MarkdownBlock] = []
        func close() {
            // a gap at either end of a text is room the views around it already leave
            while run.first == .gap { run.removeFirst() }
            while run.last == .gap { run.removeLast() }
            if run.isEmpty == false { made.append(.text(paragraphs(run))) }
            run = []
        }
        var quieter = self
        quieter.dim = true
        for block in blocks {
            switch block {
            case .line, .heading, .bullet, .task, .numbered, .footnote, .gap:
                run.append(block)
            case .quote(let inside):
                close()
                made.append(.quote(quieter.segments(of: inside)))
            case .alert(let alert, let inside):
                close()
                made.append(.alert(alert, segments(of: inside)))
            case .details(let summary, let inside):
                close()
                made.append(.details(summary: inline(summary, weight: .medium), segments(of: inside)))
            default:
                close()
                made.append(.block(block))
            }
        }
        close()
        return made
    }
}

/// The segments of the messages that were read, by their text and how they are drawn: a message that comes back on screen is not parsed or styled again. What is being written changes on every update, so it is made each time.
/// When full, half goes (the oldest asked first).
public final class PhoneMarkdownMemory: @unchecked Sendable {
    public static let shared = PhoneMarkdownMemory(capacity: 256)

    private struct Key: Hashable {
        let text: String
        let style: PhoneMarkdownStyle
    }

    private let capacity: Int
    private let lock = NSLock()
    private var made: [Key: (segments: [PhoneMarkdownSegment], used: Int)] = [:]
    private var tick = 0
    /// How many messages were made, for the tests.
    public private(set) var makes = 0

    public init(capacity: Int) { self.capacity = max(2, capacity) }

    public func segments(of text: String, ended: Bool, style: PhoneMarkdownStyle) -> [PhoneMarkdownSegment] {
        guard ended else { return style.segments(of: markdownBlocks(text)) }
        let key = Key(text: text, style: style)
        lock.lock()
        tick += 1
        if let known = made[key] {
            made[key]?.used = tick
            lock.unlock()
            return known.segments
        }
        lock.unlock()
        // made outside the lock: two views that ask for the same new text at once make it twice, and the second keeps the same result
        let fresh = style.segments(of: MarkdownMemory.shared.blocks(of: text, ended: true))
        lock.lock()
        defer { lock.unlock() }
        makes += 1
        tick += 1
        made[key] = (fresh, tick)
        if made.count > capacity {
            let keep = made.sorted { $0.value.used > $1.value.used }.prefix(capacity / 2)
            made = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        return fresh
    }
}
#endif
