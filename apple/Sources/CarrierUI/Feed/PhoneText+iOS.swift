#if os(iOS) // iOS only: UIKit text that can be selected, with its chips drawn by TextKit 2
import CarrierCore
import SwiftUI
import UIKit

/// Selectable text of an attributed string: a read-only `UITextView` that does not scroll, drawn by TextKit 2, with the code and the links on rounded boxes (`ChipFragment`).
/// It is the text of a message; its height is measured once for each text and width (`TextMeasure`) and the view is given it, so nothing lays out twice.
struct PhoneText: UIViewRepresentable {
    let text: NSAttributedString

    func makeUIView(context: Context) -> ChipTextView { .make() }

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

final class ChipTextView: UITextView, NSTextLayoutManagerDelegate {
    private(set) var shown: NSAttributedString?

    static func make() -> ChipTextView {
        let view = ChipTextView(usingTextLayoutManager: true)
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        // the links wear the colors the style gave them, not the system's blue and underline
        view.linkTextAttributes = [:]
        view.textLayoutManager?.delegate = view
        return view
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
            text.enumerateAttributes(in: covered) { attributes, range, _ in
                guard let fill = attributes[.chipFill] as? UIColor, let font = attributes[.font] as? UIFont else { return }
                let from = line.locationForCharacter(at: range.location).x
                let to = NSMaxRange(range) >= NSMaxRange(covered) ? line.typographicBounds.width : line.locationForCharacter(at: NSMaxRange(range)).x
                guard to > from else { return }
                // a box a line, measured from the baseline by the letters in it: the line's own box has the room between lines, and none under a `g`
                let baseline = line.typographicBounds.minY + line.glyphOrigin.y
                let box = CGRect(x: point.x + line.typographicBounds.minX + from, y: point.y + baseline - font.ascender, width: to - from, height: font.ascender - font.descender + 2)
                let path = UIBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0), cornerRadius: Tokens.Radius.small)
                context.setFillColor(fill.cgColor)
                context.addPath(path.cgPath)
                context.fillPath()
                if let edge = attributes[.chipStroke] as? UIColor {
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
