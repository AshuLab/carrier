import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The text of a message the person sent, as the bubble shows it: each command it names as the pill it was in the box, each agent's tag as its pill, each
/// session's as a link with its current title, each `code span` as the agent's own code is drawn (on its box, without the backticks), and everything else as it
/// was written: a `*` is a `*`, nothing else of Markdown is read.
struct SentMessageText: View {
    let text: String
    let commands: [ChatCommand]
    /// The host of the session: the sessions and agents the tags name are its.
    let host: String
    var references: [MessageReference] = []
    var openSession: (String) -> Void = { _ in }
    @Environment(\.pieceTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @AppStorage(Preference.chatTextSize) private var size
    @AppStorage(Preference.chatLineSpacing) private var spacing

    var body: some View {
        // read before the pills are made, so the text is drawn again when the set or the weight of the icons changes
        let _ = (IconAppearance.shared.set, IconAppearance.shared.weight)
        let points = ChatText.clamped(CGFloat(size))
        let style = MarkdownStyle(size: points, lineSpacing: spacing.extraOverNormal(forSize: points), accent: NSColor(theme.accent), dark: scheme == .dark, fileIcons: theme.fileIconSet)
        let tags = referencePills(references, catalog: .of(host), host: host)
        MarkdownText(text: Self.attributed(text, commands: commands, references: tags, style: style), hugs: true, openSession: openSession)
            .task(id: references) { await ReferenceCatalog.of(host).fill(references) }
    }

    @MainActor static func attributed(_ text: String, commands: [ChatCommand], references: [ReferencePill] = [], style: MarkdownStyle) -> NSAttributedString {
        let ns = text as NSString
        let code = codeSpans(in: text)
        // a pill inside a code span is only code
        let outside = { (range: NSRange) in code.contains { NSIntersectionRange($0.range, range).length > 0 } == false }
        let pills = commandSpans(in: text, among: commands, ended: true).filter { outside($0.range) }
        let tags: [(range: NSRange, mark: Mark)] = referenceSpans(in: text, among: references.map(\.reference)).filter { outside($0.range) }.compactMap { span in
            references.last { $0.reference.token == span.reference.token }.map { (span.range, .reference($0)) }
        }
        let pieces = (code.map { (range: $0.range, mark: Mark.code($0.inner)) } + pills.map { (range: $0.range, mark: Mark.pill($0.command)) } + tags).sorted { $0.range.location < $1.range.location }
        let out = NSMutableAttributedString()
        let plain = { (range: NSRange) in
            guard range.length > 0 else { return }
            out.append(style.inline(AttributedString(ns.substring(with: range)), files: false))
        }
        var from = 0
        for piece in pieces where piece.range.location >= from {
            plain(NSRange(location: from, length: piece.range.location - from))
            switch piece.mark {
            case .code(let inner):
                var run = AttributedString(ns.substring(with: inner))
                run.inlinePresentationIntent = .code
                out.append(style.inline(run, files: false))
            case .pill(let command):
                out.append(NSAttributedString(attachment: PillAttachment(command)))
            case .reference(let pill):
                if let id = pill.reference.sessionId {
                    out.append(sessionTag(pill.label, id: id, style: style))
                } else {
                    out.append(NSAttributedString(attachment: PillAttachment(pill)))
                }
            }
            from = NSMaxRange(piece.range)
        }
        plain(NSRange(location: from, length: ns.length - from))
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = style.lineSpacing
        out.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: out.length))
        return out
    }

    /// The session icon and the title, which is a link that opens it.
    @MainActor private static func sessionTag(_ title: String, id: String, style: MarkdownStyle) -> NSAttributedString {
        let ink = MarkdownStyle.ink(accent: style.accent, dark: style.dark)
        let icon = NSTextAttachment()
        icon.image = IconImages.image(.message, bold: true).tinted(ink)
        icon.bounds = NSRect(x: 0, y: -2, width: style.size - 1, height: style.size - 1)
        let out = NSMutableAttributedString(attachment: icon)
        out.append(NSAttributedString(string: "\u{202F}"))
        out.addAttribute(.ornament, value: true, range: NSRange(location: 0, length: out.length))
        var link: [NSAttributedString.Key: Any] = [.font: NSFont.chat(style.size), .foregroundColor: ink, .underlineStyle: NSUnderlineStyle.single.rawValue]
        link[.link] = URL(string: "carrier-session:\(id)")
        out.append(NSAttributedString(string: title, attributes: link))
        return out
    }

    private enum Mark {
        case code(NSRange)
        case pill(ChatCommand)
        case reference(ReferencePill)
    }
}
