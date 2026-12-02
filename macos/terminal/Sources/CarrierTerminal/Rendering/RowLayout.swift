import CoreGraphics

/// Where each viewport row is drawn, and where each command block's parts go. The one place pane geometry is decided:
/// the renderer paints with it, the view reads the pointer through it, and the host receives its rectangles.
///
/// The terminal keeps its rows; only their y changes, and some take no height:
/// - Every block is: its top edge (where the divider goes), `spacing`, its header band (carrier style only),
///   its output rows, `spacing`, its bottom edge.
/// - In the carrier style the header band (the context line, then the command in bold) stands in for the rows the
///   shell drew the prompt and echoed the command on, so those rows collapse, and so do empty prompts.
/// - Rows from `hiddenFrom` down (the live prompt behind the native editor) take no height either.
/// docs/layout.md has the picture.
struct RowLayout: Equatable {
    /// The parts of one block, in view points (top-left origin).
    struct Block: Equatable {
        /// The top edge: where the divider is drawn and the hover starts.
        var top: CGFloat
        /// The bottom edge: where the hover ends.
        var bottom: CGFloat
        /// The header's context line (carrier style); nil when the block's top scrolled away or in the classic style.
        var headerLine: ClosedRange<CGFloat>?
        /// Where the bold command starts, and its number of lines (carrier style).
        var commandTop: CGFloat?
        var commandLines = 0
        /// The content between the two paddings: where the status bar goes.
        var contentTop: CGFloat
        var contentBottom: CGFloat
    }

    /// The carrier style's header band.
    struct Header: Equatable {
        /// The context line's height.
        var lineHeight: CGFloat
        /// Between the context line and the command.
        var gap: CGFloat
    }

    /// Which edge the content hangs from.
    enum Anchor {
        /// Classic: rows start at the top; `keepVisible` (the cursor's row) is pushed back into view if the blocks' room hides it.
        case top(keepVisible: Int?)
        /// Carrier: `row` (and the block padding after it) sits on the bottom edge and older rows stack above it.
        case bottom(row: Int?)
    }

    /// The y of each viewport row.
    private(set) var tops: [CGFloat]
    /// 0 for a row that is not drawn (collapsed or hidden), `rowHeight` otherwise.
    private(set) var heights: [CGFloat]
    let rowHeight: CGFloat
    /// By block id, for the blocks on screen.
    private(set) var blocks: [Int: Block]
    let hiddenFrom: Int?

    /// Rows at `paddingTop + n × rowHeight`, no blocks.
    static func plain(rows: Int, rowHeight: CGFloat, paddingTop: CGFloat) -> RowLayout {
        make(rows: rows, rowHeight: rowHeight, paddingTop: paddingTop, viewHeight: .infinity, blocks: [], spacing: 0)
    }

    /// `header` nil is the classic style: every row drawn, no header band. `collapsed` (empty prompts) applies only with one.
    static func make(rows: Int, rowHeight: CGFloat, paddingTop: CGFloat, viewHeight: CGFloat, blocks spans: [BlockSpan],
                     spacing: CGFloat, header: Header? = nil, collapsed: Set<Int> = [],
                     anchor: Anchor = .top(keepVisible: nil), hiddenFrom: Int? = nil) -> RowLayout {
        // Each block starts on its first row on screen and ends on its last.
        var starts: [Int: BlockSpan] = [:], ends: [Int: BlockSpan] = [:]
        for span in spans where span.bottom >= 0 && span.top < rows {
            starts[max(span.top, 0)] = span
            ends[min(span.bottom, rows - 1)] = span
        }
        var tops = [CGFloat](repeating: 0, count: rows)
        var heights = [CGFloat](repeating: 0, count: rows)
        var endOf = [CGFloat](repeating: 0, count: rows)
        var frames: [Int: Block] = [:]
        var open: (span: BlockSpan, frame: Block)?
        var y = paddingTop

        for row in 0..<rows {
            // A block that ends on the row the next one starts on (output without a newline, which bash does not mark
            // apart): it ends where the next one starts, so it keeps its frame.
            if starts[row] != nil, let current = open {
                var frame = current.frame
                frame.contentBottom = y
                frame.bottom = y
                frames[current.span.block.id] = frame
                open = nil
            }
            if let span = starts[row] {
                var frame = Block(top: y, bottom: y, contentTop: y, contentBottom: y)
                // A block whose top scrolled away continues from the top edge: no padding, no header.
                if span.top >= 0 { y += spacing }
                frame.contentTop = y
                if let header, span.top >= 0 {
                    frame.headerLine = y...(y + header.lineHeight)
                    y += header.lineHeight + header.gap
                    frame.commandTop = y
                    frame.commandLines = max(span.block.command.split(separator: "\n", omittingEmptySubsequences: false).count, 1)
                    y += CGFloat(frame.commandLines) * rowHeight
                }
                open = (span, frame)
            }
            // The rows the prompt and the echoed command were drawn on, until the output starts.
            let echo = open.map { header != nil && row < ($0.span.outputTop ?? $0.span.bottom + 1) } ?? false
            let drawn = (hiddenFrom.map { row < $0 } ?? true) && echo == false && (header == nil || collapsed.contains(row) == false)
            tops[row] = y
            heights[row] = drawn ? rowHeight : 0
            y += heights[row]
            if let current = open, ends[row]?.block.id == current.span.block.id {
                var frame = current.frame
                frame.contentBottom = y
                y += spacing
                frame.bottom = y
                frames[current.span.block.id] = frame
                open = nil
            }
            endOf[row] = y
        }

        let bottomEdge = viewHeight - paddingTop
        var shift: CGFloat = 0
        var anchored: Int?
        switch anchor {
        case .top(let keepVisible):
            if let row = keepVisible, (0..<rows).contains(row) { shift = min(0, bottomEdge - (tops[row] + rowHeight)) }
        case .bottom(let row):
            if let row, (0..<rows).contains(row) {
                shift = bottomEdge - endOf[row]
                anchored = ends[row]?.block.id
            }
        }
        if shift != 0 {
            tops = tops.map { $0 + shift }
            frames = frames.mapValues { $0.moved(by: shift) }
        }
        // The block on the bottom edge reaches the pane's edge, its hover too: no strip of the bottom padding under it.
        if let anchored, let frame = frames[anchored] { frames[anchored]?.bottom = max(frame.bottom, viewHeight) }
        // A block that starts in the hidden rows (the live prompt, in the editor's place) has nothing on screen:
        // no frame, so no divider on the pane's bottom edge.
        if let hiddenFrom {
            for span in spans where max(span.top, 0) >= hiddenFrom { frames[span.block.id] = nil }
        }
        return RowLayout(tops: tops, heights: heights, rowHeight: rowHeight, blocks: frames, hiddenFrom: hiddenFrom)
    }

    func isDrawn(_ row: Int) -> Bool { heights.indices.contains(row) && heights[row] > 0 }

    /// The rows that are drawn, top to bottom.
    var visibleRows: [Int] { heights.indices.filter { heights[$0] > 0 } }

    /// The drawn row under `y`; a band or a padding counts as the drawn row below it, past the end as the last one,
    /// so a click never lands on a row that is not drawn.
    func row(at y: CGFloat) -> Int {
        let drawn = visibleRows
        guard let last = drawn.last else { return 0 }
        return drawn.first { y < tops[$0] + rowHeight } ?? last
    }

    /// The same spot on the plain grid, for code that maps y by row height (selection, mouse reporting).
    func ungapped(_ point: CGPoint, paddingTop: CGFloat) -> CGPoint {
        guard tops.isEmpty == false else { return point }
        let row = row(at: point.y)
        let within = min(max(point.y - tops[row], 0), rowHeight - 0.01)
        return CGPoint(x: point.x, y: paddingTop + CGFloat(row) * rowHeight + within)
    }

    /// A block's drawn rows, nil when none is (a block that is all header, or off screen).
    func drawnRows(of span: BlockSpan) -> ClosedRange<Int>? {
        let rows = visibleRows.filter { $0 >= span.top && $0 <= span.bottom }
        guard let first = rows.first, let last = rows.last else { return nil }
        return first...last
    }

    /// The area a block's hover covers: between its top and bottom edges, the pane's full width, inset by `margin`.
    func hoverRect(of span: BlockSpan, width: CGFloat, margin: CGFloat) -> CGRect? {
        guard let frame = blocks[span.block.id] else { return nil }
        return CGRect(x: 0, y: frame.top, width: width, height: frame.bottom - frame.top).insetBy(dx: margin, dy: margin)
    }

    /// The block under `point`: between its edges. Blocks touch, so moving down never falls through "no block".
    func block(at point: CGPoint, in spans: [BlockSpan]) -> BlockSpan? {
        spans.first { span in blocks[span.block.id].map { ($0.top..<$0.bottom).contains(point.y) } ?? false }
    }

    /// The bottom of the last row: how tall the content is.
    var contentBottom: CGFloat { (tops.last ?? 0) + (heights.last ?? 0) }
}

private extension RowLayout.Block {
    func moved(by shift: CGFloat) -> Self {
        var frame = self
        frame.top += shift
        frame.bottom += shift
        frame.contentTop += shift
        frame.contentBottom += shift
        frame.commandTop = commandTop.map { $0 + shift }
        frame.headerLine = headerLine.map { ($0.lowerBound + shift)...($0.upperBound + shift) }
        return frame
    }
}
