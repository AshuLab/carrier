import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Appearance: the theme, the minimum contrast, the padding and the preview that shows them.
struct TerminalAppearanceGroup: View {
    @AppStorage(Preference.appearanceTheme) private var appTheme
    @AppStorage(Preference.terminalTheme) private var themeOverride
    @AppStorage(Preference.terminalMinimumContrast) private var minimumContrast
    @AppStorage(Preference.terminalPaddingX) private var paddingX
    @AppStorage(Preference.terminalPaddingY) private var paddingY

    private var minimumContrastSelection: Binding<Double> {
        Binding(
            get: { minimumContrast },
            set: { minimumContrast = TerminalSettings.clampMinimumContrast(($0 * 2).rounded() / 2) }
        )
    }

    private var paddingXSelection: Binding<Double> {
        Binding(
            get: { paddingX },
            set: { paddingX = TerminalSettings.clampPadding($0.rounded()) }
        )
    }

    private var paddingYSelection: Binding<Double> {
        Binding(
            get: { paddingY },
            set: { paddingY = TerminalSettings.clampPadding($0.rounded()) }
        )
    }

    private var themeChoice: TerminalThemeCells { terminalThemeCells(app: appTheme, stored: themeOverride) }

    var body: some View {
        SettingsGroup(id: "appearance", title: Copy.terminalSettingsAppearance()) {
            SettingsStackedRow(id: "theme", title: Copy.terminalSettingsTheme(), detail: Copy.terminalSettingsThemeDetail(), first: true) {
                ThemeGallery(cells: themeChoice.cells, chosen: themeChoice.chosen, action: { themeOverride = TerminalThemeCells.stored(picking: $0) })
            }
            SettingsTabRow(
                id: "minimum-contrast", title: Copy.terminalSettingsContrast(),
                detail: Copy.terminalSettingsContrastDetail(contrast: TerminalSettings.minimumContrastLabel(minimumContrast))
            ) {
                Slider(value: minimumContrastSelection, in: TerminalSettings.minimumContrastRange)
                    .labelsHidden().frame(width: settingsSliderWidth)
                    .accessibilityLabel(Copy.terminalSettingsContrast())
                    .accessibilityValue(TerminalSettings.minimumContrastLabel(minimumContrast))
            }
            SettingsTabRow(
                id: "horizontal-padding", title: Copy.terminalSettingsPaddingX(),
                detail: Copy.terminalSettingsPaddingXDetail(size: Int(paddingX.rounded()))
            ) {
                Slider(value: paddingXSelection, in: TerminalSettings.paddingRange)
                    .labelsHidden().frame(width: settingsSliderWidth)
                    .accessibilityLabel(Copy.terminalSettingsPaddingX())
                    .accessibilityValue(Copy.terminalPointsValue(count: Int(paddingX.rounded())))
            }
            SettingsTabRow(
                id: "vertical-padding", title: Copy.terminalSettingsPaddingY(),
                detail: Copy.terminalSettingsPaddingYDetail(size: Int(paddingY.rounded()))
            ) {
                Slider(value: paddingYSelection, in: TerminalSettings.paddingRange)
                    .labelsHidden().frame(width: settingsSliderWidth)
                    .accessibilityLabel(Copy.terminalSettingsPaddingY())
                    .accessibilityValue(Copy.terminalPointsValue(count: Int(paddingY.rounded())))
            }
            SettingsPreview {
                TerminalPagePreview()
            }
        }
    }
}
