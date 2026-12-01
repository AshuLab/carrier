import Foundation
import Testing

@testable import CarrierCore

// The environment a shell is spawned with: the variables of another Claude session are not carried.
struct ClaudeSessionEnvironmentTests {
    @Test func aShellDoesNotCarryTheVariablesOfAnotherClaudeSession() {
        let inSession = [
            "CLAUDECODE": "1", "CLAUDE_CODE_SESSION_ID": "abc", "CLAUDE_CODE_ENTRYPOINT": "cli", "CLAUDE_PID": "9", "CLAUDE_CONFIG_DIR": "/work",
            "PATH": "/usr/bin", "HOME": "/Users/x", "CLAUDIA": "no",
        ]
        #expect(ClaudeSessionEnvironment.variables(in: inSession) == ["CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SESSION_ID", "CLAUDE_PID"])
        #expect(ClaudeSessionEnvironment.stripped(inSession) == ["CLAUDE_CONFIG_DIR": "/work", "PATH": "/usr/bin", "HOME": "/Users/x", "CLAUDIA": "no"])
    }

    @Test func theirOwnSettingsAreLeftWhenTheAppWasNotStartedFromAClaudeSession() {
        let own = ["CLAUDE_CODE_USE_BEDROCK": "1", "CLAUDE_CONFIG_DIR": "/work", "PATH": "/usr/bin"]
        #expect(ClaudeSessionEnvironment.variables(in: own).isEmpty)
        #expect(ClaudeSessionEnvironment.stripped(own) == own)
    }
}
