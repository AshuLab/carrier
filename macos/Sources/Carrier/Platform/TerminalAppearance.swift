import AppKit
import CarrierCore
import CarrierTerminal
import SwiftUI

/// Maps Carrier theme, palette scheme, and user terminal preferences into the terminal package's configuration.
enum TerminalAppearanceMapper {
    /// A fallback font that is not on this Mac is skipped by the terminal; Settings says so.
    static func isFontInstalled(_ name: String) -> Bool { TerminalConfiguration.Appearance.isInstalled(name) }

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

    /// What every pane is given for a look: the theme's colours and palette (with the ones the person picked in place of the theme's own), type, cursor, padding, contrast and the Settings page's behaviour.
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
            selectionText: profile.selectionText.map(RGB.init),
            palette: profile.palette.map(RGB.init),
            searchMatch: profile.searchMatch.map(RGB.init),
            searchCurrent: profile.searchCurrent.map(RGB.init)
        )
        // glass behind the pane when translucent: the package draws no background then and the card behind it is the theme's colour over glass
        configuration.appearance.backgroundOpacity = profile.backgroundOpacity
        configuration.appearance.fontName = profile.fontFamily
        configuration.appearance.fontSize = CGFloat(profile.fontSize)
        configuration.appearance.ligatures = profile.ligatures
        configuration.appearance.cursorShape = cursorShape(profile.cursorStyle)
        configuration.appearance.cursorBlink = profile.cursorBlink
        configuration.appearance.cursorBlinkInterval = TerminalSettings.clampCursorBlinkInterval(profile.cursorBlinkInterval)
        // an empty list is kept: it means no fallback font, not the package's default list
        configuration.appearance.fallbackFonts = profile.fallbackFonts
        configuration.appearance.horizontalPadding = CGFloat(profile.paddingX)
        configuration.appearance.verticalPadding = CGFloat(profile.paddingY)
        configuration.appearance.minimumContrast = profile.minimumContrast
        configuration.behavior.copyOnSelect = profile.copyOnSelect
        configuration.behavior.scrollbackBytes = profile.scrollbackLimit.rawValue
        configuration.behavior.optionAsAlt = optionAsAlt(profile.optionAsAlt)
        configuration.behavior.bell = BellStyle(rawValue: profile.behavior.bell.rawValue) ?? TerminalConfiguration.Behavior().bell
        configuration.behavior.confirmUnsafePaste = profile.behavior.confirmUnsafePaste
        configuration.behavior.clipboardWrite = ClipboardWrite(rawValue: profile.behavior.clipboardWrite.rawValue) ?? TerminalConfiguration.Behavior().clipboardWrite
        configuration.behavior.secureKeyboardEntry =
            SecureKeyboardEntry(rawValue: profile.behavior.secureKeyboardEntry.rawValue) ?? TerminalConfiguration.Behavior().secureKeyboardEntry
        configuration.blocks = blocks(profile.blocks, theme: configuration.appearance.theme)
        configuration.input = input(profile.input)
        configuration.appearance.thickenFont = profile.fontThicken
        configuration.appearance.boldAsBright = profile.boldAsBright
        configuration.behavior.programsUseMouse = profile.behavior.programsUseMouse
        configuration.behavior.wordSeparators = profile.behavior.wordSeparators
        look(profile.look, into: &configuration)
        return configuration
    }

    /// The numbers that tune the look, each into its package setting; they are inside their ranges already (`TerminalSettings` clamps them) and the package clamps again.
    static func look(_ look: TerminalLookSettings, into configuration: inout TerminalConfiguration) {
        configuration.appearance.lineHeight = look.lineHeight
        configuration.behavior.scrollSpeed = look.scrollSpeed
        configuration.appearance.faintOpacity = look.faintOpacity
        configuration.appearance.underlineThickness = CGFloat(look.underlineThickness)
        configuration.appearance.strikethroughThickness = CGFloat(look.strikethroughThickness)
        configuration.appearance.cursorThickness = CGFloat(look.cursorThickness)
        configuration.appearance.unfocusedCursorStroke = CGFloat(look.unfocusedCursorStroke)
        configuration.appearance.searchMatchTint = look.searchMatchTint
        configuration.appearance.searchTextContrast = look.searchTextContrast
        configuration.blocks.failureTintOpacity = look.failureTintOpacity
        configuration.blocks.dividerThickness = CGFloat(look.dividerThickness)
        configuration.blocks.statusBarGap = CGFloat(look.statusBarGap)
        configuration.blocks.statusBarInset = CGFloat(look.statusBarInset)
        configuration.blocks.headerFontStep = CGFloat(look.headerFontStep)
        configuration.blocks.headerGap = CGFloat(look.headerGap)
        configuration.blocks.headerOpacity = look.headerOpacity
        configuration.blocks.runningRevealDelay = look.runningRevealDelay
        configuration.blocks.pinnedInset = CGFloat(look.pinnedInset)
        configuration.blocks.foldedTabWidth = CGFloat(look.foldedTabWidth)
        configuration.blocks.foldedTabHeight = CGFloat(look.foldedTabHeight)
        configuration.blocks.foldedTabCornerRadius = CGFloat(look.foldedTabCornerRadius)
        configuration.blocks.foldedTabBorderWidth = CGFloat(look.foldedTabBorderWidth)
        configuration.blocks.chevronWidth = CGFloat(look.chevronWidth)
        configuration.blocks.hover.tint = look.hoverTint
        configuration.blocks.hover.borderDarkening = look.hoverBorderDarkening
        configuration.input.suggestionOpacity = look.suggestionOpacity
        configuration.input.inactiveOpacity = look.inactiveOpacity
        // whole numbers in the package, kept as numbers by the table of rows; the package clamps
        configuration.input.historyMenuMatches = whole(look.historyMenuMatches)
        configuration.input.completionLimit = whole(look.completionLimit)
        configuration.input.menuRows = whole(look.menuRows)
        configuration.input.historyFileMaxBytes = whole(look.historyFileMaxBytes)
        configuration.input.editorMaxLines = TerminalLookSettings.editorLines(look.editorMaxLines)
        viewLook(look, into: &configuration)
        configuration.behavior.bellFlashOpacity = look.bellFlashOpacity
        configuration.behavior.bellFlashDuration = look.bellFlashDuration
        configuration.behavior.bellMinInterval = look.bellMinInterval
    }

    /// The look of the package's views: the context chips, the history and completions list and the find bar.
    private static func viewLook(_ look: TerminalLookSettings, into configuration: inout TerminalConfiguration) {
        configuration.input.chipGap = CGFloat(look.chipGap)
        configuration.input.chipIconGap = CGFloat(look.chipIconGap)
        configuration.input.chipFontStep = CGFloat(look.chipFontStep)
        configuration.input.chipWeight = ChipWeight(rawValue: look.chipWeight.rawValue) ?? TerminalConfiguration.Input().chipWeight
        configuration.input.chipPaddingX = CGFloat(look.chipPaddingX)
        configuration.input.chipPaddingY = CGFloat(look.chipPaddingY)
        configuration.input.chipBackgroundOpacity = look.chipBackgroundOpacity
        configuration.input.chipCornerRadius = CGFloat(look.chipCornerRadius)
        configuration.input.chipBorderOpacity = look.chipBorderOpacity
        configuration.input.chipDimmedOpacity = look.chipDimmedOpacity
        configuration.input.menuRowExtra = CGFloat(look.menuRowExtra)
        configuration.input.menuRowGap = CGFloat(look.menuRowGap)
        configuration.input.menuRowCornerRadius = CGFloat(look.menuRowCornerRadius)
        configuration.input.menuPaddingX = CGFloat(look.menuPaddingX)
        configuration.input.menuIconGap = CGFloat(look.menuIconGap)
        configuration.input.menuIconWidth = CGFloat(look.menuIconWidth)
        configuration.input.menuIconOpacity = look.menuIconOpacity
        configuration.input.menuIconFontStep = CGFloat(look.menuIconFontStep)
        configuration.input.menuTextOpacity = look.menuTextOpacity
        configuration.input.menuEmptyOpacity = look.menuEmptyOpacity
        configuration.input.menuFooterOpacity = look.menuFooterOpacity
        configuration.input.menuFooterFontStep = CGFloat(look.menuFooterFontStep)
        configuration.find.material = FindMaterial(rawValue: look.findMaterial.rawValue) ?? TerminalConfiguration.Find().material
        configuration.find.padding = CGFloat(look.findPadding)
        configuration.find.cornerRadius = CGFloat(look.findCornerRadius)
        configuration.find.margin = CGFloat(look.findMargin)
        configuration.find.spacing = CGFloat(look.findSpacing)
        configuration.find.fieldMinWidth = CGFloat(look.findFieldMinWidth)
        configuration.find.fieldMaxWidth = CGFloat(look.findFieldMaxWidth)
        configuration.find.countMinWidth = CGFloat(look.findCountMinWidth)
    }

    private static func whole(_ value: Double) -> Int { value.isFinite ? Int(value.rounded()) : 0 }

    /// The command line's group: the chips by name and in order (none is an empty list, which shows none) and a history size inside the package's range.
    static func input(_ settings: TerminalInputSettings) -> TerminalConfiguration.Input {
        var input = TerminalConfiguration.Input()
        input.chips = settings.chips.compactMap { ContextChip(rawValue: $0.rawValue) }
        input.historySize = TerminalInputSettings.clampHistorySize(settings.historySize)
        input.autosuggestions = settings.autosuggestions
        input.showStop = settings.showStop
        input.completions = settings.completions
        return input
    }

    /// The blocks group. A colour that follows the theme is `nil` for the package, which then follows its own theme: when only some of the three bar colours
    /// are the person's, the others are the theme's own and the package still gets a whole `BlockColors`.
    static func blocks(_ settings: TerminalBlocksSettings, theme: TerminalTheme) -> TerminalConfiguration.Blocks {
        var blocks = TerminalConfiguration.Blocks()
        blocks.spacing = CGFloat(TerminalBlocksSettings.clampSpacing(settings.spacing))
        blocks.showDividers = settings.showDividers
        blocks.dividerOpacity = TerminalBlocksSettings.clampDividerOpacity(settings.dividerOpacity)
        blocks.statusBars = StatusBars(succeeded: settings.statusBarSucceeded, failed: settings.statusBarFailed, running: settings.statusBarRunning)
        blocks.statusBarWidth = CGFloat(TerminalBlocksSettings.clampStatusBarWidth(settings.statusBarWidth))
        if [settings.succeededColor, settings.failedColor, settings.runningColor].contains(where: { $0 != nil }) {
            var colors = BlockColors(theme: theme)
            if let color = settings.succeededColor { colors.succeeded = RGB(color) }
            if let color = settings.failedColor { colors.failed = RGB(color) }
            if let color = settings.runningColor { colors.running = RGB(color) }
            blocks.colors = colors
        }
        blocks.hover.color = settings.hoverColor.map(RGB.init)
        blocks.hover.border = settings.hoverBorder
        blocks.hover.margin = CGFloat(TerminalBlocksSettings.clampHoverMargin(settings.hoverMargin))
        blocks.hover.cornerRadius = CGFloat(TerminalBlocksSettings.clampHoverCornerRadius(settings.hoverCornerRadius))
        blocks.tintFailures = settings.tintFailures
        blocks.showDuration = settings.showDuration
        blocks.pinCommand = settings.pinCommand
        blocks.showBar = settings.showBar
        blocks.actions = Set(
            BlockAction.allCases.filter { action in
                switch action {
                case .copyCommand: settings.copyCommand
                case .copyOutput: settings.copyOutput
                case .selectOutput: settings.selectOutput
                case .runAgain: settings.runAgain
                }
            })
        return blocks
    }

    /// What a theme that picks none of the two search colours gives for them: the terminal derives them from the palette, so the answer is the terminal's.
    static func followedSearchColors(of profile: TerminalAppearanceProfile) -> (match: RGBA, current: RGBA) {
        let colors = configuration(for: profile).searchColors
        return (RGBA(colors.match), RGBA(colors.current))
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

extension RGBA {
    /// The theme's colour as the app's: a colour the package derived (the search's) shown in a row of Settings.
    init(_ color: RGB) {
        self.init(red: Double(color.r) / 255, green: Double(color.g) / 255, blue: Double(color.b) / 255)
    }
}
