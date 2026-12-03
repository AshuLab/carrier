import AppKit
import CoreText

/// One cell of the viewport, already resolved to colours.
public struct GridCell: Equatable, Sendable {
    public var text: String
    /// nil is the terminal's default foreground.
    public var fg: RGB?
    /// nil is the terminal's default background.
    public var bg: RGB?
    public var flags: UInt16
    /// 1 narrow, 2 wide (CJK, emoji), 0 the spacer half of a wide cell.
    public var width: UInt8

    static let bold: UInt16 = 1 << 0
    static let italic: UInt16 = 1 << 1
    static let faint: UInt16 = 1 << 2
    static let inverse: UInt16 = 1 << 4
    static let invisible: UInt16 = 1 << 5
    static let strikethrough: UInt16 = 1 << 6
    static let underlineMask: UInt16 = 0x7 << 8
}

/// What the viewport shows at one moment: the renderer draws only from this.
public struct GridSnapshot: Sendable {
    public struct Cursor: Equatable, Sendable {
        public var x: Int, y: Int
        public var shape: CursorShape
        public var blinking: Bool
    }

    public var cols: Int
    public var rows: [[GridCell]]
    /// The selected columns of each row, nil where nothing is selected.
    public var selections: [ClosedRange<Int>?]
    /// The columns of each row a search matched, and those of the match it is on; empty without a search.
    public var searchMatches: [[ClosedRange<Int>]] = []
    public var searchCurrent: [[ClosedRange<Int>]] = []
    public var searchColors: (match: RGB, current: RGB) = TerminalTheme.dark.searchColors
    public var foreground: RGB
    public var background: RGB
    public var cursorColor: RGB?
    public var selectionColor: RGB
    /// The colour of the text inside the selection; nil leaves each character its own.
    public var selectionText: RGB?
    public var cursor: Cursor?
    public var blocks: [BlockSpan]
    public var blockColors: BlockColors
    /// Rows of prompts that ran nothing (an empty Enter); the carrier style does not draw them.
    public var emptyPrompts: Set<Int> = []
    /// The person scrolled into the history: rows are read top-down then, not hung from the bottom.
    public var isScrolledBack = false
    /// The running block may show as running (its bar, its empty cursor row); false during the reveal delay.
    public var showsRunning = true

    /// The lowest row with anything on it (text or a background); nil for an empty screen.
    public var lastContentRow: Int? {
        rows.lastIndex { row in row.contains { $0.text.isEmpty == false || $0.bg != nil } }
    }

    /// The text of each row, wide cells counted once and trailing blanks kept.
    public var lines: [String] {
        rows.map { row in row.filter { $0.width != 0 }.map { $0.text.isEmpty ? " " : $0.text }.joined() }
    }
}

/// One row's search highlights: the selected match over the others.
struct SearchRow {
    let matches: [ClosedRange<Int>]
    let current: [ClosedRange<Int>]
    let colors: (match: RGB, current: RGB)

    init(_ snapshot: GridSnapshot, _ y: Int) {
        matches = snapshot.searchMatches.indices.contains(y) ? snapshot.searchMatches[y] : []
        current = snapshot.searchCurrent.indices.contains(y) ? snapshot.searchCurrent[y] : []
        colors = snapshot.searchColors
    }

    /// Selected cells: their background is the selection's, and their text is read against it.
    var selected: ClosedRange<Int>?

    func color(at x: Int) -> RGB? {
        if selected?.contains(x) == true { return nil }
        if current.contains(where: { $0.contains(x) }) { return colors.current }
        return matches.contains(where: { $0.contains(x) }) ? colors.match : nil
    }

    func isSelected(_ x: Int) -> Bool { selected?.contains(x) == true }

    func excluding(_ selection: ClosedRange<Int>?) -> SearchRow {
        var row = self
        row.selected = selection
        return row
    }
}

/// The hovered block and how to paint it, resolved from the configuration.
struct HoverPaint {
    let block: Int
    let fill: CGColor
    /// nil draws no border.
    let border: RGB?
    let margin: CGFloat
    let cornerRadius: CGFloat

    init(block: Int, configuration: TerminalConfiguration) {
        self.block = block
        // Over a see-through pane the hover is see-through too: the default is the foreground washed over what is
        // behind (the same colour as `hoverColor` on an opaque background), a custom colour as see-through as the
        // background but never gone.
        let opacity = configuration.appearance.backgroundOpacity
        if opacity >= 1 {
            fill = configuration.hoverColor.cgColor
        } else if let custom = configuration.blocks.hover.color {
            fill = custom.cgColor.copy(alpha: max(opacity, configuration.blocks.hover.tint))!
        } else {
            fill = configuration.appearance.theme.foreground.cgColor.copy(alpha: configuration.blocks.hover.tint)!
        }
        border = configuration.blocks.hover.border ? configuration.hoverBorderColor : nil
        margin = configuration.blocks.hover.margin
        cornerRadius = configuration.blocks.hover.cornerRadius
    }
}

struct CellMetrics: Equatable {
    var width: CGFloat
    /// The row's height: the font's own line height times `appearance.lineHeight`, rounded up to a whole point.
    var height: CGFloat
    /// The font's ascent.
    var ascent: CGFloat
    /// The room above the text (and as much below it) that `lineHeight` adds to the font's own line: the text sits in the middle of its row.
    var topInset: CGFloat = 0

    /// Where the baseline is, from the row's top.
    var baseline: CGFloat { topInset + ascent }
}

/// Draws a `GridSnapshot` with CoreText.
/// shortcut: shapes every run on every frame and has no glyph atlas; move to CoreText-into-atlas + Metal
/// once a full-screen redraw stops fitting in a frame.
final class GridRenderer {
    let metrics: CellMetrics
    private let regular: CTFont, bold: CTFont, italic: CTFont, boldItalic: CTFont
    private let ligatures: Bool
    /// The theme's bold colour and the text under a block cursor (nil: the defaults), and the contrast to keep.
    private let boldColor: RGB?, cursorText: RGB?
    private let minimumContrast: Double
    /// How the glyphs, the decorations and the cursor are drawn: `thickenFont`, `faintOpacity`, the cursor and line thicknesses.
    private let look: TerminalConfiguration.Appearance
    /// The block header's context line: the terminal's font a little smaller.
    private let headerFont: CTFont
    let headerLineHeight: CGFloat
    private let headerGap: CGFloat

    init(appearance: TerminalConfiguration.Appearance, blocks: TerminalConfiguration.Blocks = TerminalConfiguration.Blocks()) {
        look = appearance
        headerGap = blocks.headerGap
        let font = appearance.resolvedFont() as CTFont
        let size = appearance.fontSize
        regular = font
        bold = appearance.resolvedFont(traits: .traitBold) as CTFont
        italic = appearance.resolvedFont(traits: .traitItalic) as CTFont
        boldItalic = appearance.resolvedFont(traits: [.traitBold, .traitItalic]) as CTFont
        ligatures = appearance.ligatures
        boldColor = appearance.theme.bold
        cursorText = appearance.theme.cursorText
        minimumContrast = appearance.minimumContrast
        headerFont = appearance.resolvedFont(size: max(size - blocks.headerFontStep, 8)) as CTFont
        headerLineHeight = ceil(CTFontGetAscent(headerFont) + CTFontGetDescent(headerFont) + CTFontGetLeading(headerFont))

        // The cell is exactly one advance wide, so a run of narrow glyphs lands on the grid by itself.
        let width = max(TerminalConfiguration.Appearance.cellAdvance(font as NSFont), 1)
        let ascent = CTFontGetAscent(font), descent = CTFontGetDescent(font), leading = CTFontGetLeading(font)
        let natural = max(ceil(ascent + descent + leading), 1)
        let height = TerminalConfiguration.Appearance.rowHeight(natural: natural, multiplier: appearance.lineHeight)
        metrics = CellMetrics(width: width, height: height, ascent: ascent, topInset: ((height - natural) / 2).rounded(.down))
    }

    /// The header band for `RowLayout` in the carrier style.
    var header: RowLayout.Header { RowLayout.Header(lineHeight: headerLineHeight, gap: headerGap) }

    /// Draws into a flipped context (y grows down): columns start at `originX`, rows and blocks where `layout` puts
    /// them, block decorations across `canvas`. `headers` holds each block's context line (carrier style).
    func draw(_ snapshot: GridSnapshot, in ctx: CGContext, originX: CGFloat, layout: RowLayout, canvas: CGSize,
              blocks style: TerminalConfiguration.Blocks, headers: [Int: String] = [:], pinned: PinnedCommand? = nil,
              paddingTop: CGFloat = 0, cursorOn: Bool, focused: Bool, hover: HoverPaint? = nil) {
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.saveGState()
        // Nothing is drawn under the open pinned bar, so the bar needs no fill of its own and stays as see-through
        // as the pane's background (`backgroundOpacity`).
        if let pinned, pinned.isFolded == false {
            ctx.clip(to: CGRect(x: 0, y: pinned.rect.maxY, width: canvas.width, height: max(canvas.height - pinned.rect.maxY, 0)))
        }
        drawBlocks(snapshot, ctx: ctx, originX: originX, layout: layout, canvas: canvas, style: style, hover: hover)
        for (y, row) in snapshot.rows.enumerated() where layout.isDrawn(y) {
            let top = layout.tops[y]
            let found = SearchRow(snapshot, y)
            drawBackgrounds(row, selected: snapshot.selections[y], found: found, snapshot: snapshot, ctx: ctx, originX: originX, top: top)
            drawText(row, found: found.excluding(snapshot.selections[y]), snapshot: snapshot, ctx: ctx, originX: originX, top: top)
        }
        drawHeaders(snapshot, ctx: ctx, originX: originX, layout: layout, headers: headers, style: style)
        if let cursor = snapshot.cursor, layout.isDrawn(cursor.y), cursorOn || focused == false || cursor.blinking == false {
            drawCursor(cursor, snapshot: snapshot, ctx: ctx, originX: originX, top: layout.tops[cursor.y], focused: focused)
        }
        ctx.restoreGState()
        if let pinned {
            drawPinned(pinned, snapshot: snapshot, ctx: ctx, originX: originX, paddingTop: paddingTop, style: style,
                       header: headers[pinned.block.id])
        }
    }

    /// The pinned command over everything else: a bar (the rows under it are not drawn) with the block's header line and command, its status
    /// bar and a divider under it (its controls are the host's); folded, a small tab with a chevron.
    func drawPinned(_ pinned: PinnedCommand, snapshot: GridSnapshot, ctx: CGContext, originX: CGFloat,
                            paddingTop: CGFloat, style: TerminalConfiguration.Blocks, header: String?) {
        let ink = snapshot.foreground.cgColor
        if pinned.isFolded {
            let path = CGPath(roundedRect: pinned.rect, cornerWidth: min(style.foldedTabCornerRadius, pinned.rect.width / 2),
                                cornerHeight: min(style.foldedTabCornerRadius, pinned.rect.height / 2), transform: nil)
            ctx.addPath(path)
            ctx.setFillColor(snapshot.background.cgColor)
            ctx.fillPath()
            if style.foldedTabBorderWidth > 0 {
                ctx.addPath(path)
                ctx.setStrokeColor(ink.copy(alpha: max(style.dividerOpacity, 0.12))!)
                ctx.setLineWidth(style.foldedTabBorderWidth)
                ctx.strokePath()
            }
            drawChevron(in: pinned.rect, color: ink, width: style.chevronWidth, ctx: ctx)
            return
        }
        let bar = pinned.rect
        if style.tintFailures, let code = pinned.block.exitCode, code != 0 {
            ctx.setFillColor(snapshot.blockColors.failed.cgColor.copy(alpha: style.failureTintOpacity)!)
            ctx.fill(bar)
        }
        var y = paddingTop + style.pinnedInset
        let textTop = y
        if let header, header.isEmpty == false {
            draw(header, font: headerFont, color: ink.copy(alpha: style.headerOpacity)!, ctx: ctx,
                 at: CGPoint(x: originX, y: y + CTFontGetAscent(headerFont)))
            y += headerLineHeight + headerGap
        }
        let firstLine = pinned.block.command.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        draw(firstLine, font: bold, color: snapshot.foreground, faint: false, ctx: ctx, at: CGPoint(x: originX, y: y + metrics.baseline))
        let span = BlockSpan(block: pinned.block, top: 0, bottom: 0, outputTop: nil)
        if style.statusBars.shows(span) {
            ctx.setFillColor(snapshot.blockColors.color(for: span).cgColor)
            let x = max(0, originX - style.statusBarWidth - style.statusBarGap)
            ctx.fill(CGRect(x: x, y: textTop, width: style.statusBarWidth, height: y + metrics.height - textTop))
        }
        ctx.setFillColor(ink.copy(alpha: max(style.dividerOpacity, 0.12))!)
        ctx.fill(CGRect(x: 0, y: bar.maxY - style.dividerThickness, width: bar.width, height: style.dividerThickness))
    }

    /// Pointing down: the folded tab's "unfold".
    private func drawChevron(in rect: CGRect, color: CGColor, width: CGFloat, ctx: CGContext) {
        let half: CGFloat = 4, rise: CGFloat = 2
        ctx.move(to: CGPoint(x: rect.midX - half, y: rect.midY - rise))
        ctx.addLine(to: CGPoint(x: rect.midX, y: rect.midY + rise))
        ctx.addLine(to: CGPoint(x: rect.midX + half, y: rect.midY - rise))
        ctx.setStrokeColor(color.copy(alpha: 0.6)!)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()
    }

    // MARK: Passes

    /// Under the text: a failed block's tint, the hovered block's card, the divider on each block's top edge,
    /// and the status bar in the left padding.
    private func drawBlocks(_ snapshot: GridSnapshot, ctx: CGContext, originX: CGFloat, layout: RowLayout,
                            canvas: CGSize, style: TerminalConfiguration.Blocks, hover: HoverPaint?) {
        for span in snapshot.blocks {
            guard let frame = layout.blocks[span.block.id] else { continue }
            if style.tintFailures, let code = span.block.exitCode, code != 0 {
                ctx.setFillColor(snapshot.blockColors.failed.cgColor.copy(alpha: style.failureTintOpacity)!)
                ctx.fill(CGRect(x: 0, y: frame.top, width: canvas.width, height: frame.bottom - frame.top))
            }
        }
        if let hover, let hovered = snapshot.blocks.first(where: { $0.block.id == hover.block }),
           let card = layout.hoverRect(of: hovered, width: canvas.width, margin: hover.margin) {
            let radius = hover.margin > 0 ? min(hover.cornerRadius, card.height / 2) : 0
            ctx.addPath(CGPath(roundedRect: card, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.setFillColor(hover.fill)
            ctx.fillPath()
            if let border = hover.border {
                ctx.addPath(CGPath(roundedRect: card.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius, cornerHeight: radius, transform: nil))
                ctx.setStrokeColor(border.cgColor)
                ctx.setLineWidth(1)
                ctx.strokePath()
            }
        }
        // On every block's top edge, the first one's too, and over the hover, as in Warp.
        for span in snapshot.blocks where style.showDividers && span.top >= 0 {
            guard let frame = layout.blocks[span.block.id] else { continue }
            ctx.setFillColor(snapshot.foreground.cgColor.copy(alpha: style.dividerOpacity)!)
            ctx.fill(CGRect(x: 0, y: frame.top.rounded(), width: canvas.width, height: style.dividerThickness))
        }
        for span in snapshot.blocks where style.statusBars.shows(span, showsRunning: snapshot.showsRunning) {
            guard let frame = layout.blocks[span.block.id], frame.contentBottom > frame.contentTop else { continue }
            ctx.setFillColor(snapshot.blockColors.color(for: span).cgColor)
            // In the left padding, a little off the text.
            let x = max(0, originX - style.statusBarWidth - style.statusBarGap)
            ctx.fill(CGRect(x: x, y: frame.contentTop + style.statusBarInset, width: style.statusBarWidth,
                            height: max(frame.contentBottom - frame.contentTop - 2 * style.statusBarInset, 0)))
        }
    }

    /// The carrier style's header band: the context line, dimmed and smaller, then the command in bold.
    private func drawHeaders(_ snapshot: GridSnapshot, ctx: CGContext, originX: CGFloat, layout: RowLayout, headers: [Int: String],
                             style: TerminalConfiguration.Blocks) {
        for span in snapshot.blocks {
            guard let frame = layout.blocks[span.block.id] else { continue }
            if let line = frame.headerLine, let text = headers[span.block.id], text.isEmpty == false {
                let ascent = CTFontGetAscent(headerFont)
                let dim = snapshot.foreground.cgColor.copy(alpha: style.headerOpacity)!
                draw(text, font: headerFont, color: dim, ctx: ctx, at: CGPoint(x: originX, y: line.lowerBound + ascent))
            }
            if let top = frame.commandTop {
                let lines = span.block.command.split(separator: "\n", omittingEmptySubsequences: false)
                for (index, line) in lines.enumerated() {
                    draw(String(line), font: bold, color: snapshot.foreground, faint: false, ctx: ctx,
                         at: CGPoint(x: originX, y: top + CGFloat(index) * metrics.height + metrics.baseline))
                }
            }
        }
    }

    private func drawBackgrounds(_ row: [GridCell], selected: ClosedRange<Int>?, found: SearchRow, snapshot: GridSnapshot,
                                 ctx: CGContext, originX: CGFloat, top: CGFloat) {
        for (x, cell) in row.enumerated() where cell.width != 0 {
            let isSelected = selected?.contains(x) == true
            guard let bg = isSelected ? snapshot.selectionColor : found.color(at: x) ?? resolve(cell, snapshot).bg else { continue }
            ctx.setFillColor(bg.cgColor)
            ctx.fill(cellRect(x: x, span: Int(cell.width), originX: originX, top: top))
        }
    }

    private func drawText(_ row: [GridCell], found: SearchRow, snapshot: GridSnapshot, ctx: CGContext, originX: CGFloat, top: CGFloat) {
        var x = 0
        while x < row.count {
            let cell = row[x]
            guard cell.width != 0, cell.flags & GridCell.invisible == 0 else { x += 1; continue }
            if cell.text.isEmpty {
                decorate(cell, snapshot: snapshot, ctx: ctx, x: x, originX: originX, top: top, selectionText: found.isSelected(x) ? snapshot.selectionText : nil)
                x += 1
                continue
            }

            // Narrow ASCII cells of one style go out as one line, so ligatures can form across them.
            var text = cell.text
            var end = x + 1
            if cell.width == 1, cell.text.utf8.count == 1 {
                // A run stops where a search highlight or the selection starts or ends, since the text colour changes there.
                while end < row.count, row[end].width == 1, sameRun(row[end], cell, snapshot), row[end].text.utf8.count <= 1,
                      found.color(at: end) == found.color(at: x), found.isSelected(end) == found.isSelected(x) {
                    text += row[end].text.isEmpty ? " " : row[end].text
                    end += 1
                }
            } else {
                end = x + Int(cell.width)
            }
            let colors = resolve(cell, snapshot)
            // Over a highlight the text keeps enough contrast to read, whatever its own colour.
            var ink = found.color(at: x).map { colors.fg.readable(on: $0, ratio: look.searchTextContrast) } ?? colors.fg
            // Inside the selection the text takes its own colour when the theme sets one.
            let selectionText = found.isSelected(x) ? snapshot.selectionText : nil
            if let selectionText { ink = selectionText }
            draw(text, font: font(cell.flags), color: ink, faint: cell.flags & GridCell.faint != 0,
                 ctx: ctx, at: CGPoint(x: originX + CGFloat(x) * metrics.width, y: top + metrics.baseline))
            for i in x..<min(end, row.count) {
                decorate(row[i], snapshot: snapshot, ctx: ctx, x: i, originX: originX, top: top, selectionText: selectionText)
            }
            x = end
        }
    }

    private func decorate(_ cell: GridCell, snapshot: GridSnapshot, ctx: CGContext, x: Int, originX: CGFloat, top: CGFloat, selectionText: RGB?) {
        let underline = cell.flags & GridCell.underlineMask != 0
        let strike = cell.flags & GridCell.strikethrough != 0
        guard underline || strike else { return }
        let rect = cellRect(x: x, span: max(Int(cell.width), 1), originX: originX, top: top)
        ctx.setFillColor((selectionText ?? resolve(cell, snapshot).fg).cgColor)
        if underline { ctx.fill(CGRect(x: rect.minX, y: top + metrics.baseline + 1, width: rect.width, height: look.underlineThickness)) }
        if strike { ctx.fill(CGRect(x: rect.minX, y: top + metrics.topInset + metrics.ascent * 0.65, width: rect.width, height: look.strikethroughThickness)) }
    }

    private func drawCursor(_ cursor: GridSnapshot.Cursor, snapshot: GridSnapshot, ctx: CGContext, originX: CGFloat, top: CGFloat, focused: Bool) {
        guard cursor.y < snapshot.rows.count else { return }
        let row = snapshot.rows[cursor.y]
        let cell = cursor.x < row.count ? row[cursor.x] : nil
        let rect = cellRect(x: cursor.x, span: max(Int(cell?.width ?? 1), 1), originX: originX, top: top)
        let color = snapshot.cursorColor ?? snapshot.foreground
        ctx.setFillColor(color.cgColor)
        ctx.setStrokeColor(color.cgColor)

        guard focused else {
            let stroke = look.unfocusedCursorStroke
            ctx.stroke(rect.insetBy(dx: stroke / 2, dy: stroke / 2), width: stroke)
            return
        }
        switch cursor.shape {
        case .bar: ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: look.cursorThickness, height: rect.height))
        case .underline:
            ctx.fill(CGRect(x: rect.minX, y: rect.maxY - look.cursorThickness, width: rect.width, height: look.cursorThickness))
        case .block:
            ctx.fill(rect)
            if let cell, cell.text.isEmpty == false {
                draw(cell.text, font: font(cell.flags), color: cursorText ?? snapshot.background, faint: false,
                     ctx: ctx, at: CGPoint(x: rect.minX, y: top + metrics.baseline))
            }
        }
    }

    // MARK: Helpers

    private func draw(_ text: String, font: CTFont, color: RGB, faint: Bool, ctx: CGContext, at point: CGPoint) {
        draw(text, font: font, color: faint ? color.cgColor.copy(alpha: look.faintOpacity)! : color.cgColor, ctx: ctx, at: point)
    }

    private func draw(_ text: String, font: CTFont, color: CGColor, ctx: CGContext, at point: CGPoint) {
        // Translucent text (faint, the header) thickened is two passes of the same colour, which comes out darker;
        // so both go into one opaque layer that is laid down once at the colour's alpha.
        let layered = look.thickenFont && color.alpha < 1
        let cg = layered ? color.copy(alpha: 1)! : color
        if layered {
            ctx.saveGState()
            ctx.setAlpha(color.alpha)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: cg,
            kCTLigatureAttributeName: ligatures ? 1 : 0,
        ]
        let string = CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary)!
        let line = CTLineCreateWithAttributedString(string)
        ctx.textPosition = point
        CTLineDraw(line, ctx)
        if look.thickenFont {
            // Thicken: the same glyphs again, stroked along their outline in the same colour, so each grows by half the stroke on every side.
            // A second pass over the normal fill (and not one fill-and-stroke pass) keeps the text exactly as it was under the stroke: the system's own
            // glyph rendering is heavier than a drawn path, so a single path pass could come out thinner than the plain text.
            // The state is saved around it, so the line join and the drawing mode do not leak into what is drawn next (the cursor).
            ctx.saveGState()
            ctx.setTextDrawingMode(.stroke)
            ctx.setStrokeColor(cg)
            ctx.setLineWidth(CTFontGetSize(font) * FixedStyle.thickenStroke / 100)
            ctx.setLineJoin(.round)
            ctx.textPosition = point
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }
        if layered {
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
    }

    private func font(_ flags: UInt16) -> CTFont {
        switch (flags & GridCell.bold != 0, flags & GridCell.italic != 0) {
        case (true, true): boldItalic
        case (true, false): bold
        case (false, true): italic
        case (false, false): regular
        }
    }

    /// Inverse swaps the two colours; nil background means the pane's own. Bold text in the default colour takes the
    /// theme's bold colour; the text is then made readable against its background to `minimumContrast`.
    private func resolve(_ cell: GridCell, _ snapshot: GridSnapshot) -> (fg: RGB, bg: RGB?) {
        let isBold = cell.flags & GridCell.bold != 0
        let fg = cell.fg ?? (isBold ? boldColor ?? snapshot.foreground : snapshot.foreground)
        let colors: (fg: RGB, bg: RGB?) = cell.flags & GridCell.inverse != 0 ? (cell.bg ?? snapshot.background, fg) : (fg, cell.bg)
        guard minimumContrast > 1 else { return colors }
        return (colors.fg.readable(on: colors.bg ?? snapshot.background, ratio: minimumContrast), colors.bg)
    }

    private func sameRun(_ a: GridCell, _ b: GridCell, _ snapshot: GridSnapshot) -> Bool {
        let mask = GridCell.bold | GridCell.italic | GridCell.faint | GridCell.inverse | GridCell.invisible
        return a.flags & mask == b.flags & mask && resolve(a, snapshot).fg == resolve(b, snapshot).fg
    }

    /// Edges rounded to points so neighbouring backgrounds never leave a seam.
    private func cellRect(x: Int, span: Int, originX: CGFloat, top: CGFloat) -> CGRect {
        let left = (originX + CGFloat(x) * metrics.width).rounded()
        let right = (originX + CGFloat(x + span) * metrics.width).rounded()
        return CGRect(x: left, y: top, width: right - left, height: metrics.height)
    }
}

extension TerminalSession {
    /// Draws what the viewport shows into a PNG, with the same renderer the view uses.
    /// `hovering` paints that block as hovered, to check the hover's config.
    public func renderPNG(to url: URL, scale: CGFloat = 2, hovering block: Int? = nil, focused: Bool = true) throws {
        guard let data = NSBitmapImageRep(cgImage: try renderImage(scale: scale, hovering: block, focused: focused))
            .representation(using: .png, properties: [:]) else { throw VtError(call: "png", code: -1) }
        try data.write(to: url)
    }

    /// The picture `renderPNG` writes, as an image: the same renderer, top to bottom, tall enough for every row and block.
    func renderImage(scale: CGFloat = 2, hovering block: Int? = nil, focused: Bool = true) throws -> CGImage {
        try GridRenderer.image(of: engine.snapshot(), configuration: configuration, isAltScreen: engine.isAltScreen,
                               scale: scale, hovering: block, focused: focused)
    }
}

extension GridRenderer {
    /// `snapshot` as `configuration` draws it, in one picture; a test may change the snapshot first (a search highlight, a block).
    static func image(of snapshot: GridSnapshot, configuration config: TerminalConfiguration, isAltScreen: Bool = false, scale: CGFloat = 2,
                      hovering block: Int? = nil, focused: Bool = true) throws -> CGImage {
        let renderer = GridRenderer(appearance: config.appearance, blocks: config.blocks)
        let layout = PaneLayout.make(snapshot, configuration: config, renderer: renderer, viewHeight: .infinity,
                                     isAltScreen: isAltScreen, hiddenFrom: nil, anchored: false)
        let size = CGSize(
            width: CGFloat(snapshot.cols) * renderer.metrics.width + 2 * config.appearance.horizontalPadding,
            height: layout.contentBottom + config.appearance.verticalPadding
        )
        return try bitmap(size: size, scale: scale, background: snapshot.background.cgColor) { ctx in
            renderer.draw(snapshot, in: ctx, originX: config.appearance.horizontalPadding, layout: layout, canvas: size,
                          blocks: config.blocks, headers: PaneLayout.headers(snapshot, configuration: config),
                          cursorOn: true, focused: focused,
                          hover: block.map { HoverPaint(block: $0, configuration: config) })
        }
    }

    /// A picture of `size` points at `scale`, filled with `background` (nil leaves it clear) and drawn by `body` in a flipped context, y growing down as in the view.
    static func bitmap(size: CGSize, scale: CGFloat, background: CGColor?, _ body: (CGContext) -> Void) throws -> CGImage {
        let width = Int(size.width * scale), height = Int(size.height * scale)
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw VtError(call: "CGContext", code: -1) }
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: scale, y: -scale)
        if let background {
            ctx.setFillColor(background)
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        body(ctx)
        guard let image = ctx.makeImage() else { throw VtError(call: "image", code: -1) }
        return image
    }
}
