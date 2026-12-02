import AppKit
import CarrierCore
import CarrierTerminal
import SwiftUI

/// A pane's grid with the app's controls on its blocks: the bar over the block under the pointer (it stays while the pointer is on it, so its buttons
/// can be pressed), the pinned command's own bar with its fold, and the right-click menu. The package draws the hover and reports the blocks; the bars
/// are the `carrier` style's, and the `classic` one has none.
struct TerminalBlockPane: View {
    let session: TerminalSession
    let onOpenLink: (URL) -> Void
    var reservedCorner: TerminalReservedCorner?
    @State private var hovered: BlockFrame?
    @State private var pinned: BlockFrame?
    @State private var barHovered = false
    @State private var lastShown: BlockFrame?

    /// The bar is the `carrier` style's: the package reports a hover in the `classic` one too (its first row), where the shell's own prompt is the block's header.
    private var showsBars: Bool { session.configuration.style == .carrier }
    private var shown: BlockFrame? { showsBars ? hovered ?? (barHovered ? lastShown : nil) : nil }

    var body: some View {
        TerminalPane(
            session: session,
            onBlockHover: { frame in
                hovered = frame
                if let frame { lastShown = frame }
            },
            onPinnedBlock: { pinned = $0 },
            blockMenu: menu(for:),
            onOpenLink: onOpenLink
        )
        .overlay(alignment: .topLeading) {
            if let frame = shown { bar(on: frame) }
        }
        .overlay(alignment: .topLeading) {
            if showsBars, let frame = pinned { bar(on: frame, fold: { session.isPinnedCommandFolded = true }) }
        }
        .onChange(of: showsBars) { if !showsBars { forgetHover() } }
        .onChange(of: ObjectIdentifier(session)) { forgetHover() }
    }

    /// The hover state belongs to the bars on show: it goes when they stop (a style change, another session), or a bar that vanished under the pointer
    /// would come back later.
    private func forgetHover() {
        barHovered = false
        lastShown = nil
    }

    @ViewBuilder
    private func bar(on frame: BlockFrame, fold: (() -> Void)? = nil) -> some View {
        let appearance = session.configuration.appearance
        // the bar draws only Copy Output and Run Again, so it does not read the output to draw itself
        let runAgain = terminalBlockActions(hasOutput: true, isAtPrompt: session.isAtPrompt, isReportedByShell: frame.block.isReportedByShell)
            .first { $0.action == .runAgain }
        let span = terminalBlockBarSpan(header: frame.header, rect: frame.rect, buttons: TerminalBlockBar.buttonSide)
        let inset = terminalBlockBarTrailingInset(top: span.top, height: span.height, corner: reservedCorner)
        if let width = terminalBlockBarWidth(
            header: frame.header.width, inset: inset, buttons: terminalBlockBarButtonCount(hasFold: fold != nil),
            buttonSide: TerminalBlockBar.buttonSide, fade: TerminalBlockBar.fade)
        {
            TerminalBlockBar(
                frame: frame, canRerun: runAgain?.enabled ?? false, surfaceOpacity: appearance.backgroundOpacity >= 1 ? 1 : 0,
                ink: appearance.theme.foreground, width: width, height: span.height, onHover: { barHovered = $0 },
                copyOutput: { copy(session.engine.outputText(of: frame.block)) },
                rerun: { session.rerun(frame.block) },
                more: { menu(for: frame.block).popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) },
                fold: fold
            )
            .offset(x: frame.header.minX, y: span.top)
            .onDisappear { barHovered = false }
        }
    }

    /// A fresh menu each time; the package adds its own items (Copy, Paste, Select All, Clear) after these.
    private func menu(for block: CommandBlock) -> NSMenu {
        let output = session.engine.outputText(of: block)
        let menu = NSMenu()
        for state in terminalBlockActions(
            hasOutput: output?.isEmpty == false, isAtPrompt: session.isAtPrompt, isReportedByShell: block.isReportedByShell)
        {
            if state.separated { menu.addItem(.separator()) }
            let (title, run): (String, () -> Void) =
                switch state.action {
                case .copyCommand: (Copy.terminalBlockCopyCommand(), { copy(block.command) })
                case .copyOutput: (Copy.terminalBlockCopyOutput(), { copy(output) })
                case .selectOutput: (Copy.terminalBlockSelectOutput(), { session.engine.selectOutput(of: block) })
                case .runAgain: (Copy.terminalBlockRunAgain(), { session.rerun(block) })
                }
            menu.addItem(TerminalBlockMenuItem(title, enabled: state.enabled, run: run))
        }
        return menu
    }

    private func copy(_ text: String?) {
        guard let text, text.isEmpty == false else { return }
        SystemClipboard().copy(text)
    }
}
