import Foundation

/// A row of Settings › Terminal: the identifier its view carries (`SettingsTabRow(id:)`), the preference keys it edits (none for a row that only lists, as each chip's),
/// the subsection it is drawn in, and whether it is fine tuning, which a screen folds behind its "Fine tuning" disclosure (the search tuning rows of Colors,
/// the styles of Text, the thicknesses of Cursor, the finer rows of each subsection of Blocks and Command line and of the find bar, and the bell's least interval).
public struct TerminalSettingsRow: Equatable, Sendable {
    public let subsection: TerminalSubsection
    public let id: String
    public let keys: [String]
    public var fine = false

    public var screen: TerminalScreen { subsection.screen }
}

/// The one table of Settings › Terminal: every row of the page, in the order its screen draws it, with the screen it is on. A row that has a number to tune is
/// listed from `TerminalLookSettings.rows` and a colour from `TerminalColorsSettings`, the tables the views and the preferences read, so none is written twice.
public enum TerminalSettingsTable {
    /// What has a `terminal.*` preference and no row: the drawer is resized by dragging it.
    public static let noRow: Set<String> = [Preference.terminalDrawerHeight.name]
    /// What is a `terminal.*` preference and has its row on the Sidebar page.
    public static let onSidebarPage: Set<String> = [Preference.terminalListSize.name]

    /// The rows of Blocks that make the preview draw the pointer over a block while one is the last the person changed or focused: the hover, the bar and its actions.
    public static let simulatesPointerOverBlock: Set<String> = [
        "hover-fill-color", "hover-tint", "hover-border", "hover-border-darkening", "hover-margin", "hover-corner-radius",
        "block-controls", "block-action-copy-command", "block-action-copy-output", "block-action-select-output", "block-action-run-again",
    ]

    /// The rows of Command line that make the preview draw a running command while one is the last the person changed or focused: Stop, the dimmed chip and the busy line.
    public static let simulatesRunningCommand: Set<String> = ["stop-button", "chip-dimmed-opacity", "inactive-opacity"]
    /// The rows of Command line that make the Lists mode draw the completion list; the other rows of the lists draw the history.
    public static let choosesCompletionList: Set<String> = ["tab-completion", "completion-limit"]

    public static let rows: [TerminalSettingsRow] = {
        func row(_ subsection: TerminalSubsection, _ id: String, _ keys: String..., fine: Bool = false) -> TerminalSettingsRow {
            TerminalSettingsRow(subsection: subsection, id: id, keys: keys, fine: fine)
        }
        /// The slider rows with these identifiers, in this order, fine tuning unless `fine` says otherwise.
        func looks(_ subsection: TerminalSubsection, _ ids: String..., fine: Bool = true) -> [TerminalSettingsRow] {
            ids.compactMap { id in TerminalLookSettings.rows.first { $0.id == id } }.map { TerminalSettingsRow(subsection: subsection, id: $0.id, keys: [$0.key.name], fine: fine) }
        }
        func sliders(_ subsection: TerminalSubsection, _ group: TerminalLookSettings.Group, fine: Bool = false, where keep: (String) -> Bool = { _ in true }) -> [TerminalSettingsRow] {
            TerminalLookSettings.rows(in: group).filter { keep($0.id) }.map { TerminalSettingsRow(subsection: subsection, id: $0.id, keys: [$0.key.name], fine: fine) }
        }
        func colors(_ subsection: TerminalSubsection) -> [TerminalSettingsRow] {
            (subsection == .ansiColors ? TerminalColorsSettings.paletteRows : TerminalColorsSettings.rows).filter { $0.subsection == subsection }
                .map { TerminalSettingsRow(subsection: subsection, id: $0.id, keys: [$0.key.name]) }
        }
        return [
            [
                row(.theme, "theme", Preference.terminalTheme.name), row(.theme, "group-style", Preference.terminalGroupStyle.name),
                row(.style, "terminal-style", Preference.terminalStyle.name),
                row(.windowAndMargins, "terminal-opacity", Preference.terminalOpacity.name),
                row(.windowAndMargins, "horizontal-padding", Preference.terminalPaddingX.name), row(.windowAndMargins, "vertical-padding", Preference.terminalPaddingY.name),
                row(.legibility, "minimum-contrast", Preference.terminalMinimumContrast.name),
            ],
            colors(.textAndBackground), [row(.textAndBackground, "bold-as-bright", Preference.terminalColorsBoldAsBright.name)],
            colors(.cursorColors), colors(.selection), colors(.search), sliders(.search, .colors, fine: true),
            colors(.ansiColors),
            [
                row(.font, "font", Preference.terminalFontFamily.name), row(.font, "size", Preference.terminalFontSize.name),
                row(.font, "ligatures", Preference.terminalFontLigatures.name), row(.font, "thicken-font", Preference.terminalFontThicken.name),
            ],
            // the line height is everyday; the faint text and the two line thicknesses are fine tuning
            sliders(.lineHeightAndStyles, .typography) { $0 == "line-height" }, sliders(.lineHeightAndStyles, .typography, fine: true) { $0 != "line-height" },
            [row(.fallbackFonts, "fallback-font-list", Preference.terminalFontFallbacks.name)],
            [row(.cursorShape, "cursor-style", Preference.terminalCursorStyle.name)], sliders(.cursorShape, .cursor, fine: true),
            [row(.blinking, "blink-cursor", Preference.terminalCursorBlink.name), row(.blinking, "blink-interval", Preference.terminalCursorBlinkInterval.name)],
            // Blocks: the everyday rows of each subsection, then its fine tuning (the sliders are listed from `TerminalLookSettings` by identifier, the rest are views of their own)
            [row(.spacingAndDividers, "block-spacing", Preference.terminalBlocksSpacing.name), row(.spacingAndDividers, "show-dividers", Preference.terminalBlocksShowDividers.name)],
            [row(.spacingAndDividers, "divider-opacity", Preference.terminalBlocksDividerOpacity.name, fine: true)], looks(.spacingAndDividers, "divider-thickness"),
            [row(.blockHeader, "show-duration", Preference.terminalBlocksShowDuration.name)], looks(.blockHeader, "header-font-step", "header-gap", "header-opacity"),
            [
                row(.statusBars, "status-bar-succeeded", Preference.terminalBlocksStatusBarsSucceeded.name), row(.statusBars, "status-bar-failed", Preference.terminalBlocksStatusBarsFailed.name),
                row(.statusBars, "status-bar-running", Preference.terminalBlocksStatusBarsRunning.name), row(.statusBars, "succeeded-bar-color", Preference.terminalBlocksColorsSucceeded.name),
                row(.statusBars, "failed-bar-color", Preference.terminalBlocksColorsFailed.name), row(.statusBars, "running-bar-color", Preference.terminalBlocksColorsRunning.name),
                row(.statusBars, "status-bar-width", Preference.terminalBlocksStatusBarWidth.name),
            ],
            looks(.statusBars, "status-bar-gap", "status-bar-inset"),
            [row(.failedBlock, "tint-failures", Preference.terminalBlocksTintFailures.name)], looks(.failedBlock, "failure-tint-opacity"),
            [row(.pointerOverBlock, "hover-fill-color", Preference.terminalBlocksHoverColor.name)], looks(.pointerOverBlock, "hover-tint", fine: false),
            [row(.pointerOverBlock, "hover-border", Preference.terminalBlocksHoverBorder.name)], looks(.pointerOverBlock, "hover-border-darkening"),
            [
                row(.pointerOverBlock, "hover-margin", Preference.terminalBlocksHoverMargin.name, fine: true),
                row(.pointerOverBlock, "hover-corner-radius", Preference.terminalBlocksHoverCornerRadius.name, fine: true),
            ],
            [row(.pinnedAndFolded, "pinned-command", Preference.terminalBlocksPinCommand.name)],
            looks(.pinnedAndFolded, "pinned-inset", "folded-tab-width", "folded-tab-height", "folded-tab-corner-radius", "folded-tab-border", "folded-tab-arrow"),
            [
                row(.barAndActions, "block-controls", Preference.terminalBlocksShowBar.name), row(.barAndActions, "block-action-copy-command", Preference.terminalBlocksActionsCopyCommand.name),
                row(.barAndActions, "block-action-copy-output", Preference.terminalBlocksActionsCopyOutput.name),
                row(.barAndActions, "block-action-select-output", Preference.terminalBlocksActionsSelectOutput.name),
                row(.barAndActions, "block-action-run-again", Preference.terminalBlocksActionsRunAgain.name),
            ],
            looks(.barAndActions, "running-reveal-delay", fine: false),
            // Command line: five subsections, the everyday rows of each and then its fine tuning (the sliders are listed from `TerminalLookSettings` by identifier)
            [
                row(.commandContent, "context-chips", Preference.terminalInputChips.name), row(.commandContent, "chip-node-version"), row(.commandContent, "chip-directory"),
                row(.commandContent, "chip-git-branch"), row(.commandContent, "chip-git-changes"), row(.commandContent, "chip-time"),
                row(.commandContent, "autosuggestions", Preference.terminalInputAutosuggestions.name), row(.commandContent, "tab-completion", Preference.terminalInputCompletions.name),
                row(.commandContent, "stop-button", Preference.terminalInputShowStop.name), row(.commandContent, "history-size", Preference.terminalInputHistorySize.name),
            ],
            looks(.commandSize, "editor-max-lines", fine: false),
            [row(.commandChips, "chip-weight", Preference.terminalInputChipWeight.name)], looks(.commandChips, "chip-corner-radius", fine: false),
            looks(.commandChips, "chip-gap", "chip-icon-gap", "chip-font-step", "chip-padding-x", "chip-padding-y", "chip-background-opacity", "chip-border-opacity", "chip-dimmed-opacity"),
            looks(.suggestionsAndBusyLine, "suggestion-opacity", "inactive-opacity", fine: false),
            looks(.historyAndCompletionLists, "menu-rows", "history-menu-matches", "completion-limit", "history-file-size", fine: false),
            looks(
                .historyAndCompletionLists, "menu-row-extra", "menu-row-gap", "menu-row-corner-radius", "menu-padding-x", "menu-icon-gap", "menu-icon-width", "menu-icon-opacity",
                "menu-icon-font-step", "menu-text-opacity", "menu-empty-opacity", "menu-footer-opacity", "menu-footer-font-step"),
            // the find bar: its material, the link row to Colors (no key of its own), and its seven finer rows
            [row(.find, "find-material", Preference.terminalFindMaterial.name), row(.find, "find-colors")], sliders(.find, .find, fine: true),
            // Input and panes, Alerts and safety, Shell and new terminals: rows only; the scroll speed, the bell's flash and the bell's least interval (`bell-min-interval`) are listed from `TerminalLookSettings` by identifier
            [
                row(.keyboardAndMouse, "option-as-alt", Preference.terminalInputOptionAsAlt.name), row(.keyboardAndMouse, "copy-on-select", Preference.terminalInputCopyOnSelect.name),
                row(.keyboardAndMouse, "programs-use-mouse", Preference.terminalInputProgramsUseMouse.name),
                row(.keyboardAndMouse, "word-separators", Preference.terminalInputWordSeparators.name),
            ],
            looks(.keyboardAndMouse, "scroll-speed", fine: false),
            [row(.memory, "scrollback-limit", Preference.terminalScrollbackLimit.name)],
            [row(.panes, "dim-inactive-panes", Preference.terminalPanesDimInactive.name), row(.panes, "focus-follows-mouse", Preference.terminalPanesFocusFollowsMouse.name)],
            [row(.bell, "bell", Preference.terminalBehaviorBell.name)], looks(.bell, "bell-flash-opacity", "bell-flash-duration", fine: false), looks(.bell, "bell-min-interval"),
            [
                row(.safety, "confirm-unsafe-paste", Preference.terminalBehaviorConfirmUnsafePaste.name), row(.safety, "clipboard-write", Preference.terminalBehaviorClipboardWrite.name),
                row(.safety, "secure-keyboard-entry", Preference.terminalBehaviorSecureKeyboardEntry.name),
            ],
            [row(.shell, "shell-program", Preference.terminalShellPath.name), row(.shell, "shell-integration", Preference.terminalShellIntegration.name)],
            [
                row(.whenOpens, "start-folder", Preference.terminalShellStartFolder.name), row(.whenOpens, "environment", Preference.terminalShellEnvironment.name),
                row(.whenOpens, "removed-variables", Preference.terminalShellUnsetEnvironment.name),
                row(.onClosing, "confirm-before-closing-running-commands", Preference.terminalConfirmCloseRunningProcess.name),
            ],
        ].flatMap { $0 }
    }()

    public static func rows(of screen: TerminalScreen) -> [TerminalSettingsRow] { rows.filter { $0.screen == screen } }

    /// The screen that draws the group with this identifier; nil for a group of another page.
    public static func screen(ofGroup id: String) -> TerminalScreen? { TerminalSubsection(rawValue: id)?.screen }

    /// What is wrong with how the screens place the `terminal.*` preferences in `names`: the ones with a row that no screen draws, the ones two rows claim, and the keys
    /// a row names that are not preferences. A name in `allowed` needs no row.
    public struct Coverage: Equatable, Sendable {
        public let unplaced: [String]
        public let repeated: [String]
        public let unknown: [String]
        public var isComplete: Bool { unplaced.isEmpty && repeated.isEmpty && unknown.isEmpty }
    }

    public static func coverage(of names: Set<String>, allowed: Set<String> = noRow.union(onSidebarPage), in rows: [TerminalSettingsRow] = rows) -> Coverage {
        let claimed = rows.flatMap(\.keys)
        let counts = Dictionary(claimed.map { ($0, 1) }, uniquingKeysWith: +)
        return Coverage(
            unplaced: names.subtracting(allowed).subtracting(claimed).sorted(),
            repeated: counts.filter { $0.value > 1 }.map(\.key).sorted(),
            unknown: Set(claimed).subtracting(names).sorted())
    }
}

/// Which subsections of a screen are open in their "Fine tuning" disclosure while the page lives: closed until opened, and opened for a row a search chose when that row is
/// fine (`TerminalSettingsRow.fine`).
public struct FineTuningState: Equatable, Sendable {
    public private(set) var open: Set<TerminalSubsection> = []

    public init() {}

    public func isOpen(_ subsection: TerminalSubsection) -> Bool { open.contains(subsection) }

    public mutating func set(_ subsection: TerminalSubsection, open isOpen: Bool) {
        if isOpen { open.insert(subsection) } else { open.remove(subsection) }
    }

    /// A search result for the row `id` opens the disclosure it is folded in; a row that is not fine leaves it as it was.
    public mutating func reveal(rowID id: String, in rows: [TerminalSettingsRow] = TerminalSettingsTable.rows) {
        if let row = rows.first(where: { $0.id == id }), row.fine { open.insert(row.subsection) }
    }
}
