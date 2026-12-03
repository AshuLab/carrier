import CarrierCore
import CarrierUI
import SwiftUI

/// The command palette ([palette](../../../../../docs/macos/palette.md)): a box over the window with a field and the list under it, over a dimmed
/// window. It draws `paletteRows` and runs the row picked; ⌘P is the window's and closes it as esc does.
struct CommandPaletteView: View {
    let shell: WindowShell
    /// What the sidebar lists now, read where the list is drawn so the rows follow a session or a terminal that opens, closes or is renamed.
    let sessions: () -> [SessionRow]
    let terminals: () -> [TerminalSidebarSection]
    let close: () -> Void
    @State private var query = ""
    @State private var selected = 0
    /// The row whose choices are listed (its second step); nil on the first.
    @State private var step: String?
    @AppStorage("paletteLastTerminalGroup") private var lastTerminalGroup = ""
    @FocusState private var focused: Bool

    private var input: PaletteInput {
        let listed = sessions()
        var input = PaletteInput(selection: shell.selection, sessions: listed, terminals: terminals())
        input.projects = ProjectsModel.shared.rows.map { PaletteProject($0, sessions: listed) }
        input.lastTerminalGroup = UUID(uuidString: lastTerminalGroup)
        return input
    }

    /// The row whose choices are listed, read again each time so they follow the groups.
    private var parent: PaletteRow? { step.flatMap { id in paletteRows("", input: input).first { $0.id == id } } }

    private var rows: [PaletteRow] { parent?.choices.map { paletteNarrow(query, $0) } ?? paletteRows(query, input: input) }

    /// The box closes first, so the keyboard is back where it was before the row goes to its place, which takes the focus if it has a use for it.
    private func pick(_ row: PaletteRow) {
        if row.choices != nil {
            (step, query, selected) = (row.id, "", 0)
            return
        }
        close()
        row.run(
            PaletteContext(
                shell: shell, showSettings: { WindowController.shared.showSettings($0, place: $1) }, perform: { WindowController.shared.perform($0) },
                terminal: { TerminalMenuControls.shared.run($0) },
                newTerminal: { group in
                    if let group { lastTerminalGroup = group.uuidString }
                    WindowController.shared.openNewTerminal(group: group)
                }))
    }

    /// Esc goes back to the first step before it closes.
    private func back() {
        guard step != nil else { return close() }
        (step, query, selected) = (nil, "", 0)
    }

    private func move(_ step: Int) -> KeyPress.Result {
        selected = min(max(selected + step, 0), max(rows.count - 1, 0))
        return .handled
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.24)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(spacing: Tokens.Space.none) {
                TextField(parent?.choicesPrompt ?? Copy.paletteField(), text: $query)
                    .settingsField(icon: .search, focused: $focused)
                    .scaledFont(15)
                    .padding(Tokens.Space.s12)
                    .onSubmit { if rows.indices.contains(selected) { pick(rows[selected]) } }
                Divider()
                list
                Divider()
                Text(Copy.paletteCloseHint())
                    .scaledFont(11.5)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Tokens.Space.s16)
                    .padding(.vertical, Tokens.Space.s8)
            }
            .frame(width: 640)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.Radius.sheet, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
            .offset(y: 92)
            .onKeyPress(.escape) {
                back()
                return .handled
            }
            .onKeyPress(.downArrow) { move(1) }
            .onKeyPress(.upArrow) { move(-1) }
            .onChange(of: query) { selected = 0 }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Copy.shortcutPalette())
            .accessibilityAddTraits(.isModal)
        }
        .onAppear { focused = true }
    }

    @ViewBuilder private var list: some View {
        let rows = rows
        if rows.isEmpty {
            Text(Copy.paletteNoMatch(query: query.trimmingCharacters(in: .whitespaces)))
                .scaledFont(13)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: Tokens.Space.none) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            PaletteRowView(row: row, selected: index == selected) { pick(row) }.id(row.id)
                        }
                    }
                    .padding(Tokens.Space.s6)
                }
                .frame(maxHeight: 340)
                .onChange(of: selected) { if rows.indices.contains(selected) { proxy.scrollTo(rows[selected].id) } }
            }
        }
    }
}

/// One line of the list: its icon, its name (and under it its detail), its kind and its key at the right.
private struct PaletteRowView: View {
    let row: PaletteRow
    let selected: Bool
    let action: () -> Void
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        HoverRow(action: action, fill: selected ? theme.accent.opacity(0.18) : nil) { _ in
            HStack(spacing: Tokens.Space.s10) {
                Glyph(row.icon, size: 15).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    HStack(spacing: Tokens.Space.s10) {
                        Text(row.title).scaledFont(13.5).lineLimit(1)
                        if let subtitle = row.subtitle {
                            Text(subtitle).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                        }
                    }
                    if let detail = row.detail { Text(detail).scaledFont(11.5).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: Tokens.Space.s12)
                if let kind = row.kind { Text(kind).scaledFont(11.5).foregroundStyle(.secondary) }
                if let key = row.key { Text(key).scaledFont(12, weight: .semibold, design: .monospaced).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, Tokens.Space.s10)
            .padding(.vertical, Tokens.Space.s8)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
