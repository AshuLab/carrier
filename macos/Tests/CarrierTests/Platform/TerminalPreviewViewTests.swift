import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// The Settings preview is drawn from the configuration the panes are given: same mapper, same preferences, same look.
@MainActor
@Suite struct TerminalPreviewViewTests {
    private func isolated() -> (AppPreferences, () -> Void) {
        let suite = "carrier.terminal.preview.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (AppPreferences(defaults: defaults), { defaults.removePersistentDomain(forName: suite) })
    }

    @Test func thePreviewsConfigurationIsAPanesForTheSamePreferences() {
        let (preferences, cleanup) = isolated()
        defer { cleanup() }
        var terminal = preferences.terminal
        terminal.look.chipWeight = .bold
        terminal.look.findMaterial = .ultraThick
        preferences.terminal = terminal
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: preferences, scheme: .dark, processEnvironment: ["SHELL": "/bin/sh"]
        )
        defer { store.teardownAll() }

        let preview = TerminalPreviewView.configuration(preferences: preferences, scheme: .dark)
        // a pane's own shell (with the hooks, so it keeps the style) is the only thing it adds
        var shell = TerminalConfiguration.Shell()
        shell.integrationDirectory = "/tmp/carrier-preview-test"
        var pane = store.paneLook(for: UUID(), shell: shell)
        #expect(pane.shell == shell)
        pane.shell = preview.shell
        #expect(pane == preview)
        #expect(preview.input.chipWeight.rawValue == "bold" && preview.find.material.rawValue == "ultraThick")
    }

    @Test func aChangedPreferenceChangesThePreview() {
        let (preferences, cleanup) = isolated()
        defer { cleanup() }
        let before = TerminalPreviewView.configuration(preferences: preferences, scheme: .dark)
        var terminal = preferences.terminal
        terminal.look.chipWeight = .bold
        preferences.terminal = terminal
        #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark) != before)
    }

    /// The Opacity row shows the person's value, or what Translucent windows gives while it is unset; the preview's pane is drawn at the same value.
    @Test func theOpacityThePreviewDrawsIsTheOneTheRowShows() {
        let (preferences, cleanup) = isolated()
        defer { cleanup() }
        for translucent in [true, false] {
            preferences.store(translucent, for: Preference.appearanceTranslucent)
            for stored in [nil, 0.4, 1.0] as [Double?] {
                preferences.store(stored, for: Preference.terminalOpacity)
                let row = TerminalWindowGroup.shownOpacity(stored, translucent: TerminalAppearanceMapper.resolveTranslucent(preferences))
                #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark).appearance.backgroundOpacity == row, "\(translucent) \(String(describing: stored))")
            }
        }
    }

    /// Every control of Colors reaches the configuration the colours scene is drawn from: each picked colour, a palette entry, bold as bright, the search tint and the search contrast.
    @Test func everyControlOfColorsChangesWhatTheColoursSceneIsDrawnFrom() {
        let (preferences, cleanup) = isolated()
        defer { cleanup() }
        let before = TerminalPreviewView.configuration(preferences: preferences, scheme: .dark)
        let changes: [(String, () -> Void)] = [
            ("foreground", { preferences.store("#33aa33", for: Preference.terminalColorsForeground) }),
            ("background", { preferences.store("#223344", for: Preference.terminalColorsBackground) }),
            ("bold", { preferences.store("#ff8800", for: Preference.terminalColorsBold) }),
            ("cursor", { preferences.store("#ff0000", for: Preference.terminalColorsCursor) }),
            ("cursor text", { preferences.store("#00ff00", for: Preference.terminalColorsCursorText) }),
            ("selection", { preferences.store("#445566", for: Preference.terminalColorsSelection) }),
            ("selection text", { preferences.store("#667788", for: Preference.terminalColorsSelectionText) }),
            ("search match", { preferences.store("#778899", for: Preference.terminalColorsSearchMatch) }),
            ("current search match", { preferences.store("#8899aa", for: Preference.terminalColorsSearchCurrent) }),
            ("palette", { preferences.store("#ff00ff", for: Preference.terminalColorsPalette3) }),
            ("bold as bright", { preferences.store(true, for: Preference.terminalColorsBoldAsBright) }),
            ("search tint", { preferences.store(1.0, for: Preference.terminalColorsSearchMatchTint) }),
            ("search contrast", { preferences.store(12.0, for: Preference.terminalColorsSearchTextContrast) }),
        ]
        for (name, change) in changes {
            change()
            #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark) != before, "\(name) does not reach the preview")
            TerminalRestore.restore(TerminalSettingsTable.rows(of: .colors), in: preferences.defaults)
            #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark) == before, "\(name) is not taken back by its restore")
        }
    }
    /// Every control of Text and Cursor reaches the configuration the scenes are drawn from, and its restore takes it back; the size is the one the row shows, which is Appearance's while it follows.
    @Test func everyControlOfTextAndCursorChangesWhatTheirScenesAreDrawnFrom() {
        let (preferences, cleanup) = isolated()
        defer { cleanup() }
        let before = TerminalPreviewView.configuration(preferences: preferences, scheme: .dark)
        let changes: [(String, () -> Void)] = [
            ("font", { preferences.store("Menlo", for: Preference.terminalFontFamily) }),
            ("size", { preferences.store(20.0, for: Preference.terminalFontSize) }),
            ("ligatures", { preferences.store(false, for: Preference.terminalFontLigatures) }),
            ("thicken", { preferences.store(true, for: Preference.terminalFontThicken) }),
            ("line height", { preferences.store(1.5, for: Preference.terminalFontLineHeight) }),
            ("faint text", { preferences.store(0.9, for: Preference.terminalFontFaintOpacity) }),
            ("underline", { preferences.store(3.0, for: Preference.terminalFontUnderlineThickness) }),
            ("strikethrough", { preferences.store(3.0, for: Preference.terminalFontStrikethroughThickness) }),
            ("fallbacks", { preferences.store("Menlo", for: Preference.terminalFontFallbacks) }),
            ("cursor style", { preferences.store(TerminalCursorStyleChoice.bar, for: Preference.terminalCursorStyle) }),
            ("cursor thickness", { preferences.store(5.0, for: Preference.terminalCursorThickness) }),
            ("unfocused stroke", { preferences.store(3.0, for: Preference.terminalCursorUnfocusedStroke) }),
            ("blink", { preferences.store(false, for: Preference.terminalCursorBlink) }),
            ("blink interval", { preferences.store(1.2, for: Preference.terminalCursorBlinkInterval) }),
        ]
        for (name, change) in changes {
            change()
            #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark) != before, "\(name) does not reach the preview")
            TerminalRestore.restore(TerminalSettingsTable.rows(of: .text) + TerminalSettingsTable.rows(of: .cursor), in: preferences.defaults)
            #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark) == before, "\(name) is not taken back by its restore")
        }
        // while the size follows Appearance, the preview draws Appearance's
        preferences.store(18.0, for: Preference.appearanceMonoSize)
        #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark) != before)
    }

    /// Every control of Blocks reaches the configuration the blocks scene is drawn from, and its restore takes it back: the switches, the colours, the five sliders of its own and the 16 of the look table.
    @Test func everyControlOfBlocksChangesWhatTheBlocksSceneIsDrawnFrom() {
        let (preferences, cleanup) = isolated()
        defer { cleanup() }
        let before = TerminalPreviewView.configuration(preferences: preferences, scheme: .dark)
        func flip(_ key: PreferenceKey<Bool>) -> () -> Void { { preferences.store(preferences.value(key) == false, for: key) } }
        var changes: [(String, () -> Void)] = [
            ("dividers", flip(Preference.terminalBlocksShowDividers)), ("duration", flip(Preference.terminalBlocksShowDuration)),
            ("succeeded bar", flip(Preference.terminalBlocksStatusBarsSucceeded)), ("failed bar", flip(Preference.terminalBlocksStatusBarsFailed)),
            ("running bar", flip(Preference.terminalBlocksStatusBarsRunning)), ("tint failures", flip(Preference.terminalBlocksTintFailures)),
            ("hover border", flip(Preference.terminalBlocksHoverBorder)), ("pinned command", flip(Preference.terminalBlocksPinCommand)),
            ("bar", flip(Preference.terminalBlocksShowBar)), ("copy command", flip(Preference.terminalBlocksActionsCopyCommand)),
            ("copy output", flip(Preference.terminalBlocksActionsCopyOutput)), ("select output", flip(Preference.terminalBlocksActionsSelectOutput)),
            ("run again", flip(Preference.terminalBlocksActionsRunAgain)),
            ("succeeded colour", { preferences.store("#123456", for: Preference.terminalBlocksColorsSucceeded) }),
            ("failed colour", { preferences.store("#654321", for: Preference.terminalBlocksColorsFailed) }),
            ("running colour", { preferences.store("#abcdef", for: Preference.terminalBlocksColorsRunning) }),
            ("hover colour", { preferences.store("#fedcba", for: Preference.terminalBlocksHoverColor) }),
            ("spacing", { preferences.store(TerminalBlocksSettings.spacingRange.upperBound, for: Preference.terminalBlocksSpacing) }),
            ("divider opacity", { preferences.store(TerminalBlocksSettings.opacityRange.upperBound, for: Preference.terminalBlocksDividerOpacity) }),
            ("bar width", { preferences.store(TerminalBlocksSettings.statusBarWidthRange.upperBound, for: Preference.terminalBlocksStatusBarWidth) }),
            ("hover margin", { preferences.store(TerminalBlocksSettings.hoverMarginRange.upperBound, for: Preference.terminalBlocksHoverMargin) }),
            ("hover radius", { preferences.store(TerminalBlocksSettings.hoverCornerRadiusRange.upperBound, for: Preference.terminalBlocksHoverCornerRadius) }),
        ]
        for row in TerminalLookSettings.rows(in: .blocks) {
            // the upper end of the range, or the lower one where that is the default
            changes.append((row.id, { preferences.store(preferences.value(row.key) == row.range.upperBound ? row.range.lowerBound : row.range.upperBound, for: row.key) }))
        }
        #expect(changes.count == 38)
        for (name, change) in changes {
            change()
            #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark) != before, "\(name) does not reach the preview")
            TerminalRestore.restore(TerminalSettingsTable.rows(of: .blocks), in: preferences.defaults)
            #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark) == before, "\(name) is not taken back by its restore")
        }
    }

    /// Every control of Command line reaches the configuration the command line scenes are drawn from, and its restore takes it back: the chips, the three switches (autosuggestions, Tab completion, Stop) and the chip weight pop-up, the
    /// history size, and the 28 sliders of the look table.
    @Test func everyControlOfTheCommandLineChangesWhatItsScenesAreDrawnFrom() {
        let (preferences, cleanup) = isolated()
        defer { cleanup() }
        let before = TerminalPreviewView.configuration(preferences: preferences, scheme: .dark)
        func flip(_ key: PreferenceKey<Bool>) -> () -> Void { { preferences.store(preferences.value(key) == false, for: key) } }
        var changes: [(String, () -> Void)] = [
            ("chips", { preferences.store(TerminalInputSettings.stored([.time, .directory]), for: Preference.terminalInputChips) }),
            ("autosuggestions", flip(Preference.terminalInputAutosuggestions)), ("tab completion", flip(Preference.terminalInputCompletions)), ("stop", flip(Preference.terminalInputShowStop)),
            ("chip weight", { preferences.store(TerminalChipWeight.bold, for: Preference.terminalInputChipWeight) }),
            ("history size", { preferences.store(5, for: Preference.terminalInputHistorySize) }),
        ]
        for group in [TerminalLookSettings.Group.commandLine, .chips, .menu] {
            for row in TerminalLookSettings.rows(in: group) {
                // the upper end of the range, or the lower one where that is the default
                changes.append((row.id, { preferences.store(preferences.value(row.key) == row.range.upperBound ? row.range.lowerBound : row.range.upperBound, for: row.key) }))
            }
        }
        #expect(changes.count == 34)
        for (name, change) in changes {
            change()
            #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark) != before, "\(name) does not reach the preview")
            TerminalRestore.restore(TerminalSettingsTable.rows(of: .commandLine), in: preferences.defaults)
            #expect(TerminalPreviewView.configuration(preferences: preferences, scheme: .dark) == before, "\(name) is not taken back by its restore")
        }
    }
}
