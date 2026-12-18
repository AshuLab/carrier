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

    /// The slider rows of `group` with these identifiers, in this order: listed from `TerminalLookSettings` by identifier, as the table does.
    private func looks(_ group: TerminalLookSettings.Group, _ ids: [String]) -> [(id: String, title: String, detail: String)] {
        ids.compactMap { id in TerminalLookSettings.entries(in: group).first { $0.id == id } }
    }

    /// The seven subsections of Blocks, each with its rows in the table's order.
    private func blockEntries() -> [SettingsEntry] {
        func looks(_ ids: [String]) -> [(id: String, title: String, detail: String)] { self.looks(.blocks, ids) }
        return page(.terminal, "spacing-and-dividers", "terminalSettingsBlocksSpacingAndDividers", [
            ("block-spacing", "terminalSettingsBlocksSpacing", "settingsIndexTerminalBlocksSpacingDetail"),
            ("show-dividers", "terminalSettingsBlocksDividers", "terminalSettingsBlocksDividersDetail"),
            ("divider-opacity", "terminalSettingsBlocksDividerOpacity", "settingsIndexTerminalBlocksDividerOpacityDetail"),
        ] + looks(["divider-thickness"]))
            + page(.terminal, "block-header", "terminalSettingsBlocksBlockHeader", [
                ("show-duration", "terminalSettingsBlocksShowDuration", "terminalSettingsBlocksShowDurationDetail"),
            ] + looks(["header-font-step", "header-gap", "header-opacity"]))
            + page(.terminal, "status-bars", "terminalSettingsBlocksStatusBars", [
                ("status-bar-succeeded", "terminalSettingsBlocksBarSucceeded", "terminalSettingsBlocksBarSucceededDetail"),
                ("status-bar-failed", "terminalSettingsBlocksBarFailed", "terminalSettingsBlocksBarFailedDetail"),
                ("status-bar-running", "terminalSettingsBlocksBarRunning", "terminalSettingsBlocksBarRunningDetail"),
                ("succeeded-bar-color", "terminalSettingsBlocksColorSucceeded", "terminalSettingsBlocksColorSucceededDetail"),
                ("failed-bar-color", "terminalSettingsBlocksColorFailed", "terminalSettingsBlocksColorFailedDetail"),
                ("running-bar-color", "terminalSettingsBlocksColorRunning", "terminalSettingsBlocksColorRunningDetail"),
                ("status-bar-width", "terminalSettingsBlocksBarWidth", "settingsIndexTerminalBlocksBarWidthDetail"),
            ] + looks(["status-bar-gap", "status-bar-inset"]))
            + page(.terminal, "failed-block", "terminalSettingsBlocksFailedBlock", [
                ("tint-failures", "terminalSettingsBlocksTintFailures", "terminalSettingsBlocksTintFailuresDetail"),
            ] + looks(["failure-tint-opacity"]))
            + page(.terminal, "pointer-over-block", "terminalSettingsBlocksPointerOver", [("hover-fill-color", "terminalSettingsBlocksHoverColor", "terminalSettingsBlocksHoverColorDetail")]
                + looks(["hover-tint"]) + [("hover-border", "terminalSettingsBlocksHoverBorder", "terminalSettingsBlocksHoverBorderDetail")] + looks(["hover-border-darkening"]) + [
                    ("hover-margin", "terminalSettingsBlocksHoverMargin", "settingsIndexTerminalBlocksHoverMarginDetail"),
                    ("hover-corner-radius", "terminalSettingsBlocksHoverRadius", "settingsIndexTerminalBlocksHoverRadiusDetail"),
                ], keywords: Dictionary(
                    uniqueKeysWithValues: ["hover-fill-color", "hover-tint", "hover-border", "hover-border-darkening", "hover-margin", "hover-corner-radius"].map {
                        ($0, "settingsIndexTerminalHoverKeywords")
                    }))
            + page(.terminal, "pinned-and-folded-command", "terminalSettingsBlocksPinnedAndFolded", [
                ("pinned-command", "terminalSettingsBlocksPinCommand", "terminalSettingsBlocksPinCommandDetail"),
            ] + looks(["pinned-inset", "folded-tab-width", "folded-tab-height", "folded-tab-corner-radius", "folded-tab-border", "folded-tab-arrow"]))
            + page(.terminal, "bar-and-actions", "terminalSettingsBlocksBarAndActions", [
                ("block-controls", "terminalSettingsBlocksControls", "terminalSettingsBlocksControlsDetail"),
                ("block-action-copy-command", "terminalSettingsBlocksActionCopyCommand", "terminalSettingsBlocksActionCopyCommandDetail"),
                ("block-action-copy-output", "terminalSettingsBlocksActionCopyOutput", "terminalSettingsBlocksActionCopyOutputDetail"),
                ("block-action-select-output", "terminalSettingsBlocksActionSelectOutput", "terminalSettingsBlocksActionSelectOutputDetail"),
                ("block-action-run-again", "terminalSettingsBlocksActionRunAgain", "terminalSettingsBlocksActionRunAgainDetail"),
            ] + looks(["running-reveal-delay"]))
    }

    /// The five subsections of Command line, each with its rows in the table's order (its find bar's subsection is listed apart).
    private func commandLineEntries() -> [SettingsEntry] {
        page(.terminal, "command-content", "terminalSettingsCommandContent", [
            ("context-chips", "terminalSettingsChips", "terminalSettingsChipsDetail"),
            ("chip-node-version", "terminalSettingsChipNodeVersion", "terminalSettingsChipNodeVersionDetail"),
            ("chip-directory", "terminalSettingsChipDirectory", "terminalSettingsChipDirectoryDetail"),
            ("chip-git-branch", "terminalSettingsChipGitBranch", "terminalSettingsChipGitBranchDetail"),
            ("chip-git-changes", "terminalSettingsChipGitChanges", "terminalSettingsChipGitChangesDetail"),
            ("chip-time", "terminalSettingsChipTime", "terminalSettingsChipTimeDetail"),
            ("autosuggestions", "terminalSettingsAutosuggestions", "terminalSettingsAutosuggestionsDetail"),
            ("tab-completion", "terminalSettingsCompletions", "terminalSettingsCompletionsDetail"),
            ("stop-button", "terminalSettingsStop", "terminalSettingsStopDetail"),
            ("history-size", "terminalSettingsHistory", "terminalSettingsHistoryDetail"),
        ])
            + page(.terminal, "command-size", "terminalSettingsCommandSize", looks(.commandLine, ["editor-max-lines"]))
            + page(.terminal, "command-chips", "terminalSettingsCommandChips", [("chip-weight", "terminalLookChipWeight", "terminalLookChipWeightDetail")]
                + looks(.chips, ["chip-corner-radius", "chip-gap", "chip-icon-gap", "chip-font-step", "chip-padding-x", "chip-padding-y", "chip-background-opacity", "chip-border-opacity", "chip-dimmed-opacity"]))
            + page(.terminal, "suggestions-and-busy-line", "terminalSettingsCommandSuggestions", looks(.commandLine, ["suggestion-opacity", "inactive-opacity"]))
            + page(.terminal, "history-and-completion-lists", "terminalSettingsCommandLists",
                looks(.commandLine, ["menu-rows", "history-menu-matches", "completion-limit", "history-file-size"]) + TerminalLookSettings.entries(in: .menu))
    }

    /// The rows by the group they were drawn in, before each is given its screen.
    private func groupedRows() -> [SettingsEntry] {
        page(.terminal, "pane-theme", "terminalSettingsThemeGroup", [
            ("theme", "terminalSettingsTheme", "terminalSettingsThemeDetail"), ("group-style", "terminalSettingsGroupStyle", "terminalSettingsGroupStyleDetail"),
        ])
            + page(.terminal, "style", "terminalSettingsStyle", [("terminal-style", "terminalSettingsStyleRow", "terminalSettingsStyleDetail")])
            + page(.terminal, "window-and-margins", "terminalSettingsWindowAndMargins", [
                ("terminal-opacity", "terminalSettingsOpacity", "settingsIndexTerminalOpacityDetail"),
                ("horizontal-padding", "terminalSettingsPaddingX", "settingsIndexTerminalHorizontalPaddingDetail"),
                ("vertical-padding", "terminalSettingsPaddingY", "settingsIndexTerminalVerticalPaddingDetail"),
            ]) + page(.terminal, "legibility", "terminalSettingsLegibility", [("minimum-contrast", "terminalSettingsContrast", "settingsIndexTerminalMinimumContrastDetail")])
            + page(.terminal, "text-and-background", "terminalSettingsColorsTextAndBackground", colorEntries(.textAndBackground)
            + [("bold-as-bright", "terminalSettingsBoldAsBright", "terminalSettingsBoldAsBrightDetail")],
                keywords: ["foreground-color": "settingsIndexTerminalForegroundKeywords"])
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
            + blockEntries()
            + commandLineEntries()
            + page(.terminal, "find", "terminalSettingsFind", [
                ("find-material", "terminalLookFindMaterial", "terminalLookFindMaterialDetail"),
                ("find-colors", "terminalSettingsFindColors", "terminalSettingsFindColorsDetail"),
            ] + TerminalLookSettings.entries(in: .find))
            + behaviorEntries()
    }

    /// The three screens of the Behavior family, each subsection with its rows in the table's order: Input and panes, Alerts and safety, and Shell and new terminals.
    private func behaviorEntries() -> [SettingsEntry] {
        page(.terminal, "keyboard-and-mouse", "terminalSettingsKeyboardAndMouse", [
            ("option-as-alt", "terminalSettingsOptionAsAlt", "terminalSettingsOptionAsAltDetail"),
            ("copy-on-select", "terminalSettingsCopyOnSelect", "terminalSettingsCopyOnSelectDetail"),
            ("programs-use-mouse", "terminalSettingsProgramsUseMouse", "terminalSettingsProgramsUseMouseDetail"),
            ("word-separators", "terminalSettingsWordSeparators", "terminalSettingsWordSeparatorsDetail"),
        ] + looks(.input, ["scroll-speed"]))
            + page(.terminal, "memory", "terminalSettingsMemory", [("scrollback-limit", "terminalSettingsScrollback", "terminalSettingsScrollbackDetail")],
                keywords: ["scrollback-limit": "settingsIndexTerminalScrollbackKeywords"])
            + page(.terminal, "panes", "terminalSettingsPanes", [
                ("dim-inactive-panes", "terminalSettingsDim", "terminalSettingsDimDetail"),
                ("focus-follows-mouse", "terminalSettingsFocusFollows", "terminalSettingsFocusFollowsDetail"),
            ])
            + page(.terminal, "bell-group", "terminalSettingsBellGroup", [("bell", "terminalSettingsBell", "terminalSettingsBellDetail")]
                + looks(.safety, ["bell-flash-opacity", "bell-flash-duration", "bell-min-interval"]))
            + page(.terminal, "safety", "terminalSettingsSafetyGroup", [
                ("confirm-unsafe-paste", "terminalSettingsUnsafePaste", "terminalSettingsUnsafePasteDetail"),
                ("clipboard-write", "terminalSettingsClipboardWrite", "terminalSettingsClipboardWriteDetail"),
                ("secure-keyboard-entry", "terminalSettingsSecureKeyboard", "terminalSettingsSecureKeyboardDetail"),
            ])
            + page(.terminal, "shell", "terminalSettingsShellGroup", [
                ("shell-program", "terminalSettingsShellProgram", "terminalSettingsShellProgramDetail"),
                ("shell-integration", "terminalSettingsIntegration", "terminalSettingsIntegrationDetail"),
            ])
            + page(.terminal, "when-a-terminal-opens", "terminalSettingsWhenOpens", [
                ("start-folder", "terminalSettingsStartFolder", "terminalSettingsStartFolderDetail"),
                ("environment", "terminalSettingsEnvironment", "terminalSettingsEnvironmentDetail"),
                ("removed-variables", "terminalSettingsUnsetEnvironment", "terminalSettingsUnsetEnvironmentDetail"),
            ])
            + page(.terminal, "on-closing", "terminalSettingsOnClosing", [
                ("confirm-before-closing-running-commands", "terminalSettingsConfirm", "terminalSettingsConfirmDetail"),
            ])
    }
}
