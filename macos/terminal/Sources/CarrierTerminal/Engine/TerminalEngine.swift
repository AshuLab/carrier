import Foundation
import GhosttyVt

public enum CommandPhase: String, Sendable {
    /// The shell has not reported a prompt yet (or it has no integration).
    case unknown
    /// The prompt is being drawn.
    case prompt
    /// The person can type a command.
    case input
    /// A command is running; what arrives is its output.
    case running
}

/// One command the shell ran, from OSC 133 C to D.
public struct CommandBlock: Identifiable, Equatable, Sendable {
    public let id: Int
    public internal(set) var command: String
    public let startedAt: Date
    /// Where the shell was and what the chips said when the command started: the block's header.
    public internal(set) var context: CommandContext?
    public internal(set) var finishedAt: Date?
    public internal(set) var exitCode: Int32?
    /// Our hook reported this command, with the session's token, just before it started. A block is otherwise only
    /// what some output printed (any program can print OSC 133), so only these go into the history or run again.
    public internal(set) var isReportedByShell = false

    public var duration: TimeInterval? { finishedAt.map { $0.timeIntervalSince(startedAt) } }
}

/// The context a command ran in, kept with its block.
public struct CommandContext: Equatable, Sendable {
    public var directory: String?
    public var prompt: PromptContext

    public init(directory: String?, prompt: PromptContext) {
        self.directory = directory
        self.prompt = prompt
    }
}

public struct VtError: Error, CustomStringConvertible {
    public let call: String
    public let code: Int32
    public var description: String { "\(call) failed (\(code))" }
}

/// libghostty-vt's terminal plus what we derive from its events.
/// One thread at a time (the session's is the main one): the library is not reentrant.
public final class TerminalEngine {
    let terminal: GhosttyTerminal
    private let renderState: GhosttyRenderState
    private var rowIterator: GhosttyRenderStateRowIterator?
    private var rowCells: GhosttyRenderStateRowCells?
    private let keyEncoder: GhosttyKeyEncoder
    private let keyEvent: GhosttyKeyEvent
    // Pointer and selection, used by TerminalEngine+Pointer.swift.
    let mouseEncoder: GhosttyMouseEncoder
    let mouseEvent: GhosttyMouseEvent
    let gesture: GhosttySelectionGesture
    let pressEvent: GhosttySelectionGestureEvent
    let dragEvent: GhosttySelectionGestureEvent
    let releaseEvent: GhosttySelectionGestureEvent
    let formatter: GhosttyFormatter
    /// Painted under selected cells.
    var selectionColor = TerminalTheme.dark.selection
    /// Selected text's own colour, nil keeps each character's.
    var selectionText: RGB?
    /// Bold text in ANSI 0-7 takes the same colour of 8-15 (`brightPalette`).
    var boldAsBright = false
    var programsUseMouse = true
    var brightPalette = TerminalTheme.dark.palette
    var searchColors = TerminalTheme.dark.searchColors
    /// The open search (⌘F), nil when none is.
    var searchHandle: GhosttySearch?
    /// The open search's query and matches, nil when none is.
    public internal(set) var searchState: SearchState?
    /// The program asked the terminal not to draw (synchronized output, mode 2026) until it finishes a frame.
    public private(set) var isRenderHeld = false
    /// A program put text on the clipboard (OSC 52); true when it was written, or taken to be asked about (OSC 52 has
    /// no answer; the Kitty clipboard protocol's is then "done").
    var onClipboardWrite: (String) -> Bool = { _ in false }
    var blockColors = BlockColors(theme: .dark)
    // Where each block sits in the grid, used by TerminalEngine+Blocks.swift.
    var anchors: [Int: BlockAnchors] = [:]
    /// The first block id that may still have anchors; `pruneAnchors` moves it forward.
    var oldestAnchored = 0
    var pendingPrompt: TrackedRef?
    /// Prompts that never ran a command (an empty Enter); the carrier style does not draw their rows.
    var emptyPrompts: [TrackedRef] = []
    private let now: () -> Date

    /// Bytes the terminal answers with (device reports and the like); the session writes them to the pty.
    var writeToPty: (UnsafeRawBufferPointer) -> Void = { _ in }
    /// The title, folder or phase changed; the session copies them into its observable state.
    var onEvent: () -> Void = {}

    public private(set) var phase: CommandPhase = .unknown
    /// Variables the shell reported about itself (PATH, VIRTUAL_ENV…), for the context chips. Empty value: unset.
    public private(set) var shellVariables: [String: String] = [:]
    /// The session's secret; a context report without it is ignored. nil ignores them all.
    var contextToken: String?
    /// What the session knows of the shell's context right now; each new block keeps a copy.
    var currentContext: CommandContext?
    /// Where the last C mark found the cursor, to tell a repeated mark from a new command.
    struct OutputStart: Equatable { var row: Int, column: Int }
    var lastOutputStart: OutputStart?
    /// How many times typing started (B): a prompt drawn, or drawn again (Ctrl+L).
    private(set) var inputStarts = 0
    /// A primary prompt started since the last C: the next C is a new command.
    var promptSinceOutputStart = true
    public private(set) var blocks: [CommandBlock] = []
    /// The command our hook reported (token-checked) and that the next OSC 133 C should carry.
    private var reportedCommand: String?
    public private(set) var title = ""
    /// Bells, notifications, progress and status reports from what runs in the terminal.
    public private(set) var signals = ProgramSignals()
    /// The shell's folder. With our hooks (a token), only the hook's token-checked `PWD` report counts: OSC 7 can come
    /// from any output, and the folder decides where git runs. Without them, OSC 7's `file://host/path` from this
    /// machine.
    public private(set) var workingDirectory: String?
    public internal(set) var optionAsAlt: OptionAsAlt = .off

    public init(cols: UInt16, rows: UInt16, now: @escaping () -> Date = Date.init) throws {
        // Each handle registers its own free, so a failure halfway frees what was already made.
        var undo: [() -> Void] = []
        var terminal: GhosttyTerminal?, renderState: GhosttyRenderState?
        var rowIterator: GhosttyRenderStateRowIterator?, rowCells: GhosttyRenderStateRowCells?
        var encoder: GhosttyKeyEncoder?, event: GhosttyKeyEvent?
        var mouseEncoder: GhosttyMouseEncoder?, mouseEvent: GhosttyMouseEvent?
        var gesture: GhosttySelectionGesture?
        var press: GhosttySelectionGestureEvent?, drag: GhosttySelectionGestureEvent?, release: GhosttySelectionGestureEvent?
        var formatter: GhosttyFormatter?
        do {
            try check(ghostty_terminal_new(nil, &terminal, cols, rows), "ghostty_terminal_new")
            undo.append { [terminal] in ghostty_terminal_free(terminal) }
            try check(ghostty_render_state_new(nil, &renderState), "ghostty_render_state_new")
            undo.append { [renderState] in ghostty_render_state_free(renderState) }
            try check(ghostty_render_state_row_iterator_new(nil, &rowIterator), "row_iterator_new")
            undo.append { [rowIterator] in ghostty_render_state_row_iterator_free(rowIterator) }
            try check(ghostty_render_state_row_cells_new(nil, &rowCells), "row_cells_new")
            undo.append { [rowCells] in ghostty_render_state_row_cells_free(rowCells) }
            try check(ghostty_key_encoder_new(nil, &encoder), "ghostty_key_encoder_new")
            undo.append { [encoder] in ghostty_key_encoder_free(encoder) }
            try check(ghostty_key_event_new(nil, &event), "ghostty_key_event_new")
            undo.append { [event] in ghostty_key_event_free(event) }
            try check(ghostty_mouse_encoder_new(nil, &mouseEncoder), "ghostty_mouse_encoder_new")
            undo.append { [mouseEncoder] in ghostty_mouse_encoder_free(mouseEncoder) }
            try check(ghostty_mouse_event_new(nil, &mouseEvent), "ghostty_mouse_event_new")
            undo.append { [mouseEvent] in ghostty_mouse_event_free(mouseEvent) }
            try check(ghostty_selection_gesture_new(nil, &gesture), "ghostty_selection_gesture_new")
            undo.append { [gesture, terminal] in ghostty_selection_gesture_free(gesture, terminal) }
            try check(ghostty_selection_gesture_event_new(nil, &press, GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_PRESS), "gesture press")
            undo.append { [press] in ghostty_selection_gesture_event_free(press) }
            try check(ghostty_selection_gesture_event_new(nil, &drag, GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_DRAG), "gesture drag")
            undo.append { [drag] in ghostty_selection_gesture_event_free(drag) }
            try check(ghostty_selection_gesture_event_new(nil, &release, GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_RELEASE), "gesture release")
            undo.append { [release] in ghostty_selection_gesture_event_free(release) }
            try check(ghostty_formatter_terminal_new(nil, &formatter, terminal), "ghostty_formatter_terminal_new")
        } catch {
            // Newest first: the gesture and formatter hold references into the terminal.
            undo.reversed().forEach { $0() }
            throw error
        }
        self.mouseEncoder = mouseEncoder!
        self.mouseEvent = mouseEvent!
        self.gesture = gesture!
        self.pressEvent = press!
        self.dragEvent = drag!
        self.releaseEvent = release!
        self.formatter = formatter!
        self.terminal = terminal!
        self.renderState = renderState!
        self.rowIterator = rowIterator
        self.rowCells = rowCells
        self.keyEncoder = encoder!
        self.keyEvent = event!
        self.now = now
        installCallbacks()
        // Wheel over a full-screen program without mouse reporting becomes ↑/↓, as in Ghostty.
        var alternateScroll = GhosttyTerminalModeConfig(mode: ghostty_mode_new(1007, false), value: true)
        _ = ghostty_terminal_set(self.terminal, GHOSTTY_TERMINAL_OPT_MODE_DEFAULT, &alternateScroll)
        _ = ghostty_terminal_set(self.terminal, GHOSTTY_TERMINAL_OPT_MODE, &alternateScroll)
    }

    deinit {
        // The search, the formatter and the gesture hold references into the terminal: free them first.
        if let searchHandle { ghostty_search_free(searchHandle) }
        ghostty_formatter_free(formatter)
        ghostty_selection_gesture_event_free(releaseEvent)
        ghostty_selection_gesture_event_free(dragEvent)
        ghostty_selection_gesture_event_free(pressEvent)
        ghostty_selection_gesture_free(gesture, terminal)
        ghostty_mouse_event_free(mouseEvent)
        ghostty_mouse_encoder_free(mouseEncoder)
        ghostty_key_event_free(keyEvent)
        ghostty_key_encoder_free(keyEncoder)
        ghostty_render_state_row_cells_free(rowCells)
        ghostty_render_state_row_iterator_free(rowIterator)
        ghostty_render_state_free(renderState)
        ghostty_terminal_free(terminal)
    }

    // MARK: Bytes in

    public func feed(_ bytes: UnsafeRawBufferPointer) {
        guard let base = bytes.baseAddress else { return }
        ghostty_terminal_vt_write(terminal, base.assumingMemoryBound(to: UInt8.self), bytes.count)
    }

    public func feed(_ text: String) {
        var text = text
        text.withUTF8 { feed(UnsafeRawBufferPointer($0)) }
    }

    public func resize(cols: UInt16, rows: UInt16, cellWidth: UInt32, cellHeight: UInt32) {
        _ = ghostty_terminal_resize(terminal, max(cols, 1), max(rows, 1), cellWidth, cellHeight)
    }

    // MARK: State out

    public var size: (cols: UInt16, rows: UInt16) {
        var cols: UInt16 = 0, rows: UInt16 = 0
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_COLS, &cols)
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_ROWS, &rows)
        return (cols, rows)
    }

    /// A full-screen program (vim, less, htop) switched to the alternate screen.
    public var isAltScreen: Bool {
        var screen = GHOSTTY_TERMINAL_SCREEN_PRIMARY
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_ACTIVE_SCREEN, &screen)
        return screen == GHOSTTY_TERMINAL_SCREEN_ALTERNATE
    }

    /// The program asked for the mouse (whether or not the configuration lets it have it).
    public var isMouseTracking: Bool {
        var on = false
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_MOUSE_TRACKING, &on)
        return on
    }

    /// The program asked for the mouse and `behavior.programsUseMouse` lets it have it: the mouse goes to it, not to the selection.
    var programReadsMouse: Bool { programsUseMouse && isMouseTracking }

    /// A DEC private mode (`ansi: false`) or an ANSI mode.
    public func mode(_ value: UInt16, ansi: Bool = false) -> Bool {
        var config = GhosttyTerminalModeConfig(mode: ghostty_mode_new(value, ansi), value: false)
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_MODE, &config)
        return config.value
    }

    /// The viewport follows the newest rows; false once the person scrolled into the history.
    public var isFollowingOutput: Bool {
        var active = true
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_VIEWPORT_ACTIVE, &active)
        return active
    }

    public var scrollbackRows: Int {
        var rows = 0
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_SCROLLBACK_ROWS, &rows)
        return rows
    }

    /// Between sequences: the only moment our own bytes can go into the parser without splitting the program's.
    var isAtGround: Bool {
        var ground = false
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_VT_GROUND, &ground)
        return ground
    }

    /// Drops the scrollback (ED 3) and, with `screen`, the visible rows too, cursor home.
    /// The screen goes first: erasing it moves its rows into the scrollback, which ED 3 then drops.
    func clear(screen: Bool) {
        feed(screen ? "\u{1b}[2J\u{1b}[3J\u{1b}[H" : "\u{1b}[3J")
    }

    // MARK: Viewport

    public func scroll(rows delta: Int) {
        var behavior = GhosttyTerminalScrollViewport()
        behavior.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA
        behavior.value.delta = delta
        _ = ghostty_terminal_scroll_viewport(terminal, behavior)
    }

    public func scrollToBottom() {
        var behavior = GhosttyTerminalScrollViewport()
        behavior.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_BOTTOM
        _ = ghostty_terminal_scroll_viewport(terminal, behavior)
    }

    public func scrollToTop() {
        var behavior = GhosttyTerminalScrollViewport()
        behavior.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_TOP
        _ = ghostty_terminal_scroll_viewport(terminal, behavior)
    }

    /// Where the view is in the history, for a scrollbar: every row (`total`), the first one shown (`offset`) and how
    /// many show (`visible`).
    public var scrollPosition: (total: Int, offset: Int, visible: Int) {
        var bar = GhosttyTerminalScrollbar()
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar)
        return (Int(bar.total), Int(bar.offset), Int(bar.len))
    }

    /// Puts screen row `row` (0 is the oldest of the history) on the view's first row; a scrollbar's drag.
    public func scroll(toRow row: Int) {
        var behavior = GhosttyTerminalScrollViewport()
        behavior.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_ROW
        behavior.value.row = max(row, 0)
        _ = ghostty_terminal_scroll_viewport(terminal, behavior)
    }

    /// The viewport's first row, as a screen row (0 is the oldest row of the scrollback).
    var viewportTop: Int {
        var bar = GhosttyTerminalScrollbar()
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar)
        return Int(bar.offset)
    }

    /// ⌘↑ (-1) and ⌘↓ (1): the previous or next command's prompt goes to the top of the view; past the newest, the
    /// view follows the output again.
    public func jumpToPrompt(_ direction: Int) {
        let top = viewportTop
        let prompts = blocks.compactMap { anchors[$0.id]?.prompt?.screenRow }
        if direction < 0 {
            guard let row = prompts.last(where: { $0 < top }) else { return scrollToTop() }
            scroll(rows: row - top)
        } else if let row = prompts.first(where: { $0 > top }) {
            scroll(rows: row - top)
        } else {
            scrollToBottom()
        }
    }

    // MARK: Appearance

    public func apply(_ configuration: TerminalConfiguration) {
        let appearance = configuration.appearance
        let theme = appearance.theme
        var fg = theme.foreground.vt, bg = theme.background.vt
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_COLOR_FOREGROUND, &fg)
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_COLOR_BACKGROUND, &bg)
        if var cursor = theme.cursor?.vt {
            _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_COLOR_CURSOR, &cursor)
        } else {
            _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_COLOR_CURSOR, nil)
        }

        // The theme sets ANSI 0–15; 16–255 keep the library's cube and greys.
        var palette = [GhosttyColorRgb](repeating: GhosttyColorRgb(), count: 256)
        palette.withUnsafeMutableBufferPointer { _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_COLOR_PALETTE_DEFAULT, $0.baseAddress) }
        for (index, color) in theme.palette.enumerated() { palette[index] = color.vt }
        palette.withUnsafeBufferPointer { _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_COLOR_PALETTE, $0.baseAddress) }

        var style: GhosttyCursorStyle = switch appearance.cursorShape {
        case .block: GHOSTTY_CURSOR_STYLE_BLOCK
        case .bar: GHOSTTY_CURSOR_STYLE_BAR
        case .underline: GHOSTTY_CURSOR_STYLE_UNDERLINE
        }
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_DEFAULT_CURSOR_STYLE, &style)
        var blink = appearance.cursorBlink
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_DEFAULT_CURSOR_BLINK, &blink)
        var scrollback = configuration.behavior.scrollbackBytes
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_SCROLLBACK_MAX_BYTES, &scrollback)
        optionAsAlt = configuration.behavior.optionAsAlt
        selectionColor = theme.selection
        selectionText = theme.selectionText
        boldAsBright = appearance.boldAsBright
        programsUseMouse = configuration.behavior.programsUseMouse
        brightPalette = theme.repaired().palette
        setWordBoundaries(WordSeparators.codepoints(configuration.behavior.wordSeparators))
        searchColors = configuration.searchColors
        blockColors = configuration.blockColors
    }

    // MARK: Input

    struct KeyInput {
        var key: GhosttyKey
        var mods: GhosttyMods
        var consumedMods: GhosttyMods = 0
        /// The character the key makes before Ctrl/Alt, empty for function keys.
        var text: String
        var unshifted: UInt32
    }

    func encode(_ input: KeyInput) -> [UInt8] {
        _ = ghostty_key_encoder_set_from_terminal(keyEncoder, terminal)
        var alt: GhosttyOptionAsAlt = switch optionAsAlt {
        case .off: GHOSTTY_OPTION_AS_ALT_FALSE
        case .left: GHOSTTY_OPTION_AS_ALT_LEFT
        case .right: GHOSTTY_OPTION_AS_ALT_RIGHT
        case .both: GHOSTTY_OPTION_AS_ALT_TRUE
        }
        _ = ghostty_key_encoder_set(keyEncoder, GHOSTTY_KEY_ENCODER_OPT_MACOS_OPTION_AS_ALT, &alt)

        _ = ghostty_key_event_set_action(keyEvent, GHOSTTY_KEY_ACTION_PRESS)
        _ = ghostty_key_event_set_key(keyEvent, input.key)
        _ = ghostty_key_event_set_mods(keyEvent, input.mods)
        _ = ghostty_key_event_set_consumed_mods(keyEvent, input.consumedMods)
        _ = ghostty_key_event_set_unshifted_codepoint(keyEvent, input.unshifted)

        let utf8 = Array(input.text.utf8)
        return utf8.withUnsafeBufferPointer { text in
            _ = ghostty_key_event_set_utf8(keyEvent, GhosttyString(ptr: text.baseAddress, len: text.count))
            defer { _ = ghostty_key_event_set_utf8(keyEvent, GhosttyString(ptr: nil, len: 0)) }
            var out = [UInt8](repeating: 0, count: 128)
            var written = 0
            var result = ghostty_key_encoder_encode(keyEncoder, keyEvent, &out, out.count, &written)
            if result == GHOSTTY_OUT_OF_SPACE {
                out = [UInt8](repeating: 0, count: written)
                result = ghostty_key_encoder_encode(keyEncoder, keyEvent, &out, out.count, &written)
            }
            return result == GHOSTTY_SUCCESS ? Array(out.prefix(written)) : []
        }
    }

    /// Ends a hold the program never let go of (killed halfway through a frame), as Ghostty does after a timeout.
    public func releaseRenderHold() {
        guard isRenderHeld else { return }
        var mode = GhosttyTerminalModeConfig(mode: ghostty_mode_new(2026, false), value: false)
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_MODE, &mode)
        isRenderHeld = false
    }

    /// What to tell the program when the pane gains or loses the focus, if it asked (mode 1004: vim, tmux, Claude Code).
    public func focusBytes(focused: Bool) -> [UInt8] {
        guard mode(1004) else { return [] }
        var out = [UInt8](repeating: 0, count: 8)
        var written = 0
        let event = focused ? GHOSTTY_FOCUS_GAINED : GHOSTTY_FOCUS_LOST
        guard ghostty_focus_encode(event, &out, out.count, &written) == GHOSTTY_SUCCESS else { return [] }
        return Array(out.prefix(written))
    }

    /// The bytes to write for pasted text: control bytes stripped, framed when the program asked for bracketed paste.
    public func pasteBytes(_ text: String, bracketed force: Bool = false) -> [UInt8] {
        var data = Array(text.utf8).map { CChar(bitPattern: $0) }
        let bracketed = force || mode(2004)
        var needed = 0
        _ = ghostty_paste_encode(&data, data.count, bracketed, nil, 0, &needed)
        guard needed > 0 else { return [] }
        var out = [UInt8](repeating: 0, count: needed)
        var written = 0
        guard ghostty_paste_encode(&data, data.count, bracketed, &out, out.count, &written) == GHOSTTY_SUCCESS else { return [] }
        return Array(out.prefix(written))
    }

    // MARK: Drawing

    /// Reads what the viewport shows right now.
    public func snapshot() -> GridSnapshot {
        _ = ghostty_render_state_update(renderState, terminal)

        var colors = GhosttyRenderStateColors()
        colors.size = MemoryLayout<GhosttyRenderStateColors>.size
        _ = ghostty_render_state_get(renderState, GHOSTTY_RENDER_STATE_DATA_COLORS, &colors)
        var cursor = GhosttyRenderStateCursor()
        cursor.size = MemoryLayout<GhosttyRenderStateCursor>.size
        _ = ghostty_render_state_get(renderState, GHOSTTY_RENDER_STATE_DATA_CURSOR, &cursor)
        var cols: UInt16 = 0
        _ = ghostty_render_state_get(renderState, GHOSTTY_RENDER_STATE_DATA_COLS, &cols)

        var rows: [[GridCell]] = []
        var selections: [ClosedRange<Int>?] = []
        _ = ghostty_render_state_get(renderState, GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR, &rowIterator)
        var codepoints = [UInt32](repeating: 0, count: 16)
        while ghostty_render_state_row_iterator_next(rowIterator) {
            var selection = GhosttyRenderStateRowSelection()
            selection.size = MemoryLayout<GhosttyRenderStateRowSelection>.size
            let selected = ghostty_render_state_row_get(rowIterator, GHOSTTY_RENDER_STATE_ROW_DATA_SELECTION, &selection) == GHOSTTY_SUCCESS
            selections.append(selected ? Int(selection.start_x)...Int(selection.end_x) : nil)
            _ = ghostty_render_state_row_get(rowIterator, GHOSTTY_RENDER_STATE_ROW_DATA_CELLS, &rowCells)
            var row: [GridCell] = []
            row.reserveCapacity(Int(cols))
            while ghostty_render_state_row_cells_next(rowCells) {
                row.append(readCell(&codepoints))
            }
            rows.append(row)
        }

        let cursorState: GridSnapshot.Cursor? = cursor.visible && cursor.viewport_has_value
            ? GridSnapshot.Cursor(
                x: Int(cursor.viewport_x), y: Int(cursor.viewport_y),
                shape: CursorShape(cursor.visual_style), blinking: cursor.blinking
            )
            : nil
        refreshSearchView()
        let highlights = searchHighlights(rows: rows.count, cols: Int(cols))
        return GridSnapshot(
            cols: Int(cols), rows: rows, selections: selections,
            searchMatches: highlights.matches, searchCurrent: highlights.current, searchColors: searchColors,
            foreground: RGB(colors.foreground), background: RGB(colors.background),
            cursorColor: colors.cursor_has_value ? RGB(colors.cursor) : nil,
            selectionColor: selectionColor, selectionText: selectionText,
            cursor: cursorState,
            blocks: visibleBlocks(), blockColors: blockColors, emptyPrompts: emptyPromptRows(),
            isScrolledBack: isFollowingOutput == false
        )
    }

    private func readCell(_ codepoints: inout [UInt32]) -> GridCell {
        var raw: GhosttyCell = 0
        _ = ghostty_render_state_row_cells_get(rowCells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_RAW, &raw)
        var wide = GHOSTTY_CELL_WIDE_NARROW
        _ = ghostty_cell_get(raw, GHOSTTY_CELL_DATA_WIDE, &wide)

        var text = ""
        var count: UInt32 = 0
        _ = ghostty_render_state_row_cells_get(rowCells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_LEN, &count)
        if count > 0 {
            var written = 0
            codepoints.withUnsafeMutableBufferPointer { buffer in
                var graphemes = GhosttyCodepointBuffer(ptr: buffer.baseAddress, cap: buffer.count, len: 0)
                _ = ghostty_render_state_row_cells_get(rowCells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_BUF, &graphemes)
                written = min(graphemes.len, buffer.count)
            }
            var scalars = String.UnicodeScalarView()
            for value in codepoints.prefix(written) { if let scalar = Unicode.Scalar(value) { scalars.append(scalar) } }
            text = String(scalars)
        }

        var fg = GhosttyColorRgb(), bg = GhosttyColorRgb()
        let hasFg = ghostty_render_state_row_cells_get(rowCells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_FG_COLOR, &fg) == GHOSTTY_SUCCESS
        let hasBg = ghostty_render_state_row_cells_get(rowCells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_BG_COLOR, &bg) == GHOSTTY_SUCCESS
        var flags: UInt16 = 0
        var styled = false
        _ = ghostty_render_state_row_cells_get(rowCells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_HAS_STYLING, &styled)
        if styled {
            var style = GhosttyStyle()
            _ = ghostty_render_state_row_cells_get(rowCells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_STYLE, &style)
            flags = style.flags
            // Bold as bright: a palette colour of 0-7 in bold text is the bright one, 8-15.
            if boldAsBright, hasFg, flags & GridCell.bold != 0, style.fg_color.tag == UInt8(GHOSTTY_STYLE_COLOR_PALETTE.rawValue),
               style.fg_color.value.palette < 8 {
                return GridCell(text: text, fg: brightPalette[Int(style.fg_color.value.palette) + 8], bg: hasBg ? RGB(bg) : nil,
                                flags: flags, width: width(of: wide))
            }
        }

        return GridCell(text: text, fg: hasFg ? RGB(fg) : nil, bg: hasBg ? RGB(bg) : nil, flags: flags, width: width(of: wide))
    }

    private func width(of wide: GhosttyCellWide) -> UInt8 {
        switch wide {
        case GHOSTTY_CELL_WIDE_WIDE: 2
        case GHOSTTY_CELL_WIDE_SPACER_TAIL, GHOSTTY_CELL_WIDE_SPACER_HEAD: 0
        default: 1
        }
    }

    // MARK: Events

    private func installCallbacks() {
        let me = Unmanaged.passUnretained(self).toOpaque()
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_USERDATA, me)

        let writePty: GhosttyTerminalWritePtyFn = { _, userdata, data, len in
            guard let userdata, let data else { return }
            TerminalEngine.from(userdata).writeToPty(UnsafeRawBufferPointer(start: data, count: len))
        }
        let semanticPrompt: GhosttyTerminalSemanticPromptFn = { _, userdata, event in
            guard let userdata, let event else { return }
            TerminalEngine.from(userdata).handle(event.pointee)
        }
        let titleChanged: GhosttyTerminalTitleChangedFn = { _, userdata in
            guard let userdata else { return }
            TerminalEngine.from(userdata).readTitle()
        }
        let unknown: GhosttyTerminalUnknownSequenceFn = { _, userdata, sequence in
            guard let userdata, let sequence, sequence.pointee.tag == GHOSTTY_TERMINAL_UNKNOWN_SEQUENCE_OSC else { return }
            let osc = sequence.pointee.value.osc
            guard osc.truncated == false else { return }
            TerminalEngine.from(userdata).receiveContext(osc.content.string)
        }
        let pwdChanged: GhosttyTerminalPwdChangedFn = { _, userdata in
            guard let userdata else { return }
            TerminalEngine.from(userdata).readWorkingDirectory()
        }
        let bell: GhosttyTerminalBellFn = { _, userdata in
            guard let userdata else { return }
            let engine = TerminalEngine.from(userdata)
            engine.signals.bellAt = engine.now()
            engine.onEvent()
        }
        let notification: GhosttyTerminalDesktopNotificationFn = { _, userdata, note in
            guard let userdata, let note else { return }
            let engine = TerminalEngine.from(userdata)
            engine.signals.notification = .init(title: ProgramSignals.clean(note.pointee.title.string),
                                                body: ProgramSignals.clean(note.pointee.body.string), at: engine.now())
            engine.onEvent()
        }
        let progress: GhosttyTerminalProgressReportFn = { _, userdata, report in
            guard let userdata, let report else { return }
            let engine = TerminalEngine.from(userdata)
            engine.signals.progress = ProgramSignals.Progress(report.pointee)
            engine.onEvent()
        }
        let status: GhosttyTerminalProgramStatusFn = { _, userdata, report in
            guard let userdata, let report else { return }
            TerminalEngine.from(userdata).receiveStatus(report.pointee)
        }
        let renderHold: GhosttyTerminalRenderHoldFn = { _, userdata, held in
            guard let userdata else { return }
            let engine = TerminalEngine.from(userdata)
            engine.isRenderHeld = held
            engine.onEvent()
        }
        let clipboardWrite: GhosttyTerminalClipboardWriteFn = { _, userdata, write in
            guard let userdata, let write else { return }
            let request = write.pointee
            var reply = GhosttyClipboardWriteReply()
            reply.size = MemoryLayout<GhosttyClipboardWriteReply>.size
            reply.result = GHOSTTY_CLIPBOARD_WRITE_RESULT_UNSUPPORTED
            // Text only, to the one clipboard macOS has; clearing it (no contents) is not something a program does here.
            let contents = UnsafeBufferPointer(start: request.contents, count: request.contents_len)
            if request.location == GHOSTTY_CLIPBOARD_LOCATION_STANDARD,
               let text = contents.first(where: { $0.mime.string.hasPrefix("text/plain") }) {
                let written = TerminalEngine.from(userdata).onClipboardWrite(text.data.string)
                reply.result = written ? GHOSTTY_CLIPBOARD_WRITE_RESULT_SUCCESS : GHOSTTY_CLIPBOARD_WRITE_RESULT_DENIED
            }
            request.reply(write, &reply)
        }
        let reset: GhosttyTerminalResetFn = { _, userdata in
            guard let userdata else { return }
            TerminalEngine.from(userdata).didReset()
        }
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_WRITE_PTY, unsafeBitCast(writePty, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_SEMANTIC_PROMPT, unsafeBitCast(semanticPrompt, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_TITLE_CHANGED, unsafeBitCast(titleChanged, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_PWD_CHANGED, unsafeBitCast(pwdChanged, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_UNKNOWN_SEQUENCE, unsafeBitCast(unknown, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_RESET, unsafeBitCast(reset, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_BELL, unsafeBitCast(bell, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_DESKTOP_NOTIFICATION, unsafeBitCast(notification, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_PROGRESS_REPORT, unsafeBitCast(progress, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_PROGRAM_STATUS, unsafeBitCast(status, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_RENDER_HOLD, unsafeBitCast(renderHold, to: UnsafeRawPointer.self))
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_CLIPBOARD_WRITE, unsafeBitCast(clipboardWrite, to: UnsafeRawPointer.self))
        var unknownLimit = ShellContext.maxReportBytes
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_UNKNOWN_MAX_BYTES, &unknownLimit)
    }

    private static func from(_ userdata: UnsafeMutableRawPointer) -> TerminalEngine {
        Unmanaged<TerminalEngine>.fromOpaque(userdata).takeUnretainedValue()
    }

    private func handle(_ event: GhosttyTerminalSemanticPrompt) {
        switch event.kind {
        case GHOSTTY_SEMANTIC_PROMPT_PROMPT_START:
            // A continuation prompt (PS2) is still the same command being typed.
            guard event.prompt_kind == GHOSTTY_SEMANTIC_PROMPT_PROMPT_PRIMARY else { return }
            // Always re-anchor: after an empty Enter the next command is typed on this new prompt, not the old one.
            anchorPrompt()
            promptSinceOutputStart = true
            // A new prompt: whatever was working or waiting on the person has ended, as the status protocol says.
            if let state = signals.status?.state, state == .working || state == .blocked { signals.status = nil }
            // A primary prompt while typing is a redraw (a resize): the person is still typing.
            guard phase != .input else { return }
            phase = .prompt
        case GHOSTTY_SEMANTIC_PROMPT_INPUT_START:
            phase = .input
            inputStarts &+= 1
        case GHOSTTY_SEMANTIC_PROMPT_OUTPUT_START:
            let here = OutputStart(row: scrollbackRows + Int(cursor.y), column: Int(cursor.x))
            // A second C for the same command with nothing printed since is the command marked twice: fish 4 marks its
            // commands itself, and so does another terminal's integration a person sources. Still one block; ours
            // carries the trust. A different command is the next line of the same one (below), even if the line before
            // printed nothing (`cd`).
            let marked = event.command.string
            let sameLine = marked.isEmpty || blocks.last.map { block in
                block.command == marked || block.command.split(separator: "\n", omittingEmptySubsequences: false).last.map(String.init) == marked
            } ?? false
            if let last = blocks.indices.last, blocks[last].finishedAt == nil, lastOutputStart == here, sameLine {
                if blocks[last].command.isEmpty { blocks[last].command = event.command.string }
                if reportedCommand != nil, reportedCommand == blocks[last].command { blocks[last].isReportedByShell = true }
                reportedCommand = nil
                onEvent()
                return
            }
            // A C with no prompt since the last one is that command's next line: bash runs the lines of a command of
            // several lines one by one and draws no prompt between them. Still one block, all of its lines.
            if let last = blocks.indices.last, blocks[last].finishedAt == nil, promptSinceOutputStart == false {
                let line = event.command.string
                blocks[last].command += "\n" + line
                blocks[last].isReportedByShell = blocks[last].isReportedByShell && reportedCommand != nil && reportedCommand == line
                reportedCommand = nil
                lastOutputStart = here
                onEvent()
                return
            }
            lastOutputStart = here
            promptSinceOutputStart = false
            // A new command while the last one never reported its end (a theme dropped D, `exec`): close that one
            // here, or it would stay running and swallow every block after it.
            if let last = blocks.indices.last, blocks[last].finishedAt == nil {
                blocks[last].finishedAt = now()
                anchorEndAbovePrompt(of: last)
            }
            phase = .running
            var block = CommandBlock(id: blocks.count, command: event.command.string, startedAt: now())
            block.context = currentContext
            block.isReportedByShell = reportedCommand != nil && reportedCommand == block.command
            reportedCommand = nil
            blocks.append(block)
            anchorOutput(of: blocks.count - 1)
            // The scrollback limit drops the oldest rows as output grows; let go of their blocks' anchors.
            if blocks.count % 64 == 0 { pruneAnchors() }
        case GHOSTTY_SEMANTIC_PROMPT_COMMAND_END:
            if let last = blocks.indices.last, blocks[last].finishedAt == nil {
                blocks[last].finishedAt = now()
                blocks[last].exitCode = event.has_exit_code ? event.exit_code : nil
                anchorEnd(of: last)
            }
            phase = .prompt
        default:
            return
        }
        onEvent()
    }

    /// `6973;<token>;NAME=value` from our hooks. Only with the session's token (the hook keeps it out of the
    /// environment, so no program inherits it), and only for the variables we ask for. A variable never while a
    /// command runs (the hooks report before the prompt); the command about to run, also then: bash reports each
    /// line of a command of several lines as it starts it.
    func receiveContext(_ content: String) {
        guard let report = ShellContext.parse(content, token: contextToken) else { return }
        if report.name == ShellContext.command {
            reportedCommand = report.value.removingPercentEncoding
            return
        }
        guard phase != .running else { return }
        switch report.name {
        case "PWD":
            let folder = report.value.isEmpty ? nil : report.value
            if workingDirectory != folder {
                workingDirectory = folder
                onEvent()
            }
        default:
            break
        }
        guard shellVariables[report.name] != report.value else { return }
        shellVariables[report.name] = report.value
        onEvent()
    }

    private func readTitle() {
        var value = GhosttyString()
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_TITLE, &value)
        title = value.string
        onEvent()
    }

    private func readWorkingDirectory() {
        // Our hooks report the folder with the token; an OSC 7 then is only what some output printed.
        guard contextToken == nil else { return }
        var value = GhosttyString()
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_PWD, &value)
        workingDirectory = Self.path(fromPwd: value.string, localHost: Self.localHost)
        onEvent()
    }

    /// A full reset (`reset`, `ESC c`) cleared the screen, the scrollback and the title; the anchors of rows that
    /// are gone go too.
    /// One status record kept, the latest: a CLEAR for its id (or with no id) removes it.
    private func receiveStatus(_ report: GhosttyTerminalProgramStatus) {
        if let status = ProgramSignals.Status(report, at: now()) {
            signals.status = status
        } else if report.id.string.isEmpty || report.id.string == signals.status?.id {
            signals.status = nil
        }
        onEvent()
    }

    private func didReset() {
        title = ""
        signals.progress = nil
        signals.status = nil
        pruneAnchors()
        if contextToken == nil { readWorkingDirectory() } else { onEvent() }
    }

    /// OSC 7 sends `file://host/path` percent-encoded; OSC 9 and 1337 send a bare path. Another machine's folder
    /// (an ssh session's shell) is not one here: nil.
    static func path(fromPwd raw: String, localHost: String) -> String? {
        guard raw.isEmpty == false else { return nil }
        guard raw.hasPrefix("file://") else { return raw }
        guard let url = URL(string: raw) else { return nil }
        let host = url.host(percentEncoded: false) ?? ""
        guard host.isEmpty || host == "localhost" || host.caseInsensitiveCompare(localHost) == .orderedSame else { return nil }
        return url.path(percentEncoded: false)
    }

    /// This machine's name as a shell's `$HOST` has it.
    static let localHost: String = {
        var name = [CChar](repeating: 0, count: 256)
        return gethostname(&name, name.count) == 0 ? String(cString: name) : ""
    }()
}

private func check(_ result: GhosttyResult, _ call: String) throws {
    guard result == GHOSTTY_SUCCESS else { throw VtError(call: call, code: Int32(result.rawValue)) }
}

extension GhosttyString {
    var string: String {
        guard let ptr, len > 0 else { return "" }
        return String(decoding: UnsafeBufferPointer(start: ptr, count: len), as: UTF8.self)
    }
}

extension RGB {
    init(_ color: GhosttyColorRgb) { self.init(color.r, color.g, color.b) }
    var vt: GhosttyColorRgb { GhosttyColorRgb(r: r, g: g, b: b) }
}

extension CursorShape {
    init(_ style: GhosttyCursorStyle) {
        self = switch style {
        case GHOSTTY_CURSOR_STYLE_BAR: .bar
        case GHOSTTY_CURSOR_STYLE_UNDERLINE: .underline
        default: .block
        }
    }
}
