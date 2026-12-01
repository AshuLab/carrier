import CarrierCore
import CarrierUI
import SwiftUI

/// The header of a terminal group in the sidebar and on the Terminal home: a tile in the group's colour (its folder, or the icon the person chose;
/// the chevron takes its place while the pointer is on it), the name in the group's colour, a `+` that adds a terminal to the group while the
/// pointer is on the row, the count. It is as tall as a terminal's row in the size the person chose, and its tile sits in the column of
/// the terminals' icons. A click folds it, a double-click or Rename Group opens its name for typing (`InlineNameField`), and its menu is `terminalGroupMenu`.
/// With `style == .box` the tint is the group's (`TerminalGroupBox`) and the header only darkens on hover.
struct TerminalGroupHeader: View {
    let group: TerminalGroup
    let count: Int
    /// Whether its rows are shown; a search shows every group's.
    let expanded: Bool
    /// A search opens every group, so there is nothing to fold.
    let canFold: Bool
    let editing: Bool
    var size: TerminalListSize = .large
    var style: TerminalGroupStyle = .header
    /// Terminals are being dragged over the header, which would take them in.
    var dropping = false
    /// The keyboard is on the header (the Terminal home walks the list with it).
    var highlighted = false
    let toggle: () -> Void
    let beginRename: () -> Void
    let rename: (String) -> Void
    let endRename: () -> Void
    let add: () -> Void
    let perform: (TerminalMenuAction) -> Void
    @Environment(\.pieceTheme) private var theme
    @AppStorage(Preference.appearanceDensity) private var density
    @State private var hovered = false
    @State private var overIcon = false

    private var large: Bool { size == .large }

    var body: some View {
        row
            .contextMenu {
                TerminalMenuContent(sections: terminalGroupMenu(group: group, count: count), perform: perform)
            }
            // while the name is typed the field is its own element
            .accessibilityElement(children: editing ? .contain : .combine)
            .accessibilityLabel(Copy.terminalGroupLabel(name: group.name, count: count))
            .accessibilityAddTraits(editing ? .isHeader : [.isHeader, .isButton])
            .accessibilityValue(expanded ? Copy.terminalGroupStateOpen() : Copy.terminalGroupStateFolded())
            .accessibilityHint(canFold ? (expanded ? Copy.terminalGroupCollapse() : Copy.terminalGroupExpand()) : "")
            .accessibilityAction(.default) { if editing == false, canFold { toggle() } }
            .accessibilityAction(named: group.pinned ? Copy.terminalUnpin() : Copy.terminalPin()) { perform(group.pinned ? .unpin : .pin) }
            .accessibilityAction(named: Copy.terminalGroupRename(), beginRename)
            .accessibilityAction(named: Copy.terminalGroupAddHelp(name: group.name), add)
    }

    private var row: some View {
        HStack(spacing: large ? SidebarMetrics.inset : Tokens.Space.s8) {
            title.contentShape(Rectangle())
            // the + takes its room while hidden, so the row does not move when the pointer comes in
            let shown = (hovered || dropping) && editing == false
            HStack(spacing: Tokens.Space.none) {
                TerminalRowButtons(pinned: group.pinned, sections: { terminalGroupMenu(group: group, count: count) }, perform: perform)
                IconButton(icon: .plus, name: Copy.terminalGroupAddHelp(name: group.name), action: add)
            }
            .opacity(shown ? 1 : 0).allowsHitTesting(shown)
            // invisible, so not a stop of the keyboard either
            .disabled(shown == false)
            .animation(.easeOut(duration: 0.15), value: shown)
            .accessibilityHidden(true)
            Text("\(count)")
                .sidebarFont(.detail, weight: .semibold).monospacedDigit().foregroundStyle(.secondary)
                .padding(.horizontal, Tokens.Space.s6).padding(.vertical, Tokens.Space.s1)
                .background(Capsule().fill(Color.secondary.opacity(0.15)))
        }
        .padding(.horizontal, density.rowPadding)
        .padding(.vertical, large ? density.rowPadding : density.rowPadding / 2)
        .background(shape.fill(fill))
        .contentShape(shape)
        .onHover { hovered = $0 }
        .onTapGesture { if editing == false, canFold { toggle() } }
        // the first click of a double-click folds and the second unfolds, so the name opens with the group as it was
        .simultaneousGesture(TapGesture(count: 2).onEnded { if editing == false { beginRename() } })
        .animation(.easeOut(duration: 0.12), value: hovered)
    }

    /// A header in a box has the box's corners, so its hover fills the box where the two meet: all four while the group is folded and only the top two while its
    /// rows are under it, where the box goes on. On its own it has the rows' corners.
    private var shape: UnevenRoundedRectangle {
        let top = style == .box ? Tokens.Radius.card : Tokens.Radius.control
        let bottom = style == .box && expanded ? Tokens.Space.none : top
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top)
    }

    /// Headers tint their own row; a box tints the group, so its header only shows the pointer.
    private var fill: Color {
        if dropping { return theme.accent.opacity(0.2) }
        let tint = group.projectColor.color
        switch style {
        case .header: return tint.opacity(hovered || highlighted ? 0.3 : 0.22)
        case .box: return tint.opacity(hovered || highlighted ? 0.18 : 0)
        }
    }

    private var title: some View {
        HStack(spacing: large ? SidebarMetrics.inset : Tokens.Space.s8) {
            tile
            if editing {
                InlineNameField(initial: group.name, label: Copy.terminalGroupNameField(), commit: rename, finish: endRename)
            } else {
                Text(group.name).sidebarFont(.item, weight: .semibold).foregroundStyle(group.projectColor.textColor).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: Tokens.Space.s4)
        }
    }

    /// The group's mark, in the place a terminal's icon has; the chevron replaces it under the pointer, turned down while the group is open.
    private var tile: some View {
        let side = size.tileSide
        let swaps = canFold && editing == false
        return ZStack {
            if large {
                RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(group.projectColor.color.opacity(0.45))
            }
            Group {
                if let custom = ResolvedTerminalIcon(group.icon?.content) {
                    TerminalIconMark(icon: custom, size: large ? 18 : 14, tint: group.projectColor.textColor)
                } else {
                    Glyph(.folder, size: large ? 16 : 14).foregroundStyle(group.projectColor.textColor)
                }
            }
            .opacity(overIcon && swaps ? 0 : 1)
            Glyph(.chevronRight, size: large ? 16 : 14).foregroundStyle(group.projectColor.textColor)
                .rotationEffect(.degrees(expanded ? 90 : 0))
                .opacity(overIcon && swaps ? 1 : 0)
        }
        .frame(width: side, height: side)
        .onHover { overIcon = $0 }
        .animation(.easeOut(duration: 0.12), value: overIcon)
        .animation(.easeOut(duration: 0.15), value: expanded)
    }
}

/// What a terminal's or a group's row shows under the pointer, so the context menu is not a secret: Pin or Unpin, and the ⋯ that opens that menu.
struct TerminalRowButtons: View {
    let pinned: Bool
    /// The menu's items, made when it opens.
    let sections: () -> [[TerminalMenuItem]]
    let perform: (TerminalMenuAction) -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.none) {
            IconButton(icon: pinned ? .pinOff : .pin, name: pinned ? Copy.terminalUnpin() : Copy.terminalPin()) { perform(pinned ? .unpin : .pin) }
            Menu {
                TerminalMenuContent(sections: sections(), perform: perform)
            } label: {
                Glyph(.dots, size: 14).frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(HoverFillButtonStyle())
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Copy.terminalMoreActions())
            .accessibilityLabel(Copy.terminalMoreActions())
        }
    }
}

/// A block of the Terminal list, as the sidebar and the Terminal home draw it: its label, and for a group its header and its rows in one box. Under
/// `TerminalGroupStyle.box` the group's tint is one rounded box behind the header and every row, and the gap above the group is outside it. The rows keep their
/// own padding, so a terminal's icon is in the same column whether it is in a group or not, and the box ends where the last row's own fill does. Folding is `TerminalRowsFold`, so everything under the block follows
/// it in one movement.
struct TerminalBlockBox<Header: View, Rows: View>: View {
    let block: TerminalListBlock
    let style: TerminalGroupStyle
    let reduceMotion: Bool
    @ViewBuilder let header: (TerminalGroup) -> Header
    @ViewBuilder let rows: Rows

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            if let label = block.label { TerminalSectionLabel(label: label) }
            if let group = block.group {
                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                    header(group)
                    TerminalRowsFold(open: block.open, reduceMotion: reduceMotion) { rows }
                }
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(group.projectColor.color.opacity(style == .box ? 0.16 : 0)))
                // the box clips what is drawn in it, so the fill of the last row (rounded 8) follows its corners (rounded 12)
                .modifier(TerminalBoxClip(on: style == .box))
                .padding(.top, SidebarMetrics.groupTop)
            } else {
                rows
            }
        }
        .padding(.bottom, SidebarMetrics.rowGap)
    }
}

/// Clips a group's box to its rounded corners; without a box nothing is clipped, since the drop line of a drag is drawn at the edges of the rows.
struct TerminalBoxClip: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        if on { content.clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card)) } else { content }
    }
}

/// A name typed in place of the text it renames: it takes the keyboard with the text selected, Return and a click elsewhere keep it, Escape drops it.
/// The terminal and group renames of the list use it; `commit` gets the text as typed and the model cleans it.
struct InlineNameField: View {
    let initial: String
    let label: String
    /// The text's size in the list: a group's name is `.group`, a terminal's is `.item`.
    var font: SidebarMetrics.Level = .group
    let commit: (String) -> Void
    /// Called once the field is done, however it ended.
    let finish: () -> Void
    @State private var text = ""
    @State private var done = false
    @FocusState private var focused: Bool

    var body: some View {
        TextField(label, text: $text)
            .textFieldStyle(.plain)
            .sidebarFont(font)
            .focused($focused)
            .onAppear { text = initial }
            // after the menu that opened it has closed and given the keyboard back
            .task {
                try? await Task.sleep(for: .milliseconds(80))
                focused = true
            }
            .onSubmit { end(keep: true) }
            .onExitCommand { end(keep: false) }
            .onChange(of: focused) { if focused == false { end(keep: true) } }
            .accessibilityLabel(label)
    }

    private func end(keep: Bool) {
        guard done == false else { return }
        done = true
        if keep { commit(text) }
        finish()
    }
}

/// `Pinned` over the pinned terminals and groups and `Terminals` over the rest, drawn only while something is pinned (`TerminalSidebarSection.label`).
struct TerminalSectionLabel: View {
    let label: TerminalSidebarSection.Label

    var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            if label == .pinned { Glyph(.pin, size: 9) }
            Text(label == .pinned ? Copy.terminalSectionPinned() : Copy.terminalSectionRest()).textCase(.uppercase)
        }
        .sidebarFont(.detail, weight: .semibold)
        .foregroundStyle(.tertiary)
        .padding(.horizontal, SidebarMetrics.inset)
        .padding(.top, SidebarMetrics.groupTop)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The rows of a group under its header. Folding closes them over their own height as they fade (`Reveal`), so the blocks under follow the layout in one
/// movement; once closed they are taken out, so the rows of a folded group are not drawn or read any more (each row of a list reads its terminal's tty
/// while it is on screen), and they are put back, closed, a moment before they open.
struct TerminalRowsFold<Content: View>: View {
    let open: Bool
    let reduceMotion: Bool
    @ViewBuilder let content: Content
    @State private var mounted: Bool
    @State private var shown: Bool

    init(open: Bool, reduceMotion: Bool, @ViewBuilder content: () -> Content) {
        self.open = open
        self.reduceMotion = reduceMotion
        self.content = content()
        _mounted = State(initialValue: open)
        _shown = State(initialValue: open)
    }

    var body: some View {
        // a stack and not a `Group`: with the rows taken out a `Group` is nothing at all, and what hangs on nothing (the task below) never runs again
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            if mounted {
                content
                    .modifier(Reveal(progress: shown ? 1 : 0))
                    .allowsHitTesting(shown)
                    .accessibilityHidden(shown == false)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: shown)
            }
        }
        // a change of `open` cancels the task of the one before, so a fold and an unfold in quick succession (the two clicks of a double-click) never
        // leave the last one's work to a stale answer
        .task(id: open) {
            if open {
                guard shown == false else { return }
                mounted = true
                // a frame with the rows closed, so they open from there and do not appear open
                try? await Task.sleep(for: .milliseconds(32))
                if Task.isCancelled == false { shown = true }
            } else {
                guard mounted else { return }
                shown = false
                try? await Task.sleep(for: .milliseconds(450))
                if Task.isCancelled == false { mounted = false }
            }
        }
    }
}
