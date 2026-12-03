import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Sidebar › Sidebar list: how the terminals are listed.
struct TerminalListGroup: View {
    @AppStorage(Preference.terminalListSize) private var listSize

    private var listSizeOptions: [(value: TerminalListSize, title: String, icon: AppIcon?)] {
        TerminalListSize.allCases.map { (value: $0, title: $0.title(), icon: nil) }
    }

    var body: some View {
        SettingsGroup(id: "list", title: Copy.terminalSettingsList()) {
            SettingsTabRow(id: "list-size", title: Copy.terminalSettingsListSize(), detail: Copy.terminalSettingsListSizeDetail(), first: true) {
                SegmentedChoice(options: listSizeOptions, selection: $listSize)
            }
        }
    }
}
