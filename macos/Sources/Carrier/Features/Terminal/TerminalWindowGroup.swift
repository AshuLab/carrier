import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Style and theme › Window and margins: the panes' opacity and their padding.
struct TerminalWindowGroup: View {
    @AppStorage(Preference.terminalPaddingX) private var paddingX
    @AppStorage(Preference.terminalPaddingY) private var paddingY
    @AppStorage(Preference.terminalOpacity) private var opacity
    /// Read so the row redraws when Translucent windows changes: until the opacity is set, that is what it follows.
    @AppStorage(Preference.appearanceTranslucent) private var translucentChoice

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

    /// What the pane's opacity is: the person's, else what Translucent windows gives (0 with it on, 1 with it off). The preview is drawn from the same value (`TerminalAppearanceProfile`).
    static func shownOpacity(_ opacity: Double?, translucent: Bool) -> Double {
        opacity.map(TerminalSettings.clampOpacity) ?? (translucent ? 0 : 1)
    }

    var body: some View {
        let shown = Self.shownOpacity(opacity, translucent: TerminalAppearanceMapper.resolveTranslucent(AppPreferences()))
        let percent = Int((shown * 100).rounded())
        SettingsGroup(id: "window-and-margins", title: Copy.terminalSettingsWindowAndMargins()) {
            TerminalSliderRow(
                id: "terminal-opacity", title: Copy.terminalSettingsOpacity(),
                detail: Copy.terminalSettingsOpacityDetail(percent: percent),
                value: Binding(get: { shown }, set: { opacity = $0 }), range: TerminalSettings.opacityRange, clamp: TerminalSettings.clampOpacity,
                spoken: Copy.terminalPercentValue(percent: percent), step: 0.01, first: true
            )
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
        }
    }
}
