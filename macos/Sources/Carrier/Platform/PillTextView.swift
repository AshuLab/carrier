import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The text view: it shows the placeholder, pastes and copies plain text, and counts positions the way the plain text does, where a pill
/// is the `/name` it stands for and a card of a pasted text is its block.
final class PillTextView: NSTextView {
    /// A changed placeholder is drawn at once: nothing else repaints the box when only the words over it change (a workspace was chosen).
    var placeholder = "" { didSet { if placeholder != oldValue { needsDisplay = true } } }

    /// Whether the edits of the box may now touch the fences of a block: the box's own writing of them (the language picked, a block opened or taken away).
    var allowsFenceEdits = false

    /// Whether the arrow is the cursor now, over the name of a block's language or its cross.
    var showsArrow = false

    /// Whether the text holds a pill: with none, the text is the plain text and positions are the same, and nothing needs counting.
    private var hasPills: Bool { (string as NSString).range(of: "\u{FFFC}").location != NSNotFound }

    var plain: String { hasPills ? plainText(textStorage ?? NSTextStorage()) : string }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty else { return }
        var attributes = CommandTextView.attributes
        attributes[.foregroundColor] = NSColor.placeholderTextColor
        NSAttributedString(string: placeholder, attributes: attributes).draw(in: bounds)
    }

    /// A click on a pill: true when it did something with it, so the caret stays where it was.
    var onPillClick: ((ReferencePill, NSRect) -> Bool)?

    /// A paste that is long goes into the text as a card, where the caret is (outside a block of code, where the paste stays inside the block); any other is typed in as plain text.
    override func paste(_ sender: Any?) {
        if codeBlock(containing: selectedRange(), in: string) == nil,
           let pasted = NSPasteboard.general.string(forType: .string), pasted.utf16.count > pastedTextThreshold {
            insertCard(of: pasted)
            return
        }
        pasteAsPlainText(sender)
    }

    /// Inside a block of code, widens the block's fences when the pasted text contains backtick runs as long or longer, so nested fences stay inside the block.
    override func pasteAsPlainText(_ sender: Any?) {
        let selection = selectedRange()
        if let block = codeBlock(containing: selection, in: string),
           let pasted = NSPasteboard.general.string(forType: .string),
           let widened = widenedCodeBlockPaste(pasted, over: selection, into: block, of: string) {
            allowsFenceEdits = true
            defer { allowsFenceEdits = false }
            guard shouldChangeText(in: widened.range, replacementString: widened.replacement) else { return }
            textStorage?.replaceCharacters(in: widened.range, with: widened.replacement)
            setSelectedRange(NSRange(location: min(widened.caret, (string as NSString).length), length: 0))
            didChangeText()
            scrollRangeToVisible(selectedRange())
            return
        }
        super.pasteAsPlainText(sender)
    }

    /// A card for `pasted` in place of the selection, on lines of its own, and the caret on the line after it.
    func insertCard(of pasted: String) {
        let ns = string as NSString
        let selection = selectedRange()
        let piece = NSMutableAttributedString()
        if selection.location > 0, ns.character(at: selection.location - 1) != 10 { piece.append(NSAttributedString(string: "\n")) }
        piece.append(NSAttributedString(attachment: PasteAttachment(pasting: pasted)))
        // the line after the card is the one the caret goes to: an existing break is that line's start
        let next = NSMaxRange(selection)
        let hasBreak = next < ns.length && ns.character(at: next) == 10
        if hasBreak == false { piece.append(NSAttributedString(string: "\n")) }
        piece.addAttributes(CommandTextView.attributes, range: NSRange(location: 0, length: piece.length))
        let target = selection.location + piece.length + (hasBreak ? 1 : 0)
        guard shouldChangeText(in: selection, replacementString: piece.string) else { return }
        textStorage?.replaceCharacters(in: selection, with: piece)
        restyle()
        didChangeText()
        setSelectedRange(NSRange(location: min(target, (string as NSString).length), length: 0))
        scrollRangeToVisible(selectedRange())
    }

    /// A card sits on lines of its own, so that its block is a block in the text: a line break is put before it and after it where there is none (a deleted one, a
    /// word typed against it). True when it put any.
    @discardableResult func keepCardsOnTheirOwnLines() -> Bool {
        guard let storage = textStorage else { return false }
        var breaks: [Int] = []
        let ns = storage.string as NSString
        // a block that ends the text has a line after it, where the caret can go on
        if let last = codeBlocks(in: storage.string).last, NSMaxRange(last.range) == ns.length { breaks.append(ns.length) }
        guard hasPills || breaks.isEmpty == false else { return false }
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            guard value is PasteAttachment else { return }
            if range.location > 0, ns.character(at: range.location - 1) != 10 { breaks.append(range.location) }
            if NSMaxRange(range) < ns.length, ns.character(at: NSMaxRange(range)) != 10 { breaks.append(NSMaxRange(range)) }
        }
        guard breaks.isEmpty == false else { return false }
        var caret = selectedRange().location
        // from the end, so the places still to do stay where they were
        for place in breaks.sorted(by: >) {
            storage.insert(NSAttributedString(string: "\n", attributes: CommandTextView.attributes), at: place)
            if place <= caret { caret += 1 }
        }
        setSelectedRange(NSRange(location: caret, length: 0))
        return true
    }

    /// The card under `point` (in this view's own coordinates), where it is and the place of its character in the text.
    private func card(at point: NSPoint) -> (card: PasteAttachment, frame: NSRect, index: Int)? {
        guard let layout = layoutManager, let container = textContainer, let storage = textStorage, storage.length > 0 else { return nil }
        let inset = textContainerOrigin
        let local = NSPoint(x: point.x - inset.x, y: point.y - inset.y)
        let glyph = layout.glyphIndex(for: local, in: container)
        let index = layout.characterIndexForGlyph(at: glyph)
        guard let card = storage.attribute(.attachment, at: index, effectiveRange: nil) as? PasteAttachment else { return nil }
        let box = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).offsetBy(dx: inset.x, dy: inset.y)
        return box.contains(point) ? (card, box, index) : nil
    }


    /// The person clicked the name of a block's language to pick another: the block and where the name is.
    var onPickLanguage: ((CodeBlock, NSRect) -> Void)?

    /// The pill of a reference under `point` and where it is drawn.
    func pill(at point: NSPoint) -> (pill: ReferencePill, rect: NSRect)? {
        guard let layout = layoutManager, let container = textContainer, let storage = textStorage, storage.length > 0 else { return nil }
        let glyph = layout.glyphIndex(for: point, in: container)
        let rect = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        guard rect.contains(point), let attachment = storage.attribute(.attachment, at: layout.characterIndexForGlyph(at: glyph), effectiveRange: nil) as? PillAttachment,
              let pill = attachment.reference else { return nil }
        return (pill, rect)
    }

    /// A click on a card takes it out (on its cross) or opens it to read and edit (anywhere else); a click anywhere else is the text's.
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let header = codeHeader(at: point) {
            if header.cross.contains(point) { return unwrap(header.block) }
            if header.name.contains(point) { return onPickLanguage?(header.block, header.name) ?? super.mouseDown(with: event) }
        }
        if let hit = pill(at: point), onPillClick?(hit.pill, hit.rect) == true { return }
        guard let hit = card(at: point) else { return super.mouseDown(with: event) }
        if PasteCell.cross(in: hit.frame).insetBy(dx: -4, dy: -4).contains(point) {
            change(NSRange(location: hit.index, length: 1), to: "")
        } else {
            onOpenCard?(hit.index, hit.card, hit.frame)
        }
    }

    /// The person clicked a card to open it: where its character is, the card and where it is drawn.
    var onOpenCard: ((Int, PasteAttachment, NSRect) -> Void)?


    /// Puts the card at `index` back with another text, or none when it is empty.
    func replaceCard(at index: Int, with pasted: String) {
        guard let storage = textStorage, index < storage.length, storage.attribute(.attachment, at: index, effectiveRange: nil) is PasteAttachment else { return }
        let range = NSRange(location: index, length: 1)
        guard pasted.isEmpty == false else { return change(range, to: "") }
        let card = NSMutableAttributedString(attachment: PasteAttachment(pasting: pasted))
        card.addAttributes(CommandTextView.attributes, range: NSRange(location: 0, length: 1))
        guard shouldChangeText(in: range, replacementString: card.string) else { return }
        storage.replaceCharacters(in: range, with: card)
        didChangeText()
    }

    /// In an empty box the caret has the height of the font and sits at the top of a line that is taller (the box fixes the line height), so
    /// it rode above the placeholder and above the first letter typed; it goes down to where the text is drawn.
    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        var rect = rect
        if string.isEmpty {
            let font = CommandTextView.font
            let height = ceil(font.ascender - font.descender)
            rect.origin.y += max(0, CommandTextView.lineHeight - height)
            rect.size.height = height
        }
        super.drawInsertionPoint(in: rect, color: color, turnedOn: flag)
    }

    /// Files dropped on the text are the box's to attach, not the text's to type in as links: it takes them to the box, and shows the box
    /// as the drop target while they are over it. Anything else dragged in is the text's own.
    var onFiles: (([URL]) -> Bool)?
    var onFileDrag: ((Bool) -> Void)?

    private func fileURLs(_ info: NSDraggingInfo) -> [URL] {
        guard onFiles != nil else { return [] }
        return info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard fileURLs(sender).isEmpty else { onFileDrag?(true); return .copy }
        return super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileURLs(sender).isEmpty ? super.draggingUpdated(sender) : .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onFileDrag?(false)
        super.draggingExited(sender)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        fileURLs(sender).isEmpty ? super.prepareForDragOperation(sender) : true
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = fileURLs(sender)
        guard urls.isEmpty == false else { return super.performDragOperation(sender) }
        onFileDrag?(false)
        return onFiles?(urls) ?? false
    }

    /// ⌘↓ is the menu's "Jump to the Latest Message" as well, and the menu would take it before the text sees it. In the box it first takes the
    /// caret to the end of the text, as any text field does; with the caret already there (or the box empty) it is the menu's again.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self, takesListKey(event) { return true }
        guard takesCommandDown(event) else { return super.performKeyEquivalent(with: event) }
        moveToEndOfDocument(nil)
        return true
    }

    /// Whether `event` is ⌘↓ with the caret somewhere before the end of the text, here: the window's shortcut monitor leaves it to the box.
    func takesCommandDown(_ event: NSEvent) -> Bool {
        let range = selectedRange()
        let atEnd = range.length == 0 && range.location == (string as NSString).length
        let commandDown = event.keyCode == 125 && event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command
        return commandDown && atEnd == false && window?.firstResponder === self
    }

    /// Whether the open list of the box took `event`; never while an input method composes, whose keys are its own.
    private func takesListKey(_ event: NSEvent) -> Bool {
        hasMarkedText() == false && (delegate as? CommandTextView.Coordinator)?.pressedListKey(event) == true
    }

    /// ⌘Return does not reach `insertNewline` on its own (the system reads it as a shortcut), so the box asks the coordinator itself.
    override func keyDown(with event: NSEvent) {
        if takesListKey(event) { return }
        let isReturn = event.keyCode == 36 || event.keyCode == 76
        guard isReturn, event.modifierFlags.contains(.command), let coordinator = delegate as? CommandTextView.Coordinator else {
            return super.keyDown(with: event)
        }
        _ = coordinator.pressedReturn(in: self, modifiers: event.modifierFlags)
    }

    override func copy(_ sender: Any?) {
        guard selectedRange().length > 0, let storage = textStorage else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(plainText(storage.attributedSubstring(from: selectedRange())), forType: .string)
    }

    override func cut(_ sender: Any?) {
        copy(sender)
        deleteBackward(sender)
    }

    /// Puts `text` in place of all of it (the undo remembers it) and the caret at a position of the plain text.
    func replace(with text: NSAttributedString, plainCursor: Int) {
        let all = NSRange(location: 0, length: (string as NSString).length)
        if shouldChangeText(in: all, replacementString: text.string) {
            textStorage?.replaceCharacters(in: all, with: text)
            didChangeText()
        }
        typingAttributes = CommandTextView.attributes
        setSelectedRange(NSRange(location: location(ofPlainOffset: plainCursor), length: 0))
        scrollRangeToVisible(selectedRange())
    }

    /// The accent and scheme the code spans are drawn with, set by the box that holds this view.
    var codeAccent = NSColor.controlAccentColor
    var codeDark = false
    private var hasStyled = false

    /// Gives the text its looks, all of it from what is in it and where the caret is: each card as tall as it is, each block of code as code on its block (see
    /// `CodeBlockStyle`), each code span (`like this`) in the code font, in the colour and on the box the agent's own code has, and the rest as the box fixes it. The
    /// text is the plain text the person writes, so the backticks of a span stay in it; they are drawn only while the caret is in the span or touches it, and
    /// otherwise they are invisible and as narrow as the air a box has at its ends. A backtick deleted takes the look with it.
    func restyle() {
        guard let storage = textStorage, hasMarkedText() == false else { return }
        let blocks = codeBlocks(in: string)
        // what is inside a block is code, not spans of it
        let spans = codeSpans(in: string).filter { span in blocks.contains { NSIntersectionRange($0.range, span.range).length > 0 } == false }
        guard spans.isEmpty == false || blocks.isEmpty == false || hasPills || hasStyled else { return }
        let whole = NSRange(location: 0, length: storage.length)
        let (ink, tint) = (MarkdownStyle.ink(accent: codeAccent, dark: codeDark), MarkdownStyle.tint(accent: codeAccent, dark: codeDark))
        let font = NSFont.scaledMono(13)
        // a backtick as wide as the air at the end of a box: its own advance, less that
        let squeeze = Self.codeAir - font.maximumAdvancement.width
        let caret = selectedRange()
        storage.beginEditing()
        if hasStyled {
            for key in [NSAttributedString.Key.chipFill, .kern, .blockFill, .blockLabel] { storage.removeAttribute(key, range: whole) }
            storage.addAttributes([.font: CommandTextView.font, .foregroundColor: NSColor.labelColor], range: whole)
        }
        styleCards(in: storage)
        CodeBlockStyle.apply(blocks, to: storage)
        for span in spans {
            storage.addAttributes([.font: font, .foregroundColor: ink, .chipFill: tint], range: span.range)
            guard NSMaxRange(caret) < span.range.location || caret.location > NSMaxRange(span.range) else { continue }
            let ticks = span.inner.location - span.range.location
            for hidden in [NSRange(location: span.range.location, length: ticks), NSRange(location: NSMaxRange(span.inner), length: ticks)] {
                storage.addAttributes([.foregroundColor: NSColor.clear, .kern: squeeze], range: hidden)
            }
        }
        storage.endEditing()
        hasStyled = spans.isEmpty == false || blocks.isEmpty == false
        // what the lines are laid out with (font, indent, kern) is read again, not trusted to the attribute change: a block taken away left
        // its glyphs and line widths on letters that now have another font, drawn as other letters
        // the line the caret is on after a block is the box's own, not the footer the typing attributes still carried from the closing fence
        let inBlock = blocks.contains { caret.location > $0.opening.location && caret.location < NSMaxRange($0.closing) }
        if inBlock == false { typingAttributes = CommandTextView.attributes }
        let look = [inBlock ? "in" : "out", NSStringFromRange(whole)] + blocks.map { NSStringFromRange($0.range) } + spans.map { NSStringFromRange($0.range) + (NSMaxRange(caret) < $0.range.location || caret.location > NSMaxRange($0.range) ? "hidden" : "shown") } + [hasStyled ? "styled" : "plain"]
        if look != styledLook {
            styledLook = look
            layoutManager?.invalidateGlyphs(forCharacterRange: whole, changeInLength: 0, actualCharacterRange: nil)
            layoutManager?.invalidateLayout(forCharacterRange: whole, actualCharacterRange: nil)
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
        }
    }

    /// What `restyle` last drew: the blocks and spans it found, to read the layout again only when they change.
    private var styledLook: [String] = []

    /// How wide the air at each end of a code box is, in points.
    private static let codeAir: CGFloat = 3

    /// The colour of text still being guessed: the normal one, fainter and with a touch of the accent. Over the plain background it is told from the normal one with any
    /// accent (a yellow one alone is not, on dark) and keeps about 4.5:1; with Increase contrast on it is not fainter, and the underline tells it apart. Read when drawn, so it follows the appearance and the accent.
    static let tentativeColor = NSColor(name: nil) { appearance in
        var color = NSColor.labelColor
        let alpha = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 1 : 0.65
        appearance.performAsCurrentDrawingAppearance { color = NSColor.labelColor.blended(withFraction: 0.2, of: NSColor(AppTheme.shared.accent))?.withAlphaComponent(alpha) ?? .labelColor }
        return color
    }

    /// Whether that text has a dotted underline too: only for who asked macOS to differentiate without colour or for more contrast, since it reads as a spelling mark.
    static var underlinesTentative: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldDifferentiateWithoutColor || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    /// Draws the text of `range` (plain offsets) in the provisional colour, and the rest in the normal one.
    func drawTentative(_ range: Range<Int>?) {
        guard let storage = textStorage else { return }
        let whole = NSRange(location: 0, length: storage.length)
        storage.addAttribute(.foregroundColor, value: NSColor.labelColor, range: whole)
        storage.removeAttribute(.underlineStyle, range: whole)
        guard let range else { return }
        let from = location(ofPlainOffset: range.lowerBound), to = location(ofPlainOffset: range.upperBound)
        let drawn = NSRange(location: from, length: max(0, to - from))
        storage.addAttribute(.foregroundColor, value: Self.tentativeColor, range: drawn)
        if Self.underlinesTentative { storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.patternDot.union(.single).rawValue, range: drawn) }
    }

    /// The position in the plain text of a position in the text.
    func plainOffset(of location: Int) -> Int {
        guard let storage = textStorage else { return location }
        let end = min(location, storage.length)
        guard hasPills else { return end }
        return (plainText(storage.attributedSubstring(from: NSRange(location: 0, length: end))) as NSString).length
    }

    /// The position in the text of a position in the plain text; a pill is crossed whole.
    func location(ofPlainOffset offset: Int) -> Int {
        guard let storage = textStorage else { return offset }
        guard hasPills else { return min(offset, storage.length) }
        var location = 0
        var counted = 0
        while location < storage.length, counted < offset {
            if let pill = storage.attribute(.attachment, at: location, effectiveRange: nil) as? PlainTextAttachment {
                counted += (pill.plainText as NSString).length
            } else {
                counted += 1
            }
            location += 1
        }
        return location
    }
}

/// What the text says, with each pill as the `/name` it stands for.
private func plainText(_ text: NSAttributedString) -> String {
    var out = ""
    text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, range, _ in
        if let pill = value as? PlainTextAttachment {
            out += pill.plainText
        } else {
            out += (text.string as NSString).substring(with: range)
        }
    }
    return out
}
