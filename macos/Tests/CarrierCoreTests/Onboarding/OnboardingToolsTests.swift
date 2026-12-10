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

private func status(_ rows: [OnboardingToolRow], _ id: OnboardingToolID) -> OnboardingToolStatus { rows.first { $0.id == id }!.status }

@Test func theSixRowsAreInTheOrderOfTheStep() {
    let rows = onboardingToolRows(OnboardingToolFacts())
    #expect(rows.map(\.id) == [.claude, .codex, .agy, .node, .git, .gh])
    #expect(rows.allSatisfy { $0.status == .checking })
    #expect(OnboardingToolID.allCases.filter(\.isAgent) == [.claude, .codex, .agy])
}

@Test func eachRowWearsTheIconTheSettingsGiveIt() {
    #expect(OnboardingToolID.claude.icon == .provider("claude"))
    #expect(OnboardingToolID.codex.icon == .provider("codex"))
    #expect(OnboardingToolID.agy.icon == .provider("antigravity"))
    #expect(OnboardingToolID.git.icon == .file(".gitignore"))
    #expect(OnboardingToolID.node.icon == .file("package.json"))
    #expect(OnboardingToolID.gh.icon == .text("gh"))
    for id in [OnboardingToolID.claude, .codex, .agy] {
        guard case .provider(let name) = id.icon else { Issue.record("not a provider mark"); continue }
        #expect(providerIconURL(name) != nil)
    }
    guard case .file(let path) = OnboardingToolID.git.icon, case .bundled = fileIcon(path) else { Issue.record("git has no bundled icon"); return }
}

@Test func agentsAreReadFromWhatTheServerSaysOfEachHarness() throws {
    let reply = try providersReply(accounts: [("claude", true, "ready", "2.1.337"), ("codex", true, "signedOut", "0.12"), ("agy", false, "missing", nil)])
    let rows = onboardingToolRows(OnboardingToolFacts(agents: .reply(reply)))
    #expect(status(rows, .claude) == .ready(OnboardingToolDetail(path: "/bin/claude", version: "2.1.337", signedIn: true)))
    #expect(status(rows, .codex) == .notSignedIn)
    #expect(status(rows, .agy) == .missing)
}

@Test func aCliWhoseLoginCouldNotBeReadIsReadyWithoutClaimingASignIn() throws {
    let reply = try providersReply(accounts: [("claude", true, "unknown", "2.1")], unadded: [("codex", "/opt/codex")])
    let rows = onboardingToolRows(OnboardingToolFacts(agents: .reply(reply)))
    #expect(status(rows, .claude) == .ready(OnboardingToolDetail(path: "/bin/claude", version: "2.1", signedIn: nil)))
    #expect(status(rows, .codex) == .ready(OnboardingToolDetail(path: "/opt/codex", version: nil, signedIn: nil)))
    // no account and no CLI found for it
    #expect(status(rows, .agy) == .missing)
}

@Test func aServerThatDoesNotAnswerIsNotAToolThatIsMissing() throws {
    let down = onboardingToolRows(OnboardingToolFacts(agents: .unavailable, git: .missing))
    #expect([OnboardingToolID.claude, .codex, .agy].allSatisfy { status(down, $0) == .serverUnavailable })
    #expect(status(down, .git) == .missing)
    // a providers.json that does not match leaves no accounts to read: the answer is missing, not the tools
    let broken = onboardingToolRows(OnboardingToolFacts(agents: .reply(try providersReply(problem: true))))
    #expect(status(broken, .claude) == .serverUnavailable)
}

@Test func nodeIsAProgramThatCanBeTooOld() {
    let old = onboardingToolRows(OnboardingToolFacts(node: .tooOld(version: "20.11.0")))
    #expect(status(old, .node) == .tooOld(version: "20.11.0"))
    #expect(old.first { $0.id == .node }?.isReady == false)
    #expect(status(onboardingToolRows(OnboardingToolFacts(node: .missing)), .node) == .missing)
    #expect(status(onboardingToolRows(OnboardingToolFacts(node: .found(OnboardingToolDetail(path: "/n/node", version: "22.0.0")))), .node) == .ready(OnboardingToolDetail(path: "/n/node", version: "22.0.0")))
}

@Test func theNodeAnswerComesFromWhatNodeVersionPrints() {
    #expect(onboardingNodeAnswer(path: "/n/node", output: "v22.0.0\n") == .found(OnboardingToolDetail(path: "/n/node", version: "22.0.0")))
    #expect(onboardingNodeAnswer(path: "/n/node", output: "v26.12.0") == .found(OnboardingToolDetail(path: "/n/node", version: "26.12.0")))
    #expect(onboardingNodeAnswer(path: "/n/node", output: "v21.9.0\n") == .tooOld(version: "21.9.0"))
    #expect(onboardingNodeAnswer(path: "/n/node", output: "v20.11.1") == .tooOld(version: "20.11.1"))
    // it ran and printed something else: it is there and nobody can tell which version
    #expect(onboardingNodeAnswer(path: "/n/node", output: "garbage") == .found(OnboardingToolDetail(path: "/n/node")))
    // it did not run
    #expect(onboardingNodeAnswer(path: "/n/node", output: nil) == .missing)
}

@Test func nodeHasItsDownloadPageAndItsHomebrewCommandWhileItIsNotReady() {
    #expect(onboardingToolLink(.node, .missing) == URL(string: "https://nodejs.org"))
    #expect(onboardingToolLink(.node, .tooOld(version: "20.1.0")) == URL(string: "https://nodejs.org"))
    #expect(onboardingToolLink(.node, .ready(OnboardingToolDetail())) == nil)
    #expect(onboardingToolLink(.node, .checking) == nil)
    #expect(onboardingToolLink(.git, .missing) == nil)
    #expect(onboardingToolCommand(.node, .missing) == "brew install node")
    #expect(onboardingToolCommand(.node, .tooOld(version: "20.1.0")) == "brew install node")
    #expect(onboardingToolCommand(.node, .ready(OnboardingToolDetail())) == nil)
}

@Test func programsAreAnsweredOneByOne() {
    let rows = onboardingToolRows(OnboardingToolFacts(agents: .checking, git: .found(OnboardingToolDetail(path: "/usr/bin/git", version: "2.50.1")), gh: .notSignedIn))
    #expect(status(rows, .git) == .ready(OnboardingToolDetail(path: "/usr/bin/git", version: "2.50.1")))
    #expect(status(rows, .gh) == .notSignedIn)
    #expect(status(rows, .claude) == .checking)
}

@Test func theCommandsAreTheFixedOnesOfTheDesign() {
    #expect(onboardingToolCommand(.claude, .missing) == "npm install -g @anthropic-ai/claude-code")
    #expect(onboardingToolCommand(.codex, .missing) == "npm install -g @openai/codex")
    #expect(onboardingToolCommand(.codex, .notSignedIn) == "codex login")
    #expect(onboardingToolCommand(.claude, .notSignedIn) == "claude auth login")
    #expect(onboardingToolCommand(.git, .missing) == "xcode-select --install")
    #expect(onboardingToolCommand(.gh, .missing) == "brew install gh && gh auth login")
    #expect(onboardingToolCommand(.gh, .notSignedIn) == "gh auth login")
    // Antigravity has none; a tool that is ready, being checked or behind a server that is down has nothing to run
    #expect(onboardingToolCommand(.agy, .missing) == nil)
    #expect(onboardingToolCommand(.agy, .notSignedIn) == nil)
    #expect(onboardingToolCommand(.git, .notSignedIn) == nil)
    for id in OnboardingToolID.allCases {
        #expect(onboardingToolCommand(id, .checking) == nil)
        #expect(onboardingToolCommand(id, .serverUnavailable) == nil)
        #expect(onboardingToolCommand(id, .ready(OnboardingToolDetail())) == nil)
    }
}

@Test func aSessionNeedsNodeGitAndOneAgent() throws {
    let ready = OnboardingToolDetail()
    func can(agents: OnboardingAgentsAnswer, git: OnboardingProgramAnswer, gh: OnboardingProgramAnswer = .missing, node: OnboardingProgramAnswer = .found(OnboardingToolDetail())) -> Bool {
        onboardingCanStartSession(onboardingToolRows(OnboardingToolFacts(agents: agents, node: node, git: git, gh: gh)))
    }
    let oneAgent = OnboardingAgentsAnswer.reply(try providersReply(accounts: [("claude", false, "missing", nil), ("codex", true, "ready", nil)]))
    let noAgent = OnboardingAgentsAnswer.reply(try providersReply(accounts: [("claude", true, "signedOut", nil)]))
    #expect(can(agents: oneAgent, git: .found(ready)))
    #expect(can(agents: oneAgent, git: .missing) == false)
    #expect(can(agents: oneAgent, git: .checking) == false)
    #expect(can(agents: noAgent, git: .found(ready)) == false)
    #expect(can(agents: .unavailable, git: .found(ready)) == false)
    #expect(can(agents: oneAgent, git: .found(ready), node: .missing) == false)
    #expect(can(agents: oneAgent, git: .found(ready), node: .tooOld(version: "20.1.0")) == false)
    // gh is optional
    #expect(can(agents: oneAgent, git: .found(ready), gh: .missing))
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

@Test func fullDiskAccessIsReadFromWhatOpeningTheProtectedFileCameTo() {
    #expect(fullDiskAccess(openErrno: nil) == .allowed)
    #expect(fullDiskAccess(openErrno: EPERM) == .notAllowed)
    #expect(fullDiskAccess(openErrno: EACCES) == .notAllowed)
    #expect(fullDiskAccess(openErrno: ENOENT) == .unknown)
    #expect(fullDiskAccess(openErrno: ENOTDIR) == .unknown)
    #expect(fullDiskAccess(openErrno: EIO) == .unknown)
}

@Test func theAgentPermissionsOpenTheirPaneOfSystemSettings() {
    #expect(AgentPermissionKind.screenRecording.settingsURL.absoluteString == "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    #expect(AgentPermissionKind.fullDiskAccess.settingsURL.absoluteString == "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
}
