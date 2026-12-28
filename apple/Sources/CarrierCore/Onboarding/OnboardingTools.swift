import Foundation

// The two programs Carrier uses, `git` and `gh`, as Settings > Server shows them (and the first run, when `git` is missing): each with a state, the detail to show next to it and
// the command that fixes it. Everything here is pure: what the probes found comes in and rows come out. The words are in `OnboardingToolWords.swift`; the agents are `OnboardingAgents`.

public enum OnboardingToolID: String, CaseIterable, Sendable {
    case git, gh

    /// What the row's icon is: the icon of a file (`fileIcon`) or the program's own name in a monospaced font.
    public enum Icon: Equatable, Sendable {
        /// The path to give `fileIcon`; git's is the one of its own file.
        case file(String)
        case text(String)
    }

    public var icon: Icon { self == .git ? .file(".gitignore") : .text("gh") }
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
    case (.git, .missing): "xcode-select --install"
    case (.gh, .missing): "brew install gh && gh auth login"
    case (.gh, .notSignedIn): "gh auth login"
    default: nil
    }
}

/// What one program probe found.
public enum OnboardingProgramAnswer: Equatable, Sendable {
    case checking
    case missing
    case found(OnboardingToolDetail)
    /// It is there and its sign-in is known not to be (`gh auth status` failed).
    case notSignedIn
}

public func onboardingToolRow(_ id: OnboardingToolID, _ answer: OnboardingProgramAnswer) -> OnboardingToolRow {
    let status: OnboardingToolStatus = switch answer {
    case .checking: .checking
    case .missing: .missing
    case .notSignedIn: .notSignedIn
    case .found(let detail): .ready(detail)
    }
    return OnboardingToolRow(id: id, status: status)
}
