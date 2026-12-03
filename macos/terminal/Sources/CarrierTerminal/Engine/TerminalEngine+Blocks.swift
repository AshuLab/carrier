import Foundation
import GhosttyVt

/// A block's rows in the viewport. Rows can fall outside `0..<rows` when the block is partly scrolled away.
public struct BlockSpan: Equatable, Sendable {
    public let block: CommandBlock
    /// The prompt row the command was typed on.
    public var top: Int
    /// The last row of its output (the cursor's row while it runs).
    public var bottom: Int
    /// The first output row; nil when the command printed nothing.
    public internal(set) var outputTop: Int?

    public var isRunning: Bool { block.finishedAt == nil }
    public func contains(row: Int) -> Bool { (top...bottom).contains(row) }
}

/// A grid reference that follows its cell through scrolling, reflow and pruning.
final class TrackedRef {
    let handle: GhosttyTrackedGridRef

    init?(_ terminal: GhosttyTerminal, active point: GhosttyPointCoordinate) {
        var handle: GhosttyTrackedGridRef?
        let target = GhosttyPoint(tag: GHOSTTY_POINT_TAG_ACTIVE, value: GhosttyPointValue(coordinate: point))
        guard ghostty_terminal_grid_ref_track(terminal, target, &handle) == GHOSTTY_SUCCESS, let handle else { return nil }
        self.handle = handle
    }

    deinit { ghostty_tracked_grid_ref_free(handle) }

    /// Row counted from the top of the scrollback; nil once ⌘K or pruning dropped it.
    var screenRow: Int? {
        var point = GhosttyPointCoordinate()
        guard ghostty_tracked_grid_ref_point(handle, GHOSTTY_POINT_TAG_SCREEN, &point) == GHOSTTY_SUCCESS else { return nil }
        return Int(point.y)
    }

    var snapshot: GhosttyGridRef? {
        var ref = GhosttyGridRef()
        return ghostty_tracked_grid_ref_snapshot(handle, &ref) == GHOSTTY_SUCCESS ? ref : nil
    }
}

final class BlockAnchors {
    var prompt: TrackedRef?
    var output: TrackedRef?
    var end: TrackedRef?
    /// D arrived with the cursor at column 0: the output ended on the row above.
    var endsAtLineStart = false
}

extension TerminalEngine {
    var cursor: GhosttyPointCoordinate {
        var x: UInt16 = 0, y: UInt16 = 0
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_CURSOR_X, &x)
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_CURSOR_Y, &y)
        return GhosttyPointCoordinate(x: x, y: UInt32(y))
    }

    private func trackCursorRow() -> TrackedRef? {
        TrackedRef(terminal, active: GhosttyPointCoordinate(x: 0, y: cursor.y))
    }

    // MARK: Anchoring, called from the OSC 133 events

    func anchorPrompt() {
        guard isAltScreen == false else { return }
        let row = trackCursorRow()
        // A prompt on another row while the last one is still waiting: that one was left empty (Enter, no command).
        if let previous = pendingPrompt, let old = previous.screenRow, let new = row?.screenRow, old != new {
            emptyPrompts.append(previous)
            if emptyPrompts.count > FixedStyle.emptyPromptsKept { emptyPrompts.removeFirst() }
        }
        pendingPrompt = row
    }

    /// The viewport rows of prompts that ran nothing.
    func emptyPromptRows() -> Set<Int> {
        var bar = GhosttyTerminalScrollbar()
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar)
        let rows = Int(size.rows)
        return Set(emptyPrompts.compactMap { $0.screenRow.map { $0 - Int(bar.offset) } }.filter { (0..<rows).contains($0) })
    }

    /// After ⌘K the shell redraws its prompt on the top row without a new A mark.
    func anchorPromptAtTop() {
        guard isAltScreen == false else { return }
        pendingPrompt = TrackedRef(terminal, active: GhosttyPointCoordinate(x: 0, y: 0))
    }

    func anchorOutput(of id: Int) {
        guard isAltScreen == false else { return }
        let anchors = BlockAnchors()
        if let prompt = pendingPrompt, prompt.screenRow != nil {
            anchors.prompt = prompt
        } else {
            // The prompt's row was cleared away: the command was typed on the row above its output.
            anchors.prompt = TrackedRef(terminal, active: GhosttyPointCoordinate(x: 0, y: cursor.y > 0 ? cursor.y - 1 : 0))
        }
        pendingPrompt = nil
        anchors.output = trackCursorRow()
        self.anchors[id] = anchors
    }

    /// Closes a block that never got its D: it ends on the row above the prompt the next command was typed at.
    func anchorEndAbovePrompt(of id: Int) {
        guard isAltScreen == false, let anchors = anchors[id] else { return }
        guard let promptRow = pendingPrompt?.screenRow else { anchorEnd(of: id); return }
        let activeRow = promptRow - scrollbackRows - 1
        guard activeRow >= 0 else { anchorEnd(of: id); return }
        anchors.endsAtLineStart = false
        anchors.end = TrackedRef(terminal, active: GhosttyPointCoordinate(x: 0, y: UInt32(activeRow)))
    }

    func anchorEnd(of id: Int) {
        guard isAltScreen == false, let anchors = anchors[id] else { return }
        let position = cursor
        anchors.endsAtLineStart = position.x == 0
        anchors.end = trackCursorRow()
    }

    /// Drops the anchors of blocks whose rows are gone (⌘K, the scrollback limit), so they are not kept or walked again.
    func pruneAnchors() {
        anchors = anchors.filter { $0.value.prompt?.screenRow != nil }
        emptyPrompts.removeAll { $0.screenRow == nil }
        oldestAnchored = anchors.keys.min() ?? blocks.count
    }

    // MARK: Reading

    /// The blocks the viewport shows, top to bottom. None while a full-screen program owns the screen.
    public func visibleBlocks() -> [BlockSpan] {
        guard isAltScreen == false else { return [] }
        var bar = GhosttyTerminalScrollbar()
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar)
        let viewportTop = Int(bar.offset)
        let rows = Int(size.rows)
        let cursorScreenRow = scrollbackRows + Int(cursor.y)

        var spans: [BlockSpan] = []
        // Newest first, stopping at the first block wholly above the viewport, so a long history costs nothing.
        // Blocks older than the oldest anchored one were pruned: no need to walk them every frame.
        for block in blocks[min(oldestAnchored, blocks.count)...].reversed() {
            guard let anchors = anchors[block.id], let promptRow = anchors.prompt?.screenRow else { continue }
            let outputRow = anchors.output?.screenRow
            let lastRow: Int
            if block.finishedAt == nil {
                lastRow = cursorScreenRow
            } else if let endRow = anchors.end?.screenRow {
                lastRow = anchors.endsAtLineStart ? max(endRow - 1, promptRow) : endRow
            } else {
                continue
            }
            let top = promptRow - viewportTop, bottom = lastRow - viewportTop
            if bottom < 0 { break }
            guard top < rows else { continue }
            // A command that printed nothing ends on the row its output would have started.
            let outputTop = outputRow.flatMap { $0 > promptRow && $0 <= lastRow ? $0 - viewportTop : nil }
            spans.append(BlockSpan(block: block, top: top, bottom: bottom, outputTop: outputTop))
        }
        return spans.reversed()
    }

    /// The viewport row where the live prompt starts (the shell's prompt the person is typing at), nil when it is off screen.
    /// The native input hides it from here down.
    public func livePromptRow() -> Int? {
        guard isAltScreen == false else { return nil }
        var bar = GhosttyTerminalScrollbar()
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar)
        let screenRow = pendingPrompt?.screenRow ?? (scrollbackRows + Int(cursor.y))
        let row = screenRow - Int(bar.offset)
        return (0..<Int(size.rows)).contains(row) ? row : nil
    }

    /// Scrolls so the block's first row is the viewport's top row (its header then shows at the top).
    public func scroll(toTopOf block: CommandBlock) {
        guard let span = visibleBlocks().first(where: { $0.block.id == block.id }), span.top != 0 else { return }
        scroll(rows: span.top)
    }

    /// What the command printed, as Ghostty copies it.
    public func outputText(of block: CommandBlock) -> String? {
        guard let selection = outputSelection(of: block) else { return nil }
        return text(of: selection)
    }

    /// Selects the command's output, so ⌘C copies it.
    public func selectOutput(of block: CommandBlock) {
        guard var selection = outputSelection(of: block) else { return }
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_SELECTION, &selection)
    }

    private func outputSelection(of block: CommandBlock) -> GhosttySelection? {
        guard var ref = anchors[block.id]?.output?.snapshot else { return nil }
        var selection = GhosttySelection()
        return ghostty_terminal_select_output(terminal, &ref, &selection) == GHOSTTY_SUCCESS ? selection : nil
    }
}
