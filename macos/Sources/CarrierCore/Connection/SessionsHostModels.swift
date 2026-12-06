import Foundation

/// What `deletePreview` says of one session: `worktree` is nil for a session in a base folder, else what deleting would discard from it.
public struct SessionDeletePreview: Decodable, Equatable {
    public let sessionId: String
    public let worktree: Worktree?

    /// `dirty` is the files with uncommitted changes, `unpushed` the commits on the branch that no other branch or remote branch holds.
    public struct Worktree: Decodable, Equatable {
        public let path: String
        public let branch: String
        public let dirty: Int
        public let unpushed: Int

        public init(path: String, branch: String, dirty: Int, unpushed: Int) {
            self.path = path
            self.branch = branch
            self.dirty = dirty
            self.unpushed = unpushed
        }
    }

    public init(sessionId: String, worktree: Worktree?) {
        self.sessionId = sessionId
        self.worktree = worktree
    }
}

/// The reply of `githubRepos`: one page of the repositories the person's `gh` login can read, whether the host has another, and (page 1
/// only) the login.
public struct GithubReposPage: Decodable, Equatable {
    public let repos: [AvailableRepo]
    public let hasMore: Bool
    public let login: String?

    public init(repos: [AvailableRepo], hasMore: Bool, login: String? = nil) {
        self.repos = repos
        self.hasMore = hasMore
        self.login = login
    }
}

/// A clone the person started from Settings, as the host lists it: running with git's latest progress line, or failed with its reason until it is dismissed.
/// One that finished is a project in `projects.json` and is no longer listed.
public struct ProjectClone: Decodable, Equatable, Identifiable, Sendable {
    /// `alreadyProject` is only the answer of `cloneProject` for a repository that is a project: `folder` is that project's and nothing was started.
    public enum State: String, Decodable, Sendable { case cloning, failed, alreadyProject }

    /// `owner/name`.
    public let repo: String
    /// Where it is being made.
    public let folder: String
    public let state: State
    /// Git's latest progress line ("Receiving objects: 45%"), once it has said one.
    public let progress: String?
    /// Why a failed clone failed, in the host's words.
    public let error: String?
    /// The text code and parameters of `error`; nil from a host that predates the codes.
    public let code: String?
    public let params: [String: TextParam]?

    public var id: String { repo.lowercased() }

    /// Why a failed clone failed in the person's language: the copy of its code, else the host's words; nil when there is none.
    public func shownError(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        error.map { shownText($0, code: code, params: params, bundle: bundle, locale: locale) }
    }

    public init(repo: String, folder: String, state: State, progress: String? = nil, error: String? = nil, code: String? = nil, params: [String: TextParam]? = nil) {
        self.repo = repo
        self.folder = folder
        self.state = state
        self.progress = progress
        self.error = error
        self.code = code
        self.params = params
    }
}

struct ProjectClonesReply: Decodable { let clones: [ProjectClone] }
struct NewProjectReply: Decodable { let folder: String }

/// What a person is told when the sessions service that is running is older than the app and has no projects requests: the app replaces an older host when
/// no session is working, so the way out is to finish the work and restart the host.
public let projectsNeedNewerHost = "The sessions service that is running is older than this app and cannot manage projects. Restart the sessions service (when no session is working) to use it."

/// The reply of `repoBranches`: the default branch of a repository that need not be on disk and its branches (the first hundred, as GitHub lists
/// them), and whether there are more, with whether the repository is private and its description when the host says (the sheet's result card).
public struct RepoBranches: Decodable, Equatable {
    public let defaultBranch: String
    public let branches: [String]
    public let hasMore: Bool
    public let isPrivate: Bool?
    public let about: String?

    public init(defaultBranch: String, branches: [String], hasMore: Bool = false, isPrivate: Bool? = nil, about: String? = nil) {
        self.defaultBranch = defaultBranch
        self.branches = branches
        self.hasMore = hasMore
        self.isPrivate = isPrivate
        self.about = about
    }

    private enum CodingKeys: String, CodingKey { case defaultBranch = "default", branches, hasMore, isPrivate = "private", about = "description" }
}

struct ProjectWorktreesReply: Decodable { let projects: [ProjectWorktreesOf] }

/// What `listProjectWorktrees` answers for one folder asked: its worktrees, or why that folder was refused (its code, words and parameters, as the single request refused with).
public struct ProjectWorktreesOf: Decodable, Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        case listed(ProjectWorktrees)
        case refused(Refusal)
    }

    public let folder: String
    public let outcome: Outcome

    public init(folder: String, outcome: Outcome) {
        self.folder = folder
        self.outcome = outcome
    }

    /// A folder refused by the host in the words of `error`: `code`, `text` and `params` of its entry.
    private struct Failure: Decodable {
        let code: String?
        let text: String
        let params: [String: TextParam]?
    }

    private enum CodingKeys: String, CodingKey { case folder, error }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        folder = try values.decode(String.self, forKey: .folder)
        if let failure = try values.decodeIfPresent(Failure.self, forKey: .error) {
            outcome = .refused(Refusal(code: failure.code, params: failure.params ?? [:], text: failure.text))
        } else {
            outcome = .listed(try ProjectWorktrees(from: decoder))
        }
    }
}

/// A project's icon image: a PNG or a JPEG, as the host keeps it (`setProjectIconImage`, `getProjectIconImage`).
public struct ProjectIconImage: Equatable, Sendable {
    public enum Mime: String, Decodable, Sendable { case png = "image/png", jpeg = "image/jpeg" }

    /// The most the host takes once decoded: its request frame holds a base64 image of this size beside a path.
    public static let maxBytes = 32 * 1024

    public let mime: Mime
    public let data: Data

    public init(mime: Mime, data: Data) {
        self.mime = mime
        self.data = data
    }
}

extension ProjectIconImage: Decodable {
    private enum CodingKeys: String, CodingKey { case mime, data }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        mime = try values.decode(Mime.self, forKey: .mime)
        guard let bytes = Data(base64Encoded: try values.decode(String.self, forKey: .data)) else {
            throw DecodingError.dataCorruptedError(forKey: .data, in: values, debugDescription: "not base64")
        }
        data = bytes
    }
}

struct ProjectIconImageReply: Decodable { let image: ProjectIconImage? }

/// What `deleteProjectFolder` answers: what blocks the delete (nothing was touched), or the folders it removed.
public enum ProjectFolderDeletion: Equatable, Sendable {
    /// Where the work is and what would be lost.
    public struct Blocker: Decodable, Equatable, Sendable {
        public enum Kind: String, Decodable, Sendable { case main, worktree }
        public enum Reason: String, Decodable, Sendable { case uncommitted, notPushed, sessionOpen }

        public let path: String
        public let kind: Kind
        public let reason: Reason

        public init(path: String, kind: Kind, reason: Reason) {
            self.path = path
            self.kind = kind
            self.reason = reason
        }
    }

    /// A worktree outside the project's folder that is not the sessions service's, left as it is.
    public struct Left: Decodable, Equatable, Sendable {
        public let path: String
        public let kind: ProjectWorktree.Kind

        public init(path: String, kind: ProjectWorktree.Kind) {
            self.path = path
            self.kind = kind
        }
    }

    case blocked([Blocker])
    /// `removedWorktrees` are the folders of the sessions' worktrees outside the project's folder, which went with it (their branches and sessions stay).
    case deleted(path: String, removedWorktrees: [String], leftWorktrees: [Left])
}

extension ProjectFolderDeletion: Decodable {
    private enum CodingKeys: String, CodingKey { case deleted, blockers, path, removedWorktrees, leftWorktrees }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if try values.decode(Bool.self, forKey: .deleted) {
            self = .deleted(
                path: try values.decode(String.self, forKey: .path), removedWorktrees: try values.decode([String].self, forKey: .removedWorktrees),
                leftWorktrees: try values.decode([Left].self, forKey: .leftWorktrees))
        } else {
            self = .blocked(try values.decode([Blocker].self, forKey: .blockers))
        }
    }
}

/// The reply of `listWatchedRepos`: the `owner/name` of each repository the host's engine watches (nil when the host has no engine config: Carrier is not set up on it), and whether that engine runs.
public struct WatchedRepos: Decodable, Equatable, Sendable {
    public let repos: [String]?
    public let engineRunning: Bool

    public init(repos: [String]?, engineRunning: Bool) {
        self.repos = repos
        self.engineRunning = engineRunning
    }
}

/// The reply of `watchProject`, `unwatchProject` and `setWatchedRepos`: the watched repositories as saved, and what the running engine did with the file.
public struct WatchedReposSaved: Decodable, Equatable, Sendable {
    private struct Saved: Decodable {
        struct Repo: Decodable { let name: String }
        let repos: [Repo]
    }

    public let repos: [String]
    /// What the engine answered, as a page shows it (`reloadWords`).
    public let outcome: ReloadOutcome

    private enum CodingKeys: String, CodingKey { case saved }

    public init(repos: [String], outcome: ReloadOutcome) {
        self.repos = repos
        self.outcome = outcome
    }

    public init(from decoder: Decoder) throws {
        repos = try decoder.container(keyedBy: CodingKeys.self).decode(Saved.self, forKey: .saved).repos.map(\.name)
        outcome = try EngineConfigReply(from: decoder).outcome
    }
}
