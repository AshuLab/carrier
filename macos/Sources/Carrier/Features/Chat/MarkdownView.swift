import CarrierCore
import CarrierUI
import SwiftUI

/// An agent's text: its lines, headings and lists run together as one text, so a drag selects across them (separate texts select only within themselves), and
/// code, tables, quotes, alerts, details and formulas are views of their own between those, which a selection does not cross.
struct MarkdownView: View {
    let text: String
    /// The whole message quieter.
    var dim = false
    /// False while it is being written: it changes on every update, so it is read each time and not remembered.
    var ended = true

    var body: some View {
        let signpost = Signposts.render.beginInterval("markdown", id: Signposts.render.makeSignpostID())
        let blocks = MarkdownMemory.shared.blocks(of: text, ended: ended)
        Signposts.render.endInterval("markdown", signpost, "\(text.utf8.count) bytes")
        return MarkdownBlocksView(blocks: blocks, dim: dim).chatText()
    }
}

/// The blocks of a message, or of what is inside one of them (a quote, an alert, the body of details).
private struct MarkdownBlocksView: View {
    @Environment(\.pieceTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.workingFolder) private var folder
    @Environment(\.workingHost) private var host
    @Environment(\.fileExplorer) private var explorer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Preference.chatTextSize) private var size
    @AppStorage(Preference.chatLineSpacing) private var spacing
    let blocks: [MarkdownBlock]
    let dim: Bool

    private enum Segment {
        case text([MarkdownBlock])
        case block(MarkdownBlock)
    }

    private var segments: [Segment] {
        var segments: [Segment] = []
        var run: [MarkdownBlock] = []
        func close() {
            // a gap at either end of a text is room the views around it already leave
            while run.first == .gap { run.removeFirst() }
            while run.last == .gap { run.removeLast() }
            if run.isEmpty == false { segments.append(.text(run)) }
            run = []
        }
        for block in blocks {
            switch block {
            case .line, .heading, .bullet, .task, .numbered, .footnote, .gap:
                run.append(block)
            default:
                close()
                segments.append(.block(block))
            }
        }
        close()
        return segments
    }

    private var style: MarkdownStyle {
        let points = ChatText.clamped(CGFloat(size))
        return MarkdownStyle(size: points, lineSpacing: spacing.extra(forSize: points), accent: NSColor(theme.accent), dark: scheme == .dark, dim: dim, fileIcons: theme.fileIconSet, links: explorer?.links, host: host)
    }

    var body: some View {
        let style = style
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                switch segment {
                case .text(let run): ReplyableText(text: style.paragraphs(run), openFile: opensFile)
                case .block(let block): view(of: block, style: style)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A click on a file the text names: what it does is `fileLinkAction`'s.
    private var opensFile: (String, FileLinkClick) -> Void {
        { [explorer, host, folder, reduceMotion] name, click in
            guard let explorer else { return }
            performFileLink(name, click, explorer: explorer, host: host, folder: folder, animated: reduceMotion == false)
        }
    }

    @ViewBuilder private func view(of block: MarkdownBlock, style: MarkdownStyle) -> some View {
        switch block {
        case .code(let language, let file, let code, let level):
            CodeBlockView(language: language, file: file, code: code).padding(.leading, CGFloat(level) * style.step)
        case .mermaid(let source, let level):
            MermaidBlockView(source: source).padding(.leading, CGFloat(level) * style.step)
        case .table(let table):
            MarkdownTableView(table: table, style: style, openFile: opensFile)
        case .quote(let inside):
            HStack(alignment: .top, spacing: Tokens.Space.s10) {
                Capsule().fill(Color.secondary.opacity(0.4)).frame(width: 3)
                nested(inside, dim: true)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.vertical, Tokens.Space.s2)
        case .alert(let alert, let inside):
            let tint = Self.tint(of: alert)
            VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                Text(alert.title()).scaledFont(11.5, weight: .semibold).foregroundStyle(tint)
                nested(inside, dim: dim)
            }
            .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(tint.opacity(0.1)))
            .overlay(alignment: .leading) { Capsule().fill(tint).frame(width: 3).padding(.vertical, Tokens.Space.s6) }
            .padding(.vertical, Tokens.Space.s2)
        case .details(let summary, let inside):
            MarkdownDetails(summary: summary, content: nested(inside, dim: dim))
        case .math(let formula):
            // a blackboard: the glass of the code blocks, tinted dark in either scheme, with chalk on it
            Text(formula).font(.chat(style.size * 16 / 13)).fontDesign(.serif).italic().foregroundStyle(Color.white.opacity(0.92))
                .multilineTextAlignment(.center).textSelection(.enabled)
                .frame(maxWidth: .infinity).padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s18)
                // a light window shows through more, so it takes more black to stay one
                .glassSurface(.regular.tint(Color.black.opacity(scheme == .dark ? 0.5 : 0.75)), flat: Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: Tokens.Radius.card))
                .padding(.vertical, Tokens.Space.s2)
        case .rule:
            Divider().padding(.vertical, Tokens.Space.s6)
        case .line, .heading, .bullet, .task, .numbered, .footnote, .gap:
            EmptyView() // part of a text
        }
    }

    // type-erased: a view cannot name itself in its own type
    private func nested(_ blocks: [MarkdownBlock], dim: Bool) -> AnyView { AnyView(MarkdownBlocksView(blocks: blocks, dim: dim)) }

    private static func tint(of alert: MarkdownAlert) -> Color {
        switch alert {
        case .note: .blue
        case .tip: .green
        case .important: .purple
        case .warning: .orange
        case .caution: .red
        }
    }
}

/// `<details>`: closed, its summary with an arrow; opened, what it holds under it.
private struct MarkdownDetails: View {
    let summary: AttributedString
    let content: AnyView
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Button { flipCard { open.toggle() } } label: {
                HStack(spacing: Tokens.Space.s6) {
                    Glyph(open ? .chevronDown : .chevronRight, size: 10).foregroundStyle(.secondary).frame(width: 12)
                    if summary.characters.isEmpty { Text(Copy.chatDetails()) } else { Text(summary) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open { content.padding(.leading, Tokens.Space.s18) }
        }
    }
}
