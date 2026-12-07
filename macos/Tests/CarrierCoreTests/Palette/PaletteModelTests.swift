import Foundation
import Testing

@testable import CarrierCore

private func freshTable() -> ShortcutTable {
    let suite = "palette-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return ShortcutTable(defaults: defaults)
}

private typealias Language = (bundle: Bundle, locale: Locale)

private func input(_ language: Language, table: ShortcutTable = freshTable()) -> PaletteInput {
    PaletteInput(table: table, bundle: language.bundle, locale: language.locale)
}

/// What the palette lists for `query` from the views (the other groups have tests of their own).
private func listed(_ query: String, _ language: Language = english, table: ShortcutTable = freshTable()) -> [PaletteRow] {
    paletteRows(query, input: input(language, table: table), sources: [viewsSource])
}

/// A group of the fixtures, to see how the model merges and how a word matches rows the views do not have.
private func source(_ order: Int, _ titles: [String]) -> PaletteSource {
    PaletteSource(order: order) { _ in titles.map { PaletteRow(id: "fixture.\($0)", icon: .bolt, title: $0, run: { _ in }) } }
}

@Test func theBoxEmptyListsTheSevenViewsInOrderWithTheKeysTheyHaveToday() {
    let rows = listed("")
    #expect(rows.map(\.title) == ["Home", "Sessions", "Terminal", "Carrier", "Archive", "Usage", "Settings"])
    #expect(rows.map(\.key) == ["⌘1", "⌘2", "⌘3", "⌘4", "⌘5", nil, "⌘,"])
    #expect(rows.map(\.id) == ["view.home", "view.sessions", "view.terminal", "view.carrier", "view.archive", "view.usage", "view.settings"])
    // spaces alone are an empty box too
    #expect(listed("   ").count == 7)
}

@Test func theViewsAreNamedInSpanishAndKeepTheirIdsAndKeys() {
    let rows = listed("", spanish)
    #expect(rows.map(\.title) == ["Inicio", "Sesiones", "Terminal", "Carrier", "Archivadas", "Uso", "Ajustes"])
    #expect(rows.map(\.id) == listed("").map(\.id))
    #expect(rows.map(\.key) == listed("").map(\.key))
}

@Test func aKeyThePersonMovedIsTheOneTheRowShowsAndAClearedOneShowsNone() {
    let table = freshTable()
    table.set(KeyCombo(key: "h", modifiers: [.command, .option]), for: .home)
    table.set(nil, for: .archive)
    let rows = listed("", table: table)
    #expect(rows.first { $0.id == "view.home" }?.key == "⌥⌘H")
    #expect(rows.first { $0.id == "view.archive" }?.key == nil)
    #expect(rows.first { $0.id == "view.sessions" }?.key == "⌘2")
}

@Test func typingNarrowsTheListInEachLanguage() {
    #expect(listed("home").map(\.title) == ["Home"])
    #expect(listed("TERM").map(\.title) == ["Terminal"])
    #expect(listed("zzz").isEmpty)
    #expect(listed("inicio", spanish).map(\.title) == ["Inicio"])
    // accents and case do not matter, and a word that is the other language's finds nothing
    #expect(listed("ÍNI", spanish).map(\.title) == ["Inicio"])
    #expect(listed("ajus", spanish).map(\.title) == ["Ajustes"])
    #expect(listed("settings", spanish).isEmpty)
    // every word has to match
    #expect(listed("sess ion").map(\.title) == ["Sessions"])
    #expect(listed("sess zzz").isEmpty)
}

@Test func aWordThatIsPartOfATitleRanksBeforeOneThatIsInsideIt() {
    let rows = paletteRows("ar", input: input(english), sources: [source(1, ["Share", "Go to archive", "Archive"])])
    #expect(rows.map(\.title) == ["Archive", "Go to archive", "Share"])
    // as good as another, a row keeps the place of its list
    #expect(paletteRows("sh", input: input(english), sources: [source(1, ["Show", "Shape"])]).map(\.title) == ["Show", "Shape"])
}

@Test func theLettersOfAWordInOrderMatchOnlyFromThreeLettersAndWhenTheyStayClose() {
    // three letters in order in "Home": the first and last are 3 apart, inside twice the word length (6)
    #expect(paletteScore("hme", in: "Home") == 0)
    #expect(paletteScore("hoe", in: "Home") == 0)
    // a three-letter word is enough
    #expect(paletteScore("trm", in: "Terminal") == 0)
    // two letters apart are not a match unless they are together
    #expect(paletteScore("tm", in: "Terminal") == nil)
    #expect(paletteScore("te", in: "Terminal") == 3)
    // too loose: "home" is in "Switch to the light theme", but its letters are 19 apart
    #expect(paletteScore("home", in: "Switch to the light theme") == nil)
    // exactly twice its length apart is still a match, one more is not
    #expect(paletteScore("abc", in: "a1b3c") == 0)
    #expect(paletteScore("abc", in: "a1b345c") == 0)
    #expect(paletteScore("abc", in: "a1b3456c") == nil)
    #expect(paletteScore("abc", in: "a1b") == nil)
    // a first letter that is too far from the rest is not the only one: a later one can be close
    #expect(paletteScore("abc", in: "a1234567ab3c") == 0)
}

@Test func aWordThatMatchesTooLooselyDoesNotListTheRow() {
    let rows = paletteRows("home", input: input(english), sources: [source(1, ["Switch to the light theme", "Home"])])
    #expect(rows.map(\.title) == ["Home"])
    // the same letters closer together do match
    #expect(paletteRows("tth", input: input(english), sources: [source(1, ["Switch to the light theme"])]).count == 1)
}

@Test func theGroupsAreMergedInTheOrderTheyAskForWhereverTheyAreListed() {
    let late = source(30, ["Late"]), early = source(5, ["Early"]), middle = source(10, ["Middle one", "Middle two"])
    #expect(paletteRows("", input: input(english), sources: [late, early, middle]).map(\.title) == ["Early", "Middle one", "Middle two", "Late"])
    #expect(paletteRows("", input: input(english), sources: []).isEmpty)
    // the views are one of them, so another group is added without touching it
    let both = paletteRows("", input: input(english), sources: [viewsSource, source(20, ["Other"])]).map(\.title)
    #expect(both == ["Home", "Sessions", "Terminal", "Carrier", "Archive", "Usage", "Settings", "Other"])
}

@Test func pickingAViewSelectsItAndSettingsOpensTheWindow() {
    let shell = WindowShell()
    var settings: [(SettingsPage?, SettingsPlace?)] = []
    let context = PaletteContext(shell: shell, showSettings: { settings.append(($0, $1)) })
    for (id, selection) in [("view.sessions", Selection.sessions), ("view.terminal", .terminals), ("view.carrier", .carrier), ("view.archive", .archive), ("view.usage", .usage), ("view.home", .home)] {
        listed("").first { $0.id == id }?.run(context)
        #expect(shell.selection == selection)
    }
    #expect(settings.isEmpty)
    listed("").first { $0.id == "view.settings" }?.run(context)
    #expect(settings.count == 1 && settings[0].0 == nil && settings[0].1 == nil)
    #expect(shell.selection == .home)
}

// MARK: the open sessions and terminals

private func session(_ id: String, _ title: String, in project: String, _ state: SessionState = .idle, at seconds: Double, archived: Bool = false) -> SessionRow {
    SessionRow(id: id, title: title, workspace: project, agent: "claude", state: state, updatedAt: Date(timeIntervalSince1970: seconds), archived: archived)
}

private let fixtureSessions = [
    session("a", "Fix login", in: "carrier", at: 100),
    session("b", "Write docs", in: "carrier", .waiting, at: 300),
    session("c", "Old login", in: "carrier", at: 400, archived: true),
    session("d", "Refactor router", in: "web", .working, at: 200),
]

/// Three terminals, the first named by the person and the second in the group Servers.
private func fixtureTerminals() -> (sections: [TerminalSidebarSection], ids: [UUID]) {
    var registry = TerminalRegistry()
    for (name, folder) in [("shell", "/Users/me/code/carrier"), ("logs", "/var/log"), ("shell", "/tmp/scratch")] {
        _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: folder, title: name))
    }
    var terminals = registry.standaloneTerminals()
    terminals[0].customName = "Builds"
    var layout = TerminalSidebarLayout()
    layout.move(terminals[1].id, toGroup: layout.createGroup(named: "Servers"))
    return (terminalSidebarSections(terminals: terminals, layout: layout), terminals.map(\.id))
}

private func things(_ query: String, _ language: Language = english, sessions: [SessionRow] = fixtureSessions, terminals: [TerminalSidebarSection] = fixtureTerminals().sections) -> [PaletteRow] {
    paletteRows(
        query, input: PaletteInput(table: freshTable(), bundle: language.bundle, locale: language.locale, sessions: sessions, terminals: terminals), sources: [thingsSource])
}

@Test func theOpenSessionsAreListedMostRecentFirstWithTheirProjectAndStateAndNeverTheArchivedOnes() {
    let rows = things("", terminals: [])
    #expect(rows.map(\.title) == ["Write docs", "Refactor router", "Fix login"])
    #expect(rows.map(\.id) == ["session.this-mac/b", "session.this-mac/d", "session.this-mac/a"])
    #expect(rows.map(\.detail) == ["carrier · Needs you", "web · Working", "carrier · Idle"])
    #expect(rows.map(\.kind) == ["Session", "Session", "Session"])
    #expect(rows.allSatisfy { $0.key == nil })
}

@Test func aSessionIsFoundByItsTitleOrItsProjectAndAnArchivedOneByNeither() {
    #expect(things("login").map(\.id) == ["session.this-mac/a"])
    #expect(things("rout").map(\.id) == ["session.this-mac/d"])
    // a project lists its sessions, the most recent first
    #expect(things("carrier").filter { $0.id.hasPrefix("session.") }.map(\.id) == ["session.this-mac/b", "session.this-mac/a"])
    // a word of the title and one of the project, together
    #expect(things("login carr").map(\.id) == ["session.this-mac/a"])
    #expect(things("old").isEmpty)
}

@Test func theSessionsStateAndKindAreSaidInSpanish() {
    let rows = things("", spanish, terminals: [])
    #expect(rows.map(\.detail) == ["carrier · Te necesita", "web · Trabajando", "carrier · Inactiva"])
    #expect(rows.map(\.kind) == ["Sesión", "Sesión", "Sesión"])
    #expect(things("carrier", spanish, terminals: []).map(\.id) == ["session.this-mac/b", "session.this-mac/a"])
}

@Test func theOpenTerminalsAreListedInTheOrderOfTheSidebarWithTheirFolderAndGroup() {
    let fixture = fixtureTerminals()
    let rows = things("", sessions: [], terminals: fixture.sections)
    // the sidebar lists the terminals in no group first, then each group
    #expect(rows.map(\.title) == ["Builds", "shell", "logs"])
    #expect(rows.map(\.id) == [fixture.ids[0], fixture.ids[2], fixture.ids[1]].map { "terminal.\($0.uuidString)" })
    #expect(rows.map(\.detail) == ["/Users/me/code/carrier", "/tmp/scratch", "/var/log · Servers"])
    #expect(rows.map(\.kind) == ["Terminal", "Terminal", "Terminal"])
}

@Test func aTerminalIsFoundByItsNameOrItsFolderAndPickingItSelectsIt() {
    let fixture = fixtureTerminals()
    #expect(things("builds", sessions: [], terminals: fixture.sections).map(\.title) == ["Builds"])
    let logs = things("var", sessions: [], terminals: fixture.sections)
    #expect(logs.map(\.title) == ["logs"])
    // its folder as the sidebar writes it, and its group when it has one
    #expect(logs.map(\.detail) == ["/var/log · Servers"])
    #expect(things("scratch", sessions: [], terminals: fixture.sections).map(\.detail) == ["/tmp/scratch"])
    let shell = WindowShell()
    logs[0].run(PaletteContext(shell: shell, showSettings: { _, _ in }))
    #expect(shell.selection == .terminal(id: fixture.ids[1]))
}

@Test func pickingASessionSelectsItAsTheSidebarDoes() {
    let shell = WindowShell()
    things("fix").first?.run(PaletteContext(shell: shell, showSettings: { _, _ in }))
    #expect(shell.selection == .session(SessionKey(thisMac: "a")))
}

@Test func theRowsFollowTheListsTheyAreMadeFrom() {
    var sessions = fixtureSessions
    #expect(things("login", sessions: sessions).map(\.id) == ["session.this-mac/a"])
    // a session is renamed, another is archived and a new one opens
    sessions[0].title = "Fix signup"
    sessions[1].archived = true
    sessions.append(session("e", "Login again", in: "web", at: 500))
    #expect(things("login", sessions: sessions).map(\.id) == ["session.this-mac/e"])
    #expect(things("docs", sessions: sessions).isEmpty)
    // a terminal that closed is gone
    var terminals = fixtureTerminals().sections
    terminals.removeAll { $0.group != nil }
    #expect(things("logs", sessions: [], terminals: terminals).isEmpty)
}
