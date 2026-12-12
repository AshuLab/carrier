import AppKit
import CarrierCore
import SwiftUI

/// The text of a file with its line numbers and the colours of code, a row at a time so only what is on screen is laid out. Lines wrap, or scroll sideways,
/// as the monospace settings say; the numbers show whatever they say. A selection stays within its line.
public struct CodeView: View {
    let lines: [CodeLine]
    let monospace: MonospaceSettings

    public init(lines: [CodeLine], monospace: MonospaceSettings) { (self.lines, self.monospace) = (lines, monospace) }

    private static let size: CGFloat = 11.5

    public var body: some View {
        let wrapped = monospace.wrapLongLines
        let font = monospace.font(Self.size)
        let widest = lines.last { $0.number != nil }?.number ?? 1
        // a monospaced font: the widest row is so many of its characters, after the numbers
        let columns = wrapped ? 0 : (lines.map(\.columns).max() ?? 0) + String(widest).count
        let widestRow = CGFloat(columns) * ("0" as NSString).size(withAttributes: [.font: font]).width + Tokens.Space.s12
        GeometryReader { area in
            let room = max(area.size.width - Tokens.Space.s12 * 2, 0)
            ScrollView(wrapped ? .vertical : [.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: monospace.lineHeight.extraSpacing(forSize: font.pointSize)) {
                    // every row as wide as the widest: a lazy stack would place each by the ones it has drawn so far
                    ForEach(lines) { row($0, widest: widest).frame(width: max(room, widestRow), alignment: .leading) }
                }
                .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
                .frame(minHeight: area.size.height, alignment: .topLeading)
            }
        }
        .codeFont(Self.size)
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
