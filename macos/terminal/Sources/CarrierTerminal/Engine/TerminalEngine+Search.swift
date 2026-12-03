import GhosttyVt
import Foundation

/// Where a search stands: which match is selected (0 is the newest) and how many there are.
public struct SearchState: Equatable, Sendable {
    public var query: String
    /// The matches found so far: it grows while `isSearching`.
    public var total: Int
    /// nil until Enter (or ⌘G) moves to a match.
    public var selected: Int?
    /// The scrollback is still being read.
    public var isSearching = false
}

/// Find (⌘F): the screen and the whole scrollback, with Ghostty's search. Matching ignores case for ASCII letters.
/// It goes a step at a time (`stepSearch`), so a long scrollback never holds up a frame; the matches in view show first.
extension TerminalEngine {
    /// Starts a search for `query`, or ends it with an empty one. The same query again keeps the results.
    public func search(_ query: String) {
        guard query.isEmpty == false else { endSearch(); return }
        if searchHandle == nil {
            var handle: GhosttySearch?
            guard ghostty_search_new(nil, &handle, terminal) == GHOSTTY_SUCCESS, let handle else {
                NSLog("CarrierTerminal: could not start a search")
                return
            }
            searchHandle = handle
        }
        var bytes = Array(query.utf8)
        bytes.withUnsafeMutableBufferPointer { buffer in
            var needle = GhosttyString(ptr: buffer.baseAddress, len: buffer.count)
            _ = ghostty_search_set(searchHandle, GHOSTTY_SEARCH_OPT_NEEDLE, &needle)
        }
        _ = stepSearch(for: 0)
    }

    public func endSearch() {
        guard let handle = searchHandle else { return }
        ghostty_search_free(handle)
        searchHandle = nil
        searchState = nil
    }

    /// Moves to the next older match (Enter, ⌘G), scrolling it into view; after the oldest it wraps to the newest.
    public func selectNextMatch() {
        guard let searchHandle else { return }
        _ = ghostty_search_select_next(searchHandle)
        readSearchState()
    }

    /// Moves to the next newer match (⇧Enter, ⇧⌘G).
    public func selectPreviousMatch() {
        guard let searchHandle else { return }
        _ = ghostty_search_select_prev(searchHandle)
        readSearchState()
    }

    /// Reads the terminal and searches what it gave, for about `budget` seconds: true while there is more to read.
    /// 0 reads once (the screen and the matches in view) and searches nothing more. Also what catches the search up
    /// with what was printed since.
    public func stepSearch(for budget: TimeInterval) -> Bool {
        guard let searchHandle else { return false }
        let deadline = Date().addingTimeInterval(budget)
        var status = GHOSTTY_SEARCH_STATUS_FEED_REQUIRED
        repeat {
            if status == GHOSTTY_SEARCH_STATUS_FEED_REQUIRED { _ = ghostty_search_feed(searchHandle) }
            _ = ghostty_search_tick(searchHandle, &status)
        } while status != GHOSTTY_SEARCH_STATUS_COMPLETE && Date() < deadline
        readSearchState(searching: status != GHOSTTY_SEARCH_STATUS_COMPLETE)
        return status != GHOSTTY_SEARCH_STATUS_COMPLETE
    }

    /// Before a frame while a search is open: the matches in view as the screen is now.
    func refreshSearchView() {
        guard let searchHandle else { return }
        _ = ghostty_search_feed(searchHandle)
        readSearchState()
    }

    private func readSearchState(searching: Bool? = nil) {
        guard let searchHandle else { return }
        var needle = GhosttyString()
        _ = ghostty_search_get(searchHandle, GHOSTTY_SEARCH_DATA_NEEDLE, &needle)
        var total = 0
        _ = ghostty_search_get(searchHandle, GHOSTTY_SEARCH_DATA_TOTAL_MATCHES, &total)
        var selected = 0
        let hasSelected = ghostty_search_get(searchHandle, GHOSTTY_SEARCH_DATA_SELECTED_INDEX, &selected) == GHOSTTY_SUCCESS
        let state = SearchState(query: needle.string, total: total, selected: hasSelected ? selected : nil,
                                isSearching: searching ?? searchState?.isSearching ?? false)
        if searchState != state { searchState = state }
    }

    /// The matches in view, per viewport row: every match, and the selected one apart.
    func searchHighlights(rows: Int, cols: Int) -> (matches: [[ClosedRange<Int>]], current: [[ClosedRange<Int>]]) {
        var matches = [[ClosedRange<Int>]](repeating: [], count: rows)
        var current = matches
        guard let searchHandle, rows > 0, cols > 0 else { return ([], []) }
        var buffer = GhosttySelectionBuffer(ptr: nil, cap: 0, len: 0)
        _ = ghostty_search_get(searchHandle, GHOSTTY_SEARCH_DATA_VIEWPORT_MATCHES, &buffer)
        var found = [GhosttySelection](repeating: GhosttySelection(), count: buffer.len)
        if buffer.len > 0 {
            found.withUnsafeMutableBufferPointer { storage in
                buffer = GhosttySelectionBuffer(ptr: storage.baseAddress, cap: storage.count, len: 0)
                if ghostty_search_get(searchHandle, GHOSTTY_SEARCH_DATA_VIEWPORT_MATCHES, &buffer) != GHOSTTY_SUCCESS { buffer.len = 0 }
            }
        }
        for match in found.prefix(buffer.len) { add(match, to: &matches, rows: rows, cols: cols) }
        var selected = GhosttySelection()
        if ghostty_search_get(searchHandle, GHOSTTY_SEARCH_DATA_SELECTED_MATCH, &selected) == GHOSTTY_SUCCESS {
            add(selected, to: &current, rows: rows, cols: cols)
        }
        return (matches, current)
    }

    /// A match in viewport rows: it may wrap onto the rows below its first; the parts off screen are dropped.
    private func add(_ match: GhosttySelection, to rowsOut: inout [[ClosedRange<Int>]], rows: Int, cols: Int) {
        var start = match.start, end = match.end
        var from = GhosttyPointCoordinate(), to = GhosttyPointCoordinate()
        // A screen row number for each end: a viewport one fails for an end above or below the view.
        guard ghostty_terminal_point_from_grid_ref(terminal, &start, GHOSTTY_POINT_TAG_SCREEN, &from) == GHOSTTY_SUCCESS,
              ghostty_terminal_point_from_grid_ref(terminal, &end, GHOSTTY_POINT_TAG_SCREEN, &to) == GHOSTTY_SUCCESS else { return }
        let top = viewportTopScreenRow
        let first = Int(from.y) - top, last = Int(to.y) - top
        let lower = max(first, 0), upper = min(last, rows - 1)
        guard lower <= upper else { return }
        for row in lower...upper {
            let left = row == first ? Int(from.x) : 0
            let right = row == last ? Int(to.x) : cols - 1
            if left <= right { rowsOut[row].append(left...right) }
        }
    }

    /// The screen row shown on the viewport's first row.
    private var viewportTopScreenRow: Int {
        var bar = GhosttyTerminalScrollbar()
        _ = ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar)
        return Int(bar.offset)
    }
}
