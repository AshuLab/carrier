import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// Settings › Terminal › Command line against the terminal package: the same chips and range, and what the preferences become in the configuration a pane is given.
@Suite struct TerminalInputMappingTests {
    private func configuration(_ edit: (inout TerminalInputSettings) -> Void) -> TerminalConfiguration {
        var input = TerminalInputSettings()
        edit(&input)
        let profile = TerminalAppearanceProfile(theme: .carrier, scheme: .dark, terminalSettings: TerminalSettings(input: input))
        return TerminalAppearanceMapper.configuration(for: profile)
    }

    @Test func theChipsAndTheRangeAreThePackages() {
        #expect(TerminalContextChip.allCases.map(\.rawValue) == ContextChip.allCases.map(\.rawValue))
        #expect(TerminalContextChip.defaultOrder.map(\.rawValue) == ContextChip.defaultOrder.map(\.rawValue))
        #expect(TerminalInputSettings.historySizeRange == TerminalConfiguration.Input.historySizeRange)
        #expect(TerminalInputSettings.defaultHistorySize == TerminalConfiguration.Input().historySize)
    }

    @Test func theDefaultTheNoneAndAReorderedSubsetReachThePane() {
        #expect(configuration { _ in }.input.chips == ContextChip.defaultOrder)
        #expect(configuration { $0.chips = [] }.input.chips.isEmpty, "no chip is an empty list for the package, not its default")
        #expect(configuration { $0.chips = [.time, .gitBranch, .nodeVersion] }.input.chips == [.time, .gitBranch, .nodeVersion])
    }

    @Test func aHistorySizeOutsideTheRangeReachesThePaneClamped() {
        #expect(configuration { $0.historySize = 0 }.input.historySize == 0)
        #expect(configuration { $0.historySize = 7 }.input.historySize == 7)
        // what a stored value says is clamped on its way in, and the mapper clamps again whatever it is given
        #expect(configuration { $0.historySize = 9_999_999 }.input.historySize == TerminalConfiguration.Input.historySizeRange.upperBound)
        var raw = TerminalInputSettings()
        raw.historySize = -40
        #expect(TerminalAppearanceMapper.input(raw).historySize == TerminalConfiguration.Input.historySizeRange.lowerBound)
        raw.historySize = Int.max
        #expect(TerminalAppearanceMapper.input(raw).historySize == TerminalConfiguration.Input.historySizeRange.upperBound)
    }

    @Test func aStoredValueOutsideTheRangeReachesThePaneClamped() {
        let suite = "carrier.terminal.input.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(5_000_000, forKey: Preference.terminalInputHistorySize.name)
        defaults.set("directory,time", forKey: Preference.terminalInputChips.name)
        let preferences = AppPreferences(defaults: defaults)
        let profile = TerminalAppearanceMapper.makeProfile(theme: preferences.theme, scheme: .dark, preferences: preferences, translucent: false)
        let applied = TerminalAppearanceMapper.configuration(for: profile).input
        #expect(applied.historySize == TerminalConfiguration.Input.historySizeRange.upperBound && applied.chips == [.directory, .time])
    }

    @Test func everySettingReachesItsPackageSetting() {
        let applied = configuration { $0.autosuggestions = false; $0.completions = false; $0.historySize = 250 }.input
        #expect(applied.autosuggestions == false && applied.completions == false && applied.historySize == 250)
    }

    @Test func theStopButtonIsOnUnlessThePersonTurnsItOff() {
        #expect(configuration { _ in }.input.showStop)
        #expect(configuration { $0.showStop = false }.input.showStop == false)
    }
}
