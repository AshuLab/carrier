import AppKit
import CarrierCore

/// What the box does for the blocks of code in it: the buttons of their opening line, the cursor over them, and the writing that opens, changes and takes one away.
extension PillTextView {
    /// The block of code whose opening line is under `point`, where its name is drawn and where its cross is.
    func codeHeaders() -> [(block: CodeBlock, line: NSRect, name: NSRect, cross: NSRect)] {
        guard let layout = layoutManager, let storage = textStorage, storage.length > 0 else { return [] }
        let inset = textContainerOrigin
        return codeBlocks(in: storage.string).compactMap { block in
            guard block.opening.location < storage.length else { return nil }
            let glyph = layout.glyphIndexForCharacter(at: block.opening.location)
            guard glyph < layout.numberOfGlyphs else { return nil }
            let line = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).offsetBy(dx: inset.x, dy: inset.y)
            guard line.isNull == false, line.isEmpty == false else { return nil }
            return (block, line, CodeBlockHeader.nameRect(of: CodeBlockStyle.label(of: block), in: line), CodeBlockHeader.crossRect(in: line))
        }
    }

    func codeHeader(at point: NSPoint) -> (block: CodeBlock, name: NSRect, cross: NSRect)? {
        codeHeaders().first { $0.line.contains(point) }.map { ($0.block, $0.name, $0.cross) }
    }

    /// The button of a block's opening line under `point`, if any.
    func control(at point: NSPoint) -> BlockControl? {
        for header in codeHeaders() {
            if header.name.contains(point) { return .name(header.block.opening.location) }
            if header.cross.contains(point) { return .cross(header.block.opening.location) }
        }
        return nil
    }

    /// The arrow over a button, the hand over an agent's tag (a click changes its model and reasoning), the text's beam back when the pointer leaves them, and the
    /// button lit while the pointer is on it.
    func fixCursor(for event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let found = control(at: point)
        if found != nil {
            showsArrow = true
            NSCursor.arrow.set()
        } else if pill(at: point)?.pill.reference.kind == .agent {
            showsArrow = true
            NSCursor.pointingHand.set()
        } else if showsArrow {
            showsArrow = false
            NSCursor.iBeam.set()
        }
        if let layout = layoutManager as? ChipLayoutManager, layout.hoveredControl != found {
            layout.hoveredControl = found
            needsDisplay = true
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self && area.userInfo?["codeControls"] != nil { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect], owner: self, userInfo: ["codeControls": true]))
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        fixCursor(for: event)
    }

    override func cursorUpdate(with event: NSEvent) {
        super.cursorUpdate(with: event)
        fixCursor(for: event)
    }

    override func mouseExited(with event: NSEvent) {
        showsArrow = false
        if let layout = layoutManager as? ChipLayoutManager, layout.hoveredControl != nil {
            layout.hoveredControl = nil
            needsDisplay = true
        }
        super.mouseExited(with: event)
    }

    /// The name of a block's language and its cross are buttons: the arrow over them, not the text's beam.
    override func resetCursorRects() {
        super.resetCursorRects()
        guard visibleRect.isNull == false, visibleRect.isEmpty == false else { return }
        for header in codeHeaders() {
            for rect in [header.name.intersection(visibleRect), header.cross.intersection(visibleRect)] where rect.isNull == false && rect.isEmpty == false {
                addCursorRect(rect, cursor: .arrow)
            }
        }
    }

    /// Writes what makes the three backticks just typed a block (the line for the code and the closing fence) after the caret, and keeps the caret before it.
    func openCodeBlock(_ insert: String, caretMove: Int) {
        let caret = selectedRange()
        allowsFenceEdits = true
        defer { allowsFenceEdits = false }
        guard shouldChangeText(in: caret, replacementString: insert) else { return }
        textStorage?.replaceCharacters(in: caret, with: NSAttributedString(string: insert, attributes: CommandTextView.attributes))
        didChangeText()
        setSelectedRange(NSRange(location: caret.location + caretMove, length: 0))
    }


    /// The block taken away: its lines stay in the text as the lines they are, and an empty one goes with its line.
    func unwrap(_ block: CodeBlock) {
        var range = block.range
        let ns = string as NSString
        if block.code.isEmpty, NSMaxRange(range) < ns.length, ns.character(at: NSMaxRange(range)) == 10 { range.length += 1 }
        let at = range.location
        change(range, to: block.code, fences: true)
        setSelectedRange(NSRange(location: min(at + (block.code as NSString).length, (string as NSString).length), length: 0))
    }

    /// Puts `text` in place of what is in `range` as one change the undo remembers; `fences` when it is the box that writes the fences.
    func change(_ range: NSRange, to text: String, fences: Bool = false) {
        allowsFenceEdits = fences
        defer { allowsFenceEdits = false }
        guard shouldChangeText(in: range, replacementString: text) else { return }
        textStorage?.replaceCharacters(in: range, with: text)
        didChangeText()
    }
}
