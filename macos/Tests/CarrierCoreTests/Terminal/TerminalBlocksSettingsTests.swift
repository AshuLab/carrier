import Foundation
import Testing
@testable import CarrierCore

/// The numbers and colours of Settings › Terminal › Blocks, as the preferences keep them.
@Suite struct TerminalBlocksSettingsTests {
    private func ranges() -> [(name: String, range: ClosedRange<Double>, clamp: (Double) -> Double)] {
        [
            ("spacing", TerminalBlocksSettings.spacingRange, TerminalBlocksSettings.clampSpacing),
            ("divider opacity", TerminalBlocksSettings.opacityRange, TerminalBlocksSettings.clampDividerOpacity),
            ("status bar width", TerminalBlocksSettings.statusBarWidthRange, TerminalBlocksSettings.clampStatusBarWidth),
            ("hover margin", TerminalBlocksSettings.hoverMarginRange, TerminalBlocksSettings.clampHoverMargin),
            ("hover corner radius", TerminalBlocksSettings.hoverCornerRadiusRange, TerminalBlocksSettings.clampHoverCornerRadius),
        ]
    }

    @Test func eachNumberIsKeptInsideItsRange() {
        for entry in ranges() {
            #expect(entry.clamp(entry.range.lowerBound - 5) == entry.range.lowerBound, "\(entry.name) below")
            #expect(entry.clamp(entry.range.upperBound + 5) == entry.range.upperBound, "\(entry.name) above")
            #expect(entry.clamp(entry.range.upperBound) == entry.range.upperBound && entry.clamp(entry.range.lowerBound) == entry.range.lowerBound, "\(entry.name) at its ends")
            #expect(entry.range.contains(entry.clamp(.nan)) && entry.range.contains(entry.clamp(.infinity)), "\(entry.name) not finite")
        }
    }

    @Test func theSettingsOfAnInitAreClamped() {
        let blocks = TerminalBlocksSettings(spacing: 100, dividerOpacity: 3, statusBarWidth: 0, hoverMargin: -1, hoverCornerRadius: 50)
        #expect(blocks.spacing == 24 && blocks.dividerOpacity == 1 && blocks.statusBarWidth == 1 && blocks.hoverMargin == 0 && blocks.hoverCornerRadius == 16)
    }

    @Test func aStoredValueOutsideItsRangeIsReadClamped() {
        let suite = "carrier.terminal.blocks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(80.0, forKey: Preference.terminalBlocksSpacing.name)
        defaults.set(7.0, forKey: Preference.terminalBlocksDividerOpacity.name)
        defaults.set(40.0, forKey: Preference.terminalBlocksHoverMargin.name)
        let blocks = AppPreferences(defaults: defaults).terminal.blocks
        #expect(blocks.spacing == 24 && blocks.dividerOpacity == 1 && blocks.hoverMargin == 16)
    }

    @Test func aColourIsKeptAsHexAndAnythingElseFollowsTheTheme() {
        let suite = "carrier.terminal.blocks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        #expect(preferences.terminal.blocks.failedColor == nil && preferences.terminal.blocks.hoverColor == nil)

        var terminal = preferences.terminal
        terminal.blocks.failedColor = RGBA(hex: 0xcc3344)
        terminal.blocks.hoverColor = RGBA(hex: 0x223344)
        preferences.terminal = terminal
        #expect(defaults.string(forKey: Preference.terminalBlocksColorsFailed.name) == "#cc3344")
        #expect(preferences.terminal.blocks.failedColor == RGBA(hex: 0xcc3344) && preferences.terminal.blocks.hoverColor == RGBA(hex: 0x223344))

        // back to following the theme removes the key, it does not store the theme's colour
        terminal.blocks.failedColor = nil
        preferences.terminal = terminal
        #expect(defaults.object(forKey: Preference.terminalBlocksColorsFailed.name) == nil)

        defaults.set("not a colour", forKey: Preference.terminalBlocksColorsRunning.name)
        defaults.set("#12345", forKey: Preference.terminalBlocksColorsSucceeded.name)
        #expect(preferences.terminal.blocks.runningColor == nil && preferences.terminal.blocks.succeededColor == nil)
    }

    @Test func resetPutsTheBlocksBack() {
        let suite = "carrier.terminal.blocks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        var terminal = preferences.terminal
        terminal.blocks = TerminalBlocksSettings(spacing: 0, showDividers: false, hoverColor: RGBA(hex: 0x445566), pinCommand: false, showBar: false, runAgain: false)
        preferences.terminal = terminal
        #expect(preferences.terminal.blocks != TerminalBlocksSettings())
        preferences.resetTerminal()
        #expect(preferences.terminal.blocks == TerminalBlocksSettings())
    }
}
