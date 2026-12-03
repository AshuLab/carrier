import Foundation

extension IndexBuilder {
    /// Settings › Terminal: its nine screens, each screen's subsections and the rows of each, which are the screen the table puts them on (its own file keeps `SettingsIndex.swift` short).
    /// A group that has slider rows lists them from `TerminalLookSettings`, the one table the page draws them from.
    func terminalEntries() -> [SettingsEntry] {
        let screens = TerminalScreen.allCases.map { screen in
            SettingsEntry(
                page: .terminal, groupID: "screens", group: screen.family.title(bundle: bundle, locale: locale), rowID: screen.rawValue, title: screen.title(bundle: bundle, locale: locale),
                detail: screen.detail(bundle: bundle, locale: locale), path: screen.path)
        }
        // a subsection is an entry of its own: its title is its words, and it is the screen's
        let subsections = TerminalSubsection.allCases.flatMap { page(.terminal, $0.rawValue, $0.titleKey, [($0.rawValue, $0.titleKey, "")], path: $0.screen.path) }
        let rows = groupedRows().map { entry in
            SettingsEntry(
                page: entry.page, groupID: entry.groupID, group: entry.group, rowID: entry.rowID, title: entry.title, detail: entry.detail, keywords: entry.keywords,
                path: TerminalSettingsTable.screen(ofGroup: entry.groupID)!.path, copyKeys: entry.copyKeys)
        }
        return screens + subsections + rows
    }

    private func colorEntries(_ subsection: TerminalSubsection) -> [(id: String, title: String, detail: String)] {
        TerminalColorsSettings.rows.filter { $0.subsection == subsection }.map { ($0.id, $0.title, $0.detail) }
    }

    /// The rows by the group they were drawn in, before each is given its screen.
    private func groupedRows() -> [SettingsEntry] {
        page(.terminal, "style", "terminalSettingsStyle", [("terminal-style", "terminalSettingsStyleRow", "terminalSettingsStyleDetail")])
            + page(.terminal, "pane-theme", "terminalSettingsThemeGroup", [("theme", "terminalSettingsTheme", "terminalSettingsThemeDetail")])
            + page(.terminal, "window-and-margins", "terminalSettingsWindowAndMargins", [
                ("terminal-opacity", "terminalSettingsOpacity", "settingsIndexTerminalOpacityDetail"),
                ("horizontal-padding", "terminalSettingsPaddingX", "settingsIndexTerminalHorizontalPaddingDetail"),
                ("vertical-padding", "terminalSettingsPaddingY", "settingsIndexTerminalVerticalPaddingDetail"),
            ]) + page(.terminal, "legibility", "terminalSettingsLegibility", [("minimum-contrast", "terminalSettingsContrast", "settingsIndexTerminalMinimumContrastDetail")])
            + page(.terminal, "text-and-background", "terminalSettingsColorsTextAndBackground", colorEntries(.textAndBackground)
            + [("bold-as-bright", "terminalSettingsBoldAsBright", "terminalSettingsBoldAsBrightDetail")])
            + page(.terminal, "cursor-colors", "terminalSettingsCursor", colorEntries(.cursorColors))
            + page(.terminal, "selection", "terminalSettingsColorsSelection", colorEntries(.selection))
            + page(.terminal, "search", "terminalSettingsColorsSearchGroup", colorEntries(.search) + TerminalLookSettings.entries(in: .colors),
                keywords: ["search-match-tint": "settingsIndexTerminalSearchMatchTintKeywords"])
            + page(.terminal, "ansi-colors", "terminalSettingsColorsAnsi", TerminalColorsSettings.paletteRows.map { ($0.id, $0.title, $0.detail) })
            + page(.terminal, "font-group", "terminalSettingsFont", [
                ("font", "terminalSettingsFont", "terminalSettingsFontDetail"), ("size", "terminalSettingsSize", "terminalSettingsSizeDetail"),
                ("ligatures", "terminalSettingsLigatures", "terminalSettingsLigaturesDetail"), ("thicken-font", "terminalSettingsThicken", "terminalSettingsThickenDetail"),
            ]) + page(.terminal, "line-height-and-styles", "terminalSettingsLineHeightAndStyles", TerminalLookSettings.entries(in: .typography))
            + page(.terminal, "fallback-fonts", "terminalSettingsFallbackFonts", [("fallback-font-list", "terminalSettingsFallbackFontsRow", "terminalSettingsFallbackFontsDetail")])
            + page(.terminal, "cursor-shape", "terminalSettingsCursorShape", [("cursor-style", "terminalSettingsCursorStyle", "terminalSettingsCursorStyleDetail")] + TerminalLookSettings.entries(in: .cursor))
            + page(.terminal, "blinking", "terminalSettingsBlinking", [
                ("blink-cursor", "terminalSettingsBlink", "terminalSettingsBlinkDetail"), ("blink-interval", "terminalSettingsBlinkInterval", "settingsIndexTerminalBlinkIntervalDetail"),
            ])
            + page(.terminal, "blocks", "terminalSettingsBlocks", [
                ("block-spacing", "terminalSettingsBlocksSpacing", "settingsIndexTerminalBlocksSpacingDetail"),
                ("show-dividers", "terminalSettingsBlocksDividers", "terminalSettingsBlocksDividersDetail"),
                ("divider-opacity", "terminalSettingsBlocksDividerOpacity", "settingsIndexTerminalBlocksDividerOpacityDetail"),
                ("status-bar-succeeded", "terminalSettingsBlocksBarSucceeded", "terminalSettingsBlocksBarSucceededDetail"),
                ("status-bar-failed", "terminalSettingsBlocksBarFailed", "terminalSettingsBlocksBarFailedDetail"),
                ("status-bar-running", "terminalSettingsBlocksBarRunning", "terminalSettingsBlocksBarRunningDetail"),
                ("status-bar-width", "terminalSettingsBlocksBarWidth", "settingsIndexTerminalBlocksBarWidthDetail"),
                ("succeeded-bar-color", "terminalSettingsBlocksColorSucceeded", "terminalSettingsBlocksColorSucceededDetail"),
                ("failed-bar-color", "terminalSettingsBlocksColorFailed", "terminalSettingsBlocksColorFailedDetail"),
                ("running-bar-color", "terminalSettingsBlocksColorRunning", "terminalSettingsBlocksColorRunningDetail"),
                ("hover-fill-color", "terminalSettingsBlocksHoverColor", "terminalSettingsBlocksHoverColorDetail"),
                ("hover-border", "terminalSettingsBlocksHoverBorder", "terminalSettingsBlocksHoverBorderDetail"),
                ("hover-margin", "terminalSettingsBlocksHoverMargin", "settingsIndexTerminalBlocksHoverMarginDetail"),
                ("hover-corner-radius", "terminalSettingsBlocksHoverRadius", "settingsIndexTerminalBlocksHoverRadiusDetail"),
                ("tint-failures", "terminalSettingsBlocksTintFailures", "terminalSettingsBlocksTintFailuresDetail"),
                ("show-duration", "terminalSettingsBlocksShowDuration", "terminalSettingsBlocksShowDurationDetail"),
                ("pinned-command", "terminalSettingsBlocksPinCommand", "terminalSettingsBlocksPinCommandDetail"),
                ("block-controls", "terminalSettingsBlocksControls", "terminalSettingsBlocksControlsDetail"),
                ("block-action-copy-command", "terminalSettingsBlocksActionCopyCommand", "terminalSettingsBlocksActionCopyCommandDetail"),
                ("block-action-copy-output", "terminalSettingsBlocksActionCopyOutput", "terminalSettingsBlocksActionCopyOutputDetail"),
                ("block-action-select-output", "terminalSettingsBlocksActionSelectOutput", "terminalSettingsBlocksActionSelectOutputDetail"),
                ("block-action-run-again", "terminalSettingsBlocksActionRunAgain", "terminalSettingsBlocksActionRunAgainDetail"),
            ] + TerminalLookSettings.entries(in: .blocks))
            + page(.terminal, "command-line", "terminalSettingsCommandLine", [
                ("context-chips", "terminalSettingsChips", "terminalSettingsChipsDetail"),
                ("chip-node-version", "terminalSettingsChipNodeVersion", "terminalSettingsChipNodeVersionDetail"),
                ("chip-directory", "terminalSettingsChipDirectory", "terminalSettingsChipDirectoryDetail"),
                ("chip-git-branch", "terminalSettingsChipGitBranch", "terminalSettingsChipGitBranchDetail"),
                ("chip-git-changes", "terminalSettingsChipGitChanges", "terminalSettingsChipGitChangesDetail"),
                ("chip-time", "terminalSettingsChipTime", "terminalSettingsChipTimeDetail"),
                ("history-size", "terminalSettingsHistory", "terminalSettingsHistoryDetail"),
                ("autosuggestions", "terminalSettingsAutosuggestions", "terminalSettingsAutosuggestionsDetail"),
                ("tab-completion", "terminalSettingsCompletions", "terminalSettingsCompletionsDetail"),
                ("stop-button", "terminalSettingsStop", "terminalSettingsStopDetail"),
                ("chip-weight", "terminalLookChipWeight", "terminalLookChipWeightDetail"),
            ] + TerminalLookSettings.entries(in: .commandLine) + TerminalLookSettings.entries(in: .chips) + TerminalLookSettings.entries(in: .menu))
            + page(.terminal, "find", "terminalSettingsFind", [("find-material", "terminalLookFindMaterial", "terminalLookFindMaterialDetail")] + TerminalLookSettings.entries(in: .find))
            + page(.terminal, "panes", "terminalSettingsPanes", [
                ("dim-inactive-panes", "terminalSettingsDim", "terminalSettingsDimDetail"),
                ("focus-follows-mouse", "terminalSettingsFocusFollows", "terminalSettingsFocusFollowsDetail"),
            ]) + page(.terminal, "input-and-scrollback", "terminalSettingsInput", [
                ("option-as-alt", "terminalSettingsOptionAsAlt", "terminalSettingsOptionAsAltDetail"),
                ("copy-on-select", "terminalSettingsCopyOnSelect", "terminalSettingsCopyOnSelectDetail"),
                ("programs-use-mouse", "terminalSettingsProgramsUseMouse", "terminalSettingsProgramsUseMouseDetail"),
                ("word-separators", "terminalSettingsWordSeparators", "terminalSettingsWordSeparatorsDetail"),
                ("scrollback-limit", "terminalSettingsScrollback", "terminalSettingsScrollbackDetail"),
            ] + TerminalLookSettings.entries(in: .input)) + page(.terminal, "bell-and-safety", "terminalSettingsSafety", [
                ("bell", "terminalSettingsBell", "terminalSettingsBellDetail"),
                ("confirm-unsafe-paste", "terminalSettingsUnsafePaste", "terminalSettingsUnsafePasteDetail"),
                ("clipboard-write", "terminalSettingsClipboardWrite", "terminalSettingsClipboardWriteDetail"),
                ("secure-keyboard-entry", "terminalSettingsSecureKeyboard", "terminalSettingsSecureKeyboardDetail"),
            ] + TerminalLookSettings.entries(in: .safety)) + page(.terminal, "shell-and-closing", "terminalSettingsShell", [
                ("shell-program", "terminalSettingsShellProgram", "terminalSettingsShellProgramDetail"),
                ("confirm-before-closing-running-commands", "terminalSettingsConfirm", "terminalSettingsConfirmDetail"),
            ]) + page(.terminal, "new-terminals", "terminalSettingsNewTerminals", [
                ("start-folder", "terminalSettingsStartFolder", "terminalSettingsStartFolderDetail"),
                ("environment", "terminalSettingsEnvironment", "terminalSettingsEnvironmentDetail"),
                ("removed-variables", "terminalSettingsUnsetEnvironment", "terminalSettingsUnsetEnvironmentDetail"),
                ("shell-integration", "terminalSettingsIntegration", "terminalSettingsIntegrationDetail"),
            ])
    }
}
