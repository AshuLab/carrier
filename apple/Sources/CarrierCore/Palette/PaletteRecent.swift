import Foundation

// The palette with the box empty (docs/macos/palette.md): what was gone to or run last, then a few suggested actions. Typing replaces both with the ranked list.

/// The rows the palette went to or ran last, most recent first, by row id, kept in the `Preference.paletteRecent` preference (one id a line) so they survive closing the app.
/// Only the ids are kept: a row is looked up in the list as it is now, so a session or terminal that is gone drops out instead of showing a dead row.
public struct PaletteHistory: Equatable {
    /// How many ids are kept; more than are shown, so dead rows do not push live ones out of the group.
    static let capacity = 20

    public private(set) var ids: [String]

    public init(ids: [String] = []) { self.ids = ids }

    public static func stored(in defaults: UserDefaults = .standard) -> PaletteHistory {
        PaletteHistory(ids: AppPreferences(defaults: defaults).value(Preference.paletteRecent).split(separator: "\n").map(String.init))
    }

    public func store(in defaults: UserDefaults = .standard) { AppPreferences(defaults: defaults).store(ids.joined(separator: "\n"), for: Preference.paletteRecent) }

    /// Puts the row first, once.
    public mutating func record(_ id: String) {
        ids = Array(([id] + ids.filter { $0 != id }).prefix(PaletteHistory.capacity))
    }
}

/// A titled run of rows of the empty box.
public struct PaletteGroup {
    public let title: String
    public let rows: [PaletteRow]
}

/// How many rows the first group shows at most.
let paletteRecentShown = 5

/// The suggested actions: New session and New terminal always, then the few that apply to the open session or terminal.
private func suggestedIds(_ selection: Selection) -> [String] {
    let open: [String] =
        switch selection {
        case .session: [ShortcutCommand.stopAgent, .focusBox, .copyAnswer].map { "session.\($0.rawValue)" }
        case .terminal: [PaletteTerminalAction.newTab, .splitRight, .rename].map { "terminal.\($0.rawValue)" }
        default: []
        }
    return ["create.newSession", "create.newTerminal"] + open
}

/// The groups of the empty box: Recent (the history looked up in the rows of the sources as they are now, up to `paletteRecentShown`), then Suggested without the rows
/// already in Recent. A group with no rows is absent, so with no history only the suggestions show.
public func paletteEmptyGroups(input: PaletteInput = PaletteInput(), history: PaletteHistory, sources: [PaletteSource] = paletteSources) -> [PaletteGroup] {
    let all = sources.sorted { $0.order < $1.order }.flatMap { $0.rows(input) }
    let byId = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let recent = Array(history.ids.compactMap { byId[$0] }.prefix(paletteRecentShown))
    let shown = Set(recent.map(\.id))
    let suggested = suggestedIds(input.selection).filter { shown.contains($0) == false }.compactMap { byId[$0] }
    return [
        PaletteGroup(title: Copy.paletteGroupRecent(bundle: input.bundle, locale: input.locale), rows: recent),
        PaletteGroup(title: Copy.paletteGroupSuggested(bundle: input.bundle, locale: input.locale), rows: suggested),
    ].filter { $0.rows.isEmpty == false }
}
