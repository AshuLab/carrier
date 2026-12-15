import AppKit

// What the app puts on a message's text, as `MarkdownStyle` and `CodeBlockStyle` do: the same attribute keys, the same fonts and the same air around a box,
// so both engines draw the same attributed string. Nothing here depends on the engine.

extension NSAttributedString.Key {
    static let chipFill = NSAttributedString.Key("carrier.chipFill")
    static let chipStroke = NSAttributedString.Key("carrier.chipStroke")
    static let ornament = NSAttributedString.Key("carrier.ornament")
    static let blockFill = NSAttributedString.Key("carrier.blockFill")
    static let blockLabel = NSAttributedString.Key("carrier.blockLabel")
}

struct BlockLabel: Hashable {
    let name: String
    let file: String
}

enum Inline {
    case text(String), bold(String), italic(String), code(String), link(String, String), key(String)
    /// A file the text names: with `named`, the words of the text with an icon before them; otherwise on a box as a code span.
    case file(String, named: Bool)
}

enum CodeStyle {
    static let headerHeight: CGFloat = 30, lineHeight: CGFloat = 20, indent: CGFloat = 12, footerHeight: CGFloat = 22, footerCovered: CGFloat = 10
}

struct Look {
    var size: CGFloat = 13
    var lineSpacing: CGFloat = 4
    var accent: NSColor = .systemBlue
    var dark = false

    static let leaves = "\u{202F}\u{2197}\u{FE0E}"
    func points(_ atThirteen: CGFloat) -> CGFloat { size * atThirteen / 13 }
    var step: CGFloat { points(18) }
    var ink: NSColor { accent.usingColorSpace(.sRGB)?.blended(withFraction: 0.12, of: dark ? .white : .black) ?? accent }
    var tint: NSColor { accent.withAlphaComponent(dark ? 0.15 : 0.10) }

    func font(_ points: CGFloat, mono: Bool = false, weight: NSFont.Weight = .regular) -> NSFont {
        mono ? .monospacedSystemFont(ofSize: points, weight: weight) : .systemFont(ofSize: points, weight: weight)
    }

    nonisolated(unsafe) static var icons: [CGFloat: NSAttributedString] = [:]

    func icon(size: CGFloat) -> NSAttributedString {
        if let made = Self.icons[size] { return made }
        let image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: .regular).applying(.init(paletteColors: [.secondaryLabelColor])))
        let attachment = NSTextAttachment()
        attachment.image = image
        let height = size, width = size * (image?.size.width ?? 1) / max(image?.size.height ?? 1, 1)
        attachment.bounds = NSRect(x: 0, y: (font(size).capHeight - height) / 2, width: width, height: height)
        let out = NSMutableAttributedString(attachment: attachment)
        out.append(NSAttributedString(string: "\u{202F}"))
        out.addAttributes([.font: font(size), .ornament: true], range: NSRange(location: 0, length: out.length))
        Self.icons[size] = out
        return out
    }

    func fileLink(_ name: String) -> [NSAttributedString.Key: Any] { [.link: URL(string: "carrier-file:///\(name)")!, .toolTip: "Open \(name) in Files"] }

    func inline(_ pieces: [Inline], points: CGFloat? = nil, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSMutableAttributedString {
        let points = points ?? size
        let out = NSMutableAttributedString()
        for piece in pieces {
            var attributes: [NSAttributedString.Key: Any] = [.font: font(points, weight: weight), .foregroundColor: color]
            var string = ""
            var boxed = false
            switch piece {
            case .text(let s): string = s
            case .bold(let s): string = s; attributes[.font] = NSFontManager.shared.convert(font(points, weight: weight), toHaveTrait: .boldFontMask)
            case .italic(let s): string = s; attributes[.font] = NSFontManager.shared.convert(font(points, weight: weight), toHaveTrait: .italicFontMask)
            case .code(let s):
                string = s; boxed = true
                attributes[.font] = font(points * 12 / 13, mono: true, weight: weight)
                attributes[.foregroundColor] = ink
                attributes[.chipFill] = tint
            case .link(let s, let url):
                string = s + Self.leaves; boxed = true
                attributes[.font] = font(points * 12 / 13, weight: weight)
                attributes[.link] = URL(string: url)!
                attributes[.foregroundColor] = ink
                attributes[.chipFill] = tint
            case .key(let s):
                string = s; boxed = true
                let edge: NSColor = dark ? .white : .black
                attributes[.font] = font(points * 12 / 13, mono: true, weight: weight)
                attributes[.chipFill] = edge.withAlphaComponent(0.07)
                attributes[.chipStroke] = edge.withAlphaComponent(0.28)
            case .file(let name, let named):
                string = name
                if named {
                    out.append(icon(size: points).withAttributes(attributes))
                    attributes.merge(fileLink(name)) { $1 }
                } else {
                    boxed = true
                    out.append(icon(size: points))
                    attributes[.font] = font(points * 12 / 13, mono: true, weight: weight)
                    attributes[.foregroundColor] = ink
                    attributes[.chipFill] = tint
                    attributes.merge(fileLink(name)) { $1 }
                }
            }
            if boxed {
                var pad = attributes
                pad[.font] = font(points * 0.8)
                pad[.ornament] = true
                let air = NSAttributedString(string: "\u{00A0}", attributes: pad)
                out.append(air)
                out.append(NSAttributedString(string: string, attributes: attributes))
                if case .link = piece {
                    let arrow = Self.leaves.utf16.count
                    out.addAttribute(.ornament, value: true, range: NSRange(location: out.length - arrow, length: arrow))
                }
                out.append(air)
            } else {
                out.append(NSAttributedString(string: string, attributes: attributes))
            }
        }
        return out
    }

    func spaced() -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        return style
    }

    /// A message: its paragraphs joined by a break that belongs to the paragraph before it, as `MarkdownStyle.paragraphs` does.
    func message(_ paragraphs: [NSAttributedString]) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for paragraph in paragraphs {
            if out.length > 0 {
                out.append(NSAttributedString(string: "\n", attributes: out.attributes(at: out.length - 1, effectiveRange: nil).filter { $0.key == .font || $0.key == .paragraphStyle }))
            }
            out.append(paragraph)
        }
        return out
    }

    func line(_ pieces: [Inline]) -> NSAttributedString {
        let p = inline(pieces)
        p.addAttribute(.paragraphStyle, value: spaced(), range: NSRange(location: 0, length: p.length))
        return p
    }

    func heading(_ text: String, level: Int = 2) -> NSAttributedString {
        let p = inline([.text(text)], points: points(level == 1 ? 19 : level == 2 ? 16 : 13.5), weight: .semibold)
        let style = spaced()
        style.paragraphSpacingBefore = points(level == 1 ? 12 : level == 2 ? 10 : 7)
        style.paragraphSpacing = points(level == 1 ? 6 : level == 2 ? 4 : 2)
        p.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: p.length))
        return p
    }

    func item(_ marker: String, _ pieces: [Inline], level: Int) -> NSAttributedString {
        let m = NSAttributedString(string: marker, attributes: [.font: font(size), .foregroundColor: NSColor.secondaryLabelColor])
        let p = NSMutableAttributedString(attributedString: m)
        p.append(NSAttributedString(string: "\t", attributes: [.font: font(size)]))
        p.append(inline(pieces))
        let indent = CGFloat(level) * step
        let hang = max(step, ceil(m.size().width) + points(6))
        let style = spaced()
        style.firstLineHeadIndent = indent
        style.headIndent = indent + hang
        style.tabStops = [NSTextTab(textAlignment: .left, location: indent + hang)]
        p.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: p.length))
        return p
    }

    private func paragraphStyle(height: CGFloat, before: CGFloat = 0) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = height
        style.maximumLineHeight = height
        style.paragraphSpacingBefore = before
        style.firstLineHeadIndent = CodeStyle.indent
        style.headIndent = CodeStyle.indent
        style.tailIndent = -CodeStyle.indent
        return style
    }

    /// A block of code as the message box writes it: the fences are in the text, the opening line one that says the language, the box behind all the lines.
    func codeBlock(language: String, code: String, first: Bool) -> NSAttributedString {
        let text = NSMutableAttributedString(string: "```\(language)\n\(code)\n```", attributes: [.font: NSFont.monospacedSystemFont(ofSize: 13, weight: .regular), .foregroundColor: NSColor.labelColor])
        let ns = text.string as NSString
        let opening = NSRange(location: 0, length: 3 + language.utf16.count)
        let closing = NSRange(location: ns.length - 3, length: 3)
        let bodyStart = opening.length + 1
        let body = NSRange(location: bodyStart, length: closing.location - bodyStart)
        text.addAttribute(.blockFill, value: NSColor.labelColor.withAlphaComponent(0.06), range: NSRange(location: 0, length: ns.length))
        text.addAttribute(.foregroundColor, value: NSColor.clear, range: opening)
        text.addAttribute(.blockLabel, value: BlockLabel(name: language, file: "x." + language), range: opening)
        text.addAttribute(.paragraphStyle, value: paragraphStyle(height: CodeStyle.headerHeight, before: first ? 0 : 6), range: NSRange(location: 0, length: bodyStart))
        text.addAttribute(.paragraphStyle, value: paragraphStyle(height: CodeStyle.lineHeight), range: body)
        for word in ["let", "func", "return", "var"] {
            var from = body.location
            while let r = ns.range(of: word, options: [], range: NSRange(location: from, length: NSMaxRange(body) - from)) as NSRange?, r.location != NSNotFound {
                text.addAttribute(.foregroundColor, value: NSColor.systemPink, range: r)
                from = NSMaxRange(r)
            }
        }
        text.addAttribute(.foregroundColor, value: NSColor.clear, range: closing)
        text.addAttribute(.paragraphStyle, value: paragraphStyle(height: CodeStyle.footerHeight), range: closing)
        return text
    }

    func cell(_ pieces: [Inline], header: Bool, align: NSTextAlignment) -> NSAttributedString {
        let out = inline(pieces, points: points(12.5), weight: header ? .semibold : .regular)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = points(2)
        style.alignment = align
        out.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: out.length))
        return out
    }
}

extension NSAttributedString {
    func withAttributes(_ attributes: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let out = NSMutableAttributedString(attributedString: self)
        out.addAttributes(attributes.merging([.ornament: true]) { _, new in new }.filter { $0.key != .link && $0.key != .chipFill }, range: NSRange(location: 0, length: out.length))
        return out
    }
}

/// The opening line of a block, drawn: the language with an icon and a chevron. Shared by both engines, so what differs between them is where it is drawn.
enum Header {
    static func draw(_ label: BlockLabel, in line: NSRect) {
        let title = NSAttributedString(string: label.name, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor])
        let size = title.size()
        let pill = NSRect(x: line.minX + CodeStyle.indent - 6, y: line.midY - 11, width: 14 + 6 + size.width + 4 + 8 + 12, height: 22)
        var left = pill.minX + 6
        let icon = NSImage(systemSymbolName: "chevron.left.forwardslash.chevron.right", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 11, weight: .regular).applying(.init(hierarchicalColor: .secondaryLabelColor)))
        icon?.draw(in: NSRect(x: left, y: line.midY - 7, width: 14, height: 14), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        left += 20
        title.draw(at: NSPoint(x: left, y: line.midY - size.height / 2))
        let chevron = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 8, weight: .bold).applying(.init(hierarchicalColor: .secondaryLabelColor)))
        chevron?.draw(in: NSRect(x: left + size.width + 4, y: line.midY - 4, width: 8, height: 8), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

/// Every box a view draws, kept in order, so the two engines are compared by numbers and not only by eye.
enum Recorder {
    nonisolated(unsafe) static var on = false
    nonisolated(unsafe) static var boxes: [(kind: String, rect: NSRect)] = []
    static func note(_ kind: String, _ rect: NSRect) { if on { boxes.append((kind, rect)) } }
}

/// The message of the pictures: every kind of content the app draws in one text.
@MainActor func sampleMessage(_ look: Look) -> NSAttributedString {
    look.message([
        look.heading("Fixing the login redirect"),
        look.line([
            .text("The redirect loops because "), .code("useSession"), .text(" returns null on the first render, so the guard sends the person back to "), .code("/login"),
            .text(". See "), .link("the docs on sessions", "https://example.com/docs/sessions"), .text(", edit "), .file("src/login/index.ts:9", named: true),
            .text(" or "), .file("README.md", named: false), .text(", and press "), .key("⌘K"), .text(" to run it. A long box that has to wrap: "), .code("const redirectTarget = searchParams.get('next') ?? '/'"), .text("."),
        ]),
        look.item("•", [.text("Wait for the "), .code("status"), .text(" to be "), .code("authenticated"), .text(" before the guard decides anything.")], level: 0),
        look.item("•", [.text("A second item that is long enough to wrap onto a second line when the view is only as wide as this one is, with "), .link("a link", "https://example.com/a")], level: 0),
        look.item("◦", [.text("A nested one with "), .file("src/auth/guard.ts", named: true)], level: 1),
        look.item("2.", [.bold("Bold"), .text(", "), .italic("italic"), .text(" and a number.")], level: 0),
        look.codeBlock(language: "swift", code: "func redirect(_ next: String?) -> String {\n    return next ?? \"/\"\n}", first: false),
        look.line([.text("After the block, a closing line with "), .code("code"), .text(".")]),
    ])
}

/// The table of the pictures, as the app makes it: a cell is a text of its own.
@MainActor func sampleTable(_ look: Look) -> [[NSAttributedString]] {
    [
        [look.cell([.text("File")], header: true, align: .left), look.cell([.text("Change")], header: true, align: .left), look.cell([.text("Lines")], header: true, align: .right)],
        [look.cell([.file("src/login/index.ts", named: false)], header: false, align: .left), look.cell([.text("wait for "), .code("status")], header: false, align: .left), look.cell([.text("12")], header: false, align: .right)],
        [look.cell([.file("src/auth/guard.ts", named: false)], header: false, align: .left), look.cell([.text("see "), .link("docs", "https://example.com/d")], header: false, align: .left), look.cell([.text("4")], header: false, align: .right)],
    ]
}
