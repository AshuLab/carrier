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
}
