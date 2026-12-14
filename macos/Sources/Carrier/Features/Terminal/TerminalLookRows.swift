import CarrierCore
import CarrierUI
import SwiftUI

/// The slider rows of Settings › Terminal that tune how a pane looks (`TerminalLookSettings.rows`): each in the package's own range, with its value in its detail. A subsection that
/// folds some of them (`init(subsection:fine:)`) draws the ones the table says are fine or everyday (`TerminalSettingsTable`), so the screen and the search cannot disagree.
/// The words come from the copy by key. `first` is for a subsection these rows open. `touched` is told the row's
/// identifier when it is changed or gets the focus, for the preview's simulations. Every change applies to the open panes at once.
struct TerminalLookRows: View {
    private let rows: [TerminalLookSettings.Row]
    private let first: Bool
    private let touched: (String) -> Void
    private let off: (String) -> String?

    /// `off` says, by the row's identifier, why that number does nothing as things are (`TerminalSliderRow.off`).
    init(
        subsection: TerminalSubsection, fine: Bool = false, first: Bool = false, off: @escaping (String) -> String? = { _ in nil },
        touched: @escaping (String) -> Void = { _ in }
    ) {
        self.off = off
        let ids = TerminalSettingsTable.rows.filter { $0.subsection == subsection && $0.fine == fine }.map(\.id)
        (rows, self.first, self.touched) = (ids.compactMap { id in TerminalLookSettings.rows.first { $0.id == id } }, first, touched)
    }

    var body: some View {
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in TerminalLookRow(row: row, first: first && index == 0, off: off(row.id), touched: touched) }
    }
}

private struct TerminalLookRow: View {
    let row: TerminalLookSettings.Row
    let first: Bool
    let off: String?
    let touched: (String) -> Void
    @AppStorage private var value: Double

    init(row: TerminalLookSettings.Row, first: Bool, off: String?, touched: @escaping (String) -> Void) {
        (self.row, self.first, self.off, self.touched) = (row, first, off, touched)
        _value = AppStorage(row.key)
    }

    var body: some View {
        let title = Copy.word(row.title) ?? row.title
        let detail = Copy.word(row.detail) ?? row.detail
        TerminalSliderRow(
            id: row.id, title: title, detail: detail, value: $value, range: row.range, clamp: row.clamp, spoken: row.spoken(value), shown: row.shown(value), step: row.step, first: first,
            off: off, touched: { touched(row.id) })
    }
}
