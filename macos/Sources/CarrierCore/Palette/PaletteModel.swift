import Foundation

// The command palette's logic (docs/macos/palette.md): the rows it lists and how a box narrows them. The view only draws it.
// The rows come from independent sources, one per group of rows, each in a file of its own: the model merges them, so a new group is a new source and
// nothing in the others changes (`PaletteSources.swift` lists them, one line each).

/// What a row asks of the window when it is picked.
public struct PaletteContext {
    public let shell: WindowShell
    /// Opens the Settings window on a page, and on a place of it.
    public let showSettings: (SettingsPage?, SettingsPlace?) -> Void
    /// Runs a shortcut as the menu does, with the sessions it reads; the shell alone has none.
    public let perform: (ShortcutAction) -> Void
    /// Runs an action of the Terminal menu on the pane that has the keyboard.
    public let terminal: (PaletteTerminalAction) -> Void

    public init(
        shell: WindowShell, showSettings: @escaping (SettingsPage?, SettingsPlace?) -> Void, perform: ((ShortcutAction) -> Void)? = nil,
        terminal: @escaping (PaletteTerminalAction) -> Void = { _ in }
    ) {
        self.shell = shell
        self.showSettings = showSettings
        self.perform = perform ?? { shell.perform($0) }
        self.terminal = terminal
    }
}

/// A place to go to or an action to run, as one line of the list.
public struct PaletteRow: Identifiable {
    /// The same in every language, so a row is known by it and never by its title.
    public let id: String
    public let icon: AppIcon
    public let title: String
    /// The keys the row has today, as the menus write them; nil when it has none.
    public let key: String?
    public let run: (PaletteContext) -> Void

    public init(id: String, icon: AppIcon, title: String, key: String? = nil, run: @escaping (PaletteContext) -> Void) {
        self.id = id
        self.icon = icon
        self.title = title
        self.key = key
        self.run = run
    }
}

/// What a source reads to make its rows: the table has the keys the person has set, and the words are in the language of `bundle` and `locale`.
public struct PaletteInput {
    public let table: ShortcutTable
    public let bundle: Bundle?
    public let locale: Locale
    /// What is open in the window: the actions on a session or a terminal are listed only while one is.
    public let selection: Selection

    public init(table: ShortcutTable = ShortcutTable(), bundle: Bundle? = nil, locale: Locale = .current, selection: Selection = .home) {
        self.table = table
        self.bundle = bundle
        self.locale = locale
        self.selection = selection
    }
}

/// One group of rows. `order` puts the group in the list (lower first), so the list does not depend on where a source is written.
public struct PaletteSource {
    public let order: Int
    public let rows: (PaletteInput) -> [PaletteRow]

    public init(order: Int, rows: @escaping (PaletteInput) -> [PaletteRow]) {
        self.order = order
        self.rows = rows
    }
}

/// The rows to list for what is typed: every row of every source in the order of the groups when the box is empty, and with words in it the rows
/// every word matches, best first (the order of the list where two are as good).
public func paletteRows(_ query: String, input: PaletteInput = PaletteInput(), sources: [PaletteSource] = paletteSources) -> [PaletteRow] {
    let rows = sources.sorted { $0.order < $1.order }.flatMap { $0.rows(input) }
    guard query.contains(where: { $0.isWhitespace == false }) else { return rows }
    return rows.enumerated().compactMap { index, row in paletteScore(query: query, in: row.title).map { (score: $0, index: index, row: row) } }
        .sorted { ($1.score, $0.index) < ($0.score, $1.index) }.map(\.row)
}
