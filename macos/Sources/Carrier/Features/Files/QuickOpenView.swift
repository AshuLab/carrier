import CarrierCore
import CarrierUI
import SwiftUI

/// The quick open of the open session's files (⌘⇧O, [files](../../../../../docs/macos/files.md)): the palette's box with a field for the name of a file, and under it what the session's
/// host found, best first. Picking one closes the box and opens the file in the panel, which opens if it was closed, with the tree open down to it.
struct QuickOpenView: View {
    let explorer: FileExplorerModel
    /// A file was picked, after the box closed.
    let open: (String) -> Void
    let close: () -> Void
    @State private var query = ""
    @State private var selected = 0
    @State private var search: FileSearch

    init(explorer: FileExplorerModel, open: @escaping (String) -> Void, close: @escaping () -> Void) {
        (self.explorer, self.open, self.close) = (explorer, open, close)
        _search = State(initialValue: explorer.makeSearch())
    }

    private var rows: [FileTreeRow] { search.rows(changes: explorer.changes?.files ?? []).filter(\.selectable) }

    private func pick(_ row: FileTreeRow) {
        close()
        open(row.path)
    }

    private func submit() {
        // old rows stay while the new words wait for their answer: Return then does nothing, as it never opens a file of other words
        guard search.isAnswered, rows.indices.contains(selected) else { return }
        pick(rows[selected])
    }

    private func move(_ step: Int) -> KeyPress.Result {
        selected = min(max(selected + step, 0), max(rows.count - 1, 0))
        return .handled
    }

    var body: some View {
        PaletteBox(
            field: Copy.quickOpenField(), label: Copy.shortcutQuickOpen(), query: $query,
            footer: search.cut ? Copy.explorerSearchCut(count: search.matches.count) : Copy.quickOpenFooter(), close: close, submit: submit
        ) { list }
            .onKeyPress(.escape) {
                close()
                return .handled
            }
            .onKeyPress(.downArrow) { move(1) }
            .onKeyPress(.upArrow) { move(-1) }
            // the field is the box's only stop, as the command palette's is
            .onKeyPress(keys: [.tab, KeyEquivalent("\u{19}")]) { _ in .handled }
            .onChange(of: query) {
                selected = 0
                search.type(query)
            }
            .onDisappear { search.clear() }
    }

    @ViewBuilder private var list: some View {
        switch search.content {
        case .idle:
            EmptyStateView(icon: .search, title: Copy.quickOpenHintTitle(), line: Copy.quickOpenHintLine(), size: .compact).frame(minHeight: 170)
        case .loading:
            EmptyStateView(loading: Copy.explorerSearchLoadingTitle(), line: Copy.explorerSearchLoadingLine()).frame(height: 190)
        case .noMatch:
            EmptyStateView(icon: .search, title: Copy.quickOpenNoMatchTitle(), line: Copy.quickOpenNoMatchLine(query: query.trimmingCharacters(in: .whitespacesAndNewlines)), size: .compact).frame(minHeight: 170)
        case .problem(let problem):
            FilesProblemView(problem: problem, search: true)
        case .results:
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: Tokens.Space.none) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            QuickOpenRow(row: row, selected: index == selected) { pick(row) }.id(row.id)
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

/// One file of the list: its icon, its name, its folder after it and, when it changed, the letter that says how.
private struct QuickOpenRow: View {
    let row: FileTreeRow
    let selected: Bool
    let action: () -> Void
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        HoverRow(action: action, fill: selected ? theme.accent.opacity(0.18) : nil) { _ in
            HStack(spacing: Tokens.Space.s10) {
                FileIconView(path: row.path, size: 16).frame(width: 16)
                Text(row.name).scaledFont(13.5).lineLimit(1).truncationMode(.middle).layoutPriority(1)
                if let detail = row.detail { Text(detail).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head) }
                Spacer(minLength: Tokens.Space.s12)
                if let mark = row.mark { Text(mark.rawValue).scaledFont(12, weight: .semibold).foregroundStyle(color(of: mark)).fixedSize() }
            }
            .padding(.horizontal, Tokens.Space.s10)
            .padding(.vertical, Tokens.Space.s8)
        }
        .accessibilityLabel(row.name)
        .accessibilityValue(([row.mark.map(spoken), row.detail].compactMap { $0 }).joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func color(of mark: SessionChange.Status) -> Color {
        switch mark {
        case .modified: Color(Tokens.Status.attention)
        case .added, .untracked: Color(Tokens.Status.done)
        case .deleted: Color(Tokens.Status.failed)
        }
    }

    private func spoken(_ mark: SessionChange.Status) -> String {
        switch mark {
        case .modified: Copy.explorerRowModified()
        case .added: Copy.explorerRowAdded()
        case .untracked: Copy.explorerRowUntracked()
        case .deleted: Copy.explorerRowDeleted()
        }
    }
}
