import AppKit
import GhosttyVt

extension TerminalEngine {
    /// The link at a viewport cell: the cell's OSC 8 hyperlink, else a URL written in that row around it.
    /// A URL wrapped onto the next row is found only on the part in this row (shortcut: one row, upgrade by joining
    /// soft-wrapped rows if wrapped links turn out common).
    public func link(atColumn column: Int, row: Int) -> URL? {
        if let uri = hyperlink(atColumn: column, row: row) { return URL(string: uri) }
        let cells = snapshot().rows
        guard cells.indices.contains(row) else { return nil }
        return Self.url(in: cells[row], atColumn: column)
    }

    /// The URI an OSC 8 hyperlink gave the cell.
    private func hyperlink(atColumn column: Int, row: Int) -> String? {
        let point = GhosttyPoint(tag: GHOSTTY_POINT_TAG_VIEWPORT,
                                 value: GhosttyPointValue(coordinate: GhosttyPointCoordinate(x: UInt16(clamping: column), y: UInt32(clamping: row))))
        var ref = GhosttyGridRef()
        guard ghostty_terminal_grid_ref(terminal, point, &ref) == GHOSTTY_SUCCESS else { return nil }
        var length = 0
        guard ghostty_grid_ref_hyperlink_uri(&ref, nil, 0, &length) == GHOSTTY_OUT_OF_SPACE, length > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: length)
        guard ghostty_grid_ref_hyperlink_uri(&ref, &bytes, bytes.count, &length) == GHOSTTY_SUCCESS else { return nil }
        return String(decoding: bytes.prefix(length), as: UTF8.self)
    }

    /// A URL the system's link detector finds in the row's text, covering `column`.
    static func url(in row: [GridCell], atColumn column: Int) -> URL? {
        // The row's text, and for each cell where its text starts in it (wide cells have an empty spacer).
        var text = ""
        var starts: [Int] = []
        for cell in row {
            starts.append((text as NSString).length)
            text += cell.width == 0 ? "" : (cell.text.isEmpty ? " " : cell.text)
        }
        guard starts.indices.contains(column),
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let offset = starts[column]
        return detector.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
            .first { NSLocationInRange(offset, $0.range) }?.url
    }

    /// The schemes a link opens with by default: anything else (a custom app scheme, `file:`) is the host's call.
    public static let openableSchemes: Set<String> = ["http", "https", "mailto"]
}
