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

    @Test func theDefaultIsTheFiveChipsInTheirOrder() {
        let (prefs, cleanup) = scratch()
        defer { cleanup() }
        #expect(prefs.terminal.input.chips == [.nodeVersion, .directory, .gitBranch, .gitChanges, .time])
        #expect(prefs.terminal.input == TerminalInputSettings())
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

    @Test func aReorderedSubsetKeepsItsOrderThroughTheStoredText() {
        let (prefs, cleanup) = scratch()
        defer { cleanup() }
        var terminal = prefs.terminal
        terminal.input.chips = [.time, .directory]
        prefs.terminal = terminal
        #expect(prefs.value(Preference.terminalInputChips) == "time,directory")
        #expect(prefs.terminal.input.chips == [.time, .directory])
    }

    @Test func aStoredTextWithNamesThisBuildDoesNotKnowOrRepeatsIsReadAsThePackageReadsIt() {
        #expect(TerminalInputSettings.chips(from: "git,time,directory,time,,nodeVersion") == [.time, .directory, .nodeVersion])
        #expect(TerminalInputSettings.cleaned([.time, .time, .directory]) == [.time, .directory])
    }

    @Test func theHistorySizeIsKeptInsideTheRangeAndZeroTurnsItOff() {
        #expect(TerminalInputSettings.historySizeRange == 0...100_000)
        #expect(TerminalInputSettings.clampHistorySize(-5) == 0 && TerminalInputSettings.clampHistorySize(0) == 0)
        #expect(TerminalInputSettings.clampHistorySize(100_001) == 100_000 && TerminalInputSettings.clampHistorySize(Int.max) == 100_000)
        #expect(TerminalInputSettings.clampHistorySize(Int.min) == 0)
        #expect(TerminalInputSettings(historySize: 999_999).historySize == 100_000)
    }

    @Test func aStoredHistorySizeOutsideTheRangeIsReadClamped() {
        let (prefs, cleanup) = scratch()
        defer { cleanup() }
        prefs.store(500_000, for: Preference.terminalInputHistorySize)
        #expect(prefs.terminal.input.historySize == 100_000)
        prefs.store(-3, for: Preference.terminalInputHistorySize)
        #expect(prefs.terminal.input.historySize == 0)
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

    @Test func anArrowMovesAChipByOnePlaceAmongTheOnesThatShow() {
        let shown: [Chip] = [.nodeVersion, .directory, .time]
        #expect(TerminalInputSettings.moving(.time, by: -1, in: shown) == [.nodeVersion, .time, .directory])
        #expect(TerminalInputSettings.moving(.nodeVersion, by: 1, in: shown) == [.directory, .nodeVersion, .time])
        #expect(TerminalInputSettings.moving(.nodeVersion, by: -1, in: shown) == shown, "the first does not go up")
        #expect(TerminalInputSettings.moving(.time, by: 1, in: shown) == shown, "the last does not go down")
        #expect(TerminalInputSettings.moving(.gitBranch, by: 1, in: shown) == shown, "a chip that is off does not move")
    }
}
