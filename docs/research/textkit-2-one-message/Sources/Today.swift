import AppKit

// Today's drawing: `MarkdownTextView` and `ChipLayoutManager` of the app (macos/Sources/Carrier/Platform/MarkdownTextView.swift) over TextKit 1, copied with
// the app's own types taken out (the click goes to `onLink`, the box of the opening line is `Header`) and with the boxes recorded.

final class TodayView: NSTextView {
    private var storage: NSTextStorage?
    private var measured: (width: CGFloat?, size: CGSize)?
    var onLink: (Any, Int) -> Void = { _, _ in }

    static func make() -> TodayView {
        let storage = NSTextStorage()
        let layout = TodayLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        let view = TodayView(frame: .zero, textContainer: container)
        view.storage = storage
        view.isEditable = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.linkTextAttributes = [.cursor: NSCursor.pointingHand]
        return view
    }

    func show(_ text: NSAttributedString) {
        guard let storage, storage.isEqual(to: text) == false else { return }
        storage.setAttributedString(text)
        (layoutManager as? TodayLayoutManager)?.hovered = nil
        measured = nil
    }

    func fitting(width: CGFloat?) -> CGSize {
        if let measured, measured.width == width { return measured.size }
        let copy = NSTextStorage(attributedString: storage ?? NSTextStorage())
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        copy.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        let used = layout.usedRect(for: container)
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

    var selectedWords: String {
        guard let storage else { return "" }
        var words = ""
        storage.enumerateAttribute(.ornament, in: selectedRange()) { ornament, range, _ in
            guard ornament == nil else { return }
            words += (storage.string as NSString).substring(with: range)
        }
        return words.replacingOccurrences(of: "\u{2028}", with: "\n")
    }

    override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        type == .string || type.rawValue == "NSStringPboardType" ? pboard.setString(selectedWords, forType: type) : super.writeSelection(to: pboard, type: type)
    }

    override func clicked(onLink link: Any, at charIndex: Int) { onLink(link, charIndex) }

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

    func light(at point: NSPoint?) {
        guard let chips = layoutManager as? TodayLayoutManager, let container = textContainer, let storage else { return }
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

final class TodayLayoutManager: NSLayoutManager {
    var hovered: NSRange?

    override func drawBackground(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
        if let textStorage, let container = textContainers.first {
            textStorage.enumerateAttribute(.chipFill, in: characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)) { value, range, _ in
                guard let fill = value as? NSColor, let font = textStorage.attribute(.font, at: min(range.location + 1, NSMaxRange(range) - 1), effectiveRange: nil) as? NSFont else { return }
                let lit = hovered.map { NSIntersectionRange($0, range).length > 0 } ?? false
                let edge = textStorage.attribute(.chipStroke, at: range.location, effectiveRange: nil) as? NSColor
                let covered = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                enumerateLineFragments(forGlyphRange: covered) { line, _, _, onLine, _ in
                    let part = NSIntersectionRange(onLine, covered)
                    guard part.length > 0 else { return }
                    let across = self.boundingRect(forGlyphRange: part, in: container)
                    let baseline = line.minY + self.location(forGlyphAt: part.location).y
                    let box = NSRect(x: across.minX, y: baseline - font.ascender, width: across.width, height: font.ascender - font.descender + 2)
                    Recorder.note(lit ? "chip-lit" : "chip", box)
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

    private func drawBlocks(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
        guard let textStorage, let container = textContainers.first else { return }
        let characters = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        textStorage.enumerateAttribute(.blockFill, in: characters) { value, range, _ in
            guard let fill = value as? NSColor else { return }
            let covered = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard covered.length > 0 else { return }
            let first = lineFragmentRect(forGlyphAt: covered.location, effectiveRange: nil)
            let last = lineFragmentRect(forGlyphAt: NSMaxRange(covered) - 1, effectiveRange: nil)
            let box = NSRect(x: 0, y: first.minY, width: container.size.width, height: min(last.maxY, last.minY + CodeStyle.footerCovered) - first.minY).offsetBy(dx: origin.x, dy: origin.y)
            Recorder.note("block", box.offsetBy(dx: -origin.x, dy: -origin.y))
            fill.setFill()
            NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8).fill()
        }
        textStorage.enumerateAttribute(.blockLabel, in: characters) { value, range, _ in
            guard let label = value as? BlockLabel else { return }
            let covered = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard covered.length > 0 else { return }
            let line = lineFragmentRect(forGlyphAt: covered.location, effectiveRange: nil).offsetBy(dx: origin.x, dy: origin.y)
            Header.draw(label, in: line)
        }
    }
}
