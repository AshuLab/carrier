import Foundation
import Testing

@testable import CarrierCore

private typealias Language = (bundle: Bundle, locale: Locale)

private func session(_ id: String, _ title: String, in project: String, _ state: SessionState = .idle, at seconds: Double, unread: Bool = false, archived: Bool = false) -> SessionRow {
    SessionRow(id: id, title: title, workspace: project, agent: "claude", state: state, updatedAt: Date(timeIntervalSince1970: seconds), archived: archived, unread: unread)
}

private let fixtureSessions = [
    session("a", "Fix login", in: "carrier", at: 100),
    session("b", "Write docs", in: "carrier", .waiting, at: 300),
    session("c", "Old login", in: "carrier", at: 400, archived: true),
    session("d", "Refactor router", in: "web", .working, at: 200),
    session("e", "Check the build", in: "web", at: 500, unread: true),
    session("f", "Ask for a review", in: "carrier", .waiting, at: 600),
]

/// Four terminals: "shell" and "scratch" in no group, "logs" in the group Servers, "Builds" pinned in no group.
private func fixtureTerminals() -> (sections: [TerminalSidebarSection], ids: [UUID]) {
    var registry = TerminalRegistry()
    for (name, folder) in [("shell", "/Users/me/code/carrier"), ("logs", "/var/log"), ("scratch", "/tmp/scratch"), ("build", "/tmp/build")] {
        _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: folder, title: name))
    }
    let terminals = registry.standaloneTerminals()
    var layout = TerminalSidebarLayout()
    layout.move(terminals[1].id, toGroup: layout.createGroup(named: "Servers"))
    return (terminalSidebarSections(terminals: terminals, layout: layout), terminals.map(\.id))
}

private func input(_ language: Language = english, sessions: [SessionRow] = fixtureSessions, terminals: [TerminalSidebarSection] = fixtureTerminals().sections) -> PaletteInput {
    PaletteInput(bundle: language.bundle, locale: language.locale, sessions: sessions, terminals: terminals)
}

/// The step → opens on the view row with `id`.
private func browse(_ id: String, _ input: PaletteInput) -> PaletteStep? {
    paletteRows("", input: input, sources: [viewsSource]).first { $0.id == id }?.browse
}

private func rows(_ id: String, _ query: String = "", _ input: PaletteInput = input()) -> [PaletteRow] {
    browse(id, input)?.rows(query, input: input) ?? []
}

/// The headers and the titles under them, as the list draws them.
private func drawn(_ rows: [PaletteRow]) -> [String] {
    var lines: [String] = []
    for (index, row) in rows.enumerated() {
        if let group = row.group, group != rows[..<index].last?.group { lines.append("# \(group)") }
        lines.append(row.title)
    }
    return lines
}

@Test func onlyTheSessionsAndTerminalRowsBrowse() {
    let rows = paletteRows("", input: input(), sources: [viewsSource])
    #expect(rows.filter { $0.browse != nil }.map(\.id) == ["view.sessions", "view.terminal"])
    // Return still runs the row and nothing else: a browse row has no step of its own
    #expect(rows.allSatisfy { $0.step == nil })
}

@Test func browsingSessionsListsThemInTheSidebarsGroupsNewestFirstAndLeavesArchivedOnesOut() {
    #expect(
        drawn(rows("view.sessions")) == [
            "# Needs you", "Ask for a review", "Write docs", "# Unread", "Check the build", "# Idle", "Fix login", "# Working", "Refactor router",
        ])
    #expect(rows("view.sessions").map(\.id) == ["session.this-mac/f", "session.this-mac/b", "session.this-mac/e", "session.this-mac/a", "session.this-mac/d"])
}

@Test func aGroupWithNoSessionIsLeftOut() {
    #expect(drawn(rows("view.sessions", "", input(sessions: [session("a", "Fix login", in: "carrier", at: 1)]))) == ["# Idle", "Fix login"])
    #expect(rows("view.sessions", "", input(sessions: [])).isEmpty)
}

@Test func browsingTerminalsListsThemByGroupWithTheStandaloneOnesApart() {
    let (sections, _) = fixtureTerminals()
    #expect(drawn(rows("view.terminal", "", input(terminals: sections))) == ["# Standalone", "shell", "scratch", "build", "# Servers", "logs"])
    #expect(rows("view.terminal", "", input(terminals: sections)).map(\.detail) == ["/Users/me/code/carrier", "/tmp/scratch", "/tmp/build", "/var/log"])
}

@Test func aPinnedTerminalIsListedOnceUnderPinned() {
    var registry = TerminalRegistry()
    for folder in ["/tmp/a", "/tmp/b"] { _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: folder, title: "t")) }
    let terminals = registry.standaloneTerminals()
    var layout = TerminalSidebarLayout()
    layout.move(terminals[0].id, toGroup: layout.createGroup(named: "Work"))
    layout.setPinned([terminals[0].id], true)
    let found = rows("view.terminal", "", input(terminals: terminalSidebarSections(terminals: terminals, layout: layout)))
    #expect(drawn(found) == ["# Pinned", "t", "# Standalone", "t"])
    #expect(Set(found.map(\.id)).count == 2)
}

@Test func typingFiltersTheBrowseListAndKeepsEachGroupTogether() {
    #expect(drawn(rows("view.sessions", "ro")) == ["# Working", "Refactor router"])
    // a word of the title, and the project of the session
    #expect(rows("view.sessions", "carrier").map(\.id) == ["session.this-mac/f", "session.this-mac/b", "session.this-mac/a"])
    #expect(drawn(rows("view.sessions", "o")) == ["# Needs you", "Ask for a review", "Write docs", "# Idle", "Fix login", "# Working", "Refactor router"])
    #expect(rows("view.sessions", "zzz").isEmpty)
    #expect(rows("view.terminal", "logs").map(\.title) == ["logs"])
    #expect(rows("view.terminal", "scratch").map(\.title) == ["scratch"])
    // the folder is found too
    #expect(rows("view.terminal", "var log").map(\.title) == ["logs"])
}

@Test func returnOnABrowseRowOpensThatSessionOrTerminal() {
    let (sections, ids) = fixtureTerminals()
    let shell = WindowShell()
    let context = PaletteContext(shell: shell, showSettings: { _, _ in })
    rows("view.sessions").first { $0.id == "session.this-mac/d" }?.run(context)
    #expect(shell.selection == .session(SessionKey(thisMac: "d")))
    rows("view.terminal", "", input(terminals: sections)).first { $0.title == "logs" }?.run(context)
    #expect(shell.selection == .terminal(id: ids[1]))
}

@Test func theBrowseListReadsTheLatestListsEachTimeItIsAskedFor() {
    let step = browse("view.sessions", input())!
    #expect(step.rows("", input: input()).count == 5)
    #expect(step.rows("", input: input(sessions: Array(fixtureSessions.prefix(1)))).map(\.id) == ["session.this-mac/a"])
    #expect(step.rows("", input: input(sessions: [])).isEmpty)
}

@Test func theBrowseStepHasItsOwnFieldAndFooterInBothLanguages() {
    let (sessions, terminals) = (browse("view.sessions", input())!, browse("view.terminal", input())!)
    #expect(sessions.field == "Filter sessions…" && terminals.field == "Filter terminals…")
    #expect(sessions.hint == "← or esc to go back" && terminals.hint == "← or esc to go back")
    let (spanishSessions, spanishTerminals) = (browse("view.sessions", input(spanish))!, browse("view.terminal", input(spanish))!)
    #expect(spanishSessions.field == "Filtrar sesiones…" && spanishTerminals.field == "Filtrar terminales…")
    #expect(spanishSessions.hint == "← o esc para volver")
    #expect(Copy.paletteBrowseHint(bundle: english.bundle, locale: english.locale) == "→ to browse · esc to close")
    #expect(Copy.paletteBrowseHint(bundle: spanish.bundle, locale: spanish.locale) == "→ para explorar · esc para cerrar")
}

@Test func theGroupTitlesAreInSpanishToo() {
    #expect(drawn(rows("view.sessions", "", input(spanish))).filter { $0.hasPrefix("#") } == ["# Te necesita", "# Sin leer", "# Inactiva", "# Trabajando"])
    #expect(drawn(rows("view.terminal", "", input(spanish))).contains("# Independiente"))
}

@Test func theRowsOfABrowseListOpenNoStepFurther() {
    #expect(rows("view.sessions").allSatisfy { $0.step == nil && $0.browse == nil })
    #expect(rows("view.terminal").allSatisfy { $0.step == nil && $0.browse == nil })
}

@Test func escGoesBackToTheListItCameFromBeforeItClosesAndLeftDoesTooOnAnEmptyField() {
    let browsing = browse("view.sessions", input())!
    var steps: [PaletteStep] = []
    // nothing to go back from on the first list: the palette closes
    var wentBack = steps.goBack()
    #expect(wentBack == false)
    #expect(steps.leftArrowGoesBack(query: "") == false)
    steps.append(browsing)
    #expect(steps.leftArrowGoesBack(query: ""))
    // with text ← moves the caret
    #expect(steps.leftArrowGoesBack(query: "ro") == false)
    wentBack = steps.goBack()
    #expect(wentBack)
    #expect(steps.isEmpty)
    // the list it came from is the one it was
    #expect(paletteRows("", input: input(), sources: [viewsSource]).map(\.id).first == "view.sessions")
    wentBack = steps.goBack()
    #expect(wentBack == false)
    // a step that is not a browse list (a choice of projects) is left by esc only
    steps.append(PaletteStep(field: "", hint: "", content: .list([])))
    #expect(steps.leftArrowGoesBack(query: "") == false)
    wentBack = steps.goBack()
    #expect(wentBack)
}

@Test func rightBrowsesFromAnEmptyFieldOrWithTheCaretAtTheEndAndOtherwiseMovesTheCaret() {
    // empty: whatever the editor says
    #expect(rightArrowBrowses(query: "", selection: nil))
    #expect(rightArrowBrowses(query: "", selection: NSRange(location: 0, length: 0)))
    // caret after the last letter, nothing selected
    #expect(rightArrowBrowses(query: "sess", selection: NSRange(location: 4, length: 0)))
    // caret inside the text, at its start, or no editor to ask: the caret moves
    #expect(rightArrowBrowses(query: "sess", selection: NSRange(location: 2, length: 0)) == false)
    #expect(rightArrowBrowses(query: "sess", selection: NSRange(location: 0, length: 0)) == false)
    #expect(rightArrowBrowses(query: "sess", selection: nil) == false)
    // a selection, even one that ends at the end, is collapsed by → and does not browse
    #expect(rightArrowBrowses(query: "sess", selection: NSRange(location: 2, length: 2)) == false)
    #expect(rightArrowBrowses(query: "sess", selection: NSRange(location: 0, length: 4)) == false)
    // the length counts UTF-16 units, as the editor's range does
    #expect(rightArrowBrowses(query: "sesión 🙂", selection: NSRange(location: 9, length: 0)))
}
