import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Shell and new terminals › On closing: the question before closing a pane that is running something. It applies to the open panes at once.
struct TerminalClosingGroup: View {
    @AppStorage(Preference.terminalConfirmCloseRunningProcess) private var confirmCloseRunningProcess

    var body: some View {
        SettingsGroup(id: "on-closing", title: Copy.terminalSettingsOnClosing()) {
            SettingsTabRow(
                id: "confirm-before-closing-running-commands", title: Copy.terminalSettingsConfirm(),
                detail: Copy.terminalSettingsConfirmDetail(), first: true
            ) {
                Toggle(Copy.terminalSettingsConfirm(), isOn: $confirmCloseRunningProcess).labelsHidden().toggleStyle(.switch)
            }
        }
    }
}
