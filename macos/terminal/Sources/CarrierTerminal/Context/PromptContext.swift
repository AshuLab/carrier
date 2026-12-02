/// What the context chips show, read in the background. A nil value hides its chip.
public struct PromptContext: Equatable, Sendable {
    /// "v26.12.0".
    public var nodeVersion: String?
    /// nil outside a git repository.
    public var git: GitStatus?

    public init(nodeVersion: String? = nil, git: GitStatus? = nil) {
        self.nodeVersion = nodeVersion
        self.git = git
    }
}

/// What the sources read from: where the shell is and what it told us about itself.
struct ContextInput: Equatable, Sendable {
    var directory: String?
    /// From `TerminalEngine.shellVariables`: PATH and friends, as the shell has them.
    var shellVariables: [String: String]
    /// Bumped after every command, so state a command may change (git) is read again in the same folder.
    var commandCount: Int
}
