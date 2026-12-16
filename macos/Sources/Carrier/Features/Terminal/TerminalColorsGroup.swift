import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Colors: each colour of the terminal's theme, which follows the chosen theme until the person picks one, in five subsections (Text and background, Cursor,
/// Selection, Search, ANSI palette). A picked colour replaces that colour of the theme in use alone, so changing the theme keeps it. Every change applies to the open panes at once.
/// The five are one view because all show what the theme gives, from the same preferences. The Search subsection folds its two tuning sliders behind "Advanced" (`searchFineOpen`).
struct TerminalColorsGroup: View {
    @Binding var searchFineOpen: Bool
    @AppStorage(Preference.appearanceColorScheme) private var colorScheme
    @AppStorage(Preference.appearanceTheme) private var appTheme
    @AppStorage(Preference.appearanceAccent) private var accentName
    @AppStorage(Preference.appearanceTint) private var tint
    @AppStorage(Preference.terminalTheme) private var themeOverride
    @AppStorage(Preference.terminalColorsBoldAsBright) private var boldAsBright
    @AppStorage(Preference.terminalColorsSearchMatch) private var searchMatch
    @Environment(\.colorScheme) private var systemColorScheme

    /// What each row's disc shows, by the row's identifier, and the palette's: the theme's colours with nothing picked
    /// (the selected text's is the text colour, which each character keeps until one is picked).
    private var followed: (single: [String: RGBA], palette: [RGBA]) {
        let profile = TerminalAppearanceProfile(
            theme: appTheme,
            scheme: TerminalAppearanceMapper.resolveScheme(colorScheme, system: systemColorScheme),
            accent: accentName.flatMap(AccentColor.init(rawValue:)),
            tint: tint,
            terminalSettings: TerminalSettings(themeOverride: themeOverride)
        )
        let search = TerminalAppearanceMapper.followedSearchColors(of: profile)
        let single = [
            "foreground-color": profile.foreground, "background-color": profile.background, "bold-text-color": profile.boldColor,
            "cursor-color": profile.cursorColor, "cursor-text-color": profile.cursorText,
            "selection-color": profile.selectionBackground, "selection-text-color": profile.foreground,
            "search-match-color": search.match, "current-search-match-color": search.current,
        ]
        return (single, profile.palette)
    }

    var body: some View {
        let theme = followed
        SettingsGroup(id: "text-and-background", title: Copy.terminalSettingsColorsTextAndBackground()) {
            colorRows(.textAndBackground, theme.single)
            SettingsTabRow(id: "bold-as-bright", title: Copy.terminalSettingsBoldAsBright(), detail: Copy.terminalSettingsBoldAsBrightDetail()) {
                Toggle(Copy.terminalSettingsBoldAsBright(), isOn: $boldAsBright).labelsHidden().toggleStyle(.switch)
            }
        }
        SettingsGroup(id: "cursor-colors", title: Copy.terminalSettingsCursor()) { colorRows(.cursorColors, theme.single) }
        SettingsGroup(id: "selection", title: Copy.terminalSettingsColorsSelection()) { colorRows(.selection, theme.single) }
        SettingsGroup(id: "search", title: Copy.terminalSettingsColorsSearchGroup()) {
            colorRows(.search, theme.single)
            FineTuning(isOpen: $searchFineOpen) {
                // the tint is how the theme's own match colour is made, so a picked one leaves it nothing to do
                TerminalLookRows(subsection: .search, fine: true, off: { $0 == "search-match-tint" && searchMatch != nil ? Copy.terminalSettingsSearchPicked() : nil })
            }
        }
        SettingsGroup(id: "ansi-colors", title: Copy.terminalSettingsColorsAnsi()) { TerminalPaletteRow(theme: theme.palette) }
    }

    /// The colour rows of a subsection, in the table's order.
    private func colorRows(_ subsection: TerminalSubsection, _ theme: [String: RGBA]) -> some View {
        let rows = TerminalColorsSettings.rows.filter { $0.subsection == subsection }
        return ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            TerminalColorKeyRow(row: row, theme: theme[row.id] ?? .clear, first: index == 0)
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
