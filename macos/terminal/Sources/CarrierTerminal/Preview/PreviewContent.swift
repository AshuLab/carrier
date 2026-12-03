import AppKit
import Foundation

/// Everything a preview is made of, built once from a configuration, a scene and a simulation: the engine's snapshot (a real terminal fed the scene's
/// transcript), the pane's frames, the chips, the list and the find bar, and the `TerminalPreviewLayout` that says what they hold.
/// `TerminalPreview` draws from it and the tests read its layout, so they cannot disagree.
struct PreviewContent {
    var layout: TerminalPreviewLayout
    /// The configuration as the scene draws it (validated, the scene's style, solid unless the window is translucent).
    var configuration: TerminalConfiguration
    var simulation: PreviewSimulation
    var snapshot: GridSnapshot?
    var renderer: GridRenderer
    var paneSize: CGSize
    var rowLayout: RowLayout
    var pinned: PinnedCommand?
    var foldTab: PinnedCommand?
    var hovered: BlockFrame?
    var chips: [ChipContent] = []
    var menu: InputMenu?
    var commandLineHeight: CGFloat = 0

    static func make(scene: PreviewScene, configuration given: TerminalConfiguration, simulation: PreviewSimulation) throws -> PreviewContent {
        var config = given.validated()
        config.style = scene.style
        // four blocks in a pane of fixed height: a larger text or vertical padding leaves the long block too little under the pinned bar to have one, so this scene keeps the defaults' size
        if scene == .blocks {
            config.appearance.fontSize = min(config.appearance.fontSize, TerminalConfiguration.Appearance().fontSize)
            config.appearance.verticalPadding = min(config.appearance.verticalPadding, TerminalConfiguration.Appearance().verticalPadding)
        }
        let hasBackdrop = simulation.translucentWindow && (scene == .carrierStyle || scene == .classicStyle)
        if hasBackdrop == false { config.appearance.backgroundOpacity = 1 }
        let renderer = GridRenderer(appearance: config.appearance, blocks: config.blocks)
        let cell = CGSize(width: renderer.metrics.width, height: renderer.metrics.height)
        let look = config.appearance, input = config.input
        let width = scene.width(simulation)
        let hasCommandLine = scene == .carrierStyle || scene == .commandLine || scene == .lists
        let running = simulation.runningCommand && scene == .commandLine

        // The command line under the pane: the chips, then the editor, whose height is its lines.
        var chips: [ChipContent] = []
        if hasCommandLine && scene != .lists {
            let context = PreviewTranscript.context
            chips = input.chips.compactMap {
                ChipContent.make($0, configuration: config, context: context.prompt, directory: context.directory, now: PreviewTranscript.Clock().date)
            }
            // a command is running: every chip is as quiet as one that says nothing happened
            if running { for index in chips.indices { chips[index].dimmed = true } }
        }
        let editor = Self.editor(scene, config, simulation)
        let chipHeight = chips.isEmpty ? 0 : ceil(ChipBox.font(config).boundingRectForFont.height) + 2 * input.chipPaddingY
        let commandLineHeight = hasCommandLine
            ? Self.commandLineTop + chipHeight + (chips.isEmpty ? 0 : Self.commandLineGap) + CGFloat(editor.lines.count) * cell.height + look.verticalPadding : 0
        let paneHeight = scene == .lists ? 0 : scene.height - commandLineHeight
        let paneWidth = scene == .cursor ? Self.cursorPaneWidth : width
        let paneSize = CGSize(width: paneWidth, height: paneHeight)

        var layout = TerminalPreviewLayout(
            scene: scene, size: CGSize(width: width, height: scene.height), cell: cell, rows: [], swatches: [], blocks: [], chips: chips.map(\.text),
            hasBackdrop: hasBackdrop, cursorIsHollow: simulation.windowWithoutFocus && scene == .cursor, hasMagnifiedCursor: scene == .cursor)
        var content = PreviewContent(
            layout: layout, configuration: config, simulation: simulation, renderer: renderer, paneSize: paneSize,
            rowLayout: RowLayout.plain(rows: 0, rowHeight: cell.height, paddingTop: 0), chips: chips, commandLineHeight: commandLineHeight)

        if hasCommandLine {
            layout.editor = TerminalPreviewLayout.Editor(
                lines: editor.lines, suggestion: input.autosuggestions ? editor.suggestion : nil, isInactive: running,
                showsStop: BlockControls.showsStop(isOn: input.showStop, showsRunning: running, lastBlockFinished: running ? false : nil))
        }
        if scene == .lists { (layout.list, content.menu) = list(config, simulation, height: scene.height - commandLineHeight) }
        if scene == .search { layout.find = find(config, paneWidth: width) }

        if scene != .lists {
            let clock = PreviewTranscript.Clock()
            let cols = UInt16(max(Int((paneWidth - 2 * look.horizontalPadding) / cell.width), 10))
            let plain = PreviewTranscript.lines(scene, fallback: look.fallbackFonts.first)
            let blocks = PreviewTranscript.commands(scene)
            // plain grids show every line from the top; a pane with blocks is as tall as the pane, so older rows scroll away
            let rows = UInt16(max(plain.map { $0.count + 1 } ?? Int(ceil(paneHeight / cell.height)), 4))
            let engine = try TerminalEngine(cols: cols, rows: rows, now: { clock.date })
            engine.apply(config)
            if let plain { PreviewTranscript.feed(plain, into: engine) }
            if let blocks { PreviewTranscript.feed(blocks.commands, livePrompt: blocks.livePrompt, into: engine, clock: clock) }
            var snapshot = engine.snapshot()
            mark(&snapshot, scene)
            let hidden = hasCommandLine ? engine.livePromptRow() : nil
            let rowLayout = PaneLayout.make(snapshot, configuration: config, renderer: renderer, viewHeight: paneHeight, isAltScreen: false, hiddenFrom: hidden)
            let pinned = PaneLayout.pinned(snapshot, layout: rowLayout, configuration: config, renderer: renderer, width: paneWidth, isAltScreen: false, isFolded: false)
            content.snapshot = snapshot
            content.rowLayout = rowLayout
            content.pinned = pinned
            content.foldTab = pinned.map {
                let tab = CGSize(width: config.blocks.foldedTabWidth, height: config.blocks.foldedTabHeight)
                // the real tab replaces the bar; the preview draws it under the bar so both read
                return PinnedCommand(block: $0.block, rect: CGRect(origin: CGPoint(x: paneWidth - look.horizontalPadding - tab.width, y: $0.rect.maxY + 6), size: tab),
                                     controls: nil, isFolded: true)
            }
            layout.foldTab = content.foldTab?.rect.size
            fill(&layout, content: &content)
        }
        content.layout = layout
        return content
    }

    // MARK: The pane

    static let commandLineTop: CGFloat = 6, commandLineGap: CGFloat = 6, cursorPaneWidth: CGFloat = 430

    /// Rows, blocks and the hover, read from what the engine holds and where the pane's layout puts it.
    private static func fill(_ layout: inout TerminalPreviewLayout, content: inout PreviewContent) {
        guard let snapshot = content.snapshot else { return }
        let config = content.configuration, rowLayout = content.rowLayout, height = content.paneSize.height
        let lines = snapshot.lines.map { $0.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }
        func text(_ row: Int) -> String? { lines.indices.contains(row) ? lines[row] : nil }
        let shown = rowLayout.visibleRows.filter { rowLayout.tops[$0] + rowLayout.rowHeight > 0 && rowLayout.tops[$0] < height }
        layout.rows = Array(shown.compactMap(text).reversed().drop { $0.isEmpty }.reversed())
        layout.swatches = shown.compactMap { row in
            var runs: [RGB] = [], last: RGB?
            for background in snapshot.rows[row].map(\.bg) {
                if let background, background != last { runs.append(background) }
                last = background
            }
            return runs.isEmpty ? nil : runs
        }
        let headers = PaneLayout.headers(snapshot, configuration: config)
        layout.blocks = snapshot.blocks.compactMap { span in
            guard let frame = rowLayout.blocks[span.block.id] else { return nil }
            let code = span.block.exitCode
            let output = span.outputTop.map { top in (max(top, 0)...max(span.bottom, 0)).filter(rowLayout.isDrawn).compactMap(text) } ?? []
            return TerminalPreviewLayout.Block(
                command: span.block.command, header: headers[span.block.id] ?? "",
                state: span.isRunning ? .running : (code ?? 0) == 0 ? .succeeded : .failed(exitCode: code ?? 0),
                duration: span.block.duration, output: Array(output.reversed().drop { $0.isEmpty }.reversed()),
                hasStatusBar: config.blocks.statusBars.shows(span), hasDivider: config.blocks.showDividers && span.top >= 0,
                isTinted: config.blocks.tintFailures && (code ?? 0) != 0, isPinned: content.pinned?.block.id == span.block.id,
                top: frame.top, bottom: frame.bottom)
        }
        guard content.simulation.pointerOverBlock, content.layout.scene == .blocks,
              let span = snapshot.blocks.first(where: { $0.block.id != content.pinned?.block.id && rowLayout.blocks[$0.block.id] != nil }),
              let frame = PaneLayout.blockFrame(of: span, layout: rowLayout, configuration: config, width: content.paneSize.width, rowHeight: rowLayout.rowHeight)
        else { return }
        content.hovered = frame
        layout.hover = TerminalPreviewLayout.Hover(
            command: span.block.command,
            bar: BlockControls.showsBars(style: config.style, showBar: config.blocks.showBar) ? BlockAction.allCases.filter(config.blocks.actions.contains) : [],
            rect: frame.rect)
    }

    /// The highlights the engine's own search would make, put on the rows the scene says they are on: the selection, the search matches and the current one.
    private static func mark(_ snapshot: inout GridSnapshot, _ scene: PreviewScene) {
        func columns(of word: String) -> [(row: Int, columns: ClosedRange<Int>)] {
            snapshot.rows.enumerated().flatMap { row, cells -> [(Int, ClosedRange<Int>)] in
                let line = cells.map { $0.text.isEmpty ? " " : $0.text }.joined()
                var found: [(Int, ClosedRange<Int>)] = [], from = line.startIndex
                while let range = line.range(of: word, range: from..<line.endIndex) {
                    let start = line.distance(from: line.startIndex, to: range.lowerBound)
                    found.append((row, start...(start + word.count - 1)))
                    from = range.upperBound
                }
                return found
            }.map { (row: $0.0, columns: $0.1) }
        }
        let rows = snapshot.rows.count
        snapshot.searchMatches = [[ClosedRange<Int>]](repeating: [], count: rows)
        snapshot.searchCurrent = snapshot.searchMatches
        if scene == .colors || scene == .search {
            let matches = columns(of: "error")
            for match in matches { snapshot.searchMatches[match.row].append(match.columns) }
            // the second one is the match the find bar is on
            if matches.indices.contains(1) { snapshot.searchCurrent[matches[1].row].append(matches[1].columns) }
        }
        if scene == .colors, let selected = columns(of: "selected text").first { snapshot.selections[selected.row] = selected.columns }
    }

    // MARK: The command line, the list, the find bar

    /// The editor's lines (the last `input.editorMaxLines` of the command in the line mode, one line in the lists) and what follows the cursor.
    private static func editor(_ scene: PreviewScene, _ config: TerminalConfiguration, _ simulation: PreviewSimulation) -> (lines: [String], suggestion: String?) {
        switch scene {
        case .lists: ([simulation.list == .history ? PreviewTranscript.historyQuery : PreviewTranscript.completionQuery], nil)
        case .commandLine: (Array(PreviewTranscript.editorLines.suffix(config.input.editorMaxLines)), PreviewTranscript.suggestion)
        // the Carrier style's editor: a command being typed
        default: (["git sta"], "tus")
        }
    }

    private static func list(_ config: TerminalConfiguration, _ simulation: PreviewSimulation, height: CGFloat) -> (TerminalPreviewLayout.List, InputMenu) {
        let look = config.appearance, input = config.input
        let isHistory = simulation.list == .history
        let source: [InputMenu.Item] = isHistory
            ? PreviewTranscript.history.map { InputMenu.Item(display: $0, kind: .history, replacement: $0) }
            : PreviewTranscript.completions.map { InputMenu.Item(display: $0.display, kind: $0.kind, replacement: $0.display) }
        let items = Array(source.prefix(isHistory ? input.historyMenuMatches : input.completionLimit))
        let isEmpty = simulation.emptyList || (isHistory == false && input.completions == false)
        // the room above the editor, less the keys line under the rows
        let footer = ceil(TerminalConfiguration.Input.smallerSize(look.fontSize, step: input.menuFooterFontStep) * 1.25)
        let room = height - Self.commandLineTop - input.menuRowGap - footer
        let fitting = max(Int(room / InputMenuView.rowHeight(look, input)), 1)
        let rows = isEmpty ? [] : Array(items.prefix(min(input.menuRows, fitting)))
        let query = isHistory ? PreviewTranscript.historyQuery : PreviewTranscript.completionQuery
        let menu = InputMenu(kind: isHistory ? .history : .completion, items: rows, selected: 0, query: query, original: query)
        let list = TerminalPreviewLayout.List(
            kind: simulation.list, rows: rows.map(\.display), total: isEmpty ? 0 : items.count, fitting: fitting,
            message: isEmpty ? "No matching commands" : nil)
        return (list, menu)
    }

    private static func find(_ config: TerminalConfiguration, paneWidth: CGFloat) -> TerminalPreviewLayout.Find {
        let widths = config.find.barWidths(paneWidth: paneWidth)
        return TerminalPreviewLayout.Find(
            fieldWidth: widths.field, width: widths.bar, overflows: widths.bar > paneWidth - 2 * config.find.margin, count: "3 of 12", matches: 3)
    }

    // MARK: Drawing

    /// The pane as the view draws it: the same renderer, laid out over the pane's own height, with the hover, the pinned command and the cursor.
    func paneImage(scale: CGFloat = 2) throws -> CGImage? {
        guard let snapshot else { return nil }
        let config = configuration, look = config.appearance
        return try GridRenderer.bitmap(size: paneSize, scale: scale, background: nil) { ctx in
            // below 1 the backdrop shows through; cells a program gave a background stay solid
            ctx.setFillColor(snapshot.background.cgColor.copy(alpha: look.backgroundOpacity)!)
            ctx.fill(CGRect(origin: .zero, size: paneSize))
            renderer.draw(snapshot, in: ctx, originX: look.horizontalPadding, layout: rowLayout, canvas: paneSize, blocks: config.blocks,
                          headers: PaneLayout.headers(snapshot, configuration: config), pinned: pinned, paddingTop: look.verticalPadding,
                          cursorOn: true, focused: simulation.windowWithoutFocus == false,
                          hover: hovered.map { HoverPaint(block: $0.block.id, configuration: config) })
            if let foldTab {
                renderer.drawPinned(foldTab, snapshot: snapshot, ctx: ctx, originX: look.horizontalPadding, paddingTop: look.verticalPadding,
                                    style: config.blocks, header: nil)
            }
        }
    }

    /// The cursor alone, drawn at `magnification` times the size: one cell of the same font with the same cursor, so its thickness and outline grow with it.
    func magnifiedCursorImage(magnification: CGFloat) throws -> CGImage? {
        let config = configuration, cell = layout.cell
        let engine = try TerminalEngine(cols: 2, rows: 1)
        engine.apply(config)
        engine.feed("x\u{1b}[D")
        let snapshot = engine.snapshot()
        let size = CGSize(width: cell.width, height: cell.height)
        return try GridRenderer.bitmap(size: size, scale: 2 * magnification, background: snapshot.background.cgColor) { ctx in
            renderer.draw(snapshot, in: ctx, originX: 0, layout: RowLayout.plain(rows: 1, rowHeight: cell.height, paddingTop: 0), canvas: size,
                          blocks: config.blocks, cursorOn: true, focused: simulation.windowWithoutFocus == false)
        }
    }
}
