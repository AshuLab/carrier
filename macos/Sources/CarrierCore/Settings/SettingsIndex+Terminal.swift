import Foundation

extension IndexBuilder {
    /// The rows of Settings › Terminal, by group (its own file keeps `SettingsIndex.swift` short).
    /// A group that has slider rows lists them from `TerminalLookSettings`, the one table the page draws them from.
    func terminalEntries() -> [SettingsEntry] {
        page(.terminal, "style", "terminalSettingsStyle", [("terminal-style", "terminalSettingsStyleRow", "terminalSettingsStyleDetail")])
            + page(.terminal, "appearance", "terminalSettingsAppearance", [
            ("theme", "terminalSettingsTheme", "terminalSettingsThemeDetail"), ("minimum-contrast", "terminalSettingsContrast", "settingsIndexTerminalMinimumContrastDetail"),
            ("horizontal-padding", "terminalSettingsPaddingX", "settingsIndexTerminalHorizontalPaddingDetail"), ("vertical-padding", "terminalSettingsPaddingY", "settingsIndexTerminalVerticalPaddingDetail"),
            ("terminal-opacity", "terminalSettingsOpacity", "settingsIndexTerminalOpacityDetail"),
            ]) + page(.terminal, "colors", "terminalSettingsColors", TerminalColorsSettings.rows.map { ($0.id, $0.title, $0.detail) }
            + [("bold-as-bright", "terminalSettingsBoldAsBright", "terminalSettingsBoldAsBrightDetail")] + TerminalLookSettings.entries(in: .colors))
            + page(.terminal, "ansi-colors", "terminalSettingsColorsAnsi", TerminalColorsSettings.paletteRows.map { ($0.id, $0.title, $0.detail) })
            + page(.terminal, "typography", "terminalSettingsTypography", [
            ("font", "terminalSettingsFont", "terminalSettingsFontDetail"), ("size", "terminalSettingsSize", "terminalSettingsSizeDetail"),
            ("ligatures", "terminalSettingsLigatures", "terminalSettingsLigaturesDetail"), ("thicken-font", "terminalSettingsThicken", "terminalSettingsThickenDetail"),
            ] + TerminalLookSettings.entries(in: .typography)) + page(.terminal, "fallback-fonts", "terminalSettingsFallbackFonts", [("fallback-font-list", "terminalSettingsFallbackFontsRow", "terminalSettingsFallbackFontsDetail")])
            + page(.terminal, "cursor", "terminalSettingsCursor", [
                ("cursor-style", "terminalSettingsCursorStyle", "terminalSettingsCursorStyleDetail"), ("blink-cursor", "terminalSettingsBlink", "terminalSettingsBlinkDetail"),
                ("blink-interval", "terminalSettingsBlinkInterval", "settingsIndexTerminalBlinkIntervalDetail"),
            ] + TerminalLookSettings.entries(in: .cursor))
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
            + page(.terminal, "list", "terminalSettingsList", [("list-size", "terminalSettingsListSize", "terminalSettingsListSizeDetail"), ("group-style", "terminalSettingsGroupStyle", "terminalSettingsGroupStyleDetail")])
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
