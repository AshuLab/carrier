import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

extension NSAttributedString.Key {
    /// A run drawn on a rounded box of this colour: inline code, a link.
    static let chipFill = NSAttributedString.Key("carrier.chipFill")
    /// The box's edge, for a key of the keyboard.
    static let chipStroke = NSAttributedString.Key("carrier.chipStroke")
    /// Drawn and not written by the agent (an icon, the air of a box): a copy leaves it out.
    static let ornament = NSAttributedString.Key("carrier.ornament")
}

/// Selectable text that draws its chips with round corners and keeps the indentation of its lists: what `Text` does neither of for text that can be selected.
struct MarkdownText: NSViewRepresentable {
    let text: NSAttributedString
    /// Takes only the width its text needs, up to the width offered (a bubble that is as wide as what it says); by default, all of it.
    var hugs = false
    var openSession: (String) -> Void = { _ in }
    /// Told the name of a file the text names that was clicked, and the keys held.
    var openFile: (String, FileLinkClick) -> Void = { _, _ in }

    func makeNSView(context: Context) -> MarkdownTextView { .make() }

    func updateNSView(_ view: MarkdownTextView, context: Context) {
        view.openSession = openSession
        view.openFile = openFile
        view.show(text)
    }

    /// All the width offered, and the height the text takes in it; with none offered (a table asking how wide a cell is) the width of its longest line.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MarkdownTextView, context: Context) -> CGSize? {
        let offered = proposal.width.flatMap { $0.isFinite ? max($0, 20) : nil }
        guard hugs else { return nsView.fitting(width: offered) }
        let natural = nsView.fitting(width: nil).width
        return nsView.fitting(width: offered.map { min($0, natural) } ?? natural)
    }
}

final class MarkdownTextView: NSTextView {
    /// Held here: a text view built over its own container does not keep the storage.
    private var storage: NSTextStorage?
    private var measured: (width: CGFloat?, size: CGSize)?
    var openSession: (String) -> Void = { _ in }
    var openFile: (String, FileLinkClick) -> Void = { _, _ in }

    static func make() -> MarkdownTextView {
        let storage = NSTextStorage()
        let layout = ChipLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        let view = MarkdownTextView(frame: .zero, textContainer: container)
        view.storage = storage
        view.isEditable = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.linkTextAttributes = [.cursor: NSCursor.pointingHand]
        return view
    }

    /// The same text again is left alone, so what the person has selected stays selected.
    func show(_ text: NSAttributedString) {
        guard let storage, storage.isEqual(to: text) == false else { return }
        storage.setAttributedString(text)
        (layoutManager as? ChipLayoutManager)?.hovered = nil
        measured = nil
    }

    func fitting(width: CGFloat?) -> CGSize {
        if let measured, measured.width == width { return measured.size }
        // laid out apart from the view, which has the width it was last given
        let copy = NSTextStorage(attributedString: storage ?? NSTextStorage())
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        copy.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        let used = layout.usedRect(for: container)
        // a box on the last line hangs a little under it; a text without one is as tall as its lines
        var hang: CGFloat = 0
        if layout.numberOfGlyphs > 0 {
            var last = NSRange()
            _ = layout.lineFragmentRect(forGlyphAt: layout.numberOfGlyphs - 1, effectiveRange: &last)
            copy.enumerateAttribute(.chipFill, in: layout.characterRange(forGlyphRange: last, actualGlyphRange: nil)) { value, _, _ in if value != nil { hang = 2 } }
        }
        let size = CGSize(width: width ?? ceil(used.width) + 1, height: ceil(used.height) + hang)
        measured = (width, size)
        return size
    }

    /// The selection as the agent wrote it: a path pasted into a terminal must be only the path.
    var selectedWords: String {
        guard let storage else { return "" }
        var words = ""
        storage.enumerateAttribute(.ornament, in: selectedRange()) { ornament, range, _ in
            guard ornament == nil else { return }
            // a pill of a sent message is the `/name` it stands for
            storage.enumerateAttribute(.attachment, in: range) { attached, part, _ in
                words += (attached as? PillAttachment)?.plainText ?? (storage.string as NSString).substring(with: part)
            }
        }
        return words.replacingOccurrences(of: "\u{2028}", with: "\n")
    }

    override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        type == .string || type.rawValue == "NSStringPboardType" ? pboard.setString(selectedWords, forType: type) : super.writeSelection(to: pboard, type: type)
    }

    /// A web address opens in the browser; a file the agent named is `FileLinkClick`'s; a session's tag opens the session.
    override func clicked(onLink link: Any, at charIndex: Int) {
        if let url = link as? URL, let id = sessionOfLink(url) {
            openSession(id)
        } else if let url = link as? URL, let name = fileLinkName(url) {
            let keys = NSEvent.modifierFlags
            openFile(name, FileLinkClick(option: keys.contains(.option), command: keys.contains(.command)))
        } else if let url = browserURL((link as? URL)?.absoluteString ?? link as? String ?? "") {
            NSWorkspace.shared.open(url)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.userInfo?["carrier"] != nil }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: ["carrier": true]))
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        light(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        light(at: nil)
    }

    /// The link under the pointer in a stronger tint.
    private func light(at point: NSPoint?) {
        guard let chips = layoutManager as? ChipLayoutManager, let container = textContainer, let storage else { return }
        var link: NSRange?
        if let point, storage.length > 0 {
            let glyph = chips.glyphIndex(for: point, in: container)
            let index = chips.characterIndexForGlyph(at: glyph)
            var range = NSRange()
            if chips.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).contains(point), storage.attribute(.link, at: index, effectiveRange: &range) != nil {
                link = range
            }
        }
        guard chips.hovered != link else { return }
        chips.hovered = link
        needsDisplay = true
    }
}

final class ChipLayoutManager: NSLayoutManager {
    var hovered: NSRange?
    /// The button of a block's opening line under the pointer, drawn lit.
    var hoveredControl: BlockControl?

    override func drawBackground(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
        // the boxes first: the selection is drawn by `super` and has to stay over them
        if let textStorage, let container = textContainers.first {
            textStorage.enumerateAttribute(.chipFill, in: characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)) { value, range, _ in
                guard let fill = value as? NSColor, let font = textStorage.attribute(.font, at: min(range.location + 1, NSMaxRange(range) - 1), effectiveRange: nil) as? NSFont else { return }
                let lit = hovered.map { NSIntersectionRange($0, range).length > 0 } ?? false
                let edge = textStorage.attribute(.chipStroke, at: range.location, effectiveRange: nil) as? NSColor
                let covered = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                // a box a line, measured from the baseline by the letters in it: the line's own box has the room between lines, and none under a `g`
                enumerateLineFragments(forGlyphRange: covered) { line, _, _, onLine, _ in
                    let part = NSIntersectionRange(onLine, covered)
                    guard part.length > 0 else { return }
                    let across = self.boundingRect(forGlyphRange: part, in: container)
                    let baseline = line.minY + self.location(forGlyphAt: part.location).y
                    let box = NSRect(x: across.minX, y: baseline - font.ascender, width: across.width, height: font.ascender - font.descender + 2)
                    let path = NSBezierPath(roundedRect: box.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: 0.5, dy: 0), xRadius: 5, yRadius: 5)
                    (lit ? fill.withAlphaComponent(min(1, fill.alphaComponent * 3)) : fill).setFill()
                    path.fill()
                    if let edge {
                        edge.setStroke()
                        path.stroke()
                    }
                }
            }
        }
        drawBlocks(forGlyphRange: glyphs, at: origin)
        super.drawBackground(forGlyphRange: glyphs, at: origin)
    }

    /// The blocks of code of the message box: a box the width of the text behind all the lines of a block, and the name of its language, with a chevron, on its first.
    private func drawBlocks(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
        guard let textStorage, let container = textContainers.first else { return }
        let characters = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        textStorage.enumerateAttribute(.blockFill, in: characters) { value, range, _ in
            guard let fill = value as? NSColor else { return }
            let covered = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard covered.length > 0 else { return }
            let first = lineFragmentRect(forGlyphAt: covered.location, effectiveRange: nil)
            let last = lineFragmentRect(forGlyphAt: NSMaxRange(covered) - 1, effectiveRange: nil)
            let box = NSRect(x: 0, y: first.minY, width: container.size.width, height: min(last.maxY, last.minY + CodeBlockStyle.footerCovered) - first.minY).offsetBy(dx: origin.x, dy: origin.y)
            fill.setFill()
            NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8).fill()
        }
        textStorage.enumerateAttribute(.blockLabel, in: characters) { value, range, _ in
            guard let label = value as? BlockLabel else { return }
            let covered = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard covered.length > 0 else { return }
            let line = lineFragmentRect(forGlyphAt: covered.location, effectiveRange: nil).offsetBy(dx: origin.x, dy: origin.y)
            CodeBlockHeader.draw(label, in: line, hovering: hoveredControl, at: range.location)
        }
    }
}
