import CarrierCore
import SwiftUI

/// The console's colours: its text and the lines added and removed.
enum ConsoleColor {
    static let text = Color(Tokens.Console.text)
    static let added = Color(Tokens.Console.added)
    static let removed = Color(Tokens.Console.removed)
}

/// The dark block of a console, the same in light and dark: monospaced, near black, a little air above and below.
struct Console<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) { content }
            .codeFont(11.5)
            .padding(.vertical, Tokens.Space.s6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(Tokens.Console.background))
    }
}

/// An edit's lines on the console block, added in green and removed in red, the sign in a column of its own so a selection copies
/// only the text; a hunk row is a quiet separator carrying git's range. A long diff is cut at `collapsedDiffRows`; the footer opens
/// the rest. `cut` is a last line saying the engine cut the diff. Text and footer are inset 14, like the opened call.
public struct DiffView: View {
    let rows: [DiffRow]
    @Binding var showAll: Bool
    var cut: String?
    var style: DiffStyle

    public init(rows: [DiffRow], showAll: Binding<Bool>, cut: String? = nil, style: DiffStyle = .unified) {
        self.rows = rows
        _showAll = showAll
        self.cut = cut
        self.style = style
    }

    public var body: some View {
        let shown = visibleDiffRows(rows, expanded: showAll)
        Console {
            LazyVStack(alignment: .leading, spacing: Tokens.Space.none) {
                switch style {
                case .unified:
                    ForEach(Array(shown.rows.enumerated()), id: \.offset) { _, row in line(row).background(background(row)) }
                case .split:
                    ForEach(Array(splitDiffPairs(shown.rows).enumerated()), id: \.offset) { _, pair in
                        if let left = pair.left, left.sign == .hunk {
                            line(left).background(background(left))
                        } else {
                            HStack(spacing: Tokens.Space.none) {
                                half(pair.left)
                                Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1)
                                half(pair.right)
                            }
                        }
                    }
                }
            }
            if rows.count > collapsedDiffRows {
                Button(showAll ? Copy.chatDiffShowLess() : Copy.chatDiffShowMore(count: shown.hidden)) { showAll.toggle() }
                    .buttonStyle(.carrier(.link))
                    .fingerTall()
                    .padding(.horizontal, Tokens.Space.s14).padding(.top, Tokens.Space.s8).padding(.bottom, Tokens.Space.s1)
            }
            if let cut {
                Text(cut).scaledFont(11).foregroundStyle(ConsoleColor.text.opacity(0.6))
                    .padding(.horizontal, Tokens.Space.s14).padding(.top, Tokens.Space.s8).padding(.bottom, Tokens.Space.s1)
            }
        }
    }

    private func line(_ row: DiffRow) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.s6) {
            Text(sign(row.sign))
            Text(row.text).textSelection(.enabled).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(color(row.sign))
        .padding(.horizontal, Tokens.Space.s14)
        .padding(.vertical, row.sign == .hunk ? Tokens.Space.s2 : Tokens.Space.none)
    }

    /// One side of a split line; a side with no match stays empty.
    private func half(_ row: DiffRow?) -> some View {
        Group {
            if let row { line(row).background(background(row)) } else { Color.clear }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func background(_ row: DiffRow) -> Color {
        row.sign == .hunk ? Color.white.opacity(0.05) : color(row.sign).opacity(row.sign == .context ? 0 : 0.14)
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
        case .added: ConsoleColor.added
        case .removed: ConsoleColor.removed
        case .context: ConsoleColor.text
        case .hunk: ConsoleColor.text.opacity(0.55)
        }
    }
}
