import Foundation
import Testing

@testable import CarrierCore

private typealias Language = (bundle: Bundle, locale: Locale)

private func session(_ id: String, _ title: String) -> SessionRow {
    SessionRow(id: id, title: title, workspace: "carrier", agent: "claude", state: .idle, updatedAt: Date(timeIntervalSince1970: 100))
}

private let sessions = [session("a", "Fix login"), session("b", "Write docs")]

private func openTerminal() -> (sections: [TerminalSidebarSection], id: UUID) {
    var registry = TerminalRegistry()
    _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp/scratch", title: "shell"))
    let terminals = registry.standaloneTerminals()
    return (terminalSidebarSections(terminals: terminals, layout: TerminalSidebarLayout()), terminals[0].id)
}

private func groups(
    _ ids: [String], selection: Selection = .newSession, sessions: [SessionRow] = sessions, terminals: [TerminalSidebarSection] = [], _ language: Language = english
) -> [PaletteGroup] {
    let input = PaletteInput(bundle: language.bundle, locale: language.locale, selection: selection, sessions: sessions, terminals: terminals)
    return paletteEmptyGroups(input: input, history: PaletteHistory(ids: ids))
}

private func freshDefaults() -> UserDefaults {
    let suite = "palette-recent-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return defaults
}

@Test func theOpenSessionOrTerminalAddsItsActionsToTheSuggestions() {
    #expect(groups([], selection: .session(SessionKey(thisMac: "a")))[0].rows.map(\.title) == ["New session", "New terminal", "Stop agent", "Focus the message box", "Copy last answer"])
    let terminal = openTerminal()
    #expect(
        groups([], selection: .terminal(id: terminal.id), terminals: terminal.sections)[0].rows.map(\.title)
            == ["New session", "New terminal", "New terminal tab", "Split right", "Rename terminal"])
}

@Test func aSessionOrTerminalThatIsGoneDropsOutAndSoDoesAnActionOfAViewThatIsNotOpen() {
    let listed = groups(["session.gone", "terminal.\(UUID().uuidString)", "terminal.rename", "session.stopAgent", "session.this-mac/a", "view.sessions"])
    #expect(listed[0].rows.map(\.title) == ["Fix login", "Sessions"])
    // the action comes back while its view is open
    #expect(groups(["session.stopAgent"], selection: .session(SessionKey(thisMac: "a")))[0].rows.map(\.title) == ["Stop agent"])
}

@Test func theHistoryRoundTripsThroughUserDefaults() {
    let defaults = freshDefaults()
    #expect(PaletteHistory.stored(in: defaults).ids.isEmpty)
    var history = PaletteHistory()
    history.record("view.sessions")
    history.record("session.a")
    history.store(in: defaults)
    #expect(PaletteHistory.stored(in: defaults) == history)
    #expect(PaletteHistory.stored(in: defaults).ids == ["session.a", "view.sessions"])
}
