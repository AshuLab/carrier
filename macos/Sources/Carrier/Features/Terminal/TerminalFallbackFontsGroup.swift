import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Text › Fallback fonts: the fonts tried, in order, for a character the terminal's font lacks.
/// One row per font, with the arrows of the ordered-subset rule (the chips of the command line) and a way to take it out; a menu adds one.
/// An empty list is allowed and is kept as an empty list, not as the default one. Every change applies to the open panes at once.
struct TerminalFallbackFontsGroup: View {
    @AppStorage(Preference.terminalFontFallbacks) private var stored

    private var fonts: [String] { TerminalFallbackFonts.fonts(from: stored) }

    private func save(_ fonts: [String]) { stored = TerminalFallbackFonts.stored(fonts) }

    private var addOptions: [(value: String?, title: String)] {
        [(value: nil, title: Copy.terminalSettingsFallbackAdd())]
            + TerminalFallbackFonts.addable(installed: MonospaceStyle.installedFamilies, listed: fonts).map { (value: $0, title: $0) }
    }

    var body: some View {
        let listed = fonts
        SettingsGroup(id: "fallback-fonts", title: Copy.terminalSettingsFallbackFonts()) {
            SettingsTabRow(
                id: "fallback-font-list", title: Copy.terminalSettingsFallbackFontsRow(),
                detail: listed.isEmpty ? Copy.terminalSettingsFallbackFontsNone() : Copy.terminalSettingsFallbackFontsDetail(), first: true
            ) {
                ChoicePopUp(
                    label: Copy.terminalSettingsFallbackAdd(), options: addOptions,
                    selection: Binding(get: { nil }, set: { if let font = $0 { save(OrderedSubset.toggling(font, in: listed)) } })
                )
            }
            ForEach(listed, id: \.self) { font in
                SettingsTabRow(title: font, detail: TerminalAppearanceMapper.isFontInstalled(font) ? "" : Copy.terminalSettingsFallbackNotInstalled()) {
                    HStack(spacing: Tokens.Space.s6) {
                        IconButton(icon: .arrowUp, name: Copy.terminalSettingsFallbackMoveUp(font: font), enabled: listed.first != font) {
                            save(OrderedSubset.moving(font, by: -1, in: listed))
                        }
                        IconButton(icon: .arrowDown, name: Copy.terminalSettingsFallbackMoveDown(font: font), enabled: listed.last != font) {
                            save(OrderedSubset.moving(font, by: 1, in: listed))
                        }
                        IconButton(icon: .close, name: Copy.terminalSettingsFallbackRemove(font: font)) { save(OrderedSubset.toggling(font, in: listed)) }
                    }
                }
            }
        }
    }
}
