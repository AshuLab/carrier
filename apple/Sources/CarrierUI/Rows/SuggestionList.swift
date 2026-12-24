import CarrierCore
import SwiftUI

public struct SuggestionRow: Identifiable, Equatable {
    public let id: String
    let prefix: String
    let name: String
    let hint: String?
    let detail: String
    let mono: Bool

    public init(id: String, prefix: String = "", name: String, hint: String? = nil, detail: String, mono: Bool = false) {
        (self.id, self.prefix, self.name, self.hint, self.detail, self.mono) = (id, prefix, name, hint, detail, mono)
    }
}

public struct SuggestionList<Mark: View>: View {
    private static var rowHeight: CGFloat { 32 }
    private static var rowsHeight: CGFloat { 211 }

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

    private var markedRow: SuggestionRow? { rows.indices.contains(marked) ? rows[marked] : rows.last }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            HStack(spacing: Tokens.Space.s4) {
                ForEach(tabs.indices, id: \.self) { index in tabButton(index) }
            }
            .padding(.horizontal, Tokens.Space.s4).padding(.top, Tokens.Space.s3).padding(.bottom, Tokens.Space.s6)
            Divider()
            if rows.isEmpty {
                Text(empty).scaledFont(12).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s10).frame(height: Self.rowHeight)
            } else {
                scroll
            }
            Divider()
            Text(Copy.chatSuggestionsKeys()).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.s5)
        .glassSurface(veil: CardGlass.veil, in: RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .accessibilityElement(children: .contain).accessibilityLabel(Copy.chatSuggestions())
        .onChange(of: markedRow?.id) {
            if let row = markedRow { AccessibilityNotification.Announcement("\(row.prefix)\(row.name)").post() }
        }
    }

    private var scroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Tokens.Space.none) {
                    ForEach(rows) { row in line(row).id(row.id) }
                }
            }
            .frame(height: min(CGFloat(rows.count) * Self.rowHeight, Self.rowsHeight))
            .onChange(of: markedRow?.id) { _, id in if let id { proxy.scrollTo(id) } }
        }
    }

    private func tabButton(_ index: Int) -> some View {
        Button { selectTab(index) } label: {
            Text(tabs[index]).scaledFont(12, weight: index == tab ? .semibold : .medium)
                .foregroundStyle(index == tab ? .primary : .secondary)
                .padding(.horizontal, Tokens.Space.s10).frame(height: 24)
                .background(Capsule().fill(Color.primary.opacity(index == tab ? 0.1 : 0)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(index == tab ? .isSelected : [])
    }

    private func line(_ row: SuggestionRow) -> some View {
        let chosen = row.id == markedRow?.id
        return HoverRow(action: { take(row.id) }, fill: chosen ? Color.primary.opacity(0.1) : nil) { _ in
            HStack(spacing: Tokens.Space.s10) {
                mark(row.id).accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s10) {
                    Text(label(row)).scaledFont(13, weight: .medium, design: row.mono ? .monospaced : .default).lineLimit(1).layoutPriority(1)
                    if let hint = row.hint, hint.isEmpty == false {
                        Text(hint).scaledFont(12, design: .monospaced).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Text(row.detail).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.horizontal, Tokens.Space.s10).frame(height: Self.rowHeight)
        }
        .accessibilityAddTraits(chosen ? .isSelected : [])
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
