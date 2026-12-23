#if os(macOS) // macOS only: it draws `FileIconView`, the file explorer's, which stays on the Mac
import CarrierCore
import SwiftUI

/// A tree of files and folders as a list of rows, with the keyboard of a tree (the keys are told, the owner answers with the rows and the selection) and, for VoiceOver,
/// each row's kind, state and level. The chosen row is filled, in the accent and with a ring while the tree has the keyboard.
/// With `choose`, Return calls it instead of opening or closing the folder (a tree that picks a folder). `label` is what VoiceOver calls the tree; `flat` is for a list of matches, whose
/// folders do not open in place and have no chevron.
/// With `menu`, a row has a context menu: the owner says, when it opens, the groups of actions the row offers (a divider between groups).
public struct FileTree: View {
    /// One line of a row's menu.
    public struct Action: Identifiable {
        public let title: String
        public let run: () -> Void
        public var id: String { title }

        public init(_ title: String, run: @escaping () -> Void) { (self.title, self.run) = (title, run) }
    }

    let rows: [FileTreeRow]
    let selected: String?
    let menu: ((FileTreeRow) -> [[Action]])?
    let choose: (() -> Void)?
    let label: String
    let flat: Bool
    /// A click: the row is chosen, and a folder opened or closed.
    let click: (FileTreeRow) -> Void
    let press: (FileTreeKey) -> Void
    @FocusState private var focused: Bool
    /// The tree has shown what was chosen when it came, or the person has acted on it: rows that arrive or change later never scroll it.
    @State private var shown = false

    public init(
        rows: [FileTreeRow], selected: String?, menu: ((FileTreeRow) -> [[Action]])? = nil, label: String = Copy.explorerTree(), flat: Bool = false, choose: (() -> Void)? = nil,
        click: @escaping (FileTreeRow) -> Void, press: @escaping (FileTreeKey) -> Void
    ) {
        (self.rows, self.selected, self.menu, self.choose, self.click, self.press) = (rows, selected, menu, choose, click, press)
        (self.label, self.flat) = (label, flat)
    }

    private static let keys: [KeyEquivalent: FileTreeKey] = [
        .upArrow: .up, .downArrow: .down, .leftArrow: .left, .rightArrow: .right, .home: .home, .end: .end, .return: .activate, .space: .activate,
    ]

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    ForEach(rows) { row in
                        FileTreeLine(row: row, selected: row.selectable && row.path == selected, focused: focused, flat: flat, menu: menu) {
                            (focused, shown) = (true, true)
                            click(row)
                        }
                        .id(row.id)
                    }
                }
                .padding(Tokens.Space.s6)
            }
            .focusable()
            .focused($focused)
            .focusEffectDisabled()
            .onKeyPress(keys: Set(Self.keys.keys)) { event in
                guard event.modifiers.contains(.command) == false, let key = Self.keys[event.key] else { return .ignored }
                shown = true
                if event.key == .return, let choose { choose() } else { press(key) }
                return .handled
            }
            // the keyboard that arrives with nothing chosen chooses the first row, so there is something to see
            .onChange(of: focused) { if focused, selected == nil { press(.home) } }
            .onChange(of: selected) { if let selected { proxy.scrollTo(selected) } }
            // a tree that comes, or comes back after a file had the panel to itself, shows what is chosen: once its row is there, which may be after its folders are read
            .onChange(of: rows.contains { $0.selectable && $0.path == selected }, initial: true) { _, listed in
                guard listed, shown == false, let selected else { return }
                shown = true
                Task { proxy.scrollTo(selected) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

private struct FileTreeLine: View {
    @Environment(\.pieceTheme) private var theme
    let row: FileTreeRow
    let selected: Bool
    let focused: Bool
    let flat: Bool
    let menu: ((FileTreeRow) -> [[FileTree.Action]])?
    let click: () -> Void
    @State private var hovered = false

    private var indent: CGFloat { CGFloat(row.depth) * Tokens.Space.s14 }

    var body: some View {
        switch row.kind {
        case .loading:
            SkeletonBar(width: 120, height: 10)
                .padding(.leading, indent + Tokens.Space.s24).padding(.vertical, Tokens.Space.s6)
                .accessibilityElement()
                .accessibilityLabel(Copy.explorerRowReading())
        case .cut(let shown):
            AlertView(line: Copy.explorerCut(count: shown)).plain()
                .padding(.leading, indent + Tokens.Space.s6).padding(.vertical, Tokens.Space.s5)
        case .changesCut(let shown):
            AlertView(line: Copy.explorerChangesCut(count: shown)).plain()
                .padding(.leading, indent + Tokens.Space.s6).padding(.vertical, Tokens.Space.s5)
        case .searchCut(let shown):
            AlertView(line: Copy.explorerSearchCut(count: shown)).plain()
                .padding(.leading, indent + Tokens.Space.s6).padding(.vertical, Tokens.Space.s5)
        case .folder, .file, .link:
            entry
        }
    }

    private var open: Bool? { if case .folder(let open) = row.kind { open } else { nil } }

    private var entry: some View {
        Button(action: click) {
            HStack(spacing: Tokens.Space.s5) {
                Group {
                    if let open, flat == false { Glyph(open ? .chevronDown : .chevronRight, size: 9).foregroundStyle(.secondary) }
                }
                .frame(width: 10)
                FileIconView(path: open == nil ? row.path : row.path + "/", size: 16).frame(width: 16)
                Text(row.name).scaledFont(12).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(row.ignored ? .secondary : .primary)
                    .layoutPriority(1)
                if let detail = row.detail { Text(detail).scaledFont(11).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head) }
                Spacer(minLength: Tokens.Space.none)
                if let mark = row.mark {
                    Text(mark.rawValue).scaledFont(11, weight: .semibold).foregroundStyle(color(of: mark)).fixedSize().layoutPriority(2)
                } else if row.holdsChanges {
                    Circle().fill(Color(Tokens.Status.attention)).frame(width: 6, height: 6)
                }
            }
            .padding(.leading, indent + Tokens.Space.s6).padding(.trailing, Tokens.Space.s6).padding(.vertical, Tokens.Space.s4)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.small).fill(fill))
            .overlay { if selected, focused { RoundedRectangle(cornerRadius: Tokens.Radius.small).strokeBorder(theme.accent, lineWidth: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // the tree holds the keyboard, not each row
        .focusable(false)
        .onPointerOver { hovered = $0 }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .tooltip(row.path)
        .accessibilityLabel(row.name)
        .accessibilityValue(spoken)
        .accessibilityAddTraits(selected ? .isSelected : [])
        // asked when the menu opens: what a row offers may look at the disk
        .contextMenu {
            let actions = menu?(row) ?? []
            ForEach(actions.indices, id: \.self) { group in
                if group > 0 { Divider() }
                ForEach(actions[group]) { action in Button(action.title, action: action.run) }
            }
        }
    }

    private var fill: Color {
        if selected { return focused ? theme.accent.opacity(0.22) : Color.primary.opacity(0.1) }
        return Color.primary.opacity(hovered ? 0.06 : 0)
    }

    private func color(of mark: SessionChange.Status) -> Color {
        switch mark {
        case .modified: Color(Tokens.Status.attention)
        case .added, .untracked: Color(Tokens.Status.done)
        case .deleted: Color(Tokens.Status.failed)
        }
    }

    private var spoken: String {
        var words = [kindSpoken]
        switch row.mark {
        case .modified: words.append(Copy.explorerRowModified())
        case .added: words.append(Copy.explorerRowAdded())
        case .untracked: words.append(Copy.explorerRowUntracked())
        case .deleted: words.append(Copy.explorerRowDeleted())
        case nil: if row.holdsChanges { words.append(Copy.explorerRowHoldsChanges()) }
        }
        if let detail = row.spokenDetail ?? row.detail { words.append(detail) }
        return words.joined(separator: ", ")
    }

    private var kindSpoken: String {
        let level = row.depth + 1
        return switch row.kind {
        case .folder(true): Copy.explorerRowFolderOpen(level: level)
        case .folder(false): Copy.explorerRowFolderClosed(level: level)
        case .link: Copy.explorerRowLink(level: level)
        default: Copy.explorerRowFile(level: level)
        }
    }
}
#endif
