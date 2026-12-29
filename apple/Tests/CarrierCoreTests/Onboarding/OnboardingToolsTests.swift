import Foundation
import Testing

@testable import CarrierCore

/// The reply of `providers` as a host sends it: one account per harness `(harness, found, state, version)`, and the harnesses found that no account has.
func providersReply(accounts: [(String, Bool, String, String?)] = [], unadded: [(String, String)] = [], problem: Bool = false) throws -> HostProviders {
    let account = accounts.map { harness, found, state, version in
        "{\"name\":\"\(harness)\",\"harness\":\"\(harness)\",\"found\":\(found),\"state\":\"\(state)\"" + (found ? ",\"path\":\"/bin/\(harness)\"" : "") + (version.map { ",\"version\":\"\($0)\"" } ?? "") + "}"
    }
    let extra = unadded.map { "{\"harness\":\"\($0.0)\",\"path\":\"\($0.1)\"}" }
    let wrong = problem ? ",\"problem\":{\"path\":\"claude\",\"message\":\"bad\"}" : ""
    let json = "{\"accounts\":[\(account.joined(separator: ","))],\"fileExists\":true,\"unadded\":[\(extra.joined(separator: ","))],\"servers\":[]\(wrong)}"
    return try JSONDecoder().decode(HostProviders.self, from: Data(json.utf8))
}

@Test func theProgramsWearTheirIconAndSayWhatTheProbeFound() {
    #expect(OnboardingToolID.gh.icon == .text("gh"))
    guard case .file(let path) = OnboardingToolID.git.icon, case .bundled = fileIcon(path) else { Issue.record("git has no bundled icon"); return }
    let detail = OnboardingToolDetail(path: "/usr/bin/git", version: "2.50.1")
    #expect(onboardingToolRow(.git, .found(detail)) == OnboardingToolRow(id: .git, status: .ready(detail)))
    #expect(onboardingToolRow(.gh, .notSignedIn).status == .notSignedIn)
    #expect(onboardingToolRow(.git, .checking).status == .checking)
}

@Test func theCommandsAreTheFixedOnesOfTheDesign() {
    #expect(onboardingToolCommand(.git, .missing) == "xcode-select --install")
    #expect(onboardingToolCommand(.gh, .missing) == "brew install gh && gh auth login")
    #expect(onboardingToolCommand(.gh, .notSignedIn) == "gh auth login")
    #expect(onboardingToolCommand(.git, .notSignedIn) == nil)
    for id in OnboardingToolID.allCases {
        #expect(onboardingToolCommand(id, .checking) == nil)
        #expect(onboardingToolCommand(id, .ready(OnboardingToolDetail())) == nil)
    }
}

@Test func theGitVersionIsTheNumberAfterTheWords() {
    #expect(parseGitVersion("git version 2.50.1 (Apple Git-155)\n") == "2.50.1")
    #expect(parseGitVersion("git version 2.43.0") == "2.43.0")
    #expect(parseGitVersion("git version 2.50.1.windows.1\n") == "2.50.1.windows.1")
    #expect(parseGitVersion("xcode-select: note: No developer tools were found, requesting install.") == nil)
    #expect(parseGitVersion("git version") == nil)
    #expect(parseGitVersion("") == nil)
}

@Test func ghIsSignedInWhenItsStatusEndsWellAndSignedOutWhenItDoesNot() {
    #expect(ghSignedIn(status: 0, timedOut: false, output: "github.com\n  ✓ Logged in") == true)
    #expect(ghSignedIn(status: 1, timedOut: false, output: "You are not logged into any GitHub hosts.") == false)
    #expect(ghSignedIn(status: 1, timedOut: false, output: "") == false)
    // it never got to ask GitHub: nobody can tell
    #expect(ghSignedIn(status: 15, timedOut: true, output: "") == nil)
    #expect(ghSignedIn(status: 1, timedOut: false, output: "error connecting to api.github.com") == nil)
}

@Test func anExecutableIsFoundInTheFirstDirectoryThatHasIt() {
    let has: Set<String> = ["/opt/homebrew/bin/gh", "/usr/bin/gh", "/usr/bin/git"]
    #expect(findExecutable("gh", path: "/usr/local/bin::/opt/homebrew/bin:/usr/bin", isExecutable: has.contains) == "/opt/homebrew/bin/gh")
    #expect(findExecutable("git", path: "/opt/homebrew/bin:/usr/bin", isExecutable: has.contains) == "/usr/bin/git")
    #expect(findExecutable("codex", path: "/usr/bin", isExecutable: has.contains) == nil)
    #expect(findExecutable("git", path: "", isExecutable: has.contains) == nil)
}

@Test func theAgentPermissionsOpenTheirPaneOfSystemSettings() {
    #expect(AgentPermissionKind.screenRecording.settingsURL.absoluteString == "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    #expect(AgentPermissionKind.fullDiskAccess.settingsURL.absoluteString == "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
}
