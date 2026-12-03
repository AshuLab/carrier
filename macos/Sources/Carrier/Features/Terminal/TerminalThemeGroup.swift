import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Style and theme › Theme: the panes' colour theme, which follows the app's until one is picked.
struct TerminalThemeGroup: View {
    @AppStorage(Preference.appearanceTheme) private var appTheme
    @AppStorage(Preference.terminalTheme) private var themeOverride

    private var themeChoice: TerminalThemeCells { terminalThemeCells(app: appTheme, stored: themeOverride) }

    var body: some View {
        SettingsGroup(id: "pane-theme", title: Copy.terminalSettingsThemeGroup()) {
            SettingsStackedRow(id: "theme", title: Copy.terminalSettingsTheme(), detail: Copy.terminalSettingsThemeDetail(), first: true) {
                ThemeGallery(cells: themeChoice.cells, chosen: themeChoice.chosen, action: { themeOverride = TerminalThemeCells.stored(picking: $0) })
            }
        }
    }
}
