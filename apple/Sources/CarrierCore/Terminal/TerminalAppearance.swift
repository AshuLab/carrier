import Foundation

/// Complete high-contrast appearance & typography profile the terminal's configuration is made from.
public struct TerminalAppearanceProfile: Equatable, Sendable {
    public let theme: Theme
    public let scheme: ThemeScheme
    public let accent: AccentColor?
    public let tint: Tint
    public let translucent: Bool
    /// Solid effective RGB background used by the terminal for contrast calculations and subpixel blending.
    public let background: RGBA
    public let backgroundOpacity: Double
    public let foreground: RGBA
    public let boldColor: RGBA
    public let selectionBackground: RGBA
    public let selectionForeground: RGBA
    /// The colour of text inside a selection; `nil` leaves each character its own, which only the person can change.
    public let selectionText: RGBA?
    public let cursorColor: RGBA
    public let cursorText: RGBA
    /// The colours of a search; `nil` is the terminal's own (the palette's yellow over the background, and its bright yellow), which only the person can replace.
    public let searchMatch: RGBA?
    public let searchCurrent: RGBA?
    /// 16-color ANSI palette (0...15) tailored for the active Carrier theme and light/dark scheme.
    public let palette: [RGBA]
    public let fontFamily: String?
    public let fontSize: Double
    public let ligatures: Bool
    public let fontThicken: Bool
    public let boldAsBright: Bool
    public let style: TerminalStyleChoice
    public let cursorStyle: TerminalCursorStyleChoice
    public let cursorBlink: Bool
    public let cursorBlinkInterval: Double
    public let fallbackFonts: [String]
    public let paddingX: Double
    public let paddingY: Double
    public let minimumContrast: Double
    public let dimInactivePanes: Bool
    public let focusFollowsMouse: Bool
    public let optionAsAlt: TerminalOptionAsAlt
    public let copyOnSelect: Bool
    public let scrollbackLimit: TerminalScrollbackLimit
    public let blocks: TerminalBlocksSettings
    public let input: TerminalInputSettings
    public let behavior: TerminalBehaviorSettings
    public let look: TerminalLookSettings

    public init(
        theme: Theme,
        scheme: ThemeScheme = .dark,
        accent: AccentColor? = nil,
        tint: Tint = .off,
        translucent: Bool = false,
        monospace: MonospaceSettings = MonospaceSettings(),
        terminalSettings: TerminalSettings = TerminalSettings()
    ) {
        let resolvedTheme = terminalSettings.effectiveTheme(appTheme: theme)
        let solidSurfaces = themeSurfaces(resolvedTheme, scheme: scheme, accent: accent, tint: tint, translucent: false)
        let background = solidSurfaces.window
        let resolvedAccent = solidSurfaces.accent ?? RGBA(hex: scheme == .dark ? 0x0a84ff : 0x0066cc)

        let preferredInk = RGBA(hex: scheme == .dark ? 0xf2f4f8 : 0x15171c)
        let fallbackDark = RGBA(hex: 0x0a0b0e)
        let fallbackLight = RGBA(hex: 0xffffff)
        let bestInk: RGBA
        if preferredInk.contrastRatio(with: background) >= 7.0 {
            bestInk = preferredInk
        } else {
            bestInk = fallbackLight.contrastRatio(with: background) >= fallbackDark.contrastRatio(with: background)
                ? fallbackLight
                : fallbackDark
        }

        let preferredBold = scheme == .dark ? fallbackLight : fallbackDark
        let boldColor = preferredBold.contrastRatio(with: background) >= bestInk.contrastRatio(with: background)
            ? preferredBold
            : bestInk

        let selectionAlpha = scheme == .dark ? 0.34 : 0.24
        let selectionBackground = background.covered(
            by: RGBA(red: resolvedAccent.red, green: resolvedAccent.green, blue: resolvedAccent.blue, alpha: selectionAlpha)
        )
        let selectionForeground: RGBA
        if bestInk.contrastRatio(with: selectionBackground) >= 6.5 {
            selectionForeground = bestInk
        } else {
            selectionForeground = fallbackLight.contrastRatio(with: selectionBackground) >= fallbackDark.contrastRatio(with: selectionBackground)
                ? fallbackLight
                : fallbackDark
        }

        var cursorColor = resolvedAccent
        if cursorColor.contrastRatio(with: background) < 3.5 {
            for step in 1...10 {
                let candidate = resolvedAccent.blended(toward: bestInk, fraction: Double(step) * 0.1)
                cursorColor = candidate
                if candidate.contrastRatio(with: background) >= 3.5 { break }
            }
        }
        let pureBlack = RGBA(hex: 0x000000)
        let cursorText = fallbackLight.contrastRatio(with: cursorColor) >= pureBlack.contrastRatio(with: cursorColor)
            ? fallbackLight
            : pureBlack

        self.theme = resolvedTheme
        self.scheme = scheme
        self.accent = accent
        self.tint = tint
        self.translucent = translucent
        // a colour the person picked (Settings › Terminal › Colors) replaces that colour of the theme in use, and nothing derived from it
        let colors = terminalSettings.colors
        self.background = colors.background ?? background
        // the person's opacity as it is; until set, glass shows through when windows are translucent and the pane is solid when they are not
        self.backgroundOpacity = terminalSettings.opacity ?? (translucent ? 0.0 : 1.0)
        self.foreground = colors.foreground ?? bestInk
        self.boldColor = colors.bold ?? boldColor
        self.selectionBackground = colors.selection ?? selectionBackground
        self.selectionForeground = selectionForeground
        self.selectionText = colors.selectionText
        self.cursorColor = colors.cursor ?? cursorColor
        self.cursorText = colors.cursorText ?? cursorText
        self.searchMatch = colors.searchMatch
        self.searchCurrent = colors.searchCurrent
        self.palette = themeTerminalPalette(for: resolvedTheme, scheme: scheme).enumerated().map { colors.palette[$0] ?? $1 }
        self.fontFamily = terminalSettings.effectiveFontFamily(appMonospace: monospace)
        self.fontSize = terminalSettings.effectiveFontSize(appMonospace: monospace)
        self.ligatures = terminalSettings.effectiveLigatures(appMonospace: monospace)
        self.fontThicken = terminalSettings.fontThicken
        self.boldAsBright = terminalSettings.boldAsBright
        self.style = terminalSettings.style
        self.cursorStyle = terminalSettings.cursorStyle
        self.cursorBlink = terminalSettings.cursorBlink
        self.cursorBlinkInterval = terminalSettings.cursorBlinkInterval
        self.fallbackFonts = terminalSettings.fallbackFonts
        self.paddingX = terminalSettings.paddingX
        self.paddingY = terminalSettings.paddingY
        self.minimumContrast = terminalSettings.minimumContrast
        self.dimInactivePanes = terminalSettings.dimInactivePanes
        self.focusFollowsMouse = terminalSettings.focusFollowsMouse
        self.optionAsAlt = terminalSettings.optionAsAlt
        self.copyOnSelect = terminalSettings.copyOnSelect
        self.scrollbackLimit = terminalSettings.scrollbackLimit
        self.blocks = terminalSettings.blocks
        self.input = terminalSettings.input
        self.behavior = terminalSettings.behavior
        self.look = terminalSettings.look
    }

    /// Adjusts a terminal foreground color toward `foreground` until it meets `minimumContrast` against `background`.
    public func adjustedForMinimumContrast(_ color: RGBA) -> RGBA {
        guard minimumContrast > 1.0 else { return color }
        if color.contrastRatio(with: background) >= minimumContrast {
            return color
        }
        var adjusted = color
        for step in 1...20 {
            let candidate = color.blended(toward: foreground, fraction: Double(step) * 0.05)
            adjusted = candidate
            if candidate.contrastRatio(with: background) >= minimumContrast {
                break
            }
        }
        return adjusted
    }
}
