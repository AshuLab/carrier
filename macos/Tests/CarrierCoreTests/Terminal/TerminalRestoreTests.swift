import Foundation
import Testing

@testable import CarrierCore

// What Settings › Terminal calls modified, restored and counted (docs/specs/terminal-settings-by-type.md): one rule over the value user defaults hold, for every kind of row.

private func isolated() -> (UserDefaults, () -> Void) {
    let suite = "carrier.terminal.restore.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    return (defaults, { defaults.removePersistentDomain(forName: suite) })
}

@Test func aValueEqualToTheDefaultOrNoValueAtAllIsNotModified() {
    // a switch, a slider (rounded to its step, so equal to a billionth), a choice, a text and an ordered list
    #expect(TerminalRestore.isModified(stored: nil, default: true) == false)
    #expect(TerminalRestore.isModified(stored: true, default: true) == false && TerminalRestore.isModified(stored: false, default: true))
    #expect(TerminalRestore.isModified(stored: 0.5700000000000001, default: 0.57) == false && TerminalRestore.isModified(stored: 0.6, default: 0.57))
    #expect(TerminalRestore.isModified(stored: 6, default: 6.0) == false)
    #expect(TerminalRestore.isModified(stored: "carrier", default: "carrier") == false && TerminalRestore.isModified(stored: "classic", default: "carrier"))
    #expect(TerminalRestore.isModified(stored: "a,b", default: "a,b") == false)
    #expect(TerminalRestore.isModified(stored: "b,a", default: "a,b"), "an ordered list is its order")
    #expect(TerminalRestore.isModified(stored: "", default: "a,b"), "a list the person emptied is not the default one")
}

@Test func aSettingThatFollowsIsModifiedByAnyValueButNoneAndAnEmptyText() {
    // a colour, a "same as" pop-up, an inherited slider and an empty text: no default
    #expect(TerminalRestore.isModified(stored: nil, default: nil) == false)
    #expect(TerminalRestore.isModified(stored: "#ff0000", default: nil))
    #expect(TerminalRestore.isModified(stored: 14.0, default: nil))
    #expect(TerminalRestore.isModified(stored: "", default: nil) == false && TerminalRestore.isModified(stored: "  \n", default: nil) == false)
    #expect(TerminalRestore.isModified(stored: "FOO=1", default: nil))
}

@Test func aRowIsModifiedWhenAnyKeyItEditsIs() {
    let (defaults, cleanup) = isolated()
    defer { cleanup() }
    let blink = TerminalRestore.row(id: "blink-cursor")!
    let chip = TerminalRestore.row(id: "chip-directory")!
    #expect(TerminalRestore.isModified(blink, in: defaults) == false)
    defaults.set(Preference.terminalCursorBlink.defaultValue == false, forKey: Preference.terminalCursorBlink.name)
    #expect(TerminalRestore.isModified(blink, in: defaults))
    #expect(TerminalRestore.isModified(chip, in: defaults) == false, "a row that only lists has no key")
    #expect(TerminalRestore.row(id: "no-such-row") == nil)
}

@Test func theDefaultsComeFromTheSchemaAndAFollowingSettingHasNone() {
    #expect(Preference.defaultValues[Preference.terminalStyle.name] as? String == "carrier")
    #expect(Preference.defaultValues[Preference.terminalCursorBlinkInterval.name] as? Double == Preference.terminalCursorBlinkInterval.defaultValue)
    #expect(Preference.defaultValues[Preference.terminalFontFallbacks.name] as? String == Preference.terminalFontFallbacks.defaultValue)
    for follows in [Preference.terminalOpacity.name, Preference.terminalFontSize.name, Preference.terminalColorsForeground.name, Preference.terminalColorsPalette15.name] {
        #expect(Preference.defaultValues[follows] == nil, "\(follows) follows something, so its default is no stored value")
    }
}

@Test func theCountOfATableIsTheModifiedKeysEvenTheHiddenOnesAndEachPaletteKey() {
    let (defaults, cleanup) = isolated()
    defer { cleanup() }
    let fixture = [
        TerminalSettingsRow(subsection: .cursorShape, id: "cursor-style", keys: [Preference.terminalCursorStyle.name]),
        TerminalSettingsRow(subsection: .blinking, id: "blink-cursor", keys: [Preference.terminalCursorBlink.name]),
        TerminalSettingsRow(subsection: .ansiColors, id: "palette-0", keys: [Preference.terminalColorsPalette0.name]),
        TerminalSettingsRow(subsection: .ansiColors, id: "palette-1", keys: [Preference.terminalColorsPalette1.name]),
        TerminalSettingsRow(subsection: .commandContent, id: "chip-time", keys: []),
    ]
    #expect(TerminalRestore.count(of: fixture, in: defaults) == 0)
    defaults.set("bar", forKey: Preference.terminalCursorStyle.name)
    defaults.set(!Preference.terminalCursorBlink.defaultValue, forKey: Preference.terminalCursorBlink.name)
    defaults.set("#112233", forKey: Preference.terminalColorsPalette0.name)
    defaults.set("#445566", forKey: Preference.terminalColorsPalette1.name)
    #expect(TerminalRestore.count(of: fixture, in: defaults) == 4)
    #expect(TerminalRestore.count(of: .cursor, in: defaults) == 2 && TerminalRestore.count(of: .colors, in: defaults) == 2)
    #expect(TerminalRestore.count(of: .blocks, in: defaults) == 0)
}

@Test func restoringTakesTheStoredValueOutAndOnlyOfTheRowsGiven() {
    let (defaults, cleanup) = isolated()
    defer { cleanup() }
    defaults.set("bar", forKey: Preference.terminalCursorStyle.name)
    defaults.set(18.0, forKey: Preference.terminalFontSize.name)
    TerminalRestore.restore([TerminalRestore.row(id: "cursor-style")!], in: defaults)
    #expect(defaults.object(forKey: Preference.terminalCursorStyle.name) == nil && defaults.object(forKey: Preference.terminalFontSize.name) != nil)
    #expect(AppPreferences(defaults: defaults).value(Preference.terminalCursorStyle) == Preference.terminalCursorStyle.defaultValue)
}

@Test func theSectionRestoresOnlyTheRowsItShowsWhileItsScreenIsHidden() {
    let (defaults, cleanup) = isolated()
    defer { cleanup() }
    let causes = terminalHiddenCauses(style: .classic, integration: true)
    // Blocks is hidden whole, so no row of it is restored (its footer's button is dimmed: nothing visible differs); Command line keeps its find bar's rows
    #expect(TerminalRestore.visibleRows(of: .blocks, hidden: causes).isEmpty)
    #expect(TerminalRestore.count(of: TerminalRestore.visibleRows(of: .blocks, hidden: causes), in: defaults) == 0)
    #expect(TerminalRestore.visibleRows(of: .commandLine, hidden: causes).allSatisfy { $0.subsection == .find })
    #expect(TerminalRestore.visibleRows(of: .commandLine, hidden: []).count == TerminalSettingsTable.rows(of: .commandLine).count)
    defaults.set(false, forKey: Preference.terminalInputAutosuggestions.name)
    defaults.set(Preference.terminalFindPadding.defaultValue + 2, forKey: Preference.terminalFindPadding.name)
    TerminalRestore.restore(TerminalRestore.visibleRows(of: .commandLine, hidden: causes), in: defaults)
    #expect(defaults.object(forKey: Preference.terminalFindPadding.name) == nil, "the find bar's row is restored")
    #expect(defaults.object(forKey: Preference.terminalInputAutosuggestions.name) != nil, "a hidden row keeps its value")
    #expect(TerminalRestore.count(of: .commandLine, in: defaults) == 1)
    TerminalRestore.restore(TerminalRestore.visibleRows(of: .commandLine, hidden: []), in: defaults)
    #expect(TerminalRestore.count(of: .commandLine, in: defaults) == 0)
}

@Test func theCardsWordsForRestoringAndForTheCountAreSaidInBothLanguages() {
    #expect(Copy.pieceRestoreSection(bundle: english.bundle, locale: english.locale) == "Restore section")
    #expect(Copy.pieceRestoreSectionDetail(bundle: english.bundle, locale: english.locale) == "Puts every setting of this section back to its default.")
    #expect(Copy.pieceRestoreRow(title: "Cursor style", bundle: english.bundle, locale: english.locale) == "Restore Cursor style")
    #expect(Copy.pieceChanges(count: 1, bundle: english.bundle, locale: english.locale) == "1 change")
    #expect(Copy.pieceChanges(count: 3, bundle: english.bundle, locale: english.locale) == "3 changes")
    #expect(Copy.pieceRestoreSection(bundle: spanish.bundle, locale: spanish.locale) == "Restaurar sección")
    #expect(Copy.pieceRestoreSectionDetail(bundle: spanish.bundle, locale: spanish.locale) == "Devuelve todos los ajustes de esta sección a su valor por defecto.")
    #expect(Copy.pieceRestoreRow(title: "Estilo del cursor", bundle: spanish.bundle, locale: spanish.locale) == "Restaurar Estilo del cursor")
    #expect(Copy.pieceChanges(count: 1, bundle: spanish.bundle, locale: spanish.locale) == "1 cambio")
    #expect(Copy.pieceChanges(count: 3, bundle: spanish.bundle, locale: spanish.locale) == "3 cambios")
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
    #expect(TerminalRestore.count(of: .colors, in: defaults) == 2)
    // one swatch back, by its row alone: the other stays
    TerminalRestore.restore([TerminalSettingsTable.rows.first { $0.id == "ansi-color-3" }!], in: defaults)
    #expect(defaults.object(forKey: Preference.terminalColorsPalette3.name) == nil && defaults.object(forKey: Preference.terminalColorsPalette12.name) != nil)
    TerminalRestore.restore([palette], in: defaults)
    #expect(TerminalRestore.isModified(palette, in: defaults) == false && TerminalRestore.count(of: .colors, in: defaults) == 0)
    // the grid's row is not a row of the table (the search finds each swatch by its own)
    #expect(TerminalSettingsTable.rows.contains { $0.id == palette.id } == false)
}
