import Foundation
import Testing

@testable import CarrierCore

// Settings › Terminal by type: the one table of screens and rows, the rule that hides Blocks and Command line, and what the search lists
// (docs/specs/terminal-settings-by-type.md).

/// Every `terminal.*` name a page's Reset takes out, from the schema: the Terminal page's and the Sidebar page's.
private var terminalNames: Set<String> {
    Set(Preference.resetNames.values.flatMap { $0 }.filter { $0.hasPrefix("terminal.") })
}

@Test func everyTerminalPreferenceWithARowIsOnOneScreenOnce() {
    let coverage = TerminalSettingsTable.coverage(of: terminalNames)
    #expect(coverage.isComplete, "\(coverage)")
    // 150 keys have a row: the schema's 152 `terminal.*` keys but the drawer's height and the Sidebar list's size
    #expect(Set(TerminalSettingsTable.rows.flatMap(\.keys)).count == 150)
    #expect(terminalNames.count == 152)
}

@Test func aPreferenceOnNoScreenOrOnTwoIsCaught() {
    let rows = TerminalSettingsTable.rows
    // one row taken out: its key has a row in the page and no screen
    let withoutCursorStyle = rows.filter { $0.id != "cursor-style" }
    #expect(TerminalSettingsTable.coverage(of: terminalNames, in: withoutCursorStyle).unplaced == [Preference.terminalCursorStyle.name])
    // one row on two screens
    let twice = rows + [TerminalSettingsRow(subsection: .safety, id: "copy-of-cursor-style", keys: [Preference.terminalCursorStyle.name])]
    #expect(TerminalSettingsTable.coverage(of: terminalNames, in: twice).repeated == [Preference.terminalCursorStyle.name])
    // a key the schema does not have
    let stray = rows + [TerminalSettingsRow(subsection: .cursorShape, id: "stray", keys: ["terminal.stray"])]
    #expect(TerminalSettingsTable.coverage(of: terminalNames, in: stray).unknown == ["terminal.stray"])
    // the drawer's height and the Sidebar list's size are the only names that need no screen
    #expect(TerminalSettingsTable.noRow.union(TerminalSettingsTable.onSidebarPage) == [
        Preference.terminalDrawerHeight.name, Preference.terminalListSize.name,
    ])
    #expect(TerminalSettingsTable.coverage(of: terminalNames.union(["terminal.extra"])).unplaced == ["terminal.extra"])
}

@Test func theRowIdentifiersAreUniqueAndEachSubsectionBelongsToOneScreen() {
    let ids = TerminalSettingsTable.rows.map(\.id)
    #expect(Set(ids).count == ids.count)
    for screen in TerminalScreen.allCases { #expect(screen.subsections.isEmpty == false && TerminalSettingsTable.rows(of: screen).isEmpty == false, "\(screen)") }
    // a subsection is the group a view carries, so each has rows
    for subsection in TerminalSubsection.allCases { #expect(TerminalSettingsTable.rows.contains { $0.subsection == subsection }, "\(subsection)") }
    #expect(TerminalScreen.allCases.count == 9 && TerminalFamily.allCases.flatMap(\.screens).count == 9)
    // Style and theme has its four subsections in the spec's order, each row in its own: Window and margins holds the opacity and the two paddings
    #expect(TerminalScreen.styleAndTheme.subsections == [.theme, .style, .windowAndMargins, .legibility])
    #expect(TerminalSettingsTable.rows(of: .styleAndTheme).map { "\($0.subsection.rawValue)/\($0.id)" } == [
        "pane-theme/theme", "pane-theme/group-style", "style/terminal-style", "window-and-margins/terminal-opacity", "window-and-margins/horizontal-padding", "window-and-margins/vertical-padding",
        "legibility/minimum-contrast",
    ])
    #expect(TerminalSettingsTable.rows(of: .styleAndTheme).allSatisfy { $0.fine == false })
    // Colors: five subsections in the spec's order, the tuning rows at the end of Search, and the palette's sixteen keys one by one
    #expect(TerminalScreen.colors.subsections == [.textAndBackground, .cursorColors, .selection, .search, .ansiColors])
    #expect(TerminalSettingsTable.rows(of: .colors).filter { $0.subsection != .ansiColors }.map { "\($0.subsection.rawValue)/\($0.id)/\($0.fine)" } == [
        "text-and-background/foreground-color/false", "text-and-background/background-color/false", "text-and-background/bold-text-color/false", "text-and-background/bold-as-bright/false",
        "cursor-colors/cursor-color/false", "cursor-colors/cursor-text-color/false", "selection/selection-color/false", "selection/selection-text-color/false",
        "search/search-match-color/false", "search/current-search-match-color/false", "search/search-match-tint/true", "search/search-text-contrast/true",
    ])
    #expect(TerminalSettingsTable.rows(of: .colors).filter { $0.subsection == .ansiColors }.count == 16)
    // Text: Font, Line height and styles (the line height everyday, the three styles fine) and Fallback fonts; Cursor: Shape (its two thicknesses fine) and Blinking
    #expect(TerminalScreen.text.subsections == [.font, .lineHeightAndStyles, .fallbackFonts] && TerminalScreen.cursor.subsections == [.cursorShape, .blinking])
    #expect((TerminalSettingsTable.rows(of: .text) + TerminalSettingsTable.rows(of: .cursor)).map { "\($0.subsection.rawValue)/\($0.id)/\($0.fine)" } == [
        "font-group/font/false", "font-group/size/false", "font-group/ligatures/false", "font-group/thicken-font/false",
        "line-height-and-styles/line-height/false", "line-height-and-styles/faint-text-opacity/true", "line-height-and-styles/underline-thickness/true",
        "line-height-and-styles/strikethrough-thickness/true", "fallback-fonts/fallback-font-list/false",
        "cursor-shape/cursor-style/false", "cursor-shape/cursor-thickness/true", "cursor-shape/unfocused-cursor-stroke/true",
        "blinking/blink-cursor/false", "blinking/blink-interval/false",
    ])
    // Blocks: seven subsections in the spec's order, 21 everyday rows and 17 behind each subsection's Fine tuning, the finer rows after the everyday ones
    #expect(TerminalScreen.blocks.subsections == [.spacingAndDividers, .blockHeader, .statusBars, .failedBlock, .pointerOverBlock, .pinnedAndFolded, .barAndActions])
    let blocks = TerminalSettingsTable.rows(of: .blocks)
    #expect(blocks.count == 38 && blocks.filter { $0.fine == false }.count == 21 && blocks.filter(\.fine).count == 17)
    #expect(blocks.map { "\($0.subsection.rawValue)/\($0.id)/\($0.fine)" } == [
        "spacing-and-dividers/block-spacing/false", "spacing-and-dividers/show-dividers/false", "spacing-and-dividers/divider-opacity/true", "spacing-and-dividers/divider-thickness/true",
        "block-header/show-duration/false", "block-header/header-font-step/true", "block-header/header-gap/true", "block-header/header-opacity/true",
        "status-bars/status-bar-succeeded/false", "status-bars/status-bar-failed/false", "status-bars/status-bar-running/false", "status-bars/succeeded-bar-color/false",
        "status-bars/failed-bar-color/false", "status-bars/running-bar-color/false", "status-bars/status-bar-width/false", "status-bars/status-bar-gap/true", "status-bars/status-bar-inset/true",
        "failed-block/tint-failures/false", "failed-block/failure-tint-opacity/true",
        "pointer-over-block/hover-fill-color/false", "pointer-over-block/hover-tint/false", "pointer-over-block/hover-border/false", "pointer-over-block/hover-border-darkening/true",
        "pointer-over-block/hover-margin/true", "pointer-over-block/hover-corner-radius/true",
        "pinned-and-folded-command/pinned-command/false", "pinned-and-folded-command/pinned-inset/true", "pinned-and-folded-command/folded-tab-width/true",
        "pinned-and-folded-command/folded-tab-height/true", "pinned-and-folded-command/folded-tab-corner-radius/true", "pinned-and-folded-command/folded-tab-border/true",
        "pinned-and-folded-command/folded-tab-arrow/true",
        "bar-and-actions/block-controls/false", "bar-and-actions/block-action-copy-command/false", "bar-and-actions/block-action-copy-output/false",
        "bar-and-actions/block-action-select-output/false", "bar-and-actions/block-action-run-again/false", "bar-and-actions/running-reveal-delay/false",
    ])
    // the rows that turn on the preview's pointer simulation are the hover's, the bar and its four actions, and each is a row of Blocks
    #expect(TerminalSettingsTable.simulatesPointerOverBlock.count == 11 && TerminalSettingsTable.simulatesPointerOverBlock.allSatisfy { id in blocks.contains { $0.id == id } })
    #expect(blocks.filter { $0.subsection == .pointerOverBlock && $0.id.hasPrefix("hover") }.count == 6 && TerminalSettingsTable.simulatesPointerOverBlock.contains("running-reveal-delay") == false)
    // Command line: five subsections in the spec's order and then the find bar's, 19 everyday rows (the five chips of the list among them) and 20 behind Fine tuning
    #expect(TerminalScreen.commandLine.subsections == [.commandContent, .commandSize, .commandChips, .suggestionsAndBusyLine, .historyAndCompletionLists, .find])
    let command = TerminalSettingsTable.rows(of: .commandLine).filter { $0.subsection != .find }
    #expect(command.count == 39 && command.filter { $0.fine == false }.count == 19 && command.filter(\.fine).count == 20)
    #expect(command.map { "\($0.subsection.rawValue)/\($0.id)/\($0.fine)" } == [
        "command-content/context-chips/false", "command-content/chip-node-version/false", "command-content/chip-directory/false", "command-content/chip-git-branch/false",
        "command-content/chip-git-changes/false", "command-content/chip-time/false", "command-content/autosuggestions/false", "command-content/tab-completion/false",
        "command-content/stop-button/false", "command-content/history-size/false", "command-size/editor-max-lines/false",
        "command-chips/chip-weight/false", "command-chips/chip-corner-radius/false", "command-chips/chip-gap/true", "command-chips/chip-icon-gap/true",
        "command-chips/chip-font-step/true", "command-chips/chip-padding-x/true", "command-chips/chip-padding-y/true", "command-chips/chip-background-opacity/true",
        "command-chips/chip-border-opacity/true", "command-chips/chip-dimmed-opacity/true",
        "suggestions-and-busy-line/suggestion-opacity/false", "suggestions-and-busy-line/inactive-opacity/false",
        "history-and-completion-lists/menu-rows/false", "history-and-completion-lists/history-menu-matches/false", "history-and-completion-lists/completion-limit/false",
        "history-and-completion-lists/history-file-size/false", "history-and-completion-lists/menu-row-extra/true", "history-and-completion-lists/menu-row-gap/true",
        "history-and-completion-lists/menu-row-corner-radius/true", "history-and-completion-lists/menu-padding-x/true", "history-and-completion-lists/menu-icon-gap/true",
        "history-and-completion-lists/menu-icon-width/true", "history-and-completion-lists/menu-icon-opacity/true", "history-and-completion-lists/menu-icon-font-step/true",
        "history-and-completion-lists/menu-text-opacity/true", "history-and-completion-lists/menu-empty-opacity/true", "history-and-completion-lists/menu-footer-opacity/true",
        "history-and-completion-lists/menu-footer-font-step/true",
    ])
    // the spec's 34 settings: the 39 rows are those and the five chips of the list, which have no key of their own
    #expect(command.flatMap(\.keys).count == 34 && command.filter(\.keys.isEmpty).count == 5)
    // the find bar's subsection: the material, the link row to Colors (no key) and the seven finer rows behind Fine tuning
    let find = TerminalSettingsTable.rows(of: .commandLine).filter { $0.subsection == .find }
    #expect(find.map { "\($0.id)/\($0.fine)" } == [
        "find-material/false", "find-colors/false", "find-padding/true", "find-corner-radius/true", "find-margin/true", "find-spacing/true", "find-field-min-width/true",
        "find-field-max-width/true", "find-count-min-width/true",
    ])
    #expect(find.flatMap(\.keys).count == 8 && find.filter(\.keys.isEmpty).map(\.id) == ["find-colors"] && TerminalSettingsTable.rows(of: .commandLine).count == 48)
    // Input and panes, Alerts and safety, and Shell and new terminals: the spec's subsections and rows in its order, 21 keys (20 everyday and 1 fine), and every key once
    #expect(TerminalScreen.inputAndPanes.subsections == [.keyboardAndMouse, .memory, .panes])
    #expect(TerminalScreen.alertsAndSafety.subsections == [.bell, .safety] && TerminalScreen.shellAndNewTerminals.subsections == [.shell, .whenOpens, .onClosing])
    let behavior = TerminalFamily.behavior.screens.flatMap { TerminalSettingsTable.rows(of: $0) }
    #expect(behavior.map { "\($0.subsection.rawValue)/\($0.id)/\($0.keys.joined())/\($0.fine)" } == [
        "keyboard-and-mouse/option-as-alt/terminal.input.optionAsAlt/false", "keyboard-and-mouse/copy-on-select/terminal.input.copyOnSelect/false",
        "keyboard-and-mouse/programs-use-mouse/terminal.input.programsUseMouse/false", "keyboard-and-mouse/word-separators/terminal.input.wordSeparators/false",
        "keyboard-and-mouse/scroll-speed/terminal.input.scrollSpeed/false", "memory/scrollback-limit/terminal.scrollback.limit/false",
        "panes/dim-inactive-panes/terminal.panes.dimInactive/false", "panes/focus-follows-mouse/terminal.panes.focusFollowsMouse/false",
        "bell-group/bell/terminal.behavior.bell/false", "bell-group/bell-flash-opacity/terminal.behavior.bellFlashOpacity/false",
        "bell-group/bell-flash-duration/terminal.behavior.bellFlashDuration/false", "bell-group/bell-min-interval/terminal.behavior.bellMinInterval/true",
        "safety/confirm-unsafe-paste/terminal.behavior.confirmUnsafePaste/false", "safety/clipboard-write/terminal.behavior.clipboardWrite/false",
        "safety/secure-keyboard-entry/terminal.behavior.secureKeyboardEntry/false",
        "shell/shell-program/terminal.shell.path/false", "shell/shell-integration/terminal.shell.integration/false",
        "when-a-terminal-opens/start-folder/terminal.shell.startFolder/false", "when-a-terminal-opens/environment/terminal.shell.environment/false",
        "when-a-terminal-opens/removed-variables/terminal.shell.unsetEnvironment/false",
        "on-closing/confirm-before-closing-running-commands/terminal.confirmCloseRunningProcess/false",
    ])
    #expect(behavior.flatMap(\.keys).count == 21 && behavior.filter(\.fine).count == 1)
    // Shell integration is the cause the button of the hidden screens sets: the row and the button write the same key
    #expect(behavior.first { $0.id == "shell-integration" }?.keys == [Preference.terminalShellIntegration.name])
}

@Test func theListSizeIsOnTheSidebarPageAndTheGroupColorOnTheTerminalPageEachWithItsReset() {
    #expect(Preference.resetNames[.sidebar]?.contains(Preference.terminalListSize.name) == true)
    #expect(Preference.resetNames[.sidebar]?.contains(Preference.terminalGroupStyle.name) == false)
    #expect(Preference.resetNames[.terminal]?.contains(Preference.terminalListSize.name) == false)
    #expect(Preference.resetNames[.terminal]?.contains(Preference.terminalGroupStyle.name) == true)
    let store = AppPreferences(defaults: UserDefaults(suiteName: "terminal-reset-\(UUID().uuidString)")!)
    store.store(.small, for: Preference.terminalListSize)
    store.store(.box, for: Preference.terminalGroupStyle)
    store.reset(.terminal)
    // the Terminal page's Reset takes the group color and leaves the list size, and the Sidebar page's takes the list size
    #expect(store.value(Preference.terminalListSize) == .small && store.value(Preference.terminalGroupStyle) == .header)
    store.store(.box, for: Preference.terminalGroupStyle)
    store.reset(.sidebar)
    #expect(store.value(Preference.terminalListSize) == .large && store.value(Preference.terminalGroupStyle) == .box)
}

// MARK: The command line preview

@Test func aRowOfTheCommandLineSendsThePreviewToItsModeAndTurnsOnWhatItNeeds() {
    func touched(_ id: String) -> TerminalCommandLinePreviewState { TerminalCommandLinePreviewState(touching: id) }
    // every row of Content, Size, Chips and Suggestions and busy line is Line (except Tab completion, Lists), every row of the lists is Lists and every row of the find bar is Search
    for row in TerminalSettingsTable.rows(of: .commandLine) where ["history-size", "history-file-size"].contains(row.id) == false {
        let expected: TerminalCommandLinePreviewState.Mode = row.subsection == .find ? .search : row.subsection == .historyAndCompletionLists || row.id == "tab-completion" ? .lists : .line
        #expect(touched(row.id).mode == expected, "\(row.id)")
    }
    // Tab completion and its limit pick the completion list; the rest of the lists' rows, the rows of both included, draw the history
    #expect(touched("tab-completion").list == .completion && touched("completion-limit").list == .completion)
    #expect(touched("history-menu-matches").list == .history && touched("menu-rows").list == .history)
    // the simulations: a running command for Stop, the quiet chip and the busy line; the empty list for the empty message; nothing else turns one on
    for id in ["stop-button", "chip-dimmed-opacity", "inactive-opacity"] { #expect(touched(id).runningCommand && touched(id).emptyList == false, "\(id)") }
    #expect(touched("menu-empty-opacity").emptyList && touched("menu-empty-opacity").runningCommand == false && touched("menu-empty-opacity").mode == .lists)
    for row in TerminalSettingsTable.rows(of: .commandLine) where TerminalSettingsTable.simulatesRunningCommand.contains(row.id) == false && row.id != "menu-empty-opacity" {
        #expect(touched(row.id).runningCommand == false && touched(row.id).emptyList == false, "\(row.id)")
    }
    #expect(TerminalSettingsTable.simulatesRunningCommand.allSatisfy { id in TerminalSettingsTable.rows.contains { $0.id == id } })
    #expect(TerminalSettingsTable.choosesCompletionList.allSatisfy { id in TerminalSettingsTable.rows.contains { $0.id == id } })
    // nothing carries over: the state is the last row's alone, so a preview is never left showing what an earlier row needed
    #expect(TerminalCommandLinePreviewState(touching: "menu-rows") == touched("menu-rows") && touched("menu-rows").runningCommand == false)
    // no row, a row that shows in no preview and an unknown one are the plain Line mode
    for id in [nil, "history-size", "history-file-size", "nothing"] { #expect(TerminalCommandLinePreviewState(touching: id) == TerminalCommandLinePreviewState(), "\(id ?? "nil")") }
}

@Test func theSearchModeIsAllThePreviewHasWhileTheScreenIsHidden() {
    #expect(TerminalCommandLinePreviewState().mode == .line && TerminalCommandLinePreviewState(touching: "find-padding").mode == .search)
    // hidden by either cause or both, the preview draws Search whatever the mode was; shown again, it is the row's mode
    let lists = TerminalCommandLinePreviewState(touching: "menu-rows")
    for causes in [[TerminalHiddenCause.classic], [.noIntegration], [.classic, .noIntegration]] {
        #expect(lists.shownMode(hidden: causes) == .search)
    }
    #expect(lists.shownMode(hidden: []) == .lists && lists.mode == .lists)
}
