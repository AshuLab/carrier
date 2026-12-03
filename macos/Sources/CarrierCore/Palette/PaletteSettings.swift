import Foundation

/// A project of the Projects list with the sessions it has, as the palette lists it.
public struct PaletteProject: Equatable, Sendable {
    public let path: String
    public let name: String
    public let sessions: Int

    public init(path: String, name: String, sessions: Int) {
        self.path = path
        self.name = name
        self.sessions = sessions
    }

    /// A project with the count of the `sessions` whose base folder is its folder, written any way (as `projectsWithLastActive` compares them).
    /// An archived session is not counted: the sidebar does not list it under the project.
    public init(_ row: ProjectRow, sessions: [SessionRow]) {
        let folder = normalizedFolder(row.path)
        self.init(path: row.path, name: row.name, sessions: sessions.filter { $0.archived == false && normalizedFolder($0.base) == folder }.count)
    }
}

/// Go to a page of Settings, and to a project's page of Settings > Projects. The pages are the entries of the Settings index that are pages (the same titles).
let settingsSource = PaletteSource(order: 50) { input in
    let pages = SettingsPage.allCases.map { page in
        PaletteRow(id: "settings.\(page.rawValue)", icon: page.icon, title: page.title(bundle: input.bundle, locale: input.locale), run: { $0.showSettings(page, nil) })
    }
    let projects = input.projects.map { project in
        let folder = (project.path as NSString).abbreviatingWithTildeInPath
        return PaletteRow(
            id: "project.\(project.path)", icon: .folder, title: project.name,
            subtitle: "\(folder) · \(Copy.sessionsCount(count: project.sessions, bundle: input.bundle, locale: input.locale))",
            run: { $0.showSettings(nil, SettingsPlace(.projects, path: [project.path])) })
    }
    return pages + projects
}
