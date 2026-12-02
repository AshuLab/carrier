import CoreGraphics

/// What a person can do with a block of the terminal, once: the right-click menu lists them all and the bar over the block shows Copy Output and Run Again.
enum TerminalBlockAction: CaseIterable {
    case copyCommand, copyOutput, selectOutput, runAgain
}

struct TerminalBlockActionState: Equatable {
    let action: TerminalBlockAction
    let enabled: Bool
    /// A separator goes before it in the menu.
    let separated: Bool
}

/// The actions a block offers and which are on. Run Again is the package's rule (only at a prompt, only for a block the shell reported: any output can
/// print one); Copy Output and Select Output need output to take.
func terminalBlockActions(hasOutput: Bool, isAtPrompt: Bool, isReportedByShell: Bool) -> [TerminalBlockActionState] {
    TerminalBlockAction.allCases.map { action in
        switch action {
        case .copyCommand: TerminalBlockActionState(action: action, enabled: true, separated: false)
        case .copyOutput, .selectOutput: TerminalBlockActionState(action: action, enabled: hasOutput, separated: false)
        case .runAgain: TerminalBlockActionState(action: action, enabled: isAtPrompt && isReportedByShell, separated: true)
        }
    }
}

/// The command line shows Stop while a command runs: the session says it has run long enough to show it, and the last block has not finished.
/// `lastBlockFinished` is nil when the pane has no block.
func terminalShowsStop(showsRunning: Bool, lastBlockFinished: Bool?) -> Bool {
    showsRunning && lastBlockFinished == false
}

/// The bar's vertical place: as tall as its buttons (a header line is shorter), centred on the header, and never above what is visible when the
/// block's top has scrolled away (`rect` is already clipped).
func terminalBlockBarSpan(header: CGRect, rect: CGRect, buttons: CGFloat) -> (top: CGFloat, height: CGFloat) {
    let height = max(header.height, buttons)
    return (max(header.midY - height / 2, rect.minY), height)
}

/// The corner of a pane where the pane's own floating controls (split, zoom, close) appear: a bar over a block's header line keeps clear of it,
/// since the controls would otherwise cover the bar's last buttons and the pinned command's fold.
struct TerminalReservedCorner: Equatable {
    /// What the bar gives up at its trailing end: the controls and their margins.
    var width: CGFloat
    /// Where the controls are, from the pane's top.
    var yRange: ClosedRange<CGFloat>
}

/// How much shorter, at its trailing end, the bar of this span is, because it would meet the pane's controls.
func terminalBlockBarTrailingInset(top: CGFloat, height: CGFloat, corner: TerminalReservedCorner?) -> CGFloat {
    guard let corner, top < corner.yRange.upperBound, top + height > corner.yRange.lowerBound else { return 0 }
    return corner.width
}

/// The corner the pane's controls take, from their measured size (nil until they are measured), the inset under the toolbar and the margin they keep
/// from the pane's edge: the controls sit `margin` from the top (plus the inset) and the right, so the bar keeps clear of them and of both margins.
func terminalReservedCorner(controlsSize: CGSize, topInset: CGFloat, margin: CGFloat) -> TerminalReservedCorner? {
    guard controlsSize.width > 0 else { return nil }
    let top = margin + topInset
    return TerminalReservedCorner(width: controlsSize.width + 2 * margin, yRange: top...(top + controlsSize.height))
}

/// How many buttons a bar has: Copy Output, Run Again and More, and the pinned command's fold.
func terminalBlockBarButtonCount(hasFold: Bool) -> Int { hasFold ? 4 : 3 }

/// The bar's width: the header's less what it gives up, or nil when that leaves no room for the buttons and the fade before them (a narrow pane
/// shows no bar, since the buttons would spill left over the block's text).
func terminalBlockBarWidth(header: CGFloat, inset: CGFloat, buttons: Int, buttonSide: CGFloat, fade: CGFloat) -> CGFloat? {
    let width = header - inset
    return width >= CGFloat(buttons) * buttonSide + fade ? width : nil
}
