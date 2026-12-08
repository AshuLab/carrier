import Foundation
import Testing
@testable import CarrierCore

@Test func aBackgroundEntryReadsItsLauncherAndAnOldHostLeavesItOut() throws {
    let json = #"[{"id":"b1","kind":"local_bash","description":"pnpm dev","agentWork":false,"startedAt":5000,"parentTaskId":"t7"},{"id":"b2","kind":"local_bash","description":"tsc","agentWork":false}]"#
    let tasks = try JSONDecoder().decode([BackgroundTask].self, from: Data(json.utf8))
    #expect(tasks.map(\.parentTaskId) == ["t7", nil])
    // agent work of a nested subagent carries its launcher's task too
    let nested = try JSONDecoder().decode(BackgroundTask.self, from: Data(#"{"id":"a1","kind":"local_agent","description":"x","agentWork":true,"parentTaskId":"t1"}"#.utf8))
    #expect(nested.parentTaskId == "t1" && nested.agentWork)
}

@Test func aProcessEventIsDecodedWithItsOutcomeAndLauncherAndAnOldHostsEventsHaveNeither() throws {
    let json = #"{"id":9,"at":42000,"kind":"process","taskId":"p1","state":"failed","taskType":"local_bash","text":"swift test","parentTaskId":"t3","ms":63000}"#
    let event = try JSONDecoder().decode(ChatEvent.self, from: Data(json.utf8))
    #expect(event == ChatEvent(id: 9, at: 42_000, kind: "process", text: "swift test", taskId: "p1", state: "failed", ms: 63_000, taskType: "local_bash", parentTaskId: "t3"))
    let ended = try #require(EndedProcess(event))
    #expect(ended.id == "p1" && ended.outcome == .failed && ended.command == "swift test" && ended.parentTaskId == "t3")
    #expect(ended.endedAt == 42_000 && ended.durationMs == 63_000)
    // no exit code is read or shown: the outcome is a word
    #expect(ended.spoken(bundle: english.bundle, locale: english.locale) == "swift test, Failed, 1m 03s")
    // an event stored before the host wrote them has neither field
    let old = try JSONDecoder().decode(ChatEvent.self, from: Data(#"{"id":1,"at":1,"kind":"task","callId":"c","taskId":"t","state":"started"}"#.utf8))
    #expect(old.taskType == nil && old.parentTaskId == nil)
}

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

@Test func aProcessEventIsNeitherASubagentNorARowOfTheFeed() {
    let events = [
        ChatEvent(id: 1, at: 1, kind: "user", text: "go"),
        ChatEvent(id: 2, at: 2, kind: "process", text: "pnpm build", taskId: "p1", state: "completed", ms: 1, taskType: "local_bash"),
        ChatEvent(id: 3, at: 3, kind: "assistant", text: "done"),
    ]
    #expect(subagentsList(in: events).subagents.isEmpty)
    #expect(runningTasks(in: events).isEmpty)
    #expect(chatFeed(events).count == 2)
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

    let main = ProcessesCard(all, ended: ended, subagents: ["t1"], canStop: true)
    #expect(main?.running.map(\.id) == ["b1", "b3"] && main?.ended.map(\.id) == ["e1", "e3"])
    let inside = ProcessesCard(all, ended: ended, scope: "t1", subagents: ["t1"], canStop: true)
    #expect(inside?.running.map(\.id) == ["b2"] && inside?.ended.map(\.id) == ["e2"])
    // a subagent that launched nothing has no card, and the agent work is never a process
    #expect(ProcessesCard(all, ended: ended, scope: "t2", subagents: ["t1", "t2"], canStop: true) == nil)
    #expect(ProcessesCard([agent], canStop: true) == nil)
    // Clear hides ended ones by id and never a running one
    let cleared = ProcessesCard(all, ended: ended, subagents: ["t1"], cleared: ["e1", "b1"], canStop: true)
    #expect(cleared?.running.map(\.id) == ["b1", "b3"] && cleared?.ended.map(\.id) == ["e3"])
    #expect(ProcessesCard([], ended: ended, subagents: ["t1"], cleared: ["e1", "e3"], canStop: true) == nil)
    // counts and the failure mark
    #expect(main?.counts == BackgroundCounts(running: 2, finished: 2))
}

@Test func theCapsuleCountsOfProcessesFollowTheRulesOfTheSegment() {
    let failed = EndedProcess(ChatEvent(id: 1, at: 1, kind: "process", text: "x", taskId: "e", state: "failed", ms: 1, taskType: "local_bash"))!
    let quiet = ProcessesCard([], ended: [failed], canStop: true)
    #expect(quiet?.counts == BackgroundCounts(running: 0, finished: 1, failed: 1))
    #expect(quiet?.counts.isVisible == true && quiet?.counts.showsFailure == true)
    #expect(quiet?.spoken(bundle: english.bundle, locale: english.locale) == "Processes, 0 running, 1 ended, 1 failed")
}

@Test func howLongAgoIsInTheWordsOfEachAge() {
    let en = (bundle: english.bundle, locale: english.locale)
    #expect(agoWords(since: 0, now: 59_000, bundle: en.bundle, locale: en.locale) == "just now")
    #expect(agoWords(since: 0, now: 5 * 60_000, bundle: en.bundle, locale: en.locale) == "5 min ago")
    #expect(agoWords(since: 0, now: 3 * 3_600_000, bundle: en.bundle, locale: en.locale) == "3 h ago")
    #expect(agoWords(since: 0, now: 2 * 86_400_000, bundle: en.bundle, locale: en.locale) == "2 d ago")
}

@Test func theFixtureSessionHasRunningAndFinishedAndEndedProcessesAtBothLevels() throws {
    let reply = try JSONDecoder().decode(ChatEvents.self, from: Data(contentsOf: URL(fileURLWithPath: testPaths().fixtures.path + "/chat-events-subagents-launches.json")))
    let ended = endedProcesses(in: reply.events)
    #expect(ended.filter { $0.parentTaskId == nil }.map(\.outcome) == [.failed, .completed])
    #expect(ended.filter { $0.parentTaskId == "l3-t1" }.map(\.outcome) == [.stopped, .completed])
}
