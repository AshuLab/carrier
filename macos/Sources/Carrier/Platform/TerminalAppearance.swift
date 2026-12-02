import AppKit
import CarrierCore
import CarrierTerminal
import SwiftUI

/// Maps Carrier theme, palette scheme, and user terminal preferences into the terminal package's configuration.
enum TerminalAppearanceMapper {
    static func resolveTranslucent(_ preferences: AppPreferences) -> Bool {
        preferences.translucent(
            systemReducesTransparency: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        )
    }

    static func makeProfile(
        theme: Theme,
        scheme: ThemeScheme,
        preferences: AppPreferences,
        translucent: Bool? = nil
    ) -> TerminalAppearanceProfile {
        TerminalAppearanceProfile(
            theme: theme,
            scheme: scheme,
            accent: preferences.accent,
            tint: preferences.tint,
            translucent: translucent ?? resolveTranslucent(preferences),
            monospace: preferences.monospace,
            terminalSettings: preferences.terminal
        )
    }

    /// What every pane is given for a look: the theme's colours and palette, type, cursor, padding, contrast and the Settings page's behaviour.
    /// The `shell` group is not here: it is the pane's own (`CarrierTerminalStore.sessionConfiguration(for:)`).
    static func configuration(for profile: TerminalAppearanceProfile) -> TerminalConfiguration {
        var configuration = TerminalConfiguration()
        configuration.style = style(profile.style)
        configuration.appearance.theme = TerminalTheme(
            foreground: RGB(profile.foreground),
            background: RGB(profile.background),
            cursor: RGB(profile.cursorColor),
            cursorText: RGB(profile.cursorText),
            bold: RGB(profile.boldColor),
            selection: RGB(profile.selectionBackground),
            palette: profile.palette.map(RGB.init)
        )
        // glass behind the pane when translucent: the package draws no background then and the card behind it is the theme's colour over glass
        configuration.appearance.backgroundOpacity = profile.backgroundOpacity
        configuration.appearance.fontName = profile.fontFamily
        configuration.appearance.fontSize = CGFloat(profile.fontSize)
        configuration.appearance.ligatures = profile.ligatures
        configuration.appearance.cursorShape = cursorShape(profile.cursorStyle)
        configuration.appearance.cursorBlink = profile.cursorBlink
        configuration.appearance.horizontalPadding = CGFloat(profile.paddingX)
        configuration.appearance.verticalPadding = CGFloat(profile.paddingY)
        configuration.appearance.minimumContrast = profile.minimumContrast
        configuration.behavior.copyOnSelect = profile.copyOnSelect
        configuration.behavior.scrollbackBytes = profile.scrollbackLimit.rawValue
        configuration.behavior.optionAsAlt = optionAsAlt(profile.optionAsAlt)
        return configuration
    }

    @MainActor
    static func resolveScheme(_ choice: ColorSchemeChoice) -> ThemeScheme {
        switch choice {
        case .light: return .light
        case .dark: return .dark
        case .system:
            let name = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
            return name == .aqua ? .light : .dark
        }
    }

    static func resolveScheme(_ choice: ColorSchemeChoice, system: ColorScheme) -> ThemeScheme {
        switch choice {
        case .light: .light
        case .dark: .dark
        case .system: system == .dark ? .dark : .light
        }
    }

    private static func style(_ choice: TerminalStyleChoice) -> TerminalStyle {
        switch choice {
        case .carrier: .carrier
        case .classic: .classic
        }
    }

    private static func cursorShape(_ choice: TerminalCursorStyleChoice) -> CursorShape {
        switch choice {
        case .block: .block
        case .bar: .bar
        case .underline: .underline
        }
    }

    private static func optionAsAlt(_ choice: TerminalOptionAsAlt) -> OptionAsAlt {
        switch choice {
        case .off: .off
        case .left: .left
        case .right: .right
        case .both: .both
        }
    }
}

extension RGB {
    init(_ color: RGBA) {
        func byte(_ value: Double) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
        self.init(byte(color.red), byte(color.green), byte(color.blue))
    }
}
