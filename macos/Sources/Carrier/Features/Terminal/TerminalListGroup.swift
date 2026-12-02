import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Sidebar list: how the terminals are listed and how their groups are coloured.
struct TerminalListGroup: View {
    @AppStorage(Preference.terminalListSize) private var listSize
    @AppStorage(Preference.terminalGroupStyle) private var groupStyle

    private var listSizeOptions: [(value: TerminalListSize, title: String, icon: AppIcon?)] {
        TerminalListSize.allCases.map { (value: $0, title: $0.title(), icon: nil) }
    }

    private var groupStyleOptions: [(value: TerminalGroupStyle, title: String, icon: AppIcon?)] {
        TerminalGroupStyle.allCases.map { (value: $0, title: $0.title(), icon: nil) }
    }

    var body: some View {
        SettingsGroup(id: "list", title: Copy.terminalSettingsList()) {
            SettingsTabRow(id: "list-size", title: Copy.terminalSettingsListSize(), detail: Copy.terminalSettingsListSizeDetail(), first: true) {
                SegmentedChoice(options: listSizeOptions, selection: $listSize)
            }
            SettingsTabRow(id: "group-style", title: Copy.terminalSettingsGroupStyle(), detail: Copy.terminalSettingsGroupStyleDetail()) {
                SegmentedChoice(options: groupStyleOptions, selection: $groupStyle)
            }
        }
    }
}
