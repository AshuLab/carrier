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

    /// What following the theme gives: the palette's green, red and yellow, and the foreground at 5 % over the background for the hover.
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
            colorRow(id: "succeeded-bar-color", Copy.terminalSettingsBlocksColorSucceeded(), Copy.terminalSettingsBlocksColorSucceededDetail(), $succeededColor, theme: palette[2])
            colorRow(id: "failed-bar-color", Copy.terminalSettingsBlocksColorFailed(), Copy.terminalSettingsBlocksColorFailedDetail(), $failedColor, theme: palette[1])
            colorRow(id: "running-bar-color", Copy.terminalSettingsBlocksColorRunning(), Copy.terminalSettingsBlocksColorRunningDetail(), $runningColor, theme: palette[3])
            colorRow(
                id: "hover-fill-color", Copy.terminalSettingsBlocksHoverColor(), Copy.terminalSettingsBlocksHoverColorDetail(), $hoverColor,
                theme: profile.background.blended(toward: profile.foreground, fraction: 0.05)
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
        }
    }

    private func toggleRow(id: String, _ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        SettingsTabRow(id: id, title: title, detail: detail) {
            Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch)
        }
    }

    /// A slider that stores only what `clamp` allows: points are whole numbers, an opacity goes by hundredths.
    private func sliderRow(
        id: String, _ title: String, _ detail: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ clamp: @escaping (Double) -> Double,
        spoken: String, step: Double = 1, first: Bool = false
    ) -> some View {
        let stored = Binding(get: { clamp(value.wrappedValue) }, set: { value.wrappedValue = clamp(($0 / step).rounded() * step) })
        return SettingsTabRow(id: id, title: title, detail: detail, first: first) {
            Slider(value: stored, in: range)
                .labelsHidden().frame(width: settingsSliderWidth)
                .accessibilityLabel(title)
                .accessibilityValue(spoken)
        }
    }

    private func colorRow(id: String, _ title: String, _ detail: String, _ stored: Binding<String?>, theme: RGBA) -> some View {
        let color = Binding<RGBA?>(
            get: { stored.wrappedValue.flatMap(RGBA.init(hexString:)) },
            set: { stored.wrappedValue = $0?.hexString }
        )
        return SettingsTabRow(id: id, title: title, detail: detail) {
            HStack(spacing: Tokens.Space.s8) {
                ColorDisc(Copy.terminalSettingsBlocksFollowTheme(), chosen: color.wrappedValue == nil) {
                    Circle().fill(Color(theme)).overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1))
                } action: { color.wrappedValue = nil }
                ColorDisc(Copy.terminalSettingsBlocksPickColor(), chosen: color.wrappedValue != nil) {
                    MulticolorFace(picked: color.wrappedValue.map { Color($0) })
                } action: {
                    ColorPanelOpener.shared.open(color: NSColor(Color(color.wrappedValue ?? theme))) { picked in
                        guard let rgb = picked.usingColorSpace(.sRGB) else { return }
                        color.wrappedValue = RGBA(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
                    }
                }
            }
            .accessibilityElement(children: .contain).accessibilityLabel(title)
        }
    }
}
