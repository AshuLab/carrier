import CoreGraphics
import Foundation
import Observation

/// The keys of a project's `defaults`.
public enum ProjectDefaultKey: String, Sendable {
    case agent, workIn, baseBranch
}

/// One project of the list.
public struct ProjectRow: Equatable, Identifiable, Sendable {
    /// The project's identity, as the file has it.
    public let path: String
    /// The name set on it, else the folder's.
    public let name: String
    /// The custom name stored in `projects.json`, nil when absent.
    public let customName: String?
    /// `owner/name` of its GitHub `origin`, when it has one.
    public let repo: String?
    public let pinned: Bool
    /// Left out of the sheet New session opens (it stays in the sidebar and in this list).
    public let hidden: Bool
    /// `notFound` when its folder is gone.
    public let status: ProjectStatus
    /// How it came to be: `cloned` and `created` are what Carrier made, `added` a folder the person brought (docs/adr/0040).
    public let origin: String
    public let tags: [String]
    public let iconColor: ProjectColor?
    public let iconMark: AppIcon?
    public let iconImage: String?
    /// Actions run in a new worktree or after a clone, from `projects.json`.
    public let actions: [ProjectAction]
    /// Whether its folder is a git repository, read each time with the list and never stored; a project that is not one has no worktrees, base branch or Carrier switch.
    public let isGit: Bool
    /// What a new session here starts with, over Settings > Sessions.
    public let defaults: ProjectDefaults
    /// Set on a row that stands for a clone the host is running or that failed: it is not a project yet and cannot be opened.
    public let clone: ProjectClone?
    /// When a session last worked in it, from `projectsWithLastActive`; derived from the sessions, never stored in the file. nil when none did.
    public var lastActive: Date?
    /// Whether one of its worktrees holds work that is not pushed (`hasUnpushedWork`), from `projectsWithUnpushed`; never stored.
    public var unpushed = false
    /// What the project takes on disk as the host last measured it, from `projectsWithDisk`; never stored. nil when it has not been measured.
    public var diskBytes: Int?

    public init(
        path: String,
        name: String,
        customName: String? = nil,
        repo: String?,
        pinned: Bool = false,
        hidden: Bool = false,
        status: ProjectStatus = .ready,
        origin: String = "added",
        tags: [String] = [],
        iconColor: ProjectColor? = nil,
        iconMark: AppIcon? = nil,
        iconImage: String? = nil,
        actions: [ProjectAction] = [],
        isGit: Bool = true,
        defaults: ProjectDefaults = ProjectDefaults(),
        clone: ProjectClone? = nil,
        lastActive: Date? = nil
    ) {
        self.path = path
        self.name = name
        self.customName = customName
        self.repo = repo
        self.pinned = pinned
        self.hidden = hidden
        self.status = status
        self.origin = origin
        self.tags = tags
        self.iconColor = iconColor
        self.iconMark = iconMark
        self.iconImage = iconImage
        self.actions = actions
        self.isGit = isGit
        self.defaults = defaults
        self.clone = clone
        self.lastActive = lastActive
    }

    /// The list's row for a clone started from Settings: named as the repository, at the folder it is made in.
    public init(clone: ProjectClone) {
        self.init(path: clone.folder, name: clone.repo.split(separator: "/").last.map(String.init) ?? clone.repo, repo: clone.repo, clone: clone)
    }

    /// Whether a click on the row opens the project's page: not while it is cloning or after its clone failed.
    public var isOpenable: Bool { clone == nil }

    public var id: String { path }
    /// The folder's own name (what the Name field falls back to when emptied).
    public var folderName: String { projectFolderName(path) }
    /// What the row says under the name: the repository, else where the folder is.
    public func line(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch clone?.state {
        case .cloning: clone?.progress ?? Copy.projectsCloning(bundle: bundle, locale: locale)
        case .failed: clone?.shownError(bundle: bundle, locale: locale) ?? Copy.projectsCloneFailed(bundle: bundle, locale: locale)
        case .alreadyProject, nil: repo ?? path
        }
    }

    /// What the list's last line says of the row: when a session last worked in it ("Last active 2h", or "Never") unless `knowsActivity` is false (the sessions are the app's, so
    /// they say nothing of a host that is not the one in use), then what it takes on disk ("Size 118 MB"; nothing while the host has not measured it).
    public func meta(now: Date, knowsActivity: Bool = true, format: TimeFormat = .stored(), bundle: Bundle? = nil, locale: Locale = .current) -> String {
        var parts: [String] = []
        if knowsActivity {
            let when = lastActive.map { timeText($0, now: now, format: format, bundle: bundle) } ?? Copy.projectsNever(bundle: bundle, locale: locale)
            parts.append(Copy.projectsMetaLastActive(when: when, bundle: bundle, locale: locale))
        }
        if let diskBytes { parts.append(Copy.projectsMetaSize(size: formatDiskSize(diskBytes), bundle: bundle, locale: locale)) }
        return parts.joined(separator: " · ")
    }
    /// What its tile's colour is made from, so it matches the project's sessions.
    public var colorKey: String { projectColorKey(path) }
    /// What the project's tile draws: its chosen colour and mark, else initials on a colour made from the name.
    public var tile: ProjectTile { projectTile(name: name, colorKey: colorKey, color: iconColor, mark: iconMark, image: iconImage.map { ProjectIconImageRef(path: path, name: $0) }) }
}

/// What a project's page has, which depends on its folder (docs/specs/projects.md, Scope 21): only a folder that is there and is a git repository has the Worktrees and disk group, Work in
/// and Base branch; any other offers only the base folder to work in. A folder that is gone is another notice.
public struct ProjectPage: Equatable, Sendable {
    /// The folder is there and is a git repository.
    public let git: Bool
    /// What the Work in choice offers.
    public let workIn: [WorkIn]

    public init(for row: ProjectRow) {
        git = row.status == .ready && row.isGit
        workIn = git ? WorkIn.allCases : [.baseFolder]
    }
}

/// What the page's New session here can do: it starts on the project's own host, so it waits only for that host to answer and for the folder to be there.
public enum ProjectNewSession: Equatable, Sendable {
    case ready
    /// The project's host does not answer.
    case hostDown
    /// The project's folder is not there.
    case folderGone

    public init(row: ProjectRow, hostDown: Bool) {
        if hostDown {
            self = .hostDown
        } else if row.status != .ready {
            self = .folderGone
        } else {
            self = .ready
        }
    }

    public var isEnabled: Bool { self == .ready }
}

/// Whether a project's page can change the project. Each host owns its `projects.json` (docs/adr/server/0080): the page of a project of another host shows it and writes nothing, and says where to change it.
/// The page still starts a session there and still lists and browses it.
public enum ProjectPageWrites: Equatable, Sendable {
    case allowed
    /// The project is on another host, named as the person knows it.
    case readOnly(host: String)

    public init(hostIsHere: Bool, hostName: String) { self = hostIsHere ? .allowed : .readOnly(host: hostName) }

    public var canChange: Bool { self == .allowed }

    /// Why nothing on the page changes it; nil when it can be changed.
    public func reason(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        if case .readOnly(let host) = self { Copy.projectsReadOnlyOnHost(host: host, bundle: bundle, locale: locale) } else { nil }
    }
}

extension SettingsPlace {
    /// What follows a project's folder in the path of its place: the id of the host it is on (none: This Mac), then `actions` for its Actions screen or `refs:<category>` for the screen of its worktrees and branches.
    private static let actionsStep = "actions"
    private static let refsStep = "refs:"

    /// A project's screen, or one of its screens: its folder, then the host it is on when it is not This Mac.
    public static func project(_ folder: String, host: String? = nil, actions: Bool = false, refs: RefCategory? = nil) -> SettingsPlace {
        SettingsPlace(.projects, path: [folder] + (host.map { [$0] } ?? []) + (actions ? [actionsStep] : []) + (refs.map { [refsStep + $0.rawValue] } ?? []))
    }

    /// The folder of the project this place shows, nil on the list.
    public var projectFolder: String? { page == .projects ? path.first : nil }
    /// The id of the host the project is on; nil for This Mac.
    public var projectHost: String? { path.dropFirst().first { $0 != Self.actionsStep && $0.hasPrefix(Self.refsStep) == false } }
    public var showsProjectActions: Bool { path.dropFirst().contains(Self.actionsStep) }
    public var projectRefs: RefCategory? { path.dropFirst().compactMap { $0.hasPrefix(Self.refsStep) ? RefCategory(rawValue: String($0.dropFirst(Self.refsStep.count))) : nil }.first }
}
