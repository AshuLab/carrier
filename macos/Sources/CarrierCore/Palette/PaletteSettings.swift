import Foundation

/// A project of the Projects list of one host with the sessions it has, as the palette lists it.
public struct PaletteProject: Equatable, Sendable {
    /// The id of the host the project is on (`ServerChoice.id`): a session started here starts there.
    public let host: String
    /// The host's name, said after the folder when the palette lists the projects of several hosts; nil when it lists one's.
    public let hostName: String?
    public let path: String
    public let name: String
    public let sessions: Int
    /// When a session last worked in it; nil when none did.
    public let lastActive: Date?
    /// What a new session here starts with.
    public let defaults: ProjectDefaults
    /// Left out of the sheet New session opens.
    public let hidden: Bool
    /// Whether its folder is a git repository: a project that is not one has no worktree.
    public let isGit: Bool

    public init(
        host: String = ServerChoice.thisMacID, hostName: String? = nil, path: String, name: String, sessions: Int, lastActive: Date? = nil, defaults: ProjectDefaults = ProjectDefaults(),
        hidden: Bool = false, isGit: Bool = true
    ) {
        self.host = host
        self.hostName = hostName
        self.path = path
        self.name = name
        self.sessions = sessions
        self.lastActive = lastActive
        self.defaults = defaults
        self.hidden = hidden
        self.isGit = isGit
    }

    /// A project of `host` with the count of the `sessions` of that host whose base folder is its folder, written any way (as `projectsWithLastActive` compares them).
    /// An archived session is not counted: the sidebar does not list it under the project.
    public init(_ row: ProjectRow, host: String = ServerChoice.thisMacID, hostName: String? = nil, sessions: [SessionRow]) {
        let folder = normalizedFolder(row.path)
        let here = sessions.filter { $0.host == host && normalizedFolder($0.base) == folder }
        self.init(
            host: host, hostName: hostName, path: row.path, name: row.name, sessions: here.filter { $0.archived == false }.count, lastActive: here.map(\.updatedAt).max(), defaults: row.defaults, hidden: row.hidden,
            isGit: row.isGit)
    }
}

/// Go to a page of Settings, and to a project's page of Settings > Projects; ⌘↵ on a project goes to the first message of a new session there, unless the project is
/// hidden from the new session picker. The pages are the entries of the Settings index that are pages (the same titles).
let settingsSource = PaletteSource(order: 50) { input in
    let pages = SettingsPage.allCases.map { page in
        PaletteRow(id: "settings.\(page.rawValue)", icon: page.icon, title: page.title(bundle: input.bundle, locale: input.locale), run: { $0.showSettings(page, nil) })
    }
    let projects = input.projects.map { project in
        let folder = (project.path as NSString).abbreviatingWithTildeInPath
        return PaletteRow(
            id: "project.\(project.host)|\(project.path)", icon: .folder, title: project.name,
            subtitle: ([project.hostName, folder, Copy.sessionsCount(count: project.sessions, bundle: input.bundle, locale: input.locale)].compactMap { $0 }).joined(separator: " · "),
            create: project.hidden ? nil : newSessionMessageStep(project, input),
            run: { $0.showSettings(nil, .project(project.path, host: project.host == ServerChoice.thisMacID ? nil : project.host)) })
    }
    return pages + projects
}
