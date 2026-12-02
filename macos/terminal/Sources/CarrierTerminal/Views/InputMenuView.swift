import SwiftUI

/// The list above the editor, the default look: Ctrl+R's history (the newest at the bottom, next to the editor) or
/// Tab's completions (top-down, each with its kind's icon), the selected item highlighted and the typed text in bold.
/// A host shows it above its `CommandEditor` while `session.inputMenu` is set; the keys stay in the editor
/// (↑/↓ move, Tab moves on through completions, Enter uses, Esc closes); a click uses an item.
public struct InputMenuView: View {
    public let session: TerminalSession

    public init(session: TerminalSession) { self.session = session }

    private var look: TerminalConfiguration.Appearance { session.configuration.appearance }
    private var ink: Color { Color(rgb: look.theme.foreground) }
    private var rowHeight: CGFloat { (look.resolvedFont().ascender - look.resolvedFont().descender).rounded(.up) + 8 }

    public var body: some View {
        if let menu = session.inputMenu {
            VStack(alignment: .leading, spacing: 4) {
                if menu.items.isEmpty {
                    Text("No matching commands").foregroundStyle(ink.opacity(0.45)).padding(.horizontal, 8)
                } else {
                    list(menu)
                }
                Text(menu.kind == .history ? "↑↓ to move · ⏎ to use · esc to close" : "⇥ or ↑↓ to move · ⏎ to use · esc to close")
                    .font(.system(size: max(look.fontSize - 3, 9)))
                    .foregroundStyle(ink.opacity(0.4))
                    .padding(.horizontal, 8)
            }
            .font(Font(look.resolvedFont()))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(menu.kind == .history ? "Command history" : "Completions")
        }
    }

    private func list(_ menu: InputMenu) -> some View {
        let order = menu.kind == .history ? Array(menu.items.indices.reversed()) : Array(menu.items.indices)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(order, id: \.self) { index in
                        row(menu.items[index], query: menu.query, selected: index == menu.selected)
                            .id(index)
                            .onTapGesture { session.acceptMenu(at: index) }
                    }
                }
            }
            .frame(height: rowHeight * CGFloat(Self.visibleRows(of: menu.items.count, in: session.configuration.input)))
            .defaultScrollAnchor(menu.kind == .history ? .bottom : .top)
            .onChange(of: menu.selected) { proxy.scrollTo(menu.selected) }
            .onChange(of: menu.items) { proxy.scrollTo(menu.selected) }
        }
    }

    /// Rows the list shows before it scrolls: all of them, up to `input.menuRows`.
    static func visibleRows(of count: Int, in input: TerminalConfiguration.Input) -> Int { min(count, input.menuRows) }

    private func row(_ item: InputMenu.Item, query: String, selected: Bool) -> some View {
        HStack(spacing: 8) {
            if let symbol = Self.symbol(of: item.kind) {
                Image(systemName: symbol)
                    .font(.system(size: max(look.fontSize - 3, 9), weight: .medium))
                    .foregroundStyle(ink.opacity(0.5))
                    .frame(width: 14)
            }
            Text(highlighted(item.display.replacingOccurrences(of: "\n", with: " ⏎ "), query: query, prefixOnly: item.kind != .history))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(ink.opacity(selected ? 1 : 0.75))
        .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
        .padding(.horizontal, 8)
        .background(selected ? Color(rgb: look.theme.selection) : .clear, in: RoundedRectangle(cornerRadius: 4))
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    static func symbol(of kind: InputMenu.Item.Kind) -> String? {
        switch kind {
        case .history: nil
        case .folder: "folder"
        case .file: "doc"
        case .command: "terminal"
        case .subcommand: "chevron.right"
        case .branch: "arrow.triangle.branch"
        }
    }

    /// The query in bold: anywhere in a history item, at the start of a completion.
    private func highlighted(_ text: String, query: String, prefixOnly: Bool) -> AttributedString {
        var attributed = AttributedString(text)
        guard query.isEmpty == false,
              let range = attributed.range(of: query, options: prefixOnly ? [.caseInsensitive, .anchored] : .caseInsensitive) else { return attributed }
        attributed[range].font = Font(look.resolvedFont()).bold()
        attributed[range].foregroundColor = ink
        return attributed
    }
}
