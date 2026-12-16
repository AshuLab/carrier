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
