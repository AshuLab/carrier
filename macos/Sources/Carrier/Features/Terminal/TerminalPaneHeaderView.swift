import AppKit
import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

/// Floating hover-only pane controls aligned to the top-right corner of a terminal pane (shared across standalone Terminal views and the session drawer).
struct TerminalPaneHeaderView: View {
    let pane: TerminalPane
    let isSplit: Bool
    let isZoomed: Bool
    let onBeginDrag: (() -> NSItemProvider)?
    let splitRight: () -> Void
    let splitDown: () -> Void
    let toggleZoom: () -> Void
    let equalizeSplits: () -> Void
    let moveToNewTab: () -> Void
    let close: () -> Void

    @State private var dragHovered = false

    var body: some View {
        HStack(spacing: Tokens.Space.none) {
            if isSplit, let onBeginDrag {
                dragHandle(onBeginDrag: onBeginDrag)
                SettingsDivider(vertical: true)
                    .frame(height: 14)
            }
            IconButton(icon: .layoutColumns, name: Copy.terminalSplitRightName(), size: .bar, action: splitRight)
            IconButton(icon: .layoutRows, name: Copy.terminalSplitDownName(), size: .bar, action: splitDown)
            if isSplit {
                IconButton(
                    icon: isZoomed ? .arrowsMinimize : .arrowsMaximize,
                    name: isZoomed ? Copy.terminalRestoreSplitName() : Copy.terminalZoomPaneName(),
                    size: .bar,
                    action: toggleZoom
                )
            }
            IconButton(icon: .close, name: isSplit ? Copy.terminalClosePaneName() : Copy.terminalCloseTerminalName(), size: .bar, action: close)
        }
        .glassSurface(in: .capsule)
        .nativeContextMenu {
            var sections = [[
                NativeMenuItem(title: Copy.terminalSplitRight(), image: .symbol(AppIcon.layoutColumns.systemSymbolName), action: splitRight),
                NativeMenuItem(title: Copy.terminalSplitDown(), image: .symbol(AppIcon.layoutRows.systemSymbolName), action: splitDown),
            ]]
            if isSplit {
                sections[0] += [
                    NativeMenuItem(
                        title: isZoomed ? Copy.terminalRestoreSplit() : Copy.terminalZoomPane(),
                        image: .symbol((isZoomed ? AppIcon.arrowsMinimize : AppIcon.arrowsMaximize).systemSymbolName), action: toggleZoom),
                    NativeMenuItem(title: Copy.terminalEqualizeSplits(), image: .symbol(AppIcon.columns3.systemSymbolName), action: equalizeSplits),
                    NativeMenuItem(title: Copy.terminalMovePaneToNewTab(), image: .symbol("macwindow.badge.plus"), action: moveToNewTab),
                ]
            }
            sections.append([
                NativeMenuItem(
                    title: isSplit ? Copy.terminalClosePane() : Copy.terminalCloseTerminal(), image: .symbol(AppIcon.close.systemSymbolName), action: close,
                    destructive: true)
            ])
            return sections
        }
    }

    private func dragHandle(onBeginDrag: @escaping () -> NSItemProvider) -> some View {
        Glyph(.arrowsMove, size: 11)
            .foregroundStyle(.primary)
            .padding(.horizontal, Tokens.Space.s10)
            .frame(height: ToolbarPillButton.height)
            .background(Capsule().fill(Color.primary.opacity(dragHovered ? 0.1 : 0)))
            .contentShape(Capsule())
            .hoverCursor(.openHand) { dragHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: dragHovered)
            .help(Copy.terminalPaneDragHelp(title: pane.displayTitle(), folder: abbreviatedTerminalPath(pane.workingDirectory)))
            // not a button, so the icon inside is its own element: one element, with the label
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Copy.terminalPaneDragLabel(title: pane.displayTitle()))
            .onDrag(onBeginDrag)
    }
}
