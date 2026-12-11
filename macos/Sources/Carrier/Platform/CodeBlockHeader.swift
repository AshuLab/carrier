import AppKit
import CarrierUI

/// One of the two buttons on the opening line of a block, by where the block opens: its language (opens the list) and its cross (takes the block away).
enum BlockControl: Equatable {
    case name(Int)
    case cross(Int)
}

/// The opening line of a block, drawn: the language with its file icon and a chevron on a pill that lights under the pointer, and at the other end the system's clear
/// symbol. The same rectangles are where a click and the cursor look.
enum CodeBlockHeader {
    private static let icon: CGFloat = 14
    private static let pad: CGFloat = 6

    private static func title(_ label: BlockLabel, hovered: Bool) -> NSAttributedString {
        NSAttributedString(string: label.name, attributes: [.font: NSFont.scaled(12), .foregroundColor: hovered ? NSColor.labelColor : NSColor.secondaryLabelColor])
    }

    /// The pill of the language in the opening line drawn in `line`: the icon, the name and the chevron, with air around them.
    static func nameRect(of label: BlockLabel, in line: NSRect) -> NSRect {
        let width = icon + 6 + title(label, hovered: false).size().width + 4 + 8
        return NSRect(x: line.minX + CodeBlockStyle.indent - pad, y: line.midY - 11, width: width + 2 * pad, height: 22)
    }

    /// The cross at the other end: as far from the edge as the icon is at this one, on the line's middle.
    static func crossRect(in line: NSRect) -> NSRect {
        NSRect(x: line.maxX - CodeBlockStyle.indent - 8 - 11, y: line.midY - 11, width: 22, height: 22)
    }

    static func draw(_ label: BlockLabel, in line: NSRect, hovering: BlockControl?, at opening: Int) {
        let nameLit = hovering == .name(opening)
        let crossLit = hovering == .cross(opening)
        let pill = nameRect(of: label, in: line)
        if nameLit {
            NSColor.labelColor.withAlphaComponent(0.1).setFill()
            NSBezierPath(roundedRect: pill, xRadius: 6, yRadius: 6).fill()
        }
        let text = title(label, hovered: nameLit)
        let size = text.size()
        var left = pill.minX + pad
        // the icon the app gives the files of the language, in the set the person chose
        if let image = MainActor.assumeIsolated({ FileTypeImage.image(label.file) }) {
            image.draw(in: NSRect(x: left, y: line.midY - icon / 2, width: icon, height: icon))
            left += icon + 6
        }
        text.draw(at: NSPoint(x: left, y: line.midY - size.height / 2))
        let chevron = MainActor.assumeIsolated { IconImages.image(.chevronDown, bold: true).tinted(nameLit ? .labelColor : .secondaryLabelColor) }
        chevron.draw(in: NSRect(x: left + size.width + 4, y: line.midY - 4, width: 8, height: 8))

        let cross = crossRect(in: line)
        if crossLit {
            NSColor.labelColor.withAlphaComponent(0.1).setFill()
            NSBezierPath(ovalIn: cross).fill()
        }
        let look = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular).applying(NSImage.SymbolConfiguration(hierarchicalColor: crossLit ? .labelColor : .secondaryLabelColor))
        if let mark = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil)?.withSymbolConfiguration(look) {
            mark.draw(in: NSRect(x: cross.midX - mark.size.width / 2, y: cross.midY - mark.size.height / 2, width: mark.size.width, height: mark.size.height))
        }
    }
}
