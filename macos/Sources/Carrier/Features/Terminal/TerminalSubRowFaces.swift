import CarrierCore
import CarrierUI
import SwiftUI

/// One split of a terminal, under its row (or its tab's row) while it is open: its process icon, its name, its folder or what it did, and its own rename and close.
struct TerminalSplitFace: View {
    let pane: TerminalPane
    let size: TerminalListSize
    /// What runs in the panes, which gives the icon; without it the icon is what the pane's command or title says.
    var processes: TerminalProcessModel?
    /// What the tooltip says of the split; nil where the row has none.
    var tooltip: (() -> TerminalTooltipFacts)?
    /// The row is being dragged, which keeps its tooltip closed.
    var dragging = false
    /// The name is open for typing (`InlineNameField`): `rename` gets the text as typed and `endRename` is called once it is done.
    var editing = false
    var rename: (String) -> Void = { _ in }
    var endRename: () -> Void = {}
    /// nil where the row has no close (the Terminal home).
    var close: (() -> Void)?
    @State private var hovered = false
    @Environment(\.rowState) private var rowState
    @AppStorage(Preference.appearanceDensity) private var density

    var body: some View {
        HStack(spacing: size == .large ? Tokens.Space.s10 : Tokens.Space.s8) {
            if size == .large {
                ZStack {
                    RoundedRectangle(cornerRadius: Tokens.Radius.small)
                        .fill(Color.secondary.opacity(0.14))
                        .frame(width: 24, height: 24)
                    TerminalProcessIcon(process: processes?.kind(of: pane) ?? pane.process, size: 12)
                }
            } else {
                TerminalProcessIcon(process: processes?.kind(of: pane) ?? pane.process, size: 13).frame(width: 18)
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
            // on the selected row the button is there for the keyboard and VoiceOver, and is seen under the pointer
            if let close, hovered || rowState == .selected {
                IconButton(icon: .close, name: Copy.terminalClosePaneName(), action: close).opacity(hovered ? 1 : 0)
            }
        }
        .padding(.horizontal, density.rowPadding)
        .padding(.vertical, size == .large ? Tokens.Space.s4 : density.rowPadding / 2)
        .onHover { hovered = $0 }
        .terminalTooltip(title: pane.displayTitle(), process: processes?.kind(of: pane) ?? pane.process, enabled: tooltip != nil && editing == false && dragging == false) { _ in
            tooltip?() ?? TerminalTooltipFacts(folder: pane.workingDirectory)
        }
        .accessibilityElement(children: editing ? .contain : .combine)
        .accessibilityLabel(Copy.terminalRowLabel(title: pane.displayTitle(), subtitle: abbreviatedTerminalPath(pane.workingDirectory)))
        .accessibilityActions { if let close { Button(Copy.terminalClosePaneName(), action: close) } }
    }

    @ViewBuilder private var name: some View {
        if editing {
            InlineNameField(initial: pane.displayTitle(), label: Copy.terminalPaneNameField(), font: .detail, commit: rename, finish: endRename)
        } else {
            Text(pane.displayTitle()).sidebarFont(.detail, weight: .medium).lineLimit(1).truncationMode(.tail).layoutPriority(1)
        }
    }

    private var folder: some View {
        Text(abbreviatedTerminalPath(pane.workingDirectory)).scaledFont(11).lineLimit(1).truncationMode(.middle)
    }
}

/// One tab of a terminal that has several, under its row while the row is open: its name, its folder, how many splits it has and, when it has more than one,
/// a chevron that opens them; with its own rename and close.
struct TerminalTabFace: View {
    let tab: TerminalTab
    let size: TerminalListSize
    var processes: TerminalProcessModel?
    let expanded: Bool
    let toggle: () -> Void
    var editing = false
    var rename: (String) -> Void = { _ in }
    var endRename: () -> Void = {}
    let close: () -> Void
    @State private var hovered = false
    @State private var overIcon = false
    @Environment(\.rowState) private var rowState
    @AppStorage(Preference.appearanceDensity) private var density

    private var split: Bool { tab.paneCount > 1 }
    private var process: TerminalProcess { tab.activePane.map { processes?.kind(of: $0) ?? $0.process } ?? .shell }

    var body: some View {
        HStack(spacing: size == .large ? Tokens.Space.s10 : Tokens.Space.s8) {
            icon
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
            ZStack(alignment: .trailing) {
                if split {
                    Label("\(tab.paneCount)", icon: .layoutColumns, size: 11)
                        .labelStyle(.titleAndIcon)
                        .sidebarFont(.detail, weight: .semibold).monospacedDigit()
                        .foregroundStyle(.secondary)
                        .opacity(hovered ? 0 : 1)
                        .accessibilityLabel(Copy.terminalPanesCount(count: tab.paneCount))
                }
                if hovered || rowState == .selected {
                    IconButton(icon: .close, name: Copy.terminalCloseTab(), action: close).opacity(hovered ? 1 : 0)
                }
            }
        }
        .padding(.horizontal, density.rowPadding)
        .padding(.vertical, size == .large ? Tokens.Space.s4 : density.rowPadding / 2)
        .onHover { hovered = $0 }
        .help(Copy.terminalTabHelpWithPanes(title: tab.title(), count: tab.paneCount, folder: tab.workingDirectory))
        .accessibilityElement(children: editing ? .contain : .combine)
        .accessibilityLabel(Copy.terminalTabWithPanes(title: tab.title(), count: tab.paneCount))
        .accessibilityActions {
            if split { Button(expanded ? Copy.terminalHidePanes() : Copy.terminalShowPanes(), action: toggle) }
            Button(Copy.terminalCloseTab(), action: close)
        }
    }

    @ViewBuilder private var name: some View {
        if editing {
            InlineNameField(initial: tab.title(), label: Copy.terminalTabName(), font: .detail, commit: rename, finish: endRename)
        } else {
            Text(tab.title()).sidebarFont(.detail, weight: .medium).lineLimit(1).truncationMode(.tail).layoutPriority(1)
        }
    }

    private var folder: some View {
        Text(abbreviatedTerminalPath(tab.workingDirectory)).scaledFont(11).lineLimit(1).truncationMode(.middle)
    }

    /// The tab's process icon; with splits the chevron takes its place under the pointer and a click on it opens or closes them.
    @ViewBuilder private var icon: some View {
        let face = ZStack {
            if size == .large {
                RoundedRectangle(cornerRadius: Tokens.Radius.small).fill(Color.secondary.opacity(0.14)).frame(width: 24, height: 24)
            }
            TerminalProcessIcon(process: process, size: size == .large ? 12 : 13)
                .opacity(split && overIcon ? 0 : 1)
            if split {
                Glyph(.chevronRight, size: size == .large ? 14 : 12).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                    .opacity(overIcon ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: expanded)
            }
        }
        .frame(width: size == .large ? 24 : 18, height: size == .large ? 24 : 18)
        .animation(.easeOut(duration: 0.12), value: overIcon)
        if split {
            Button(action: toggle) { face }
                .buttonStyle(.plain)
                .onHover { overIcon = $0 }
                .help(expanded ? Copy.terminalHidePanes() : Copy.terminalShowPanes())
                .accessibilityLabel(expanded ? Copy.terminalHidePanes() : Copy.terminalShowPanes())
        } else {
            face
        }
    }
}

extension TerminalSplitFace {
    /// How far a row of a terminal's tabs and splits sits in from the terminal's own, per level: the prototype's 18 (Large) and 14 (Small).
    static func indent(_ size: TerminalListSize) -> CGFloat { size == .large ? Tokens.Space.s18 : Tokens.Space.s14 }
}
