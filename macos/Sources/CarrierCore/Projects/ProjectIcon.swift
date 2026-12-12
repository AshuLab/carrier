import Foundation

/// The letters of a project's icon, always capitals: the first letters of its first three words (`fury-invest-returns` is FIR), or the
/// first two letters of a one-word name (`carrier` is CA). Three letters tell apart projects that share their first two words. A name
/// with a parent folder in front (`dev/carrier`) is the last part.
public func projectInitials(_ name: String) -> String {
    let last = name.split(separator: "/").last.map(String.init) ?? name
    let words = last.split(whereSeparator: { "-_ .".contains($0) })
    guard let first = words.first else { return "?" }
    let letters = words.count > 1 ? words.prefix(3).compactMap { $0.first }.map(String.init).joined() : String(first.prefix(2))
    return letters.uppercased()
}

/// What a project's colour is made from: the last part of its folder or of `owner/name`, in lower case, so the folder of a session and
/// the repository of an epic that are the same project have the same colour.
public func projectColorKey(_ pathOrRepo: String) -> String {
    (pathOrRepo.split(separator: "/").last.map(String.init) ?? pathOrRepo).lowercased()
}

/// The eight colours a project's icon can wear in `projects.json` (`icon.color`), kept by name so the app draws them for light and dark.
public enum ProjectColor: String, CaseIterable, Sendable {
    case red, orange, yellow, green, teal, blue, purple, pink

    /// The color's name in the app's language, the words a provider's color has too.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let name: Copy.ProvidersColorName = switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .teal: .teal
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        }
        return Copy.providersColorName(which: name, bundle: bundle, locale: locale)
    }
}

/// The twenty-four marks a project's icon can wear in `projects.json` (`icon.mark`): existing icons of the app, stored by `AppIcon.rawValue`.
public let projectIconMarks: [AppIcon] = [
    .code, .terminal, .cube, .book, .home, .bolt, .brain, .star,
    .server, .cpu, .harddrive, .cloud, .world, .package, .tool, .flag,
    .robot, .sparkles, .gitBranch, .bell, .chartBar, .shieldCheck, .message, .user,
]

/// A mark's name in the app's language. A mark the picker does not offer, written in `projects.json` by hand, shows by its own name.
public func projectMarkTitle(_ mark: AppIcon, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch mark {
    case .code: Copy.choiceProjectMarkCode(bundle: bundle, locale: locale)
    case .terminal: Copy.choiceProjectMarkTerminal(bundle: bundle, locale: locale)
    case .cube: Copy.choiceProjectMarkCube(bundle: bundle, locale: locale)
    case .book: Copy.choiceProjectMarkBook(bundle: bundle, locale: locale)
    case .home: Copy.choiceProjectMarkHome(bundle: bundle, locale: locale)
    case .bolt: Copy.choiceProjectMarkBolt(bundle: bundle, locale: locale)
    case .brain: Copy.choiceProjectMarkBrain(bundle: bundle, locale: locale)
    case .star: Copy.choiceProjectMarkStar(bundle: bundle, locale: locale)
    case .server: Copy.choiceProjectMarkServer(bundle: bundle, locale: locale)
    case .cpu: Copy.choiceProjectMarkCpu(bundle: bundle, locale: locale)
    case .harddrive: Copy.choiceProjectMarkDrive(bundle: bundle, locale: locale)
    case .cloud: Copy.choiceProjectMarkCloud(bundle: bundle, locale: locale)
    case .world: Copy.choiceProjectMarkWorld(bundle: bundle, locale: locale)
    case .package: Copy.choiceProjectMarkPackage(bundle: bundle, locale: locale)
    case .tool: Copy.choiceProjectMarkTool(bundle: bundle, locale: locale)
    case .flag: Copy.choiceProjectMarkFlag(bundle: bundle, locale: locale)
    case .robot: Copy.choiceProjectMarkRobot(bundle: bundle, locale: locale)
    case .sparkles: Copy.choiceProjectMarkSparkles(bundle: bundle, locale: locale)
    case .gitBranch: Copy.choiceProjectMarkBranch(bundle: bundle, locale: locale)
    case .bell: Copy.choiceProjectMarkBell(bundle: bundle, locale: locale)
    case .chartBar: Copy.choiceProjectMarkChart(bundle: bundle, locale: locale)
    case .shieldCheck: Copy.choiceProjectMarkShield(bundle: bundle, locale: locale)
    case .message: Copy.choiceProjectMarkMessage(bundle: bundle, locale: locale)
    case .user: Copy.choiceProjectMarkUser(bundle: bundle, locale: locale)
    default: capitalizingFirst(mark.rawValue)
    }
}

/// What gives a project's tile its colour: a chosen colour from `projects.json`, else an index into the app's hashed palette.
public enum ProjectTileColor: Equatable, Sendable {
    case named(ProjectColor)
    case hashed(Int)
}

/// What sits inside a project's tile: a chosen mark (`AppIcon`) or the project's initials.
public enum ProjectTileContent: Equatable, Sendable {
    case initials(String)
    case mark(AppIcon)
}

/// What a project's tile draws: its colour, its mark or initials, and the picture its host keeps for it.
public struct ProjectTile: Equatable, Sendable {
    public let name: String
    public let color: ProjectTileColor
    public let content: ProjectTileContent
    public let image: ProjectIconImageRef?

    public init(name: String, color: ProjectTileColor, content: ProjectTileContent, image: ProjectIconImageRef? = nil) {
        self.name = name
        self.color = color
        self.content = content
        self.image = image
    }
}

/// The tile for a project given its display name, its hashed colour key, and whatever `icon` fields were set.
public func projectTile(
    name: String,
    colorKey: String,
    color: ProjectColor? = nil,
    mark: AppIcon? = nil,
    image: ProjectIconImageRef? = nil,
    paletteCount: Int = 24
) -> ProjectTile {
    ProjectTile(
        name: name,
        color: color.map(ProjectTileColor.named) ?? .hashed(projectColorIndex(colorKey, count: paletteCount)),
        content: mark.map(ProjectTileContent.mark) ?? .initials(projectInitials(name)),
        image: image
    )
}

/// What a project looks like wherever it shows: its tile and the title of its group.
public struct ProjectIdentity: Equatable, Sendable {
    public let tile: ProjectTile
    public let title: String
}

/// The identity of the folder `path` among `projects`: the project's name and its chosen colour, mark or image when it is one, else the folder's own
/// name and a colour made from it, which is what a folder that is not a project, and a project with nothing set, have always had.
public func projectIdentity(path: String, in projects: [ProjectRow]) -> ProjectIdentity {
    if let project = projects.first(where: { isSameFolder($0.path, path) }) { return ProjectIdentity(tile: project.tile, title: project.name) }
    let name = projectFolderName(path)
    return ProjectIdentity(tile: projectTile(name: name, colorKey: projectColorKey(path)), title: name)
}

/// The identity of the project whose `origin` is the GitHub repository `repo` (`owner/name`, case aside); nil when no project is, and the epic draws as before.
public func projectIdentity(repo: String, in projects: [ProjectRow]) -> ProjectIdentity? {
    projects.first { $0.repo?.caseInsensitiveCompare(repo) == .orderedSame }.map { ProjectIdentity(tile: $0.tile, title: $0.name) }
}

/// The tile of the project whose folder is `path`, else `fallback`: the tile the caller drew before projects, so what is not a project draws as it did.
public func projectTile(path: String, in projects: [ProjectRow], fallback: ProjectTile) -> ProjectTile {
    projects.first(where: { isSameFolder($0.path, path) })?.tile ?? fallback
}

/// The tile of the project whose `origin` is the GitHub repository `repo`, else `fallback`.
public func projectTile(repo: String, in projects: [ProjectRow], fallback: ProjectTile) -> ProjectTile {
    projectIdentity(repo: repo, in: projects)?.tile ?? fallback
}

/// Which of `count` colours a project has: the same one in every launch and for every session of it (`hashValue` is not, it changes
/// at each launch). FNV-1a over the project's folder.
public func projectColorIndex(_ folder: String, count: Int) -> Int {
    guard count > 0 else { return 0 }
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in folder.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
    return Int(hash % UInt64(count))
}
