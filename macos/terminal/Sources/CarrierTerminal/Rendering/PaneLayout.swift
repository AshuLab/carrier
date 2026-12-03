import CoreGraphics

/// How a pane's configuration turns into a `RowLayout` and the block headers: the one place the view and `renderPNG`
/// both ask, so the window and a preview always agree.
enum PaneLayout {
    /// Carrier style (and no full-screen program): header bands, empty prompts collapsed, the newest row on the bottom
    /// edge. Classic: every row drawn from the top, the cursor kept in view. `hiddenFrom` is the live prompt the native
    /// editor stands in for.
    /// `anchored` false lays everything out from the top (a picture of the whole grid, as `renderPNG` draws).
    static func make(_ snapshot: GridSnapshot, configuration: TerminalConfiguration, renderer: GridRenderer,
                     viewHeight: CGFloat, isAltScreen: Bool, hiddenFrom: Int?, anchored: Bool = true) -> RowLayout {
        let carrier = configuration.style == .carrier && isAltScreen == false
        // While a program runs, the lowest of its cursor and its last written row: one that moves the cursor up
        // to redraw (progress bars) must not push what it wrote below off the bottom edge.
        let newest = [snapshot.cursor?.y, snapshot.lastContentRow].compactMap { $0 }.max()
        // Scrolled into the history, rows are read top-down, so a block brought to the top shows its header.
        let anchor: RowLayout.Anchor = anchored == false || snapshot.isScrolledBack ? .top(keepVisible: nil) : carrier
            ? .bottom(row: hiddenFrom.map { $0 - 1 } ?? newest)
            : .top(keepVisible: snapshot.cursor?.y)
        return RowLayout.make(
            rows: snapshot.rows.count, rowHeight: renderer.metrics.height,
            paddingTop: configuration.appearance.verticalPadding, viewHeight: viewHeight,
            blocks: isAltScreen ? [] : spans(snapshot), spacing: configuration.blocks.spacing,
            header: carrier ? renderer.header : nil, collapsed: carrier ? snapshot.emptyPrompts : [],
            anchor: anchor, hiddenFrom: hiddenFrom
        )
    }

    /// The blocks as they should look this frame. During the reveal delay a running block that printed nothing yet is
    /// laid out like a finished one with no output (no empty cursor row), so a quick command does not make the
    /// pane jump one row and back.
    static func spans(_ snapshot: GridSnapshot) -> [BlockSpan] {
        guard snapshot.showsRunning == false else { return snapshot.blocks }
        return snapshot.blocks.map { span in
            guard span.isRunning, let output = span.outputTop else { return span }
            let printed = (max(output, 0)...max(span.bottom, max(output, 0))).contains { row in
                snapshot.rows.indices.contains(row) && snapshot.rows[row].contains { $0.text.isEmpty == false || $0.bg != nil }
            }
            guard printed == false else { return span }
            var quiet = span
            quiet.outputTop = nil
            return quiet
        }
    }

    /// Each block's context line, in the carrier style; none in the classic one.
    static func headers(_ snapshot: GridSnapshot, configuration: TerminalConfiguration) -> [Int: String] {
        guard configuration.style == .carrier else { return [:] }
        var lines: [Int: String] = [:]
        for span in snapshot.blocks {
            lines[span.block.id] = BlockHeaderText.line(for: span.block, chips: configuration.input.chips,
                                                        showDuration: configuration.blocks.showDuration)
        }
        return lines
    }

    /// The pinned command for this frame, when `blocks.pinCommand` is on and a block's header scrolled away.
    static func pinned(_ snapshot: GridSnapshot, layout: RowLayout, configuration: TerminalConfiguration,
                       renderer: GridRenderer, width: CGFloat, isAltScreen: Bool, isFolded: Bool) -> PinnedCommand? {
        guard configuration.blocks.pinCommand, isAltScreen == false else { return nil }
        let carrier = configuration.style == .carrier
        let headerHeight = (carrier ? renderer.headerLineHeight + renderer.header.gap : 0) + renderer.metrics.height
        return PinnedCommand.find(in: layout, blocks: snapshot.blocks, width: width,
                                  paddingTop: configuration.appearance.verticalPadding,
                                  paddingRight: configuration.appearance.horizontalPadding,
                                  headerHeight: headerHeight, inset: configuration.blocks.pinnedInset,
                                  foldedTab: CGSize(width: configuration.blocks.foldedTabWidth, height: configuration.blocks.foldedTabHeight),
                                  firstLineHeight: carrier ? renderer.headerLineHeight : renderer.metrics.height, isFolded: isFolded)
    }

    /// A block's hover rectangle and header line, for the view's pointer and a preview's bar: the header line (carrier), else the block's first drawn row,
    /// is where the host puts its controls.
    static func blockFrame(of span: BlockSpan, layout: RowLayout, configuration config: TerminalConfiguration, width: CGFloat,
                           rowHeight: CGFloat) -> BlockFrame? {
        guard let rect = layout.hoverRect(of: span, width: width, margin: config.blocks.hover.margin),
              let frame = layout.blocks[span.block.id] else { return nil }
        let headerWidth = width - config.appearance.horizontalPadding
        let header: CGRect
        if let line = frame.headerLine {
            header = CGRect(x: 0, y: line.lowerBound, width: headerWidth, height: line.upperBound - line.lowerBound)
        } else if let rows = layout.drawnRows(of: span) {
            header = CGRect(x: 0, y: layout.tops[rows.lowerBound], width: headerWidth, height: rowHeight)
        } else {
            header = CGRect(x: 0, y: frame.contentTop, width: headerWidth, height: rowHeight)
        }
        return BlockFrame(block: span.block, rect: rect, header: header, surface: config.hoverColor)
    }
}
