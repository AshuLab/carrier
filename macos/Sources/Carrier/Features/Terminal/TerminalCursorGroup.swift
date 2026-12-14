import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Cursor: its Shape subsection (the cursor's shape, with its thickness and the outline it has without focus behind "Advanced", `shapeFineOpen`) and its Blinking one (whether it blinks and how fast).
/// `touched` is told the identifier of a row the person changes or focuses, which draws the preview without the window's focus for the outline's row and with it for the others.
struct TerminalCursorGroup: View {
    @Binding var shapeFineOpen: Bool
    var touched: (String) -> Void = { _ in }
    @AppStorage(Preference.terminalCursorStyle) private var cursorStyle
    @AppStorage(Preference.terminalCursorBlink) private var cursorBlink
    @AppStorage(Preference.terminalCursorBlinkInterval) private var blinkInterval

    private var cursorStyleOptions: [(value: TerminalCursorStyleChoice, title: String, icon: AppIcon?)] {
        TerminalCursorStyleChoice.allCases.map { (value: $0, title: $0.title(), icon: nil) }
    }

    private func seconds(_ value: Double) -> String {
        String(format: "%.1f", locale: .current, TerminalSettings.clampCursorBlinkInterval(value))
    }

    var body: some View {
        SettingsGroup(id: "cursor-shape", title: Copy.terminalSettingsCursorShape()) {
            SettingsTabRow(id: "cursor-style", title: Copy.terminalSettingsCursorStyle(), detail: Copy.terminalSettingsCursorStyleDetail(), first: true) {
                SegmentedChoice(options: cursorStyleOptions, selection: $cursorStyle)
            }
            .onChange(of: cursorStyle) { touched("cursor-style") }
            FineTuning(isOpen: $shapeFineOpen) { TerminalLookRows(subsection: .cursorShape, fine: true, touched: touched) }
        }
        SettingsGroup(id: "blinking", title: Copy.terminalSettingsBlinking()) {
            SettingsTabRow(id: "blink-cursor", title: Copy.terminalSettingsBlink(), detail: Copy.terminalSettingsBlinkDetail(), first: true) {
                Toggle(Copy.terminalSettingsBlink(), isOn: $cursorBlink).labelsHidden().toggleStyle(.switch)
            }
            .onChange(of: cursorBlink) { touched("blink-cursor") }
            TerminalSliderRow(
                id: "blink-interval", title: Copy.terminalSettingsBlinkInterval(),
                detail: Copy.terminalSettingsBlinkIntervalDetail(), value: $blinkInterval,
                range: TerminalSettings.cursorBlinkIntervalRange, clamp: TerminalSettings.clampCursorBlinkInterval,
                spoken: Copy.terminalSecondsValue(seconds: seconds(blinkInterval)),
                shown: Copy.terminalLookSeconds(seconds: seconds(blinkInterval)), step: 0.1, off: cursorBlink ? nil : Copy.terminalSettingsBlinkOff(), touched: { touched("blink-interval") }
            )
        }
    }
}
