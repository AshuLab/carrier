import Testing

@testable import CarrierCore

/// The terminal's gallery: the app's theme as the first cell, then every theme; nil stored is the first cell.
@Suite struct TerminalThemeCellsTests {
    private func cells(app: Theme, stored: Theme?) -> TerminalThemeCells {
        terminalThemeCells(app: app, stored: stored, bundle: english.bundle, locale: english.locale)
    }

    @Test func with_no_stored_theme_the_first_cell_is_the_chosen_one() {
        #expect(cells(app: .forest, stored: nil).chosen == TerminalThemeCells.sameAsAppID)
    }

    @Test func picking_a_theme_stores_it_and_picking_the_first_cell_clears_it() {
        #expect(TerminalThemeCells.stored(picking: Theme.gruvbox.rawValue) == .gruvbox)
        #expect(TerminalThemeCells.stored(picking: TerminalThemeCells.sameAsAppID) == nil)
    }
}
