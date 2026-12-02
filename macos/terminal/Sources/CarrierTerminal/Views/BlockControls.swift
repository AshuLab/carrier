import CoreGraphics

/// One action of a block's menu and whether it can run now.
struct BlockActionState: Equatable {
    let action: BlockAction
    let enabled: Bool
    /// A separator goes before it in the menu.
    let separated: Bool
}

/// The corner of a pane where the host's own floating controls (split, zoom, close) appear: the bar over a block's header line keeps clear of it,
/// since the controls would otherwise cover the bar's last buttons and the pinned command's fold.
public struct BlockReservedCorner: Equatable, Sendable {
    /// What the bar gives up at its trailing end: the controls and their margins.
    public var width: CGFloat
    /// Where the controls are, from the pane's top.
    public var yRange: ClosedRange<CGFloat>

    public init(width: CGFloat, yRange: ClosedRange<CGFloat>) {
        self.width = width
        self.yRange = yRange
    }
}

/// The rules of the block controls, as pure functions: which actions a block offers, when Stop shows, and where the bar sits and how wide it is.
enum BlockControls {
    /// The actions a block offers and which are on, in menu order, only those of `offering`. Run Again is on only at a prompt and only for a block the
    /// shell reported (any output can print one); Copy Output and Select Output need output to take.
    static func actions(
        offering: Set<BlockAction> = Set(BlockAction.allCases), hasOutput: Bool, isAtPrompt: Bool, isReportedByShell: Bool
    ) -> [BlockActionState] {
        var states: [BlockActionState] = []
        for action in BlockAction.allCases where offering.contains(action) {
            switch action {
            case .copyCommand: states.append(BlockActionState(action: action, enabled: true, separated: false))
            case .copyOutput, .selectOutput: states.append(BlockActionState(action: action, enabled: hasOutput, separated: false))
            case .runAgain:
                states.append(BlockActionState(action: action, enabled: isAtPrompt && isReportedByShell, separated: states.isEmpty == false))
            }
        }
        return states
    }

    /// The bars are the `carrier` style's, and `blocks.showBar` turns them off: the view reports a hover in the `classic` one too (its first row), where the
    /// shell's own prompt is the block's header.
    static func showsBars(style: TerminalStyle, showBar: Bool) -> Bool { style == .carrier && showBar }

    /// What the pinned command's bar offers: the `carrier` style's alone has it, with the block's actions while `blocks.showBar` is on, and with it off
    /// no action, so the bar is only the fold button and a pinned command can still be folded. Nil is no bar.
    static func pinnedBarOffering(style: TerminalStyle, showBar: Bool, actions: Set<BlockAction>) -> Set<BlockAction>? {
        style == .carrier ? (showBar ? actions : []) : nil
    }

    /// The block whose bar shows: the one under the pointer, and while the pointer is on the bar itself (the view reports it gone from the block as soon as
    /// the bar is under it) the last one shown, so its buttons can be pressed. No bars, none.
    static func shownFrame(showsBars: Bool, hovered: BlockFrame?, barHovered: Bool, lastShown: BlockFrame?) -> BlockFrame? {
        showsBars ? hovered ?? (barHovered ? lastShown : nil) : nil
    }

    /// Stop shows while a command runs: the session says it has run long enough to show it, and the last block has not finished.
    /// `lastBlockFinished` is nil when the pane has no block.
    static func showsStop(isOn: Bool, showsRunning: Bool, lastBlockFinished: Bool?) -> Bool {
        isOn && showsRunning && lastBlockFinished == false
    }

    /// The bar's vertical place: as tall as its buttons (a header line is shorter), centred on the header, and never above what is visible when the
    /// block's top has scrolled away (`rect` is already clipped).
    static func barSpan(header: CGRect, rect: CGRect, buttons: CGFloat) -> (top: CGFloat, height: CGFloat) {
        let height = max(header.height, buttons)
        return (max(header.midY - height / 2, rect.minY), height)
    }

    /// How much shorter, at its trailing end, the bar of this span is, because it would meet the host's controls.
    static func barTrailingInset(top: CGFloat, height: CGFloat, corner: BlockReservedCorner?) -> CGFloat {
        guard let corner, top < corner.yRange.upperBound, top + height > corner.yRange.lowerBound else { return 0 }
        return corner.width
    }

    /// How many buttons a bar has: those of `actions` it draws (Copy Output, Run Again), More when the menu has anything, and the pinned command's fold.
    static func buttonCount(offering: Set<BlockAction>, hasFold: Bool) -> Int {
        (offering.contains(.copyOutput) ? 1 : 0) + (offering.contains(.runAgain) ? 1 : 0) + (offering.isEmpty ? 0 : 1) + (hasFold ? 1 : 0)
    }

    /// The bar's width: the header's less what it gives up, or nil when that leaves no room for the buttons and the fade before them (a narrow pane
    /// shows no bar, since the buttons would spill left over the block's text).
    static func barWidth(header: CGFloat, inset: CGFloat, buttons: Int, buttonSide: CGFloat, fade: CGFloat) -> CGFloat? {
        guard buttons > 0 else { return nil }
        let width = header - inset
        return width >= CGFloat(buttons) * buttonSide + fade ? width : nil
    }
}
