import Foundation
import Testing

@testable import CarrierCore

// The timeline of each prototype state, over `timeline-epics.json`: its steps, names, times and what has to happen to reach the next one.

private struct State: Decodable {
    var name: String
    var active: PanelEpic?
    var queued: PanelSnapshot.QueuedEpic?
    var done: PanelSnapshot.DoneEpic?
    var finished: PanelSnapshot.FinishedEpic?
    var sessions: [SessionsReply.Session]?
    var live: [PanelSnapshot.Session]?
    var reply: EpicReply?

    var subject: EpicSubject {
        if let active { return .active(active) }
        if let queued { return .queued(queued, position: 1) }
        if let done { return .finished(done) }
        return .ended(finished!)
    }
}

private struct StatesFile: Decodable {
    var now: Int
    var epics: [State]
}

private let file = try! JSONDecoder().decode(StatesFile.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("timeline-epics.json")))

private func state(_ name: String) -> State { file.epics.first { $0.name == name }! }

private func timeline(_ name: String, _ language: (bundle: Bundle, locale: Locale) = (english.bundle, english.locale), slots: PanelSnapshot.Slots? = nil, roles: RoleIdentities = .none) -> [TimelineStep] {
    let state = state(name)
    return epicTimeline(
        state.subject, sessions: state.sessions.map { SessionsReply(sessions: $0) }, reply: state.reply, live: state.live ?? [], slots: slots, roles: roles, now: file.now,
        bundle: language.bundle, locale: language.locale
    )
}

private func current(_ steps: [TimelineStep]) -> TimelineStep {
    steps.first { $0.state != .done && $0.state != .toCome }!
}

private func names(_ steps: [TimelineStep]) -> [String] { steps.map(\.title) }

private func next(_ steps: [TimelineStep]) -> String? { steps.first { $0.state == .toCome }?.line }

@Test func eachWorkingStateNamesItsStepsAndWhatComesNext() {
    let expected: [(String, [String], String?, String)] = [
        ("con", ["Building", "Review", "Final review", "Ready for test"], "31m", "When all 5 slices are done, the reviewer looks at it."),
        ("fix", ["Build", "Fixing", "Review 2", "Final review", "Ready for test"], "review 1 of 5 · 13m", "When it is done, the reviewer checks the fixes."),
        ("r2", ["Build", "Review 1", "Reviewing", "Final review", "Ready for test"], "review 2 of 5 · 4m", "If it approves, the final review starts. If it asks for changes, review 3 of 5 starts."),
        ("three", ["Build", "Review 1", "Reviewing", "Final review", "Ready for test"], "review 2 of 5 · 4m", "If they all approve, the final review starts. If any asks for changes, review 3 of 5 starts."),
        ("obs", ["Build", "Review 1", "Fixing", "Final review", "Ready for test"], "review 2 of 5 · 9m", "When it is done, the final review starts."),
        ("lead", ["Build", "Review 1", "Review 2", "Final review", "Ready for test"], "3m", "If it approves, it is ready for test. If it asks for changes, the builder fixes them and it looks again."),
        ("triage", ["Triaging", "Build", "Review", "Ready for test"], "1m", "If it is clear and small, the build starts. If a decision is missing, it asks you."),
        ("refine", ["Triage", "Refining", "Build", "Review", "Ready for test"], "3m", "Once that is clear, the build starts."),
        ("starting", ["Building", "Review", "Ready for test"], "0s", "When it is done, a reviewer looks at it."),
    ]
    for (name, titles, detail, then) in expected {
        let steps = timeline(name)
        #expect(names(steps) == titles, "\(name)")
        #expect(current(steps).detail == detail, "\(name)")
        #expect(next(steps) == then, "\(name)")
    }
}

@Test func aDoneStepSaysWhatItLeftAndHowLongItTook() {
    let steps = timeline("lead")
    #expect(steps.prefix(3).map(\.line) == ["5 slices", "2 changes, fixed", "approved"])
    #expect(steps.prefix(3).map(\.time) == ["48m", "20m", "6m"])
    #expect(timeline("single").first?.line == "contained")
    #expect(timeline("refine").first?.line == "needs shaping")
}

@Test func theWorkingAgentComesFirstWithWhoItIsAndWhatItDid() throws {
    let agents = current(timeline("fix")).agents
    #expect(agents.map(\.role) == ["Builder", "Reviewer"])
    let builder = try #require(agents.first)
    #expect(builder.working && builder.says == "Fixing the 2 changes" && builder.action?.text == "links.ts" && builder.action?.chip == .edit)
    #expect(agents[1].working == false && agents[1].badge == .init(text: "2 changes", tone: .warning) && agents[1].action == nil && agents[1].time == "9m")
    #expect(current(timeline("r2")).agents.first?.says == "Checking the 2 fixes")
    #expect(current(timeline("three")).agents.map(\.role) == ["Reviewer", "Seguridad Api", "Usabilidad"])
}

@Test func onlyWhatIsSetIsSaidOfAnAgent() throws {
    let agent = try #require(current(timeline("missing")).agents.first)
    #expect(agent.account == nil && agent.model == nil && agent.effort == nil && agent.identity == nil && agent.action == nil)
}

@Test func aSecondAttemptIsInTheSameStepBesideTheFailedOne() {
    let step = current(timeline("retry"))
    #expect(step.agents.map(\.attempt) == ["2nd attempt", nil])
    #expect(step.agents.map { $0.badge?.text } == [nil, "failed"])
}

@Test func aStoppedEpicStopsAtItsStep() {
    for (name, title, badge) in [("stopped", "Build", "waiting for you"), ("limit", "Review 2 of 2", "1 change"), ("error", "Build", "failed")] {
        let steps = timeline(name)
        let step = current(steps)
        #expect(step.title == title, "\(name)")
        #expect(step.agents.first?.badge?.text == badge, "\(name)")
        #expect(step.agents.contains(where: \.working) == false, "\(name)")
        #expect(next(steps) == "It goes on when you resume it.", "\(name)")
        if case .stopped = step.state {} else { Issue.record("\(name) is not stopped") }
    }
}

@Test func aQueuedEpicSaysWhenItStarts() {
    let steps = timeline("queued", slots: .init(busy: 2, total: 3))
    #expect(names(steps) == ["Up next", "Build", "Review", "Ready for test"])
    #expect(steps[0].detail == "1st in queue")
    #expect(steps[0].line == "It starts when there is room. There are 2 at work and the limit is 3, so it goes in at the next check.")
    #expect(timeline("queued")[0].line == nil)
}

@Test func anEndedEpicKeepsItsWholeHistory() {
    let ready = timeline("ready")
    #expect(names(ready) == ["Build", "Review 1", "Review 2", "Final review", "Ready for test", "Merged"])
    #expect(ready[4].detail == "30s ago")
    #expect(ready[4].line == "4 slices, 2 reviews, CI passed, in 1h 16m. 1 suggestion was left unanswered.")
    let merged = timeline("merged")
    #expect(merged.last?.title == "Merged" && merged.last?.line == "1h 16m of work" && merged.last?.time == "2h 00m ago")
    let cancelled = timeline("cancelled")
    #expect(cancelled.last?.state == .cancelled && cancelled.last?.line == "you closed the issue on GitHub")
}

@Test func theTimelineSpeaksSpanish() {
    let steps = timeline("r2", (spanish.bundle, spanish.locale))
    #expect(names(steps) == ["Construcción", "Revisión 1", "Revisando", "Revisión final", "Listo para probar"])
    #expect(current(steps).detail == "revisión 2 de 5 · 4m")
}

@Test func noStateSaysRoundInEitherLanguage() {
    for language in [(english.bundle, english.locale), (spanish.bundle, spanish.locale)] {
        for state in file.epics {
            let words = timeline(state.name, language).flatMap { step -> [String?] in
                [step.title, step.detail, step.line, step.time] + step.agents.flatMap { agent -> [String?] in [agent.role, agent.says, agent.badge?.text, agent.attempt] }
            }
            let said = words.compactMap { $0 }.joined(separator: " ").lowercased()
            #expect(said.contains("round") == false && said.contains("ronda") == false, "\(state.name)")
        }
    }
}

/// An older engine answers without the fields the timeline added, or does not answer at all.
@Test func theTimelineStandsWithoutReplies() {
    for state in file.epics {
        let steps = epicTimeline(state.subject, sessions: nil, reply: nil, now: file.now, bundle: english.bundle, locale: english.locale)
        #expect(steps.isEmpty == false, "\(state.name)")
    }
}

@Test func aRestartedEpicReadsEachReviewFromItsOwnAttempt() {
    let steps = timeline("attempts")
    #expect(names(steps) == ["Build", "Review 1", "Build", "Review 1", "Final review", "Ready for test"])
    #expect(steps[1].line == "2 changes, fixed" && steps[3].line == "approved")
    #expect(steps[1].agents.last?.badge?.text == "2 changes")
}

@Test func aReviewSetAsideNeitherDecidesTheLineNorShowsAVerdict() throws {
    let review = timeline("moved")[1]
    #expect(review.line == "approved")
    #expect(review.agents.map { $0.badge?.text } == ["approved", nil])
    // run again by a resume, with nothing that marks the first run
    var state = state("moved")
    state.sessions![2].setAside = nil
    let resumed = epicTimeline(state.subject, sessions: SessionsReply(sessions: state.sessions!), reply: state.reply, now: file.now, bundle: english.bundle, locale: english.locale)[1]
    #expect(resumed.line == "approved" && resumed.agents.map { $0.badge?.text } == ["approved", nil])
    // set aside and not run again yet
    state.sessions![1] = state.sessions![2]
    state.sessions![1].setAside = true
    state.sessions!.remove(at: 2)
    let waiting = epicTimeline(state.subject, sessions: SessionsReply(sessions: state.sessions!), reply: state.reply, now: file.now, bundle: english.bundle, locale: english.locale)[1]
    #expect(waiting.line == nil && waiting.agents.first?.badge == nil)
}

@Test func thePassAfterAnApprovalAttendsItsSuggestions() {
    #expect(current(timeline("obs")).agents.first?.says == "Working on the 2 suggestions")
    #expect(current(timeline("obs", (spanish.bundle, spanish.locale))).agents.first?.says == "Atiende las 2 sugerencias")
    #expect(timeline("attended")[1].line == "approved, 2 suggestions")
    var one = state("obs")
    one.reply!.rounds[1].observations.removeLast()
    func says(_ language: (Bundle, Locale)) -> String? {
        current(epicTimeline(one.subject, sessions: SessionsReply(sessions: one.sessions!), reply: one.reply, now: file.now, bundle: language.0, locale: language.1)).agents.first?.says
    }
    #expect(says((english.bundle, english.locale)) == "Working on the suggestion")
    #expect(says((spanish.bundle, spanish.locale)) == "Atiende la sugerencia")
}

@Test func theTimeOfAStepIsTheTimeWorked() {
    #expect(current(timeline("resumed")).detail == "1h 04m")
    // parallel reviewers count once
    #expect(current(timeline("three")).detail == "review 2 of 5 · 4m")
}

@Test func aStoppedEpicStandsWithNoSessions() {
    let step = current(timeline("deaf"))
    if case .stopped = step.state {} else { Issue.record("not stopped") }
    #expect(step.title == "Build" && step.detail == nil)
    #expect(next(timeline("deaf")) == "It goes on when you resume it.")
}

@Test func theCountsGoToTheReviewerThatStoodForTheRound() {
    let steps = timeline("silent")
    #expect(steps[1].agents.map { $0.badge?.text } == ["CI passed", "2 changes", "failed"])
    #expect(current(steps).agents.first?.says == "Checking the fixes")
}

@Test func anAgentSaysItsAccountModelEffortAndIdentity() throws {
    let roles = RoleIdentities(config: settings("""
    {"profiles": {"acme-author": {"kind": "forge", "agent": "acme-bot"}},
     "agents": {"author": {"profile": "acme-author", "provider": "claude", "model": "claude-sonnet-5-6", "effort": "high"}}}
    """))
    let agent = try #require(current(timeline("con", roles: roles)).agents.first)
    #expect(agent.account == "claude" && agent.model == "sonnet 5.6" && agent.effort == "high" && agent.identity == "acme-bot")
}

@Test func aFoldedStepSaysWhoWorkedOnIt() {
    #expect(timeline("lead")[1].spoken == "Review 1, 2 changes, fixed, Reviewer (Codex), Builder (Claude), 20m")
}

/// The engine's own goldens: what the timeline reads of them decodes.
@Test func theEnginesRepliesSayWhichSessionsARoundHad() throws {
    func golden<T: Decodable>(_ name: String) throws -> T { try JSONDecoder().decode(T.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent(name))) }
    let epic: EpicReply = try golden("reply-epic.json")
    #expect(epic.rounds[0].executionIds?.count == 1 && epic.rounds.last?.slot == "seguridad-api")
    #expect(epic.rounds[2].otherReviewers?.first?.observations?.count == 1)
    let sessions: SessionsReply = try golden("reply-sessions.json")
    #expect(sessions.sessions.filter { $0.setAside == true }.count == 1)
}

@Test func whatThePersonAnsweredSitsAboveTheAgentThatAskedInItsStep() throws {
    let state = state("lead")
    let sessions = SessionsReply(sessions: state.sessions!)
    let history = sessions.sessions.reversed() as [SessionsReply.Session]
    let asked = history[1]
    let answer = EpicReply.Answer(at: asked.startedAt + 1, stage: "ship", text: "Keep it", files: [])
    let steps = epicTimeline(state.subject, sessions: sessions, reply: state.reply, answers: [answer], now: file.now)
    let step = try #require(steps.first { $0.answers.isEmpty == false })
    #expect(step.answers.first?.above == asked.executionId && step.agents.contains { $0.id == asked.executionId })
    let rows = step.rows.map(\.id)
    #expect(rows.firstIndex(of: "you \(answer.at)").map { rows[$0 + 1] } == asked.executionId)
    // with no sessions it goes by its stage
    let without = epicTimeline(state.subject, sessions: nil, reply: state.reply, answers: [EpicReply.Answer(at: 1, stage: "lead", text: "ok", files: [])], now: file.now)
    #expect(without.first { $0.answers.isEmpty == false }?.kind == .final)
}

@Test func aStoppedStepSaysWhatTheAnswerDoes() throws {
    var epic = try #require(state("r2").active)
    epic.status = .needsHuman
    let then = { answering in next(epicTimeline(.active(epic), sessions: nil, reply: nil, answering: answering, now: file.now, bundle: english.bundle, locale: english.locale)) }
    #expect(then(true) == "Your answer gets it going again.")
    #expect(then(false) == "It goes on when you resume it.")
}

@Test(arguments: [("stopped", "agent_needs_human"), ("ask", "triage_human")])
func anAnsweredStopIsNotWaitingAnyMoreAlthoughTheSnapshotStillSaysStopped(name: String, kind: String) throws {
    let fixture = state(name)
    let epic = try #require(fixture.active)
    #expect(epic.needsHumanKind == kind)
    let steps: (Bool) -> [TimelineStep] = { answered in
        epicTimeline(
            .active(epic), sessions: fixture.sessions.map { SessionsReply(sessions: $0) }, reply: fixture.reply, answering: answered == false, answered: answered,
            now: file.now, bundle: english.bundle, locale: english.locale
        )
    }
    #expect(current(steps(false)).agents.first?.badge?.text == "waiting for you")
    // the box under it says the question
    let result = try #require(fixture.sessions?.first?.result)
    #expect(current(steps(false)).agents.first?.says == result.summary && current(steps(true)).agents.first?.says == result.reason ?? result.summary)
    if case .stopped = current(steps(false)).state {} else { Issue.record("not stopped before the answer") }
    #expect(current(steps(true)).agents.first?.badge == TimelineAgent.Badge(text: "asked", tone: .neutral))
    #expect(current(steps(true)).state == .current)
    #expect(next(steps(true)) != next(steps(false)))
}

@Test func aSideTakenIsSaidInWordsAndAnUnknownOneDoesNotBreakTheReply() throws {
    let decoded = try ["author", "reviewer", "more", "brand_new"].map {
        try JSONDecoder().decode(EpicReply.Answer.self, from: Data(#"{"at":1,"stage":"lead","files":[],"side":"\#($0)"}"#.utf8))
    }
    let steps = epicTimeline(state("lead").subject, sessions: nil, reply: nil, answers: decoded, now: file.now, bundle: english.bundle, locale: english.locale)
    #expect(steps.flatMap(\.answers).map(\.side) == ["Go with the builder", "Go with the reviewer", "Let them go on with more reviews", "You decided the disagreement"])
}

@Test func aStoppedFleetLeavesTheWorkingStepHalfwayWithItsAgentCut() {
    let fixture = state("r2")
    let steps = epicTimeline(
        fixture.subject, sessions: SessionsReply(sessions: fixture.sessions!), reply: fixture.reply, live: fixture.live ?? [], off: true, now: file.now,
        bundle: english.bundle, locale: english.locale
    )
    let step = steps.first { $0.state == .halfway }!
    #expect(step.title == "Review 2 of 5" && step.detail == nil)
    let agent = step.agents[0]
    #expect(agent.working == false && agent.action == nil && agent.badge?.text == "cut" && agent.time == nil)
    #expect(agent.says == "It goes on in the same session when you start Fleet.")
    let header = epicHeader(fixture.subject, off: true, bundle: english.bundle, locale: english.locale)
    #expect(header.state == .waiting && header.status.hasPrefix("Stopped at: "))
}

@Test func anAnswerSavedAndNotRestartedSaysSoOnTheCurrentStepOnly() {
    let stopped = state("stopped")
    let steps = epicTimeline(
        stopped.subject, sessions: stopped.sessions.map { SessionsReply(sessions: $0) }, reply: stopped.reply, answered: true, note: "Saved.", now: file.now,
        bundle: english.bundle, locale: english.locale
    )
    #expect(steps.compactMap(\.note) == ["Saved."] && current(steps).note == "Saved." && current(steps).state == .current)
}

@Test func withFleetStoppedAStopThatNeedsThePersonSaysToStartIt() {
    let stopped = state("stopped")
    let steps = epicTimeline(
        stopped.subject, sessions: stopped.sessions.map { SessionsReply(sessions: $0) }, reply: stopped.reply, off: true, now: file.now,
        bundle: english.bundle, locale: english.locale
    )
    #expect(next(steps) == "Start Fleet to answer or resume it.")
}
