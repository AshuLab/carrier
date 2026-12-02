import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Cursor: its shape and whether it blinks.
struct TerminalCursorGroup: View {
    @AppStorage(Preference.terminalCursorStyle) private var cursorStyle
    @AppStorage(Preference.terminalCursorBlink) private var cursorBlink

    private var cursorStyleOptions: [(value: TerminalCursorStyleChoice, title: String, icon: AppIcon?)] {
        TerminalCursorStyleChoice.allCases.map { (value: $0, title: $0.title(), icon: nil) }
    }

    var body: some View {
        SettingsGroup(id: "cursor", title: Copy.terminalSettingsCursor()) {
            SettingsTabRow(id: "cursor-style", title: Copy.terminalSettingsCursorStyle(), detail: Copy.terminalSettingsCursorStyleDetail(), first: true) {
                SegmentedChoice(options: cursorStyleOptions, selection: $cursorStyle)
            }
            SettingsTabRow(id: "blink-cursor", title: Copy.terminalSettingsBlink(), detail: Copy.terminalSettingsBlinkDetail()) {
                Toggle(Copy.terminalSettingsBlink(), isOn: $cursorBlink).labelsHidden().toggleStyle(.switch)
            }
        }
    }
}
