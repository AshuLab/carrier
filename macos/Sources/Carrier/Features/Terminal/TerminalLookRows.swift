import CarrierCore
import CarrierUI
import SwiftUI

/// The slider rows of a group of Settings › Terminal that tune how a pane looks (`TerminalLookSettings.rows`): each in the package's own range, with its value in its detail.
/// The words come from the copy by key and the identifiers from the table, which the search index reads too. Every change applies to the open panes at once.
struct TerminalLookRows: View {
    let group: TerminalLookSettings.Group

    var body: some View {
        ForEach(TerminalLookSettings.rows(in: group), id: \.id) { TerminalLookRow(row: $0) }
    }
}

private struct TerminalLookRow: View {
    let row: TerminalLookSettings.Row
    @AppStorage private var value: Double

    init(row: TerminalLookSettings.Row) {
        self.row = row
        _value = AppStorage(row.key)
    }

    var body: some View {
        let title = Copy.word(row.title) ?? row.title
        let detail = (Copy.word(row.detail) ?? row.detail) + " · " + row.shown(value)
        TerminalSliderRow(id: row.id, title: title, detail: detail, value: $value, range: row.range, clamp: row.clamp, spoken: row.spoken(value), step: row.step)
    }
}
