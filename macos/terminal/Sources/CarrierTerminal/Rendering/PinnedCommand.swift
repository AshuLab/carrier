import CoreGraphics

/// The pinned command: a block's header held at the top of the pane while its output fills the pane and its own
/// header scrolled away. Clicking it brings the block's start back. The block's controls, the fold included, are the
/// host's, placed on `controls`, as on a hovered block's header; folded, it is a small tab that unfolds it.
struct PinnedCommand: Equatable {
    let block: CommandBlock
    /// The bar across the top, or the small tab when folded.
    let rect: CGRect
    /// Its first line, inside the right padding: where the host puts the block's controls. nil when folded.
    let controls: CGRect?
    let isFolded: Bool

    /// The block at the top of the pane whose header is out of sight, if it still shows enough to need a pin.
    /// `headerHeight` is what the bar's text takes (the header line in the carrier style, and the command);
    /// `firstLineHeight` is its first line's.
    static func find(in layout: RowLayout, blocks: [BlockSpan], width: CGFloat, paddingTop: CGFloat, paddingRight: CGFloat,
                     headerHeight: CGFloat, inset: CGFloat = TerminalConfiguration.Blocks().pinnedInset,
                     foldedTab: CGSize = CGSize(width: TerminalConfiguration.Blocks().foldedTabWidth, height: TerminalConfiguration.Blocks().foldedTabHeight),
                     firstLineHeight: CGFloat, isFolded: Bool) -> PinnedCommand? {
        let barHeight = paddingTop + inset * 2 + headerHeight
        // The topmost block still on screen below the top padding.
        guard let span = blocks.first(where: { span in layout.blocks[span.block.id].map { $0.bottom > paddingTop } ?? false }),
              let frame = layout.blocks[span.block.id] else { return nil }
        let headerTop = frame.headerLine?.lowerBound ?? frame.commandTop ?? (span.top >= 0 ? layout.tops[span.top] : -.infinity)
        // Its header is in view: nothing to pin. Or too little of it is left under the bar to be worth one.
        guard headerTop < paddingTop, frame.bottom > barHeight + headerHeight else { return nil }

        if isFolded {
            let tab = CGRect(x: width - paddingRight - foldedTab.width, y: 0, width: foldedTab.width, height: foldedTab.height)
            return PinnedCommand(block: span.block, rect: tab, controls: nil, isFolded: true)
        }
        let bar = CGRect(x: 0, y: 0, width: width, height: barHeight)
        let controls = CGRect(x: 0, y: paddingTop + inset, width: width - paddingRight, height: firstLineHeight)
        return PinnedCommand(block: span.block, rect: bar, controls: controls, isFolded: false)
    }
}
