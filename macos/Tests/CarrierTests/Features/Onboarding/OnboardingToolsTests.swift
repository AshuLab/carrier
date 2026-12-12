import AppKit
import CarrierCore
import Foundation
import Testing

@testable import Carrier

/// Probes that answer what the test says, each when the test lets it.
private final class FakeProbes: OnboardingToolProbes {
    var starts = true
    var providersAnswer: Result<HostProviders, Error>
    var node = OnboardingProgramAnswer.found(OnboardingToolDetail(path: "/opt/homebrew/bin/node", version: "26.1.0"))
    var git = OnboardingProgramAnswer.found(OnboardingToolDetail(path: "/usr/bin/git", version: "2.50.1"))
    var gh = OnboardingProgramAnswer.found(OnboardingToolDetail(path: "/opt/homebrew/bin/gh", signedIn: true))
    var asked = 0
    /// While set, the providers request waits for it.
    var gate: AsyncStream<Void>.Continuation?
    private var waiting: AsyncStream<Void>?

    init(providers: HostProviders) { providersAnswer = .success(providers) }

    func hold() {
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        waiting = stream
        gate = continuation
    }

    func release() { gate?.yield(); gate?.finish(); gate = nil }

    func startServer() async -> Bool { starts }

    func providers() async throws -> HostProviders {
        asked += 1
        let hold = waiting
        waiting = nil
        if let hold { for await _ in hold { break } }
        return try providersAnswer.get()
    }

    func node() async -> OnboardingProgramAnswer { node }
    func git() async -> OnboardingProgramAnswer { git }
    func gh() async -> OnboardingProgramAnswer { gh }
}

/// The reply of `providers` as a host sends it, one account per `(harness, found, state, version)`.
private func hostReply(accounts: [(String, Bool, String, String?)]) throws -> HostProviders {
    let list = accounts.map { harness, found, state, version in
        "{\"name\":\"\(harness)\",\"harness\":\"\(harness)\",\"found\":\(found),\"state\":\"\(state)\"" + (found ? ",\"path\":\"/bin/\(harness)\"" : "") + (version.map { ",\"version\":\"\($0)\"" } ?? "") + "}"
    }
    return try JSONDecoder().decode(HostProviders.self, from: Data("{\"accounts\":[\(list.joined(separator: ","))],\"fileExists\":true,\"unadded\":[],\"servers\":[]}".utf8))
}

private func claudeReady() throws -> HostProviders { try hostReply(accounts: [("claude", true, "ready", "2.1.337")]) }

@MainActor private func status(_ tools: OnboardingTools, _ id: OnboardingToolID) -> OnboardingToolStatus { tools.rows.first { $0.id == id }!.status }

@MainActor @Test func theRowsAreCheckingUntilTheProbesAnswer() throws {
    let tools = OnboardingTools(probes: FakeProbes(providers: try claudeReady()), log: { _ in })
    #expect(tools.rows.map(\.id) == OnboardingToolID.allCases)
    #expect(tools.rows.allSatisfy { $0.status == .checking })
    #expect(tools.canStartSession == false)
    #expect(tools.agents.map(\.id) == [.claude, .codex, .agy])
    #expect(tools.programs.map(\.id) == [.node, .git, .gh])
}

@MainActor @Test func aLookAnswersEveryRowAndAllowsASessionWithGitAndOneAgent() async throws {
    let tools = OnboardingTools(probes: FakeProbes(providers: try claudeReady()), log: { _ in })
    await tools.refreshAndWait()
    #expect(status(tools, .claude) == .ready(OnboardingToolDetail(path: "/bin/claude", version: "2.1.337", signedIn: true)))
    #expect(status(tools, .codex) == .missing)
    #expect(status(tools, .git) == .ready(OnboardingToolDetail(path: "/usr/bin/git", version: "2.50.1")))
    #expect(status(tools, .gh) == .ready(OnboardingToolDetail(path: "/opt/homebrew/bin/gh", signedIn: true)))
    #expect(tools.canStartSession)
    #expect(tools.isChecking == false)
}

@MainActor @Test func theProgramsAnswerWhileTheServerIsStillAsked() async throws {
    let probes = FakeProbes(providers: try claudeReady())
    probes.hold()
    let tools = OnboardingTools(probes: probes, log: { _ in })
    tools.refresh()
    for _ in 0..<200 where status(tools, .git) == .checking { try await Task.sleep(for: .milliseconds(5)) }
    #expect(status(tools, .git) != .checking)
    #expect(status(tools, .claude) == .checking)
    #expect(tools.isChecking)
    probes.release()
    await tools.refreshAndWait()
    #expect(tools.canStartSession)
}

@MainActor @Test func aServerThatCannotStartIsSaidAndLoggedAndIsNotNotInstalled() async throws {
    let probes = FakeProbes(providers: try claudeReady())
    probes.starts = false
    var logged: [String] = []
    let tools = OnboardingTools(probes: probes, log: { logged.append($0) })
    await tools.refreshAndWait()
    #expect(tools.agents.allSatisfy { $0.status == .serverUnavailable })
    #expect(probes.asked == 0)
    #expect(logged.count == 1)
    #expect(status(tools, .git).isReadyForTest)
    #expect(tools.canStartSession == false)
}

@MainActor @Test func aServerThatRefusesTheRequestIsLoggedAndSaidTheSameWay() async throws {
    struct Refused: Error {}
    let probes = FakeProbes(providers: try claudeReady())
    probes.providersAnswer = .failure(Refused())
    var logged: [String] = []
    let tools = OnboardingTools(probes: probes, log: { logged.append($0) })
    await tools.refreshAndWait()
    #expect(tools.agents.allSatisfy { $0.status == .serverUnavailable })
    #expect(logged.count == 1)
}

@MainActor @Test func checkAgainTakesWhatChangedAndKeepsTheLastAnswerMeanwhile() async throws {
    let probes = FakeProbes(providers: try claudeReady())
    let tools = OnboardingTools(probes: probes, log: { _ in })
    await tools.refreshAndWait()
    #expect(tools.canStartSession)
    probes.git = .missing
    probes.providersAnswer = .success(try hostReply(accounts: [("claude", true, "signedOut", nil)]))
    probes.hold()
    tools.refresh()
    // the last answers stay while the new look runs
    #expect(status(tools, .claude).isReadyForTest)
    #expect(tools.isChecking)
    probes.release()
    await tools.refreshAndWait()
    #expect(status(tools, .claude) == .notSignedIn)
    #expect(status(tools, .git) == .missing)
    #expect(tools.canStartSession == false)
}

@MainActor @Test func aLookThatAnotherReplacedDoesNotOverwriteIt() async throws {
    let probes = FakeProbes(providers: try hostReply(accounts: [("claude", true, "signedOut", nil)]))
    let tools = OnboardingTools(probes: probes, log: { _ in })
    probes.hold()
    tools.refresh()
    for _ in 0..<200 where probes.asked == 0 { try await Task.sleep(for: .milliseconds(5)) }
    // the first look is waiting on the old answer; the person signed in and asked again
    probes.providersAnswer = .success(try claudeReady())
    tools.refresh()
    await tools.refreshAndWait()
    probes.release()
    for _ in 0..<20 { await Task.yield() }
    #expect(status(tools, .claude).isReadyForTest)
}

@MainActor @Test func comingToTheFrontLooksAgainAndStopEndsTheWatch() async throws {
    let probes = FakeProbes(providers: try claudeReady())
    let center = NotificationCenter()
    let tools = OnboardingTools(probes: probes, log: { _ in })
    tools.start(center: center)
    tools.start(center: center)
    await tools.refreshAndWait()
    let first = probes.asked
    probes.git = .missing
    center.post(name: NSApplication.didBecomeActiveNotification, object: nil)
    for _ in 0..<200 where status(tools, .git) != .missing { try await Task.sleep(for: .milliseconds(5)) }
    #expect(status(tools, .git) == .missing)
    #expect(probes.asked > first)
    tools.stop(center: center)
    let stopped = probes.asked
    center.post(name: NSApplication.didBecomeActiveNotification, object: nil)
    try await Task.sleep(for: .milliseconds(50))
    #expect(probes.asked == stopped)
}

private extension OnboardingToolStatus {
    var isReadyForTest: Bool { if case .ready = self { true } else { false } }
}
