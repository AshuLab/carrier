import Foundation

// The shape of Settings › Terminal (docs/specs/terminal-settings-by-type.md): a home of nine screens in three families, and in each screen the subsections
// that are the groups of rows the page had. `TerminalSettingsTable` says which row is in which subsection; the views, the settings index and the visibility
// rule read it, so they cannot disagree.

/// A family of the home: the heading over its cards.
public enum TerminalFamily: String, CaseIterable, Sendable {
    case appearance, blocksAndCommandLine, behavior

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .appearance: Copy.terminalFamily(which: .appearance, bundle: bundle, locale: locale)
        case .blocksAndCommandLine: Copy.terminalFamily(which: .blocksAndCommandLine, bundle: bundle, locale: locale)
        case .behavior: Copy.terminalFamily(which: .behavior, bundle: bundle, locale: locale)
        }
    }

    public var screens: [TerminalScreen] { TerminalScreen.allCases.filter { $0.family == self } }
}

/// A screen of Settings › Terminal: a place of the page whose path is its raw value (`SettingsPlace(.terminal, path: [screen.rawValue])`); the home is the page's empty path.
public enum TerminalScreen: String, CaseIterable, Sendable {
    case styleAndTheme, colors, text, cursor, blocks, commandLine, inputAndPanes, alertsAndSafety, shellAndNewTerminals

    public var family: TerminalFamily {
        switch self {
        case .styleAndTheme, .colors, .text, .cursor: .appearance
        case .blocks, .commandLine: .blocksAndCommandLine
        case .inputAndPanes, .alertsAndSafety, .shellAndNewTerminals: .behavior
        }
    }

    /// The three screens that change nothing a person sees in a pane have no preview, and their cards are compact.
    public var hasPreview: Bool { family != .behavior }

    /// The screens that exist only in the Carrier style and where the shell has Carrier's hooks (`TerminalHiddenCause`).
    public var canBeHidden: Bool { self == .blocks || self == .commandLine }

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .styleAndTheme: Copy.terminalScreen(which: .styleAndTheme, bundle: bundle, locale: locale)
        case .colors: Copy.terminalScreen(which: .colors, bundle: bundle, locale: locale)
        case .text: Copy.terminalScreen(which: .text, bundle: bundle, locale: locale)
        case .cursor: Copy.terminalScreen(which: .cursor, bundle: bundle, locale: locale)
        case .blocks: Copy.terminalScreen(which: .blocks, bundle: bundle, locale: locale)
        case .commandLine: Copy.terminalScreen(which: .commandLine, bundle: bundle, locale: locale)
        case .inputAndPanes: Copy.terminalScreen(which: .inputAndPanes, bundle: bundle, locale: locale)
        case .alertsAndSafety: Copy.terminalScreen(which: .alertsAndSafety, bundle: bundle, locale: locale)
        case .shellAndNewTerminals: Copy.terminalScreen(which: .shellAndNewTerminals, bundle: bundle, locale: locale)
        }
    }

    /// The line under the title, on its card and under it in the toolbar.
    public func detail(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .styleAndTheme: Copy.terminalScreenDetail(which: .styleAndTheme, bundle: bundle, locale: locale)
        case .colors: Copy.terminalScreenDetail(which: .colors, bundle: bundle, locale: locale)
        case .text: Copy.terminalScreenDetail(which: .text, bundle: bundle, locale: locale)
        case .cursor: Copy.terminalScreenDetail(which: .cursor, bundle: bundle, locale: locale)
        case .blocks: Copy.terminalScreenDetail(which: .blocks, bundle: bundle, locale: locale)
        case .commandLine: Copy.terminalScreenDetail(which: .commandLine, bundle: bundle, locale: locale)
        case .inputAndPanes: Copy.terminalScreenDetail(which: .inputAndPanes, bundle: bundle, locale: locale)
        case .alertsAndSafety: Copy.terminalScreenDetail(which: .alertsAndSafety, bundle: bundle, locale: locale)
        case .shellAndNewTerminals: Copy.terminalScreenDetail(which: .shellAndNewTerminals, bundle: bundle, locale: locale)
        }
    }

    public var icon: AppIcon {
        switch self {
        case .styleAndTheme: .brush
        case .colors: .circleFilled
        case .text: .typography
        case .cursor: .pointer
        case .blocks: .layoutRows
        case .commandLine: .squareTerminal
        case .inputAndPanes: .keyboard
        case .alertsAndSafety: .bell
        case .shellAndNewTerminals: .terminal
        }
    }

    /// The path of the place that shows it.
    public var path: [String] { [rawValue] }

    public var subsections: [TerminalSubsection] { TerminalSubsection.allCases.filter { $0.screen == self } }
}

/// A group of rows of a screen. The raw value is the identifier the group's view carries (`SettingsGroup(id:)`), and `titleKey` the copy key of its title.
public enum TerminalSubsection: String, CaseIterable, Sendable {
    case style, theme = "pane-theme", windowAndMargins = "window-and-margins", legibility, textAndBackground = "text-and-background", cursorColors = "cursor-colors", selection, search, ansiColors = "ansi-colors", font = "font-group", lineHeightAndStyles = "line-height-and-styles", fallbackFonts = "fallback-fonts", cursorShape = "cursor-shape", blinking
    case spacingAndDividers = "spacing-and-dividers", blockHeader = "block-header", statusBars = "status-bars", failedBlock = "failed-block", pointerOverBlock = "pointer-over-block"
    case pinnedAndFolded = "pinned-and-folded-command", barAndActions = "bar-and-actions"
    case commandContent = "command-content", commandSize = "command-size", commandChips = "command-chips", suggestionsAndBusyLine = "suggestions-and-busy-line"
    case historyAndCompletionLists = "history-and-completion-lists", find
    case keyboardAndMouse = "keyboard-and-mouse", memory, panes, bell = "bell-group", safety, shell, whenOpens = "when-a-terminal-opens", onClosing = "on-closing"

    public var screen: TerminalScreen {
        switch self {
        case .style, .theme, .windowAndMargins, .legibility: .styleAndTheme
        case .textAndBackground, .cursorColors, .selection, .search, .ansiColors: .colors
        case .font, .lineHeightAndStyles, .fallbackFonts: .text
        case .cursorShape, .blinking: .cursor
        case .spacingAndDividers, .blockHeader, .statusBars, .failedBlock, .pointerOverBlock, .pinnedAndFolded, .barAndActions: .blocks
        case .commandContent, .commandSize, .commandChips, .suggestionsAndBusyLine, .historyAndCompletionLists, .find: .commandLine
        case .keyboardAndMouse, .memory, .panes: .inputAndPanes
        case .bell, .safety: .alertsAndSafety
        case .shell, .whenOpens, .onClosing: .shellAndNewTerminals
        }
    }

    public var titleKey: String {
        switch self {
        case .style: "terminalSettingsStyle"
        case .theme: "terminalSettingsThemeGroup"
        case .windowAndMargins: "terminalSettingsWindowAndMargins"
        case .legibility: "terminalSettingsLegibility"
        case .textAndBackground: "terminalSettingsColorsTextAndBackground"
        case .cursorColors: "terminalSettingsCursor"
        case .selection: "terminalSettingsColorsSelection"
        case .search: "terminalSettingsColorsSearchGroup"
        case .ansiColors: "terminalSettingsColorsAnsi"
        case .font: "terminalSettingsFont"
        case .lineHeightAndStyles: "terminalSettingsLineHeightAndStyles"
        case .fallbackFonts: "terminalSettingsFallbackFonts"
        case .cursorShape: "terminalSettingsCursorShape"
        case .blinking: "terminalSettingsBlinking"
        case .spacingAndDividers: "terminalSettingsBlocksSpacingAndDividers"
        case .blockHeader: "terminalSettingsBlocksBlockHeader"
        case .statusBars: "terminalSettingsBlocksStatusBars"
        case .failedBlock: "terminalSettingsBlocksFailedBlock"
        case .pointerOverBlock: "terminalSettingsBlocksPointerOver"
        case .pinnedAndFolded: "terminalSettingsBlocksPinnedAndFolded"
        case .barAndActions: "terminalSettingsBlocksBarAndActions"
        case .commandContent: "terminalSettingsCommandContent"
        case .commandSize: "terminalSettingsCommandSize"
        case .commandChips: "terminalSettingsCommandChips"
        case .suggestionsAndBusyLine: "terminalSettingsCommandSuggestions"
        case .historyAndCompletionLists: "terminalSettingsCommandLists"
        case .find: "terminalSettingsFind"
        case .keyboardAndMouse: "terminalSettingsKeyboardAndMouse"
        case .memory: "terminalSettingsMemory"
        case .panes: "terminalSettingsPanes"
        case .bell: "terminalSettingsBellGroup"
        case .safety: "terminalSettingsSafetyGroup"
        case .shell: "terminalSettingsShellGroup"
        case .whenOpens: "terminalSettingsWhenOpens"
        case .onClosing: "terminalSettingsOnClosing"
        }
    }
}
