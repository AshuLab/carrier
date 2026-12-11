import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// A long text pasted into the box, as a card in the text where it was pasted. In the text the box holds it is its block (`pastedBlock`), on lines of its own, so the
/// message goes with it where it was written and the person's words around it keep their order.
final class PasteAttachment: PlainTextAttachment {
    /// What was pasted.
    let pasted: String
    let summary: PasteSummary

    /// A text pasted now.
    convenience init(pasting text: String) {
        self.init(block: pastedBlock(text), pasted: text)
    }

    /// A block that was already in the text.
    init(block: String, pasted: String) {
        self.pasted = pasted
        summary = PasteSummary(pasted)
        super.init(plainText: block)
        attachmentCell = PasteCell(self)
    }

    required init?(coder: NSCoder) { fatalError("a pasted text is not stored") }

    /// The card's place in a line, as `NSTextAttachmentCell` gives it: as wide as the line up to `PasteCell.widest`, and its bottom a little under the baseline.
    static let height: CGFloat = 44
}

/// The card: the icon of a log on its tile, "Pasted text" and what it holds, and at the right "Expand" and a cross. A click on it opens the text to read and edit.
final class PasteCell: NSTextAttachmentCell {
    static let widest: CGFloat = 440
    /// The cross at the right that takes the card out of the text, from the right edge of the card.
    static let crossSize: CGFloat = 18
    static let edge: CGFloat = 8

    private let card: PasteAttachment

    init(_ card: PasteAttachment) {
        self.card = card
        super.init(imageCell: nil)
    }

    required init(coder: NSCoder) { fatalError("a pasted text is not stored") }

    /// Where the cross is in a card drawn in `frame`.
    static func cross(in frame: NSRect) -> NSRect {
        NSRect(x: frame.maxX - edge - crossSize, y: frame.midY - crossSize / 2, width: crossSize, height: crossSize)
    }

    override func cellSize() -> NSSize { NSSize(width: Self.widest, height: PasteAttachment.height) }

    override func cellBaselineOffset() -> NSPoint { NSPoint(x: 0, y: -8) }

    override func cellFrame(for textContainer: NSTextContainer, proposedLineFragment lineFrag: NSRect, glyphPosition position: NSPoint, characterIndex charIndex: Int) -> NSRect {
        NSRect(x: 0, y: cellBaselineOffset().y, width: min(lineFrag.width - position.x, Self.widest), height: PasteAttachment.height)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?) {
        let box = cellFrame.insetBy(dx: 0.5, dy: 0.5)
        let shape = NSBezierPath(roundedRect: box, xRadius: Tokens.Radius.card, yRadius: Tokens.Radius.card)
        NSColor.labelColor.withAlphaComponent(0.06).setFill()
        shape.fill()
        NSColor.labelColor.withAlphaComponent(0.14).setStroke()
        shape.stroke()

        let tile = NSRect(x: box.minX + 5, y: box.midY - 16, width: 32, height: 32)
        let tileShape = NSBezierPath(roundedRect: tile, xRadius: Tokens.Radius.tile, yRadius: Tokens.Radius.tile)
        NSColor(Color(Tokens.Attachment.log)).setFill()
        tileShape.fill()
        let glyph = MainActor.assumeIsolated { IconImages.image(.fileText, bold: true).tinted(.white) }
        glyph.draw(in: NSRect(x: tile.midX - 7.5, y: tile.midY - 7.5, width: 15, height: 15))

        let cross = Self.cross(in: box)
        let textLeft = tile.maxX + 10
        let expand = NSAttributedString(string: Copy.dictationExpand(), attributes: [.font: NSFont.scaled(12), .foregroundColor: NSColor.secondaryLabelColor])
        let expandSize = expand.size()
        let expandLeft = cross.minX - 10 - expandSize.width
        expand.draw(at: NSPoint(x: expandLeft, y: box.midY - expandSize.height / 2))
        let room = max(0, expandLeft - 10 - textLeft)
        let title = NSAttributedString(string: Copy.dictationPastedText(), attributes: [.font: NSFont.scaled(12.5, weight: .semibold), .foregroundColor: NSColor.labelColor])
        let stats = NSAttributedString(string: card.summary.stats, attributes: [.font: NSFont.scaled(11), .foregroundColor: NSColor.secondaryLabelColor])
        // the lines a flipped view draws from the top: the stats under the title; each cut at the room it has
        let heights = (title.size().height, stats.size().height)
        let top = box.midY - (heights.0 + heights.1) / 2
        title.draw(with: NSRect(x: textLeft, y: top, width: room, height: heights.0), options: [.truncatesLastVisibleLine, .usesLineFragmentOrigin])
        stats.draw(with: NSRect(x: textLeft, y: top + heights.0, width: room, height: heights.1), options: [.truncatesLastVisibleLine, .usesLineFragmentOrigin])

        let disc = NSBezierPath(ovalIn: cross)
        NSColor.labelColor.withAlphaComponent(0.14).setFill()
        disc.fill()
        let mark = MainActor.assumeIsolated { IconImages.image(.close, bold: false).tinted(.secondaryLabelColor) }
        mark.draw(in: cross.insetBy(dx: 5, dy: 5))
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?, characterIndex charIndex: Int, layoutManager: NSLayoutManager) {
        draw(withFrame: cellFrame, in: controlView)
    }

    override func wantsToTrackMouse() -> Bool { false }
}

/// The paragraphs of a text that hold a card are as tall as the card, the others have the fixed line height of the box.
func styleCards(in text: NSMutableAttributedString) {
    let whole = NSRange(location: 0, length: text.length)
    text.addAttribute(.paragraphStyle, value: CommandTextView.attributes[.paragraphStyle] as Any, range: whole)
    let tall = NSMutableParagraphStyle()
    tall.paragraphSpacing = 2
    tall.paragraphSpacingBefore = 2
    text.enumerateAttribute(.attachment, in: whole) { value, range, _ in
        guard value is PasteAttachment else { return }
        text.addAttribute(.paragraphStyle, value: tall, range: (text.string as NSString).paragraphRange(for: range))
    }
}

/// A card opened for reading and editing, in a popover under it: what is edited goes into the card when the popover closes, and a text emptied takes the card out.
@MainActor final class CardEditing: NSObject, NSPopoverDelegate {
    let popover = NSPopover()
    private let edit: PastedTextEdit
    private let original: String
    private let index: Int
    private weak var view: PillTextView?

    init(card: PasteAttachment, index: Int, view: PillTextView) {
        edit = PastedTextEdit(text: card.pasted)
        original = card.pasted
        self.index = index
        self.view = view
        super.init()
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: PastedTextEditor(edit: edit) { [weak self] in
            self?.edit.text = ""
            self?.popover.close()
        })
    }

    func show(from frame: NSRect) {
        guard let view else { return }
        popover.show(relativeTo: frame, of: view, preferredEdge: .maxY)
    }

    func popoverDidClose(_ notification: Notification) {
        guard edit.text != original else { return }
        view?.replaceCard(at: index, with: edit.text)
    }
}
