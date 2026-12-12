import Foundation

// What the app asks the host it is connected to instead of reading its own disk (docs/specs/sessions-service.md, `hostInfo`, `listProjects`, `listDirectory`):
// where the host is, the projects it keeps and the folders inside a folder. All read-only; the host answers from its own machine, local or remote.

/// The reply of `hostInfo`: where the host is. `home` is what `~` means on the host, `projectsFolder` where clones and new projects go by default.
public struct HostInfo: Decodable, Equatable, Sendable {
    public let home: String
    public let projectsFolder: String
    public let carrierFolder: String
    public let hostname: String
    /// The id of the host's server (`GET /info`'s `serverId`); nil while `carrier server` never ran there. Two hosts that say the same one are one server.
    public let serverId: String?

    public init(home: String, projectsFolder: String, carrierFolder: String, hostname: String = "", serverId: String? = nil) {
        self.home = home
        self.projectsFolder = projectsFolder
        self.carrierFolder = carrierFolder
        self.hostname = hostname
        self.serverId = serverId
    }
}

/// One folder inside a listed folder.
public struct DirectoryEntry: Decodable, Equatable, Identifiable, Sendable {
    public let name: String
    public let path: String
    /// It has a `.git`.
    public let git: Bool
    /// Its name starts with a dot.
    public let hidden: Bool
    public var id: String { path }

    public init(name: String, path: String, git: Bool = false, hidden: Bool = false) {
        self.name = name
        self.path = path
        self.git = git
        self.hidden = hidden
    }
}

/// The reply of `listDirectory`: the folder as the host resolved it, its parent (nil at the root) and the folders in it, sorted, at most the host's limit.
public struct DirectoryListing: Decodable, Equatable, Sendable {
    public let path: String
    public let parent: String?
    public let truncated: Bool
    public let entries: [DirectoryEntry]

    public init(path: String, parent: String?, truncated: Bool = false, entries: [DirectoryEntry]) {
        self.path = path
        self.parent = parent
        self.truncated = truncated
        self.entries = entries
    }
}

/// One entry of `projects.json` as `listProjects` answers it: the entry whole (a key the app has no property for is still there), and what the host read from the folder at
/// that request: whether it is there, whether it is a git repository and the `owner/name` of its GitHub `origin`.
public struct HostProject: Decodable, Equatable, @unchecked Sendable {
    public let entry: ProjectEntry
    /// False when the folder is not there.
    public let found: Bool
    public let isGit: Bool
    public let repo: String?

    public init(entry: ProjectEntry, found: Bool = true, isGit: Bool = true, repo: String? = nil) {
        self.entry = entry
        self.found = found
        self.isGit = isGit
        self.repo = repo
    }

    public init(from decoder: Decoder) throws {
        guard var json = try JSONObjectValue(from: decoder).value as? [String: Any] else { throw ControlError.badLine }
        found = (json.removeValue(forKey: "status") as? String) != "notFound"
        isGit = json.removeValue(forKey: "isGit") as? Bool ?? false
        repo = json.removeValue(forKey: "repo") as? String
        entry = ProjectEntry(json: json)
    }
}

struct ProjectsListReply: Decodable, Sendable {
    /// The revision of the list (docs/adr/server/0081): a digest of content.
    let rev: String
    let projects: [HostProject]
}

/// The projects a host listed, with the revision it gave them (docs/adr/server/0081): a client that holds it has nothing to read when the host says it changed.
public struct ProjectsRead: Equatable, Sendable {
    public let projects: [HostProject]
    public let rev: String

    public init(projects: [HostProject], rev: String) {
        self.projects = projects
        self.rev = rev
    }
}

/// Any JSON value as Foundation reads it, for an object whose keys the app keeps whole.
struct JSONObjectValue: Decodable {
    let value: Any

    init(from decoder: Decoder) throws {
        let single = try decoder.singleValueContainer()
        if single.decodeNil() {
            value = NSNull()
        } else if let flag = try? single.decode(Bool.self) {
            value = flag
        } else if let number = try? single.decode(Int.self) {
            value = number
        } else if let number = try? single.decode(Double.self) {
            value = number
        } else if let text = try? single.decode(String.self) {
            value = text
        } else if let list = try? single.decode([JSONObjectValue].self) {
            value = list.map(\.value)
        } else {
            value = try single.decode([String: JSONObjectValue].self).mapValues(\.value)
        }
    }
}
