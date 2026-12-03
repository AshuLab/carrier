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
    // 149 keys have a row: the schema's 152 `terminal.*` keys but the drawer's height and the two of the Sidebar list
    #expect(Set(TerminalSettingsTable.rows.flatMap(\.keys)).count == 149)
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
    // the drawer's height and the Sidebar list's keys are the only names that need no screen
    #expect(TerminalSettingsTable.noRow.union(TerminalSettingsTable.onSidebarPage) == [
        Preference.terminalDrawerHeight.name, Preference.terminalListSize.name, Preference.terminalGroupStyle.name,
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
    #expect(TerminalScreen.allCases.filter { $0.hasPreview == false } == [.inputAndPanes, .alertsAndSafety, .shellAndNewTerminals])
    // Style and theme has its four subsections in the spec's order, each row in its own: Window and margins holds the opacity and the two paddings
    #expect(TerminalScreen.styleAndTheme.subsections == [.style, .theme, .windowAndMargins, .legibility])
    #expect(TerminalSettingsTable.rows(of: .styleAndTheme).map { "\($0.subsection.rawValue)/\($0.id)" } == [
        "style/terminal-style", "pane-theme/theme", "window-and-margins/terminal-opacity", "window-and-margins/horizontal-padding", "window-and-margins/vertical-padding",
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

@Test func theListOfTheSidebarIsOnTheSidebarPageAndItsResetRestoresIt() {
    #expect(Preference.resetNames[.sidebar]?.contains(Preference.terminalListSize.name) == true)
    #expect(Preference.resetNames[.sidebar]?.contains(Preference.terminalGroupStyle.name) == true)
    #expect(Preference.resetNames[.terminal]?.contains(Preference.terminalListSize.name) == false)
    #expect(Preference.resetNames[.terminal]?.contains(Preference.terminalGroupStyle.name) == false)
    let store = AppPreferences(defaults: UserDefaults(suiteName: "terminal-reset-\(UUID().uuidString)")!)
    store.store(.small, for: Preference.terminalListSize)
    store.store(.box, for: Preference.terminalGroupStyle)
    store.store(Preference.terminalCursorBlink.defaultValue == false, for: Preference.terminalCursorBlink)
    store.reset(.terminal)
    // the Terminal page's Reset leaves the list, and the Sidebar page's takes it and leaves the terminal
    #expect(store.value(Preference.terminalListSize) == .small && store.value(Preference.terminalGroupStyle) == .box)
    #expect(store.value(Preference.terminalCursorBlink) == Preference.terminalCursorBlink.defaultValue)
    store.store(Preference.terminalCursorBlink.defaultValue == false, for: Preference.terminalCursorBlink)
    store.reset(.sidebar)
    #expect(store.value(Preference.terminalListSize) == .large && store.value(Preference.terminalGroupStyle) == .header)
    #expect(store.value(Preference.terminalCursorBlink) == (Preference.terminalCursorBlink.defaultValue == false))
}

// MARK: The command line preview

@Test func aRowOfTheCommandLineSendsThePreviewToItsModeAndTurnsOnWhatItNeeds() {
    func touched(_ id: String, from start: TerminalCommandLinePreviewState = TerminalCommandLinePreviewState()) -> TerminalCommandLinePreviewState {
        var state = start
        state.touch(rowID: id)
        return state
    }
    var inLists = TerminalCommandLinePreviewState()
    inLists.mode = .lists
    // every row of Content, Size, Chips and Suggestions and busy line is Line (except Tab completion, Lists), every row of the lists is Lists and every row of the find bar is Search, from either mode
    for row in TerminalSettingsTable.rows(of: .commandLine) where ["history-size", "history-file-size"].contains(row.id) == false {
        let expected: TerminalCommandLinePreviewState.Mode = row.subsection == .find ? .search : row.subsection == .historyAndCompletionLists || row.id == "tab-completion" ? .lists : .line
        #expect(touched(row.id).mode == expected && touched(row.id, from: inLists).mode == expected, "\(row.id)")
    }
    // Tab completion and its limit pick the completion list; the history's matches the history; the rows of both leave the choice
    #expect(touched("tab-completion").list == .completion && touched("completion-limit").list == .completion)
    #expect(touched("history-menu-matches", from: touched("completion-limit")).list == .history)
    #expect(touched("menu-rows", from: touched("completion-limit")).list == .completion && touched("menu-rows").list == .history)
    // the simulations: a running command for Stop, the quiet chip and the busy line; the empty list for the empty message; nothing else turns one on
    for id in ["stop-button", "chip-dimmed-opacity", "inactive-opacity"] { #expect(touched(id).runningCommand && touched(id).emptyList == false, "\(id)") }
    #expect(touched("menu-empty-opacity").emptyList && touched("menu-empty-opacity").runningCommand == false && touched("menu-empty-opacity").mode == .lists)
    for row in TerminalSettingsTable.rows(of: .commandLine) where TerminalSettingsTable.simulatesRunningCommand.contains(row.id) == false && row.id != "menu-empty-opacity" {
        #expect(touched(row.id).runningCommand == false && touched(row.id).emptyList == false, "\(row.id)")
    }
    #expect(TerminalSettingsTable.simulatesRunningCommand.allSatisfy { id in TerminalSettingsTable.rows.contains { $0.id == id } })
    #expect(TerminalSettingsTable.choosesCompletionList.allSatisfy { id in TerminalSettingsTable.rows.contains { $0.id == id } })
    // a simulation turned on stays on while the person moves to a row that does not need it, and the person can turn it off
    var state = touched("stop-button")
    state.touch(rowID: "menu-rows")
    #expect(state.mode == .lists && state.runningCommand)
    state.runningCommand = false
    #expect(state.runningCommand == false)
    // the rows that show in no preview and an unknown one change nothing
    for id in ["history-size", "history-file-size", "nothing"] {
        #expect(touched(id, from: inLists) == inLists, "\(id)")
        #expect(touched(id) == TerminalCommandLinePreviewState(), "\(id)")
    }
}

@Test func theSearchModeIsAllThePreviewHasWhileTheScreenIsHiddenAndItsPaneWidthIsAPersonsChoice() {
    var state = TerminalCommandLinePreviewState()
    #expect(state.mode == .line && state.paneWidth == 640 && TerminalCommandLinePreviewState.paneWidthRange == 280...640)
    state.touch(rowID: "find-padding")
    state.paneWidth = 460
    state.touch(rowID: "find-material")
    #expect(state.mode == .search && state.paneWidth == 460, "a find row moves the mode and leaves the width")
    state.touch(rowID: "autosuggestions")
    #expect(state.mode == .line && state.paneWidth == 460, "the width is kept when the person goes to another mode")
    // hidden by either cause or both, the preview draws Search whatever the mode was; shown again, it is the person's mode, which was kept
    for causes in [[TerminalHiddenCause.classic], [.noIntegration], [.classic, .noIntegration]] {
        #expect(state.shownMode(hidden: causes) == .search)
    }
    #expect(state.shownMode(hidden: []) == .line)
    state.mode = .lists
    #expect(state.shownMode(hidden: []) == .lists && state.shownMode(hidden: [.classic]) == .search && state.mode == .lists)
}

@Test func theFindBarsRowsAreTheOnesThatShowAndRestoreWhileCommandLineIsHiddenInEveryCombination() {
    let find = TerminalSettingsTable.rows(of: .commandLine).filter { $0.subsection == .find }
    #expect(find.count == 9)
    for style in TerminalStyleChoice.allCases {
        for integration in [true, false] {
            let causes = terminalHiddenCauses(style: style, integration: integration)
            let visible = TerminalRestore.visibleRows(of: .commandLine, hidden: causes)
            // every find row shows, with the link row to Colors and the finer ones; the other rows of Command line show only when nothing hides it
            #expect(find.allSatisfy { terminalRowIsVisible($0, hidden: causes) })
            #expect(visible.map(\.id) == (causes.isEmpty ? TerminalSettingsTable.rows(of: .commandLine) : find).map(\.id))
            #expect(terminalScreenIsHidden(.commandLine, hidden: causes) == (causes.isEmpty == false))
        }
    }
}

// MARK: what hides Blocks and Command line

@Test func theHiddenRuleSaysWhatIsHiddenAndWhyInTheFourCombinations() {
    func rule(_ style: TerminalStyleChoice, _ integration: Bool) -> [TerminalHiddenCause] { terminalHiddenCauses(style: style, integration: integration) }
    #expect(rule(.carrier, true).isEmpty)
    #expect(rule(.classic, true) == [.classic])
    #expect(rule(.carrier, false) == [.noIntegration])
    #expect(rule(.classic, false) == [.classic, .noIntegration])
    for causes in [rule(.carrier, true), rule(.classic, true), rule(.carrier, false), rule(.classic, false)] {
        let hidden = causes.isEmpty == false
        for screen in TerminalScreen.allCases { #expect(terminalScreenIsHidden(screen, hidden: causes) == (hidden && (screen == .blocks || screen == .commandLine)), "\(screen) \(causes)") }
        for row in TerminalSettingsTable.rows {
            // only the rows of Blocks and Command line go, and the find bar's stay with the screen it is in
            let goes = hidden && (row.screen == .blocks || row.screen == .commandLine) && row.subsection != .find
            #expect(terminalRowIsVisible(row, hidden: causes) == (goes == false), "\(row.id) \(causes)")
        }
        #expect(terminalSubsectionIsVisible(.find, hidden: causes) && TerminalScreen.blocks.subsections.allSatisfy { terminalSubsectionIsVisible($0, hidden: causes) == (hidden == false) })
    }
}

@Test func theButtonOfACauseSetsTheSettingThatIsTheCause() {
    let store = AppPreferences(defaults: UserDefaults(suiteName: "terminal-hidden-\(UUID().uuidString)")!)
    store.store(.classic, for: Preference.terminalStyle)
    store.store(false, for: Preference.terminalShellIntegration)
    #expect(terminalHiddenCauses(style: store.value(Preference.terminalStyle), integration: store.value(Preference.terminalShellIntegration)) == [.classic, .noIntegration])
    TerminalHiddenCause.classic.fix(in: store)
    #expect(store.value(Preference.terminalStyle) == .carrier && store.value(Preference.terminalShellIntegration) == false)
    TerminalHiddenCause.noIntegration.fix(in: store)
    #expect(store.value(Preference.terminalShellIntegration))
    // the notices and their buttons, in both languages
    #expect(TerminalHiddenCause.classic.notice(bundle: english.bundle, locale: english.locale) == "Only in the Carrier style")
    #expect(TerminalHiddenCause.noIntegration.notice(bundle: english.bundle, locale: english.locale) == "Needs shell integration")
    #expect(TerminalHiddenCause.classic.button(bundle: english.bundle, locale: english.locale) == "Switch to Carrier style")
    #expect(TerminalHiddenCause.noIntegration.button(bundle: english.bundle, locale: english.locale) == "Turn on shell integration")
}

@Test func theSearchDoesNotListTheRowsOfAHiddenScreenButListsTheFindBarsAndTheScreens() {
    let index = buildSettingsIndex(bundle: english.bundle, locale: english.locale).filter { $0.page == .terminal }
    func listed(_ causes: [TerminalHiddenCause]) -> [SettingsEntry] { index.filter { terminalResultIsListed($0, hidden: causes) } }
    #expect(listed([]).count == index.count)
    for causes in [[TerminalHiddenCause.classic], [.noIntegration], [.classic, .noIntegration]] {
        let shown = listed(causes)
        #expect(shown.contains { $0.rowID == "find-material" } && shown.contains { $0.rowID == "find-padding" } && shown.contains { $0.rowID == TerminalSubsection.find.rawValue })
        // the eight find rows and the link row are all listed, each on the Command line screen
        let findRows = TerminalSettingsTable.rows(of: .commandLine).filter { $0.subsection == .find }.map(\.id)
        #expect(findRows.allSatisfy { id in shown.contains { $0.rowID == id && $0.path == TerminalScreen.commandLine.path } })
        #expect(shown.contains { $0.rowID == TerminalScreen.blocks.rawValue } && shown.contains { $0.rowID == TerminalScreen.commandLine.rawValue })
        #expect(shown.contains { $0.rowID == "block-spacing" || $0.rowID == "autosuggestions" || $0.rowID == "chip-gap" } == false)
        #expect(shown.contains { $0.rowID == "cursor-style" } && shown.contains { $0.rowID == "bell" })
    }
}

// MARK: Fine tuning

@Test func aResultForAFineRowOpensItsDisclosureAndOneThatIsNotFineLeavesItAlone() {
    // the fine rows are the two search tuning rows of Colors, the three styles of Text, the two thicknesses of Cursor, the bell's least interval and the 17 finer rows of Blocks and the 27 of Command line (20 of its five subsections and the find bar's seven): a result for one opens its
    // subsection, and one for a colour or for an everyday row leaves it shut
    #expect(TerminalSettingsTable.rows.filter(\.fine).filter { $0.screen != .blocks && $0.screen != .commandLine }.map { "\($0.subsection.rawValue)/\($0.id)" } == [
        "search/search-match-tint", "search/search-text-contrast", "line-height-and-styles/faint-text-opacity", "line-height-and-styles/underline-thickness",
        "line-height-and-styles/strikethrough-thickness", "cursor-shape/cursor-thickness", "cursor-shape/unfocused-cursor-stroke", "bell-group/bell-min-interval",
    ])
    #expect(TerminalSettingsTable.rows.filter(\.fine).filter { $0.screen == .blocks }.count == 17)
    #expect(TerminalSettingsTable.rows.filter(\.fine).filter { $0.screen == .commandLine }.count == 27)
    #expect(TerminalSettingsTable.rows.filter(\.fine).filter { $0.subsection == .find }.map(\.id).allSatisfy { $0.hasPrefix("find-") })
    var state = FineTuningState()
    state.reveal(rowID: "line-height")
    state.reveal(rowID: "search-match-color")
    #expect(state.open.isEmpty)
    state.reveal(rowID: "search-text-contrast")
    state.reveal(rowID: "underline-thickness")
    state.reveal(rowID: "unfocused-cursor-stroke")
    #expect(state.open == [.search, .lineHeightAndStyles, .cursorShape])
    // the bell's least interval opens the Fine tuning of Bell and leaves Safety shut; the flash and the other rows of the screen do not open it
    var alerts = FineTuningState()
    for id in ["bell", "bell-flash-opacity", "bell-flash-duration", "confirm-unsafe-paste", "shell-integration"] { alerts.reveal(rowID: id) }
    #expect(alerts.open.isEmpty)
    alerts.reveal(rowID: "bell-min-interval")
    #expect(alerts.open == [.bell])
    state = FineTuningState()
    // with a row marked fine, the result opens the subsection it is in, and only that one
    let rows = TerminalSettingsTable.rows.map { row in
        var row = row
        row.fine = row.id == "cursor-thickness"
        return row
    }
    state.reveal(rowID: "cursor-style", in: rows)
    #expect(state.open.isEmpty)
    state.reveal(rowID: "cursor-thickness", in: rows)
    #expect(state.isOpen(.cursorShape) && state.isOpen(.theme) == false)
    // it is closed until opened, and opened and closed by hand
    var other = FineTuningState()
    #expect(other.isOpen(.cursorShape) == false)
    other.set(.search, open: true)
    #expect(other.isOpen(.search))
    other.set(.search, open: false)
    #expect(other.open.isEmpty)
}

// MARK: the search and the index

@Test func everyRowOfTheTableIsInTheIndexOnItsScreenAndTheListOfTheSidebarIsOnItsPage() {
    let index = buildSettingsIndex(bundle: english.bundle, locale: english.locale)
    let terminal = index.filter { $0.page == .terminal }
    for row in TerminalSettingsTable.rows {
        let entries = terminal.filter { $0.rowID == row.id && $0.groupID == row.subsection.rawValue }
        #expect(entries.count == 1, "\(row.id)")
        #expect(entries.first?.path == row.screen.path, "\(row.id)")
    }
    // the rows the table lists are the rows the index lists, and the screens and subsections are entries too
    #expect(terminal.filter { $0.groupID != "screens" && $0.rowID != $0.groupID }.count == TerminalSettingsTable.rows.count)
    #expect(terminal.filter { $0.groupID == "screens" }.map(\.rowID) == TerminalScreen.allCases.map(\.rawValue))
    #expect(TerminalSubsection.allCases.allSatisfy { sub in terminal.contains { $0.groupID == sub.rawValue && $0.rowID == sub.rawValue && $0.path == sub.screen.path } })
    #expect(terminal.filter { $0.isPage == false }.allSatisfy { $0.path.count == 1 && TerminalScreen(rawValue: $0.path[0]) != nil })
    #expect(terminal.contains { $0.rowID == "list-size" || $0.rowID == "group-style" } == false)
    let list = index.filter { $0.page == .sidebar && $0.groupID == "list" }
    #expect(list.map(\.rowID) == ["list-size", "group-style"] && list.map(\.title) == ["List size", "Group color"])
    #expect(list.allSatisfy { $0.group == "Sidebar list" })
    // and the search finds both rows under the Sidebar page, and no longer under Terminal
    let found = settingsResults("sidebar list", in: index, bundle: english.bundle, locale: english.locale)
    #expect(found.contains { $0.page == .sidebar && $0.rowID == "list-size" } && found.contains { $0.page == .sidebar && $0.rowID == "group-style" })
    #expect(found.contains { $0.page == .terminal && ($0.rowID == "list-size" || $0.rowID == "group-style") } == false)
}

@Test func theSearchFindsTheScreensAndTheSubsectionsByTheirWords() {
    let index = buildSettingsIndex(bundle: english.bundle, locale: english.locale)
    let screens = settingsResults("alerts and safety", in: index, bundle: english.bundle, locale: english.locale)
    #expect(screens.first.map { $0.page == .terminal && $0.rowID == "alertsAndSafety" && $0.path == ["alertsAndSafety"] } == true)
    #expect(settingsResults("fallback fonts", in: index, bundle: english.bundle, locale: english.locale).contains { $0.rowID == "fallback-fonts" && $0.path == ["text"] })
    // Style and theme: each row is found in its subsection, and the result opens the screen
    for (query, group, row) in [("opacity", "Window and margins", "terminal-opacity"), ("horizontal padding", "Window and margins", "horizontal-padding"),
                                ("minimum contrast", "Legibility", "minimum-contrast"), ("terminal style", "Style", "terminal-style")] {
        let hit = settingsResults(query, in: index, bundle: english.bundle, locale: english.locale).first { $0.rowID == row }
        #expect(hit?.group == group && hit?.path == ["styleAndTheme"], "\(query)")
    }
    #expect(settingsResults("legibility", in: index, bundle: english.bundle, locale: english.locale).contains { $0.rowID == "legibility" && $0.path == ["styleAndTheme"] })
    let spanishIndex = buildSettingsIndex(bundle: spanish.bundle, locale: spanish.locale)
    #expect(settingsResults("alertas y seguridad", in: spanishIndex, bundle: spanish.bundle, locale: spanish.locale).first?.rowID == "alertsAndSafety")
}
