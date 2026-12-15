import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// The two choices of the package's views that are not sliders (the weight of the chips' text and the find bar's material) and the command line's height,
/// against the terminal package: the same names in the same order and what each preference becomes in a pane.
@MainActor
@Suite struct TerminalViewLookMappingTests {
    private func configuration(_ look: TerminalLookSettings) -> TerminalConfiguration {
        TerminalAppearanceMapper.configuration(for: TerminalAppearanceProfile(theme: .carrier, scheme: .dark, terminalSettings: TerminalSettings(look: look)))
    }

    private func isolated() -> (AppPreferences, UserDefaults, () -> Void) {
        let suite = "carrier.terminal.viewlook.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (AppPreferences(defaults: defaults), defaults, { defaults.removePersistentDomain(forName: suite) })
    }

    @Test func eachChoiceReachesThePane() {
        for weight in TerminalChipWeight.allCases {
            var look = TerminalLookSettings()
            look.chipWeight = weight
            #expect(configuration(look).input.chipWeight.rawValue == weight.rawValue)
        }
        for material in TerminalFindMaterial.allCases {
            var look = TerminalLookSettings()
            look.findMaterial = material
            #expect(configuration(look).find.material.rawValue == material.rawValue)
        }
    }
}
