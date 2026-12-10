import Foundation

/// What MermaidKit 2.12.1 traps on. A trap cannot be caught: it would take the app down, again at each opening of the conversation that holds it.
/// Look at these again when the library is bumped.
private let crashers = [
    // `autonumber` with a number so large that counting from it overflows
    #"autonumber[^\n]*\d{10}"#,
    // any pipe in the id of a `subgraph` (splits `"\(node)|\(bottom)"` on `|` and force-unwraps `frames[node]!`; inside `[...]` or spaced titles it is fine)
    #"(?m)(^|;)[ \t]*subgraph\b(?:[ \t]+[^ \t\n;\["]*\||[ \t]+"[^ \t\n;]*\||[^\n;\[]*\|[^\n;\[]*\[)"#,
    // an edge of an architecture diagram with nothing but a colon at one end
    #"(?m)(^[\s<>]*:+[ <>]*--|--[ <>]*:+[\s<>]*$)"#,
]

/// Whether a diagram can be drawn without harm: none of what crashes the library, and small enough to lay out while the window waits for it
/// (past this some take seconds, a thousand relations half a minute, and the library only limits the edges of a flowchart).
public func isDrawableDiagram(_ source: String) -> Bool {
    source.utf8.count <= 8_000 && source.split(separator: "\n").count <= 200
        && crashers.allSatisfy { source.range(of: $0, options: .regularExpression) == nil }
}

/// How far a diagram of `size` zooms in a view with `room`, and where it opens: fitted however big it is (never past double), and never so
/// far in that drawing it takes hundreds of megabytes.
public func diagramZoom(of size: CGSize, in room: CGSize) -> (range: ClosedRange<CGFloat>, fitted: CGFloat) {
    guard size.width > 0, size.height > 0, room.width > 0, room.height > 0 else { return (0.25...4, 1) }
    let fit = min(room.width / size.width, room.height / size.height)
    let lowest = min(0.25, fit)
    let highest = max(lowest, min(4, 8_000 / max(size.width, size.height)))
    return (lowest...highest, min(fit, 2, highest))
}
