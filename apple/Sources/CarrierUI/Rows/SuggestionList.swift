import CarrierCore
import SwiftUI

public struct SuggestionRow: Identifiable, Equatable {
    public let id: String
    let prefix: String
    let name: String
    let hint: String?
    let detail: String
    let mono: Bool
    /// Listed to be seen and not taken: dimmed, and never the marked one.
    let disabled: Bool

    public init(id: String, prefix: String = "", name: String, hint: String? = nil, detail: String, mono: Bool = false, disabled: Bool = false) {
        (self.id, self.prefix, self.name, self.hint, self.detail, self.mono, self.disabled) = (id, prefix, name, hint, detail, mono, disabled)
    }
}

public struct SuggestionList<Mark: View>: View {
    #if os(iOS)
    @ScaledMetric private var tallRow: CGFloat = 52
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.dynamicTypeSize) private var typeSize
    private var oneLine: Bool { verticalSize == .compact }
    private var rowHeight: CGFloat { oneLine ? 30 : tallRow }
    private var rowsHeight: CGFloat { rowHeight * 4.5 }
    private var fits: Bool { oneLine == false || typeSize.isAccessibilitySize == false }
    #else
    private var oneLine: Bool { false }
    private var rowHeight: CGFloat { 32 }
    private var rowsHeight: CGFloat { 211 }
    private var fits: Bool { true }
    #endif

    @Environment(\.pieceTheme) private var theme
    private let tabs: [String]
    private let tab: Int
    private let rows: [SuggestionRow]
    private let marked: Int
    private let query: String
    private let empty: String
    private let selectTab: (Int) -> Void
    private let take: (String) -> Void
    private let mark: (String) -> Mark

    public init(
        tabs: [String], tab: Int, rows: [SuggestionRow], marked: Int, query: String, empty: String,
        selectTab: @escaping (Int) -> Void, take: @escaping (String) -> Void, @ViewBuilder mark: @escaping (String) -> Mark
    ) {
        (self.tabs, self.tab, self.rows, self.marked, self.query, self.empty) = (tabs, tab, rows, marked, query, empty)
        (self.selectTab, self.take, self.mark) = (selectTab, take, mark)
    }

    #if os(iOS)
    private var markedRow: SuggestionRow? { nil }
    #else
    private var markedRow: SuggestionRow? { rows.indices.contains(marked) ? rows[marked] : marked < 0 ? nil : rows.last }
    #endif

    public var body: some View {
        if fits {
            if oneLine {
                ViewThatFits(in: .vertical) {
                    list
                    Color.clear.frame(height: 0)
                }
            } else {
                list
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            if oneLine == false {
                tabRow
                Divider()
            }
            if rows.isEmpty {
                Text(empty).scaledFont(12).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s10).frame(minHeight: rowHeight)
            } else {
                scroll
            }
            #if os(macOS)
            Divider()
            Text(suggestionKeys(hasRows: rows.isEmpty == false)).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s6)
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(oneLine ? Tokens.Space.none : Tokens.Space.s5)
        .glassSurface(veil: CardGlass.veil, in: RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .accessibilityElement(children: .contain).accessibilityLabel(Copy.chatSuggestions())
        .onChange(of: markedRow?.id) {
            if let row = markedRow { AccessibilityNotification.Announcement("\(row.prefix)\(row.name)").post() }
        }
        #if os(iOS)
        .onChange(of: rows.map(\.id), initial: true) {
            AccessibilityNotification.Announcement(rows.isEmpty ? empty : "\(Copy.chatSuggestions()): \(rows.count)").post()
        }
        #endif
    }

    @ViewBuilder private var tabRow: some View {
        let buttons = HStack(spacing: Tokens.Space.s4) {
            ForEach(tabs.indices, id: \.self) { index in tabButton(index) }
        }
        .padding(.horizontal, Tokens.Space.s4).padding(.top, Tokens.Space.s3).padding(.bottom, Tokens.Space.s6)
        #if os(iOS)
        ScrollView(.horizontal) { buttons }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        #else
        buttons
        #endif
    }

    private var scroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Tokens.Space.none) {
                    ForEach(rows) { row in line(row).id(row.id) }
                }
            }
            #if os(iOS)
            .frame(minHeight: oneLine ? rowHeight : 0, maxHeight: oneLine ? rowHeight : min(CGFloat(rows.count) * rowHeight, rowsHeight))
            #else
            .frame(height: min(CGFloat(rows.count) * rowHeight, rowsHeight))
            #endif
            .onChange(of: markedRow?.id) { _, id in if let id { proxy.scrollTo(id) } }
            .onChange(of: tab) { if let first = rows.first { proxy.scrollTo(first.id, anchor: .top) } }
            .onChange(of: query) { if let first = rows.first { proxy.scrollTo(first.id, anchor: .top) } }
        }
    }

    private func tabButton(_ index: Int) -> some View {
        Button { selectTab(index) } label: {
            Text(tabs[index]).scaledFont(12, weight: index == tab ? .semibold : .medium)
                .foregroundStyle(index == tab ? .primary : .secondary)
                .padding(.horizontal, Tokens.Space.s10).frame(minHeight: 24)
                .background(Capsule().fill(Color.primary.opacity(index == tab ? 0.1 : 0)))
                .contentShape(Capsule())
                .fingerTall()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(index == tab ? .isSelected : [])
    }

    private func line(_ row: SuggestionRow) -> some View {
        let chosen = row.id == markedRow?.id
        return HoverRow(action: { take(row.id) }, fill: chosen ? Color.primary.opacity(0.1) : nil) { _ in
            HStack(spacing: Tokens.Space.s10) {
                mark(row.id).accessibilityHidden(true)
                #if os(iOS)
                if oneLine {
                    words(row)
                } else {
                    VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s10) {
                            name(row)
                            hint(row)
                        }
                        detail(row)
                    }
                }
                Spacer(minLength: 0)
                #else
                words(row)
                #endif
            }
            #if os(iOS)
            .padding(.horizontal, Tokens.Space.s10).frame(minHeight: rowHeight)
            #else
            .padding(.horizontal, Tokens.Space.s10).frame(height: rowHeight)
            #endif
        }
        .disabled(row.disabled)
        .opacity(row.disabled ? 0.45 : 1)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func words(_ row: SuggestionRow) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s10) {
            name(row)
            hint(row)
            detail(row)
        }
    }

    private func name(_ row: SuggestionRow) -> some View {
        Text(label(row)).scaledFont(13, weight: .medium, design: row.mono ? .monospaced : .default).lineLimit(1).layoutPriority(1)
    }

    @ViewBuilder private func hint(_ row: SuggestionRow) -> some View {
        if let hint = row.hint, hint.isEmpty == false {
            Text(hint).scaledFont(12, design: .monospaced).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func detail(_ row: SuggestionRow) -> some View {
        Text(row.detail).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
    }

    private func label(_ row: SuggestionRow) -> AttributedString {
        let words = row.prefix + row.name
        var label = AttributedString(words)
        if let quiet = label.range(of: row.prefix) { label[quiet].foregroundColor = .secondary }
        if let found = matchRange(of: query, in: words), let range = Range(found, in: label) {
            label[range].foregroundColor = theme.accent
            label[range].inlinePresentationIntent = .stronglyEmphasized
        }
        return label
    }
}
