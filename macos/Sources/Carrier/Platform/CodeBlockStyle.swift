import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

extension NSAttributedString.Key {
    /// A run drawn on a box the width of the text, with round corners: a block of code in the message box.
    static let blockFill = NSAttributedString.Key("carrier.blockFill")
    /// On the opening line of a block: the name of its language and the file whose icon it has, which the layout draws there (with a chevron) in place of the fence.
    static let blockLabel = NSAttributedString.Key("carrier.blockLabel")
}

/// What a block's opening line says in place of the fence.
struct BlockLabel: Hashable {
    let name: String
    /// A file name with the icon of the language.
    let file: String
}

/// How the blocks of code the person writes look in the message box. The text stays what was typed (the fences and the word after the first are in it); the box
/// draws the lines between them as code on a block, the opening line as the name of the language to pick (with a cross that takes the block away), and the closing
/// line as the end of the block. The fences are never drawn nor edited: the caret does not stop on them and an edit that would break one is refused.
enum CodeBlockStyle {
    static let headerHeight: CGFloat = 30
    static let lineHeight: CGFloat = 20
    static let indent: CGFloat = 12
    /// The closing line is a whole line tall, so that the caret of the line after a block has a line's height (it takes the height of the line before); the box covers its top `footerCovered`.
    static let footerHeight: CGFloat = 22
    static let footerCovered: CGFloat = 10

    private static func color(_ kind: CodeTokenKind) -> NSColor {
        switch kind {
        case .plain: .labelColor
        case .prompt: .secondaryLabelColor
        case .keyword: NSColor(Color(Tokens.Syntax.keyword))
        case .string: NSColor(Color(Tokens.Syntax.string))
        case .number: NSColor(Color(Tokens.Syntax.number))
        case .comment: NSColor(Color(Tokens.Syntax.comment))
        case .function: NSColor(Color(Tokens.Syntax.function))
        case .type: NSColor(Color(Tokens.Syntax.type))
        }
    }

    /// What the opening line of `block` says: its language by name, "Plain text" when it names none.
    static func label(of block: CodeBlock) -> BlockLabel {
        guard let info = block.language else { return BlockLabel(name: Copy.composerPlainText(), file: codeLanguageFile(nil)) }
        let language = fenceInfo(info).language
        return BlockLabel(name: codeLanguageName(language, resolved: codeLanguage(language)), file: codeLanguageFile(info))
    }

    private static func style(height: CGFloat, indented: Bool, before: CGFloat = 0, after: CGFloat = 0) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = height
        style.maximumLineHeight = height
        style.paragraphSpacingBefore = before
        style.paragraphSpacing = after
        if indented {
            style.firstLineHeadIndent = indent
            style.headIndent = indent
            style.tailIndent = -indent
        }
        return style
    }

    /// Puts the look of the blocks in `blocks` on `text`, which has the box's own attributes at this point.
    static func apply(_ blocks: [CodeBlock], to text: NSMutableAttributedString) {
        let font = NSFont.scaledMono(13)
        let fill = NSColor.labelColor.withAlphaComponent(0.06)
        let string = text.string as NSString
        for block in blocks {
            text.addAttribute(.blockFill, value: fill, range: block.range)
            text.addAttribute(.font, value: font, range: block.range)
            let bodyStart = min(NSMaxRange(block.opening) + 1, block.closing.location)
            let body = NSRange(location: bodyStart, length: block.closing.location - bodyStart)
            // the opening line says the name of the language, and the fence is not drawn
            let atStart = block.range.location == 0
            let header = NSRange(location: block.opening.location, length: bodyStart - block.opening.location)
            text.addAttribute(.foregroundColor, value: NSColor.clear, range: block.opening)
            text.addAttribute(.blockLabel, value: label(of: block), range: block.opening)
            text.addAttribute(.paragraphStyle, value: style(height: headerHeight, indented: true, before: atStart ? 0 : 6), range: header)
            if body.length > 0 {
                text.addAttribute(.paragraphStyle, value: style(height: lineHeight, indented: true), range: body)
                let tokens = codeTokens(block.code, language: resolvedCodeLanguage(fenceInfo(block.language ?? "").language, code: block.code))
                var at = block.body.location
                for token in tokens {
                    let length = (token.text as NSString).length
                    text.addAttribute(.foregroundColor, value: color(token.kind), range: NSRange(location: at, length: length))
                    at += length
                }
            }
            let closing = string.paragraphRange(for: block.closing)
            text.addAttribute(.foregroundColor, value: NSColor.clear, range: block.closing)
            text.addAttribute(.paragraphStyle, value: style(height: footerHeight, indented: true), range: closing)
            // the empty line a block at the end of the text leaves takes the look of the last character: the box's own, not the footer's
            if NSMaxRange(closing) == text.length, NSMaxRange(closing) > block.closing.location + block.closing.length {
                text.addAttribute(.paragraphStyle, value: CommandTextView.attributes[.paragraphStyle] as Any, range: NSRange(location: text.length - 1, length: 1))
            }
        }
    }
}

/// The list of languages open under a block's name: the one picked is written after the opening fence of the block (none, for plain text, takes the word away).
@MainActor final class LanguagePicking: NSObject {
    let popover = NSPopover()

    init(block: CodeBlock, view: PillTextView) {
        super.init()
        popover.behavior = .transient
        let current = block.language.flatMap { fenceInfo($0).language }.flatMap(codeLanguage)
        popover.contentViewController = NSHostingController(rootView: CodeLanguagePicker(current: current) { [weak self, weak view] fence in
            self?.popover.close()
            view?.change(block.languageRange, to: fence, fences: true)
        })
        self.view = view
    }

    private weak var view: PillTextView?

    func show(from frame: NSRect) {
        guard let view else { return }
        popover.show(relativeTo: frame, of: view, preferredEdge: .maxY)
    }
}
