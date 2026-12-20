import Foundation
import Testing
@testable import CarrierCore

// The iPhone's capsule and pages (docs/ios/chat.md): which segments show, what they count, and what a page says.

private func agentStart(_ id: Int, _ at: Int, _ call: String) -> ChatEvent {
    ChatEvent(id: id, at: at, kind: "tool_start", callId: call, tool: "Agent", arg: "{}")
}

private func task(_ id: Int, _ at: Int, _ call: String, _ state: String, text: String? = nil, ms: Int? = nil) -> ChatEvent {
    ChatEvent(id: id, at: at, kind: "task", text: text, callId: call, taskId: "t-\(call)", state: state, agentType: "Explore", ms: ms)
}

/// r1 runs, c1 completed, f1 failed.
private func subagents(running: Bool = true) -> SubagentsList {
    var events = [ChatEvent(id: 1, at: 0, kind: "user", text: "go")]
    if running { events += [agentStart(2, 10, "r1"), task(3, 11, "r1", "started", text: "Search logs")] }
    events += [
        agentStart(4, 20, "c1"), task(5, 21, "c1", "started", text: "Check tests"), task(6, 30, "c1", "completed", ms: 9),
        agentStart(7, 40, "f1"), task(8, 41, "f1", "started", text: "Deploy"), task(9, 50, "f1", "failed", ms: 9),
    ]
    return subagentsList(in: events)
}

private func processes(running: Int, ended: Int) -> ProcessesCard? {
    let tasks = (0..<running).map { BackgroundTask(id: "b\($0)", kind: "local_bash", description: "pnpm \($0)", agentWork: false) }
    let done = (0..<ended).compactMap { EndedProcess(ChatEvent(id: $0 + 1, at: $0, kind: "process", text: "e\($0)", taskId: "e\($0)", state: "completed", ms: 5, taskType: "local_bash")) }
    return ProcessesCard(tasks, ended: done)
}

private func handed(runs: [String], created: [String]) throws -> HandedOverLists {
    func child(_ id: String, _ state: String) -> String { #"{"id": "\#(id)", "agent": "codex", "harness": "codex", "state": "\#(state)", "title": "T", "level": 1, "needsPerson": false, "lastOutcome": null}"# }
    func session(_ id: String, _ state: String, by: String? = nil, children: String = "[]") throws -> SessionRecord {
        try JSONDecoder().decode(SessionRecord.self, from: Data(#"""
        {"id": "\#(id)", "agent": "claude", "harness": "claude", "folder": "/w", "title": "T", "state": "\#(state)", "createdAt": 1, "lastActiveAt": 1, "archived": false, "live": true,
         "createdBySessionId": \#(by.map { "\"\($0)\"" } ?? "null"), "lastOutcome": null, "children": \#(children)}
        """#.utf8))
    }
    let kids = "[" + runs.enumerated().map { child("r\($0.offset)", $0.element) }.joined(separator: ",") + "]"
    return HandedOverLists(of: "me", in: [try session("me", "idle", children: kids)] + (try created.enumerated().map { try session("s\($0.offset)", $0.element, by: "me") }))
}

@Test func theCapsuleHasASegmentForEachKindThatExistsInTheOrderOfTheMacAndNoneWithNothing() throws {
    let none = BackgroundCapsule(subagents: .empty, processes: nil, handed: .empty)
    #expect(none.isVisible == false && none.segments.isEmpty && none.isRunning == false)

    let all = BackgroundCapsule(subagents: subagents(), processes: processes(running: 1, ended: 0), handed: try handed(runs: ["working"], created: ["working"]))
    #expect(all.segments.map(\.kind) == [.subagents, .runs, .created, .processes])
    #expect(all.segments.map(\.running) == [1, 1, 1, 1])
}

@Test func theRunsAndTheCreatedSessionsShowOnlyWhileOneRunsButTheSubagentsAndTheProcessesStayWhenOnlyEndedOnesAreLeft() throws {
    let endedRuns = try handed(runs: ["idle", "idle"], created: ["idle"])
    #expect(BackgroundCapsule(subagents: .empty, processes: nil, handed: endedRuns).isVisible == false)

    let ended = BackgroundCapsule(subagents: subagents(running: false), processes: processes(running: 0, ended: 2), handed: endedRuns)
    #expect(ended.segments.map(\.kind) == [.subagents, .processes])
    #expect(ended.segments.allSatisfy { $0.running == 0 && $0.showsNumber == false } && ended.isRunning == false)
}

@Test func aSegmentShowsItsNumberOnlyWhileSomethingOfItsKindRunsAndTheArcTurnsWhileAnyKindRuns() throws {
    let mixed = BackgroundCapsule(subagents: subagents(running: false), processes: processes(running: 2, ended: 1), handed: .empty)
    #expect(mixed.segments.map(\.showsNumber) == [false, true])
    #expect(mixed.segments.last?.running == 2)
    #expect(mixed.isRunning)
    // a subagent that runs, and nothing else: one segment with its number
    let one = BackgroundCapsule(subagents: subagents(), processes: nil, handed: .empty)
    #expect(one.segments.count == 1 && one.segments[0].showsNumber && one.segments[0].running == 1 && one.isRunning)
}

@Test func aSegmentSaysWhatItCountsToVoiceOverAndAFailureOnlyWhenNothingRuns() throws {
    let running = BackgroundCapsule(subagents: subagents(), processes: nil, handed: .empty).segments[0]
    #expect(running.spoken(bundle: english.bundle, locale: english.locale) == "Subagents, 1 running, 2 finished")
    let quiet = BackgroundCapsule(subagents: subagents(running: false), processes: nil, handed: .empty).segments[0]
    #expect(quiet.spoken(bundle: english.bundle, locale: english.locale) == "Subagents, 0 running, 2 finished, 1 failed")
}

@Test func aPageSaysHowManyRunInItsSubtitleAndOffersStopAllAndClearOnlyWhereTheMacDoes() {
    let two = BackgroundPage(kind: .subagents, counts: BackgroundCounts(running: 2, finished: 3))
    #expect(two.subtitle(chat: "Feed tour", bundle: english.bundle, locale: english.locale) == "Feed tour · 2 running")
    #expect(two.hasRunning && two.hasEnded && two.offersStopAll && two.offersClear)

    // one running has no Stop all; the line over what ended is the Mac's
    let one = BackgroundPage(kind: .processes, counts: BackgroundCounts(running: 1, finished: 0))
    #expect(one.offersStopAll == false && one.offersClear == false)
    #expect(BackgroundKind.processes.endedTitle(count: 2, bundle: english.bundle, locale: english.locale) == "Ended · 2")
    #expect(BackgroundKind.subagents.endedTitle(count: 3, bundle: english.bundle, locale: english.locale) == "Finished · 3")

    // the last one ended: the page stays with its ended ones and the running section goes
    let done = BackgroundPage(kind: .subagents, counts: BackgroundCounts(running: 0, finished: 5))
    #expect(done.subtitle(chat: "Feed tour", bundle: english.bundle, locale: english.locale) == "Feed tour · nothing running")
    #expect(done.hasRunning == false && done.hasEnded && done.offersStopAll == false && done.offersClear)

    // the runs and the sessions are the host's to stop and to clear
    let runs = BackgroundPage(kind: .runs, counts: BackgroundCounts(running: 2, finished: 1))
    #expect(runs.offersStopAll == false && runs.offersClear == false)
}

@Test func aSubagentsSecondLineSaysItsTypeAndWhatItDoesOrHowItEnded() {
    let list = subagents()
    func line(_ call: String) -> String? { list.subagents.first { $0.id == call }?.pageLine(bundle: english.bundle, locale: english.locale) }
    #expect(line("r1") == "Explore · Starting")
    #expect(line("f1") == "Explore · Failed")
    // a finished one says how many steps it took
    #expect(line("c1")?.hasPrefix("Explore · ") == true && line("c1")?.hasSuffix("steps") == true || line("c1")?.hasSuffix("step") == true)
}

@Test func aProcessThatRunsSaysWhereAndSinceWhen() {
    let now = Date(timeIntervalSince1970: 10_000)
    let started = BackgroundTask(id: "b", kind: "local_bash", description: "pnpm dev", startedAt: now.addingTimeInterval(-180), agentWork: false)
    #expect(started.startedLine(project: "carrier", now: now, bundle: english.bundle, locale: english.locale) == "carrier · started 3 min ago")
    #expect(started.startedLine(project: nil, now: now, bundle: english.bundle, locale: english.locale) == "Started 3 min ago")
    let unknown = BackgroundTask(id: "b", kind: "local_bash", description: "pnpm dev", agentWork: false)
    #expect(unknown.startedLine(project: "carrier", now: now, bundle: english.bundle, locale: english.locale) == "carrier")
    #expect(unknown.startedLine(project: nil, now: now) == nil)
}
