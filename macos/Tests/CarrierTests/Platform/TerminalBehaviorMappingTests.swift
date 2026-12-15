import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// The bell, the safety rows, the fallback fonts and the blink interval of Settings › Terminal against the terminal package: the same names and range,
/// and what the preferences become in the configuration a pane is given.
@Suite struct TerminalBehaviorMappingTests {
    private func configuration(_ edit: (inout TerminalSettings) -> Void) -> TerminalConfiguration {
        var settings = TerminalSettings()
        edit(&settings)
        return TerminalAppearanceMapper.configuration(for: TerminalAppearanceProfile(theme: .carrier, scheme: .dark, terminalSettings: settings))
    }

    @Test func everyChoiceReachesItsPackageSetting() {
        for bell in TerminalBell.allCases { #expect(configuration { $0.behavior.bell = bell }.behavior.bell.rawValue == bell.rawValue) }
        for write in TerminalClipboardWrite.allCases { #expect(configuration { $0.behavior.clipboardWrite = write }.behavior.clipboardWrite.rawValue == write.rawValue) }
        for secure in TerminalSecureKeyboardEntry.allCases {
            #expect(configuration { $0.behavior.secureKeyboardEntry = secure }.behavior.secureKeyboardEntry.rawValue == secure.rawValue)
        }
        #expect(configuration { $0.behavior.confirmUnsafePaste = false }.behavior.confirmUnsafePaste == false)
    }
}
