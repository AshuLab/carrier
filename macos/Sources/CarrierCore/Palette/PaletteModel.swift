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
    /// Runs a Carrier control or an App action as its menu bar item does.
    public let app: (PaletteAppAction) -> Void
    /// Where "Switch light and dark theme" writes, and whether the Mac shows dark now (what "System" flips from).
    public let preferences: AppPreferences
    public let systemIsDark: Bool
    /// Opens a new standalone terminal, in the group when it has an id.
    public let newTerminal: (UUID?) -> Void
    /// Opens the draft of a new session with the folder chosen on the host it is on (the folder, then the host's id), nothing created.
    public let startNewSession: (String, String) -> Void
    /// Starts a session in a folder of a host with a first message (the folder, the host's id, the message), through the palette's own draft.
    public let startSession: (String, String, String) async -> PaletteStart

    public init(
        shell: WindowShell, showSettings: @escaping (SettingsPage?, SettingsPlace?) -> Void, perform: ((ShortcutAction) -> Void)? = nil,
        terminal: @escaping (PaletteTerminalAction) -> Void = { _ in }, app: @escaping (PaletteAppAction) -> Void = { _ in },
        preferences: AppPreferences = AppPreferences(), systemIsDark: Bool = false, newTerminal: @escaping (UUID?) -> Void = { _ in },
        startNewSession: @escaping (String, String) -> Void = { _, _ in }, startSession: @escaping (String, String, String) async -> PaletteStart = { _, _, _ in .refused("") }
    ) {
        self.shell = shell
        self.showSettings = showSettings
        self.perform = perform ?? { shell.perform($0) }
        self.terminal = terminal
        self.app = app
        self.preferences = preferences
        self.systemIsDark = systemIsDark
        self.newTerminal = newTerminal
        self.startNewSession = startNewSession
        self.startSession = startSession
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
    /// What the row says after its title, never searched: a project's folder and sessions.
    public let subtitle: String?
    /// The line under the title; nil for a row of one line.
    public let detail: String?
    /// What kind of thing it is, as a word at the right ("Session"); nil when the row does not say.
    public let kind: String?
    /// What else a word of the box may match besides the title (a session's project, a terminal's folder); it is not drawn.
    public let keywords: [String]
    public let run: (PaletteContext) -> Void
    /// A step the row opens instead of running (the palette stays open); nil when picking it runs `run`.
    public let step: PaletteStep?
    /// The list → opens inside the palette while Return still runs the row (Sessions and Terminal); nil on any other row.
    public let browse: PaletteStep?
    /// The step ⌘↵ opens while Return still runs the row (a project: the first message of a new session there); nil on any other row.
    public let create: PaletteStep?
    /// The header the row sits under in a browse list; nil on a row that has none.
    public let group: String?

    public init(
        id: String, icon: AppIcon, title: String, key: String? = nil, subtitle: String? = nil, detail: String? = nil, kind: String? = nil,
        keywords: [String] = [], step: PaletteStep? = nil, browse: PaletteStep? = nil, create: PaletteStep? = nil, group: String? = nil, run: @escaping (PaletteContext) -> Void = { _ in }
    ) {
        self.id = id
        self.icon = icon
        self.title = title
        self.key = key
        self.subtitle = subtitle
        self.detail = detail
        self.kind = kind
        self.keywords = keywords
        self.run = run
        self.step = step
        self.browse = browse
        self.create = create
        self.group = group
    }
}

/// What a source reads to make its rows: the table has the keys the person has set, and the words are in the language of `bundle` and `locale`.
public struct PaletteInput {
    public let table: ShortcutTable
    public let bundle: Bundle?
    public let locale: Locale
    /// What is open in the window: the actions on a session or a terminal are listed only while one is.
    public let selection: Selection
    /// The projects of the Projects list, for the source of Settings pages and projects.
    public var projects: [PaletteProject] = []
    /// What the engine is doing, for the Carrier controls.
    public var carrier = PaletteCarrier.stopped
    /// What a new session starts with where the project says nothing: what the project's own host says (its `sessions.json`), by host id; a host not listed has the built-in defaults.
    public var sessionDefaults: [String: SessionsDefaults] = [:]
    /// The sessions the sidebar lists and the sections of its Terminal list, as the window holds them now.
    public let sessions: [SessionRow]
    public let terminals: [TerminalSidebarSection]
    /// The hosts the sessions come from, This Mac first: with more than one, a session of another host says its host and is found by its name.
    public var hosts: [HostLabel] = []
    /// The terminal group a terminal was last opened in from the palette, listed first and tagged when it still exists.
    public var lastTerminalGroup: UUID?

    /// The name of the host a session row says after its project: a remote host's, and only while there is more than one host.
    func hostName(of session: SessionRow) -> String? {
        guard hosts.count > 1, session.host != ServerChoice.thisMacID else { return nil }
        return hosts.first { $0.id == session.host }?.name
    }

    /// What else a word may match of a session: its project and, with more than one host, its host's name.
    func keywords(of session: SessionRow) -> [String] {
        [session.workspace] + (hosts.count > 1 ? hosts.filter { $0.id == session.host }.map(\.name) : [])
    }

    public init(
        table: ShortcutTable = ShortcutTable(), bundle: Bundle? = nil, locale: Locale = .current, selection: Selection = .newSession,
        sessions: [SessionRow] = [], terminals: [TerminalSidebarSection] = []
    ) {
        self.table = table
        self.bundle = bundle
        self.locale = locale
        self.selection = selection
        self.sessions = sessions
        self.terminals = terminals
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
    paletteNarrow(sources.sorted { $0.order < $1.order }.flatMap { $0.rows(input) }, query)
}

/// `rows` narrowed by what is typed, as `paletteRows` does: the same list when nothing is, else the rows every word matches, best first.
public func paletteNarrow(_ rows: [PaletteRow], _ query: String) -> [PaletteRow] {
    guard query.contains(where: { $0.isWhitespace == false }) else { return rows }
    return rows.enumerated().compactMap { index, row in paletteScore(query: query, in: [row.title] + row.keywords).map { (score: $0, index: index, row: row) } }
        .sorted { ($1.score, $0.index) < ($0.score, $1.index) }.map(\.row)
}
