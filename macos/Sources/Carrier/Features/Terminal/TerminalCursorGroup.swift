import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Cursor: its shape, whether it blinks and how fast.
struct TerminalCursorGroup: View {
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
        SettingsGroup(id: "cursor", title: Copy.terminalSettingsCursor()) {
            SettingsTabRow(id: "cursor-style", title: Copy.terminalSettingsCursorStyle(), detail: Copy.terminalSettingsCursorStyleDetail(), first: true) {
                SegmentedChoice(options: cursorStyleOptions, selection: $cursorStyle)
            }
            SettingsTabRow(id: "blink-cursor", title: Copy.terminalSettingsBlink(), detail: Copy.terminalSettingsBlinkDetail()) {
                Toggle(Copy.terminalSettingsBlink(), isOn: $cursorBlink).labelsHidden().toggleStyle(.switch)
            }
            TerminalSliderRow(
                id: "blink-interval", title: Copy.terminalSettingsBlinkInterval(),
                detail: Copy.terminalSettingsBlinkIntervalDetail(seconds: seconds(blinkInterval)), value: $blinkInterval,
                range: TerminalSettings.cursorBlinkIntervalRange, clamp: TerminalSettings.clampCursorBlinkInterval,
                spoken: Copy.terminalSecondsValue(seconds: seconds(blinkInterval)), step: 0.1
            )
            TerminalLookRows(group: .cursor)
        }
    }
}
