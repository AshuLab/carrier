import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// The defaults of Settings › Terminal against the package's: a preference a person has not touched must leave the terminal as `TerminalConfiguration()` has it,
/// so the two cannot drift apart. Each row names a preference and the package setting it reaches, read from what the app gives a pane (the mapper), not from the
/// constant behind the preference. A difference that is on purpose is an exception with both values and its reason, and the test fails when either value moves.
@Suite struct TerminalDefaultsTests {
    private struct Row {
        let preference: String
        let setting: String
        let app: (TerminalConfiguration, TerminalSettings) -> AnyHashable
        let package: (TerminalConfiguration) -> AnyHashable
        let exception: (app: AnyHashable, package: AnyHashable, why: String)?
    }

    private static func row<Value: Hashable>(
        _ preference: String, _ setting: KeyPath<TerminalConfiguration, Value>, exception: (app: Value, package: Value, why: String)? = nil
    ) -> Row {
        Row(
            preference: preference, setting: "\(setting)", app: { applied, _ in applied[keyPath: setting] }, package: { $0[keyPath: setting] },
            exception: exception.map { (AnyHashable($0.app), AnyHashable($0.package), $0.why) }
        )
    }

    /// What the store sets per pane is not in what the mapper gives: the row reads the preference from the settings the mapper was made from, and an unset one is the package's.
    private static func shellRow(
        _ preference: String, _ setting: String, app: @escaping (TerminalSettings) -> AnyHashable, package: @escaping (TerminalConfiguration) -> AnyHashable
    ) -> Row {
        Row(preference: preference, setting: setting, app: { _, settings in app(settings) }, package: package, exception: nil)
    }

    /// A block action is one switch of the page and one member of the package's set `blocks.actions`: the row says whether the set holds it.
    private static func actionRow(_ preference: String, _ action: BlockAction) -> Row {
        Row(
            preference: preference, setting: "blocks.actions", app: { applied, _ in applied.blocks.actions.contains(action) },
            package: { $0.blocks.actions.contains(action) }, exception: nil
        )
    }

    /// The program of a pane: the preference is `nil`, the login shell, and so is the package's.
    private static let shell = shellRow("terminal.shell.path", "shell.path", app: { $0.shellPath }, package: { $0.shell.path })

    /// The folder, the variables and the removed variables of a new pane: nothing typed is nothing for the package too (the app adds its own per pane, `CarrierTerminalStoreTests`).
    private static let startFolder = shellRow("terminal.shell.startFolder", "shell.workingDirectory", app: { $0.shell.startFolder }, package: { $0.shell.workingDirectory })
    private static let environment = shellRow(
        "terminal.shell.environment", "shell.environment", app: { TerminalShellEnvironment.variables(in: $0.shell.environment) }, package: { $0.shell.environment }
    )
    private static let unsetEnvironment = shellRow(
        "terminal.shell.unsetEnvironment", "shell.unsetEnvironment", app: { TerminalShellEnvironment.removed(in: $0.shell.unsetEnvironment) },
        package: { $0.shell.unsetEnvironment }
    )

    private static let rows: [Row] = [
        row("terminal.style", \.style),
        row("terminal.font.family", \.appearance.fontName),
        row(
            "terminal.font.size", \.appearance.fontSize,
            exception: (app: 12, package: 14, why: "the terminal follows Appearance › Code and output, whose size is 12 until the person chooses another")
        ),
        row("terminal.font.ligatures", \.appearance.ligatures),
        row("terminal.cursor.style", \.appearance.cursorShape),
        row("terminal.cursor.blink", \.appearance.cursorBlink),
        row("terminal.cursor.blinkInterval", \.appearance.cursorBlinkInterval),
        row("terminal.font.fallbacks", \.appearance.fallbackFonts),
        row("terminal.padding.x", \.appearance.horizontalPadding),
        row("terminal.padding.y", \.appearance.verticalPadding),
        row(
            "terminal.minimumContrast", \.appearance.minimumContrast,
            exception: (app: 3, package: 1, why: "Carrier's own default since before the package; the owner decides whether it becomes the package's 1")
        ),
        row("terminal.blocks.spacing", \.blocks.spacing),
        row("terminal.blocks.showDividers", \.blocks.showDividers),
        row("terminal.blocks.dividerOpacity", \.blocks.dividerOpacity),
        row("terminal.blocks.statusBars.succeeded", \.blocks.statusBars.succeeded),
        row("terminal.blocks.statusBars.failed", \.blocks.statusBars.failed),
        row("terminal.blocks.statusBars.running", \.blocks.statusBars.running),
        row("terminal.blocks.statusBarWidth", \.blocks.statusBarWidth),
        row("terminal.blocks.colors.succeeded", \.blocks.colors),
        row("terminal.blocks.hover.color", \.blocks.hover.color),
        row("terminal.blocks.hover.border", \.blocks.hover.border),
        row("terminal.blocks.hover.margin", \.blocks.hover.margin),
        row("terminal.blocks.hover.cornerRadius", \.blocks.hover.cornerRadius),
        row("terminal.blocks.tintFailures", \.blocks.tintFailures),
        row("terminal.blocks.showDuration", \.blocks.showDuration),
        row("terminal.blocks.pinCommand", \.blocks.pinCommand),
        row("terminal.blocks.showBar", \.blocks.showBar),
        actionRow("terminal.blocks.actions.copyCommand", .copyCommand),
        actionRow("terminal.blocks.actions.copyOutput", .copyOutput),
        actionRow("terminal.blocks.actions.selectOutput", .selectOutput),
        actionRow("terminal.blocks.actions.runAgain", .runAgain),
        row("terminal.input.showStop", \.input.showStop),
        row("terminal.input.chips", \.input.chips),
        row("terminal.input.historySize", \.input.historySize),
        row("terminal.input.autosuggestions", \.input.autosuggestions),
        row("terminal.input.completions", \.input.completions),
        row("terminal.input.copyOnSelect", \.behavior.copyOnSelect),
        row("terminal.scrollback.limit", \.behavior.scrollbackBytes),
        row("terminal.input.optionAsAlt", \.behavior.optionAsAlt),
        row("terminal.behavior.bell", \.behavior.bell),
        row("terminal.behavior.confirmUnsafePaste", \.behavior.confirmUnsafePaste),
        row("terminal.behavior.clipboardWrite", \.behavior.clipboardWrite),
        row("terminal.behavior.secureKeyboardEntry", \.behavior.secureKeyboardEntry),
        // the profile of `untouched()` has opaque windows, so an opacity nobody set is the package's 1; with Translucent windows on it is 0 (`TerminalShellSettingsTests`)
        row("terminal.opacity", \.appearance.backgroundOpacity),
        row("terminal.font.faintOpacity", \.appearance.faintOpacity),
        row("terminal.font.underlineThickness", \.appearance.underlineThickness),
        row("terminal.font.strikethroughThickness", \.appearance.strikethroughThickness),
        row("terminal.cursor.thickness", \.appearance.cursorThickness),
        row("terminal.cursor.unfocusedStroke", \.appearance.unfocusedCursorStroke),
        row("terminal.colors.searchMatchTint", \.appearance.searchMatchTint),
        row("terminal.colors.searchTextContrast", \.appearance.searchTextContrast),
        row("terminal.blocks.failureTintOpacity", \.blocks.failureTintOpacity),
        row("terminal.blocks.dividerThickness", \.blocks.dividerThickness),
        row("terminal.blocks.statusBarGap", \.blocks.statusBarGap),
        row("terminal.blocks.statusBarInset", \.blocks.statusBarInset),
        row("terminal.blocks.headerFontStep", \.blocks.headerFontStep),
        row("terminal.blocks.headerGap", \.blocks.headerGap),
        row("terminal.blocks.headerOpacity", \.blocks.headerOpacity),
        row("terminal.blocks.runningRevealDelay", \.blocks.runningRevealDelay),
        row("terminal.blocks.pinnedInset", \.blocks.pinnedInset),
        row("terminal.blocks.foldedTabWidth", \.blocks.foldedTabWidth),
        row("terminal.blocks.foldedTabHeight", \.blocks.foldedTabHeight),
        row("terminal.blocks.foldedTabCornerRadius", \.blocks.foldedTabCornerRadius),
        row("terminal.blocks.foldedTabBorderWidth", \.blocks.foldedTabBorderWidth),
        row("terminal.blocks.chevronWidth", \.blocks.chevronWidth),
        row("terminal.blocks.hover.tint", \.blocks.hover.tint),
        row("terminal.blocks.hover.borderDarkening", \.blocks.hover.borderDarkening),
        row("terminal.input.suggestionOpacity", \.input.suggestionOpacity),
        row("terminal.input.inactiveOpacity", \.input.inactiveOpacity),
        row("terminal.behavior.bellFlashOpacity", \.behavior.bellFlashOpacity),
        row("terminal.behavior.bellFlashDuration", \.behavior.bellFlashDuration),
        row("terminal.behavior.bellMinInterval", \.behavior.bellMinInterval),
        row("terminal.font.thicken", \.appearance.thickenFont),
        row("terminal.font.lineHeight", \.appearance.lineHeight),
        row("terminal.colors.boldAsBright", \.appearance.boldAsBright),
        row("terminal.input.historyMenuMatches", \.input.historyMenuMatches),
        row("terminal.input.completionLimit", \.input.completionLimit),
        row("terminal.input.menuRows", \.input.menuRows),
        row("terminal.input.historyFileMaxBytes", \.input.historyFileMaxBytes),
        row("terminal.input.chipGap", \.input.chipGap),
        row("terminal.input.chipIconGap", \.input.chipIconGap),
        row("terminal.input.chipFontStep", \.input.chipFontStep),
        row("terminal.input.chipWeight", \.input.chipWeight),
        row("terminal.input.chipPaddingX", \.input.chipPaddingX),
        row("terminal.input.chipPaddingY", \.input.chipPaddingY),
        row("terminal.input.chipBackgroundOpacity", \.input.chipBackgroundOpacity),
        row("terminal.input.chipCornerRadius", \.input.chipCornerRadius),
        row("terminal.input.chipBorderOpacity", \.input.chipBorderOpacity),
        row("terminal.input.chipDimmedOpacity", \.input.chipDimmedOpacity),
        row("terminal.input.menuRowExtra", \.input.menuRowExtra),
        row("terminal.input.menuRowGap", \.input.menuRowGap),
        row("terminal.input.menuRowCornerRadius", \.input.menuRowCornerRadius),
        row("terminal.input.menuPaddingX", \.input.menuPaddingX),
        row("terminal.input.menuIconGap", \.input.menuIconGap),
        row("terminal.input.menuIconWidth", \.input.menuIconWidth),
        row("terminal.input.menuIconOpacity", \.input.menuIconOpacity),
        row("terminal.input.menuIconFontStep", \.input.menuIconFontStep),
        row("terminal.input.menuTextOpacity", \.input.menuTextOpacity),
        row("terminal.input.menuEmptyOpacity", \.input.menuEmptyOpacity),
        row("terminal.input.menuFooterOpacity", \.input.menuFooterOpacity),
        row("terminal.input.menuFooterFontStep", \.input.menuFooterFontStep),
        row("terminal.input.editorMaxLines", \.input.editorMaxLines),
        row("terminal.find.material", \.find.material),
        row("terminal.find.padding", \.find.padding),
        row("terminal.find.cornerRadius", \.find.cornerRadius),
        row("terminal.find.margin", \.find.margin),
        row("terminal.find.spacing", \.find.spacing),
        row("terminal.find.fieldMinWidth", \.find.fieldMinWidth),
        row("terminal.find.fieldMaxWidth", \.find.fieldMaxWidth),
        row("terminal.find.countMinWidth", \.find.countMinWidth),
        row("terminal.input.scrollSpeed", \.behavior.scrollSpeed),
        row("terminal.input.programsUseMouse", \.behavior.programsUseMouse),
        row("terminal.input.wordSeparators", \.behavior.wordSeparators),
        shell,
        startFolder,
        environment,
        unsetEnvironment,
    ]

    /// The Terminal preferences that are not compared, and why: they are the app's own, or they do not have a default of their own to compare.
    private static let notCompared: [String: String] = [
        "terminal.blocks.colors.failed": "the package keeps the three bar colours in one `blocks.colors`, compared by the row of terminal.blocks.colors.succeeded",
        "terminal.blocks.colors.running": "the package keeps the three bar colours in one `blocks.colors`, compared by the row of terminal.blocks.colors.succeeded",
        "terminal.shell.integration": "the package has no default to compare: its `shell.integrationDirectory` is nil because it cannot know a folder, and the app sets it per pane when the switch (on by default) is on (`CarrierTerminalStoreTests`)",
        "terminal.theme": "an override of the app's theme: the colours of the pane come from Carrier's twenty themes, not from a default",
        "terminal.panes.dimInactive": "the app's own, not a package setting",
        "terminal.panes.focusFollowsMouse": "the app's own, not a package setting",
        "terminal.confirmCloseRunningProcess": "the app's own, not a package setting",
        "terminal.drawerHeight": "the app's own, not a package setting",
        "terminal.listSize": "the app's own, not a package setting",
        "terminal.groupStyle": "the app's own, not a package setting",
    ]

    /// The setting each row compares, as its path in `TerminalConfiguration` (`appearance.fontSize`): what the completeness test counts as mapped to a preference.
    /// The colours of the theme are rows of their own (`colourRows`): their default is the theme's, which is not a number the package has.
    static var mappedSettings: Set<String> {
        Set(rows.map { $0.setting.replacingOccurrences(of: "\\TerminalConfiguration.", with: "") }).union(TerminalColorsMappingTests.colours.map(\.path))
    }

    /// What a pane is given when nothing was ever stored: the mapper's configuration and the settings it was made from.
    private static func untouched() -> (TerminalConfiguration, TerminalSettings) {
        let suite = "carrier.terminal.defaults.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        let profile = TerminalAppearanceMapper.makeProfile(theme: preferences.theme, scheme: .dark, preferences: preferences, translucent: false)
        return (TerminalAppearanceMapper.configuration(for: profile), preferences.terminal)
    }

    @Test func aPreferenceLeftAloneIsAsThePackageHasIt() {
        let (applied, settings) = Self.untouched()
        let package = TerminalConfiguration()
        for row in Self.rows where row.exception == nil {
            #expect(row.app(applied, settings) == row.package(package), "\(row.preference) is not \(row.setting)'s default in the package")
        }
    }

    @Test func aDifferenceThatIsOnPurposeIsNamedWithBothValues() {
        let (applied, settings) = Self.untouched()
        let package = TerminalConfiguration()
        for row in Self.rows {
            guard let exception = row.exception else { continue }
            #expect(row.app(applied, settings) == exception.app, "\(row.preference): the app's default moved (\(exception.why))")
            #expect(row.package(package) == exception.package, "\(row.preference): the package's default moved (\(exception.why))")
            #expect(exception.app != exception.package, "\(row.preference) no longer differs: take it out of the exceptions")
        }
    }

    @Test func everyTerminalPreferenceIsInTheTableOrSaysWhyItIsNot() {
        let named = Set(Self.rows.map(\.preference)).union(Self.notCompared.keys).union(TerminalColorsMappingTests.colours.map(\.row.key.name))
        // the list size is a `terminal.*` preference on the Sidebar page and the group color a row of Style and theme: both have their lines in `notCompared`
        let all = Set(Preference.resetNames[.terminal] ?? []).union(TerminalSettingsTable.onSidebarPage)
        #expect(all.subtracting(named).isEmpty, "a Terminal preference with no row in the defaults table: \(all.subtracting(named).sorted())")
        #expect(named.subtracting(all).isEmpty, "named in the defaults table but not a Terminal preference: \(named.subtracting(all).sorted())")
        #expect(Set(Self.rows.map(\.preference)).isDisjoint(with: Self.notCompared.keys))
    }

    /// A colour of the theme left on following it stores nothing and reaches the pane as the theme's own: the package's default is the theme the app gives it.
    @Test func aColourLeftOnTheThemeIsTheThemesOwnAndStoresNothing() throws {
        let suite = "carrier.terminal.defaults.colours.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        #expect(preferences.terminal.colors == TerminalColorsSettings())
        for colour in TerminalColorsMappingTests.colours { #expect(defaults.object(forKey: colour.row.key.name) == nil, "\(colour.row.key.name) has a default") }
        let profile = TerminalAppearanceMapper.makeProfile(theme: preferences.theme, scheme: .dark, preferences: preferences, translucent: false)
        let themeOnly = TerminalAppearanceProfile(theme: preferences.theme, scheme: .dark, accent: preferences.accent, tint: preferences.tint, monospace: preferences.monospace)
        #expect(TerminalAppearanceMapper.configuration(for: profile).appearance.theme == TerminalAppearanceMapper.configuration(for: themeOnly).appearance.theme)
    }
}
