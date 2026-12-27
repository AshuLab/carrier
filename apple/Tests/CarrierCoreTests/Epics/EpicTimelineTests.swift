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
    var sessions: [SessionsReply.Session]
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

private func timeline(_ name: String, _ language: (bundle: Bundle, locale: Locale) = (english.bundle, english.locale), slots: PanelSnapshot.Slots? = nil) -> [TimelineStep] {
    let state = state(name)
    return epicTimeline(
        state.subject, sessions: SessionsReply(sessions: state.sessions), reply: state.reply, live: state.live ?? [], slots: slots, now: file.now,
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
    #expect(ready[4].line == "4 slices, 2 reviews, CI passed, in 1h 29m. 1 suggestion was left unanswered.")
    let merged = timeline("merged")
    #expect(merged.last?.title == "Merged" && merged.last?.line == "1h 29m of work" && merged.last?.time == "2h 00m ago")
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

@Test func aStoppedFleetLeavesTheWorkingStepHalfwayWithItsAgentCut() {
    let fixture = state("r2")
    let steps = epicTimeline(
        fixture.subject, sessions: SessionsReply(sessions: fixture.sessions), reply: fixture.reply, live: fixture.live ?? [], off: true, now: file.now,
        bundle: english.bundle, locale: english.locale
    )
    let step = steps.first { $0.state == .halfway }!
    #expect(step.title == "Review 2 of 5")
    let agent = step.agents[0]
    #expect(agent.working == false && agent.action == nil && agent.badge?.text == "cut")
    #expect(agent.says == "It goes on in the same session when you start Fleet.")
    let header = epicHeader(fixture.subject, off: true, bundle: english.bundle, locale: english.locale)
    #expect(header.state == .waiting && header.status.hasPrefix("Stopped at: "))
}
