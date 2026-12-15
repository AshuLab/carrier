import AppKit
import SwiftUI

/// The conversation on an `NSTableView` whose row heights belong to the app: kept by row and width, measured for the rows near the view before they are drawn, and an
/// estimate (the mean of the measured ones) for the rest. When a height above the view is learned, or rows are put in front, the view's offset moves by the same amount
/// in the same pass, so nothing on screen moves.
@MainActor final class AppKitList: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let scroll = NSScrollView()
    let table = NSTableView()
    var rows: [Row] = []
    private var heights: [Int: [Int: CGFloat]] = [:]
    private var estimate: CGFloat = 100
    private var measured: [CGFloat] = []
    private let measurer = Measurer()
    private var correcting = false
    var width: CGFloat { max(table.bounds.width, scroll.contentSize.width) }
    // what the run reports
    var measures = 0
    var measureMs = 0.0
    var madeCells = 0
    var maxMeasureMs = 0.0
    var bandViewports: CGFloat = 1

    override init() {
        super.init()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("row"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.intercellSpacing = .zero
        table.selectionHighlightStyle = .none
        table.backgroundColor = .clear
        table.usesAutomaticRowHeights = false
        table.allowsColumnSelection = false
        table.dataSource = self
        table.delegate = self
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    }

    // MARK: heights

    private func key() -> Int { Int(width.rounded()) }

    private func height(of row: Row) -> CGFloat { heights[row.id]?[key()] ?? estimate }

    /// The height of a row as its view would have it at the width of the table, read from a hosting view that is only measured.
    @discardableResult private func measure(_ row: Row) -> CGFloat {
        let t = now()
        let h = measurer.height(of: row, width: width)
        heights[row.id, default: [:]][key()] = h
        measured.append(h)
        measures += 1
        let spent = now() - t
        measureMs += spent
        maxMeasureMs = max(maxMeasureMs, spent)
        return h
    }

    private func updateEstimate() {
        if measured.isEmpty == false { estimate = ceil(measured.reduce(0, +) / CGFloat(measured.count)) }
    }

    /// Measures the rows of the band around the view that have no height yet. Heights learned for rows above the first visible one move the offset by their difference.
    private func ensureBand() {
        guard correcting == false, rows.isEmpty == false else { return }
        correcting = true
        defer { correcting = false }
        let visible = table.rows(in: table.visibleRect)
        guard visible.length > 0 else { return }
        let reach = scroll.contentView.bounds.height * bandViewports
        var changed = IndexSet()
        // the view stays on its first visible row, wherever the heights above it end up
        let anchor = visible.location
        let anchorY = table.rect(ofRow: anchor).minY - scroll.contentView.bounds.origin.y
        func scan(_ indexes: some Sequence<Int>, isAbove: Bool) {
            var covered: CGFloat = 0
            for i in indexes {
                let row = rows[i]
                if heights[row.id]?[key()] == nil {
                    let was = height(of: row)
                    let h = measure(row)
                    if h != was { changed.insert(i) }
                    covered += h
                } else { covered += height(of: row) }
                if covered > reach { break }
            }
        }
        scan(stride(from: visible.location - 1, through: 0, by: -1), isAbove: true)
        scan(visible.location + visible.length..<rows.count, isAbove: false)
        if changed.isEmpty == false {
            table.noteHeightOfRows(withIndexesChanged: changed)
            keep(row: anchor, at: anchorY)
        }
    }

    /// Puts the view where `row` is `y` points from its top, whatever the rows above it measure.
    private func keep(row: Int, at y: CGFloat) {
        var origin = scroll.contentView.bounds.origin
        origin.y = table.rect(ofRow: row).minY - y
        scroll.contentView.setBoundsOrigin(origin)
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    @objc private func scrolled() { ensureBand() }

    // MARK: the list

    /// Shows `all` or only its last `window` rows, at their end: the rows that fill two views of the end are measured, the others take the estimate.
    func show(_ all: [Row], window: Int?, viewport: CGFloat) {
        rows = window.map { Array(all.suffix($0)) } ?? all
        measured = []
        var covered: CGFloat = 0
        for row in rows.reversed() {
            covered += measure(row)
            if covered > viewport * 2 { break }
        }
        updateEstimate()
        scroll.layoutSubtreeIfNeeded()
        table.reloadData()
        table.layoutSubtreeIfNeeded()
        scrollToEnd()
    }

    func scrollToEnd() {
        let target = max(0, table.frame.height - scroll.contentView.bounds.height)
        if ProcessInfo.processInfo.environment["DUMP"] != nil { print("scrollToEnd frame=\(table.frame.height) bounds=\(scroll.contentView.bounds) scrollframe=\(scroll.frame) insets=\(scroll.contentInsets)") }
        scroll.contentView.setBoundsOrigin(NSPoint(x: 0, y: target))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    /// Older rows put in front: they all take the estimate, so the offset moves by exactly their height and the view stays on the row it was on.
    func prepend(_ older: [Row]) {
        let first = table.rows(in: table.visibleRect).location
        let y = table.rect(ofRow: first).minY - scroll.contentView.bounds.origin.y
        rows.insert(contentsOf: older, at: 0)
        table.insertRows(at: IndexSet(0..<older.count), withAnimation: [])
        keep(row: first + older.count, at: y)
        ensureBand()
    }

    func rowIndex(_ id: Int) -> Int? { rows.firstIndex { $0.id == id } }

    func anchorCandidate() -> Int? {
        let v = table.rows(in: table.visibleRect)
        guard v.length > 0 else { return nil }
        return rows[min(rows.count - 1, v.location + 1)].id
    }

    func y(of id: Int) -> CGFloat? {
        guard let i = rowIndex(id) else { return nil }
        return table.rect(ofRow: i).minY - scroll.contentView.bounds.origin.y
    }

    var lastRealized: Bool { table.rows(in: table.visibleRect).upperBound == rows.count }

    /// The last row's text grew: its height is read again, and the end is kept in place.
    func rowChanged(at index: Int) {
        measure(rows[index])
        table.noteHeightOfRows(withIndexesChanged: IndexSet(integer: index))
        scrollToEnd()
    }

    // MARK: data source and delegate

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { height(of: rows[row]) }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("cell")
        let content = Column { RowView(row: rows[row]) }
        if let cell = tableView.makeView(withIdentifier: id, owner: nil) as? NSHostingView<Column<RowView>> {
            cell.rootView = content
            return cell
        }
        madeCells += 1
        let cell = NSHostingView(rootView: content)
        cell.identifier = id
        cell.sizingOptions = []
        return cell
    }
}
