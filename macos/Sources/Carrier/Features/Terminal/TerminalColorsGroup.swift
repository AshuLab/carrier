import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Colors and ANSI colors: each colour of the terminal's theme, which follows the chosen theme until the person picks one.
/// A picked colour replaces that colour of the theme in use alone, so changing the theme keeps it. Every change applies to the open panes at once.
/// The two groups are one view because both show what the theme gives, from the same preferences.
struct TerminalColorsGroup: View {
    @AppStorage(Preference.appearanceColorScheme) private var colorScheme
    @AppStorage(Preference.appearanceTheme) private var appTheme
    @AppStorage(Preference.appearanceAccent) private var accentName
    @AppStorage(Preference.appearanceTint) private var tint
    @AppStorage(Preference.terminalTheme) private var themeOverride
    @AppStorage(Preference.terminalColorsBoldAsBright) private var boldAsBright
    @Environment(\.colorScheme) private var systemColorScheme

    /// What each row's disc shows, in the order of `TerminalColorsSettings.rows` and then its palette: the theme's colours with nothing picked
    /// (the selected text's is the text colour, which each character keeps until one is picked).
    private var followed: (single: [RGBA], palette: [RGBA]) {
        let profile = TerminalAppearanceProfile(
            theme: appTheme,
            scheme: TerminalAppearanceMapper.resolveScheme(colorScheme, system: systemColorScheme),
            accent: accentName.flatMap(AccentColor.init(rawValue:)),
            tint: tint,
            terminalSettings: TerminalSettings(themeOverride: themeOverride)
        )
        let search = TerminalAppearanceMapper.followedSearchColors(of: profile)
        let single = [
            profile.foreground, profile.background, profile.cursorColor, profile.cursorText, profile.boldColor, profile.selectionBackground,
            profile.foreground,
            search.match, search.current,
        ]
        return (single, profile.palette)
    }

    var body: some View {
        let theme = followed
        SettingsGroup(id: "colors", title: Copy.terminalSettingsColors(), footer: Copy.terminalSettingsColorsFooter()) {
            ForEach(Array(TerminalColorsSettings.rows.enumerated()), id: \.element.id) { index, row in
                TerminalColorKeyRow(row: row, theme: theme.single[index], first: index == 0)
            }
            SettingsTabRow(id: "bold-as-bright", title: Copy.terminalSettingsBoldAsBright(), detail: Copy.terminalSettingsBoldAsBrightDetail()) {
                Toggle(Copy.terminalSettingsBoldAsBright(), isOn: $boldAsBright).labelsHidden().toggleStyle(.switch)
            }
            TerminalLookRows(group: .colors)
        }
        SettingsGroup(id: "ansi-colors", title: Copy.terminalSettingsColorsAnsi()) {
            ForEach(Array(TerminalColorsSettings.paletteRows.enumerated()), id: \.element.id) { index, row in
                TerminalColorKeyRow(row: row, theme: theme.palette[index], first: index == 0)
            }
        }
    }
}

/// One row of a table of `TerminalColorRow`: its words come from the copy by key, and its colour is the preference the row names.
private struct TerminalColorKeyRow: View {
    let row: TerminalColorRow
    let theme: RGBA
    let first: Bool
    @AppStorage private var stored: String?

    init(row: TerminalColorRow, theme: RGBA, first: Bool) {
        self.row = row
        self.theme = theme
        self.first = first
        _stored = AppStorage(row.key)
    }

    var body: some View {
        TerminalColorPickRow(
            id: row.id, title: Copy.word(row.title) ?? row.title, detail: Copy.word(row.detail) ?? row.detail, stored: $stored, theme: theme, first: first
        )
    }
}
