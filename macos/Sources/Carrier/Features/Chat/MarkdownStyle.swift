import AppKit
import CarrierCore
import CarrierUI

/// The text of a message with its looks on: what is inside a line, and the paragraphs that headings, lists and footnotes are.
@MainActor struct MarkdownStyle {
    /// The chat's text size; every other size here keeps its proportion to it at the default 13.
    let size: CGFloat
    let lineSpacing: CGFloat
    let accent: NSColor
    let dark: Bool
    /// The whole text quieter: a quote, a note under a report.
    var dim = false
    var fileIcons = FileIconSet.defaultSet
    /// The names of the session's files that the host has; with none, nothing is a link.
    var links: FileLinks?
    /// The host the session lives on: a path outside the session's folder is a link only on This Mac, which can show it in Finder.
    var host = ServerChoice.thisMacID

    private static let leaves = "\u{202F}\u{2197}\u{FE0E}"
    private var color: NSColor { dim ? .secondaryLabelColor : .labelColor }
    private func points(_ atThirteen: CGFloat) -> CGFloat { size * atThirteen / 13 }
    /// How far each level of a list is from the one before it.
    var step: CGFloat { points(18) }

    /// The colours of code and links, kept low on purpose: a message full of names and links is a lot of colour, so the tint is faint and the text only a little
    /// lighter than the accent. The message box and a sent message draw their code with them too.
    static func ink(accent: NSColor, dark: Bool) -> NSColor { accent.usingColorSpace(.sRGB)?.blended(withFraction: 0.12, of: dark ? .white : .black) ?? accent }
    static func tint(accent: NSColor, dark: Bool) -> NSColor { accent.withAlphaComponent(dark ? 0.15 : 0.10) }

    /// Bold, italics, struck, code, keys and links. Code and links sit on a box of the accent, with a little air at both ends.
    /// With `files`, a file the text names has its type's icon before it.
    func inline(_ text: AttributedString, points: CGFloat? = nil, weight: NSFont.Weight = .regular, color: NSColor? = nil, files: Bool = true) -> NSMutableAttributedString {
        let points = points ?? size
        let (ink, tint) = (Self.ink(accent: accent, dark: dark), Self.tint(accent: accent, dark: dark))
        let out = NSMutableAttributedString()
        for run in text.runs {
            // a line break inside a paragraph keeps the paragraph's indentation
            var piece = String(text[run.range].characters).replacingOccurrences(of: "\n", with: "\u{2028}")
            let intent = run.inlinePresentationIntent ?? []
            let key = run[KeyboardAttribute.self] == true
            let code = key || intent.contains(.code)
            // what sits on a box is a size down, so it has room inside it and does not stand out of its sentence
            let boxed = code || run.link != nil
            var font = NSFont.chat(boxed ? points * 12 / 13 : points, mono: code, weight: weight)
            if intent.contains(.stronglyEmphasized) { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
            if intent.contains(.emphasized) { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color ?? self.color]
            if intent.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            if let link = run.link {
                // an arrow says it leaves the app; a bare address is shown whole
                piece = "\(piece)\(Self.leaves)"
                attributes[.link] = link
                attributes[.foregroundColor] = ink
                attributes[.chipFill] = tint
            } else if key {
                // by the scheme of the view and not by a dynamic colour with an alpha, which is fixed when it is made
                let edge: NSColor = dark ? .white : .black
                attributes[.chipFill] = edge.withAlphaComponent(0.07)
                attributes[.chipStroke] = edge.withAlphaComponent(0.28)
            } else if code {
                attributes[.foregroundColor] = ink
                attributes[.chipFill] = tint
            }
            guard attributes[.chipFill] != nil else {
                var from = piece.startIndex
                for mention in key == false ? fileMentions(in: piece) : [] {
                    out.append(NSAttributedString(string: String(piece[from..<mention.range.lowerBound]), attributes: attributes))
                    if files { out.append(FileMark.string(mention.path, set: fileIcons, size: points, attributes: attributes)) }
                    out.append(NSAttributedString(string: String(piece[mention.range]), attributes: attributes.merging(fileLink(mention.name)) { $1 }))
                    from = mention.range.upperBound
                }
                out.append(NSAttributedString(string: String(piece[from...]), attributes: attributes))
                continue
            }
            let named = run.link == nil && key == false ? fileMentions(in: piece, whole: true).first : nil
            if files, let named {
                out.append(FileMark.string(named.path, set: fileIcons, size: points, attributes: [.font: NSFont.chat(points)]))
            }
            if let named { attributes.merge(fileLink(named.name)) { $1 } }
            // the air at both ends of a box, in the text's font: in the code's, where every character is as wide, it is a whole letter
            var pad = attributes
            pad[.font] = NSFont.chat(points * 0.8)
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

    /// A name the host says is a file or a folder is a link: a click opens it in Files when it is in the session's folder, and shows it in Finder when it is not (`FileLinkClicks`).
    /// The link is a URL of its own, which no web address is, so it never reaches a browser; a name the host does not have is no link. The tooltip says what a click does.
    private func fileLink(_ name: String) -> [NSAttributedString.Key: Any] {
        guard let links, let link = links.link(for: name), isFileLink(link, host: host) else { return [:] }
        let tip = link.inside ? (host == ServerChoice.thisMacID ? Copy.chatFileOpenInFilesOnThisMac() : Copy.chatFileOpenInFiles()) : Copy.chatFileReveal()
        return [.link: fileLinkURL(name), .toolTip: tip]
    }

    /// The blocks that are paragraphs of one text, so a drag selects across them.
    func paragraphs(_ blocks: [MarkdownBlock]) -> NSAttributedString {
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
                (paragraph, style) = item(TaskBox.string(done: done, size: size, accent: accent), inline(text, color: done ? .secondaryLabelColor : nil), level: level)
            case .footnote(let number, let text):
                paragraph = inline(AttributedString("\(number). ") + text, points: points(11.5), color: .secondaryLabelColor)
                style = spaced()
            case .gap:
                // a heading has its own room around it
                let beside = [index > 0 ? blocks[index - 1] : nil, index + 1 < blocks.count ? blocks[index + 1] : nil]
                if beside.contains(where: { if case .heading? = $0 { true } else { false } }) { continue }
                // an empty line a little shorter than a text one
                (paragraph, style) = (NSMutableAttributedString(string: " ", attributes: [.font: NSFont.chat(points(6))]), spaced())
            default:
                continue
            }
            if out.length > 0 {
                // the break belongs to the paragraph before it
                out.append(NSAttributedString(string: "\n", attributes: out.attributes(at: out.length - 1, effectiveRange: nil).filter { $0.key == .font || $0.key == .paragraphStyle }))
            }
            paragraph.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: paragraph.length))
            out.append(paragraph)
        }
        return out
    }

    /// A table's cell, aligned as its column is.
    func cell(_ text: AttributedString, header: Bool, align: MarkdownTable.Align) -> NSAttributedString {
        // 12.5 of the 13 a message has, so a table keeps its place beside the text at any size
        let out = inline(text, points: points(12.5), weight: header ? .semibold : .regular, files: false)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = points(2)
        style.alignment = switch align {
        case .leading: .left
        case .center: .center
        case .trailing: .right
        }
        out.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: out.length))
        return out
    }

    private func spaced() -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        return style
    }

    private func marker(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: NSFont.chat(size), .foregroundColor: NSColor.secondaryLabelColor])
    }

    /// A marker, and the text hanging after it: a line that wraps starts under the text, not under the marker.
    private func item(_ marker: NSAttributedString, _ text: NSAttributedString, level: Int) -> (NSMutableAttributedString, NSMutableParagraphStyle) {
        let paragraph = NSMutableAttributedString(attributedString: marker)
        paragraph.append(NSAttributedString(string: "\t", attributes: [.font: NSFont.chat(size)]))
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

/// The box of a task, empty or ticked. One of each is kept: a text with a new one each time would never be equal to itself, and lose its selection.
@MainActor private enum TaskBox {
    private static var made: [String: NSTextAttachment] = [:]

    static func string(done: Bool, size: CGFloat, accent: NSColor) -> NSAttributedString {
        let key = "\(done) \(size) \(accent)"
        let attachment = made[key] ?? draw(done: done, side: size, accent: accent)
        made[key] = attachment
        return NSAttributedString(string: "\u{FFFC}", attributes: [.attachment: attachment, .ornament: true])
    }

    private static func draw(done: Bool, side: CGFloat, accent: NSColor) -> NSTextAttachment {
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let box = NSBezierPath(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), xRadius: 3.5, yRadius: 3.5)
            box.lineWidth = 1.4
            guard done else {
                NSColor.secondaryLabelColor.setStroke()
                box.stroke()
                return true
            }
            accent.setFill()
            box.fill()
            let tick = NSBezierPath()
            tick.move(to: NSPoint(x: side * 0.27, y: side * 0.5))
            tick.line(to: NSPoint(x: side * 0.43, y: side * 0.34))
            tick.line(to: NSPoint(x: side * 0.74, y: side * 0.66))
            tick.lineWidth = 1.7
            NSColor.white.setStroke()
            tick.stroke()
            return true
        }
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0, y: -side * 0.17, width: side, height: side)
        return attachment
    }
}

/// The icon of a file's type and the space that holds it to its name. One of each is kept, as with the task boxes.
@MainActor private enum FileMark {
    private static var made: [String: NSTextAttachment] = [:]

    static func string(_ path: String, set: FileIconSet, size: CGFloat, attributes: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let icon = fileIcon(path, in: set)
        let key = "\(icon) \(size)"
        guard let attachment = made[key] ?? draw(icon, size: size) else { return NSAttributedString() }
        made[key] = attachment
        let out = NSMutableAttributedString(attachment: attachment)
        out.append(NSAttributedString(string: "\u{202F}"))
        out.addAttributes(attributes.merging([.ornament: true]) { _, new in new }, range: NSRange(location: 0, length: out.length))
        return out
    }

    private static func draw(_ icon: FileIcon, size: CGFloat) -> NSTextAttachment? {
        let image: NSImage? = switch icon {
        case .bundled(_, let url): FileIconImages.image(url)
        case .symbol(let name):
            if case .symbol(let symbol) = iconAsset(name, in: .sfSymbols) {
                NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: size, weight: .regular).applying(.init(paletteColors: [.secondaryLabelColor])))
            } else {
                nil
            }
        }
        guard let image, image.size.height > 0 else { return nil }
        // as tall as the letters with a little over, centred on the capitals
        let width = image.size.width >= image.size.height ? size : size * image.size.width / image.size.height
        let height = width * image.size.height / image.size.width
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0, y: (NSFont.chat(size).capHeight - height) / 2, width: width, height: height)
        return attachment
    }
}
