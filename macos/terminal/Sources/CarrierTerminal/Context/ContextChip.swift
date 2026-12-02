/// One piece of context the input panel can show above the command line.
/// `TerminalConfiguration.Input.chips` lists which ones show and in what order.
/// Adding one: a case here, its value in `PromptContext` (and a `ContextSource` that reads it, if it is not already
/// known), its look in `ContextChipsView`, and its row in docs/context.md.
public enum ContextChip: String, CaseIterable, Codable, Sendable {
    /// `node --version`, run with the shell's own PATH (nvm and friends pick it per folder).
    case nodeVersion
    /// The shell's folder: the hook's token-checked PWD report (OSC 7 from this machine without hooks).
    case directory
    /// The git branch, or the short commit when detached.
    case gitBranch
    /// How many files git sees as changed or untracked.
    case gitChanges
    /// The time, in the system's short format, updated every minute.
    case time

    /// Warp's set and order.
    public static let defaultOrder: [ContextChip] = [.nodeVersion, .directory, .gitBranch, .gitChanges, .time]
}
