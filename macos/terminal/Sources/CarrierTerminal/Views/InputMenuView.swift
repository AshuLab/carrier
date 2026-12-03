import SwiftUI

/// The list above the editor, the default look: Ctrl+R's history (the newest at the bottom, next to the editor) or
/// Tab's completions (top-down, each with its kind's icon), the selected item highlighted and the typed text in bold.
/// A host shows it above its `CommandEditor` while `session.inputMenu` is set; the keys stay in the editor
/// (↑/↓ move, Tab moves on through completions, Enter uses, Esc closes); a click uses an item.
/// Every number of its look is a setting in `configuration.input` (`menu…`).
public struct InputMenuView: View {
    public let session: TerminalSession

    public init(session: TerminalSession) { self.session = session }

    public var body: some View {
        if let menu = session.inputMenu {
            InputMenuContent(menu: menu, configuration: session.configuration) { session.acceptMenu(at: $0) }
        }
    }

    /// A row: the font's own line (rounded up to a whole point) plus `menuRowExtra`.
    static func rowHeight(_ look: TerminalConfiguration.Appearance, _ input: TerminalConfiguration.Input) -> CGFloat {
        let font = look.resolvedFont()
        return (font.ascender - font.descender).rounded(.up) + input.menuRowExtra
    }

    /// Rows the list shows before it scrolls: all of them, up to `input.menuRows`.
    static func visibleRows(of count: Int, in input: TerminalConfiguration.Input) -> Int { min(count, input.menuRows) }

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
}

/// The list's rows, its "no matches" line and its footer, from a menu and a configuration alone (the tests draw it without a session).
struct InputMenuContent: View {
    let menu: InputMenu
    let configuration: TerminalConfiguration
    let accept: (Int) -> Void

    private var look: TerminalConfiguration.Appearance { configuration.appearance }
    private var input: TerminalConfiguration.Input { configuration.input }
    private var ink: Color { Color(rgb: look.theme.foreground) }

    var body: some View {
        VStack(alignment: .leading, spacing: input.menuRowGap) {
            if menu.items.isEmpty {
                Text("No matching commands").foregroundStyle(ink.opacity(input.menuEmptyOpacity)).padding(.horizontal, input.menuPaddingX)
            } else {
                list
            }
            Text(menu.kind == .history ? "↑↓ to move · ⏎ to use · esc to close" : "⇥ or ↑↓ to move · ⏎ to use · esc to close")
                .font(.system(size: TerminalConfiguration.Input.smallerSize(look.fontSize, step: input.menuFooterFontStep)))
                .foregroundStyle(ink.opacity(input.menuFooterOpacity))
                .padding(.horizontal, input.menuPaddingX)
        }
        .font(Font(look.resolvedFont()))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(menu.kind == .history ? "Command history" : "Completions")
    }

    private var list: some View {
        let order = menu.kind == .history ? Array(menu.items.indices.reversed()) : Array(menu.items.indices)
        let rows = ForEach(order, id: \.self) { index in
            MenuRow(item: menu.items[index], query: menu.query, selected: index == menu.selected, configuration: configuration)
                .id(index)
                .onTapGesture { accept(index) }
        }
        // Rows that all fit need no scroller: the same pixels, and a picture of the list (a preview's) can draw them.
        return Group {
            if menu.items.count <= input.menuRows {
                VStack(alignment: .leading, spacing: 0) { rows }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) { rows }
                    }
                    .frame(height: InputMenuView.rowHeight(look, input) * CGFloat(InputMenuView.visibleRows(of: menu.items.count, in: input)))
                    .defaultScrollAnchor(menu.kind == .history ? .bottom : .top)
                    .onChange(of: menu.selected) { proxy.scrollTo(menu.selected) }
                    .onChange(of: menu.items) { proxy.scrollTo(menu.selected) }
                }
            }
        }
    }
}

/// One row of the list: the kind's icon, the item's text with the typed query in bold, the chosen one on the theme's selection colour.
struct MenuRow: View {
    let item: InputMenu.Item
    let query: String
    let selected: Bool
    let configuration: TerminalConfiguration

    var body: some View {
        let look = configuration.appearance, input = configuration.input
        let ink = Color(rgb: look.theme.foreground)
        HStack(spacing: input.menuIconGap) {
            if let symbol = InputMenuView.symbol(of: item.kind) {
                Image(systemName: symbol)
                    .font(.system(size: TerminalConfiguration.Input.smallerSize(look.fontSize, step: input.menuIconFontStep), weight: .medium))
                    .foregroundStyle(ink.opacity(input.menuIconOpacity))
                    .frame(width: input.menuIconWidth)
            }
            Text(highlighted(item.display.replacingOccurrences(of: "\n", with: " ⏎ "), ink: ink))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(ink.opacity(selected ? 1 : input.menuTextOpacity))
        .frame(maxWidth: .infinity, minHeight: InputMenuView.rowHeight(look, input), alignment: .leading)
        .padding(.horizontal, input.menuPaddingX)
        .background(selected ? Color(rgb: look.theme.selection) : .clear, in: RoundedRectangle(cornerRadius: input.menuRowCornerRadius))
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// The query in bold: anywhere in a history item, at the start of a completion.
    private func highlighted(_ text: String, ink: Color) -> AttributedString {
        var attributed = AttributedString(text)
        guard query.isEmpty == false,
              let range = attributed.range(of: query, options: item.kind != .history ? [.caseInsensitive, .anchored] : .caseInsensitive) else { return attributed }
        attributed[range].font = Font(configuration.appearance.resolvedFont()).bold()
        attributed[range].foregroundColor = ink
        return attributed
    }
}
