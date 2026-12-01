import Darwin
import Foundation
import Testing
@testable import Carrier

// A shell the app spawns starts from the app's own environment, which Ghostty can add to and not take from: the variables of another Claude session
// are taken out of the app's environment before the first terminal starts. The rule itself is `ClaudeSessionEnvironmentTests`.

struct ClaudeSessionScrubTests {
    @Test func theVariablesOfAnotherClaudeSessionLeaveTheAppsEnvironmentAndOthersStay() {
        let session = "CLAUDE_CODE_SCRUB_TEST_\(UUID().uuidString.prefix(8))"
        let mine = "CARRIER_SCRUB_TEST_\(UUID().uuidString.prefix(8))"
        setenv(session, "x", 1)
        setenv(mine, "y", 1)
        defer {
            unsetenv(session)
            unsetenv(mine)
        }
        scrubClaudeSessionVariables(environment: ["CLAUDECODE": "1", session: "x", mine: "y"])
        #expect(getenv(session) == nil)
        #expect(getenv(mine) != nil)
    }

    @Test func nothingIsTakenOutWhenTheAppWasNotStartedFromAClaudeSession() {
        let setting = "CLAUDE_CODE_SCRUB_TEST_\(UUID().uuidString.prefix(8))"
        setenv(setting, "x", 1)
        defer { unsetenv(setting) }
        scrubClaudeSessionVariables(environment: [setting: "x"])
        #expect(getenv(setting) != nil)
    }
}
