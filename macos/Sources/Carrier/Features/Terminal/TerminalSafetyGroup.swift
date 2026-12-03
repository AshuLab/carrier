import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Bell and safety: what a program's bell does, asking before an unsafe paste, a program writing to the clipboard and Secure Keyboard Entry.
/// The package plays the sound, flashes the pane and asks its own questions; these rows only choose. Every change applies to the open panes at once.
struct TerminalSafetyGroup: View {
    @AppStorage(Preference.terminalBehaviorBell) private var bell
    @AppStorage(Preference.terminalBehaviorConfirmUnsafePaste) private var confirmUnsafePaste
    @AppStorage(Preference.terminalBehaviorClipboardWrite) private var clipboardWrite
    @AppStorage(Preference.terminalBehaviorSecureKeyboardEntry) private var secureKeyboardEntry

    var body: some View {
        SettingsGroup(id: "bell-and-safety", title: Copy.terminalSettingsSafety()) {
            SettingsTabRow(id: "bell", title: Copy.terminalSettingsBell(), detail: Copy.terminalSettingsBellDetail(), first: true, wrapsDetail: true) {
                SegmentedChoice(options: TerminalBell.allCases.map { (value: $0, title: $0.title(), icon: nil) }, selection: $bell)
            }
            SettingsTabRow(id: "confirm-unsafe-paste", title: Copy.terminalSettingsUnsafePaste(), detail: Copy.terminalSettingsUnsafePasteDetail()) {
                Toggle(Copy.terminalSettingsUnsafePaste(), isOn: $confirmUnsafePaste).labelsHidden().toggleStyle(.switch)
            }
            SettingsTabRow(id: "clipboard-write", title: Copy.terminalSettingsClipboardWrite(), detail: Copy.terminalSettingsClipboardWriteDetail(), wrapsDetail: true) {
                SegmentedChoice(options: TerminalClipboardWrite.allCases.map { (value: $0, title: $0.title(), icon: nil) }, selection: $clipboardWrite)
            }
            SettingsTabRow(id: "secure-keyboard-entry", title: Copy.terminalSettingsSecureKeyboard(), detail: Copy.terminalSettingsSecureKeyboardDetail(), wrapsDetail: true) {
                SegmentedChoice(options: TerminalSecureKeyboardEntry.allCases.map { (value: $0, title: $0.title(), icon: nil) }, selection: $secureKeyboardEntry)
            }
            TerminalLookRows(group: .safety)
        }
    }
}
