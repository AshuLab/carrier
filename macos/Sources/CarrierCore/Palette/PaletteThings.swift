import Foundation

/// Go to a thing that is open: each session the sidebar does not archive, the most recent first, then each terminal in the order of its list.
/// A session is found by its title or its project, a terminal by its name or its folder.
let thingsSource = PaletteSource(order: 20) { input in
    let kind = Copy.paletteThingSession(bundle: input.bundle, locale: input.locale)
    let sessions = input.sessions.filter { $0.archived == false }.sorted { $0.sortedAt > $1.sortedAt }.map { session in
        PaletteRow(
            id: "session.\(session.key.stored)", icon: .messages, title: session.title,
            detail: ([session.workspace, session.status.title(bundle: input.bundle, locale: input.locale)] + [input.hostName(of: session)].compactMap { $0 }).joined(separator: " · "), kind: kind,
            keywords: input.keywords(of: session),
            run: { $0.shell.selection = .session(session.key) })
    }
    let terminalKind = Copy.paletteThingTerminal(bundle: input.bundle, locale: input.locale)
    var groups: [UUID: String] = [:]
    for section in input.terminals { for terminal in section.terminals { if let group = section.group { groups[terminal.id] = group.name } } }
    let terminals = input.terminals.displayedTerminals.map { terminal in
        PaletteRow(
            id: "terminal.\(terminal.id.uuidString)", icon: .terminal, title: terminal.title(bundle: input.bundle, locale: input.locale),
            detail: [abbreviatedTerminalPath(terminal.workingDirectory), groups[terminal.id]].compactMap { $0 }.joined(separator: " · "), kind: terminalKind,
            keywords: [terminal.workingDirectory], run: { $0.shell.selection = .terminal(id: terminal.id) })
    }
    return sessions + terminals
}
