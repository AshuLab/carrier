import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// The two choices of the package's views that are not sliders (the weight of the chips' text and the find bar's material) and the command line's height,
/// against the terminal package: the same names in the same order, what each preference becomes in a pane, and the session message box that reads the same height.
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

    @Test func theNamesOfTheTwoChoicesAreThePackagesInItsOrder() {
        #expect(TerminalChipWeight.allCases.map(\.rawValue) == ChipWeight.allCases.map(\.rawValue))
        #expect(TerminalFindMaterial.allCases.map(\.rawValue) == FindMaterial.allCases.map(\.rawValue))
        #expect(TerminalLookSettings().chipWeight.rawValue == TerminalConfiguration().input.chipWeight.rawValue)
        #expect(TerminalLookSettings().findMaterial.rawValue == TerminalConfiguration().find.material.rawValue)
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

    @Test func theChoicesAreStoredUnderTheirOwnKeysAndTheDefaultStoresNothing() {
        let (preferences, defaults, cleanup) = isolated()
        defer { cleanup() }
        #expect(preferences.terminal.look.chipWeight == .regular && preferences.terminal.look.findMaterial == .regular)
        var terminal = preferences.terminal
        terminal.look.chipWeight = .bold
        terminal.look.findMaterial = .ultraThick
        preferences.terminal = terminal
        #expect(defaults.string(forKey: "terminal.input.chipWeight") == "bold" && defaults.string(forKey: "terminal.find.material") == "ultraThick")
        #expect(preferences.terminal.look.chipWeight == .bold && preferences.terminal.look.findMaterial == .ultraThick)
        #expect(Set(Preference.resetNames[.terminal] ?? []).isSuperset(of: ["terminal.input.chipWeight", "terminal.find.material"]), "Reset clears them")
    }

    @Test func aChoiceReachesAnOpenPaneAtOnce() throws {
        let (preferences, _, cleanup) = isolated()
        defer { cleanup() }
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: preferences, scheme: .dark, processEnvironment: ["SHELL": "/bin/sh"]
        )
        defer { store.teardownAll() }
        let session = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId))
        #expect(session.configuration.input.chipWeight == .regular && session.configuration.find.material == .regular)
        var terminal = preferences.terminal
        terminal.look.chipWeight = .semibold
        terminal.look.findMaterial = .thin
        terminal.look.editorMaxLines = 12
        preferences.terminal = terminal
        store.syncAppearance(preferences: preferences, scheme: .dark)
        #expect(session.configuration.input.chipWeight == .semibold && session.configuration.find.material == .thin)
        #expect(session.configuration.input.editorMaxLines == 12)
    }

    @Test func theCommandLinesHeightIsOneNumberForTheTerminalAndTheMessageBox() {
        #expect(TerminalLookSettings.editorLines(TerminalLookSettings().editorMaxLines) == TerminalConfiguration().input.editorMaxLines)
        #expect(TerminalLookSettings.editorLines(99) == TerminalConfiguration.Input.editorMaxLinesRange.upperBound)
        #expect(TerminalLookSettings.editorLines(0) == TerminalConfiguration.Input.editorMaxLinesRange.lowerBound)
        #expect(TerminalLookSettings.editorLines(.nan) == TerminalConfiguration.Input.editorMaxLinesRange.lowerBound)
        #expect(TerminalLookSettings.editorLines(7.6) == 8, "whole")
        #expect(CommandTextView(text: .constant(""), cursor: .constant(0), focus: .constant(false), placeholder: "", minLines: 3, commands: [], onKey: { _ in false }).maxLines == 8,
                "a box with no height of its own has the package's default")
    }
}
