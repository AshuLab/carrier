import Foundation

/// The variables a Claude Code puts in the environment of what it starts. A Claude started with them is never registered nor listed, so a shell the app spawns
/// must not carry them when the app itself was started from a Claude session.
public enum ClaudeSessionEnvironment {
    /// Those of `environment` that belong to another Claude session: none unless `CLAUDECODE` or a session id is there, since otherwise a `CLAUDE_*` is the person's own
    /// setting. `CLAUDE_CONFIG_DIR` is a setting and stays.
    public static func variables(in environment: [String: String]) -> [String] {
        guard environment["CLAUDECODE"] != nil || environment["CLAUDE_CODE_SESSION_ID"] != nil else { return [] }
        return environment.keys.filter { ($0 == "CLAUDECODE" || $0.hasPrefix("CLAUDE_")) && $0 != "CLAUDE_CONFIG_DIR" }.sorted()
    }

    public static func stripped(_ environment: [String: String]) -> [String: String] {
        environment.filter { variables(in: environment).contains($0.key) == false }
    }
}
