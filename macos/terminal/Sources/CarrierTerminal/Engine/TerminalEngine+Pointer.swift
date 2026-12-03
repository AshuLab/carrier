import CoreGraphics
import Foundation
import GhosttyVt

/// Where the grid sits inside its view, in points.
struct GridGeometry: Equatable {
    var viewSize: CGSize
    var cellWidth: CGFloat
    var cellHeight: CGFloat
    var paddingLeft: CGFloat
    var paddingTop: CGFloat
    var cols: Int
    var rows: Int

    /// The viewport cell under `point`, clamped to the grid.
    func cell(at point: CGPoint) -> (x: UInt16, y: UInt32) {
        let x = Int(((point.x - paddingLeft) / cellWidth).rounded(.down))
        let y = Int(((point.y - paddingTop) / cellHeight).rounded(.down))
        return (UInt16(min(max(x, 0), cols - 1)), UInt32(min(max(y, 0), rows - 1)))
    }
}

/// Where a scroll-wheel movement goes.
enum WheelRoute: Equatable {
    /// Our scrollback.
    case scrollback
    /// The program asked for the mouse (vim with `mouse=a`, tmux, htop): it gets wheel events.
    case program
    /// A full-screen program without the mouse (less, man): the wheel becomes ↑/↓.
    case arrows
}

/// Wheel and trackpad movement as whole rows: `lines` times `speed` (`behavior.scrollSpeed`), with what is left over carried to the next event
/// so a slow trackpad swipe still adds up to rows.
struct WheelRows: Equatable {
    private var remainder: CGFloat = 0

    mutating func take(lines: CGFloat, speed: Double) -> Int {
        remainder += lines * CGFloat(speed)
        let whole = Int(remainder)
        remainder -= CGFloat(whole)
        return whole
    }
}

extension TerminalEngine {
    /// The library takes whole numbers for positions and sizes; scaling points keeps fractional cell widths exact.
    static let units: CGFloat = 64

    var wheelRoute: WheelRoute {
        Self.wheelRoute(mouseTracking: programReadsMouse, altScreen: isAltScreen, alternateScroll: mode(1007))
    }

    static func wheelRoute(mouseTracking: Bool, altScreen: Bool, alternateScroll: Bool) -> WheelRoute {
        if mouseTracking { return .program }
        if altScreen, alternateScroll { return .arrows }
        return .scrollback
    }

    // MARK: Mouse reporting

    /// The bytes that tell the program about a mouse event; empty when its tracking mode does not want this one.
    func mouseBytes(_ action: GhosttyMouseAction, button: GhosttyMouseButton?, mods: GhosttyMods,
                    at point: CGPoint, geometry: GridGeometry, anyButtonPressed: Bool) -> [UInt8] {
        let k = Self.units
        _ = ghostty_mouse_encoder_set_from_terminal(mouseEncoder, terminal)
        var size = GhosttyMouseEncoderSize()
        size.size = MemoryLayout<GhosttyMouseEncoderSize>.size
        size.screen_width = UInt32(geometry.viewSize.width * k)
        size.screen_height = UInt32(geometry.viewSize.height * k)
        size.cell_width = UInt32(geometry.cellWidth * k)
        size.cell_height = UInt32(geometry.cellHeight * k)
        size.padding_left = UInt32(geometry.paddingLeft * k)
        size.padding_top = UInt32(geometry.paddingTop * k)
        size.padding_right = UInt32(max(0, geometry.viewSize.width - geometry.paddingLeft - CGFloat(geometry.cols) * geometry.cellWidth) * k)
        size.padding_bottom = UInt32(max(0, geometry.viewSize.height - geometry.paddingTop - CGFloat(geometry.rows) * geometry.cellHeight) * k)
        _ = ghostty_mouse_encoder_set(mouseEncoder, GHOSTTY_MOUSE_ENCODER_OPT_SIZE, &size)
        var pressed = anyButtonPressed
        _ = ghostty_mouse_encoder_set(mouseEncoder, GHOSTTY_MOUSE_ENCODER_OPT_ANY_BUTTON_PRESSED, &pressed)

        _ = ghostty_mouse_event_set_action(mouseEvent, action)
        if let button { _ = ghostty_mouse_event_set_button(mouseEvent, button) } else { ghostty_mouse_event_clear_button(mouseEvent) }
        _ = ghostty_mouse_event_set_mods(mouseEvent, mods)
        ghostty_mouse_event_set_position(mouseEvent, GhosttyMousePosition(x: Float(point.x * k), y: Float(point.y * k)))

        var out = [UInt8](repeating: 0, count: 64)
        var written = 0
        var result = ghostty_mouse_encoder_encode(mouseEncoder, mouseEvent, &out, out.count, &written)
        if result == GHOSTTY_OUT_OF_SPACE {
            out = [UInt8](repeating: 0, count: written)
            result = ghostty_mouse_encoder_encode(mouseEncoder, mouseEvent, &out, out.count, &written)
        }
        return result == GHOSTTY_SUCCESS ? Array(out.prefix(written)) : []
    }

    // MARK: Selection

    /// The characters a double click's word ends at, for the press and for the drag that extends it.
    func setWordBoundaries(_ codepoints: [UInt32]) {
        codepoints.withUnsafeBufferPointer { buffer in
            var value = GhosttyCodepoints(ptr: buffer.baseAddress, len: buffer.count)
            for event in [pressEvent, dragEvent] {
                _ = ghostty_selection_gesture_event_set(event, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_WORD_BOUNDARY_CODEPOINTS, &value)
            }
        }
    }

    /// A press starts a selection gesture: one click places the anchor, two pick a word, three a line.
    func selectionPress(at point: CGPoint, geometry: GridGeometry, time: TimeInterval, repeatInterval: TimeInterval) {
        guard var ref = gridRef(geometry.cell(at: point)) else { return }
        let k = Self.units
        var position = GhosttySurfacePosition(x: point.x * k, y: point.y * k)
        var timeNs = UInt64(time * 1_000_000_000)
        var intervalNs = UInt64(repeatInterval * 1_000_000_000)
        var distance = Double(4 * k)
        _ = ghostty_selection_gesture_event_set(pressEvent, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF, &ref)
        _ = ghostty_selection_gesture_event_set(pressEvent, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_POSITION, &position)
        _ = ghostty_selection_gesture_event_set(pressEvent, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_TIME_NS, &timeNs)
        _ = ghostty_selection_gesture_event_set(pressEvent, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REPEAT_INTERVAL_NS, &intervalNs)
        _ = ghostty_selection_gesture_event_set(pressEvent, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REPEAT_DISTANCE, &distance)
        apply(gestureEvent: pressEvent)
    }

    func selectionDrag(to point: CGPoint, geometry: GridGeometry) {
        guard var ref = gridRef(geometry.cell(at: point)) else { return }
        let k = Self.units
        var position = GhosttySurfacePosition(x: point.x * k, y: point.y * k)
        var shape = GhosttySelectionGestureGeometry(
            columns: UInt32(geometry.cols), cell_width: UInt32(geometry.cellWidth * k),
            padding_left: UInt32(geometry.paddingLeft * k), screen_height: UInt32(geometry.viewSize.height * k)
        )
        _ = ghostty_selection_gesture_event_set(dragEvent, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF, &ref)
        _ = ghostty_selection_gesture_event_set(dragEvent, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_POSITION, &position)
        _ = ghostty_selection_gesture_event_set(dragEvent, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_GEOMETRY, &shape)
        apply(gestureEvent: dragEvent)
    }

    func selectionRelease(at point: CGPoint, geometry: GridGeometry) {
        if var ref = gridRef(geometry.cell(at: point)) {
            _ = ghostty_selection_gesture_event_set(releaseEvent, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF, &ref)
        } else {
            _ = ghostty_selection_gesture_event_set(releaseEvent, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF, nil)
        }
        _ = ghostty_selection_gesture_event(gesture, terminal, releaseEvent, nil)
    }

    public func selectAll() {
        var selection = GhosttySelection()
        guard ghostty_terminal_select_all(terminal, &selection) == GHOSTTY_SUCCESS else { return }
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_SELECTION, &selection)
    }

    public func clearSelection() {
        _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_SELECTION, nil)
    }

    public var hasSelection: Bool { currentSelection != nil }

    /// The selected text as Ghostty copies it: wrapped lines joined, trailing spaces trimmed.
    public var selectedText: String? {
        currentSelection.flatMap(text(of:))
    }

    func text(of selection: GhosttySelection) -> String? {
        var selection = selection
        var on = true
        _ = ghostty_formatter_set(formatter, GHOSTTY_FORMATTER_OPT_UNWRAP, &on)
        _ = ghostty_formatter_set(formatter, GHOSTTY_FORMATTER_OPT_TRIM, &on)
        _ = ghostty_formatter_set(formatter, GHOSTTY_FORMATTER_OPT_SELECTION, &selection)
        defer { _ = ghostty_formatter_set(formatter, GHOSTTY_FORMATTER_OPT_SELECTION, nil) }
        var pointer: UnsafeMutablePointer<UInt8>?
        var length = 0
        guard ghostty_formatter_format_alloc(formatter, nil, &pointer, &length) == GHOSTTY_SUCCESS, let pointer else { return nil }
        defer { ghostty_free(nil, pointer, length) }
        return String(decoding: UnsafeBufferPointer(start: pointer, count: length), as: UTF8.self)
    }

    private var currentSelection: GhosttySelection? {
        var selection = GhosttySelection()
        return ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_SELECTION, &selection) == GHOSTTY_SUCCESS ? selection : nil
    }

    /// A gesture that yields no selection (a plain click) clears the old one.
    private func apply(gestureEvent: GhosttySelectionGestureEvent) {
        var selection = GhosttySelection()
        if ghostty_selection_gesture_event(gesture, terminal, gestureEvent, &selection) == GHOSTTY_SUCCESS {
            _ = ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_SELECTION, &selection)
        } else {
            clearSelection()
        }
    }

    private func gridRef(_ cell: (x: UInt16, y: UInt32)) -> GhosttyGridRef? {
        let point = GhosttyPoint(tag: GHOSTTY_POINT_TAG_VIEWPORT, value: GhosttyPointValue(coordinate: GhosttyPointCoordinate(x: cell.x, y: cell.y)))
        var ref = GhosttyGridRef()
        return ghostty_terminal_grid_ref(terminal, point, &ref) == GHOSTTY_SUCCESS ? ref : nil
    }
}
