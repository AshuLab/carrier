import Foundation

// → on the Sessions or Terminal row lists them inside the palette as the sidebar groups them (docs/macos/palette.md). It is a step whose rows are
// read from the window's lists each time the box draws, so it follows them while it is open.

/// The browse step of a view: Sessions and Terminal have one, any other view nil.
func browseStep(of command: ShortcutCommand, _ input: PaletteInput) -> PaletteStep? {
    switch command {
    case .sessions:
        PaletteStep(
            field: Copy.paletteBrowseSessionsField(bundle: input.bundle, locale: input.locale),
            hint: Copy.paletteBrowseBackHint(bundle: input.bundle, locale: input.locale), content: .live(browseSessionRows))
    case .terminal:
        PaletteStep(
            field: Copy.paletteBrowseTerminalsField(bundle: input.bundle, locale: input.locale),
            hint: Copy.paletteBrowseBackHint(bundle: input.bundle, locale: input.locale), content: .live(browseTerminalRows))
    default: nil
    }
}

/// The sessions the sidebar lists, in its "By state" groups (Needs you, Unread, Idle, Asleep, Working; a group with none is left out), the newest first in each.
func browseSessionRows(_ input: PaletteInput) -> [PaletteRow] {
    sessionGroups(input.sessions, by: .status, bundle: input.bundle, locale: input.locale).flatMap { group in
        group.rows.map { session in
            PaletteRow(
                id: "session.\(session.key.stored)", icon: .messages, title: session.title, detail: ([session.workspace] + [input.hostName(of: session)].compactMap { $0 }).joined(separator: " · "), keywords: input.keywords(of: session),
                group: group.title,
                run: { $0.shell.selection = .session(session.key) })
        }
    }
}

/// The terminals in the order of the sidebar's Terminal list, under their group; the pinned ones and the ones in no group have a header of their own.
/// A terminal that is pinned and in a group is listed once, where the list first draws it.
func browseTerminalRows(_ input: PaletteInput) -> [PaletteRow] {
    var seen: Set<UUID> = []
    return input.terminals.flatMap { section in
        let title =
            section.group?.name
            ?? (section.part == .pinnedTerminals
                ? Copy.terminalSectionPinned(bundle: input.bundle, locale: input.locale) : Copy.paletteNewTerminalStandalone(bundle: input.bundle, locale: input.locale))
        return section.terminals.filter { seen.insert($0.id).inserted }.map { terminal in
            PaletteRow(
                id: "terminal.\(terminal.id.uuidString)", icon: .terminal, title: terminal.title(bundle: input.bundle, locale: input.locale),
                detail: abbreviatedTerminalPath(terminal.workingDirectory), keywords: [terminal.workingDirectory], group: title,
                run: { $0.shell.selection = .terminal(id: terminal.id) })
        }
    }
}

public extension PaletteStep {
    /// What the step lists for what is typed: a list or a live list (read when asked) narrowed as the first list is, the groups of a live one kept in their order so a header
    /// is drawn once; a message has no rows.
    func rows(_ query: String, input: @autoclosure () -> PaletteInput) -> [PaletteRow] {
        switch content {
        case .list(let rows): return paletteNarrow(rows, query)
        case .live(let make):
            let rows = make(input())
            var place: [String: Int] = [:]
            for row in rows { if let group = row.group, place[group] == nil { place[group] = place.count } }
            func order(_ row: PaletteRow) -> Int { row.group.flatMap { place[$0] } ?? 0 }
            return paletteNarrow(rows, query).enumerated().sorted { (order($0.element), $0.offset) < (order($1.element), $1.offset) }.map(\.element)
        case .message: return []
        }
    }
}

public extension [PaletteStep] {
    /// Esc: leaves the last step for the list it came from; false when there is none, and the palette closes.
    mutating func goBack() -> Bool {
        guard isEmpty == false else { return false }
        removeLast()
        return true
    }

    /// ←: leaves a browse list as esc does, only while the field is empty (with text it moves the caret).
    func leftArrowGoesBack(query: String) -> Bool {
        guard case .live? = last?.content else { return false }
        return query.isEmpty
    }
}

/// →: browses only from an empty field or with the caret after the last letter and nothing selected; anywhere else it moves the caret.
/// `selection` is the field editor's selected range (nil when there is no editor to ask).
public func rightArrowBrowses(query: String, selection: NSRange?) -> Bool {
    query.isEmpty || selection == NSRange(location: (query as NSString).length, length: 0)
}
