import Foundation
import Testing
@testable import CarrierCore

private func stuck(_ kind: String?, status: PanelEpic.Status = .needsHuman) -> PanelEpic {
    var epic = PanelEpic(
        repo: "acme/web", issue: 12, status: status, stage: .ship, round: nil, maxReviews: 5, blockers: 0, stageSince: 0,
        lastActivityAt: nil, issueUrl: "https://github.com/acme/web/issues/12", prUrl: nil, lastError: nil, needsHumanReason: nil,
        slices: nil, executionId: nil
    )
    epic.needsHumanKind = kind
    return epic
}

private let failures = ["retries_exhausted", "timeout", "auth", "workspace", "pr_invalid"]
private let allKinds = ["review_limit", "agent_needs_human"] + failures

@Test func aStoppedEpicGetsACardWithTheReasonInWordsWhateverTheKind() {
    let titles = allKinds.map { resumeCard(stuck($0), canResume: true, bundle: english.bundle, locale: english.locale)?.title }
    #expect(titles == [
        "Review limit reached", "The agent needs you", "Retries exhausted", "Timed out", "Authentication failed", "Workspace problem",
        "Pull request invalid",
    ])
}

@Test func aTriageThatLeftItToAPersonIsOrangeAndSaysSoInTheAppsWords() {
    var epic = stuck("triage_human")
    epic.needsHumanReason = "triage left a decision for a person: answer its comment on the issue"
    epic.needsHumanCode = "epic.stop.triageHuman"
    epic.needsHumanParams = ["label": "solve:triage"]
    #expect(Attention(kind: "triage_human") == .input)
    let card = resumeCard(epic, canResume: true, bundle: english.bundle, locale: english.locale)
    #expect((card?.title, card?.attention) == ("The agent needs you", .input))
    #expect(resumeCard(epic, canResume: true, bundle: spanish.bundle, locale: spanish.locale)?.title == "El agente te necesita")
    #expect(epic.shownNeedsHumanReason(bundle: spanish.bundle, locale: spanish.locale) == "El triaje dejó una decisión para ti.")
}

// MARK: the request

private func connect(_ engine: FixtureEngine) throws -> ControlClient {
    let client = try #require(ControlClient.connect(path: engine.path))
    _ = try client.hello()
    return client
}

@Test func aBadRepositoryIsRefusedBeforeItIsSent() throws {
    let engine = FixtureEngine(capabilities: ["resumeEpic"])
    defer { engine.stop() }
    #expect(throws: ControlError.remote(.epicInvalid)) { try connect(engine).resumeEpic(repo: "a\"b/web", issue: 12) }
    #expect(throws: ControlError.remote(.epicInvalid)) { try connect(engine).resumeEpic(repo: "acme/web", issue: 0) }
    #expect(engine.commands.isEmpty)
}

@Test func theResultCoversAnAnsweredRequestAndTheWaysItFails() {
    let engine = FixtureEngine(capabilities: ["resumeEpic"], replies: ["resumeEpic": "null"])
    defer { engine.stop() }
    #expect(resumeEpic(socketPath: engine.path, repo: "acme/web", issue: 12) == .resumed)
    let refusing = FixtureEngine(capabilities: ["resumeEpic"], fail: ["resumeEpic"])
    defer { refusing.stop() }
    #expect(resumeEpic(socketPath: refusing.path, repo: "acme/web", issue: 12) == .refused(.words("internal error")))
    let old = FixtureEngine(capabilities: ["epic"])
    defer { old.stop() }
    #expect(resumeEpic(socketPath: old.path, repo: "acme/web", issue: 12) == .unsupported)
    #expect(resumeEpic(socketPath: "/tmp/carrier-no-such-socket", repo: "acme/web", issue: 12) == .stopped)
}

// MARK: the words of a refusal

@Test func eachRefusalHasItsOwnWords() {
    #expect(ResumeRefusal.allCases.map(\.rawValue) == ["epic.unknown", "resume.notStopped", "github.unavailable", "resume.didNotRestart", "resume.stopping"])
    // the engine's own words are not what the card reads: these differ from today's, and the code decides
    #expect(ResumeRefusal.allCases.map { resumeFailureWords(.refused(Refusal(code: $0.rawValue, text: "other words for \($0.rawValue)")), bundle: english.bundle, locale: english.locale) } == [
        "Fleet does not know this epic.",
        "This epic is not stopped, so there is nothing to resume.",
        "GitHub did not answer, so nothing was resumed. Try again.",
        "The label is back on the issue, but the epic did not start within thirty seconds. The next check will take it.",
        "Fleet is stopping, so nothing was sent. Send it again once it runs.",
    ])
}

// MARK: the fixture

@Test func theFixtureServerListsAndAnswersResumeEpic() throws {
    let fixtures = testPaths().fixtures.path
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    #expect(resumeEpic(socketPath: server.socketPath, repo: "acme/api", issue: 6) == .resumed)
}

@Test func theGoldenSnapshotHasAStoppedEpicOfEachKindAndOthersThatAreNotStopped() throws {
    let url = testPaths().fixtures.appendingPathComponent("snapshot.json")
    let epics = try decodeSnapshot(Data(contentsOf: url)).epics
    // usage_limit (an option ran out of credits), engine_error (the engine hit an unexpected error) and skill_missing (a skill the person named is not installed) are not kinds the app words: they are drawn by the generic card for kinds it does not know.
    #expect(Set(epics.filter { $0.status == .needsHuman }.compactMap(\.needsHumanKind)) == Set(allKinds + ["usage_limit", "engine_error", "skill_missing", "reviewers_failed", "lead_limit"]))
    #expect(epics.filter { $0.status == .running }.allSatisfy { resumeCard($0, canResume: true, bundle: english.bundle, locale: english.locale) == nil })
    #expect(epics.filter { $0.status == .needsHuman }.allSatisfy { resumeCard($0, canResume: true, bundle: english.bundle, locale: english.locale) != nil })
}

// MARK: a Resume in flight

private func snapshot(_ epics: [PanelEpic]) throws -> PanelSnapshot {
    let url = testPaths().fixtures.appendingPathComponent("snapshot.json")
    var snapshot = try decodeSnapshot(Data(contentsOf: url))
    snapshot.epics = epics
    return snapshot
}

@Test func aResumeInFlightSurvivesUntilTheSnapshotShowsTheEpicOutOfNeedsHuman() throws {
    let (store, ref) = (EpicStore(), EpicRef(repo: "acme/web", issue: 12))
    store.startResuming(ref)
    store.answeredResume(ref, refusal: nil) // the engine said the epic started: the snapshot may not have caught up
    store.settleResuming(try snapshot([stuck("timeout")]))
    #expect(store.resuming == [ref])
    store.settleResuming(try snapshot([stuck("timeout", status: .running)]))
    #expect(store.resuming.isEmpty)
}

@Test func aRefusalEndsTheResumeAndKeepsItsWordsWhileTheEpicStaysStopped() throws {
    let (store, ref) = (EpicStore(), EpicRef(repo: "acme/web", issue: 12))
    store.startResuming(ref)
    store.answeredResume(ref, refusal: "GitHub did not answer, so nothing was resumed. Try again.")
    #expect(store.resuming.isEmpty && store.resumeRefusals[ref] != nil)
    store.settleResuming(try snapshot([stuck("timeout")]))
    #expect(store.resumeRefusals[ref] != nil)
    store.startResuming(ref)
    #expect(store.resumeRefusals[ref] == nil)
    store.answeredResume(ref, refusal: "x")
    store.settleResuming(try snapshot([]))
    #expect(store.resumeRefusals.isEmpty)
}

@Test func anAnswerTravelsWithTheResumeOnlyToAnEngineThatTakesIt() throws {
    let engine = FixtureEngine(capabilities: ["resumeEpic", "resumeWithAnswer"], replies: ["resumeEpic": "null"])
    defer { engine.stop() }
    let answer = EpicAnswer(text: "a\nb", files: ["/h/pending/1/a.png"])
    #expect(resumeEpic(socketPath: engine.path, repo: "acme/web", issue: 12, answer: answer) == .resumed)
    let sent = try #require(engine.requests.last?["answer"] as? [String: Any])
    #expect(sent.keys.sorted() == ["files", "text"] && sent["text"] as? String == "a\nb" && sent["files"] as? [String] == ["/h/pending/1/a.png"])
    let old = FixtureEngine(capabilities: ["resumeEpic"], replies: ["resumeEpic": "null"])
    defer { old.stop() }
    #expect(resumeEpic(socketPath: old.path, repo: "acme/web", issue: 12, answer: answer) == .unsupported)
    #expect(old.commands.isEmpty)
}

@Test func anAnswerWithNoReplyIsNotTakenForOneThatFailed() {
    let leaving = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":3,\"pid\":1,\"capabilities\":[\"resumeEpic\",\"resumeWithAnswer\"]}\n")
        _ = connection.readLine()
    }
    defer { leaving.stop() }
    #expect(resumeEpic(socketPath: leaving.path, repo: "acme/web", issue: 12, answer: EpicAnswer(text: "x")) == .unanswered)
    #expect(resumeEpic(socketPath: "/tmp/no-such.sock", repo: "acme/web", issue: 12, answer: EpicAnswer(text: "x")) == .stopped)
}
