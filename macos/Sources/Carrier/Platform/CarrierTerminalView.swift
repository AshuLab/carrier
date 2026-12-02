import AppKit
import CarrierCore
import CarrierTerminal
import CarrierUI
import SwiftUI

/// The SwiftUI view of one embedded terminal pane: the session of `CarrierTerminalStore` under `paneId`, its find bar and its native command line.
struct CarrierTerminalView: View {
    let store: CarrierTerminalStore
    let paneId: UUID
    var autoFocus: Bool = false
    var isActivePane: Bool = false
    var isSplit: Bool = false
    var focusWhenActivated: Bool = false
    /// The pane's own floating controls (split, zoom, close) sit at its top right: their measured size and the inset under the toolbar, so the blocks' bars
    /// give up that end of their line (`TerminalBlockHost.reservedCorner`).
    var controlsSize: CGSize = .zero
    var controlsTopInset: CGFloat = 0
    var onFocusChange: ((Bool) -> Void)? = nil

    var body: some View {
        if let session = store.session(for: paneId) {
            let label = store.pane(id: paneId)?.displayTitle() ?? Copy.terminalDefaultTitle()
            MountedTerminal(
                store: store,
                paneId: paneId,
                session: session,
                autoFocus: autoFocus,
                isActivePane: isActivePane,
                isSplit: isSplit,
                focusWhenActivated: focusWhenActivated,
                reservedCorner: TerminalBlockHost.reservedCorner(controlsSize: controlsSize, topInset: controlsTopInset, margin: Tokens.Space.s8),
                accessibilityLabel: label,
                onFocusChange: onFocusChange
            )
        } else {
            Color.clear
        }
    }
}

private struct MountedTerminal: View {
    let store: CarrierTerminalStore
    let paneId: UUID
    let session: TerminalSession
    let autoFocus: Bool
    let isActivePane: Bool
    let isSplit: Bool
    let focusWhenActivated: Bool
    let reservedCorner: BlockReservedCorner?
    let accessibilityLabel: String
    let onFocusChange: ((Bool) -> Void)?

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            TerminalPane(
                session: session,
                onOpenLink: { url in
                    if isAllowedTerminalURL(url.absoluteString) { NSWorkspace.shared.open(url) }
                },
                strings: TerminalBlockHost.strings(), pasteboard: SystemClipboard(), reservedCorner: reservedCorner)
            .id(session.id)
            .overlay(alignment: .bottomTrailing) { FindBar(session: session) }
            .overlay(alignment: .bottom) {
                if let status = store.held[paneId] { HeldNotice(status: status, configuration: session.configuration) }
            }
            if session.showsInputPanel { TerminalInputPanel(session: session) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isSplit ? Copy.terminalPaneValue(which: isActivePane ? .active : .other) : "")
        .onChange(of: session.hasFocus) { _, isFocused in
            onFocusChange?(isFocused)
        }
        .onChange(of: isActivePane) { _, active in
            if active && focusWhenActivated { store.focus(paneId: paneId) }
        }
        .onAppear {
            if autoFocus { store.focus(paneId: paneId) }
        }
    }
}

/// What a pane that held after its command failed says, until Return closes it.
private struct HeldNotice: View {
    let status: Int32
    let configuration: TerminalConfiguration

    var body: some View {
        let theme = configuration.appearance.theme
        Text(Copy.terminalPaneExited(status: String(status)))
            .font(Font(configuration.appearance.resolvedFont()))
            .foregroundStyle(Color(rgb: theme.foreground))
            .padding(.horizontal, Tokens.Space.s10)
            .padding(.vertical, Tokens.Space.s6)
            .background(Color(rgb: theme.background).opacity(0.92), in: RoundedRectangle(cornerRadius: Tokens.Radius.small))
            .padding(Tokens.Space.s10)
            .allowsHitTesting(false)
    }
}

/// The command line under the grid in the `carrier` style: the context chips and the native editor, drawn in the terminal's own colours.
private struct TerminalInputPanel: View {
    let session: TerminalSession
    @Environment(\.textScale) private var textScale

    var body: some View {
        let look = session.configuration.appearance
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            if session.inputMenu != nil { InputMenuView(session: session) }
            HStack(spacing: Tokens.Space.s6) {
                ContextChipsView(session: session)
                StopButton(session: session, strings: TerminalBlockHost.strings(), fontSize: TerminalBlockHost.stopFontSize(scale: textScale))
                Spacer(minLength: 0)
            }
            CommandEditor(session: session)
        }
        .padding(.horizontal, look.horizontalPadding)
        .padding(.vertical, Tokens.Space.s10)
        // the grid's own see-through, so the card behind reads as one surface under both
        .background(Color(rgb: look.theme.background).opacity(look.backgroundOpacity))
        .overlay(alignment: .top) { Rectangle().fill(Color(rgb: look.theme.foreground).opacity(0.12)).frame(height: 1) }
    }
}
