import CarrierCore
import CarrierUI
import SwiftUI

/// The Mac's Appearance page as far as the phone has it: theme, color scheme and accent, the icons, and the font of code and output. Each choice has its own
/// screen (`SettingsChoiceScreen`), where its sample is; the text size is the iPhone's own.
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
        // the system font has nothing to join
        let joins = MonospaceStyle.installedFamilies.contains(family)
        SettingsGroup(id: "theme", title: page.theme) {
            ChoiceRow(choice: .theme, title: page.theme, value: theme.title())
            ChoiceRow(choice: .colorScheme, id: "color-scheme", title: page.colorScheme.title, value: colorScheme.title())
            SettingsStackedRow(id: "accent-color", title: page.accent.title, detail: "") {
                AccentSwatches(theme: theme, scheme: scheme == .dark ? .dark : .light, accent: accent) {
                    ColorPicker(Copy.appearanceCustomAccent(), selection: customColor, supportsOpacity: false).labelsHidden()
                }
            }
        }
        SettingsGroup(id: "icons", title: page.icons) {
            ChoiceRow(choice: .iconSet, id: "icon-set", title: page.iconSet.title, value: iconSet.title())
            ChoiceRow(choice: .iconWeight, id: "icon-weight", title: page.iconWeight.title, value: iconWeight.formatted(.number.precision(.fractionLength(0...2))))
        }
        SettingsGroup(id: "code-and-output", title: page.code, footer: joins ? nil : Copy.appearanceLigaturesNone()) {
            ChoiceRow(choice: .font, id: "font", title: page.font.title, value: joins ? family : MonospaceSettings.systemFamily)
            ChoiceRow(choice: .codeSize, id: "size", title: page.size.title, value: Copy.terminalLookPoints(points: String(Int(codeSize))))
            ChoiceRow(choice: .lineHeight, id: "line-height", title: page.lineHeight.title, value: lineHeight.title())
            SettingsTabRow(id: "ligatures", title: page.ligatures.title, detail: "") {
                Toggle(page.ligatures.title, isOn: $ligatures).labelsHidden().disabled(joins == false)
            }
            SettingsTabRow(id: "wrap-long-lines", title: page.wrap.title, detail: "") {
                Toggle(page.wrap.title, isOn: $wrapLongLines).labelsHidden()
            }
            SettingsTabRow(id: "line-numbers", title: page.lineNumbers.title, detail: "") {
                Toggle(page.lineNumbers.title, isOn: $lineNumbers).labelsHidden()
            }
        }
    }
}
