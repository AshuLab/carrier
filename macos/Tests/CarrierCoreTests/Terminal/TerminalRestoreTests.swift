import Foundation
import Testing

@testable import CarrierCore

// What Settings › Terminal calls modified, restored and counted (docs/specs/terminal-settings-by-type.md): one rule over the value user defaults hold, for every kind of row.

private func isolated() -> (UserDefaults, () -> Void) {
    let suite = "carrier.terminal.restore.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    return (defaults, { defaults.removePersistentDomain(forName: suite) })
}

@Test func aSettingThatFollowsIsModifiedByAnyValueButNoneAndAnEmptyText() {
    // a colour, a "same as" pop-up, an inherited slider and an empty text: no default
    #expect(TerminalRestore.isModified(stored: nil, default: nil) == false)
    #expect(TerminalRestore.isModified(stored: "#ff0000", default: nil))
    #expect(TerminalRestore.isModified(stored: 14.0, default: nil))
    #expect(TerminalRestore.isModified(stored: "", default: nil) == false && TerminalRestore.isModified(stored: "  \n", default: nil) == false)
    #expect(TerminalRestore.isModified(stored: "FOO=1", default: nil))
}

@Test func theSectionButtonIsOnWhenAnyKeyOfItsRowsIsModifiedEvenAHiddenOrPaletteOne() {
    let (defaults, cleanup) = isolated()
    defer { cleanup() }
    let palette = TerminalRestore.palette
    let cursor = [TerminalRestore.row(id: "cursor-style")!, TerminalRestore.row(id: "chip-directory")!]
    #expect(TerminalRestore.anyModified(cursor, in: defaults) == false && TerminalRestore.anyModified([palette], in: defaults) == false)
    defaults.set("bar", forKey: Preference.terminalCursorStyle.name)
    defaults.set("#112233", forKey: Preference.terminalColorsPalette1.name)
    #expect(TerminalRestore.anyModified(cursor, in: defaults) && TerminalRestore.anyModified([palette], in: defaults))
    #expect(TerminalRestore.anyModified(TerminalSettingsTable.rows(of: .blocks), in: defaults) == false)
    #expect(TerminalRestore.anyModified(TerminalSettingsTable.rows(of: .cursor), in: defaults))
}

@Test func theSectionRestoresOnlyTheRowsItShowsWhileItsScreenIsHidden() {
    let (defaults, cleanup) = isolated()
    defer { cleanup() }
    let causes = terminalHiddenCauses(style: .classic, integration: true)
    // Blocks is hidden whole, so no row of it is restored (its footer's button is dimmed: nothing visible differs); Command line keeps its find bar's rows
    #expect(TerminalRestore.visibleRows(of: .blocks, hidden: causes).isEmpty)
    #expect(TerminalRestore.anyModified(TerminalRestore.visibleRows(of: .blocks, hidden: causes), in: defaults) == false)
    #expect(TerminalRestore.visibleRows(of: .commandLine, hidden: causes).allSatisfy { $0.subsection == .find })
    #expect(TerminalRestore.visibleRows(of: .commandLine, hidden: []).count == TerminalSettingsTable.rows(of: .commandLine).count)
    defaults.set(false, forKey: Preference.terminalInputAutosuggestions.name)
    defaults.set(Preference.terminalFindPadding.defaultValue + 2, forKey: Preference.terminalFindPadding.name)
    TerminalRestore.restore(TerminalRestore.visibleRows(of: .commandLine, hidden: causes), in: defaults)
    #expect(defaults.object(forKey: Preference.terminalFindPadding.name) == nil, "the find bar's row is restored")
    #expect(defaults.object(forKey: Preference.terminalInputAutosuggestions.name) != nil, "a hidden row keeps its value")
    #expect(TerminalRestore.anyModified(TerminalSettingsTable.rows(of: .commandLine), in: defaults), "the hidden row still differs")
    TerminalRestore.restore(TerminalRestore.visibleRows(of: .commandLine, hidden: []), in: defaults)
    #expect(TerminalRestore.anyModified(TerminalSettingsTable.rows(of: .commandLine), in: defaults) == false)
}

@Test func theWordsForRestoringAreSaidInBothLanguages() {
    #expect(Copy.pieceRestoreRow(title: "Cursor style", bundle: english.bundle, locale: english.locale) == "Restore Cursor style")
    #expect(Copy.pieceRestoreRow(title: "Estilo del cursor", bundle: spanish.bundle, locale: spanish.locale) == "Restaurar Estilo del cursor")
}

@Test func theGridsOneRestoreTakesAllSixteenAndAPickedSwatchIsOneThatHasAStoredColour() {
    let (defaults, cleanup) = isolated()
    defer { cleanup() }
    let palette = TerminalRestore.palette
    #expect(palette.keys.count == 16 && palette.keys == TerminalColorsSettings.paletteRows.map(\.key.name) && TerminalRestore.row(id: palette.id)?.keys == palette.keys)
    #expect(TerminalRestore.isModified(palette, in: defaults) == false)
    defaults.set("#112233", forKey: Preference.terminalColorsPalette3.name)
    defaults.set("#445566", forKey: Preference.terminalColorsPalette12.name)
    // the marker of a swatch is the rule of every row: a colour that was picked
    let marked = TerminalColorsSettings.paletteRows.indices.filter { TerminalRestore.isModified(key: TerminalColorsSettings.paletteRows[$0].key.name, in: defaults) }
    #expect(marked == [3, 12] && TerminalRestore.isModified(palette, in: defaults))
    // the card counts each key, and the section's restore and the grid's are the same thing
    #expect(TerminalRestore.anyModified(TerminalSettingsTable.rows(of: .colors), in: defaults))
    // one swatch back, by its row alone: the other stays
    TerminalRestore.restore([TerminalSettingsTable.rows.first { $0.id == "ansi-color-3" }!], in: defaults)
    #expect(defaults.object(forKey: Preference.terminalColorsPalette3.name) == nil && defaults.object(forKey: Preference.terminalColorsPalette12.name) != nil)
    TerminalRestore.restore([palette], in: defaults)
    #expect(TerminalRestore.isModified(palette, in: defaults) == false && TerminalRestore.anyModified(TerminalSettingsTable.rows(of: .colors), in: defaults) == false)
    // the grid's row is not a row of the table (the search finds each swatch by its own)
    #expect(TerminalSettingsTable.rows.contains { $0.id == palette.id } == false)
}
