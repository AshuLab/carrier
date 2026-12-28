import Foundation
import Testing
@testable import CarrierCore

// Which runs are one agent's session, the cuts between the builder's and what its header says.

private func run(
    _ id: String, _ stage: String, round: Int? = nil, slot: String? = nil, status: String = "finished", account: String? = "work", at: Int, until: Int? = nil,
    outcome: String? = nil, failure: String? = nil, conversation: String? = nil, setAside: Bool = false
) -> SessionsReply.Session {
    var session = SessionsReply.Session(
        executionId: id, stage: stage, role: stage == "review" ? "reviewer" : "author", reviewer: slot, round: round,
        agent: PanelSnapshot.Agent(harness: "claude", model: "m", provider: account), status: status, startedAt: at, finishedAt: status == "running" ? nil : until ?? at + 10,
        // as the engine sends it: none while it runs
        resume: status == "running" ? nil : conversation.map { ResumeDescriptor(harness: "claude", sessionId: $0, cwd: "/w") }
    )
    session.setAside = setAside ? true : nil
    session.result = outcome.map { SessionResult(outcome: $0, summary: "s", verification: nil, reason: nil) }
    session.failure = failure.map { SessionFailure(kind: $0, detail: "") }
    return session
}

private func epic(_ status: String = "running") -> EpicSubject {
    let json = """
    {"repo":"acme/web","issue":1,"title":"t","status":"\(status)","stage":"fix","round":2,"maxReviews":5,"blockers":0,"stageSince":0,"lastActivityAt":0,\
    "issueUrl":"https://github.com/acme/web/issues/1","slices":null,"executionId":null,"labels":[],"queuedAt":0,"startedAt":0}
    """
    return .active(try! JSONDecoder().decode(PanelEpic.self, from: Data(json.utf8)))
}

/// Oldest first; the engine sends them the other way round.
private func open(_ id: String, _ history: [SessionsReply.Session], _ subject: EpicSubject = epic(), off: Bool = false, now: Int = 1000) -> AgentSession? {
    agentSession(id, subject, sessions: SessionsReply(sessions: history.reversed()), reply: nil, off: off, now: now, bundle: english.bundle, locale: english.locale)
}

private let history = [
    run("ship", "ship", at: 0, outcome: "completed"),
    run("r1", "review", round: 1, slot: "reviewer", at: 20, outcome: "changes_requested"),
    run("s1", "review", round: 1, slot: "security", at: 20, outcome: "completed"),
    run("fix1", "fix", round: 1, at: 40, outcome: "completed"),
    run("r2", "review", round: 2, slot: "reviewer", at: 60, outcome: "needs_human"),
    run("r2b", "review", round: 2, slot: "reviewer", at: 80, outcome: "changes_requested"),
    run("fix2", "fix", round: 2, status: "running", at: 100),
]

@Test func theBuilderKeepsOneSessionWithACutForEachReview() throws {
    let builder = try #require(open("fix1", history))
    #expect(builder.title == "Builder")
    #expect(builder.runs.map(\.id) == ["ship", "fix1", "fix2"])
    #expect(builder.runs.map(\.cut) == [nil, "Review 1 · changes requested", "Review 2 · changes requested"])
    #expect(builder == open("ship", history))
}

@Test func aReviewerHasOneSessionForEachReviewAndAnAnswerKeepsIt() throws {
    #expect(try #require(open("r1", history)).runs.map(\.id) == ["r1"])
    let second = try #require(open("r2", history))
    #expect(second.runs.map(\.id) == ["r2", "r2b"])
    #expect(second.title == "Reviewer · review 2")
    #expect(second.runs.allSatisfy { $0.cut == nil })
    #expect(try #require(open("s1", history)).runs.map(\.id) == ["s1"])
}

@Test func aRestartedBuildOpensNewReviews() throws {
    let restarted = [run("ship", "ship", at: 0), run("old", "review", round: 1, at: 20), run("again", "ship", at: 40), run("new", "review", round: 1, at: 60)]
    #expect(try #require(open("new", restarted)).runs.map(\.id) == ["new"])
    #expect(try #require(open("again", restarted)).runs.map(\.id) == ["ship", "again"])
}

@Test func aSecondAttemptAndAnotherAccountAreToldApart() throws {
    let attempts = [run("a", "ship", status: "failed", at: 0, failure: "timeout"), run("b", "ship", at: 20), run("c", "fix", round: 1, account: "home", at: 40)]
    let first = try #require(open("a", attempts))
    #expect(first.runs.map(\.id) == ["a"] && first.runs[0].failure == "timeout" && first.state == .failed && first.agent.attempt == nil)
    let second = try #require(open("b", attempts))
    #expect(second.runs.map(\.id) == ["b"] && second.agent.attempt == "2nd attempt")
    let other = try #require(open("c", attempts))
    #expect(other.runs.map(\.id) == ["c"] && other.agent.account == "home" && other.agent.attempt == nil)
}

@Test func theTimerOfARunningSessionCountsTheTimeWorkedOnly() throws {
    let builder = try #require(open("ship", history))
    #expect(builder.state == .running && builder.durationMs == 20 && builder.startedAt == 80)
    // a run the engine left as running in a stopped epic does not work
    let stopped = try #require(open("ship", history, epic("needs_human")))
    #expect(stopped.state == .stopped && stopped.startedAt == 0)
}

@Test func theHeaderHasTheStateOfEverySession() throws {
    #expect(try #require(open("ship", history)).header.state == .running)
    let review = try #require(open("r1", history))
    #expect(review.header.stateWords(now: 0, bundle: english.bundle, locale: english.locale) == "Finished · \(formatCallDuration(10))")
}

@Test func aRetryGoesOnInTheSameConversation() throws {
    let interrupted = run("a", "ship", status: "interrupted", at: 0, conversation: "one")
    #expect(try #require(open("a", [interrupted, run("b", "ship", status: "running", at: 20)])).runs.map(\.id) == ["a", "b"])
    #expect(try #require(open("a", [interrupted, run("b", "ship", at: 20, conversation: "one")])).runs.map(\.id) == ["a", "b"])
    let failed = run("a", "review", round: 1, status: "failed", at: 0, failure: "api_error", conversation: "one")
    #expect(try #require(open("a", [failed, run("b", "review", round: 1, status: "running", at: 20)])).runs.map(\.id) == ["a", "b"])
    #expect(try #require(open("a", [failed, run("b", "review", round: 1, at: 20, conversation: "one")])).runs.map(\.id) == ["a", "b"])
    // the conversation was lost, so the retry is a new one
    let lost = run("a", "ship", status: "failed", at: 0, failure: "session_lost", conversation: "one")
    #expect(try #require(open("b", [lost, run("b", "ship", status: "running", at: 20)])).runs.map(\.id) == ["b"])
    #expect(try #require(open("b", [lost, run("b", "ship", at: 20, conversation: "two")])).runs.map(\.id) == ["b"])
}

@Test func aReviewLaunchedAgainIsAnotherSession() throws {
    let aside = run("a", "review", round: 1, at: 0, outcome: "completed", conversation: "one", setAside: true)
    #expect(try #require(open("b", [aside, run("b", "review", round: 1, status: "running", at: 20)])).runs.map(\.id) == ["b"])
    let done = run("a", "review", round: 1, at: 0, outcome: "changes_requested", conversation: "one")
    #expect(try #require(open("b", [done, run("b", "review", round: 1, status: "running", at: 20)])).runs.map(\.id) == ["b"])
    #expect(try #require(open("b", [done, run("b", "review", round: 1, at: 20, conversation: "two")])).runs.map(\.id) == ["b"])
    let cut = run("a", "review", round: 1, status: "interrupted", at: 0, conversation: "one")
    #expect(try #require(open("b", [cut, run("b", "review", round: 1, at: 20, conversation: "two")])).runs.map(\.id) == ["b"])
    // a resume after a timeout starts the review anew
    let slow = run("a", "review", round: 1, status: "timed_out", at: 0, failure: "timeout", conversation: "one")
    #expect(try #require(open("b", [slow, run("b", "review", round: 1, status: "running", at: 20)])).runs.map(\.id) == ["b"])
}

@Test func theFixRunThatFollowsAReviewShowsWhatItLeftOnce() throws {
    let runs = [
        run("ship", "ship", at: 0), run("r1", "review", round: 1, at: 20, outcome: "changes_requested"),
        run("fix", "fix", round: 1, status: "interrupted", at: 40, conversation: "one"), run("again", "fix", round: 1, at: 60, conversation: "one"),
    ]
    #expect(try #require(open("fix", runs)).runs.map(\.answers) == [false, true, false])
    // after a restart the reply's review 1 is the new one
    let restarted = runs + [run("ship2", "ship", at: 80), run("new", "review", round: 1, at: 100), run("fix2", "fix", round: 1, at: 120)]
    #expect(try #require(open("fix2", restarted.filter { $0.executionId != "again" })).runs.filter(\.answers).map(\.id) == ["fix2"])
}

@Test func aStoppedFleetCutsTheRunItWasIn() throws {
    let cut = try #require(open("ship", history, off: true))
    #expect(cut.cut && cut.state == .stopped && cut.header.durationMs == 20)
    #expect(try #require(open("a", [run("a", "ship", status: "interrupted", at: 0)], off: true)).cut)
    #expect(try #require(open("r1", history, off: true)).cut == false)
    let sessions = SessionsReply(sessions: [run("a", "ship", status: "running", at: 0)])
    var empty = Transcript()
    empty.apply(EventsReply(events: [], next: 0, running: true, structured: true))
    let section = sessionList(sessions, transcripts: ["a": empty], off: true, bundle: english.bundle, locale: english.locale).sections[0]
    #expect(section.state == .stopped && section.body == .loading)
}

@Test func nothingOpensUntilTheSessionsAnswered() {
    #expect(agentSession("ship", epic(), sessions: nil, reply: nil, now: 0) == nil)
    #expect(open("gone", history) == nil)
}

@Test func theCutSaysWhatTheReviewLeft() throws {
    struct File: Decodable {
        struct State: Decodable {
            let name: String
            let active: PanelEpic?
            let sessions: [SessionsReply.Session]?
            let reply: EpicReply?
        }
        let epics: [State]
    }
    let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("timeline-epics.json")))
    func cuts(_ name: String, _ id: String) throws -> [String?] {
        let state = try #require(file.epics.first { $0.name == name })
        let active = try #require(state.active)
        let session = agentSession(id, .active(active), sessions: SessionsReply(sessions: state.sessions ?? []), reply: state.reply, now: 0, bundle: english.bundle, locale: english.locale)
        return try #require(session).runs.map(\.cut)
    }
    #expect(try cuts("fix", "t4") == [nil, "Review 1 · 2 changes"])
    #expect(try cuts("obs", "t30") == [nil, "Review 1 · 2 changes", "Review 2 · approved, 2 suggestions"])
}

@Test func theFixtureServerAnswersTheEventsOfEachSessionOfTheTimeline() throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path, timeline: true)
    defer { server.stop() }
    let client = try #require(ControlClient.connect(path: server.socketPath))
    defer { client.close() }
    _ = try client.hello()
    let sessions = try #require(try client.sessions(repo: "acme/web", issue: 2243)).sessions
    #expect(sessions.map(\.executionId) == ["t7", "t5", "t4"].map(FixtureServer.timelineExecutionId))
    for session in sessions {
        let reply = try #require(try client.events(executionId: session.executionId))
        #expect(reply.events.isEmpty == false && reply.running == (session.status == "running"))
    }
}

@Test func aTranscriptThatEndsInAnErrorSaysSoItself() {
    var transcript = Transcript()
    transcript.apply(EventsReply(events: [ExecEvent(id: 1, at: 1, kind: "error", text: "x")], next: 1, running: false, structured: true))
    let sessions = SessionsReply(sessions: [run("a", "ship", status: "failed", at: 0)])
    #expect(sessionList(sessions, transcripts: ["a": transcript], bundle: english.bundle, locale: english.locale).sections[0].showsError)
    #expect(sessionList(sessions, bundle: english.bundle, locale: english.locale).sections[0].showsError == false)
}

@Test func onlyTheSessionOfTheAgentThatAsksTakesTheBoxAndADisagreementNone() throws {
    let asked = [run("ship", "ship", at: 0, outcome: "completed"), run("r1", "review", round: 1, slot: "reviewer", at: 20, outcome: "needs_human")]
    guard case .active(var stopped) = epic("needs_human") else { return }
    (stopped.stage, stopped.round) = (.review, 1)
    func asker(_ id: String, kind: String) -> String? {
        stopped.needsHumanKind = kind
        let steps = epicTimeline(.active(stopped), sessions: SessionsReply(sessions: asked.reversed()), reply: nil, now: 100, bundle: english.bundle, locale: english.locale)
        return open(id, asked, .active(stopped))?.asker(of: stopped, in: steps)?.id
    }
    #expect(asker("r1", kind: "agent_needs_human") == "r1")
    #expect(asker("ship", kind: "agent_needs_human") == nil)
    #expect(asker("r1", kind: "review_limit") == nil)
}
