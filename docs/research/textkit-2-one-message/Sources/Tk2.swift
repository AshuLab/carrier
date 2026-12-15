import AppKit

// The same view over TextKit 2: an `NSTextView` made with a text layout manager, and layout fragments of our own that draw what `TodayLayoutManager` draws in
// `drawBackground`. Nothing here names `layoutManager` (the layout manager of TextKit 1) nor a container's: touching either sends the view back to TextKit 1 for good.

final class Hover {
    nonisolated(unsafe) var link: NSRange?
}

final class Tk2View: NSTextView, NSTextLayoutManagerDelegate {
    let hover = Hover()
    var onLink: (Any, Int) -> Void = { _, _ in }

    static func make() -> Tk2View {
        let view = Tk2View(usingTextLayoutManager: true)
        view.textLayoutManager?.delegate = view
        view.textContainer?.lineFragmentPadding = 0
        view.isEditable = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.linkTextAttributes = [.cursor: NSCursor.pointingHand]
        return view
    }

    var storage: NSTextStorage { textContentStorage!.textStorage! }

    func show(_ text: NSAttributedString) {
        guard storage.isEqual(to: text) == false else { return }
        storage.setAttributedString(text)
        hover.link = nil
    }

    func textLayoutManager(_ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: NSTextLocation, in textElement: NSTextElement) -> NSTextLayoutFragment {
        // a paragraph with nothing to draw around it is the system's fragment
        guard let paragraph = (textElement as? NSTextParagraph)?.attributedString, paragraph.hasBoxes else {
            return NSTextLayoutFragment(textElement: textElement, range: textElement.elementRange)
        }
        let fragment = ChipFragment(textElement: textElement, range: textElement.elementRange)
        fragment.owner = self
        return fragment
    }

    /// The size the text takes at `width` (nil: the width of its longest line), from its layout: laid out once, and the view draws from the same one.
    func fitting(width: CGFloat?) -> CGSize {
        guard let lm = textLayoutManager, let container = textContainer else { return .zero }
        container.size = CGSize(width: width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        lm.ensureLayout(for: lm.documentRange)
        let used = lm.usageBoundsForTextContainer
        return CGSize(width: width ?? ceil(used.width) + 1, height: ceil(used.height) + lm.hangOfLastLine)
    }

    var selectedWords: String {
        var words = ""
        let storage = self.storage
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

    /// The link under the pointer in a stronger tint.
    func light(at point: NSPoint?) {
        guard let lm = textLayoutManager, let cs = textContentStorage else { return }
        nonisolated(unsafe) var link: NSRange?
        if let point, storage.length > 0, let fragment = lm.textLayoutFragment(for: point), let start = fragment.textElement?.elementRange?.location {
            let offset = cs.offset(from: cs.documentRange.location, to: start)
            let local = CGPoint(x: point.x - fragment.layoutFragmentFrame.minX, y: point.y - fragment.layoutFragmentFrame.minY)
            for line in fragment.textLineFragments where line.typographicBounds.contains(local) {
                let inLine = CGPoint(x: local.x - line.typographicBounds.minX, y: local.y - line.typographicBounds.minY)
                let index = line.characterIndex(for: inLine)
                let next = min(index + 1, NSMaxRange(line.characterRange))
                let left = line.typographicBounds.minX + line.locationForCharacter(at: index).x
                let right = next == NSMaxRange(line.characterRange) ? line.typographicBounds.maxX : line.typographicBounds.minX + line.locationForCharacter(at: next).x
                var range = NSRange()
                if local.x >= left, local.x <= right, storage.attribute(.link, at: offset + index, effectiveRange: &range) != nil { link = range }
            }
        }
        guard hover.link != link else { return }
        hover.link = link
        // the fragments read the state when they draw, so they need drawing again and no layout: the views of the fragments on screen are marked
        redraw(self)
    }

    private func redraw(_ view: NSView) {
        for sub in view.subviews { sub.needsDisplay = true; redraw(sub) }
    }

    /// Where a character is, in the view: to put the pointer on it.
    func point(ofCharacter index: Int) -> NSPoint? {
        guard let lm = textLayoutManager, let cs = textContentStorage, let from = cs.location(cs.documentRange.location, offsetBy: index), let to = cs.location(from, offsetBy: 1) else { return nil }
        var found: NSPoint?
        lm.enumerateTextSegments(in: NSTextRange(location: from, end: to)!, type: .standard, options: []) { _, frame, _, _ in
            found = NSPoint(x: frame.midX, y: frame.midY)
            return false
        }
        return found
    }
}

extension NSAttributedString {
    var hasBoxes: Bool {
        var has = false
        for key in [NSAttributedString.Key.chipFill, .blockFill, .blockLabel] where has == false {
            enumerateAttribute(key, in: NSRange(location: 0, length: length), options: .longestEffectiveRangeNotRequired) { value, _, stop in if value != nil { has = true; stop.pointee = true } }
        }
        return has
    }
}

extension NSTextLayoutManager {
    /// A box on the last line hangs a little under it; a text without one is as tall as its lines.
    var hangOfLastLine: CGFloat {
        var hang: CGFloat = 0
        enumerateTextLayoutFragments(from: documentRange.endLocation, options: [.reverse, .ensuresLayout]) { fragment in
            if let paragraph = (fragment.textElement as? NSTextParagraph)?.attributedString, let line = fragment.textLineFragments.last {
                paragraph.enumerateAttribute(.chipFill, in: line.characterRange) { value, _, _ in if value != nil { hang = 2 } }
            }
            return false
        }
        return hang
    }
}

final class ChipFragment: NSTextLayoutFragment {
    weak var owner: Tk2View?

    private var containerWidth: CGFloat { textLayoutManager?.textContainer?.size.width ?? layoutFragmentFrame.width }

    /// The box of a block is as wide as the container and a chip hangs a little under its line: both are outside the lines' own bounds.
    override var renderingSurfaceBounds: CGRect {
        let own = super.renderingSurfaceBounds
        return own.union(CGRect(x: -layoutFragmentFrame.minX, y: -8, width: max(containerWidth, own.width), height: layoutFragmentFrame.height + 16))
    }

    private var start: Int {
        guard let cs = textLayoutManager?.textContentManager as? NSTextContentStorage, let at = textElement?.elementRange?.location else { return 0 }
        return cs.offset(from: cs.documentRange.location, to: at)
    }

    override func draw(at point: CGPoint, in context: CGContext) {
        guard let paragraph = (textElement as? NSTextParagraph)?.attributedString else { return super.draw(at: point, in: context) }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        drawBlock(paragraph, at: point)
        drawChips(paragraph, at: point)
        NSGraphicsContext.restoreGraphicsState()
        super.draw(at: point, in: context)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        if let label = paragraph.attribute(.blockLabel, at: 0, effectiveRange: nil) as? BlockLabel, let line = textLineFragments.first {
            Header.draw(label, in: NSRect(x: point.x, y: point.y + line.typographicBounds.minY, width: containerWidth, height: line.typographicBounds.height))
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawChips(_ paragraph: NSAttributedString, at point: CGPoint) {
        let hovered = owner?.hover.link
        let first = start
        paragraph.enumerateAttribute(.chipFill, in: NSRange(location: 0, length: paragraph.length)) { value, range, _ in
            guard let fill = value as? NSColor, let font = paragraph.attribute(.font, at: min(range.location + 1, NSMaxRange(range) - 1), effectiveRange: nil) as? NSFont else { return }
            let lit = hovered.map { NSIntersectionRange($0, NSRange(location: first + range.location, length: range.length)).length > 0 } ?? false
            let edge = paragraph.attribute(.chipStroke, at: range.location, effectiveRange: nil) as? NSColor
            for line in textLineFragments {
                let part = NSIntersectionRange(line.characterRange, range)
                guard part.length > 0 else { continue }
                let bounds = line.typographicBounds
                let left = bounds.minX + line.locationForCharacter(at: part.location).x
                let right = bounds.minX + (NSMaxRange(part) >= NSMaxRange(line.characterRange) ? bounds.width : line.locationForCharacter(at: NSMaxRange(part)).x)
                let baseline = bounds.minY + line.glyphOrigin.y
                let box = NSRect(x: left, y: baseline - font.ascender, width: right - left, height: font.ascender - font.descender + 2)
                Recorder.note(lit ? "chip-lit" : "chip", box.offsetBy(dx: layoutFragmentFrame.minX, dy: layoutFragmentFrame.minY))
                let path = NSBezierPath(roundedRect: box.offsetBy(dx: point.x, dy: point.y).insetBy(dx: 0.5, dy: 0), xRadius: 5, yRadius: 5)
                (lit ? fill.withAlphaComponent(min(1, fill.alphaComponent * 3)) : fill).setFill()
                path.fill()
                if let edge {
                    edge.setStroke()
                    path.stroke()
                }
            }
        }
    }

    /// A block's box is drawn a slice by each of its paragraphs: the first has the top corners, the last the bottom ones and only its top `footerCovered`.
    private func drawBlock(_ paragraph: NSAttributedString, at point: CGPoint) {
        guard let fill = paragraph.attribute(.blockFill, at: 0, effectiveRange: nil) as? NSColor, let storage = owner?.storage else { return }
        let first = start
        var block = NSRange()
        storage.attribute(.blockFill, at: first, longestEffectiveRange: &block, in: NSRange(location: 0, length: storage.length))
        let opens = block.location >= first
        let closes = NSMaxRange(block) <= first + paragraph.length
        let frame = layoutFragmentFrame
        let slice = NSRect(x: -frame.minX, y: 0, width: containerWidth, height: closes ? min(frame.height, CodeStyle.footerCovered) : frame.height)
        Recorder.note("block", slice.offsetBy(dx: frame.minX, dy: frame.minY))
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: slice.offsetBy(dx: point.x, dy: point.y)).addClip()
        let box = NSRect(x: slice.minX, y: opens ? 0 : -8, width: slice.width, height: slice.height + (opens ? 0 : 8) + (closes ? 0 : 8)).offsetBy(dx: point.x, dy: point.y)
        fill.setFill()
        NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}
