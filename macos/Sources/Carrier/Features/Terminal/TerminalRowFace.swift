import CarrierCore
import CarrierUI
import SwiftUI

/// What one standalone terminal looks like in the list, in the size the person chose on Settings › Terminal: Large is a tile with the process
/// icon and two lines (the name, then the folder), Small one line with a bare icon. The sidebar and the Terminal home both draw it, and wrap it
/// in their own fill and menu. A terminal with several splits shows their icons together and a chevron that opens one `TerminalSplitFace` each.
struct TerminalRowFace: View {
    let summary: StandaloneTerminalSummary
    let size: TerminalListSize
    /// The colour of the tile (the group's, or the terminal's own) and the person's own icon, which replaces the process icon.
    var look = TerminalLook()
    /// What its shells said of the last command, for the card.
    let status: TerminalStatusModel
    /// What runs in its panes, read while the row is on screen: the program that gives each icon.
    let process: TerminalProcessModel
    let expanded: Bool
    let toggle: () -> Void
    /// The row the keyboard is on, which shows its close button as the pointer does.
    var highlighted = false
    /// The Terminal home also says how many tabs and panes the terminal has, and names the terminal on its close button.
    var showsCounts = false
    var closeName: String?
    /// Pinned: the hover button says Unpin instead of Pin.
    var pinned = false
    /// The name is open for typing (`InlineNameField`): `rename` gets the text as typed and `endRename` is called once it is done.
    var editing = false
    var rename: (String) -> Void = { _ in }
    var endRename: () -> Void = {}
    /// The row is being dragged, which keeps its tooltip closed.
    var dragging = false
    let close: () -> Void
    /// The context menu's items, made when the ⋯ opens, and what runs them: Pin and the ⋯ under the pointer; none draws neither.
    var menu: (() -> [[TerminalMenuItem]])?
    var perform: (TerminalMenuAction) -> Void = { _ in }
    @State private var hovered = false
    /// The pointer is on the icon of a terminal with splits, where the chevron takes the icons' place.
    @State private var overIcon = false
    @Environment(\.rowState) private var rowState
    @AppStorage(Preference.appearanceDensity) private var density
    private static let titleLine: CGFloat = 17, detailLine: CGFloat = 15

    private var panes: [TerminalPane] { summary.panes }
    private var custom: ResolvedTerminalIcon? { ResolvedTerminalIcon(look.icon) }
    private var tint: Color? { look.color?.color }
    private var split: Bool { panes.count > 1 }

    /// The detail line's colour: the system's grey on a row at rest, and the words' own colour a little dimmed on the chosen one, since the grey is about 2:1 on
    /// the darker fill a group gives it (the dimmed words are 4.5:1 or more over the eight hues in every theme).
    private func detailInk(_ grey: HierarchicalShapeStyle) -> AnyShapeStyle {
        rowState == .selected ? AnyShapeStyle(Color.primary.opacity(0.75)) : AnyShapeStyle(grey)
    }

    var body: some View {
        HStack(spacing: size == .large ? SidebarMetrics.inset : Tokens.Space.s8) {
            icon
            switch size {
            case .large:
                VStack(alignment: .leading, spacing: SidebarMetrics.lineGap) {
                    name.frame(height: Self.titleLine, alignment: .leading)
                    Text(showsCounts ? summary.subtitle() : abbreviatedTerminalPath(summary.workingDirectory))
                        .sidebarFont(.detail)
                        .foregroundStyle(detailInk(.secondary))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(height: Self.detailLine, alignment: .leading)
                }
            case .small:
                name.layoutPriority(1)
                Text(abbreviatedTerminalPath(summary.workingDirectory))
                    .sidebarFont(.detail)
                    .foregroundStyle(detailInk(.tertiary))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: Tokens.Space.s4)
            trailing
        }
        .padding(.horizontal, density.rowPadding)
        .padding(.vertical, size == .large ? density.rowPadding : density.rowPadding / 2)
        .onHover { hovered = $0 }
        .task(id: panes.map(\.id)) { await process.watch(panes.map(\.id)) }
        .terminalTooltip(title: summary.title(), process: process.kind(of: summary), enabled: editing == false && dragging == false) { _ in
            TerminalTooltipFacts(summary: summary, status: status, process: process)
        }
        // while the name is typed the field is its own element; the chevron is a control of its own, so VoiceOver gets it as an action
        .accessibilityElement(children: editing ? .contain : .combine)
        .accessibilityLabel(Copy.terminalRowLabel(title: summary.title(), subtitle: [summary.subtitle(), process.running(of: summary)?.program, pinned ? Copy.terminalPinnedState() : nil].compactMap { $0 }.joined(separator: " · ")))
        .accessibilityAction(named: Copy.terminalClose(), close)
        .accessibilityActions {
            if split { Button(chevronName, action: toggle) }
            if menu != nil { Button(pinned ? Copy.terminalUnpin() : Copy.terminalPin()) { perform(pinned ? .unpin : .pin) } }
        }
    }

    /// The terminal's name, or the field it is typed in.
    @ViewBuilder private var name: some View {
        if editing {
            InlineNameField(initial: summary.title(), label: Copy.terminalNameField(), font: .item, commit: rename, finish: endRename)
        } else {
            Text(summary.title()).sidebarFont(.item).lineLimit(1).truncationMode(.tail)
        }
    }

    /// The icon; on a terminal with splits the chevron takes its place under the pointer and a click on it opens or closes the splits.
    @ViewBuilder private var icon: some View {
        if split {
            Button(action: toggle) { iconFace }
                .buttonStyle(.plain)
                .onHover { overIcon = $0 }
                .help(chevronName)
                .accessibilityLabel(chevronName)
        } else {
            iconFace
        }
    }

    private var chevronMark: some View {
        Glyph(.chevronRight, size: size == .large ? 16 : 14).foregroundStyle(.secondary)
            .rotationEffect(.degrees(expanded ? 90 : 0))
            .opacity(overIcon ? 1 : 0)
            .animation(.easeOut(duration: 0.15), value: expanded)
    }

    @ViewBuilder private var iconFace: some View {
        switch size {
        case .large:
            ZStack {
                RoundedRectangle(cornerRadius: Tokens.Radius.tile)
                    .fill(tint?.opacity(0.2) ?? Color.secondary.opacity(0.14))
                    .frame(width: TerminalListSize.large.tileSide, height: TerminalListSize.large.tileSide)
                if split {
                    // up to four icons, so the number of splits is seen from the tile; the person's own icon is a small mark on its corner
                    Group {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(12), spacing: Tokens.Space.s2), count: 2), spacing: Tokens.Space.s2) {
                            ForEach(panes.prefix(4)) { pane in
                                TerminalProcessIcon(process: process.kind(of: pane), size: 10)
                            }
                        }
                        .frame(width: 26)
                        if let custom {
                            TerminalIconMark(icon: custom, size: 10, tint: tint ?? .primary)
                                .padding(Tokens.Space.s2)
                                .background(RoundedRectangle(cornerRadius: Tokens.Radius.tiny).fill(.background))
                                .offset(x: 4, y: 4)
                                .frame(width: TerminalListSize.large.tileSide, height: TerminalListSize.large.tileSide, alignment: .bottomTrailing)
                        }
                    }
                    .opacity(overIcon ? 0 : 1)
                    chevronMark
                } else if let custom {
                    TerminalIconMark(icon: custom, size: 16, tint: tint ?? .secondary)
                } else {
                    TerminalProcessIcon(process: process.kind(of: summary), size: 14)
                }
            }
            .animation(.easeOut(duration: 0.12), value: overIcon)
        case .small:
            Group {
                if let custom {
                    TerminalIconMark(icon: custom, size: 14, tint: tint ?? .secondary).frame(width: TerminalListSize.small.tileSide)
                } else {
                    TerminalProcessIcon(process: process.kind(of: summary), size: 14).frame(width: TerminalListSize.small.tileSide)
                }
            }
            .opacity(split && overIcon ? 0 : 1)
            .overlay { if split { chevronMark } }
            .animation(.easeOut(duration: 0.12), value: overIcon)
        }
    }

    /// The count of splits (Small) and, under the pointer, the close button in its place.
    @ViewBuilder private var trailing: some View {
        let active = hovered || highlighted
        ZStack(alignment: .trailing) {
            if size == .small, split {
                Label("\(panes.count)", icon: .layoutColumns, size: 11)
                    .labelStyle(.titleAndIcon)
                    .sidebarFont(.detail, weight: .semibold).monospacedDigit()
                    .foregroundStyle(.secondary)
                    .opacity(active ? 0 : 1)
                    .accessibilityLabel(Copy.terminalPanesCount(count: panes.count))
            }
            // on the selected row the button is there for the keyboard and VoiceOver, and is seen under the pointer
            if active || rowState == .selected {
                HStack(spacing: Tokens.Space.none) {
                    if let menu { TerminalRowButtons(pinned: pinned, sections: menu, perform: perform) }
                    IconButton(icon: .close, name: closeName ?? Copy.terminalCloseTerminalName(), action: close)
                }
                .opacity(active ? 1 : 0)
            }
        }
    }

    /// What the chevron opens: the tabs of a terminal that has several, else its splits.
    private var chevronName: String {
        switch (summary.tabs.count > 1, expanded) {
        case (true, true): Copy.terminalHideTabs()
        case (true, false): Copy.terminalShowTabs()
        case (false, true): Copy.terminalHidePanes()
        case (false, false): Copy.terminalShowPanes()
        }
    }
}

extension TerminalProcess {
    /// The colour of a process's symbol (the marks of providers and languages keep their own): a plain shell is neutral and each tool has its own, from the design tokens.
    var tint: Color {
        switch self {
        case .packages, .make: Color(Tokens.ToolCall.shell)
        case .git: Color(Tokens.ToolCall.mcp)
        case .agent: .primary
        case .tail: .backgroundWork
        case .ssh: Color(Tokens.ToolCall.subagents)
        default: .secondary
        }
    }
}

extension TerminalListSize {
    /// The side of the icon tile of a row, in the column a group's tile and the sub-rows' icons line up with.
    var tileSide: CGFloat { self == .large ? 32 : 18 }
}
