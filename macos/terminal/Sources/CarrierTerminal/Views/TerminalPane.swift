import AppKit
import SwiftUI

/// A session's grid in SwiftUI, with the controls on its blocks: the bar over the block under the pointer (it stays while the pointer is on it, so its
/// buttons can be pressed), the pinned command's own bar with its fold, and the block menu on a right click. The bars are the `carrier` style's: the
/// `classic` one has none. `blocks.showBar` and `blocks.actions` say what shows, and `strings`, `pasteboard` and `reservedCorner` are the host's.
public struct TerminalPane: View {
    public let session: TerminalSession
    /// Told the block under the pointer (and where) as well as the bar, for a host that draws something more.
    public var onBlockHover: ((BlockFrame?) -> Void)?
    /// Told the pinned command's block (and where) as well as the pinned bar.
    public var onPinnedBlock: ((BlockFrame?) -> Void)?
    /// Items of the host's own for a right click on a block: they go first in the menu, then the block's actions, then the view's standard items.
    public var blockMenu: ((CommandBlock) -> NSMenu?)?
    public var onOpenLink: ((URL) -> Void)?
    /// A paste that would run something; see `TerminalView.onConfirmPaste`.
    public var onConfirmPaste: ((String, @escaping (Bool) -> Void) -> Void)?
    /// A program copying to the clipboard; see `TerminalView.onConfirmClipboardWrite`.
    public var onConfirmClipboardWrite: ((String, Bool, @escaping (Bool) -> Void) -> Void)?
    /// The host's own bell; see `TerminalView.onBell`.
    public var onBell: (() -> Void)?
    /// The words of the controls; English by default.
    public var strings = BlockActionStrings()
    /// Where Copy Command and Copy Output put the text; the general pasteboard by default.
    public var pasteboard: any BlockPasteboard = GeneralPasteboard()
    /// Where the host's own floating controls are over the pane, so a bar keeps clear of them.
    public var reservedCorner: BlockReservedCorner?

    @State private var hovered: BlockFrame?
    @State private var pinned: BlockFrame?
    @State private var barHovered = false
    @State private var lastShown: BlockFrame?

    public init(
        session: TerminalSession, onBlockHover: ((BlockFrame?) -> Void)? = nil, onPinnedBlock: ((BlockFrame?) -> Void)? = nil,
        blockMenu: ((CommandBlock) -> NSMenu?)? = nil, onOpenLink: ((URL) -> Void)? = nil,
        onConfirmPaste: ((String, @escaping (Bool) -> Void) -> Void)? = nil,
        onConfirmClipboardWrite: ((String, Bool, @escaping (Bool) -> Void) -> Void)? = nil, onBell: (() -> Void)? = nil,
        strings: BlockActionStrings = BlockActionStrings(), pasteboard: any BlockPasteboard = GeneralPasteboard(),
        reservedCorner: BlockReservedCorner? = nil
    ) {
        self.session = session
        self.onBlockHover = onBlockHover
        self.onPinnedBlock = onPinnedBlock
        self.blockMenu = blockMenu
        self.onOpenLink = onOpenLink
        self.onConfirmPaste = onConfirmPaste
        self.onConfirmClipboardWrite = onConfirmClipboardWrite
        self.onBell = onBell
        self.strings = strings
        self.pasteboard = pasteboard
        self.reservedCorner = reservedCorner
    }

    private var showsBars: Bool { BlockControls.showsBars(style: session.configuration.style, showBar: session.configuration.blocks.showBar) }
    private var pinnedOffering: Set<BlockAction>? {
        BlockControls.pinnedBarOffering(
            style: session.configuration.style, showBar: session.configuration.blocks.showBar, actions: session.configuration.blocks.actions)
    }
    private var shown: BlockFrame? { BlockControls.shownFrame(showsBars: showsBars, hovered: hovered, barHovered: barHovered, lastShown: lastShown) }

    public var body: some View {
        TerminalGrid(
            session: session,
            onBlockHover: { frame in
                hovered = frame
                if let frame { lastShown = frame }
                onBlockHover?(frame)
            },
            onPinnedBlock: {
                pinned = $0
                onPinnedBlock?($0)
            },
            blockMenu: menu(for:),
            onOpenLink: onOpenLink,
            onConfirmPaste: onConfirmPaste,
            onConfirmClipboardWrite: onConfirmClipboardWrite,
            onBell: onBell
        )
        .overlay(alignment: .topLeading) {
            if let frame = shown { bar(on: frame, offering: session.configuration.blocks.actions) }
        }
        .overlay(alignment: .topLeading) {
            if let offering = pinnedOffering, let frame = pinned { bar(on: frame, offering: offering, fold: { session.isPinnedCommandFolded = true }) }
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
    private func bar(on frame: BlockFrame, offering: Set<BlockAction>, fold: (() -> Void)? = nil) -> some View {
        let configuration = session.configuration
        // the bar draws only Copy Output and Run Again, so it does not read the output to draw itself
        let runAgain = BlockControls.actions(
            offering: offering, hasOutput: true, isAtPrompt: session.isAtPrompt, isReportedByShell: frame.block.isReportedByShell
        ).first { $0.action == .runAgain }
        let side = FixedStyle.blockBarButtonSide
        let span = BlockControls.barSpan(header: frame.header, rect: frame.rect, buttons: side)
        let inset = BlockControls.barTrailingInset(top: span.top, height: span.height, corner: reservedCorner)
        if let width = BlockControls.barWidth(
            header: frame.header.width, inset: inset, buttons: BlockControls.buttonCount(offering: offering, hasFold: fold != nil),
            buttonSide: side, fade: FixedStyle.blockBarFade)
        {
            BlockBar(
                frame: frame, offering: offering, canRerun: runAgain?.enabled ?? false, strings: strings,
                surfaceOpacity: configuration.appearance.backgroundOpacity >= 1 ? 1 : 0, ink: configuration.appearance.theme.foreground,
                width: width, height: span.height, onHover: { barHovered = $0 },
                copyOutput: { copy(session.engine.outputText(of: frame.block)) },
                rerun: { session.rerun(frame.block) },
                more: { menu(for: frame.block).popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) },
                fold: fold
            )
            .offset(x: frame.header.minX, y: span.top)
            .onDisappear { barHovered = false }
        }
    }

    /// A fresh menu each time: the host's items, then the block's actions; the view adds its own (Copy, Paste, Select All, Clear) after.
    private func menu(for block: CommandBlock) -> NSMenu {
        let output = session.engine.outputText(of: block)
        let states = BlockControls.actions(
            offering: session.configuration.blocks.actions, hasOutput: output?.isEmpty == false, isAtPrompt: session.isAtPrompt,
            isReportedByShell: block.isReportedByShell)
        return BlockControls.menu(after: blockMenu?(block), states: states, strings: strings) { action in
            switch action {
            case .copyCommand: copy(block.command)
            case .copyOutput: copy(output)
            case .selectOutput: session.engine.selectOutput(of: block)
            case .runAgain: session.rerun(block)
            }
        }
    }

    private func copy(_ text: String?) {
        guard let text, text.isEmpty == false else { return }
        pasteboard.copy(text)
    }
}
