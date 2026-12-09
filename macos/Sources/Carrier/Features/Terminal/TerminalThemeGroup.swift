import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Style and theme › Theme: the panes' colour theme, which follows the app's until one is picked, and how a group in the Terminal list is tinted (it
/// shows in no preview: the preview draws no sidebar).
struct TerminalThemeGroup: View {
    @AppStorage(Preference.appearanceTheme) private var appTheme
    @AppStorage(Preference.terminalTheme) private var themeOverride
    @AppStorage(Preference.terminalGroupStyle) private var groupStyle

    private var themeChoice: TerminalThemeCells { terminalThemeCells(app: appTheme, stored: themeOverride) }

    private var groupStyleOptions: [(value: TerminalGroupStyle, title: String, icon: AppIcon?)] {
        TerminalGroupStyle.allCases.map { (value: $0, title: $0.title(), icon: nil) }
    }

    var body: some View {
        SettingsGroup(id: "pane-theme", title: Copy.terminalSettingsThemeGroup()) {
            SettingsStackedRow(id: "theme", title: Copy.terminalSettingsTheme(), detail: Copy.terminalSettingsThemeDetail(), first: true) {
                ThemeGallery(cells: themeChoice.cells, chosen: themeChoice.chosen, action: { themeOverride = TerminalThemeCells.stored(picking: $0) })
                    .settingsFlushSides()
            }
            SettingsTabRow(id: "group-style", title: Copy.terminalSettingsGroupStyle(), detail: Copy.terminalSettingsGroupStyleDetail()) {
                SegmentedChoice(options: groupStyleOptions, selection: $groupStyle)
            }
        }
    }
}
