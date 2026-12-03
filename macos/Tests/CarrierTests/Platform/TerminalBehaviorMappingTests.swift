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

    @Test func theNamesTheRangeAndTheDefaultFontsArePackages() {
        #expect(TerminalBell.allCases.map(\.rawValue) == BellStyle.allCases.map(\.rawValue))
        #expect(TerminalClipboardWrite.allCases.map(\.rawValue) == ClipboardWrite.allCases.map(\.rawValue))
        #expect(TerminalSecureKeyboardEntry.allCases.map(\.rawValue) == SecureKeyboardEntry.allCases.map(\.rawValue))
        #expect(TerminalSettings.cursorBlinkIntervalRange == TerminalConfiguration.Appearance.cursorBlinkIntervalRange)
        #expect(TerminalSettings.opacityRange == TerminalConfiguration.Appearance.opacityRange)
        #expect(TerminalSettings.defaultCursorBlinkInterval == TerminalConfiguration().appearance.cursorBlinkInterval)
        #expect(TerminalFallbackFonts.defaults == TerminalConfiguration().appearance.fallbackFonts)
    }

    @Test func everyChoiceReachesItsPackageSetting() {
        for bell in TerminalBell.allCases { #expect(configuration { $0.behavior.bell = bell }.behavior.bell.rawValue == bell.rawValue) }
        for write in TerminalClipboardWrite.allCases { #expect(configuration { $0.behavior.clipboardWrite = write }.behavior.clipboardWrite.rawValue == write.rawValue) }
        for secure in TerminalSecureKeyboardEntry.allCases {
            #expect(configuration { $0.behavior.secureKeyboardEntry = secure }.behavior.secureKeyboardEntry.rawValue == secure.rawValue)
        }
        #expect(configuration { $0.behavior.confirmUnsafePaste = false }.behavior.confirmUnsafePaste == false)
    }

    @Test func theFontsReachThePaneInOrderAndNoneIsAnEmptyListNotTheDefault() {
        #expect(configuration { _ in }.appearance.fallbackFonts == TerminalConfiguration().appearance.fallbackFonts)
        #expect(configuration { $0.fallbackFonts = ["B", "A"] }.appearance.fallbackFonts == ["B", "A"])
        #expect(configuration { $0.fallbackFonts = [] }.appearance.fallbackFonts.isEmpty, "no font is an empty list for the package, not its default")
    }

    @Test func aBlinkIntervalOutsideTheRangeReachesThePaneClamped() {
        let range = TerminalConfiguration.Appearance.cursorBlinkIntervalRange
        #expect(configuration { $0.cursorBlinkInterval = 1.3 }.appearance.cursorBlinkInterval == 1.3)
        #expect(configuration { $0.cursorBlinkInterval = 99 }.appearance.cursorBlinkInterval == range.upperBound)
        #expect(configuration { $0.cursorBlinkInterval = -1 }.appearance.cursorBlinkInterval == range.lowerBound)
        #expect(configuration { $0.cursorBlinkInterval = .nan }.appearance.cursorBlinkInterval == range.lowerBound, "not finite is the lower bound, as in the package")
    }

    @Test func aStoredValueOutsideTheRangeReachesThePaneClamped() {
        let suite = "carrier.terminal.behavior.mapping.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(40.0, forKey: Preference.terminalCursorBlinkInterval.name)
        defaults.set("", forKey: Preference.terminalFontFallbacks.name)
        let preferences = AppPreferences(defaults: defaults)
        let profile = TerminalAppearanceMapper.makeProfile(theme: preferences.theme, scheme: .dark, preferences: preferences, translucent: false)
        let applied = TerminalAppearanceMapper.configuration(for: profile).appearance
        #expect(applied.cursorBlinkInterval == TerminalConfiguration.Appearance.cursorBlinkIntervalRange.upperBound && applied.fallbackFonts.isEmpty)
    }
}
