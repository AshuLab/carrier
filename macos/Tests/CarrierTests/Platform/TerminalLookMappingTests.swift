import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// The sliders that tune how a pane looks (`TerminalLookSettings`) against the terminal package: the same ranges and defaults, and what each preference becomes in the
/// configuration a pane is given and in a pane that is already open. `table` names the package's setting of every row, so a row nobody mapped fails.
@MainActor
@Suite struct TerminalLookMappingTests {
    private struct Pair {
        let id: String
        let range: ClosedRange<Double>
        let read: (TerminalConfiguration) -> Double
        let write: (inout TerminalConfiguration, Double) -> Void
    }

    private static func cg(_ range: ClosedRange<CGFloat>) -> ClosedRange<Double> { Double(range.lowerBound)...Double(range.upperBound) }

    private static func pair(
        _ id: String, _ range: ClosedRange<Double>, _ path: WritableKeyPath<TerminalConfiguration, Double>
    ) -> Pair {
        Pair(id: id, range: range, read: { $0[keyPath: path] }, write: { $0[keyPath: path] = $1 })
    }

    private static func pair(
        _ id: String, _ range: ClosedRange<CGFloat>, _ path: WritableKeyPath<TerminalConfiguration, CGFloat>
    ) -> Pair {
        Pair(id: id, range: cg(range), read: { Double($0[keyPath: path]) }, write: { $0[keyPath: path] = CGFloat($1) })
    }

    private static func pair(_ id: String, _ range: ClosedRange<Int>, _ path: WritableKeyPath<TerminalConfiguration, Int>) -> Pair {
        Pair(id: id, range: Double(range.lowerBound)...Double(range.upperBound), read: { Double($0[keyPath: path]) }, write: { $0[keyPath: path] = Int($1) })
    }

    private typealias A = TerminalConfiguration.Appearance
    private typealias B = TerminalConfiguration.Blocks
    private typealias I = TerminalConfiguration.Input
    private typealias F = TerminalConfiguration.Find

    /// Each row of the page, by its identifier: the package's range and the package's setting.
    private static let table: [Pair] = [
        pair("scroll-speed", TerminalConfiguration.Behavior.scrollSpeedRange, \.behavior.scrollSpeed),
        pair("line-height", A.lineHeightRange, \.appearance.lineHeight),
        pair("history-menu-matches", TerminalConfiguration.Input.historyMenuMatchesRange, \.input.historyMenuMatches),
        pair("completion-limit", TerminalConfiguration.Input.completionLimitRange, \.input.completionLimit),
        pair("menu-rows", TerminalConfiguration.Input.menuRowsRange, \.input.menuRows),
        pair("history-file-size", TerminalConfiguration.Input.historyFileMaxBytesRange, \.input.historyFileMaxBytes),
        pair("faint-text-opacity", A.faintOpacityRange, \.appearance.faintOpacity),
        pair("underline-thickness", A.decorationThicknessRange, \.appearance.underlineThickness),
        pair("strikethrough-thickness", A.decorationThicknessRange, \.appearance.strikethroughThickness),
        pair("cursor-thickness", A.cursorThicknessRange, \.appearance.cursorThickness),
        pair("unfocused-cursor-stroke", A.unfocusedCursorStrokeRange, \.appearance.unfocusedCursorStroke),
        pair("search-match-tint", A.searchMatchTintRange, \.appearance.searchMatchTint),
        pair("search-text-contrast", A.searchTextContrastRange, \.appearance.searchTextContrast),
        pair("failure-tint-opacity", B.failureTintOpacityRange, \.blocks.failureTintOpacity),
        pair("divider-thickness", B.dividerThicknessRange, \.blocks.dividerThickness),
        pair("status-bar-gap", B.statusBarGapRange, \.blocks.statusBarGap),
        pair("status-bar-inset", B.statusBarInsetRange, \.blocks.statusBarInset),
        pair("header-font-step", B.headerFontStepRange, \.blocks.headerFontStep),
        pair("header-gap", B.headerGapRange, \.blocks.headerGap),
        pair("header-opacity", B.headerOpacityRange, \.blocks.headerOpacity),
        pair("running-reveal-delay", B.runningRevealDelayRange, \.blocks.runningRevealDelay),
        pair("pinned-inset", B.pinnedInsetRange, \.blocks.pinnedInset),
        pair("folded-tab-width", B.foldedTabWidthRange, \.blocks.foldedTabWidth),
        pair("folded-tab-height", B.foldedTabHeightRange, \.blocks.foldedTabHeight),
        pair("folded-tab-corner-radius", B.foldedTabCornerRadiusRange, \.blocks.foldedTabCornerRadius),
        pair("folded-tab-border", B.foldedTabBorderWidthRange, \.blocks.foldedTabBorderWidth),
        pair("folded-tab-arrow", B.chevronWidthRange, \.blocks.chevronWidth),
        pair("hover-tint", BlockHover.tintRange, \.blocks.hover.tint),
        pair("hover-border-darkening", BlockHover.borderDarkeningRange, \.blocks.hover.borderDarkening),
        pair("suggestion-opacity", TerminalConfiguration.Input.opacityRange, \.input.suggestionOpacity),
        pair("inactive-opacity", TerminalConfiguration.Input.opacityRange, \.input.inactiveOpacity),
        pair("editor-max-lines", I.editorMaxLinesRange, \.input.editorMaxLines),
        pair("chip-gap", I.chipGapRange, \.input.chipGap),
        pair("chip-icon-gap", I.chipIconGapRange, \.input.chipIconGap),
        pair("chip-font-step", I.chipFontStepRange, \.input.chipFontStep),
        pair("chip-padding-x", I.chipPaddingXRange, \.input.chipPaddingX),
        pair("chip-padding-y", I.chipPaddingYRange, \.input.chipPaddingY),
        pair("chip-background-opacity", I.chipBackgroundOpacityRange, \.input.chipBackgroundOpacity),
        pair("chip-corner-radius", I.chipCornerRadiusRange, \.input.chipCornerRadius),
        pair("chip-border-opacity", I.chipBorderOpacityRange, \.input.chipBorderOpacity),
        pair("chip-dimmed-opacity", I.chipDimmedOpacityRange, \.input.chipDimmedOpacity),
        pair("menu-row-extra", I.menuRowExtraRange, \.input.menuRowExtra),
        pair("menu-row-gap", I.menuRowGapRange, \.input.menuRowGap),
        pair("menu-row-corner-radius", I.menuRowCornerRadiusRange, \.input.menuRowCornerRadius),
        pair("menu-padding-x", I.menuPaddingXRange, \.input.menuPaddingX),
        pair("menu-icon-gap", I.menuIconGapRange, \.input.menuIconGap),
        pair("menu-icon-width", I.menuIconWidthRange, \.input.menuIconWidth),
        pair("menu-icon-opacity", I.menuOpacityRange, \.input.menuIconOpacity),
        pair("menu-icon-font-step", I.menuIconFontStepRange, \.input.menuIconFontStep),
        pair("menu-text-opacity", I.menuOpacityRange, \.input.menuTextOpacity),
        pair("menu-empty-opacity", I.menuOpacityRange, \.input.menuEmptyOpacity),
        pair("menu-footer-opacity", I.menuOpacityRange, \.input.menuFooterOpacity),
        pair("menu-footer-font-step", I.menuFooterFontStepRange, \.input.menuFooterFontStep),
        pair("find-padding", F.paddingRange, \.find.padding),
        pair("find-corner-radius", F.cornerRadiusRange, \.find.cornerRadius),
        pair("find-margin", F.marginRange, \.find.margin),
        pair("find-spacing", F.spacingRange, \.find.spacing),
        pair("find-field-min-width", F.fieldMinWidthRange, \.find.fieldMinWidth),
        pair("find-field-max-width", F.fieldMaxWidthRange, \.find.fieldMaxWidth),
        pair("find-count-min-width", F.countMinWidthRange, \.find.countMinWidth),
        pair("bell-flash-opacity", TerminalConfiguration.Behavior.bellFlashOpacityRange, \.behavior.bellFlashOpacity),
        pair("bell-flash-duration", TerminalConfiguration.Behavior.bellFlashDurationRange, \.behavior.bellFlashDuration),
        pair("bell-min-interval", TerminalConfiguration.Behavior.bellMinIntervalRange, \.behavior.bellMinInterval),
    ]

    private func configuration(_ look: TerminalLookSettings, thicken: Bool = false) -> TerminalConfiguration {
        let profile = TerminalAppearanceProfile(theme: .carrier, scheme: .dark, terminalSettings: TerminalSettings(fontThicken: thicken, look: look))
        return TerminalAppearanceMapper.configuration(for: profile)
    }

    private func isolated() -> (AppPreferences, UserDefaults, () -> Void) {
        let suite = "carrier.terminal.look.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (AppPreferences(defaults: defaults), defaults, { defaults.removePersistentDomain(forName: suite) })
    }

    @Test func everyRowHasItsPackageSettingAndNoneIsListedTwice() {
        let ids = TerminalLookSettings.rows.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(Set(ids) == Set(Self.table.map(\.id)), "a row with no setting in the table, or the other way round")
        #expect(Set(TerminalLookSettings.rows.map(\.key.name)).count == ids.count)
        // every key is a Terminal preference, so Reset clears it
        #expect(Set(TerminalLookSettings.rows.map(\.key.name)).isSubset(of: Set(Preference.resetNames[.terminal] ?? [])))
    }

    @Test func theRangesAndTheDefaultsAreThePackages() throws {
        let package = TerminalConfiguration()
        for pair in Self.table {
            let row = try #require(TerminalLookSettings.rows.first { $0.id == pair.id })
            #expect(row.range == pair.range, "\(pair.id)'s range")
            #expect(row.defaultValue == pair.read(package), "\(pair.id)'s default")
            #expect(row.key.defaultValue == pair.read(package), "\(pair.id)'s preference default")
            #expect(row.range.contains(row.defaultValue))
        }
    }

    @Test func aPreferenceLeftAloneGivesThePaneThePackagesOwnLook() {
        #expect(configuration(TerminalLookSettings()).appearance.thickenFont == TerminalConfiguration().appearance.thickenFont)
        let applied = configuration(TerminalLookSettings())
        for pair in Self.table { #expect(pair.read(applied) == pair.read(TerminalConfiguration()), "\(pair.id)") }
    }

    @Test func everyRowReachesItsPackageSetting() throws {
        for row in TerminalLookSettings.rows {
            let pair = try #require(Self.table.first { $0.id == row.id })
            var look = TerminalLookSettings()
            look[keyPath: row.path] = row.range.upperBound
            #expect(pair.read(configuration(look)) == row.range.upperBound, "\(row.id) at the top of its range")
            look[keyPath: row.path] = row.range.lowerBound
            #expect(pair.read(configuration(look)) == row.range.lowerBound, "\(row.id) at the bottom of its range")
        }
    }

    @Test func aNumberOutsideItsRangeOrNotFiniteReachesThePaneClamped() throws {
        for row in TerminalLookSettings.rows {
            let pair = try #require(Self.table.first { $0.id == row.id })
            for (given, expected) in [(row.range.upperBound + 100, row.range.upperBound), (row.range.lowerBound - 100, row.range.lowerBound),
                                      (Double.nan, row.range.lowerBound), (.infinity, row.range.lowerBound), (-.infinity, row.range.lowerBound)] {
                var look = TerminalLookSettings()
                look[keyPath: row.path] = given
                #expect(pair.read(configuration(look)) == expected, "\(row.id) given \(given)")
            }
        }
    }

    @Test func aStoredNumberOutsideItsRangeReadsClamped() throws {
        let (preferences, defaults, cleanup) = isolated()
        defer { cleanup() }
        defaults.set(900.0, forKey: Preference.terminalBlocksDividerThickness.name)
        defaults.set(-5.0, forKey: Preference.terminalBlocksFoldedTabWidth.name)
        #expect(preferences.terminal.look.dividerThickness == 4 && preferences.terminal.look.foldedTabWidth == 20)
        // what is written is clamped too
        var terminal = preferences.terminal
        terminal.look.chevronWidth = 40
        preferences.terminal = terminal
        #expect(defaults.double(forKey: Preference.terminalBlocksChevronWidth.name) == 4)
    }

    @Test func eachRowWritesItsOwnKeyAndNothingElse() throws {
        let (preferences, defaults, cleanup) = isolated()
        defer { cleanup() }
        for row in TerminalLookSettings.rows {
            var terminal = preferences.terminal
            terminal.look[keyPath: row.path] = row.range.upperBound
            preferences.terminal = terminal
            #expect(defaults.double(forKey: row.key.name) == row.range.upperBound, "\(row.id)")
            #expect(preferences.terminal.look[keyPath: row.path] == row.range.upperBound, "\(row.id)")
        }
    }

    @Test func theValueIsWrittenInItsUnit() throws {
        func row(_ id: String) throws -> TerminalLookSettings.Row { try #require(TerminalLookSettings.rows.first { $0.id == id }) }
        let en = (bundle: Copy.bundle("en"), locale: Locale(identifier: "en_US"))
        #expect(try row("divider-thickness").shown(1, bundle: en.bundle, locale: en.locale) == "1 pt")
        #expect(try row("folded-tab-arrow").shown(1.5, bundle: en.bundle, locale: en.locale) == "1.5 pt")
        #expect(try row("failure-tint-opacity").shown(0.08, bundle: en.bundle, locale: en.locale) == "8 %")
        #expect(try row("running-reveal-delay").shown(0.25, bundle: en.bundle, locale: en.locale) == "0.25 s")
        #expect(try row("search-text-contrast").shown(4.5, bundle: en.bundle, locale: en.locale) == "4.5 : 1")
        #expect(try row("header-gap").spoken(3, bundle: en.bundle, locale: en.locale) == "3 points")
        #expect(try row("header-opacity").spoken(0.5, bundle: en.bundle, locale: en.locale) == "50 percent")
        #expect(try row("bell-min-interval").shown(0.2, bundle: Copy.bundle("es"), locale: Locale(identifier: "es_AR")) == "0,2 s")
        #expect(try row("header-gap").shown(.nan, bundle: en.bundle, locale: en.locale) == "0 pt", "not finite is the lower bound")
        #expect(try row("line-height").shown(1.25, bundle: en.bundle, locale: en.locale) == "1.25 ×")
        #expect(try row("scroll-speed").spoken(2, bundle: en.bundle, locale: en.locale) == "2 times")
        #expect(try row("menu-rows").shown(8, bundle: en.bundle, locale: en.locale) == "8")
        #expect(try row("history-file-size").shown(4_000_000, bundle: en.bundle, locale: en.locale) == "4 MB")
        #expect(try row("history-file-size").shown(1_500_000, bundle: Copy.bundle("es"), locale: Locale(identifier: "es_AR")) == "1,5 MB")
        #expect(try row("history-file-size").spoken(100_000, bundle: en.bundle, locale: en.locale) == "0.1 megabytes")
    }

    // MARK: Open panes

    private func store(_ preferences: AppPreferences) -> CarrierTerminalStore {
        CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: preferences, scheme: .dark, processEnvironment: ["SHELL": "/bin/sh"]
        )
    }

    @Test func everyRowReachesAnOpenPaneAtOnce() throws {
        let (preferences, _, cleanup) = isolated()
        defer { cleanup() }
        let store = store(preferences)
        defer { store.teardownAll() }
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true")
        let session = try #require(store.session(for: tab.activePaneId))
        for pair in Self.table { #expect(pair.read(session.configuration) == pair.read(TerminalConfiguration()), "\(pair.id) starts as the package has it") }

        var terminal = preferences.terminal
        for row in TerminalLookSettings.rows { terminal.look[keyPath: row.path] = row.range.upperBound }
        preferences.terminal = terminal
        store.syncAppearance(preferences: preferences, scheme: .dark)
        for row in TerminalLookSettings.rows {
            let pair = try #require(Self.table.first { $0.id == row.id })
            #expect(pair.read(session.configuration) == row.range.upperBound, "\(row.id) reached the open pane")
        }
        // and back to the default
        preferences.terminal = TerminalSettings(shell: preferences.terminal.shell)
        store.syncAppearance(preferences: preferences, scheme: .dark)
        for pair in Self.table { #expect(pair.read(session.configuration) == pair.read(TerminalConfiguration()), "\(pair.id) is back") }
    }

    @Test func thickenFontReachesTheOpenPanesAndTheNewOnes() throws {
        let (preferences, _, cleanup) = isolated()
        defer { cleanup() }
        let store = store(preferences)
        defer { store.teardownAll() }
        let first = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId))
        #expect(first.configuration.appearance.thickenFont == false)
        var terminal = preferences.terminal
        terminal.fontThicken = true
        preferences.terminal = terminal
        store.syncAppearance(preferences: preferences, scheme: .dark)
        #expect(first.configuration.appearance.thickenFont, "an open pane thickens")
        let second = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId))
        #expect(second.configuration.appearance.thickenFont, "a new pane thickens")
        terminal.fontThicken = false
        preferences.terminal = terminal
        store.syncAppearance(preferences: preferences, scheme: .dark)
        #expect(first.configuration.appearance.thickenFont == false && second.configuration.appearance.thickenFont == false)
    }

    @Test func theMouseTheWordsTheBoldAndTheSelectedTextReachOpenPanes() throws {
        let (preferences, _, cleanup) = isolated()
        defer { cleanup() }
        let store = store(preferences)
        defer { store.teardownAll() }
        let session = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId))
        let usual = TerminalConfiguration()
        #expect(session.configuration.behavior.programsUseMouse == usual.behavior.programsUseMouse)
        #expect(session.configuration.behavior.wordSeparators == usual.behavior.wordSeparators)
        #expect(session.configuration.appearance.boldAsBright == usual.appearance.boldAsBright)
        #expect(session.configuration.appearance.theme.selectionText == nil)

        var terminal = preferences.terminal
        terminal.behavior.programsUseMouse = false
        terminal.behavior.wordSeparators = "/ /ab-"
        terminal.boldAsBright = true
        terminal.colors.selectionText = RGBA(red: 1, green: 0, blue: 0)
        preferences.terminal = terminal
        store.syncAppearance(preferences: preferences, scheme: .dark)
        #expect(session.configuration.behavior.programsUseMouse == false)
        #expect(session.configuration.behavior.wordSeparators == "/ab-", "kept by the package's rule: once each, no blanks")
        #expect(session.configuration.appearance.boldAsBright)
        #expect(session.configuration.appearance.theme.selectionText == RGB(255, 0, 0))
    }

    @Test func theWordSeparatorsRuleIsThePackages() {
        #expect(TerminalWordSeparators.defaultText == WordSeparators.defaultText)
        #expect(TerminalWordSeparators.maxCount == WordSeparators.maxCount)
        let long = String(String.UnicodeScalarView((0x21..<0x300).compactMap { Unicode.Scalar($0) }))
        let samples: [String] = ["", "  \t ", "aab/ba/", "a b\u{0}c\u{7F}d", "xxxxx\u{4E00}││", long, "😀😀a", "e\u{301}\u{301}x"]
        for sample in samples {
            #expect(TerminalWordSeparators.normalized(sample) == WordSeparators.normalized(sample), Comment(rawValue: sample.debugDescription))
        }
    }

    @Test func theSearchTintOfSettingsIsTheOneTheColorsPageShows() {
        var look = TerminalLookSettings()
        let profile = { TerminalAppearanceProfile(theme: .carrier, scheme: .dark, terminalSettings: TerminalSettings(look: look)) }
        let usual = TerminalAppearanceMapper.followedSearchColors(of: profile())
        look.searchMatchTint = 0.9
        #expect(TerminalAppearanceMapper.followedSearchColors(of: profile()).match != usual.match)
        #expect(TerminalAppearanceMapper.followedSearchColors(of: profile()).current == usual.current)
    }
}
