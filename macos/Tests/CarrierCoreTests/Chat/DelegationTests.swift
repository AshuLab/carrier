import Foundation
import Testing
@testable import CarrierCore

private func start(_ id: Int, _ call: String, _ tool: String, _ arg: String) -> ChatEvent {
    ChatEvent(id: id, at: id * 1000, kind: "tool_start", callId: call, tool: "mcp__carrier-sessions__" + tool, arg: arg)
}

private func end(_ id: Int, _ call: String, _ output: [String], status: String = "ok") -> ChatEvent {
    ChatEvent(id: id, at: id * 1000, kind: "tool_end", callId: call, output: output, status: status)
}

private func delegations(_ rows: [FeedRow]) -> [[SessionReach]] { rows.compactMap { if case .delegations(_, let list) = $0 { list } else { nil } } }

private let two = [
    start(1, "a", "provider_run_start", #"{"account":"codex","task":"Write the tests","model":"gpt-5.5"}"#),
    start(2, "b", "provider_run_start", #"{"account":"claude-teams","task":"Review the diff"}"#),
    end(3, "a", [#"{"runId":"c1"}"#]),
    end(4, "b", [#"{"runId":"c2"}"#]),
]

@Test func delegationsInARowAreOneCardAndThePollsAreNotWorkOfTheirOwn() {
    let rows = chatFeed(two + [
        start(5, "w", "provider_run_wait", #"{"runIds":["c1","c2"]}"#),
        end(6, "w", [#"{"runs":[{"runId":"c1","account":"codex","state":"needs_approval","waitingFor":[{"tool":"Bash","arg":"git fetch"}]},{"runId":"c2","account":"claude-teams","state":"done","message":"Two findings."}]}"#]),
        start(7, "l", "provider_run_list", "{}"),
        end(8, "l", [#"{"runs":[{"runId":"c1","account":"codex","state":"working"}]}"#]),
    ])
    #expect(rows.count == 1)
    let list = delegations(rows).first ?? []
    #expect(list.map(\.childId) == ["c1", "c2"] && list.map(\.detail) == ["Write the tests", "Review the diff"] && list[0].model == "gpt-5.5")
    #expect(list[0].report == .working && list[0].asks.isEmpty && list[0].endedAt == nil)
    #expect(list[1].report == .done && list[1].answer == "Two findings." && list[1].endedAt == 6000)
    #expect(workInProgress(in: rows) == nil)
}

@Test func aSessionWaitIsNoLine() {
    let rows = chatFeed([
        start(1, "w", "session_wait", #"{"sessionIds":["s2"]}"#),
        end(2, "w", [#"{"sessions":[{"id":"s2","state":"done","message":"Docs written."}]}"#]),
    ])
    #expect(rows.isEmpty)
}

@Test func aLongAnswerCutInItsMiddleIsStillRead() {
    let cut = [#"{"runs":[{"runId":"c1","account":"codex","state":"done","message":"The first"#, "…", #"and the last."}]}"#]
    let reports = ChildReport.all(in: cut)
    #expect(reports.map(\.childId) == ["c1"] && reports.first?.state == .done && reports.first?.message == "The first…and the last.")
}

@Test func aRefusedDelegationKeepsItsTaskAndAFailedPollIsDrawn() {
    let rows = chatFeed([
        start(1, "a", "provider_run_start", #"{"account":"agy","task":"Draw it"}"#),
        end(2, "a", ["agy has no permission levels"], status: "err"),
        start(3, "w", "provider_run_wait", #"{"runIds":["nope"]}"#),
        end(4, "w", ["That is not a child of this session"], status: "err"),
    ])
    let refused = delegations(rows).first?.first
    #expect(refused?.detail == "Draw it" && refused?.problem == "agy has no permission levels")
    #expect(refused?.delegationState(child: nil, parentListed: true) == .failed)
    #expect(rows.contains { if case .tools(_, let run) = $0 { run.calls.first?.status == .failed } else { false } })
}

@Test func whatTheHostSaysOfAChildNowWinsOverWhatThePollSaid() throws {
    var reach = try #require(delegations(chatFeed(two)).first?.first)
    let child = { (state: String, needs: Bool) in
        try JSONDecoder().decode(SessionRecord.Child.self, from: Data(#"{"id":"c1","agent":"codex","harness":"codex","state":"\#(state)","needsPerson":\#(needs)}"#.utf8))
    }
    // just started: the summary may not list it yet, and a session the app does not list runs nothing
    #expect(reach.delegationState(child: nil, parentListed: true) == .working)
    #expect(reach.delegationState(child: nil, parentListed: false) == .ended)
    #expect(try reach.delegationState(child: child("working", false), parentListed: true) == .working)
    #expect(try reach.delegationState(child: child("waiting_approval", true), parentListed: true) == .needsYou)
    #expect(try reach.delegationState(child: child("idle", false), parentListed: true) == .ended)
    reach.apply(ChildReport(childId: "c1", state: .usageLimit, message: nil, asks: []), at: 9)
    #expect(try reach.delegationState(child: child("idle", false), parentListed: true) == .usageLimit)
}

@Test func theCardOfSeveralSaysHowManyAndWhatAsksToBeLookedAt() {
    let states: [DelegationState] = [.done, .needsYou, .failed]
    #expect(delegationSummary(states, bundle: english.bundle, locale: english.locale) == "3 agents · 1 needs you · 1 failed")
    #expect(delegationSummary(states, bundle: spanish.bundle, locale: spanish.locale) == "3 agentes · 1 te necesita · 1 falló")
    #expect(delegationSummary([.done, .done], bundle: english.bundle, locale: english.locale) == "2 agents")
}

@Test func theCallsOfTheOldNamesAreDrawnAsPlainToolCallsAndTheListOfSessionsAsALine() {
    // an old transcript keeps the names it was written with: no delegation card, no line of its own
    let old = chatFeed([
        start(1, "a", "delegate_start", #"{"agent":"codex","task":"Write the tests"}"#),
        end(2, "a", [#"{"childId":"c1"}"#]),
        start(3, "l", "sessions", "{}"),
        end(4, "l", [#"{"sessions":[]}"#]),
    ])
    #expect(delegations(old).isEmpty)
    #expect(old.allSatisfy { if case .tools = $0 { true } else { false } })
    let current = chatFeed([start(1, "l", "session_list", "{}"), end(2, "l", [#"{"sessions":[]}"#])])
    let actions: [SessionReach.Action] = current.compactMap { if case .reach(_, let reach) = $0 { reach.action } else { nil } }
    #expect(actions == [.listed])
}
