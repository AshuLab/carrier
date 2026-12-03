import Foundation

/// The numbers that tune how a terminal pane looks and scrolls (Settings › Terminal: the subsections each group below names), as the preferences keep them.
/// Each is a slider row, and `rows` is the one table the page, the search, the preferences and the mapper read, so they cannot disagree.
/// The ranges and the defaults are the terminal package's (`TerminalConfiguration`), which `CarrierCore` cannot import:
/// `TerminalLookMappingTests` and `TerminalDefaultsTests` compare each with the package's, so they cannot drift apart.
public struct TerminalLookSettings: Equatable, Codable, Sendable {
    // Input and panes › Keyboard and mouse
    public var scrollSpeed = 1.0
    // Text › Line height and styles
    public var lineHeight = 1.0
    public var faintOpacity = 0.5
    public var underlineThickness = 1.0
    public var strikethroughThickness = 1.0
    // Cursor › Shape
    public var cursorThickness = 2.0
    public var unfocusedCursorStroke = 1.0
    // Colors › Search
    public var searchMatchTint = 0.35
    public var searchTextContrast = 4.5
    // Blocks (Spacing and dividers, Block header, Status bars, Failed block, Pointer over a block, Pinned and folded command, Bar and actions)
    public var failureTintOpacity = 0.08
    public var dividerThickness = 1.0
    public var statusBarGap = 3.0
    public var statusBarInset = 1.0
    public var headerFontStep = 2.0
    public var headerGap = 3.0
    public var headerOpacity = 0.5
    public var runningRevealDelay = 0.25
    public var pinnedInset = 6.0
    public var foldedTabWidth = 30.0
    public var foldedTabHeight = 16.0
    public var foldedTabCornerRadius = 4.0
    public var foldedTabBorderWidth = 1.0
    public var chevronWidth = 1.5
    public var hoverTint = 0.05
    public var hoverBorderDarkening = 0.3
    // Command line (Suggestions and busy line, History and completion lists)
    public var suggestionOpacity = 0.4
    public var inactiveOpacity = 0.45
    /// The four limits are whole numbers in the package; they are kept as numbers here so one table serves every row, and are rounded when a pane is given them.
    public var historyMenuMatches = 200.0
    public var completionLimit = 200.0
    public var menuRows = 8.0
    public var historyFileMaxBytes = 4_000_000.0
    /// The lines the command line grows to before it scrolls (Command line › Size): a whole number in the package.
    public var editorMaxLines = 8.0
    // Context chips (Command line › Chips)
    public var chipGap = 6.0
    public var chipIconGap = 4.0
    public var chipFontStep = 2.0
    public var chipPaddingX = 6.0
    public var chipPaddingY = 3.0
    public var chipBackgroundOpacity = 0.04
    public var chipCornerRadius = 4.0
    public var chipBorderOpacity = 0.12
    public var chipDimmedOpacity = 0.55
    /// The weight of the chips' text: a choice, not a slider, so it is not in `rows`.
    public var chipWeight = TerminalChipWeight.regular
    // The history and completions list (Command line › History and completion lists)
    public var menuRowExtra = 8.0
    public var menuRowGap = 4.0
    public var menuRowCornerRadius = 4.0
    public var menuPaddingX = 8.0
    public var menuIconGap = 8.0
    public var menuIconWidth = 14.0
    public var menuIconOpacity = 0.5
    public var menuIconFontStep = 3.0
    public var menuTextOpacity = 0.75
    public var menuEmptyOpacity = 0.45
    public var menuFooterOpacity = 0.4
    public var menuFooterFontStep = 3.0
    // The find bar (Command line › Find bar (⌘F))
    public var findPadding = 6.0
    public var findCornerRadius = 8.0
    public var findMargin = 8.0
    public var findSpacing = 6.0
    public var findFieldMinWidth = 120.0
    public var findFieldMaxWidth = 240.0
    public var findCountMinWidth = 56.0
    /// What the find bar is drawn on: a choice, so it is not in `rows`.
    public var findMaterial = TerminalFindMaterial.regular
    // Alerts and safety › Bell
    public var bellFlashOpacity = 0.12
    public var bellFlashDuration = 0.15
    public var bellMinInterval = 0.2

    public init() {}

    /// The group a row has in this table of looks; the subsection a screen draws it in is `TerminalSettingsTable`'s.
    public enum Group: Sendable { case input, typography, cursor, colors, blocks, commandLine, chips, menu, find, safety }

    /// What a number is measured in, which decides how its value is written.
    public enum Unit: Sendable { case points, percent, seconds, ratio, multiplier, count, megabytes }

    /// A row of the page: what it draws, the search finds and the preference keeps. `title` and `detail` are keys of the copy, read through `Copy.word`.
    public struct Row {
        public let id: String
        public let group: Group
        public let title: String
        public let detail: String
        public let key: PreferenceKey<Double>
        public let range: ClosedRange<Double>
        public let step: Double
        public let unit: Unit
        public let path: WritableKeyPath<TerminalLookSettings, Double>

        init(
            _ id: String, _ group: Group, _ stem: String, _ key: PreferenceKey<Double>, _ range: ClosedRange<Double>, step: Double, _ unit: Unit,
            _ path: WritableKeyPath<TerminalLookSettings, Double>
        ) {
            self.id = id
            self.group = group
            title = "terminalLook" + stem
            detail = "terminalLook" + stem + "Detail"
            self.key = key
            self.range = range
            self.step = step
            self.unit = unit
            self.path = path
        }

        /// What a pane has when nothing was ever stored: the package's default.
        public var defaultValue: Double { TerminalLookSettings()[keyPath: path] }

        /// `value` inside the range; a number that is not finite is the lower bound, as the package does.
        public func clamp(_ value: Double) -> Double { TerminalBlocksSettings.clamp(value, range) }

        /// The value as the row shows it (`3 pt`, `12 %`, `0.25 s`, `4.5 : 1`).
        public func shown(_ value: Double, bundle: Bundle? = nil, locale: Locale = .current) -> String {
            let value = clamp(value)
            switch unit {
            case .points: return Copy.terminalLookPoints(points: Self.number(value, 2, locale), bundle: bundle, locale: locale)
            case .percent: return Copy.terminalLookPercent(percent: Self.number(value * 100, 0, locale), bundle: bundle, locale: locale)
            case .seconds: return Copy.terminalLookSeconds(seconds: Self.number(value, 2, locale), bundle: bundle, locale: locale)
            case .ratio: return Copy.terminalContrastRatio(ratio: Self.number(value, 1, locale), bundle: bundle, locale: locale)
            case .multiplier: return Copy.terminalLookMultiplier(value: Self.number(value, 2, locale), bundle: bundle, locale: locale)
            case .count: return Copy.terminalLookCount(count: Self.number(value, 0, locale), bundle: bundle, locale: locale)
            case .megabytes: return Copy.terminalLookMegabytes(size: Self.number(value / 1_000_000, 1, locale), bundle: bundle, locale: locale)
            }
        }

        /// The value as VoiceOver reads it.
        public func spoken(_ value: Double, bundle: Bundle? = nil, locale: Locale = .current) -> String {
            let value = clamp(value)
            switch unit {
            case .points: return Copy.terminalLookPointsSpoken(points: Self.number(value, 2, locale), bundle: bundle, locale: locale)
            case .percent: return Copy.terminalPercentValue(percent: Int((value * 100).rounded()), bundle: bundle, locale: locale)
            case .seconds: return Copy.terminalSecondsValue(seconds: Self.number(value, 2, locale), bundle: bundle, locale: locale)
            case .ratio: return Copy.terminalContrastRatio(ratio: Self.number(value, 1, locale), bundle: bundle, locale: locale)
            case .multiplier: return Copy.terminalLookMultiplierSpoken(value: Self.number(value, 2, locale), bundle: bundle, locale: locale)
            case .count: return Copy.terminalLookCount(count: Self.number(value, 0, locale), bundle: bundle, locale: locale)
            case .megabytes: return Copy.terminalLookMegabytesSpoken(size: Self.number(value / 1_000_000, 1, locale), bundle: bundle, locale: locale)
            }
        }

        private static func number(_ value: Double, _ digits: Int, _ locale: Locale) -> String {
            value.formatted(.number.precision(.fractionLength(0...digits)).locale(locale))
        }
    }

    /// The lines the terminal command line grows to: the stored number inside its range, whole.
    public static func editorLines(_ stored: Double) -> Int {
        let range = rows.first { $0.id == "editor-max-lines" }?.range ?? 1...20
        return Int(TerminalBlocksSettings.clamp(stored, range).rounded())
    }

    public static func rows(in group: Group) -> [Row] { rows.filter { $0.group == group } }

    /// The rows of a group as the settings index lists them: the id, then the keys of the title and the detail.
    public static func entries(in group: Group) -> [(id: String, title: String, detail: String)] { rows(in: group).map { ($0.id, $0.title, $0.detail) } }

    public static let rows: [Row] = [
        Row("scroll-speed", .input, "ScrollSpeed", Preference.terminalInputScrollSpeed, 0.25...4, step: 0.05, .multiplier, \.scrollSpeed),
        Row("line-height", .typography, "LineHeight", Preference.terminalFontLineHeight, 1...1.6, step: 0.05, .multiplier, \.lineHeight),
        Row("faint-text-opacity", .typography, "FaintOpacity", Preference.terminalFontFaintOpacity, 0.1...1, step: 0.01, .percent, \.faintOpacity),
        Row("underline-thickness", .typography, "UnderlineThickness", Preference.terminalFontUnderlineThickness, 1...4, step: 1, .points, \.underlineThickness),
        Row("strikethrough-thickness", .typography, "StrikethroughThickness", Preference.terminalFontStrikethroughThickness, 1...4, step: 1, .points, \.strikethroughThickness),
        Row("cursor-thickness", .cursor, "CursorThickness", Preference.terminalCursorThickness, 1...6, step: 1, .points, \.cursorThickness),
        Row("unfocused-cursor-stroke", .cursor, "UnfocusedCursorStroke", Preference.terminalCursorUnfocusedStroke, 1...4, step: 1, .points, \.unfocusedCursorStroke),
        Row("search-match-tint", .colors, "SearchMatchTint", Preference.terminalColorsSearchMatchTint, 0...1, step: 0.01, .percent, \.searchMatchTint),
        Row("search-text-contrast", .colors, "SearchTextContrast", Preference.terminalColorsSearchTextContrast, 1...21, step: 0.5, .ratio, \.searchTextContrast),
        Row("failure-tint-opacity", .blocks, "FailureTintOpacity", Preference.terminalBlocksFailureTintOpacity, 0...0.5, step: 0.01, .percent, \.failureTintOpacity),
        Row("divider-thickness", .blocks, "DividerThickness", Preference.terminalBlocksDividerThickness, 1...4, step: 1, .points, \.dividerThickness),
        Row("status-bar-gap", .blocks, "StatusBarGap", Preference.terminalBlocksStatusBarGap, 0...12, step: 1, .points, \.statusBarGap),
        Row("status-bar-inset", .blocks, "StatusBarInset", Preference.terminalBlocksStatusBarInset, 0...8, step: 1, .points, \.statusBarInset),
        Row("header-font-step", .blocks, "HeaderFontStep", Preference.terminalBlocksHeaderFontStep, 0...6, step: 1, .points, \.headerFontStep),
        Row("header-gap", .blocks, "HeaderGap", Preference.terminalBlocksHeaderGap, 0...12, step: 1, .points, \.headerGap),
        Row("header-opacity", .blocks, "HeaderOpacity", Preference.terminalBlocksHeaderOpacity, 0.1...1, step: 0.01, .percent, \.headerOpacity),
        Row("running-reveal-delay", .blocks, "RunningRevealDelay", Preference.terminalBlocksRunningRevealDelay, 0...2, step: 0.05, .seconds, \.runningRevealDelay),
        Row("pinned-inset", .blocks, "PinnedInset", Preference.terminalBlocksPinnedInset, 0...16, step: 1, .points, \.pinnedInset),
        Row("folded-tab-width", .blocks, "FoldedTabWidth", Preference.terminalBlocksFoldedTabWidth, 20...80, step: 1, .points, \.foldedTabWidth),
        Row("folded-tab-height", .blocks, "FoldedTabHeight", Preference.terminalBlocksFoldedTabHeight, 12...40, step: 1, .points, \.foldedTabHeight),
        Row("folded-tab-corner-radius", .blocks, "FoldedTabCornerRadius", Preference.terminalBlocksFoldedTabCornerRadius, 0...12, step: 1, .points, \.foldedTabCornerRadius),
        Row("folded-tab-border", .blocks, "FoldedTabBorderWidth", Preference.terminalBlocksFoldedTabBorderWidth, 0...4, step: 1, .points, \.foldedTabBorderWidth),
        Row("folded-tab-arrow", .blocks, "ChevronWidth", Preference.terminalBlocksChevronWidth, 0.5...4, step: 0.5, .points, \.chevronWidth),
        Row("hover-tint", .blocks, "HoverTint", Preference.terminalBlocksHoverTint, 0...0.5, step: 0.01, .percent, \.hoverTint),
        Row("hover-border-darkening", .blocks, "HoverBorderDarkening", Preference.terminalBlocksHoverBorderDarkening, 0...1, step: 0.01, .percent, \.hoverBorderDarkening),
        Row("suggestion-opacity", .commandLine, "SuggestionOpacity", Preference.terminalInputSuggestionOpacity, 0.1...1, step: 0.01, .percent, \.suggestionOpacity),
        Row("inactive-opacity", .commandLine, "InactiveOpacity", Preference.terminalInputInactiveOpacity, 0.1...1, step: 0.01, .percent, \.inactiveOpacity),
        Row("history-menu-matches", .commandLine, "HistoryMenuMatches", Preference.terminalInputHistoryMenuMatches, 10...1_000, step: 10, .count, \.historyMenuMatches),
        Row("completion-limit", .commandLine, "CompletionLimit", Preference.terminalInputCompletionLimit, 10...1_000, step: 10, .count, \.completionLimit),
        Row("menu-rows", .commandLine, "MenuRows", Preference.terminalInputMenuRows, 3...20, step: 1, .count, \.menuRows),
        Row("history-file-size", .commandLine, "HistoryFileMaxBytes", Preference.terminalInputHistoryFileMaxBytes, 100_000...64_000_000, step: 100_000, .megabytes, \.historyFileMaxBytes),
        Row("editor-max-lines", .commandLine, "EditorMaxLines", Preference.terminalInputEditorMaxLines, 1...20, step: 1, .count, \.editorMaxLines),
        Row("chip-gap", .chips, "ChipGap", Preference.terminalInputChipGap, 0...16, step: 1, .points, \.chipGap),
        Row("chip-icon-gap", .chips, "ChipIconGap", Preference.terminalInputChipIconGap, 0...12, step: 1, .points, \.chipIconGap),
        Row("chip-font-step", .chips, "ChipFontStep", Preference.terminalInputChipFontStep, 0...6, step: 1, .points, \.chipFontStep),
        Row("chip-padding-x", .chips, "ChipPaddingX", Preference.terminalInputChipPaddingX, 0...16, step: 1, .points, \.chipPaddingX),
        Row("chip-padding-y", .chips, "ChipPaddingY", Preference.terminalInputChipPaddingY, 0...12, step: 1, .points, \.chipPaddingY),
        Row("chip-background-opacity", .chips, "ChipBackgroundOpacity", Preference.terminalInputChipBackgroundOpacity, 0...0.5, step: 0.01, .percent, \.chipBackgroundOpacity),
        Row("chip-corner-radius", .chips, "ChipCornerRadius", Preference.terminalInputChipCornerRadius, 0...16, step: 1, .points, \.chipCornerRadius),
        Row("chip-border-opacity", .chips, "ChipBorderOpacity", Preference.terminalInputChipBorderOpacity, 0...1, step: 0.01, .percent, \.chipBorderOpacity),
        Row("chip-dimmed-opacity", .chips, "ChipDimmedOpacity", Preference.terminalInputChipDimmedOpacity, 0.1...1, step: 0.01, .percent, \.chipDimmedOpacity),
        Row("menu-row-extra", .menu, "MenuRowExtra", Preference.terminalInputMenuRowExtra, 0...24, step: 1, .points, \.menuRowExtra),
        Row("menu-row-gap", .menu, "MenuRowGap", Preference.terminalInputMenuRowGap, 0...12, step: 1, .points, \.menuRowGap),
        Row("menu-row-corner-radius", .menu, "MenuRowCornerRadius", Preference.terminalInputMenuRowCornerRadius, 0...16, step: 1, .points, \.menuRowCornerRadius),
        Row("menu-padding-x", .menu, "MenuPaddingX", Preference.terminalInputMenuPaddingX, 0...24, step: 1, .points, \.menuPaddingX),
        Row("menu-icon-gap", .menu, "MenuIconGap", Preference.terminalInputMenuIconGap, 0...16, step: 1, .points, \.menuIconGap),
        Row("menu-icon-width", .menu, "MenuIconWidth", Preference.terminalInputMenuIconWidth, 8...32, step: 1, .points, \.menuIconWidth),
        Row("menu-icon-opacity", .menu, "MenuIconOpacity", Preference.terminalInputMenuIconOpacity, 0.1...1, step: 0.01, .percent, \.menuIconOpacity),
        Row("menu-icon-font-step", .menu, "MenuIconFontStep", Preference.terminalInputMenuIconFontStep, 0...6, step: 1, .points, \.menuIconFontStep),
        Row("menu-text-opacity", .menu, "MenuTextOpacity", Preference.terminalInputMenuTextOpacity, 0.1...1, step: 0.01, .percent, \.menuTextOpacity),
        Row("menu-empty-opacity", .menu, "MenuEmptyOpacity", Preference.terminalInputMenuEmptyOpacity, 0.1...1, step: 0.01, .percent, \.menuEmptyOpacity),
        Row("menu-footer-opacity", .menu, "MenuFooterOpacity", Preference.terminalInputMenuFooterOpacity, 0.1...1, step: 0.01, .percent, \.menuFooterOpacity),
        Row("menu-footer-font-step", .menu, "MenuFooterFontStep", Preference.terminalInputMenuFooterFontStep, 0...6, step: 1, .points, \.menuFooterFontStep),
        Row("find-padding", .find, "FindPadding", Preference.terminalFindPadding, 0...16, step: 1, .points, \.findPadding),
        Row("find-corner-radius", .find, "FindCornerRadius", Preference.terminalFindCornerRadius, 0...24, step: 1, .points, \.findCornerRadius),
        Row("find-margin", .find, "FindMargin", Preference.terminalFindMargin, 0...24, step: 1, .points, \.findMargin),
        Row("find-spacing", .find, "FindSpacing", Preference.terminalFindSpacing, 0...16, step: 1, .points, \.findSpacing),
        Row("find-field-min-width", .find, "FindFieldMinWidth", Preference.terminalFindFieldMinWidth, 60...240, step: 1, .points, \.findFieldMinWidth),
        Row("find-field-max-width", .find, "FindFieldMaxWidth", Preference.terminalFindFieldMaxWidth, 120...480, step: 1, .points, \.findFieldMaxWidth),
        Row("find-count-min-width", .find, "FindCountMinWidth", Preference.terminalFindCountMinWidth, 24...120, step: 1, .points, \.findCountMinWidth),
        Row("bell-flash-opacity", .safety, "BellFlashOpacity", Preference.terminalBehaviorBellFlashOpacity, 0.02...0.5, step: 0.01, .percent, \.bellFlashOpacity),
        Row("bell-flash-duration", .safety, "BellFlashDuration", Preference.terminalBehaviorBellFlashDuration, 0.05...1, step: 0.05, .seconds, \.bellFlashDuration),
        Row("bell-min-interval", .safety, "BellMinInterval", Preference.terminalBehaviorBellMinInterval, 0...2, step: 0.05, .seconds, \.bellMinInterval),
    ]

    /// Every number inside its range, as the package keeps them.
    public var clamped: TerminalLookSettings {
        var result = self
        for row in Self.rows { result[keyPath: row.path] = row.clamp(self[keyPath: row.path]) }
        return result
    }
}

/// The weight of the context chips' text. The names are the terminal package's `ChipWeight` (`TerminalViewLookMappingTests` compares them), which `CarrierCore` cannot import.
public enum TerminalChipWeight: String, CaseIterable, Codable, Sendable {
    case regular, medium, semibold, bold

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .regular: Copy.terminalChipWeight(which: .regular, bundle: bundle, locale: locale)
        case .medium: Copy.terminalChipWeight(which: .medium, bundle: bundle, locale: locale)
        case .semibold: Copy.terminalChipWeight(which: .semibold, bundle: bundle, locale: locale)
        case .bold: Copy.terminalChipWeight(which: .other, bundle: bundle, locale: locale)
        }
    }
}

/// What the find bar is drawn on, one of the system's materials. The names are the package's `FindMaterial`.
public enum TerminalFindMaterial: String, CaseIterable, Codable, Sendable {
    case ultraThin, thin, regular, thick, ultraThick, bar

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .ultraThin: Copy.terminalFindMaterial(which: .ultraThin, bundle: bundle, locale: locale)
        case .thin: Copy.terminalFindMaterial(which: .thin, bundle: bundle, locale: locale)
        case .regular: Copy.terminalFindMaterial(which: .regular, bundle: bundle, locale: locale)
        case .thick: Copy.terminalFindMaterial(which: .thick, bundle: bundle, locale: locale)
        case .ultraThick: Copy.terminalFindMaterial(which: .ultraThick, bundle: bundle, locale: locale)
        case .bar: Copy.terminalFindMaterial(which: .other, bundle: bundle, locale: locale)
        }
    }
}
