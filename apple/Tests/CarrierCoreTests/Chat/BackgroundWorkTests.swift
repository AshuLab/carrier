import Foundation
import Testing
@testable import CarrierCore

@Test func endedProcessesAreTheLastToEndFirstOnceEachAndOnlyWithAKnownOutcome() {
    func ended(_ id: Int, _ task: String, _ state: String) -> ChatEvent {
        ChatEvent(id: id, at: id * 1000, kind: "process", text: task, taskId: task, state: state, ms: 10, taskType: "local_bash")
    }
    let events = [
        ended(1, "a", "completed"), ended(2, "b", "stopped"), ended(3, "c", "running"), ended(4, "a", "completed"),
        ChatEvent(id: 5, at: 5000, kind: "task", callId: "k", taskId: "t", state: "completed"),
        ended(6, "d", "failed"),
    ]
    #expect(endedProcesses(in: events).map(\.id) == ["d", "a", "b"])
    #expect(endedProcesses(in: events).map(\.outcome) == [.failed, .completed, .stopped])
}

@Test func theProcessesCardScopesRunningAndEndedToTheViewAndTakesAnUnknownLauncherAsTheMainAgents() {
    let mine = BackgroundTask(id: "b1", kind: "local_bash", description: "pnpm dev", agentWork: false)
    let theirs = BackgroundTask(id: "b2", kind: "local_bash", description: "tail", agentWork: false, parentTaskId: "t1")
    let stray = BackgroundTask(id: "b3", kind: "local_bash", description: "sleep", agentWork: false, parentTaskId: "t-gone")
    let agent = BackgroundTask(id: "a1", kind: "local_agent", description: "Review")
    func end(_ id: String, _ parent: String?) -> EndedProcess {
        EndedProcess(ChatEvent(id: 1, at: 1, kind: "process", text: id, taskId: id, state: "completed", ms: 1, taskType: "local_bash", parentTaskId: parent))!
    }
    let all = [mine, theirs, stray, agent]
    let ended = [end("e1", nil), end("e2", "t1"), end("e3", "t-gone")]

    let main = ProcessesCard(all, ended: ended, subagents: ["t1"])
    #expect(main?.running.map(\.id) == ["b1", "b3"] && main?.ended.map(\.id) == ["e1", "e3"])
    let inside = ProcessesCard(all, ended: ended, scope: "t1", subagents: ["t1"])
    #expect(inside?.running.map(\.id) == ["b2"] && inside?.ended.map(\.id) == ["e2"])
    // a subagent that launched nothing has no card, and the agent work is never a process
    #expect(ProcessesCard(all, ended: ended, scope: "t2", subagents: ["t1", "t2"]) == nil)
    #expect(ProcessesCard([agent]) == nil)
    // Clear hides ended ones by id and never a running one
    let cleared = ProcessesCard(all, ended: ended, subagents: ["t1"], cleared: ["e1", "b1"])
    #expect(cleared?.running.map(\.id) == ["b1", "b3"] && cleared?.ended.map(\.id) == ["e3"])
    #expect(ProcessesCard([], ended: ended, subagents: ["t1"], cleared: ["e1", "e3"]) == nil)
    // counts and the failure mark
    #expect(main?.counts == BackgroundCounts(running: 2, finished: 2))
}

@Test func theFixtureSessionHasRunningAndFinishedAndEndedProcessesAtBothLevels() throws {
    let reply = try JSONDecoder().decode(ChatEvents.self, from: Data(contentsOf: URL(fileURLWithPath: testPaths().fixtures.path + "/chat-events-subagents-launches.json")))
    let ended = endedProcesses(in: reply.events)
    #expect(ended.filter { $0.parentTaskId == nil }.map(\.outcome) == [.failed, .completed])
    #expect(ended.filter { $0.parentTaskId == "l3-t1" }.map(\.outcome) == [.stopped, .completed])
}

// What a chat handed to other sessions, read from the host's list (the header's Provider runs and Sessions segments).
private func record(_ json: String) throws -> SessionRecord {
    try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
}

private func listed(_ id: String, _ state: String, created by: String? = nil, outcome: String? = nil, at: Int = 1, children: String = "[]") throws -> SessionRecord {
    try record(#"""
    {"id": "\#(id)", "agent": "claude", "harness": "claude", "folder": "/w", "title": "T \#(id)", "state": "\#(state)", "createdAt": \#(at), "lastActiveAt": \#(at), "archived": false, "live": true,
     "createdBySessionId": \#(by.map { "\"\($0)\"" } ?? "null"), "lastOutcome": \#(outcome.map { "\"\($0)\"" } ?? "null"), "children": \#(children)}
    """#)
}

private func child(_ id: String, _ state: String, outcome: String? = nil, title: String? = nil) -> String {
    #"{"id": "\#(id)", "agent": "codex", "harness": "codex", "state": "\#(state)", "title": \#(title.map { "\"\($0)\"" } ?? "null"), "level": 1, "needsPerson": \#(state == "waiting_approval"), "lastOutcome": \#(outcome.map { "\"\($0)\"" } ?? "null")}"#
}

@Test func theProvidersRunsAreTheChildrenTheHostListsAndTheSessionsAreThoseTheChatCreated() throws {
    let kids = "[" + [child("r1", "working", title: "Review"), child("r2", "waiting_approval", title: "Test"), child("r3", "idle", outcome: "ok", title: "Summarize"), child("r4", "idle", outcome: "error"), child("r5", "idle", outcome: "interrupted")].joined(separator: ",") + "]"
    let sessions = [
        try listed("me", "idle", children: kids),
        try listed("s2", "idle", created: "me", at: 20),
        try listed("s1", "working", created: "me", at: 10),
        try listed("s3", "waiting_approval", created: "me", at: 30),
        try listed("other", "working", created: "someone"),
    ]
    let lists = HandedOverLists(of: "me", in: sessions)

    #expect(lists.runs.items.map(\.state) == [.working, .needsYou, .done, .failed, .interrupted])
    #expect(lists.runs.items.map(\.title) == ["Review", "Test", "Summarize", "", ""])
    #expect(lists.runs.counts == BackgroundCounts(running: 2, finished: 3, failed: 1))
    #expect(lists.runs.needsPerson)
    // the created ones are in the order they were created, and only this chat's
    #expect(lists.sessions.items.map(\.id) == ["s1", "s2", "s3"])
    #expect(lists.sessions.running.map(\.id) == ["s1", "s3"] && lists.sessions.finished.map(\.id) == ["s2"])
    #expect(lists.sessions.counts == BackgroundCounts(running: 2, finished: 1))
    #expect(lists.isVisible)
}

@Test func aSegmentIsThereOnlyWhileOneRunsAndGoesWhenAllFinishedOrThereIsNothing() throws {
    let none = HandedOverLists(of: "me", in: [try listed("me", "working"), try listed("other", "idle", created: "someone")])
    #expect(none == .empty && none.isVisible == false)
    // an unknown chat, as before the host listed it, has none either
    #expect(HandedOverLists(of: "gone", in: [try listed("other", "idle")]).isVisible == false)
    // everything finished: the segments go, and the finished ones live on in the conversation
    let kids = "[" + [child("r1", "idle", outcome: "ok"), child("r2", "idle", outcome: "error")].joined(separator: ",") + "]"
    let finished = HandedOverLists(of: "me", in: [try listed("me", "idle", children: kids), try listed("s1", "idle", created: "me", outcome: "ok")])
    #expect(finished.runs.counts == BackgroundCounts(running: 0, finished: 2, failed: 1) && finished.runs.isVisible == false)
    #expect(finished.sessions.counts == BackgroundCounts(running: 0, finished: 1) && finished.sessions.isVisible == false && finished.isVisible == false)
    // one running brings its segment back with the finished beside it, and only that kind's
    let some = HandedOverLists(of: "me", in: [try listed("me", "idle", children: kids), try listed("s1", "working", created: "me"), try listed("s2", "idle", created: "me", outcome: "ok")])
    #expect(some.runs.isVisible == false && some.sessions.isVisible && some.sessions.counts == BackgroundCounts(running: 1, finished: 1))
    // a run that waits for the person or is still preparing counts as running
    let waiting = HandedOverLists(of: "me", in: [try listed("me", "idle", children: "[" + child("r1", "waiting_approval") + "]"), try listed("s1", "preparing", created: "me")])
    #expect(waiting.runs.isVisible && waiting.sessions.isVisible)
}

@Test func aCreatedSessionWhosePreparationFailedFailedAndOneBeingPreparedRuns() throws {
    func created(_ state: String, _ preparation: String?) throws -> SessionRecord {
        try record(#"{"id": "s", "agent": "claude", "harness": "claude", "folder": "/w", "state": "\#(state)", "createdAt": 1, "lastActiveAt": 1, "archived": false, "live": true, "createdBySessionId": "me", "preparation": \#(preparation.map { "\"\($0)\"" } ?? "null")}"#)
    }
    let failed = HandedOverLists(of: "me", in: [try created("idle", "failed")])
    #expect(failed.sessions.items.map(\.state) == [.failed] && failed.sessions.counts == BackgroundCounts(running: 0, finished: 1, failed: 1) && failed.isVisible == false)
    #expect(HandedOverLists(of: "me", in: [try created("preparing", "running")]).sessions.items.map(\.state) == [.working])
    #expect(HandedOverLists(of: "me", in: [try created("idle", nil)]).sessions.items.map(\.state) == [.done])
}

@MainActor @Test func aRowOfTheHeadersListsOpensThatSessionOnItsHost() {
    let shell = WindowShell()
    shell.openHandedOver("run-1", host: "mac-studio")
    #expect(shell.selection == .session(SessionKey(host: "mac-studio", id: "run-1")))
}

@Test func theSegmentsSayTheirCountsToVoiceOverInEnglishAndSpanish() throws {
    let lists = HandedOverLists(of: "me", in: [
        try listed("me", "idle", children: "[" + [child("r1", "working"), child("r4", "idle", outcome: "error")].joined(separator: ",") + "]"),
        try listed("s1", "working", created: "me"), try listed("s2", "idle", created: "me", outcome: "ok"), try listed("s3", "idle", created: "me", outcome: "ok"),
    ])
    let english = Locale(identifier: "en")
    let spanish = Locale(identifier: "es")
    #expect(lists.runs.runsSpoken(locale: english) == "Provider runs, 1 running, 1 finished")
    #expect(lists.sessions.sessionsSpoken(locale: english) == "Sessions, 1 running, 2 finished")
    #expect(lists.runs.runsSpoken(bundle: Copy.bundle("es"), locale: spanish) == "Ejecuciones de proveedor, 1 en marcha, 1 terminadas")
    #expect(lists.sessions.sessionsSpoken(bundle: Copy.bundle("es"), locale: spanish) == "Sesiones, 1 en marcha, 2 terminadas")
    // nothing runs and one failed: the failure is said too, as for the Subagents segment
    let failed = HandedOverLists(of: "me", in: [try listed("me", "idle", children: "[" + child("r4", "idle", outcome: "error") + "]")])
    #expect(failed.runs.runsSpoken(locale: english) == "Provider runs, 0 running, 1 finished, 1 failed")
}
