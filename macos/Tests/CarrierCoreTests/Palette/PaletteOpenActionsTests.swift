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

@Test func pickingARowRunsTheShortcutOrTheTerminalActionItNames() {
    var shortcuts: [ShortcutAction] = [], terminals: [PaletteTerminalAction] = []
    let context = PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, perform: { shortcuts.append($0) }, terminal: { terminals.append($0) })
    listed(.session(SessionKey(thisMac: "s1"))).filter { $0.id.hasPrefix("session.") }.forEach { $0.run(context) }
    listed(.terminal(id: UUID())).filter { $0.id.hasPrefix("terminal.") }.forEach { $0.run(context) }
    #expect(shortcuts == [.conversation(.stopAgent), .archiveSession, .search, .conversation(.focusBox), .conversation(.copyLastAnswer), .conversation(.toggleToolFolds)])
    #expect(terminals == PaletteTerminalAction.allCases)
}
