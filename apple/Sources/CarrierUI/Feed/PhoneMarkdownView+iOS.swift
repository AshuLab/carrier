#if os(iOS) // iOS only: it draws the text with UIKit (`PhoneText`) and the tables for a thumb
import CarrierCore
import Observation
import SwiftUI

/// What the person opened in the feed's messages (the details of a message, a diagram's code), kept apart from the views, which the feed's list drops and makes again as it scrolls.
@Observable public final class FeedOpened {
    private var ids: Set<String> = []

    public init() {}

    public func isOpen(_ id: String) -> Bool { ids.contains(id) }

    public func set(_ id: String, open: Bool) {
        if open { ids.insert(id) } else { ids.remove(id) }
    }

    /// What is open in one row of the feed: its own id and the ones under it (`flippedKeys`), for a card that keeps its state as a set of keys.
    public func keys(of row: String) -> Set<String> { flippedKeys(of: row, in: ids) }

    /// A row's keys as the card made them: what was open in it and is not in `keys` is closed.
    public func replace(row: String, with keys: Set<String>) {
        ids.subtract(flippedKeys(of: row, in: ids))
        ids.formUnion(keys)
    }
}

extension EnvironmentValues {
    @Entry public var feedOpened = FeedOpened()
    /// Draws the Mermaid source of a message, dark or light and with the accent. The app gives it, since it is the one that links the library; with none a diagram is its code.
    @Entry public var drawsDiagram: ((_ source: String, _ dark: Bool, _ accent: Color) -> CodeBlockView.Diagram)?
}

/// An agent's message on the iPhone: its lines, headings and lists run together as one text, so a drag selects across them; code, tables, quotes, alerts, details and formulas are views of their own between those.
public struct PhoneMarkdownView: View {
    let text: String
    /// The row it is the message of: what is opened in it is kept under this id.
    let key: String
    /// The whole message quieter.
    var dim = false
    /// False while it is being written: it changes on every update, so it is made each time and not kept.
    var ended = true
    @Environment(\.pieceTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var dynamicType
    @AppStorage(Preference.chatLineSpacing) private var spacing

    public init(text: String, key: String, dim: Bool = false, ended: Bool = true) {
        (self.text, self.key, self.dim, self.ended) = (text, key, dim, ended)
    }

    /// Makes the segments of messages about to come on screen, off the main thread, and measures their text at `width` between frames, so drawing one finds it done. What `PhoneMarkdownMemory` holds is what the view asks for, so a message made here is not made again.
    @MainActor public static func prefetch(_ texts: [String], width: CGFloat, dark: Bool) {
        let style = PhoneMarkdownStyle(size: points, accent: AppTheme.shared.surfaces.accent ?? PieceTheme.systemAccent(dark ? .dark : .light), dark: dark, spacing: AppPreferences().chatLineSpacing)
        Task.detached(priority: .utility) {
            for text in texts {
                let segments = PhoneMarkdownMemory.shared.segments(of: text, ended: true, style: style)
                await measure(segments, width: width)
            }
        }
        ChipTextViewPool.warm()
    }

    @MainActor private static func measure(_ segments: [PhoneMarkdownSegment], width: CGFloat) {
        for case .text(let text) in segments { _ = TextMeasure.height(of: text, width: width) }
    }

    /// The size of a message's text: 16 points, scaled by the person's text size and the phone's.
    static var points: CGFloat { TextSize.shared.scale.dynamicSize(16) }

    public var body: some View {
        let _ = dynamicType
        let style = PhoneMarkdownStyle(size: Self.points, accent: theme.accentRGBA(scheme == .dark ? .dark : .light), dark: scheme == .dark, dim: dim, spacing: spacing)
        PhoneSegmentsView(segments: PhoneMarkdownMemory.shared.segments(of: text, ended: ended, style: style), style: style, key: key)
    }
}

/// The segments of a message, or of what is inside one of them (a quote, an alert, the body of details).
private struct PhoneSegmentsView: View {
    let segments: [PhoneMarkdownSegment]
    let style: PhoneMarkdownStyle
    let key: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme
    @Environment(\.drawsDiagram) private var drawsDiagram
    @Environment(\.feedOpened) private var opened

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in view(of: segment, at: index) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func view(of segment: PhoneMarkdownSegment, at index: Int) -> some View {
        switch segment {
        case .text(let text):
            PhoneText(text: text)
        case .block(.code(let language, let file, let code, let level)):
            CodeBlockView(language: language, file: file, code: code).padding(.leading, CGFloat(level) * style.step)
        case .block(.mermaid(let source, let level)):
            let id = "\(key)/\(index)"
            CodeBlockView(
                language: "Mermaid", code: source, diagram: drawsDiagram?(source, scheme == .dark, theme.accent),
                keepsCode: Binding(get: { opened.isOpen(id) }, set: { opened.set(id, open: $0) })
            )
            .padding(.leading, CGFloat(level) * style.step)
        case .block(.table(let table)):
            PhoneTableView(table: table)
        case .block(.math(let formula)):
            // a blackboard, with chalk on it
            Text(formula).scaledFont(16 * 16 / 13, design: .serif).italic().foregroundStyle(Color.white.opacity(0.92))
                .multilineTextAlignment(.center).textSelection(.enabled)
                .frame(maxWidth: .infinity).padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s18)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(Color.black.opacity(scheme == .dark ? 0.5 : 0.82)))
        case .block(.rule):
            Divider().padding(.vertical, Tokens.Space.s6)
        case .block:
            EmptyView()
        case .quote(let inside):
            HStack(alignment: .top, spacing: Tokens.Space.s10) {
                Capsule().fill(Color.secondary.opacity(0.4)).frame(width: 3)
                nested(inside, at: index)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.vertical, Tokens.Space.s2)
        case .alert(let alert, let inside):
            let tint = Self.tint(of: alert)
            VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                Text(alert.title()).scaledFont(11.5, weight: .semibold).foregroundStyle(tint)
                nested(inside, at: index)
            }
            .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(tint.opacity(0.1)))
            .overlay(alignment: .leading) { Capsule().fill(tint).frame(width: 3).padding(.vertical, Tokens.Space.s6) }
        case .details(let summary, let inside):
            PhoneDetails(id: "\(key)/\(index)", summary: summary, content: nested(inside, at: index))
        }
    }

    // type-erased: a view cannot name itself in its own type
    private func nested(_ inside: [PhoneMarkdownSegment], at index: Int) -> AnyView { AnyView(PhoneSegmentsView(segments: inside, style: style, key: "\(key)/\(index)")) }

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
private struct PhoneDetails: View {
    let id: String
    let summary: NSAttributedString
    let content: AnyView
    @Environment(\.feedOpened) private var opened
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let open = opened.isOpen(id)
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Button {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { opened.set(id, open: open == false) }
            } label: {
                HStack(spacing: Tokens.Space.s6) {
                    Glyph(open ? .chevronDown : .chevronRight, size: 11).foregroundStyle(.secondary).frame(width: 14)
                    Text(summary.length == 0 ? Copy.chatDetails() : summary.string).scaledFont(15, weight: .medium).multilineTextAlignment(.leading)
                    Spacer(minLength: Tokens.Space.none)
                }
                .fingerTall()
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(open ? Copy.pieceExpanded() : Copy.pieceCollapsed())
            if open { content.padding(.leading, Tokens.Space.s18) }
        }
    }
}

/// A table of pipes: a header row, a hairline between the rows and columns as wide as their longest cell, up to a limit that wraps; one that is wider than the screen scrolls sideways.
struct PhoneTableView: View {
    let table: MarkdownTable
    /// The widest a column grows before its cells wrap.
    private static let widest: CGFloat = 260

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .topLeading, horizontalSpacing: Tokens.Space.none, verticalSpacing: Tokens.Space.none) {
                GridRow { ForEach(0..<table.header.count, id: \.self) { cell(table.header[$0], column: $0, header: true) } }
                ForEach(Array(table.rows.enumerated()), id: \.offset) { _, cells in
                    Divider().gridCellColumns(table.header.count)
                    GridRow { ForEach(0..<table.header.count, id: \.self) { cell(cells[$0], column: $0, header: false) } }
                }
            }
            // the card is the table's own width: a narrow table is a snug card, a wide one scrolls under the screen's edges
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(Color(.secondarySystemBackground)))
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card))
        }
        .scrollIndicators(.hidden)
        .contextMenu {
            Button(Copy.chatTableCopyForSpreadsheet()) { UIPasteboard.general.string = table.tsv }
            Button(Copy.chatCopyAsMarkdown()) { UIPasteboard.general.string = table.markdown }
        }
        .accessibilityElement(children: .contain)
    }

    private func cell(_ text: AttributedString, column: Int, header: Bool) -> some View {
        let align: Alignment = switch table.aligns[column] {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
        return Text(text).scaledFont(16 * 12.5 / 13, weight: header ? .semibold : .regular)
            .multilineTextAlignment(align == .trailing ? .trailing : align == .center ? .center : .leading)
            .frame(maxWidth: Self.widest, alignment: align)
            .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
            .background(header ? Color.primary.opacity(0.06) : .clear)
            .textSelection(.enabled)
    }
}
#endif
