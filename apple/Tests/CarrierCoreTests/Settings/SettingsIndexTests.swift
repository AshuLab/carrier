import Foundation
import Testing

@testable import CarrierCore

/// The index in each language, built once: `english` and `spanish` are the bundle and locale a test renders in (Languages.swift).
private let englishIndex = buildSettingsIndex(bundle: english.bundle, locale: english.locale)
private let spanishIndex = buildSettingsIndex(bundle: spanish.bundle, locale: spanish.locale)

private func index(_ language: (bundle: Bundle, locale: Locale)) -> [SettingsEntry] { language.bundle === english.bundle ? englishIndex : spanishIndex }

/// What the search finds for `query` in the language of the index.
private func found(_ query: String, _ language: (bundle: Bundle, locale: Locale) = english) -> [SettingsEntry] {
    settingsResults(query, in: index(language), bundle: language.bundle, locale: language.locale)
}

@Test func everyPlaceInTheIndexHasItsOwnAnchorAndEveryPageIsInIt() {
    let ids = englishIndex.map(\.id)
    #expect(Set(ids).count == ids.count)
    for page in SettingsPage.allCases { #expect(englishIndex.contains { $0.page == page && $0.isPage }) }
    #expect(settingsAnchor(.appearance, group: "code-and-output", row: "font") == "appearance.code-and-output.font")
    // a group is the place of its own identifier, and a page is its identifier alone
    #expect(settingsAnchor(.providers, group: "accounts", row: "accounts") == "providers.accounts")
    #expect(englishIndex.first { $0.page == .general && $0.isPage }?.id == "general")
    // the same row in two groups is two places
    #expect(settingsAnchor(.notifications, group: "carrier", row: "needs-attention") != settingsAnchor(.notifications, group: "chat", row: "needs-attention"))
}

@Test func aSearchIgnoresCaseAndAccentsAndAnEmptyOneFindsNothing() {
    #expect(found("QUIET HOURS").contains { $0.title == "Quiet hours" })
    #expect(found("  ").isEmpty && found("").isEmpty)
    #expect(found("zzzz-no-such-setting").isEmpty)
    // a page is found by its name
    #expect(found("keybindings").first?.isPage == true)
    #expect(found("projects").first.map { $0.isPage && $0.page == .projects } == true)
}

@Test func everyDictationScreenIsOpenedByAnEntryAndItsRowsKeepTheirAnchorUnderThePath() {
    let dictation = englishIndex.filter { $0.page == .dictation && $0.isPage == false }
    // each screen has the row that opens it, and every other row names the screen that draws it
    for screen in DictationScreen.allCases { #expect(dictation.contains { $0.title == screen.title(bundle: english.bundle, locale: english.locale) && $0.path == [screen.rawValue] }) }
    #expect(dictation.allSatisfy { $0.path.count <= 1 && ($0.path.first.map { DictationScreen(rawValue: $0) != nil } ?? true) })
    // the status card is the first screen's: no path; Typing speed is Statistics'
    #expect(dictation.first { $0.title == "Microphone" }?.path == [])
    let typing = dictation.first { $0.title == "Typing speed" }
    #expect(typing?.path == ["statistics"])
    // the anchor is what the row is called on its page; the id adds the screen, so the same row is one place and a screen another
    #expect(typing?.anchor == settingsAnchor(.dictation, group: "statistics-settings", row: "typing-speed"))
    #expect(typing?.id == "\(typing?.anchor ?? "")/statistics")
    #expect(dictation.first { $0.title == "Microphone" }.map { $0.id == $0.anchor } == true)
}

@Test func theSearchFindsTheSleepAfterRowByWhatAPersonWouldTypeForIt() {
    for query in ["sleep", "sleep after", "idle", "memory", "asleep", "agent", "close", "minutes", "hour", "idle sessions", "timeout", "inactive", "inactivity timeout"] {
        #expect(found(query).contains { $0.page == .sessions && $0.group == "Idle sessions" && $0.title == "Sleep after" }, Comment(rawValue: query))
    }
    // the row is on the Sessions page, in its own group between the new-session choices and the ages, which end with the scratch pair
    let groups = englishIndex.filter { $0.page == .sessions && $0.isPage == false }.map(\.group)
    var inOrder: [String] = []
    for group in groups where inOrder.last != group { inOrder.append(group) }
    #expect(inOrder == ["New sessions", "Your instructions", "Idle sessions", "Archive and delete", "Scratch sessions"])
}

// MARK: the index in both languages

@Test func theSearchFindsEachExtraReviewerByItsNameAndItsTypeAndTheStaticIndexHasNoneOfThem() {
    let file = settings(#"{"agents": {"extraReviewers": {"seguridad-api": {"type": "security", "name": "Seguridad API"}, "usabilidad": {"type": "ux", "name": "Usabilidad"}}}}"#)
    let entries = rolesSearchEntries(config: file, bundle: english.bundle, locale: english.locale)
    #expect(entries.map(\.title) == ["Seguridad API", "Usabilidad"] && entries.map(\.rowID) == ["seguridad-api", "usabilidad"])
    #expect(entries.allSatisfy { $0.page == .roles && $0.groupID == "how-an-epic-runs" && $0.path.isEmpty })
    #expect(settingsResults("seguridad", in: englishIndex + entries, bundle: english.bundle, locale: english.locale).first?.rowID == "seguridad-api")
    #expect(settingsResults("security", in: englishIndex + entries, bundle: english.bundle, locale: english.locale).first?.rowID == "seguridad-api")
    #expect(rolesSearchEntries(config: settings("{}")).isEmpty)
    #expect(englishIndex.filter { $0.page == .roles && $0.groupID == "how-an-epic-runs" }.map(\.title) == ["Author", "Reviewer", "Lead reviewer"])
}

@Test func theIdentitiesPageIsSearchableByItsNameItsRowsAndCreateABotMovedToItFromRoles() {
    #expect(found("Identities", english).first.map { $0.isPage && $0.page == .identities } == true)
    #expect(found("Identidades", spanish).first.map { $0.isPage && $0.page == .identities } == true)
    #expect(englishIndex.filter { $0.page == .identities && $0.isPage == false }.map(\.anchor) == [
        "identities.who-signs", "identities.github-identity.orchestratorProfile", "identities.signs-as",
    ])
    // the toolbar's buttons are not rows, so their words are keywords of the list
    #expect(found("Create a bot", english).first?.page == .identities)
    #expect(found("Crear un bot", spanish).first?.page == .identities)
    #expect(englishIndex.contains { $0.page == .roles && $0.rowID == "create-a-bot" } == false)
}
@Test func theSearchFindsTheFineRowsOfTextAndCursorAndOpensTheirDisclosure() {
    // a fine row's result is on its screen, in its subsection and with its anchor, in both languages; an everyday one is not fine
    for (query, language, row, group, screen) in [
        ("underline thickness", english, "underline-thickness", "line-height-and-styles", "text"), ("grosor del subrayado", spanish, "underline-thickness", "line-height-and-styles", "text"),
        ("cursor thickness", english, "cursor-thickness", "cursor-shape", "cursor"), ("contorno del cursor", spanish, "unfocused-cursor-stroke", "cursor-shape", "cursor"),
    ] {
        let hit = found(query, language).first { $0.rowID == row }
        #expect(hit?.groupID == group && hit?.path == [screen] && hit?.anchor == "terminal.\(group).\(row)", "\(query)")
    }
    #expect(found("line height").contains { $0.groupID == "line-height-and-styles" && $0.rowID == "line-height" && $0.path == ["text"] })
    #expect(found("blink interval").contains { $0.groupID == "blinking" && $0.rowID == "blink-interval" && $0.path == ["cursor"] })
    #expect(found("font size").contains { $0.groupID == "font-group" && $0.rowID == "size" && $0.path == ["text"] })
    var fine = FineTuningState()
    fine.reveal(rowID: "unfocused-cursor-stroke")
    #expect(fine.isOpen(.cursorShape) && fine.isOpen(.lineHeightAndStyles) == false)
}

@Test func theSearchFindsTheRowsOfTheCommandLineBySubsectionAndOpensTheDisclosureOfTheFineOnes() {
    // each row is on the Command line screen, in its subsection and with its anchor, in both languages; the list's icon width is fine and the list's rows are not
    for (query, language, row, group) in [
        ("autosuggestions", english, "autosuggestions", "command-content"), ("autosugerencias", spanish, "autosuggestions", "command-content"),
        ("history size", english, "history-size", "command-content"), ("git branch", english, "chip-git-branch", "command-content"),
        ("command line height", english, "editor-max-lines", "command-size"), ("chip corners", english, "chip-corner-radius", "command-chips"),
        ("chip text weight", english, "chip-weight", "command-chips"), ("opacidad de la sugerencia", spanish, "suggestion-opacity", "suggestions-and-busy-line"),
        ("list icon width", english, "menu-icon-width", "history-and-completion-lists"), ("history file", english, "history-file-size", "history-and-completion-lists"),
    ] {
        let hit = found(query, language).first { $0.rowID == row }
        #expect(hit?.groupID == group && hit?.path == TerminalScreen.commandLine.path && hit?.anchor == "terminal.\(group).\(row)", "\(query)")
    }
    var fine = FineTuningState()
    fine.reveal(rowID: "menu-icon-width")
    fine.reveal(rowID: "menu-rows")
    fine.reveal(rowID: "chip-corner-radius")
    #expect(fine.open == [.historyAndCompletionLists])
    // while the style is Classic the search lists none of them, and still lists the find bar's and the screen
    let listed = found("a").filter { terminalResultIsListed($0, hidden: [.classic]) && $0.path == TerminalScreen.commandLine.path }
    #expect(listed.contains { $0.rowID == TerminalScreen.commandLine.rawValue } && listed.allSatisfy { $0.rowID == TerminalScreen.commandLine.rawValue || $0.groupID == "find" })
}

@Test func theSearchFindsTheRowsOfTheThreeBehaviorScreensBySubsectionAndOpensTheBellsFineTuning() {
    // each row is on its screen, in its subsection and with its anchor, in both languages
    for (query, language, row, group, screen) in [
        ("option as alt", english, "option-as-alt", "keyboard-and-mouse", TerminalScreen.inputAndPanes), ("scroll speed", english, "scroll-speed", "keyboard-and-mouse", .inputAndPanes),
        ("scrollback limit", english, "scrollback-limit", "memory", .inputAndPanes), ("dim inactive panes", english, "dim-inactive-panes", "panes", .inputAndPanes),
        ("bell flash", english, "bell-flash-opacity", "bell-group", .alertsAndSafety), ("bell interval", english, "bell-min-interval", "bell-group", .alertsAndSafety),
        ("unsafe paste", english, "confirm-unsafe-paste", "safety", .alertsAndSafety), ("shell program", english, "shell-program", "shell", .shellAndNewTerminals),
        ("shell integration", english, "shell-integration", "shell", .shellAndNewTerminals), ("removed variables", english, "removed-variables", "when-a-terminal-opens", .shellAndNewTerminals),
        ("confirm before closing", english, "confirm-before-closing-running-commands", "on-closing", .shellAndNewTerminals),
        ("separadores de palabra", spanish, "word-separators", "keyboard-and-mouse", .inputAndPanes), ("carpeta de inicio", spanish, "start-folder", "when-a-terminal-opens", .shellAndNewTerminals),
    ] {
        let hit = found(query, language).first { $0.rowID == row }
        #expect(hit?.groupID == group && hit?.path == screen.path && hit?.anchor == "terminal.\(group).\(row)", "\(query)")
    }
    // the subsections are entries of their screens, and the bell's least interval is the only row of the three that opens a Fine tuning
    #expect(found("keyboard and mouse").contains { $0.rowID == "keyboard-and-mouse" && $0.path == ["inputAndPanes"] })
    #expect(found("when a terminal opens").contains { $0.rowID == "when-a-terminal-opens" && $0.path == ["shellAndNewTerminals"] })
    #expect(TerminalFamily.behavior.screens.flatMap { TerminalSettingsTable.rows(of: $0) }.filter(\.fine).map(\.id) == ["bell-min-interval"])
    // the three screens never hide: the search lists their rows in every combination of style and Shell integration
    for causes in [[TerminalHiddenCause.classic], [.noIntegration], [.classic, .noIntegration]] {
        #expect(found("shell integration").contains { terminalResultIsListed($0, hidden: causes) && $0.rowID == "shell-integration" })
    }
}


@Test func theScratchGroupIsSearchedForOnlyWhenThisMacsHostHasScratchSessions() {
    let scratch = englishIndex.filter { $0.page == .sessions && $0.groupID == "scratch-sessions" }
    #expect(scratch.isEmpty == false)
    for entry in scratch { #expect(scratchResultIsListed(entry, offered: true) && scratchResultIsListed(entry, offered: false) == false) }
    // every other place is listed either way
    for entry in englishIndex where scratch.contains(entry) == false { #expect(scratchResultIsListed(entry, offered: false)) }
}

@Test func theSwitchOfTheFleetActivityIsSearchedForOnlyWhereTheSystemHasActivities() throws {
    let row = try #require(found("live activity").first { $0.rowID == "live-activity" })
    #expect(row.page == .notifications && row.groupID == "carrier")
    #expect(found("dynamic island").contains(row) && found("actividad en vivo", spanish).contains { $0.id == row.id })
    #expect(englishIndex.filter { fleetActivityResultIsListed($0, offered: true) == false }.isEmpty)
    #expect(englishIndex.filter { fleetActivityResultIsListed($0, offered: false) == false } == [row])
    #expect(phoneSettingsIndex(englishIndex).contains { $0.rowID == "live-activity" } == false, "only the Mac has it")
}
