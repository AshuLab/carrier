import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Blocks: how each command's block is drawn, in seven subsections (`TerminalSubsection`, in the table's order), each with its finer rows behind "Fine tuning".
/// `fine` says whether a subsection's disclosure is open, and `touched` is told the identifier of a row the person changes or focuses, which the page turns into the preview's pointer simulation.
/// Blocks exist only in the Carrier style, which is why the screen shows only a notice in Classic (`terminalScreenIsHidden`). Every change applies to the open panes at once.
struct TerminalBlocksGroup: View {
    var fine: (TerminalSubsection) -> Binding<Bool>
    var touched: (String) -> Void = { _ in }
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
        SettingsGroup(id: "spacing-and-dividers", title: Copy.terminalSettingsBlocksSpacingAndDividers()) {
            sliderRow(
                id: "block-spacing", Copy.terminalSettingsBlocksSpacing(), Copy.terminalSettingsBlocksSpacingDetail(size: Int(spacing.rounded())),
                $spacing, TerminalBlocksSettings.spacingRange, TerminalBlocksSettings.clampSpacing, spoken: Copy.terminalPointsValue(count: Int(spacing.rounded())), first: true
            )
            toggleRow(id: "show-dividers", Copy.terminalSettingsBlocksDividers(), Copy.terminalSettingsBlocksDividersDetail(), $showDividers)
            FineTuning(isOpen: fine(.spacingAndDividers)) {
                sliderRow(
                    id: "divider-opacity", Copy.terminalSettingsBlocksDividerOpacity(), Copy.terminalSettingsBlocksDividerOpacityDetail(percent: Int((dividerOpacity * 100).rounded())),
                    $dividerOpacity, TerminalBlocksSettings.opacityRange, TerminalBlocksSettings.clampDividerOpacity,
                    spoken: Copy.terminalPercentValue(percent: Int((dividerOpacity * 100).rounded())), step: 0.01
                )
                TerminalLookRows(subsection: .spacingAndDividers, fine: true, touched: touched)
            }
        }
        SettingsGroup(id: "block-header", title: Copy.terminalSettingsBlocksBlockHeader()) {
            toggleRow(id: "show-duration", Copy.terminalSettingsBlocksShowDuration(), Copy.terminalSettingsBlocksShowDurationDetail(), $showDuration, first: true)
            FineTuning(isOpen: fine(.blockHeader)) { TerminalLookRows(subsection: .blockHeader, fine: true, touched: touched) }
        }
        SettingsGroup(id: "status-bars", title: Copy.terminalSettingsBlocksStatusBars()) {
            toggleRow(id: "status-bar-succeeded", Copy.terminalSettingsBlocksBarSucceeded(), Copy.terminalSettingsBlocksBarSucceededDetail(), $barSucceeded, first: true)
            toggleRow(id: "status-bar-failed", Copy.terminalSettingsBlocksBarFailed(), Copy.terminalSettingsBlocksBarFailedDetail(), $barFailed)
            toggleRow(id: "status-bar-running", Copy.terminalSettingsBlocksBarRunning(), Copy.terminalSettingsBlocksBarRunningDetail(), $barRunning)
            colorRow(id: "succeeded-bar-color", Copy.terminalSettingsBlocksColorSucceeded(), Copy.terminalSettingsBlocksColorSucceededDetail(), $succeededColor, palette[2])
            colorRow(id: "failed-bar-color", Copy.terminalSettingsBlocksColorFailed(), Copy.terminalSettingsBlocksColorFailedDetail(), $failedColor, palette[1])
            colorRow(id: "running-bar-color", Copy.terminalSettingsBlocksColorRunning(), Copy.terminalSettingsBlocksColorRunningDetail(), $runningColor, palette[3])
            sliderRow(
                id: "status-bar-width", Copy.terminalSettingsBlocksBarWidth(), Copy.terminalSettingsBlocksBarWidthDetail(size: Int(barWidth.rounded())),
                $barWidth, TerminalBlocksSettings.statusBarWidthRange, TerminalBlocksSettings.clampStatusBarWidth, spoken: Copy.terminalPointsValue(count: Int(barWidth.rounded()))
            )
            FineTuning(isOpen: fine(.statusBars)) { TerminalLookRows(subsection: .statusBars, fine: true, touched: touched) }
        }
        SettingsGroup(id: "failed-block", title: Copy.terminalSettingsBlocksFailedBlock()) {
            toggleRow(id: "tint-failures", Copy.terminalSettingsBlocksTintFailures(), Copy.terminalSettingsBlocksTintFailuresDetail(), $tintFailures, first: true)
            FineTuning(isOpen: fine(.failedBlock)) { TerminalLookRows(subsection: .failedBlock, fine: true, touched: touched) }
        }
        SettingsGroup(id: "pointer-over-block", title: Copy.terminalSettingsBlocksPointerOver()) {
            colorRow(
                id: "hover-fill-color", Copy.terminalSettingsBlocksHoverColor(), Copy.terminalSettingsBlocksHoverColorDetail(), $hoverColor,
                profile.background.blended(toward: profile.foreground, fraction: TerminalBlocksSettings.clamp(hoverTint, 0...0.5)), first: true
            )
            TerminalLookRows(subsection: .pointerOverBlock, touched: touched)
            toggleRow(id: "hover-border", Copy.terminalSettingsBlocksHoverBorder(), Copy.terminalSettingsBlocksHoverBorderDetail(), $hoverBorder)
            FineTuning(isOpen: fine(.pointerOverBlock)) {
                TerminalLookRows(subsection: .pointerOverBlock, fine: true, touched: touched)
                sliderRow(
                    id: "hover-margin", Copy.terminalSettingsBlocksHoverMargin(), Copy.terminalSettingsBlocksHoverMarginDetail(size: Int(hoverMargin.rounded())),
                    $hoverMargin, TerminalBlocksSettings.hoverMarginRange, TerminalBlocksSettings.clampHoverMargin, spoken: Copy.terminalPointsValue(count: Int(hoverMargin.rounded()))
                )
                sliderRow(
                    id: "hover-corner-radius", Copy.terminalSettingsBlocksHoverRadius(), Copy.terminalSettingsBlocksHoverRadiusDetail(size: Int(hoverCornerRadius.rounded())),
                    $hoverCornerRadius, TerminalBlocksSettings.hoverCornerRadiusRange, TerminalBlocksSettings.clampHoverCornerRadius,
                    spoken: Copy.terminalPointsValue(count: Int(hoverCornerRadius.rounded()))
                )
            }
        }
        SettingsGroup(id: "pinned-and-folded-command", title: Copy.terminalSettingsBlocksPinnedAndFolded()) {
            toggleRow(id: "pinned-command", Copy.terminalSettingsBlocksPinCommand(), Copy.terminalSettingsBlocksPinCommandDetail(), $pinCommand, first: true)
            FineTuning(isOpen: fine(.pinnedAndFolded)) { TerminalLookRows(subsection: .pinnedAndFolded, fine: true, touched: touched) }
        }
        SettingsGroup(id: "bar-and-actions", title: Copy.terminalSettingsBlocksBarAndActions()) {
            toggleRow(id: "block-controls", Copy.terminalSettingsBlocksControls(), Copy.terminalSettingsBlocksControlsDetail(), $showBar, first: true)
            toggleRow(id: "block-action-copy-command", Copy.terminalSettingsBlocksActionCopyCommand(), Copy.terminalSettingsBlocksActionCopyCommandDetail(), $copyCommand)
            toggleRow(id: "block-action-copy-output", Copy.terminalSettingsBlocksActionCopyOutput(), Copy.terminalSettingsBlocksActionCopyOutputDetail(), $copyOutput)
            toggleRow(id: "block-action-select-output", Copy.terminalSettingsBlocksActionSelectOutput(), Copy.terminalSettingsBlocksActionSelectOutputDetail(), $selectOutput)
            toggleRow(id: "block-action-run-again", Copy.terminalSettingsBlocksActionRunAgain(), Copy.terminalSettingsBlocksActionRunAgainDetail(), $runAgain)
            TerminalLookRows(subsection: .barAndActions, touched: touched)
        }
    }

    private func colorRow(id: String, _ title: String, _ detail: String, _ stored: Binding<String?>, _ theme: RGBA, first: Bool = false) -> some View {
        TerminalColorPickRow(id: id, title: title, detail: detail, stored: stored, theme: theme, first: first, touched: { touched(id) })
    }

    private func toggleRow(id: String, _ title: String, _ detail: String, _ isOn: Binding<Bool>, first: Bool = false) -> some View {
        TerminalToggleRow(id: id, title: title, detail: detail, isOn: isOn, first: first, touched: { touched(id) })
    }

    private func sliderRow(
        id: String, _ title: String, _ detail: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ clamp: @escaping (Double) -> Double,
        spoken: String, step: Double = 1, first: Bool = false
    ) -> some View {
        TerminalSliderRow(id: id, title: title, detail: detail, value: value, range: range, clamp: clamp, spoken: spoken, step: step, first: first, touched: { touched(id) })
    }
}

/// A switch row that tells `touched` when the person changes it or it gets the keyboard focus, never when the pointer is over it.
private struct TerminalToggleRow: View {
    let id: String
    let title: String
    let detail: String
    @Binding var isOn: Bool
    var first = false
    var touched: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        SettingsTabRow(id: id, title: title, detail: detail, first: first) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).focused($focused)
        }
        .onChange(of: focused) { if focused { touched() } }
        .onChange(of: isOn) { touched() }
    }
}
