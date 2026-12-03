import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Input and panes › Panes: how the split panes show which one is in use.
struct TerminalPanesGroup: View {
    @AppStorage(Preference.terminalPanesDimInactive) private var dimInactivePanes
    @AppStorage(Preference.terminalPanesFocusFollowsMouse) private var focusFollowsMouse

    var body: some View {
        SettingsGroup(id: "panes", title: Copy.terminalSettingsPanes()) {
            SettingsTabRow(
                id: "dim-inactive-panes", title: Copy.terminalSettingsDim(),
                detail: Copy.terminalSettingsDimDetail(),
                first: true
            ) {
                Toggle(Copy.terminalSettingsDim(), isOn: $dimInactivePanes).labelsHidden().toggleStyle(.switch)
            }
            SettingsTabRow(
                id: "focus-follows-mouse", title: Copy.terminalSettingsFocusFollows(),
                detail: Copy.terminalSettingsFocusFollowsDetail()
            ) {
                Toggle(Copy.terminalSettingsFocusFollows(), isOn: $focusFollowsMouse).labelsHidden().toggleStyle(.switch)
            }
        }
    }
}
