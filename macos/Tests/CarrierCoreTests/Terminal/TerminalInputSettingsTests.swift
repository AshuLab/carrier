import Foundation
import Testing
@testable import CarrierCore

/// The command line of Settings › Terminal, as the preferences keep it: the chips (a list, an empty one included), the history size and the two switches.
@Suite struct TerminalInputSettingsTests {
    private typealias Chip = TerminalContextChip
    private func scratch() -> (AppPreferences, () -> Void) {
        let suite = "carrier.terminal.input.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (AppPreferences(defaults: defaults), { defaults.removePersistentDomain(forName: suite) })
    }

    @Test func noChipAtAllIsAnEmptyListAndNotUnset() {
        let (prefs, cleanup) = scratch()
        defer { cleanup() }
        var terminal = prefs.terminal
        terminal.input.chips = []
        prefs.terminal = terminal
        #expect(prefs.terminal.input.chips.isEmpty)
        #expect(prefs.value(Preference.terminalInputChips) == "", "an empty text is saved, so it is not the default list")
        #expect(TerminalInputSettings.stored([]) == "" && TerminalInputSettings.chips(from: "").isEmpty)
        prefs.reset(.terminal)
        #expect(prefs.terminal.input.chips == Chip.defaultOrder, "Reset takes the saved list out")
    }

    @Test func thePageListsTheChipsThatShowFirstAndTheRestInTheDefaultOrder() {
        #expect(TerminalInputSettings.listed([]) == Chip.defaultOrder)
        #expect(TerminalInputSettings.listed([.time, .directory]) == [.time, .directory, .nodeVersion, .gitBranch, .gitChanges])
        #expect(Set(TerminalInputSettings.listed([.gitBranch])).count == 5)
    }

    @Test func aSwitchPutsAChipAtTheEndOrTakesItOut() {
        #expect(TerminalInputSettings.toggling(.directory, in: [.time, .directory]) == [.time])
        #expect(TerminalInputSettings.toggling(.nodeVersion, in: [.time, .directory]) == [.time, .directory, .nodeVersion])
        #expect(TerminalInputSettings.toggling(.time, in: [.time]).isEmpty)
    }
}
