import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Text › Font, and Line height and styles: the font, its size and ligatures, each following Appearance › Code and output until the person chooses, then the line
/// height, with the faint text and the thickness of the lines behind "Fine tuning" (`stylesFineOpen`). Two subsections of one view, as the table puts them on one screen, with `between`
/// (the screen's preview) as a block of its own between them.
struct TerminalTypographyGroup<Between: View>: View {
    @Binding var stylesFineOpen: Bool
    @ViewBuilder var between: Between
    @AppStorage(Preference.appearanceMonoFamily) private var appFontFamily
    @AppStorage(Preference.appearanceMonoSize) private var appFontSize
    @AppStorage(Preference.appearanceMonoLigatures) private var appLigatures
    @AppStorage(Preference.terminalFontFamily) private var fontFamilyOverride
    @AppStorage(Preference.terminalFontLigatures) private var fontLigaturesOverride
    @AppStorage(Preference.terminalFontThicken) private var fontThicken

    @State private var fontSizeOverride = AppPreferences().value(Preference.terminalFontSize)

    private var fontFamilySelection: Binding<String?> {
        Binding(
            get: { TerminalSettings.cleanFontFamily(fontFamilyOverride) },
            set: { fontFamilyOverride = TerminalSettings.cleanFontFamily($0) }
        )
    }

    private var fontSizeSelection: Binding<Int?> {
        Binding(
            get: {
                guard let fontSizeOverride, fontSizeOverride.isFinite else { return nil }
                return Int(TerminalSettings.clampFontSize(fontSizeOverride).rounded())
            },
            set: { newValue in
                if let newValue {
                    let clamped = TerminalSettings.clampFontSize(Double(newValue))
                    AppPreferences().store(clamped, for: Preference.terminalFontSize)
                    fontSizeOverride = clamped
                } else {
                    AppPreferences().store(nil, for: Preference.terminalFontSize)
                    fontSizeOverride = nil
                }
            }
        )
    }

    private var appFontDisplayName: String {
        TerminalSettings.cleanFontFamily(appFontFamily) ?? MonospaceSettings.systemFamily
    }

    private var fontFamilyOptions: [(value: String?, title: String)] {
        let families = TerminalSettings.availableFontFamilies(
            installed: MonospaceStyle.installedFamilies,
            currentOverride: fontFamilyOverride
        )
        return [(value: nil, title: Copy.terminalSameAsAppearance(value: appFontDisplayName))]
            + families.map { (value: $0, title: $0) }
    }

    private var fontSizeOptions: [(value: Int?, title: String)] {
        let sizes = TerminalSettings.availableFontSizes(currentOverride: fontSizeOverride)
        return [(value: nil, title: Copy.terminalSameAsAppearance(value: Copy.terminalPoints(size: Int(appFontSize.rounded()))))]
            + sizes.map { (value: $0, title: Copy.terminalPoints(size: $0)) }
    }

    private var ligaturesOptions: [(value: Bool?, title: String)] {
        [
            (value: nil, title: Copy.terminalSameAsAppearance(value: appLigatures ? Copy.terminalOn() : Copy.terminalOff())),
            (value: true, title: Copy.terminalOn()),
            (value: false, title: Copy.terminalOff()),
        ]
    }

    var body: some View {
        SettingsGroup(id: "font-group", title: Copy.terminalSettingsFont()) {
            SettingsTabRow(
                id: "font", title: Copy.terminalSettingsFont(),
                detail: Copy.terminalSettingsFontDetail(),
                first: true
            ) {
                ChoicePopUp(label: Copy.terminalSettingsFont(), options: fontFamilyOptions, selection: fontFamilySelection)
            }
            SettingsTabRow(id: "size", title: Copy.terminalSettingsSize(), detail: Copy.terminalSettingsSizeDetail()) {
                ChoicePopUp(label: Copy.terminalSettingsSize(), options: fontSizeOptions, selection: fontSizeSelection)
            }
            SettingsTabRow(id: "ligatures", title: Copy.terminalSettingsLigatures(), detail: Copy.terminalSettingsLigaturesDetail()) {
                ChoicePopUp(label: Copy.terminalSettingsLigatures(), options: ligaturesOptions, selection: $fontLigaturesOverride)
            }
            SettingsTabRow(id: "thicken-font", title: Copy.terminalSettingsThicken(), detail: Copy.terminalSettingsThickenDetail()) {
                Toggle(Copy.terminalSettingsThicken(), isOn: $fontThicken).labelsHidden().toggleStyle(.switch)
            }
        }
        between
        SettingsGroup(id: "line-height-and-styles", title: Copy.terminalSettingsLineHeightAndStyles()) {
            TerminalLookRows(subsection: .lineHeightAndStyles, first: true)
            FineTuning(isOpen: $stylesFineOpen) { TerminalLookRows(subsection: .lineHeightAndStyles, fine: true) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            fontSizeOverride = AppPreferences().value(Preference.terminalFontSize)
        }
    }
}
