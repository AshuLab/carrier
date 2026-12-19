#if os(iOS) // iOS only: UIKit text that can be selected, with its chips drawn by TextKit 2
import CarrierCore
import SwiftUI
import UIKit

/// Selectable text of an attributed string: a read-only `UITextView` that does not scroll, drawn by TextKit 2, with the code and the links on rounded boxes (`ChipFragment`).
/// It is the text of a message; its height is measured once for each text and width (`TextMeasure`) and the view is given it, so nothing lays out twice.
struct PhoneText: UIViewRepresentable {
    let text: NSAttributedString

    func makeUIView(context: Context) -> ChipTextView { ChipTextViewPool.take() }

    static func dismantleUIView(_ view: ChipTextView, coordinator: ()) { ChipTextViewPool.give(view) }

    func updateUIView(_ view: ChipTextView, context: Context) { view.show(text) }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ChipTextView, context: Context) -> CGSize? {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 10_000
        return CGSize(width: width, height: TextMeasure.height(of: text, width: width))
    }
}

/// The heights of the texts that were measured, by the text itself (the one the style made, kept as it is: an equal text made again is measured again) and its width. A text that is gone is not asked again, so it only stays while it may be.
@MainActor enum TextMeasure {
    private static let view = ChipTextView.make()
    private static var known: [ObjectIdentifier: (text: NSAttributedString, heights: [CGFloat: CGFloat])] = [:]
    private static let capacity = 2_000
    /// How many were laid out and not found, for the measures.
    static private(set) var measured = 0

    static func height(of text: NSAttributedString, width: CGFloat) -> CGFloat {
        let id = ObjectIdentifier(text)
        if let height = known[id]?.heights[width] { return height }
        measured += 1
        view.show(text)
        let height = ceil(view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height * UIScreen.main.scale) / UIScreen.main.scale
        if known.count > capacity { known.removeAll(keepingCapacity: true) }
        known[id, default: (text, [:])].heights[width] = height
        return height
    }
}

/// The text views that are not in use. A UITextView on TextKit 2 takes milliseconds to make, which a frame that scrolls a message in cannot spare, so the ones of the messages that went off screen wait here and `warm` makes a few more between frames.
@MainActor enum ChipTextViewPool {
    private static var free: [ChipTextView] = []
    private static let capacity = 12
    private static var warming = false

    static func take() -> ChipTextView { free.popLast() ?? .make() }

    static func give(_ view: ChipTextView) {
        view.reset()
        if free.count < capacity { free.append(view) }
    }

    /// Makes views up to a number, one each turn of the run loop, so no turn takes more than one.
    static func warm(to count: Int = 8) {
        guard warming == false, free.count < count else { return }
        warming = true
        DispatchQueue.main.async {
            warming = false
            free.append(.make())
            warm(to: count)
        }
    }
}

final class ChipTextView: UITextView, NSTextLayoutManagerDelegate {
    private(set) var shown: NSAttributedString?

    static func make() -> ChipTextView {
        let view = ChipTextView(usingTextLayoutManager: true)
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        // a tap on the status bar scrolls the one view that asks for it: the feed, not each of its texts
        view.scrollsToTop = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        // the links wear the colors the style gave them, not the system's blue and underline
        view.linkTextAttributes = [:]
        view.textLayoutManager?.delegate = view
        return view
    }

    /// Out of use: out of any view, and the next text is set whole (which clears what was selected). Its old text is left in it: taking it out lays the view out again.
    func reset() {
        if isFirstResponder { resignFirstResponder() }
        removeFromSuperview()
        shown = nil
    }

    /// The same text again is left alone, so what the person has selected stays selected.
    func show(_ text: NSAttributedString) {
        guard shown !== text else { return }
        shown = text
        attributedText = text
    }

    /// What is selected as the agent wrote it: the boxes' air, the icons and the arrows of links are left out.
    var selectedWords: String {
        guard let shown, selectedRange.length > 0 else { return "" }
        var words = ""
        shown.enumerateAttribute(.ornament, in: selectedRange) { ornament, range, _ in
            guard ornament == nil else { return }
            words += (shown.string as NSString).substring(with: range)
        }
        return words.replacingOccurrences(of: "\u{2028}", with: "\n")
    }

    override func copy(_ sender: Any?) {
        UIPasteboard.general.string = selectedWords
    }

    func textLayoutManager(_ manager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation, in element: NSTextElement) -> NSTextLayoutFragment {
        ChipFragment(textElement: element, range: element.elementRange)
    }
}

/// A paragraph that draws the boxes behind its inline code and links before its text.
final class ChipFragment: NSTextLayoutFragment {
    /// The boxes stand a little out of the lines they are on.
    private static let room: CGFloat = 4

    override var renderingSurfaceBounds: CGRect { super.renderingSurfaceBounds.insetBy(dx: -Self.room, dy: -Self.room) }

    override func draw(at point: CGPoint, in context: CGContext) {
        for line in textLineFragments {
            let text = line.attributedString
            let covered = line.characterRange
            text.enumerateAttribute(.chipBox, in: covered) { chip, range, _ in
                guard chip != nil, let fill = text.attribute(.chipFill, at: range.location, effectiveRange: nil) as? UIColor else { return }
                // the tallest letters in it: the air at its ends is a smaller font, and it is the same box
                var ascender: CGFloat = 0, descender: CGFloat = 0
                text.enumerateAttribute(.font, in: range) { font, _, _ in
                    guard let font = font as? UIFont else { return }
                    ascender = max(ascender, font.ascender)
                    descender = min(descender, font.descender)
                }
                let from = line.locationForCharacter(at: range.location).x
                let to = NSMaxRange(range) >= NSMaxRange(covered) ? line.typographicBounds.width : line.locationForCharacter(at: NSMaxRange(range)).x
                guard to > from else { return }
                // a box a line, measured from the baseline by the letters in it: the line's own box has the room between lines, and none under a `g`
                let baseline = line.typographicBounds.minY + line.glyphOrigin.y
                let box = CGRect(x: point.x + line.typographicBounds.minX + from, y: point.y + baseline - ascender, width: to - from, height: ascender - descender + 2)
                let path = UIBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0), cornerRadius: Tokens.Radius.small)
                context.setFillColor(fill.cgColor)
                context.addPath(path.cgPath)
                context.fillPath()
                if let edge = text.attribute(.chipStroke, at: range.location, effectiveRange: nil) as? UIColor {
                    context.setStrokeColor(edge.cgColor)
                    context.setLineWidth(1)
                    context.addPath(path.cgPath)
                    context.strokePath()
                }
            }
        }
        super.draw(at: point, in: context)
    }
}
#endif
