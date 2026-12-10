import Foundation

/// Whether a diagram is small enough to lay out while the window waits for it. Past this some take seconds (a thousand relations, half a minute),
/// and the library only limits the edges of a flowchart.
public func isDrawableDiagram(_ source: String) -> Bool {
    source.utf8.count <= 8_000 && source.split(separator: "\n").count <= 200
}

/// How far a diagram of `size` zooms in a view with `room`, and where it opens: fitted however big it is (never past double), and never so
/// far in that drawing it takes hundreds of megabytes.
public func diagramZoom(of size: CGSize, in room: CGSize) -> (range: ClosedRange<CGFloat>, fitted: CGFloat) {
    let fit = min(room.width / size.width, room.height / size.height)
    let lowest = min(0.25, fit)
    let highest = max(lowest, min(4, 8_000 / max(size.width, size.height)))
    return (lowest...highest, min(fit, 2, highest))
}
