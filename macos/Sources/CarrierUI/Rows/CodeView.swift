import AppKit
import CarrierCore
import SwiftUI

/// The text of a file with its line numbers and the colours of code, a row at a time so only what is on screen is laid out. Lines wrap, or scroll sideways,
/// as the monospace settings say; the numbers show whatever they say. A selection stays within its line.
/// A line asked for (`focus`) is scrolled to the middle and drawn on a fill of the accent, which is asked for again each time `focus` changes.
public struct CodeView: View {
    @Environment(\.pieceTheme) private var theme
    let lines: [CodeLine]
    let monospace: MonospaceSettings
    let focus: LineFocus?

    public init(lines: [CodeLine], monospace: MonospaceSettings, focus: LineFocus? = nil) { (self.lines, self.monospace, self.focus) = (lines, monospace, focus) }

    private static let size: CGFloat = 11.5

    public var body: some View {
        let wrapped = monospace.wrapLongLines
        let font = monospace.font(Self.size)
        let widest = lines.last { $0.number != nil }?.number ?? 1
        // a monospaced font: the widest row is so many of its characters, after the numbers
        let columns = wrapped ? 0 : (lines.map(\.columns).max() ?? 0) + String(widest).count
        let widestRow = CGFloat(columns) * ("0" as NSString).size(withAttributes: [.font: font]).width + Tokens.Space.s12
        let marked = markedRows
        GeometryReader { area in
            let room = max(area.size.width - Tokens.Space.s12 * 2, 0)
            ScrollViewReader { proxy in
                ScrollView(wrapped ? .vertical : [.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: monospace.lineHeight.extraSpacing(forSize: font.pointSize)) {
                        // every row as wide as the widest: a lazy stack would place each by the ones it has drawn so far
                        ForEach(lines) { line in
                            row(line, widest: widest).frame(width: max(room, widestRow), alignment: .leading)
                                .background(marked.contains(line.id) ? theme.accent.opacity(0.22) : Color.clear)
                        }
                    }
                    .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
                    .frame(minHeight: area.size.height, alignment: .topLeading)
                }
                .task(id: focus) {
                    if let first = marked.first { proxy.scrollTo(first, anchor: .center) }
                }
            }
        }
        .codeFont(Self.size)
    }

    /// The rows of the line asked for: its first row and the ones its length carried it on to. None when the text has no such line.
    private var markedRows: Range<Int> {
        guard let focus, let first = lines.firstIndex(where: { $0.number == focus.line }) else { return 0..<0 }
        let next = lines[(first + 1)...].firstIndex { $0.number != nil } ?? lines.count
        return first..<next
    }

    private func row(_ line: CodeLine, widest: Int) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            // the widest number sizes the column
            ZStack(alignment: .trailing) {
                Text(String(widest)).hidden()
                Text(line.number.map(String.init) ?? "")
            }
            .foregroundStyle(.tertiary).accessibilityHidden(true)
            Text(text(line)).textSelection(.enabled)
                .fixedSize(horizontal: monospace.wrapLongLines == false, vertical: true)
        }
    }

    private func text(_ line: CodeLine) -> AttributedString {
        var out = AttributedString(line.tokens.isEmpty ? " " : "")
        for token in line.tokens {
            var piece = AttributedString(token.text)
            if let color = CodeBlockView.Role(token.kind).color { piece.foregroundColor = color }
            out.append(piece)
        }
        return out
    }
}
