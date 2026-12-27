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
    /// Words of the text to point out for a moment (a click on a quote that was taken from here).
    var flash: QuoteFlash?
    /// Told what is selected when the selection is done (nil when there is none); the Reply pill of the agent's text reads it.
    var onSelect: ((SelectedWords?) -> Void)?

    func makeNSView(context: Context) -> MarkdownTextView { .make() }

    func updateNSView(_ view: MarkdownTextView, context: Context) {
        view.openSession = openSession
        view.openFile = openFile
        view.onSelect = onSelect
        view.show(text)
        view.flash(flash)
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
    var onSelect: ((SelectedWords?) -> Void)?
    /// The last flash this view lit, so an update that carries the same one does not light it again.
    private var flashed: UUID?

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

    /// The same text again is left alone, so what the person has selected stays selected; a text that goes on (the message being written) is laid out again only from the paragraph that changed.
    func show(_ text: NSAttributedString) {
        guard let storage, storage.isEqual(to: text) == false else { return }
        let kept = storage.sharedParagraphs(with: text)
        storage.replaceCharacters(in: NSRange(location: kept, length: storage.length - kept), with: text.attributedSubstring(from: NSRange(location: kept, length: text.length - kept)))
        (layoutManager as? ChipLayoutManager)?.hovered = nil
        measured = nil
    }

    /// Points the quoted words out with the system's own find indicator (the bubble Find draws, always yellow), once per flash; nothing when this text does not hold them.
    func flash(_ flash: QuoteFlash?) {
        guard let flash, flash.token != flashed else { return }
        flashed = flash.token
        guard let range = findQuote(flash.quote, in: string) else { return }
        // after the update that made this view: the rows around it are being laid out
        DispatchQueue.main.async { [weak self] in
            guard let self, NSMaxRange(range) <= (string as NSString).length else { return }
            showFindIndicator(for: range)
        }
    }

    func fitting(width: CGFloat?) -> CGSize {
        if let measured, measured.width == width { return measured.size }
        if let width, let storage, let layoutManager, let textContainer, abs(textContainer.size.width - width) < 0.01 {
            let size = Self.size(of: storage, in: layoutManager, textContainer, width: width)
            measured = (width, size)
            return size
        }
        // laid out apart from the view, which has the width it was last given
        let copy = NSTextStorage(attributedString: storage ?? NSTextStorage())
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        copy.addLayoutManager(layout)
        let size = Self.size(of: copy, in: layout, container, width: width)
        measured = (width, size)
        return size
    }

    private static func size(of text: NSTextStorage, in layout: NSLayoutManager, _ container: NSTextContainer, width: CGFloat?) -> CGSize {
        layout.ensureLayout(for: container)
        let used = layout.usedRect(for: container)
        // a box on the last line hangs a little under it; a text without one is as tall as its lines
        var hang: CGFloat = 0
        if layout.numberOfGlyphs > 0 {
            var last = NSRange()
            _ = layout.lineFragmentRect(forGlyphAt: layout.numberOfGlyphs - 1, effectiveRange: &last)
            text.enumerateAttribute(.chipFill, in: layout.characterRange(forGlyphRange: last, actualGlyphRange: nil)) { value, _, _ in if value != nil { hang = 2 } }
        }
        return CGSize(width: width ?? ceil(used.width) + 1, height: ceil(used.height) + hang)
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

    /// Whether the mouse is dragging a selection: the pill waits for the pointer to be up, so it stands where the person let go and not at the start of the selection,
    /// which a long one can leave out of the window.
    private var dragging = false

    override func mouseDown(with event: NSEvent) {
        dragging = true
        super.mouseDown(with: event)
        dragging = false
        announceSelection(pointer: window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) })
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        guard dragging == false else { return }
        // a selection made with the keyboard or by the program has no pointer to stand at
        announceSelection(pointer: nil, still: stillSelecting)
    }

    private func announceSelection(pointer: CGPoint?, still: Bool = false) {
        guard let onSelect else { return }
        let range = selectedRange()
        guard still == false, range.length > 0, let layoutManager, let textContainer else { return onSelect(nil) }
        let words = selectedWords.trimmingCharacters(in: .whitespacesAndNewlines)
        guard words.isEmpty == false else { return onSelect(nil) }
        let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        let first = layoutManager.lineFragmentUsedRect(forGlyphAt: glyphs.location, effectiveRange: nil)
        let last = layoutManager.lineFragmentUsedRect(forGlyphAt: max(glyphs.location, NSMaxRange(glyphs) - 1), effectiveRange: nil)
        let start = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyphs.location, length: 1), in: textContainer)
        // one line: over its start. Several: where the pointer was let go, below the last line when it ended there, over the first when the drag went up
        guard first.minY != last.minY, let pointer else {
            return onSelect(selected(words, x: start.minX, y: first.minY, below: false))
        }
        let endedBelow = pointer.y >= (first.maxY + last.minY) / 2
        onSelect(selected(words, x: pointer.x - 60, y: endedBelow ? last.maxY : first.minY, below: endedBelow))
    }

    /// The words with where the pill stands, in the scroll view's content, where the feed draws the pill over everything (no selection to report outside a scroll view).
    private func selected(_ words: String, x: CGFloat, y: CGFloat, below: Bool) -> SelectedWords? {
        guard let document = enclosingScrollView?.documentView else { return nil }
        let point = convert(CGPoint(x: x, y: y), to: document)
        return SelectedWords(text: words, at: CGPoint(x: point.x, y: document.isFlipped ? point.y : document.bounds.height - point.y), below: below)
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

    /// Whether the arrow is the cursor now, over a button that lies on the text.
    private var showsArrow = false

    /// A text view sets its beam wherever the pointer is in its frame, also under a button drawn over it (a table's Copy): there the cursor is the arrow. Under another text
    /// (the message box, with the feed behind it) the cursor is that text's. True when something is over this one.
    private func takesCursorIfCovered(_ event: NSEvent) -> Bool {
        guard let content = window?.contentView else { return false }
        let point = content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
        let top = content.hitTest(point)
        let covered = top.map { $0.isDescendant(of: self) == false } ?? false
        let button = covered && top is NSTextView == false
        if button { NSCursor.arrow.set() } else if showsArrow, covered == false { NSCursor.iBeam.set() }
        showsArrow = button
        return covered
    }

    override func cursorUpdate(with event: NSEvent) {
        if takesCursorIfCovered(event) == false { super.cursorUpdate(with: event) }
    }

    override func mouseMoved(with event: NSEvent) {
        guard takesCursorIfCovered(event) == false else { return light(at: nil) }
        super.mouseMoved(with: event)
        light(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        showsArrow = false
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

extension NSAttributedString {
    /// How many characters the two texts start with alike, attributes included, up to the start of the paragraph where they part.
    func sharedParagraphs(with other: NSAttributedString) -> Int {
        let (mine, theirs) = (string as NSString, other.string as NSString)
        let alike = min((mine.commonPrefix(with: other.string, options: .literal) as NSString).length, mine.length, theirs.length)
        guard alike > 0 else { return 0 }
        // the paragraph that goes on is laid out whole
        let last = NSRange(location: alike - 1, length: 0)
        let range = NSRange(location: 0, length: min(mine.paragraphRange(for: last).location, theirs.paragraphRange(for: last).location))
        return attributedSubstring(from: range).isEqual(to: other.attributedSubstring(from: range)) ? range.length : 0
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
