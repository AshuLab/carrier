import Foundation
import Testing

@testable import CarrierCore

private func freshTable() -> ShortcutTable {
    let suite = "palette-open-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return ShortcutTable(defaults: defaults)
}

private func listed(_ selection: Selection, _ language: (bundle: Bundle, locale: Locale) = english, table: ShortcutTable = freshTable()) -> [PaletteRow] {
    paletteRows("", input: PaletteInput(table: table, bundle: language.bundle, locale: language.locale, selection: selection))
}

private let sessionTitles = ["Stop agent", "Archive session", "Search sessions", "Focus the message box", "Copy last answer", "Fold tool calls"]
private let terminalTitles = [
    "Rename terminal", "New terminal tab", "Split right", "Split down", "Zoom the pane", "Close the pane", "Show or hide the terminal drawer",
]

@Test func withASessionOpenThePaletteListsItsSixActionsWithTheirKeys() {
    let rows = listed(.session(SessionKey(thisMac: "s1"))).filter { $0.id.hasPrefix("session.") }
    #expect(rows.map(\.title) == sessionTitles)
    #expect(rows.map(\.key) == ["⌘.", "⇧⌘A", "⌘F", "⌘L", "⇧⌘C", "⌥⌘E"])
    #expect(listed(.session(SessionKey(thisMac: "s1"))).count == listed(.newSession).count + 6)
}

@Test func withATerminalOpenThePaletteListsItsSevenActionsWithTheTerminalMenusKeys() {
    let rows = listed(.terminal(id: UUID())).filter { $0.id.hasPrefix("terminal.") }
    #expect(rows.map(\.title) == terminalTitles)
    #expect(rows.map(\.key) == ["F2", "⌘T", "⌘D", "⇧⌘D", "⇧⌘↵", "⇧⌘W", "⌃⌘T"])
    #expect(listed(.terminal(id: UUID())).count == listed(.newSession).count + 7)
}

@Test func withNeitherOpenNoneOfThemIsListed() {
    for selection in [Selection.newSession, .sessions, .terminals, .newSession, .archive, .carrier, .usage, .epic(repo: "a/b", issue: 1)] {
        #expect(listed(selection).contains { $0.id.hasPrefix("session.") || $0.id.hasPrefix("terminal.") } == false)
    }
}

@Test func theSessionActionsShowTheKeysThePersonSetAndNoneWhenCleared() {
    let table = freshTable()
    table.set(KeyCombo(key: "k", modifiers: [.command, .option]), for: .stopAgent)
    table.set(nil, for: .archiveSession)
    let rows = listed(.session(SessionKey(thisMac: "s1")), table: table)
    #expect(rows.first { $0.id == "session.stopAgent" }?.key == "⌥⌘K")
    #expect(rows.first { $0.id == "session.archiveSession" }?.key == nil)
    #expect(rows.first { $0.id == "session.search" }?.key == "⌘F")
}

@Test func theActionsAreNamedInSpanishAndKeepTheirIds() {
    let session = listed(.session(SessionKey(thisMac: "s1")), spanish), terminal = listed(.terminal(id: UUID()), spanish)
    #expect(session.suffix(6).map(\.title) == [
        "Detener al agente", "Archivar la sesión", "Buscar sesiones", "Enfocar la caja de mensajes", "Copiar la última respuesta", "Plegar las llamadas a herramientas",
    ])
    #expect(session.map(\.id) == listed(.session(SessionKey(thisMac: "s1"))).map(\.id))
    #expect(terminal.suffix(7).map(\.title) == [
        "Renombrar la terminal", "Nueva pestaña de terminal", "Dividir a la derecha", "Dividir hacia abajo", "Ampliar el panel", "Cerrar el panel",
        "Mostrar u ocultar el panel de la terminal",
    ])
}

@Test func pickingARowRunsTheShortcutOrTheTerminalActionItNames() {
    var shortcuts: [ShortcutAction] = [], terminals: [PaletteTerminalAction] = []
    let context = PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, perform: { shortcuts.append($0) }, terminal: { terminals.append($0) })
    listed(.session(SessionKey(thisMac: "s1"))).filter { $0.id.hasPrefix("session.") }.forEach { $0.run(context) }
    listed(.terminal(id: UUID())).filter { $0.id.hasPrefix("terminal.") }.forEach { $0.run(context) }
    #expect(shortcuts == [.conversation(.stopAgent), .archiveSession, .search, .conversation(.focusBox), .conversation(.copyLastAnswer), .conversation(.toggleToolFolds)])
    #expect(terminals == PaletteTerminalAction.allCases)
}
