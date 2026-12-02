import CarrierCore
import CarrierUI
import SwiftUI

/// The mock of a pane on Settings › Terminal: it reads every preference that decides the look and follows them as they change.
struct TerminalPagePreview: View {
    @AppStorage(Preference.appearanceColorScheme) private var colorScheme
    @AppStorage(Preference.appearanceTheme) private var appTheme
    @AppStorage(Preference.appearanceAccent) private var accentName
    @AppStorage(Preference.appearanceTint) private var tint
    @AppStorage(Preference.appearanceTranslucent) private var translucentChoice
    @AppStorage(Preference.appearanceMonoFamily) private var appFontFamily
    @AppStorage(Preference.appearanceMonoSize) private var appFontSize
    @AppStorage(Preference.appearanceMonoLigatures) private var appLigatures

    @AppStorage(Preference.terminalTheme) private var themeOverride
    @AppStorage(Preference.terminalFontFamily) private var fontFamilyOverride
    @AppStorage(Preference.terminalFontLigatures) private var fontLigaturesOverride
    @AppStorage(Preference.terminalFontThicken) private var fontThicken
    @AppStorage(Preference.terminalColorsBoldAsBright) private var boldAsBright
    @AppStorage(Preference.terminalCursorStyle) private var cursorStyle
    @AppStorage(Preference.terminalCursorBlink) private var cursorBlink
    @AppStorage(Preference.terminalPaddingX) private var paddingX
    @AppStorage(Preference.terminalPaddingY) private var paddingY
    @AppStorage(Preference.terminalMinimumContrast) private var minimumContrast
    @AppStorage(Preference.terminalPanesDimInactive) private var dimInactivePanes
    @AppStorage(Preference.terminalPanesFocusFollowsMouse) private var focusFollowsMouse
    @AppStorage(Preference.terminalInputOptionAsAlt) private var optionAsAlt
    @AppStorage(Preference.terminalInputCopyOnSelect) private var copyOnSelect
    @AppStorage(Preference.terminalScrollbackLimit) private var scrollbackLimitRaw

    @State private var fontSizeOverride = AppPreferences().value(Preference.terminalFontSize)
    /// Twenty-five preferences, read together as the person picks and not one `@AppStorage` each.
    @State private var colors = AppPreferences().terminal.colors

    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var currentSettings: TerminalSettings {
        TerminalSettings(
            themeOverride: themeOverride,
            fontFamilyOverride: fontFamilyOverride,
            fontSizeOverride: fontSizeOverride,
            fontLigaturesOverride: fontLigaturesOverride,
            fontThicken: fontThicken,
            boldAsBright: boldAsBright,
            cursorStyle: cursorStyle,
            cursorBlink: cursorBlink,
            paddingX: paddingX,
            paddingY: paddingY,
            minimumContrast: minimumContrast,
            dimInactivePanes: dimInactivePanes,
            focusFollowsMouse: focusFollowsMouse,
            optionAsAlt: optionAsAlt,
            copyOnSelect: copyOnSelect,
            scrollbackLimit: TerminalScrollbackLimit(rawValue: scrollbackLimitRaw) ?? TerminalSettings.defaultScrollbackLimit,
            colors: colors
        )
    }

    private var previewProfile: TerminalAppearanceProfile {
        let monospace = MonospaceSettings(
            family: appFontFamily,
            size: CGFloat(appFontSize.rounded()),
            ligatures: appLigatures
        )
        return TerminalAppearanceProfile(
            theme: appTheme,
            scheme: TerminalAppearanceMapper.resolveScheme(colorScheme, system: systemColorScheme),
            accent: accentName.flatMap(AccentColor.init(rawValue:)),
            tint: tint,
            translucent: translucentChoice ?? (reduceTransparency == false),
            monospace: monospace,
            terminalSettings: currentSettings
        )
    }

    var body: some View {
        TerminalSettingsPreview(profile: previewProfile)
            .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
                fontSizeOverride = AppPreferences().value(Preference.terminalFontSize)
                colors = AppPreferences().terminal.colors
            }
    }
}
