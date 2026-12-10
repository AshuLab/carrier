import Foundation

// What step 3 of the first-run flow shows: the three agents (Claude Code, Codex, Antigravity) and the three programs (Node.js, git, `gh`), each with a state, the
// detail to show next to it and the command that fixes it. Everything here is pure: the machine's facts come in (`OnboardingToolFacts`) and rows come out,
// so what the step says is decided and tested here. No word of the person's language is in this file: the views say each state with `Copy`.

/// The six rows, in the order the step lists them. The raw value is the harness name the sessions service uses (`claude`, `codex`, `agy`), or the program's.
public enum OnboardingToolID: String, CaseIterable, Sendable {
    case claude, codex, agy, node, git, gh

    public var isAgent: Bool { self == .claude || self == .codex || self == .agy }

    /// What the row's icon is: the bundled mark of a provider (`ProviderMark`), the icon of a file (`fileIcon`) or the program's own name in a monospaced font.
    public enum Icon: Equatable, Sendable {
        case provider(String)
        /// The path to give `fileIcon`; git's and Node.js's are the ones of their own files.
        case file(String)
        case text(String)
    }

    public var icon: Icon {
        switch self {
        case .claude: .provider("claude")
        case .codex: .provider("codex")
        case .agy: .provider("antigravity")
        case .node: .file("package.json")
        case .git: .file(".gitignore")
        case .gh: .text("gh")
        }
    }
}

/// What a row is in.
public enum OnboardingToolStatus: Equatable, Sendable {
    /// Not answered yet.
    case checking
    case ready(OnboardingToolDetail)
    /// Found on the machine and not signed in.
    case notSignedIn
    /// Not found on the machine.
    case missing
    /// Found, and older than Carrier runs on (Node.js only); the version it printed.
    case tooOld(version: String)
    /// An agent whose state is the This Mac server's to say and the server did not answer (it could not be started, or it refused). This is not "not installed".
    case serverUnavailable
}

/// What a ready row can say next to its name, as data: the view puts the words around it (`/usr/bin/git · 2.50`, `0.12 · signed in`).
public struct OnboardingToolDetail: Equatable, Sendable {
    public var path: String?
    public var version: String?
    /// true: signed in; nil: the tool is there and nobody could tell (git has no sign-in, a login that could not be read).
    public var signedIn: Bool?

    public init(path: String? = nil, version: String? = nil, signedIn: Bool? = nil) {
        self.path = path
        self.version = version
        self.signedIn = signedIn
    }
}

public struct OnboardingToolRow: Equatable, Identifiable, Sendable {
    public let id: OnboardingToolID
    public let status: OnboardingToolStatus

    public init(id: OnboardingToolID, status: OnboardingToolStatus) {
        self.id = id
        self.status = status
    }

    /// The command to show, as the person would type it; nil when there is none for this tool in this status.
    public var command: String? { onboardingToolCommand(id, status) }
    public var isReady: Bool { if case .ready = status { true } else { false } }
}

/// The fixed commands, keyed by tool and status; nothing a probe returned is ever part of one.
public func onboardingToolCommand(_ tool: OnboardingToolID, _ status: OnboardingToolStatus) -> String? {
    switch (tool, status) {
    case (.claude, .missing): "npm install -g @anthropic-ai/claude-code"
    case (.claude, .notSignedIn): "claude auth login"
    case (.codex, .missing): "npm install -g @openai/codex"
    case (.codex, .notSignedIn): "codex login"
    case (.node, .missing), (.node, .tooOld): "brew install node"
    case (.git, .missing): "xcode-select --install"
    case (.gh, .missing): "brew install gh && gh auth login"
    case (.gh, .notSignedIn): "gh auth login"
    default: nil
    }
}

/// Where Node.js is downloaded: the primary way to install it, the command being the Homebrew one.
public let nodeDownloadURL = URL(string: "https://nodejs.org")!

/// The page that installs the tool of a row that needs one; nil for a tool that has none. Fixed, like the commands.
public func onboardingToolLink(_ tool: OnboardingToolID, _ status: OnboardingToolStatus) -> URL? {
    switch (tool, status) {
    case (.node, .missing), (.node, .tooOld): nodeDownloadURL
    default: nil
    }
}

/// What one program probe found.
public enum OnboardingProgramAnswer: Equatable, Sendable {
    case checking
    case missing
    case found(OnboardingToolDetail)
    /// It is there and older than Carrier runs on (Node.js); its version.
    case tooOld(version: String)
    /// It is there and its sign-in is known not to be (`gh auth status` failed).
    case notSignedIn
}

/// What the This Mac server answered about the agents.
public enum OnboardingAgentsAnswer: Equatable {
    case checking
    /// The server could not be started or did not answer.
    case unavailable
    case reply(HostProviders)
}

/// Everything the rows come from.
public struct OnboardingToolFacts: Equatable {
    public var agents: OnboardingAgentsAnswer
    public var node: OnboardingProgramAnswer
    public var git: OnboardingProgramAnswer
    public var gh: OnboardingProgramAnswer

    public init(
        agents: OnboardingAgentsAnswer = .checking, node: OnboardingProgramAnswer = .checking, git: OnboardingProgramAnswer = .checking, gh: OnboardingProgramAnswer = .checking
    ) {
        self.agents = agents
        self.node = node
        self.git = git
        self.gh = gh
    }
}

/// The six rows, in `OnboardingToolID.allCases` order.
public func onboardingToolRows(_ facts: OnboardingToolFacts) -> [OnboardingToolRow] {
    OnboardingToolID.allCases.map { id in
        switch id {
        case .claude, .codex, .agy: OnboardingToolRow(id: id, status: agentStatus(id, facts.agents))
        case .node: OnboardingToolRow(id: id, status: programStatus(facts.node))
        case .git: OnboardingToolRow(id: id, status: programStatus(facts.git))
        case .gh: OnboardingToolRow(id: id, status: programStatus(facts.gh))
        }
    }
}

private func programStatus(_ answer: OnboardingProgramAnswer) -> OnboardingToolStatus {
    switch answer {
    case .checking: .checking
    case .missing: .missing
    case .notSignedIn: .notSignedIn
    case .tooOld(let version): .tooOld(version: version)
    case .found(let detail): .ready(detail)
    }
}

/// An agent as the Providers page reads it (`providersPage`): the harness is ready when one of its accounts is, not signed in when one is signed out and none is ready, and missing when
/// no account found its CLI. A CLI that is there and whose login nobody could read, or that no account has yet, counts as ready with `signedIn` nil: it is not in the way of starting a session.
/// A `providers.json` that does not match leaves no accounts to read, so it is the server's answer that is missing, not the tool.
private func agentStatus(_ id: OnboardingToolID, _ answer: OnboardingAgentsAnswer) -> OnboardingToolStatus {
    switch answer {
    case .checking: return .checking
    case .unavailable: return .serverUnavailable
    case .reply(let reply):
        guard reply.problem == nil else { return .serverUnavailable }
        guard let tool = providersPage(reply).tools.first(where: { $0.id == id.rawValue }) else { return .missing }
        switch tool.status {
        case .missing: return .missing
        case .signedOut: return .notSignedIn
        case .ready: return .ready(OnboardingToolDetail(path: tool.path, version: tool.version, signedIn: true))
        case .unknown, .foundNotAdded: return .ready(OnboardingToolDetail(path: tool.path, version: tool.version, signedIn: nil))
        }
    }
}

/// A session can start with Node.js (new enough), git and at least one agent ready; `gh` is optional.
public func onboardingCanStartSession(_ rows: [OnboardingToolRow]) -> Bool {
    rows.first { $0.id == .node }?.isReady == true && rows.first { $0.id == .git }?.isReady == true && rows.contains { $0.id.isAgent && $0.isReady }
}
