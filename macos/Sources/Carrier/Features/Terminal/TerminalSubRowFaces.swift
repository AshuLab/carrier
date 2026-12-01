import CarrierCore
import CarrierUI
import SwiftUI

/// One split of a terminal, under its row (or its tab's row) while it is open: its process icon, its name, its folder or what it did, and its own rename and close.
struct TerminalSplitFace: View {
    let pane: TerminalPane
    let size: TerminalListSize
    /// What the split did, as of a time; nil where the row says nothing of it (the Terminal home).
    var status: ((Date) -> TerminalStatus?)?
    /// What the tooltip says of the split, as of a time; nil where the row has none.
    var tooltip: ((Date) -> TerminalTooltipFacts)?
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

    private var current: TerminalStatus? { status?(Date()) }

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
                    line(quietly: false)
                }
            } else {
                name
                line(quietly: true)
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
        .terminalTooltip(title: pane.displayTitle(), enabled: tooltip != nil && editing == false && dragging == false) {
            tooltip?($0) ?? TerminalTooltipFacts(folder: pane.workingDirectory)
        }
        .accessibilityElement(children: editing ? .contain : .combine)
        .accessibilityLabel(Copy.terminalRowLabel(title: pane.displayTitle(), subtitle: [abbreviatedTerminalPath(pane.workingDirectory), current?.spoken].compactMap { $0 }.joined(separator: " · ")))
        .accessibilityActions { if let close { Button(Copy.terminalClosePaneName(), action: close) } }
    }

    @ViewBuilder private var name: some View {
        if editing {
            InlineNameField(initial: pane.displayTitle(), label: Copy.terminalPaneNameField(), font: .detail, commit: rename, finish: endRename)
        } else {
            Text(pane.displayTitle()).sidebarFont(.detail, weight: .medium).lineLimit(1).truncationMode(.tail).layoutPriority(1)
        }
    }

    /// What the split did when that is told (Large always, Small only for what needs the person), else its folder.
    @ViewBuilder private func line(quietly: Bool) -> some View {
        if let current, quietly == false || current.matters {
            TerminalStatusText(line: { status?($0) }).sidebarFont(.detail)
        } else {
            Text(abbreviatedTerminalPath(pane.workingDirectory))
                .scaledFont(11)
                .foregroundStyle(quietly ? .tertiary : .secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

/// One tab of a terminal that has several, under its row while the row is open: its name, its folder, how many splits it has and, when it has more than one,
/// a chevron that opens them; with its own rename and close.
struct TerminalTabFace: View {
    let tab: TerminalTab
    let size: TerminalListSize
    let expanded: Bool
    let toggle: () -> Void
    var editing = false
    var rename: (String) -> Void = { _ in }
    var endRename: () -> Void = {}
    let close: () -> Void
    @State private var hovered = false
    @Environment(\.rowState) private var rowState
    @AppStorage(Preference.appearanceDensity) private var density

    private var split: Bool { tab.paneCount > 1 }
    private var process: TerminalProcess { tab.activePane?.process ?? .shell }

    var body: some View {
        HStack(spacing: size == .large ? Tokens.Space.s10 : Tokens.Space.s8) {
            if size == .large {
                ZStack {
                    RoundedRectangle(cornerRadius: Tokens.Radius.small)
                        .fill(Color.secondary.opacity(0.14))
                        .frame(width: 24, height: 24)
                    Glyph(process.icon, size: 12).foregroundStyle(process.tint)
                }
            } else {
                Glyph(process.icon, size: 13).foregroundStyle(process.tint).frame(width: 18)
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
            if split { chevron }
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

extension TerminalSplitFace {
    /// How far a row of a terminal's tabs and splits sits in from the terminal's own, per level: the prototype's 18 (Large) and 14 (Small).
    static func indent(_ size: TerminalListSize) -> CGFloat { size == .large ? Tokens.Space.s18 : Tokens.Space.s14 }
}
