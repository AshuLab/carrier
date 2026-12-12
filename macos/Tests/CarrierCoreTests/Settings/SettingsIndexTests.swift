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

@Test func anAnchorIsMadeOfIdentifiersSoAnotherTitleMakesTheSameAnchor() {
    let font = SettingsEntry(page: .appearance, groupID: "code-and-output", group: "Code and output", rowID: "font", title: "Font")
    let translated = SettingsEntry(page: .appearance, groupID: "code-and-output", group: "Código y salida", rowID: "font", title: "Fuente")
    #expect(font.anchor == "appearance.code-and-output.font" && translated.anchor == font.anchor && translated.id == font.id)
    // the page's own identifier is not its title, and nothing in an anchor is a title
    for page in SettingsPage.allCases { #expect(page.rawValue != page.title(bundle: english.bundle, locale: english.locale)) }
    for entry in englishIndex { #expect(entry.anchor.hasPrefix(entry.page.rawValue) && entry.anchor.contains(" ") == false, Comment(rawValue: entry.anchor)) }
    // and every row of the index has one
    #expect(englishIndex.filter { $0.isPage == false }.allSatisfy { $0.rowID.isEmpty == false })
}

@Test func aSearchFindsTheRowsThatHaveEveryWordAndListsTitlesFirst() {
    let font = found("font")
    #expect(font.contains { $0.page == .appearance && $0.title == "Font" })
    #expect(font.contains { $0.page == .terminal && $0.title == "Font" })
    // a match in the title comes before one that is only in the description
    #expect(font.first?.title == "Font")
    #expect(font.prefix(3).allSatisfy { $0.title.lowercased().contains("font") })
    // every word, in any order, across the title and the page's name
    #expect(found("terminal cursor").contains { $0.title == "Cursor style" })
    #expect(found("cursor terminal").contains { $0.title == "Blink cursor" })
    #expect(found("blink terminal font").isEmpty)
}

@Test func aSearchIgnoresCaseAndAccentsAndAnEmptyOneFindsNothing() {
    #expect(found("QUIET HOURS").contains { $0.title == "Quiet hours" })
    #expect(found("  ").isEmpty && found("").isEmpty)
    #expect(found("zzzz-no-such-setting").isEmpty)
    // a page is found by its name
    #expect(found("keybindings").first?.isPage == true)
    #expect(found("projects").first.map { $0.isPage && $0.page == .projects } == true)
}

@Test func theIndexReadsTheRowsOfTheBehaviorAndKeybindingsPagesFromTheirOwnModels() {
    let groups = behaviorGroups(bundle: english.bundle, locale: english.locale)
    for group in groups { for row in group.rows { #expect(englishIndex.contains { $0.page == .behavior && $0.groupID == group.id && $0.rowID == row.key && $0.title == row.title }) } }
    for command in ShortcutCommand.allCases {
        #expect(englishIndex.contains { $0.page == .keybindings && $0.groupID == command.group.rawValue && $0.rowID == command.rawValue && $0.title == command.title(bundle: english.bundle, locale: english.locale) })
    }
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

@Test func theSearchFindsTheStartFromRowOnTheSessionsPageEvenWhileItIsOff() {
    for query in ["remote", "worktree", "start", "local branch"] {
        #expect(found(query).contains { $0.page == .sessions && $0.group == "New sessions" && $0.title == "Start from" }, Comment(rawValue: query))
    }
    let rows = englishIndex.filter { $0.page == .sessions && $0.group == "New sessions" }.map(\.title)
    #expect(rows == ["Starts with", "Work in", "Start from"])
}

@Test func theSearchFindsTheSleepAfterRowByWhatAPersonWouldTypeForIt() {
    for query in ["sleep", "sleep after", "idle", "memory", "asleep", "agent", "close", "minutes", "hour", "idle sessions", "timeout", "inactive", "inactivity timeout"] {
        #expect(found(query).contains { $0.page == .sessions && $0.group == "Idle sessions" && $0.title == "Sleep after" }, Comment(rawValue: query))
    }
    // the row is on the Sessions page, in its own group between the new-session choices and the ages
    let groups = englishIndex.filter { $0.page == .sessions && $0.isPage == false }.map(\.group)
    var inOrder: [String] = []
    for group in groups where inOrder.last != group { inOrder.append(group) }
    #expect(inOrder == ["New sessions", "Idle sessions", "Archive and delete", "With these ages"])
}

// MARK: the index in both languages

/// A place of each kind, found by its title in the language of the index: the entry, its anchor and its id are the same in both.
@Test func aPageARowAGroupAndAScreenAreFoundByTheirTitleInEnglishAndInSpanish() {
    // a page entry
    #expect(found("Keybindings", english).first.map { $0.isPage && $0.page == .keybindings } == true)
    #expect(found("Atajos de teclado", spanish).first.map { $0.isPage && $0.page == .keybindings } == true)
    // a row entry
    let row = "general.menu-bar.icon-style"
    #expect(found("Icon style", english).first?.anchor == row && found("Icon style", english).first?.title == "Icon style")
    #expect(found("Estilo del icono", spanish).first?.anchor == row && found("Estilo del icono", spanish).first?.title == "Estilo del icono")
    // a group entry: the group of Local servers is its own row
    let group = "providers.local-servers"
    #expect(found("Local servers", english).first { $0.groupID == "local-servers" }?.anchor == group)
    #expect(found("Servidores locales", spanish).first { $0.groupID == "local-servers" }.map { $0.anchor == group && $0.group == "Servidores locales" } == true)
    // a screen entry of the Dictation page: its path says the screen, and the anchor does not change
    let typing = "dictation.statistics-settings.typing-speed"
    #expect(found("Typing speed", english).first.map { $0.anchor == typing && $0.path == ["statistics"] } == true)
    #expect(found("Velocidad de escritura", spanish).first.map { $0.anchor == typing && $0.path == ["statistics"] } == true)
    let screen = found("Reconocimiento de voz", spanish).first { $0.rowID == "recognition" }
    #expect(screen?.path == ["recognition"] && screen?.group == "Configurar")
}

@Test func theWordsOfAnEntryAreInTheLanguageOfTheIndexAndItsDetailIsFoundToo() {
    let quiet = englishIndex.first { $0.rowID == "quiet-hours" }, tranquilo = spanishIndex.first { $0.rowID == "quiet-hours" }
    #expect(quiet?.title == "Quiet hours" && quiet?.detail == "Notifications wait in the Notification Center")
    #expect(tranquilo?.title == "Horas de silencio" && tranquilo?.detail == "Las notificaciones esperan en el Centro de notificaciones")
    // the page's name is read in the language of the index too: a word of the page finds its rows
    #expect(found("terminal cursor", english).contains { $0.title == "Cursor style" })
    #expect(found("apariencia fuente", spanish).contains { $0.page == .appearance && $0.title == "Fuente" })
    // the detail of a row is searched
    #expect(found("Centro de notificaciones", spanish).contains { $0.rowID == "quiet-hours" })
    // the keywords of a row are searched and never shown: what a person may type for Sleep after, in each language
    #expect(found("inactivity timeout", english).contains { $0.rowID == "sleep-after" })
    #expect(found("tiempo de inactividad", spanish).contains { $0.rowID == "sleep-after" })
    #expect(englishIndex.first { $0.rowID == "sleep-after" }?.detail.contains("timeout") == false)
    // the shortcut of a row of Keybindings and the stage of a role of Roles are sentences with arguments
    #expect(spanishIndex.first { $0.rowID == "newSession" }?.detail == "Predeterminado: ⌘N")
    #expect(englishIndex.first { $0.rowID == "newSession" }?.detail == "Default: ⌘N")
    #expect(spanishIndex.first { $0.page == .roles && $0.groupID == "skills" }?.detail.contains(". Ejecuta la skill ") == true)
    #expect(englishIndex.first { $0.page == .roles && $0.groupID == "skills" }?.detail.contains(". Runs the skill ") == true)
}

@Test func theAnchorAndTheIdOfEveryEntryAreTheSameInEnglishAndInSpanishAndEachIsUnique() {
    #expect(englishIndex.map(\.anchor) == spanishIndex.map(\.anchor))
    #expect(englishIndex.map(\.id) == spanishIndex.map(\.id))
    #expect(englishIndex.map(\.path) == spanishIndex.map(\.path) && englishIndex.map(\.groupID) == spanishIndex.map(\.groupID) && englishIndex.map(\.rowID) == spanishIndex.map(\.rowID))
    for language in [englishIndex, spanishIndex] { #expect(Set(language.map(\.id)).count == language.count) }
    // Spanish is not English with the keys missing: a key that is missing reads as the key itself, which no entry may
    for entry in spanishIndex { for key in entry.copyKeys { #expect(entry.title != key && entry.detail != key && entry.group != key, Comment(rawValue: key)) } }
}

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
        "identities.who-signs", "identities.who-signs.create-a-bot", "identities.github-identity.orchestratorProfile", "identities.signs-as", "identities.open-on-github",
    ])
    #expect(found("Create a bot", english).first { $0.rowID == "create-a-bot" }?.page == .identities)
    #expect(found("Crear un bot", spanish).first { $0.rowID == "create-a-bot" }?.page == .identities)
    #expect(englishIndex.contains { $0.page == .roles && $0.rowID == "create-a-bot" } == false)
    // the words of the rows an identity's screen draws are found in both languages
    #expect(found("Abrir en GitHub", spanish).contains { $0.page == .identities && $0.rowID == "open-on-github" })
}

@Test func theSearchFindsTheSkillsGroupOfARoleAndItsNewSkillRowInBothLanguages() {
    for (language, index, query, guide) in [(english, englishIndex, "skills", "Write a skill"), (spanish, spanishIndex, "skills", "Escribir una skill")] {
        #expect(found(query, language).contains { $0.page == .roles && $0.groupID == "skills" && $0.path == ["author"] })
        #expect(index.first { $0.rowID == "new-skill" }.map { $0.title == guide && $0.groupID == "skills" && $0.path == ["author"] } == true)
        #expect(found(guide, language).first?.anchor == "roles.skills.new-skill")
    }
}

@Test func theSearchFindsTheBellTheSafetyRowsTheFallbackFontsAndTheBlinkInterval() {
    #expect(found("secure keyboard").contains { $0.page == .terminal && $0.groupID == "safety" && $0.rowID == "secure-keyboard-entry" })
    #expect(found("clipboard").contains { $0.groupID == "safety" && $0.rowID == "clipboard-write" })
    #expect(found("fallback fonts").contains { $0.page == .terminal && $0.groupID == "fallback-fonts" && $0.rowID == "fallback-font-list" })
    #expect(found("blink interval").contains { $0.groupID == "blinking" && $0.rowID == "blink-interval" })
    #expect(found("campana", spanish).contains { $0.groupID == "bell-group" && $0.rowID == "bell" })
}

@Test func theSearchFindsTheColorsOfTheTerminalByTheirNames() {
    #expect(found("cursor text").contains { $0.page == .terminal && $0.groupID == "cursor-colors" && $0.rowID == "cursor-text-color" && $0.path == ["colors"] })
    #expect(found("current search match").contains { $0.groupID == "search" && $0.rowID == "current-search-match-color" })
    #expect(found("bright magenta").contains { $0.page == .terminal && $0.groupID == "ansi-colors" && $0.rowID == "ansi-color-13" })
    #expect(found("selection").contains { $0.groupID == "selection" && $0.rowID == "selection-color" })
    #expect(found("cian brillante", spanish).contains { $0.groupID == "ansi-colors" && $0.rowID == "ansi-color-14" })
    #expect(found("fondo", spanish).contains { $0.groupID == "text-and-background" && $0.rowID == "background-color" })
    // the two search tuning rows are fine: the result opens the screen and its Fine tuning, in both languages
    for (query, language) in [("search tint", english), ("search highlight strength", english), ("tinte búsqueda", spanish), ("intensidad del resaltado", spanish)] {
        let hit = found(query, language).first { $0.rowID == "search-match-tint" }
        #expect(hit?.groupID == "search" && hit?.path == ["colors"] && hit?.anchor == "terminal.search.search-match-tint", "\(query)")
    }
    var fine = FineTuningState()
    fine.reveal(rowID: "search-match-tint")
    #expect(fine.isOpen(.search))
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

@Test func theSearchFindsTheRowsOfBlocksBySubsectionAndOpensTheDisclosureOfTheFineOnes() {
    // each row is on the Blocks screen, in its subsection and with its anchor, in both languages; the folded tab's width is fine and the running delay is not
    for (query, language, row, group) in [
        ("folded tab width", english, "folded-tab-width", "pinned-and-folded-command"), ("ancho de la pestaña plegada", spanish, "folded-tab-width", "pinned-and-folded-command"),
        ("hover fill color", english, "hover-fill-color", "pointer-over-block"), ("tinte del bloque fallido", spanish, "failure-tint-opacity", "failed-block"),
        ("running delay", english, "running-reveal-delay", "bar-and-actions"), ("divider thickness", english, "divider-thickness", "spacing-and-dividers"),
    ] {
        let hit = found(query, language).first { $0.rowID == row }
        #expect(hit?.groupID == group && hit?.path == ["blocks"] && hit?.anchor == "terminal.\(group).\(row)", "\(query)")
    }
    var fine = FineTuningState()
    fine.reveal(rowID: "folded-tab-width")
    fine.reveal(rowID: "running-reveal-delay")
    fine.reveal(rowID: "hover-fill-color")
    #expect(fine.open == [.pinnedAndFolded])
    // while the style is Classic the search lists none of them, and still lists the screen
    let listed = found("block").filter { terminalResultIsListed($0, hidden: [.classic]) }
    #expect(listed.contains { $0.rowID == "blocks" } && listed.contains { $0.path == ["blocks"] && $0.rowID != "blocks" } == false)
}

@Test func theSearchFindsTheOpacityAndTheRowsOfShellAndNewTerminals() {
    #expect(found("opacity").contains { $0.page == .terminal && $0.groupID == "window-and-margins" && $0.rowID == "terminal-opacity" })
    #expect(found("group color").contains { $0.page == .terminal && $0.groupID == "pane-theme" && $0.rowID == "group-style" && $0.path == TerminalScreen.styleAndTheme.path })
    #expect(found("color de los grupos", spanish).contains { $0.groupID == "pane-theme" && $0.rowID == "group-style" })
    #expect(found("start folder").contains { $0.page == .terminal && $0.groupID == "when-a-terminal-opens" && $0.rowID == "start-folder" })
    #expect(found("environment").contains { $0.groupID == "when-a-terminal-opens" && $0.rowID == "environment" })
    #expect(found("removed variables").contains { $0.groupID == "when-a-terminal-opens" && $0.rowID == "removed-variables" })
    #expect(found("shell integration").contains { $0.groupID == "shell" && $0.rowID == "shell-integration" })
    #expect(found("opacidad", spanish).contains { $0.groupID == "window-and-margins" && $0.rowID == "terminal-opacity" })
    #expect(found("carpeta de inicio", spanish).contains { $0.groupID == "when-a-terminal-opens" && $0.rowID == "start-folder" })
    #expect(found("integración", spanish).contains { $0.groupID == "shell" && $0.rowID == "shell-integration" })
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

@Test func theSearchFindsTheEightFindRowsAndTheLinkRowOnTheCommandLineScreenAndOpensTheDisclosureOfTheSeven() {
    for (query, language, row) in [
        ("find bar material", english, "find-material"), ("colors of matches", english, "find-colors"), ("find bar padding", english, "find-padding"),
        ("find bar corners", english, "find-corner-radius"), ("find bar margin", english, "find-margin"), ("find bar spacing", english, "find-spacing"),
        ("search field least width", english, "find-field-min-width"), ("search field widest", english, "find-field-max-width"), ("match count width", english, "find-count-min-width"),
        ("colores de coincidencias", spanish, "find-colors"), ("margen interno de la barra", spanish, "find-padding"),
    ] {
        let hit = found(query, language).first { $0.rowID == row }
        #expect(hit?.groupID == "find" && hit?.path == TerminalScreen.commandLine.path && hit?.anchor == "terminal.find.\(row)", "\(query)")
    }
    // the seven finer rows open the disclosure of the find bar's subsection, and the material and the link row leave it shut
    var fine = FineTuningState()
    fine.reveal(rowID: "find-material")
    fine.reveal(rowID: "find-colors")
    #expect(fine.open.isEmpty)
    fine.reveal(rowID: "find-count-min-width")
    #expect(fine.open == [.find])
    // the subsection's own title is the words "Find bar (⌘F)" in both languages
    #expect(found("find bar", english).contains { $0.groupID == "find" && $0.title == "Find bar (⌘F)" })
    #expect(found("barra de búsqueda", spanish).contains { $0.groupID == "find" && $0.title == "Barra de búsqueda (⌘F)" })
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

@Test func theNameOfThePagesSidebarGroupIsPartOfItsSearchWords() {
    func pages(_ query: String, _ language: (bundle: Bundle, locale: Locale) = english) -> Set<SettingsPage> { Set(found(query, language).map(\.page)) }
    for page in [SettingsPage.watching, .roles, .identities, .behavior] { #expect(pages("fleet").contains(page), Comment(rawValue: page.rawValue)) }
    for page in [SettingsPage.providers, .sessions, .projects] { #expect(pages("work").contains(page), Comment(rawValue: page.rawValue)) }
    for page in [SettingsPage.chat, .sidebar, .terminal] { #expect(pages("workspace").contains(page), Comment(rawValue: page.rawValue)) }
    for page in [SettingsPage.permissions, .about] { #expect(pages("system").contains(page), Comment(rawValue: page.rawValue)) }
    #expect(pages("fleet", spanish).isSuperset(of: [.watching, .roles, .identities, .behavior]))
    #expect(pages("trabajo", spanish).isSuperset(of: [.providers, .sessions, .projects]))
    // the page of a group is found whatever its row: the pages themselves are entries too
    #expect(found("fleet").contains { $0.page == .behavior && $0.isPage })
    // a page with no heading adds no word: nothing of General matches "fleet" by its place
    #expect(found("fleet").contains { $0.page == .general && $0.isPage } == false)
}

@Test func theRowsThatAreTheAppsAreOnTheAppsPagesAndTheServersStayOnTheServers() {
    // ask before deleting a session is the app's: Chat has it and Sessions does not
    #expect(englishIndex.contains { $0.page == .chat && $0.group == "Sessions" && $0.title == "Ask before deleting a session" && $0.rowID == "ask-before-deleting-a-session" })
    #expect(englishIndex.contains { $0.page == .sessions && $0.rowID == "ask-before-deleting-a-session" } == false)
    #expect(found("ask before deleting").first?.page == .chat && found("preguntar antes de eliminar", spanish).first?.page == .chat)
    // what the app chooses about starting This Mac's server and the programs it runs are on the Server page (programs under the Programs sub-screen); Fleet's starting and stopping switches and Files are on Behavior, and the identity Fleet reads GitHub as is on Identities
    for row in ["serverStartOnOpen", "programs", "carrier", "node", "git", "gh", "path"] {
        #expect(englishIndex.contains { $0.page == .server && $0.rowID == row }, Comment(rawValue: row))
        #expect(englishIndex.contains { ($0.page == .identities || $0.page == .behavior) && $0.rowID == row } == false, Comment(rawValue: row))
    }
    for row in ["startOnOpen", "confirmStop"] {
        #expect(englishIndex.contains { $0.page == .behavior && $0.rowID == row }, Comment(rawValue: row))
        #expect(englishIndex.contains { $0.page == .server && $0.rowID == row } == false, Comment(rawValue: row))
    }
    #expect(englishIndex.filter { $0.page == .identities && $0.groupID == "github-identity" }.map(\.rowID) == ["orchestratorProfile"])
    #expect(englishIndex.filter { $0.page == .behavior && $0.groupID == "files" }.map(\.rowID) == ["carrierFolder", "logs", "startLog"])
    #expect(found("ask before stopping").first?.page == .behavior && found("carrier").contains { $0.page == .server && $0.path == ["programs"] })
}
