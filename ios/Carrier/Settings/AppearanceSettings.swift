import CarrierCore
import CarrierUI
import SwiftUI

/// The Mac's Appearance page as far as the phone has it: theme, color scheme and accent, the icons, and the font of code and output. The text
/// size is the iPhone's own.
struct AppearanceSettings: View {
    @AppStorage(Preference.appearanceColorScheme) private var colorScheme
    @AppStorage(Preference.appearanceTheme) private var theme
    @AppStorage(Preference.appearanceAccent) private var accentName
    @AppStorage(Preference.appearanceIconWeight) private var iconWeight
    @AppStorage(Preference.appearanceIconSet) private var iconSet
    @AppStorage(Preference.appearanceMonoFamily) private var family
    @AppStorage(Preference.appearanceMonoSize) private var codeSize
    @AppStorage(Preference.appearanceMonoLineHeight) private var lineHeight
    @AppStorage(Preference.appearanceMonoLigatures) private var ligatures
    @AppStorage(Preference.appearanceMonoWrap) private var wrapLongLines
    @AppStorage(Preference.appearanceMonoLineNumbers) private var lineNumbers
    @Environment(\.colorScheme) private var scheme

    private var accent: Binding<AccentColor?> {
        Binding(get: { accentName.flatMap(AccentColor.init(rawValue:)) }, set: { accentName = $0?.rawValue })
    }

    private var customColor: Binding<Color> {
        Binding(
            get: { accent.wrappedValue.flatMap { $0.isCustom ? Color($0.color) : nil } ?? .accentColor },
            set: { picked in
                var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
                guard UIColor(picked).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return }
                // a wide-gamut pick reads outside 0...1
                func unit(_ value: CGFloat) -> Double { min(max(Double(value), 0), 1) }
                accent.wrappedValue = .own(RGBA(red: unit(red), green: unit(green), blue: unit(blue)))
            })
    }

    var body: some View {
        let page = appearancePage(textSize: 100, iconWeight: iconWeight, codeSize: Int(codeSize))
        SettingsGroup(id: "theme", title: page.theme, footer: Copy.phoneSettingsThemeNote()) {
            ThemeGallery(
                cells: Theme.allCases.map { ThemeCell(id: $0.rawValue, title: $0.title(), theme: $0) },
                chosen: theme.rawValue, action: { theme = Theme(rawValue: $0) ?? theme })
                .settingsFlushSides()
            SettingsTabRow(id: "color-scheme", title: page.colorScheme.title, detail: Copy.phoneSettingsSchemeDetail()) {
                ChoicePopUp(label: page.colorScheme.title, options: ColorSchemeChoice.allCases.map { (value: $0, title: $0.title()) }, selection: $colorScheme)
            }
            SettingsStackedRow(id: "accent-color", title: page.accent.title, detail: page.accent.detail) {
                AccentSwatches(theme: theme, scheme: scheme == .dark ? .dark : .light, accent: accent) {
                    ColorPicker(Copy.appearanceCustomAccent(), selection: customColor, supportsOpacity: false).labelsHidden()
                }
            }
        }
        SettingsGroup(id: "icons", title: page.icons) {
            SettingsTabRow(id: "icon-set", title: page.iconSet.title, detail: Copy.phoneSettingsIconSetDetail()) {
                ChoicePopUp(label: page.iconSet.title, options: IconSet.allCases.map { (value: $0, title: $0.title()) }, selection: $iconSet)
            }
            SettingsStackedRow(id: "icon-weight", title: page.iconWeight.title, detail: page.iconWeight.detail) {
                ValueSlider(
                    value: $iconWeight, range: IconWeight.range, step: IconWeight.step,
                    shown: iconWeight.formatted(.number.precision(.fractionLength(0...2))), name: page.iconWeight.title, spoken: page.iconWeightValue)
            }
            SettingsPreview {
                FlowLayout(spacing: Tokens.Space.s22) {
                    ForEach([AppIcon.search, .settings, .folder, .copy, .bell, .trash, .refresh, .lock, .microphone, .terminal], id: \.self) { Glyph($0, size: 22) }
                }
            }
        }
        SettingsGroup(id: "code-and-output", title: page.code) {
            SettingsTabRow(id: "font", title: page.font.title, detail: Copy.phoneSettingsFontDetail()) {
                ChoicePopUp(
                    label: page.font.title, options: ([MonospaceSettings.systemFamily] + MonospaceStyle.installedFamilies).map { (value: $0, title: $0) },
                    selection: Binding(
                        get: { MonospaceStyle.installedFamilies.contains(family) ? family : MonospaceSettings.systemFamily },
                        set: { family = $0 }))
            }
            SettingsStackedRow(id: "size", title: page.size.title, detail: Copy.phoneSettingsCodeSizeDetail()) {
                ValueSlider(
                    value: $codeSize, range: Double(MonospaceSettings.sizeRange.lowerBound)...Double(MonospaceSettings.sizeRange.upperBound), step: 1,
                    shown: Copy.terminalLookPoints(points: String(Int(codeSize))), name: page.codeSize, spoken: page.codeSizeValue)
            }
            SettingsTabRow(id: "line-height", title: page.lineHeight.title, detail: page.lineHeight.detail) {
                ChoicePopUp(label: page.lineHeight.title, options: LineHeight.allCases.map { (value: $0, title: $0.title()) }, selection: $lineHeight)
            }
            // the system's monospaced font has nothing to join
            let joins = MonospaceStyle.installedFamilies.contains(family)
            SettingsTabRow(id: "ligatures", title: page.ligatures.title, detail: joins ? page.ligatures.detail : Copy.appearanceLigaturesNone()) {
                Toggle(page.ligatures.title, isOn: $ligatures).labelsHidden().disabled(joins == false)
            }
            SettingsTabRow(id: "wrap-long-lines", title: page.wrap.title, detail: page.wrap.detail) {
                Toggle(page.wrap.title, isOn: $wrapLongLines).labelsHidden()
            }
            SettingsTabRow(id: "line-numbers", title: page.lineNumbers.title, detail: Copy.phoneSettingsLineNumbersDetail()) {
                Toggle(page.lineNumbers.title, isOn: $lineNumbers).labelsHidden()
            }
            SettingsPreview { CodeBlockView(language: "swift", code: appearanceCodeSample) }
        }
    }
}
