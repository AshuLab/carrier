import Foundation
import Testing
@testable import CarrierCore

/// The bell, the safety rows, the fallback fonts and the blink interval of Settings › Terminal, as the preferences keep them.
@Suite struct TerminalBehaviorSettingsTests {
    private func scratch() -> (AppPreferences, () -> Void) {
        let suite = "carrier.terminal.behavior.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (AppPreferences(defaults: defaults), { defaults.removePersistentDomain(forName: suite) })
    }

    @Test func theDefaultsAreTheOnesTheRowsStartWith() {
        let (prefs, cleanup) = scratch()
        defer { cleanup() }
        #expect(prefs.terminal.behavior == TerminalBehaviorSettings())
        #expect(prefs.terminal.fallbackFonts == TerminalFallbackFonts.defaults && prefs.terminal.cursorBlinkInterval == 0.6)
    }

    @Test func eachRowIsStoredAndResetTakesItOut() {
        let (prefs, cleanup) = scratch()
        defer { cleanup() }
        var terminal = prefs.terminal
        terminal.behavior = TerminalBehaviorSettings(bell: .visual, confirmUnsafePaste: false, clipboardWrite: .ask, secureKeyboardEntry: .always)
        prefs.terminal = terminal
        #expect(prefs.terminal.behavior == terminal.behavior)
        prefs.reset(.terminal)
        #expect(prefs.terminal.behavior == TerminalBehaviorSettings())
    }

    @Test func noFallbackFontIsAnEmptyListAndNotUnset() {
        let (prefs, cleanup) = scratch()
        defer { cleanup() }
        var terminal = prefs.terminal
        terminal.fallbackFonts = []
        prefs.terminal = terminal
        #expect(prefs.terminal.fallbackFonts.isEmpty)
        #expect(prefs.value(Preference.terminalFontFallbacks) == "", "an empty text is saved, so it is not the default list")
        #expect(TerminalFallbackFonts.stored([]) == "" && TerminalFallbackFonts.fonts(from: "").isEmpty)
        prefs.reset(.terminal)
        #expect(prefs.terminal.fallbackFonts == TerminalFallbackFonts.defaults, "Reset takes the saved list out")
    }

    @Test func theFontsKeepTheirOrderThroughTheStoredTextAndASloppyTextIsRead() {
        #expect(TerminalFallbackFonts.fonts(from: TerminalFallbackFonts.stored(["B", "A", "C"])) == ["B", "A", "C"])
        #expect(TerminalFallbackFonts.fonts(from: " A , ,B,A,") == ["A", "B"], "trimmed, empty ones skipped, a repeat dropped")
    }

    @Test func theMenuOffersTheDefaultsAndTheInstalledFamiliesNotAlreadyListed() {
        let offered = TerminalFallbackFonts.addable(installed: ["Menlo", "Symbols Nerd Font", "Odd, Name"], listed: ["Menlo"])
        #expect(offered == ["Symbols Nerd Font Mono", "Symbols Nerd Font"], "a font taken out can come back, a listed one and one with a comma are not offered")
        #expect(TerminalFallbackFonts.addable(installed: [], listed: TerminalFallbackFonts.defaults).isEmpty)
    }

    @Test func theBlinkIntervalIsInsideTheRangeAndANumberThatIsNotFiniteIsTheLowerBound() {
        let range = TerminalSettings.cursorBlinkIntervalRange
        #expect(TerminalSettings.clampCursorBlinkInterval(0.6) == 0.6)
        #expect(TerminalSettings.clampCursorBlinkInterval(0) == range.lowerBound && TerminalSettings.clampCursorBlinkInterval(-3) == range.lowerBound)
        #expect(TerminalSettings.clampCursorBlinkInterval(99) == range.upperBound)
        for bad in [Double.nan, .infinity, -.infinity] { #expect(TerminalSettings.clampCursorBlinkInterval(bad) == range.lowerBound) }
        #expect(TerminalSettings(cursorBlinkInterval: .nan).cursorBlinkInterval == range.lowerBound)
    }

    @Test func aStoredIntervalOutsideTheRangeIsStoredClamped() {
        let (prefs, cleanup) = scratch()
        defer { cleanup() }
        var terminal = prefs.terminal
        terminal.cursorBlinkInterval = 50
        prefs.terminal = terminal
        #expect(prefs.value(Preference.terminalCursorBlinkInterval) == TerminalSettings.cursorBlinkIntervalRange.upperBound)
    }

    @Test func theOrderedSubsetRulesAreGenericAndTheChipsUseThem() {
        #expect(OrderedSubset.cleaned(["a", "b", "a"]) == ["a", "b"])
        #expect(OrderedSubset.toggling("c", in: ["a", "b"]) == ["a", "b", "c"] && OrderedSubset.toggling("a", in: ["a", "b"]) == ["b"])
        #expect(OrderedSubset.moving("b", by: -1, in: ["a", "b", "c"]) == ["b", "a", "c"])
        #expect(OrderedSubset.moving("a", by: -1, in: ["a", "b"]) == ["a", "b"] && OrderedSubset.moving("z", by: 1, in: ["a", "b"]) == ["a", "b"])
        #expect(TerminalInputSettings.moving(.time, by: -1, in: [.directory, .time]) == [.time, .directory])
    }
}
