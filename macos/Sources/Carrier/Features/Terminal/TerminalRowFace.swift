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
    /// The git branch and changes of the terminal's folder, read while the row is on screen.
    let git: TerminalGitModel
    let expanded: Bool
    let toggle: () -> Void
    /// The row the keyboard is on, which shows its close button as the pointer does.
    var highlighted = false
    /// The Terminal home also says how many tabs and panes the terminal has, and names the terminal on its close button.
    var showsCounts = false
    var closeName: String?
    let close: () -> Void
    @State private var hovered = false
    @Environment(\.rowState) private var rowState
    @AppStorage(Preference.appearanceDensity) private var density
    private static let titleLine: CGFloat = 17, detailLine: CGFloat = 15

    private var panes: [TerminalPane] { summary.panes }
    private var custom: ResolvedTerminalIcon? { ResolvedTerminalIcon(look.icon) }
    private var tint: Color? { look.color?.color }
    private var split: Bool { panes.count > 1 }
    private var gitState: GitState? { git.state(for: summary.workingDirectory) }
    /// What reads the folder again: a new folder, and the row being chosen (the first read is when the row is shown).
    private struct GitWatch: Hashable { var folder: String, chosen: Bool }

    var body: some View {
        HStack(spacing: size == .large ? SidebarMetrics.inset : Tokens.Space.s8) {
            icon
            switch size {
            case .large:
                VStack(alignment: .leading, spacing: SidebarMetrics.lineGap) {
                    Text(summary.title())
                        .sidebarFont(.item)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(height: Self.titleLine, alignment: .leading)
                    HStack(spacing: Tokens.Space.s6) {
                        Text(showsCounts ? summary.subtitle() : abbreviatedTerminalPath(summary.workingDirectory))
                            .sidebarFont(.detail)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let gitState { TerminalGitLine(state: gitState).layoutPriority(1) }
                    }
                    .frame(height: Self.detailLine, alignment: .leading)
                }
            case .small:
                Text(summary.title())
                    .sidebarFont(.item)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)
                // no status that matters yet, so the line is the branch when there is one and the folder when there is not
                if let gitState {
                    TerminalGitLine(state: gitState)
                } else {
                    Text(abbreviatedTerminalPath(summary.workingDirectory))
                        .sidebarFont(.detail)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: Tokens.Space.s4)
            trailing
            if split { chevron }
        }
        .padding(.horizontal, density.rowPadding)
        .padding(.vertical, size == .large ? density.rowPadding : density.rowPadding / 2)
        .onHover { hovered = $0 }
        .task(id: GitWatch(folder: summary.workingDirectory, chosen: rowState == .selected)) { await git.watch(summary.workingDirectory) }
        .help(Copy.terminalRowHelp(title: summary.title(), folder: summary.workingDirectory))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Copy.terminalRowLabel(title: summary.title(), subtitle: [summary.subtitle(), gitState?.label()].compactMap { $0 }.joined(separator: " · ")))
        .accessibilityAction(named: Copy.terminalClose(), close)
    }

    @ViewBuilder private var icon: some View {
        switch size {
        case .large:
            ZStack {
                RoundedRectangle(cornerRadius: Tokens.Radius.tile)
                    .fill(tint?.opacity(0.2) ?? Color.secondary.opacity(0.14))
                    .frame(width: 32, height: 32)
                if split {
                    // up to four icons, so the number of splits is seen from the tile; the person's own icon is a small mark on its corner
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(12), spacing: Tokens.Space.s2), count: 2), spacing: Tokens.Space.s2) {
                        ForEach(panes.prefix(4)) { pane in
                            Glyph(pane.process.icon, size: 10).foregroundStyle(pane.process.tint)
                        }
                    }
                    .frame(width: 26)
                    if let custom {
                        TerminalIconMark(icon: custom, size: 10, tint: tint ?? .primary)
                            .padding(Tokens.Space.s2)
                            .background(RoundedRectangle(cornerRadius: Tokens.Radius.tiny).fill(.background))
                            .offset(x: 4, y: 4)
                            .frame(width: 32, height: 32, alignment: .bottomTrailing)
                    }
                } else if let custom {
                    TerminalIconMark(icon: custom, size: 16, tint: tint ?? .secondary)
                } else {
                    Glyph(summary.activeTab.activePane?.process.icon ?? .terminal, size: 14)
                        .foregroundStyle(summary.activeTab.activePane?.process.tint ?? .secondary)
                }
            }
        case .small:
            if let custom {
                TerminalIconMark(icon: custom, size: 14, tint: tint ?? .secondary).frame(width: 18)
            } else {
                let process = summary.activeTab.activePane?.process ?? .shell
                Glyph(process.icon, size: 14).foregroundStyle(process.tint).frame(width: 18)
            }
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
                IconButton(icon: .close, name: closeName ?? Copy.terminalCloseTerminalName(), action: close)
                    .opacity(active ? 1 : 0)
            }
        }
    }

    private var chevron: some View {
        Button(action: toggle) {
            Glyph(.chevronRight, size: 9).foregroundStyle(.secondary)
                .rotationEffect(.degrees(expanded ? 90 : 0))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(expanded ? Copy.terminalHidePanes() : Copy.terminalShowPanes())
        .accessibilityLabel(expanded ? Copy.terminalHidePanes() : Copy.terminalShowPanes())
    }
}

/// The branch of a terminal's folder with an orange dot when the tree has changes and `↑n` in green for the commits not yet pushed; a long branch name is cut at the end.
struct TerminalGitLine: View {
    let state: GitState

    var body: some View {
        HStack(spacing: Tokens.Space.s3) {
            Glyph(.gitBranch, size: 10).foregroundStyle(.tertiary)
            Text(state.branchName()).lineLimit(1).truncationMode(.tail).foregroundStyle(.tertiary)
            if state.changed {
                Circle().fill(Color(Tokens.Status.attention)).frame(width: 5, height: 5).help(Copy.terminalGitChanges())
            }
            if state.ahead > 0 {
                Text("↑\(state.ahead)").foregroundStyle(Color(Tokens.Status.done)).fixedSize().help(Copy.terminalGitAhead(count: state.ahead))
            }
        }
        .sidebarFont(.detail)
        .frame(maxWidth: 130, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.label())
    }
}

/// One split of a terminal, under its row while the row is open: its process icon, its name and its folder.
struct TerminalSplitFace: View {
    let pane: TerminalPane
    let size: TerminalListSize
    @AppStorage(Preference.appearanceDensity) private var density

    var body: some View {
        HStack(spacing: size == .large ? Tokens.Space.s10 : Tokens.Space.s8) {
            if size == .large {
                ZStack {
                    RoundedRectangle(cornerRadius: Tokens.Radius.small)
                        .fill(Color.secondary.opacity(0.14))
                        .frame(width: 24, height: 24)
                    Glyph(pane.process.icon, size: 12).foregroundStyle(pane.process.tint)
                }
            } else {
                Glyph(pane.process.icon, size: 13).foregroundStyle(pane.process.tint).frame(width: 18)
            }
            if size == .large {
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    name
                    folder.foregroundStyle(.secondary)
                }
            } else {
                name
                folder.foregroundStyle(.tertiary)
            }
            Spacer(minLength: Tokens.Space.s4)
        }
        .padding(.horizontal, density.rowPadding)
        .padding(.vertical, size == .large ? Tokens.Space.s4 : density.rowPadding / 2)
        .help(Copy.terminalRowHelp(title: pane.displayTitle(), folder: pane.workingDirectory))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Copy.terminalRowLabel(title: pane.displayTitle(), subtitle: abbreviatedTerminalPath(pane.workingDirectory)))
    }

    private var name: some View {
        Text(pane.displayTitle()).sidebarFont(.detail, weight: .medium).lineLimit(1).truncationMode(.tail).layoutPriority(1)
    }

    private var folder: some View {
        Text(abbreviatedTerminalPath(pane.workingDirectory)).scaledFont(11).lineLimit(1).truncationMode(.middle)
    }
}

extension TerminalSplitFace {
    /// How far a split sits in from its terminal's row: the prototype's 18 (Large) and 14 (Small).
    static func indent(_ size: TerminalListSize) -> CGFloat { size == .large ? Tokens.Space.s18 : Tokens.Space.s14 }
}

extension TerminalProcess {
    /// The colour of the process's icon: a plain shell is neutral and each program has its own, from the design tokens (`toolCall.*`, `status.background`, `projectColor.red`).
    var tint: Color {
        switch self {
        case .shell: .secondary
        case .pnpm: Color(Tokens.ToolCall.shell)
        case .claude, .git: Color(Tokens.ToolCall.mcp)
        case .swift: Color(Tokens.ProjectColor.red)
        case .tail: .backgroundWork
        case .ssh: Color(Tokens.ToolCall.subagents)
        }
    }
}
