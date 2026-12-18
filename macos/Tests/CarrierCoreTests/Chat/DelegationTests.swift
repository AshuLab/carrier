import Foundation
import Testing
@testable import CarrierCore

private func start(_ id: Int, _ call: String, _ tool: String, _ arg: String) -> ChatEvent {
    ChatEvent(id: id, at: id * 1000, kind: "tool_start", callId: call, tool: "mcp__carrier-sessions__" + tool, arg: arg)
}

private func end(_ id: Int, _ call: String, _ output: [String], status: String = "ok") -> ChatEvent {
    ChatEvent(id: id, at: id * 1000, kind: "tool_end", callId: call, output: output, status: status)
}

private func handOvers(_ rows: [FeedRow]) -> [SessionReach] { rows.compactMap { if case .handedOver(_, let reach) = $0 { reach } else { nil } } }

private let two = [
    start(1, "a", "provider_run_start", #"{"account":"codex","task":"Write the tests","model":"gpt-5.5"}"#),
    start(2, "b", "provider_run_start", #"{"account":"claude-teams","task":"Review the diff"}"#),
    end(3, "a", [#"{"runId":"c1"}"#]),
    end(4, "b", [#"{"runId":"c2"}"#]),
]

private func harness(_ account: String) -> String { account.hasPrefix("claude") ? "claude" : account }

@Test func eachHandOverIsACardOfItsOwnAndThePollsAreNotWorkOfTheirOwn() {
    let rows = chatFeed(two + [
        start(5, "w", "provider_run_wait", #"{"runIds":["c1","c2"]}"#),
        end(6, "w", [#"{"runs":[{"runId":"c1","account":"codex","state":"needs_approval","waitingFor":[{"tool":"Bash","arg":"git fetch"}]},{"runId":"c2","account":"claude-teams","state":"done","message":"Two findings."}]}"#]),
        start(7, "l", "provider_run_list", "{}"),
        end(8, "l", [#"{"runs":[{"runId":"c1","account":"codex","state":"working"}]}"#]),
    ])
    #expect(rows.count == 2)
    let list = handOvers(rows)
    #expect(list.map(\.childId) == ["c1", "c2"] && list.map(\.detail) == ["Write the tests", "Review the diff"] && list[0].model == "gpt-5.5")
    // what a poll says is not in the card: the answer comes back as its own row
    #expect(workInProgress(in: rows) == nil)
}

@Test func aCreatedSessionIsACardWithItsLinkAndSessionsInARowAreSeveralCards() {
    let rows = chatFeed([
        start(1, "a", "session_create", #"{"task":"Write the changelog\nfor 0.36.0","account":"work","model":"claude-opus-4-8","effort":"high"}"#),
        end(2, "a", [#"{"sessionId":"s1","title":"Write the changelog"}"#]),
        start(3, "b", "session_create", #"{"task":"Time in Japan"}"#),
        end(4, "b", [#"{"sessionId":"s2"}"#]),
    ])
    let list = handOvers(rows)
    #expect(rows.count == 2 && list.map(\.action) == [.created, .created] && list.map(\.sessionId) == ["s1", "s2"])
    #expect(list.map(\.firstLine) == ["Write the changelog", "Time in Japan"] && list[0].detail == "Write the changelog\nfor 0.36.0")
    #expect(list.map { $0.kindWords(bundle: english.bundle, locale: english.locale) } == ["New session", "New session"])
    #expect(list.map { $0.kindWords(bundle: spanish.bundle, locale: spanish.locale) } == ["Nueva sesión", "Nueva sesión"])
}

@Test func aProviderRunSaysRunOnAndAnythingElseBetweenTheCallsIsNotInTheCard() {
    let rows = chatFeed(two.prefix(3) + [
        ChatEvent(id: 9, at: 9000, kind: "assistant", text: "Both started."),
        start(10, "b", "provider_run_start", #"{"account":"agy","task":"Draw it"}"#),
    ])
    #expect(handOvers(rows).count == 3 && rows.count == 4)
    #expect(handOvers(rows).first?.kindWords(bundle: english.bundle, locale: english.locale) == "Run on")
    #expect(handOvers(rows).first?.kindWords(bundle: spanish.bundle, locale: spanish.locale) == "Ejecutar en")
}

@Test func theBadgeShowsProviderAndModelOnlyForAnotherAgentAndNeverTheAccount() throws {
    let rows = chatFeed([
        start(1, "a", "session_create", #"{"task":"Same agent"}"#),
        start(2, "b", "session_create", #"{"task":"Same account, nothing else","account":"claude-work"}"#),
        start(3, "c", "session_create", #"{"task":"Other model","model":"opus","effort":"high"}"#),
        start(4, "d", "provider_run_start", #"{"task":"Other provider","account":"codex","model":"gpt-5.5"}"#),
        start(5, "e", "provider_run_start", #"{"task":"Other account","account":"claude-teams"}"#),
    ])
    let badges = handOvers(rows).map { $0.badge(own: "claude-work", harness: harness) }
    #expect(badges[0] == nil && badges[1] == nil)
    #expect(badges[2]?.words == "Claude Code \u{00B7} opus \u{00B7} high" && badges[2]?.account == "claude-work")
    #expect(badges[3]?.words == "Codex \u{00B7} gpt-5.5" && badges[3]?.account == "codex")
    #expect(badges[4]?.words == "Claude Code" && badges[4]?.account == "claude-teams")
    // the account's name is for the opened card
    #expect(badges.compactMap { $0?.words }.allSatisfy { $0.contains("claude-teams") == false && $0.contains("claude-work") == false })
    let list = handOvers(rows)
    #expect(list[3].runsOn(own: "claude-work") == "codex \u{00B7} gpt-5.5" && list[0].runsOn(own: "claude-work") == "claude-work")
}

@Test func anAccountTheHostDoesNotKnowIsNoProviderInTheBadge() {
    let rows = chatFeed([start(1, "a", "session_create", #"{"task":"A","account":"work"}"#), start(2, "b", "session_create", #"{"task":"B","account":"work","model":"opus"}"#)])
    // the harness lookup falls back to its input: the account's name is not a provider
    let badges = handOvers(rows).map { $0.badge(own: "claude", harness: { $0 }) }
    #expect(badges[0]?.words == "" && badges[1]?.words == "opus")
}

@Test func theOpenedCardSaysWhereItWorksAndWithWhatPermissionsInBothLanguages() throws {
    let list = handOvers(chatFeed([start(1, "a", "session_create", #"{"task":"A"}"#), start(2, "b", "provider_run_start", #"{"task":"B","account":"codex"}"#)]))
    #expect(list[0].whereWords(bundle: english.bundle, locale: english.locale) == "In this repository, in a worktree of its own")
    #expect(list[1].whereWords(bundle: english.bundle, locale: english.locale) == "In the folder of this chat, and it ends with this chat")
    #expect(list[0].permissionWords(bundle: english.bundle, locale: english.locale).contains("default for new sessions"))
    #expect(list[1].permissionWords(bundle: spanish.bundle, locale: spanish.locale) == "El nivel de este chat")
}

@Test func aSessionWaitIsNoLine() {
    let rows = chatFeed([
        start(1, "w", "session_wait", #"{"sessionIds":["s2"]}"#),
        end(2, "w", [#"{"sessions":[{"id":"s2","state":"done","message":"Docs written."}]}"#]),
    ])
    #expect(rows.isEmpty)
}

@Test func aRefusedHandOverIsStillACardWithItsTaskAndTheRefusalAndAFailedPollIsDrawn() {
    let rows = chatFeed([
        start(1, "a", "provider_run_start", #"{"account":"agy","task":"Draw it"}"#),
        end(2, "a", ["agy has no permission levels"], status: "err"),
        start(3, "s", "session_create", #"{"task":"Do the thing"}"#),
        end(4, "s", ["That account is not signed in"], status: "err"),
        start(5, "w", "provider_run_wait", #"{"runIds":["nope"]}"#),
        end(6, "w", ["That is not a child of this session"], status: "err"),
    ])
    let refused = handOvers(rows)
    #expect(refused.map(\.detail) == ["Draw it", "Do the thing"] && refused.map(\.problem) == ["agy has no permission levels", "That account is not signed in"])
    #expect(refused.map(\.sessionId) == [nil, nil] && refused.map(\.childId) == [nil, nil])
    #expect(rows.contains { if case .tools(_, let run) = $0 { run.calls.first?.status == .failed } else { false } })
}

@Test func theCallsOfTheOldNamesAreDrawnAsPlainToolCallsAndTheListOfSessionsAsALine() {
    // an old transcript keeps the names it was written with: no card, no line of its own
    let old = chatFeed([
        start(1, "a", "delegate_start", #"{"agent":"codex","task":"Write the tests"}"#),
        end(2, "a", [#"{"childId":"c1"}"#]),
        start(3, "l", "sessions", "{}"),
        end(4, "l", [#"{"sessions":[]}"#]),
    ])
    #expect(handOvers(old).isEmpty)
    #expect(old.allSatisfy { if case .tools = $0 { true } else { false } })
    let current = chatFeed([start(1, "l", "session_list", "{}"), end(2, "l", [#"{"sessions":[]}"#])])
    let actions: [SessionReach.Action] = current.compactMap { if case .reach(_, let reach) = $0 { reach.action } else { nil } }
    #expect(actions == [.listed])
}

@Test func theFixtureSessionOfHandOversDrawsOneCardForEachCall() throws {
    let reply = try JSONDecoder().decode(ChatEvents.self, from: Data(contentsOf: testPaths().root.appendingPathComponent("macos/AppFixture/chat-events-hand-overs.json")))
    let list = handOvers(chatFeed(reply.events))
    #expect(list.map(\.action) == [.created, .created, .delegated, .delegated, .delegated, .created, .delegated])
    #expect(list.map { $0.badge(own: "claude", harness: harness) != nil } == [false, true, true, true, true, false, true])
    #expect(list.map { $0.problem != nil } == [false, false, false, false, true, true, false])
}

// MARK: what comes back

private func back(_ id: Int, _ session: String, _ outcome: String, _ answer: String, run: Bool = false, title: String = "T") -> ChatEvent {
    ChatEvent(id: id, at: id * 1000, kind: "handback", outcome: outcome, session: session, title: title, run: run, answer: answer)
}

private func backs(_ rows: [FeedRow]) -> [HandBack] { rows.compactMap { if case .handedBack(_, let back) = $0 { back } else { nil } } }

@Test func whatComesBackIsARowWhereItHappenedSoTwoSessionsThatAnswerInReverseOrderShowInThatOrder() {
    let rows = chatFeed([
        start(1, "a", "session_create", #"{"task":"First"}"#), end(2, "a", [#"{"sessionId":"s1"}"#]),
        start(3, "b", "session_create", #"{"task":"Second"}"#), end(4, "b", [#"{"sessionId":"s2"}"#]),
        ChatEvent(id: 5, at: 5000, kind: "assistant", text: "Both started."), ChatEvent(id: 6, at: 6000, kind: "turn_end", outcome: "ok"),
        back(7, "s2", "ok", "Second answer", title: "Second"),
        back(8, "s1", "failed", "It stopped: not logged in", title: "First"),
    ])
    #expect(handOvers(rows).map(\.sessionId) == ["s1", "s2"])
    #expect(backs(rows).map(\.session) == ["s2", "s1"] && rows.suffix(2).map(\.id) == ["e7", "e8"])
    #expect(backs(rows).map(\.outcome) == [.answered, .failed] && backs(rows).map(\.answer) == ["Second answer", "It stopped: not logged in"])
}

@Test func theRowsWordsAndItsButtonSayWhatHappenedAndWhereItGoesInBothLanguages() throws {
    let rows = chatFeed([
        back(1, "s1", "ok", "Done", title: "Docs"), back(2, "s1", "failed", "Broke", title: "Docs"), back(3, "r1", "needs_you", "Bash git push", run: true, title: "Review"),
        back(4, "r1", "ok", "Fine", run: true, title: "Review"), ChatEvent(id: 5, at: 5000, kind: "handback", outcome: "later", session: "s9"), ChatEvent(id: 6, at: 6000, kind: "handback", outcome: "ok"),
    ])
    let list = backs(rows)
    #expect(list.count == 4, "an outcome the app does not know and a row with no session are not drawn")
    #expect(list.map { $0.words(bundle: english.bundle, locale: english.locale) } == ["Answered", "Failed", "Needs you", "Answered"])
    #expect(list.map { $0.words(bundle: spanish.bundle, locale: spanish.locale) } == ["Respondió", "Falló", "Te necesita", "Respondió"])
    #expect(list.map { $0.openWords(bundle: english.bundle, locale: english.locale) } == ["Open session", "Open session", "View run", "View run"])
    #expect(list.map { $0.openWords(bundle: spanish.bundle, locale: spanish.locale) } == ["Abrir sesión", "Abrir sesión", "Ver ejecución", "Ver ejecución"])
    #expect(list[0].spoken(bundle: english.bundle, locale: english.locale) == "Answered, Docs")
    #expect(list.map(\.run) == [false, false, true, true])
}

@Test func theWakeAndTheNoticesOfAnEndAreNoLineOfTheirOwnBecauseTheRowSaysIt() {
    let wake = ChatEvent(id: 3, at: 3000, kind: "wake", text: "The session \"T\", created here, finished.", code: "session.notice.createdFinished")
    let notices = ["session.notice.createdFinished", "session.notice.createdFailed", "session.notice.runFinished", "session.notice.runFailed"].enumerated().map { ChatEvent(id: 10 + $0.offset, at: 0, kind: "notice", text: "ended", code: $0.element) }
    let other = ChatEvent(id: 20, at: 0, kind: "notice", text: "Stopped from the session \"X\".", code: "session.notice.stoppedBy")
    let rows = chatFeed([back(1, "s1", "ok", "Done"), wake] + notices + [other], bundle: english.bundle, locale: english.locale)
    #expect(rows.count == 2 && backs(rows).count == 1)
    #expect(rows.last.map { if case .line = $0 { true } else { false } } == true)
}

@Test func anApprovalThatStartsWaitingIsARowEachTimeAndTheAnswerAfterItToo() {
    let rows = chatFeed([back(1, "s1", "needs_you", "Bash git fetch"), back(2, "s1", "needs_you", "Bash git push"), back(3, "s1", "ok", "Pushed")])
    #expect(backs(rows).map(\.outcome) == [.needsYou, .needsYou, .answered] && backs(rows).map(\.answer) == ["Bash git fetch", "Bash git push", "Pushed"])
}

@Test func theFixtureOfWhatComesBackIsWhatTheHostStoresAndDrawsInTheOrderItHappened() throws {
    let reply = try JSONDecoder().decode(ChatEvents.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("chat-events-hand-backs.json")))
    let rows = chatFeed(reply.events)
    let list = backs(rows)
    #expect(list.map(\.run) == [true, false, false, false] && list.map(\.outcome) == [.answered, .needsYou, .answered, .failed])
    #expect(list.map(\.session) == ["b4000000-0000-4000-8000-0000000000d1", "b4000000-0000-4000-8000-00000000000b", "b4000000-0000-4000-8000-00000000000b", "b4000000-0000-4000-8000-00000000000a"])
    // the wake that opened the last turn says nothing of its own: the row said it
    #expect(rows.contains { if case .line = $0 { true } else { false } } == false)
}
