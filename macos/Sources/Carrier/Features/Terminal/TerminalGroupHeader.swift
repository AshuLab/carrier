import CarrierCore
import CarrierUI
import SwiftUI

/// The header of a terminal group in the sidebar and on the Terminal home: its colour, name, count and a chevron. A click folds it, a double-click
/// or Rename Group opens its name for typing (`InlineNameField`), and its menu is `terminalGroupMenu`.
struct TerminalGroupHeader: View {
    let group: TerminalGroup
    let count: Int
    /// How many of its terminals need the person, failed or ended unseen: shown folded too.
    let pills: TerminalPills
    /// Whether its rows are shown; a search shows every group's.
    let expanded: Bool
    /// A search opens every group, so there is nothing to fold.
    let canFold: Bool
    let editing: Bool
    /// Terminals are being dragged over the header, which would take them in.
    var dropping = false
    let toggle: () -> Void
    let beginRename: () -> Void
    let rename: (String) -> Void
    let endRename: () -> Void
    let perform: (TerminalMenuAction) -> Void
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        Group {
            if editing {
                label
            } else {
                Button { if canFold { toggle() } } label: { label }
                    .buttonStyle(HoverFillButtonStyle())
                    // the first click of a double-click folds and the second unfolds, so the name opens with the group as it was
                    .simultaneousGesture(TapGesture(count: 2).onEnded { beginRename() })
                    .accessibilityHint(expanded ? Copy.terminalGroupCollapse() : Copy.terminalGroupExpand())
            }
        }
        .padding(.top, SidebarMetrics.groupTop)
        .contextMenu {
            TerminalMenuContent(sections: terminalGroupMenu(group: group, count: count), perform: perform)
        }
        // while the name is typed the field is its own element
        .accessibilityElement(children: editing ? .contain : .combine)
        .accessibilityLabel(([Copy.terminalGroupLabel(name: group.name, count: count)] + pills.spoken()).joined(separator: ", "))
        .accessibilityAction(named: Copy.terminalGroupRename(), beginRename)
    }

    private var label: some View {
        HStack(spacing: Tokens.Space.s8) {
            Glyph(.chevronRight, size: 9).foregroundStyle(.secondary)
                .rotationEffect(.degrees(expanded ? 90 : 0))
                .opacity(canFold ? 1 : 0)
                .frame(width: 12)
            if let custom = ResolvedTerminalIcon(group.icon?.content) {
                TerminalIconMark(icon: custom, size: 14, tint: group.projectColor.color).frame(width: 14, height: 14)
            } else {
                RoundedRectangle(cornerRadius: Tokens.Radius.tiny).fill(group.projectColor.color).frame(width: 9, height: 9)
            }
            if editing {
                InlineNameField(initial: group.name, label: Copy.terminalGroupNameField(), commit: rename, finish: endRename)
            } else {
                Text(group.name).sidebarFont(.group).foregroundStyle(.primary).lineLimit(1).truncationMode(.tail)
                if group.pinned { PinMark() }
            }
            Spacer(minLength: Tokens.Space.s4)
            TerminalPillsView(pills: pills)
            Text("\(count)").sidebarFont(.detail, weight: .semibold).monospacedDigit().foregroundStyle(.tertiary)
        }
        .frame(height: 22).padding(.horizontal, SidebarMetrics.inset)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(theme.accent.opacity(dropping ? 0.2 : 0)))
        .contentShape(Rectangle())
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

/// The pills of a group's header: how many of its terminals need the person (orange), failed (red) or ended unseen (green). Each carries a symbol and a
/// count and its words are its help, so no state is told by colour alone.
struct TerminalPillsView: View {
    let pills: TerminalPills

    var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            pill("!", pills.needsYou, .needsYou, Copy.terminalGroupPillNeedsYou(count: pills.needsYou))
            pill("✗", pills.failed, .failed, Copy.terminalGroupPillFailed(count: pills.failed))
            pill("✓", pills.done, .done, Copy.terminalGroupPillDone(count: pills.done))
        }
    }

    @ViewBuilder private func pill(_ symbol: String, _ count: Int, _ kind: TerminalStatus.Kind, _ words: String) -> some View {
        if count > 0, let tint = kind.tint {
            Text("\(symbol) \(count)")
                .sidebarFont(.detail, weight: .semibold).monospacedDigit()
                .foregroundStyle(tint)
                .padding(.horizontal, Tokens.Space.s6)
                .background(Capsule().fill(tint.opacity(0.16)))
                .fixedSize()
                .help(words)
                .accessibilityHidden(true)
        }
    }
}
