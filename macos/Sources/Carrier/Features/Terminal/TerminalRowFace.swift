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
    /// What its shells said of the last command, and whether it ended unseen.
    let status: TerminalStatusModel
    /// What runs in its panes, read while the row is on screen: the ports it serves and the host of an ssh.
    let process: TerminalProcessModel
    let expanded: Bool
    let toggle: () -> Void
    /// The row the keyboard is on, which shows its close button as the pointer does.
    var highlighted = false
    /// The Terminal home also says how many tabs and panes the terminal has, and names the terminal on its close button.
    var showsCounts = false
    var closeName: String?
    /// Pinned: a small pin mark after the name, on both of the rows a pinned terminal has.
    var pinned = false
    /// The name is open for typing (`InlineNameField`): `rename` gets the text as typed and `endRename` is called once it is done.
    var editing = false
    var rename: (String) -> Void = { _ in }
    var endRename: () -> Void = {}
    let close: () -> Void
    @State private var hovered = false
    /// The green lap of a command that just ended unseen, kept for as long as it takes.
    @State private var lap = false
    @Environment(\.rowState) private var rowState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Preference.appearanceDensity) private var density
    private static let titleLine: CGFloat = 17, detailLine: CGFloat = 15

    private var panes: [TerminalPane] { summary.panes }
    private var custom: ResolvedTerminalIcon? { ResolvedTerminalIcon(look.icon) }
    private var tint: Color? { look.color?.color }
    private var split: Bool { panes.count > 1 }
    private var gitState: GitState? { git.state(for: summary.workingDirectory) }
    /// What the terminal did, as of now: the layout only needs to know whether there is something and whether it matters, so it does not tick.
    private var current: TerminalStatus? { status.status(of: summary, now: Date()) }
    /// The command that ended last in any of the panes, which is what starts the lap.
    private var lastEnded: TerminalLastCommand? { panes.compactMap { status.lastCommands[$0.id] }.max { $0.endedAt < $1.endedAt } }
    private var ports: [Int] { process.ports(of: summary) }
    /// The host when a pane's foreground program is ssh: its row says so, in place of the branch of a folder that is not where the shell is.
    private var host: String? { process.sshHost(of: summary) }
    /// What reads the folder again: a new folder, and the row being chosen (the first read is when the row is shown).
    private struct GitWatch: Hashable { var folder: String, chosen: Bool }

    var body: some View {
        HStack(spacing: size == .large ? SidebarMetrics.inset : Tokens.Space.s8) {
            icon
            switch size {
            case .large:
                VStack(alignment: .leading, spacing: SidebarMetrics.lineGap) {
                    name.frame(height: Self.titleLine, alignment: .leading)
                    HStack(spacing: Tokens.Space.s6) {
                        // what the terminal did, and with nothing to tell the folder; the branch sits beside either
                        if current != nil {
                            TerminalStatusText(summary: summary, status: status).sidebarFont(.detail)
                        } else {
                            Text(showsCounts ? summary.subtitle() : abbreviatedTerminalPath(summary.workingDirectory))
                                .sidebarFont(.detail)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        if let host { TerminalRemotePill(host: host) } else if let gitState { TerminalGitLine(state: gitState).layoutPriority(1) }
                    }
                    .frame(height: Self.detailLine, alignment: .leading)
                }
            case .small:
                name.layoutPriority(1)
                // only what needs the person is told, ahead of the branch; otherwise the line is the branch when there is one and the folder when there is not
                if let current, current.matters {
                    TerminalStatusText(summary: summary, status: status).sidebarFont(.detail)
                } else if let host {
                    TerminalRemotePill(host: host)
                } else if let gitState {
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
            TerminalPortPill(ports: ports)
            trailing
            if split { chevron }
        }
        .padding(.horizontal, density.rowPadding)
        .padding(.vertical, size == .large ? density.rowPadding : density.rowPadding / 2)
        .onHover { hovered = $0 }
        .onChange(of: lastEnded?.endedAt) {
            // a command that ended well in a terminal nobody looks at goes once round in green, as a session whose turn ended; with Reduce Motion the word is enough
            guard let last = lastEnded, last.failed == false, status.isUnread(summary.id), reduceMotion == false else { return }
            lap = true
            Task { try? await Task.sleep(for: .seconds(1.2)); lap = false }
        }
        .task(id: panes.map(\.id)) { await process.watch(panes.map(\.id)) }
        .task(id: GitWatch(folder: summary.workingDirectory, chosen: rowState == .selected)) { await git.watch(summary.workingDirectory) }
        .help(Copy.terminalRowHelp(title: summary.title(), folder: summary.workingDirectory))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Copy.terminalRowLabel(title: summary.title(), subtitle: [summary.subtitle(), current?.spoken, host.map { Copy.terminalRemoteShell(host: $0) }, gitState?.label()].compactMap { $0 }.joined(separator: " · ")))
        .accessibilityAction(named: Copy.terminalClose(), close)
    }

    /// The terminal's name with the pin mark after it, or the field it is typed in.
    @ViewBuilder private var name: some View {
        if editing {
            InlineNameField(initial: summary.title(), label: Copy.terminalNameField(), font: .item, commit: rename, finish: endRename)
        } else {
            HStack(spacing: Tokens.Space.s4) {
                Text(summary.title()).sidebarFont(.item).lineLimit(1).truncationMode(.tail)
                if pinned { PinMark() }
            }
        }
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
            .overlay { remoteOutline(Tokens.Radius.tile, inset: 0) }
            .overlay(alignment: .topTrailing) { statusDot }
            .overlay { if lap { WorkingRing(finished: true, size: 32, radius: Tokens.Radius.tile).transition(.opacity) } }
            .animation(.easeOut(duration: 0.3), value: lap)
        case .small:
            Group {
                if let custom {
                    TerminalIconMark(icon: custom, size: 14, tint: tint ?? .secondary).frame(width: 18)
                } else {
                    let process = summary.activeTab.activePane?.process ?? .shell
                    Glyph(process.icon, size: 14).foregroundStyle(process.tint).frame(width: 18)
                }
            }
            .overlay { remoteOutline(Tokens.Radius.small, inset: -3) }
            .overlay(alignment: .topTrailing) { statusDot }
            .overlay { if lap { WorkingRing(finished: true, size: 22, radius: Tokens.Radius.small).transition(.opacity) } }
            .animation(.easeOut(duration: 0.3), value: lap)
        }
    }

    /// The purple outline around the icon of a shell on another host.
    @ViewBuilder private func remoteOutline(_ radius: CGFloat, inset: CGFloat) -> some View {
        if host != nil {
            RoundedRectangle(cornerRadius: radius).inset(by: inset).strokeBorder(Color(Tokens.ToolCall.subagents), lineWidth: 1.5).accessibilityHidden(true)
        }
    }

    /// The dot on the icon's corner says what needs the person (green for Done, the unread mark), and the line beside it says it in words.
    @ViewBuilder private var statusDot: some View {
        if let tint = current?.kind.tint, current?.matters == true {
            Circle().fill(tint).frame(width: 7, height: 7).offset(x: 3, y: -2).accessibilityHidden(true)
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

/// The small pin that marks a pinned terminal or group; VoiceOver reads it as "Pinned".
struct PinMark: View {
    var body: some View {
        Glyph(.pin, size: 9).foregroundStyle(.tertiary).accessibilityLabel(Copy.terminalPinnedMark())
    }
}

/// The line a row says about what its terminal did, coloured by weight (Needs you orange, failed red, Done green, the rest quiet): the words and symbols carry
/// the state, the colour only helps. The time in it moves on, so it is read again every 30 seconds while the window is seen.
struct TerminalStatusText: View {
    let summary: StandaloneTerminalSummary
    let status: TerminalStatusModel

    var body: some View {
        TickingTimeline(every: 30) { context in
            if let line = status.status(of: summary, now: context.date) {
                Text(line.text)
                    .fontWeight(line.matters && line.kind != .failed ? .medium : .regular)
                    .foregroundStyle(line.kind.tint ?? .secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }
}

extension TerminalStatus.Kind {
    /// The design token of the state; nil for the ones that are only said quietly.
    var tint: Color? {
        switch self {
        case .needsYou: Color(Tokens.Status.attention)
        case .failed: Color(Tokens.Status.failed)
        case .done: Color(Tokens.Status.done)
        case .running, .lastCommand: nil
        }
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
