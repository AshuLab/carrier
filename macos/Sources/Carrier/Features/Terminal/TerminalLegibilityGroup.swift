import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Style and theme › Legibility: the minimum contrast between text and its background.
struct TerminalLegibilityGroup: View {
    @AppStorage(Preference.terminalMinimumContrast) private var minimumContrast

    private var minimumContrastSelection: Binding<Double> {
        Binding(
            get: { minimumContrast },
            set: { minimumContrast = TerminalSettings.clampMinimumContrast(($0 * 2).rounded() / 2) }
        )
    }

    var body: some View {
        SettingsGroup(id: "legibility", title: Copy.terminalSettingsLegibility()) {
            SettingsTabRow(
                id: "minimum-contrast", title: Copy.terminalSettingsContrast(),
                detail: Copy.terminalSettingsContrastDetail(contrast: TerminalSettings.minimumContrastLabel(minimumContrast)), first: true
            ) {
                Slider(value: minimumContrastSelection, in: TerminalSettings.minimumContrastRange)
                    .labelsHidden().frame(width: settingsSliderWidth)
                    .accessibilityLabel(Copy.terminalSettingsContrast())
                    .accessibilityValue(TerminalSettings.minimumContrastLabel(minimumContrast))
            }
        }
    }
}
