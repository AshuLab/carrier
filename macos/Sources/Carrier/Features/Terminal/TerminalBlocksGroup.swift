import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Blocks: how each command's block is drawn (spacing, dividers, status bars and their colours, the hover, the header).
/// Blocks exist only in the Carrier style, so the group says it has no effect in Classic. Every change applies to the open panes at once.
struct TerminalBlocksGroup: View {
    @AppStorage(Preference.terminalStyle) private var style
    @AppStorage(Preference.appearanceColorScheme) private var colorScheme
    @AppStorage(Preference.appearanceTheme) private var appTheme
    @AppStorage(Preference.terminalTheme) private var themeOverride
    @Environment(\.colorScheme) private var systemColorScheme

    @AppStorage(Preference.terminalBlocksSpacing) private var spacing
    @AppStorage(Preference.terminalBlocksShowDividers) private var showDividers
    @AppStorage(Preference.terminalBlocksDividerOpacity) private var dividerOpacity
    @AppStorage(Preference.terminalBlocksStatusBarsSucceeded) private var barSucceeded
    @AppStorage(Preference.terminalBlocksStatusBarsFailed) private var barFailed
    @AppStorage(Preference.terminalBlocksStatusBarsRunning) private var barRunning
    @AppStorage(Preference.terminalBlocksStatusBarWidth) private var barWidth
    @AppStorage(Preference.terminalBlocksColorsSucceeded) private var succeededColor
    @AppStorage(Preference.terminalBlocksColorsFailed) private var failedColor
    @AppStorage(Preference.terminalBlocksColorsRunning) private var runningColor
    @AppStorage(Preference.terminalBlocksHoverColor) private var hoverColor
    @AppStorage(Preference.terminalBlocksHoverBorder) private var hoverBorder
    @AppStorage(Preference.terminalBlocksHoverMargin) private var hoverMargin
    @AppStorage(Preference.terminalBlocksHoverCornerRadius) private var hoverCornerRadius
    @AppStorage(Preference.terminalBlocksTintFailures) private var tintFailures
    @AppStorage(Preference.terminalBlocksShowDuration) private var showDuration
    @AppStorage(Preference.terminalBlocksPinCommand) private var pinCommand
    @AppStorage(Preference.terminalBlocksHoverTint) private var hoverTint
    @AppStorage(Preference.terminalBlocksShowBar) private var showBar
    @AppStorage(Preference.terminalBlocksActionsCopyCommand) private var copyCommand
    @AppStorage(Preference.terminalBlocksActionsCopyOutput) private var copyOutput
    @AppStorage(Preference.terminalBlocksActionsSelectOutput) private var selectOutput
    @AppStorage(Preference.terminalBlocksActionsRunAgain) private var runAgain

    /// What following the theme gives: the palette's green, red and yellow, and the foreground at the hover's strength over the background for the hover.
    private var profile: TerminalAppearanceProfile {
        TerminalAppearanceProfile(
            theme: appTheme,
            scheme: TerminalAppearanceMapper.resolveScheme(colorScheme, system: systemColorScheme),
            terminalSettings: TerminalSettings(themeOverride: themeOverride)
        )
    }

    var body: some View {
        let palette = profile.palette
        SettingsGroup(id: "blocks", title: Copy.terminalSettingsBlocks(), footer: style == .classic ? Copy.terminalSettingsBlocksClassic() : nil) {
            sliderRow(
                id: "block-spacing", Copy.terminalSettingsBlocksSpacing(), Copy.terminalSettingsBlocksSpacingDetail(size: Int(spacing.rounded())),
                $spacing, TerminalBlocksSettings.spacingRange, TerminalBlocksSettings.clampSpacing, spoken: Copy.terminalPointsValue(count: Int(spacing.rounded())), first: true
            )
            toggleRow(id: "show-dividers", Copy.terminalSettingsBlocksDividers(), Copy.terminalSettingsBlocksDividersDetail(), $showDividers)
            sliderRow(
                id: "divider-opacity", Copy.terminalSettingsBlocksDividerOpacity(), Copy.terminalSettingsBlocksDividerOpacityDetail(percent: Int((dividerOpacity * 100).rounded())),
                $dividerOpacity, TerminalBlocksSettings.opacityRange, TerminalBlocksSettings.clampDividerOpacity,
                spoken: Copy.terminalPercentValue(percent: Int((dividerOpacity * 100).rounded())), step: 0.01
            )
            toggleRow(id: "status-bar-succeeded", Copy.terminalSettingsBlocksBarSucceeded(), Copy.terminalSettingsBlocksBarSucceededDetail(), $barSucceeded)
            toggleRow(id: "status-bar-failed", Copy.terminalSettingsBlocksBarFailed(), Copy.terminalSettingsBlocksBarFailedDetail(), $barFailed)
            toggleRow(id: "status-bar-running", Copy.terminalSettingsBlocksBarRunning(), Copy.terminalSettingsBlocksBarRunningDetail(), $barRunning)
            sliderRow(
                id: "status-bar-width", Copy.terminalSettingsBlocksBarWidth(), Copy.terminalSettingsBlocksBarWidthDetail(size: Int(barWidth.rounded())),
                $barWidth, TerminalBlocksSettings.statusBarWidthRange, TerminalBlocksSettings.clampStatusBarWidth, spoken: Copy.terminalPointsValue(count: Int(barWidth.rounded()))
            )
            TerminalColorPickRow(id: "succeeded-bar-color", title: Copy.terminalSettingsBlocksColorSucceeded(), detail: Copy.terminalSettingsBlocksColorSucceededDetail(), stored: $succeededColor, theme: palette[2])
            TerminalColorPickRow(id: "failed-bar-color", title: Copy.terminalSettingsBlocksColorFailed(), detail: Copy.terminalSettingsBlocksColorFailedDetail(), stored: $failedColor, theme: palette[1])
            TerminalColorPickRow(id: "running-bar-color", title: Copy.terminalSettingsBlocksColorRunning(), detail: Copy.terminalSettingsBlocksColorRunningDetail(), stored: $runningColor, theme: palette[3])
            TerminalColorPickRow(
                id: "hover-fill-color", title: Copy.terminalSettingsBlocksHoverColor(), detail: Copy.terminalSettingsBlocksHoverColorDetail(), stored: $hoverColor,
                theme: profile.background.blended(toward: profile.foreground, fraction: TerminalBlocksSettings.clamp(hoverTint, 0...0.5))
            )
            toggleRow(id: "hover-border", Copy.terminalSettingsBlocksHoverBorder(), Copy.terminalSettingsBlocksHoverBorderDetail(), $hoverBorder)
            sliderRow(
                id: "hover-margin", Copy.terminalSettingsBlocksHoverMargin(), Copy.terminalSettingsBlocksHoverMarginDetail(size: Int(hoverMargin.rounded())),
                $hoverMargin, TerminalBlocksSettings.hoverMarginRange, TerminalBlocksSettings.clampHoverMargin, spoken: Copy.terminalPointsValue(count: Int(hoverMargin.rounded()))
            )
            sliderRow(
                id: "hover-corner-radius", Copy.terminalSettingsBlocksHoverRadius(), Copy.terminalSettingsBlocksHoverRadiusDetail(size: Int(hoverCornerRadius.rounded())),
                $hoverCornerRadius, TerminalBlocksSettings.hoverCornerRadiusRange, TerminalBlocksSettings.clampHoverCornerRadius,
                spoken: Copy.terminalPointsValue(count: Int(hoverCornerRadius.rounded()))
            )
            toggleRow(id: "tint-failures", Copy.terminalSettingsBlocksTintFailures(), Copy.terminalSettingsBlocksTintFailuresDetail(), $tintFailures)
            toggleRow(id: "show-duration", Copy.terminalSettingsBlocksShowDuration(), Copy.terminalSettingsBlocksShowDurationDetail(), $showDuration)
            toggleRow(id: "pinned-command", Copy.terminalSettingsBlocksPinCommand(), Copy.terminalSettingsBlocksPinCommandDetail(), $pinCommand)
            toggleRow(id: "block-controls", Copy.terminalSettingsBlocksControls(), Copy.terminalSettingsBlocksControlsDetail(), $showBar)
            toggleRow(id: "block-action-copy-command", Copy.terminalSettingsBlocksActionCopyCommand(), Copy.terminalSettingsBlocksActionCopyCommandDetail(), $copyCommand)
            toggleRow(id: "block-action-copy-output", Copy.terminalSettingsBlocksActionCopyOutput(), Copy.terminalSettingsBlocksActionCopyOutputDetail(), $copyOutput)
            toggleRow(id: "block-action-select-output", Copy.terminalSettingsBlocksActionSelectOutput(), Copy.terminalSettingsBlocksActionSelectOutputDetail(), $selectOutput)
            toggleRow(id: "block-action-run-again", Copy.terminalSettingsBlocksActionRunAgain(), Copy.terminalSettingsBlocksActionRunAgainDetail(), $runAgain)
            TerminalLookRows(group: .blocks)
        }
    }

    private func toggleRow(id: String, _ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        SettingsTabRow(id: id, title: title, detail: detail) {
            Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch)
        }
    }

    private func sliderRow(
        id: String, _ title: String, _ detail: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ clamp: @escaping (Double) -> Double,
        spoken: String, step: Double = 1, first: Bool = false
    ) -> some View {
        TerminalSliderRow(id: id, title: title, detail: detail, value: value, range: range, clamp: clamp, spoken: spoken, step: step, first: first)
    }
}
