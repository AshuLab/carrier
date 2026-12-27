import Foundation
import Testing
@testable import CarrierCore

// Which runs are one agent's session, the cuts between the builder's and what its header says.

private func run(
    _ id: String, _ stage: String, round: Int? = nil, slot: String? = nil, status: String = "finished", account: String? = "work", at: Int, until: Int? = nil,
    outcome: String? = nil, failure: String? = nil
) -> SessionsReply.Session {
    var session = SessionsReply.Session(
        executionId: id, stage: stage, role: stage == "review" ? "reviewer" : "author", reviewer: slot, round: round,
        agent: PanelSnapshot.Agent(harness: "claude", model: "m", provider: account), status: status, startedAt: at, finishedAt: status == "running" ? nil : until ?? at + 10,
        resume: nil
    )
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
private func open(_ id: String, _ history: [SessionsReply.Session], _ subject: EpicSubject = epic(), now: Int = 1000) -> AgentSession? {
    agentSession(id, subject, sessions: SessionsReply(sessions: history.reversed()), reply: nil, now: now, bundle: english.bundle, locale: english.locale)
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

@Test func theHeaderHasTheStateOnlyWithSubagents() throws {
    let builder = try #require(open("ship", history))
    var transcript = Transcript()
    transcript.apply(EventsReply(events: [ExecEvent(id: 1, at: 1, kind: "say", text: "x")], next: 1, running: false, structured: true))
    #expect(builder.subagentsHeader(["ship": transcript]) == nil)
    transcript.apply(EventsReply(events: [ExecEvent(id: 2, at: 2, kind: "say", text: "y", agentId: "lane")], next: 2, running: false, structured: true))
    #expect(builder.subagentsHeader(["ship": transcript])?.state == .running)
    // another session's subagents are not this one's
    #expect(try #require(open("r1", history)).subagentsHeader(["ship": transcript]) == nil)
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
