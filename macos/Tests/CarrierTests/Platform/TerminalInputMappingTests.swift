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

    @Test func everySettingReachesItsPackageSetting() {
        let applied = configuration { $0.autosuggestions = false; $0.completions = false; $0.historySize = 250 }.input
        #expect(applied.autosuggestions == false && applied.completions == false && applied.historySize == 250)
    }
}
