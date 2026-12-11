import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The text of a message the person sent, as the bubble shows it: each command it names as the pill it was in the box, each `code span` as the agent's own code is
/// drawn (on its box, without the backticks), and everything else as it was written: a `*` is a `*`, nothing else of Markdown is read.
struct SentMessageText: View {
    let text: String
    let commands: [ChatCommand]
    @Environment(\.pieceTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @AppStorage(Preference.chatTextSize) private var size
    @AppStorage(Preference.chatLineSpacing) private var spacing

    var body: some View {
        // read before the pills are made, so the text is drawn again when the set or the weight of the icons changes
        let _ = (IconAppearance.shared.set, IconAppearance.shared.weight)
        let points = ChatText.clamped(CGFloat(size))
        let style = MarkdownStyle(size: points, lineSpacing: spacing.extraOverNormal(forSize: points), accent: NSColor(theme.accent), dark: scheme == .dark, fileIcons: theme.fileIconSet)
        MarkdownText(text: Self.attributed(text, commands: commands, style: style), hugs: true)
    }


    @MainActor static func attributed(_ text: String, commands: [ChatCommand], style: MarkdownStyle) -> NSAttributedString {
        let ns = text as NSString
        let code = codeSpans(in: text)
        // a pill inside a code span is only code
        let pills = commandSpans(in: text, among: commands, ended: true).filter { pill in code.contains { NSIntersectionRange($0.range, pill.range).length > 0 } == false }
        let pieces = (code.map { (range: $0.range, mark: Mark.code($0.inner)) } + pills.map { (range: $0.range, mark: Mark.pill($0.command)) }).sorted { $0.range.location < $1.range.location }
        let out = NSMutableAttributedString()
        let plain = { (range: NSRange) in
            guard range.length > 0 else { return }
            out.append(style.inline(AttributedString(ns.substring(with: range)), files: false))
        }
        var from = 0
        for piece in pieces {
            plain(NSRange(location: from, length: piece.range.location - from))
            switch piece.mark {
            case .code(let inner):
                var run = AttributedString(ns.substring(with: inner))
                run.inlinePresentationIntent = .code
                out.append(style.inline(run, files: false))
            case .pill(let command):
                out.append(NSAttributedString(attachment: PillAttachment(command)))
            }
            from = NSMaxRange(piece.range)
        }
        plain(NSRange(location: from, length: ns.length - from))
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = style.lineSpacing
        out.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: out.length))
        return out
    }

    private enum Mark {
        case code(NSRange)
        case pill(ChatCommand)
    }
}
