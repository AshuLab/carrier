#if os(macOS) // macOS only: it draws its text with AppKit
import AppKit
import CarrierCore
import SwiftUI

/// The rows of one file's diff on the window's own surface: the removed lines in red and the added ones in green, a quiet row for each hunk's range, unified (one under the other)
/// or split (removed and added side by side). Lines wrap, or scroll sideways, as the monospace settings say; a row is laid out only when it is on screen, and a selection stays within
/// its line. The sign is a column of its own, so a selection copies only the text.
public struct FileDiffView: View {
    let rows: [DiffRow]
    let style: DiffStyle
    let monospace: MonospaceSettings

    public init(rows: [DiffRow], style: DiffStyle, monospace: MonospaceSettings) { (self.rows, self.style, self.monospace) = (rows, style, monospace) }

    private static let size: CGFloat = 11.5

    public var body: some View {
        let wrapped = monospace.wrapLongLines
        let font = monospace.font(Self.size)
        let characters = rows.map(\.text.count).max() ?? 0
        // a monospaced font: the widest line is so many of its characters, after the sign
        let side = CGFloat(characters + 2) * ("0" as NSString).size(withAttributes: [.font: font]).width + Tokens.Space.s12
        let widest = style == .split ? side * 2 + 1 : side
        GeometryReader { area in
            let room = max(area.size.width - Tokens.Space.s8 * 2, 0)
            ScrollView(wrapped ? .vertical : [.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: monospace.lineHeight.extraSpacing(forSize: font.pointSize)) {
                    switch style {
                    case .unified:
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in line(row).frame(width: max(room, wrapped ? 0 : widest), alignment: .leading) }
                    case .split:
                        ForEach(Array(splitDiffPairs(rows).enumerated()), id: \.offset) { _, pair in
                            pairRow(pair).frame(width: max(room, wrapped ? 0 : widest), alignment: .leading)
                        }
                    }
                }
                .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s8)
                .frame(minHeight: area.size.height, alignment: .topLeading)
            }
        }
        .codeFont(Self.size)
    }

    @ViewBuilder private func pairRow(_ pair: DiffPair) -> some View {
        if let left = pair.left, left.sign == .hunk {
            line(left)
        } else {
            HStack(alignment: .top, spacing: Tokens.Space.none) {
                half(pair.left)
                Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1)
                half(pair.right)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// One side of a split row; a side with no match stays empty.
    @ViewBuilder private func half(_ row: DiffRow?) -> some View {
        if let row { line(row).frame(maxWidth: .infinity, alignment: .leading) } else { Color.clear.frame(maxWidth: .infinity) }
    }

    private func line(_ row: DiffRow) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.s6) {
            Text(sign(row.sign)).accessibilityHidden(true)
            Text(row.text.isEmpty ? " " : row.text).textSelection(.enabled)
                .foregroundStyle(row.sign == .hunk ? Color.secondary : Color.primary)
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(monospace.wrapLongLines ? nil : 1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(color(row.sign))
        .padding(.horizontal, Tokens.Space.s4).padding(.vertical, row.sign == .hunk ? Tokens.Space.s2 : Tokens.Space.none)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(background(row.sign))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spoken(row))
    }

    private func sign(_ sign: DiffSign) -> String {
        switch sign {
        case .added: "+"
        case .removed: "−"
        case .context, .hunk: " "
        }
    }

    private func color(_ sign: DiffSign) -> Color {
        switch sign {
        case .added: Color(Tokens.Status.done)
        case .removed: Color(Tokens.Status.failed)
        case .context, .hunk: .secondary
        }
    }

    private func background(_ sign: DiffSign) -> Color {
        switch sign {
        case .added: Color(Tokens.Status.done).opacity(0.14)
        case .removed: Color(Tokens.Status.failed).opacity(0.14)
        case .hunk: Color.primary.opacity(0.05)
        case .context: .clear
        }
    }

    /// A change is said by its word and not only by its colour.
    private func spoken(_ row: DiffRow) -> String {
        switch row.sign {
        case .added: "\(Copy.explorerRowAdded()) \(row.text)"
        case .removed: "\(Copy.explorerRowDeleted()) \(row.text)"
        case .context, .hunk: row.text
        }
    }
}
#endif
