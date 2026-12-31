import Foundation
import Observation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures.path

/// A golden conversation as the host's `events` reply carries it.
private func golden(_ name: String) throws -> ChatEvents {
    try JSONDecoder().decode(ChatEvents.self, from: Data(contentsOf: URL(fileURLWithPath: fixtures + "/chat-events-\(name).json")))
}

private func texts(_ rows: [FeedRow]) -> [String] {
    rows.map {
        switch $0 {
        case .user(_, let text): "user: \(text)"
        case .handedOver(_, let reach): "handed over: \(reach.action) \(reach.agent ?? "")"
        case .handedBack(_, let back): "handed back: \(back.outcome) \(back.session)"
        case .page: "page"
        case .agent(_, let text, let inProgress): "agent\(inProgress ? "…" : ""): \(text.prefix(24))"
        case .turnEnd(_, let summary): "end: \(summary.text(bundle: english.bundle, locale: english.locale))"
        case .tools(_, let group): "tools: \(group.title(bundle: english.bundle, locale: english.locale)) | \(group.summary(bundle: english.bundle, locale: english.locale))"
        case .approval(_, let card): "card: \(card.question) | \(card.arg ?? "") | \(card.choices.map(\.label).joined(separator: " / "))"
        case .decided(_, let text, let allow): "\(allow ? "allowed" : "declined"): \(text)"
        case .line(_, let text): "line: \(text)"
        case .forked(_, let from, let turn, let filesRewound): "forked from \(from) at \(turn)\(filesRewound ? "" : ", files kept")"
        case .notice(_, let notice, let text): "notice \(notice): \(text)"
        case .switched(_, let switched): "switched: \(switched.from) -> \(switched.to)"
        case .switching(_, let switched): "switching: \(switched.from) -> \(switched.to)"
        case .error(_, let text): "error: \(text)"
        case .stopped: "stopped"
        case .cleared(_, let freed): "cleared: \(clearedFreedText(freed, bundle: english.bundle, locale: english.locale) ?? "")"
        case .compacted(_, let cut): "compacted: \([cut.title(bundle: english.bundle, locale: english.locale), cut.sizes(bundle: english.bundle, locale: english.locale), cut.saved].compactMap { $0 }.joined(separator: " | "))"
        }
    }
}

/// The one group of a feed.
private func group(_ rows: [FeedRow]) -> ToolGroup {
    rows.compactMap { if case .tools(_, let group) = $0 { group } else { nil } }[0]
}

// MARK: the feed

@Test func aFinishedTurnIsMessagesGroupedCallsAndAClosingLine() throws {
    let rows = chatFeed(try golden("finished").events, bundle: english.bundle, locale: english.locale)
    #expect(texts(rows) == [
        "user: Explore the pricing page layout and tell me what to change.",
        "tools: Explored | 1 file read · 1 search",
        "allowed: Allowed Bash pnpm lint · Allow · by you",
        "tools: Worked | 1 command",
        "agent: The page is two componen",
        "end: sonnet 5.5 · 12s · 46.8K context · 436 out",
        "user: Now run the tests.",
        // a turn that failed before using a token leaves the error to say it: no line of statistics under it
        "error: The turn failed",
    ])
}

@Test func aStoppedTurnLeavesTheMarkAfterItsClosingLineAndOnlyTheLastOneOffersAWayOut() throws {
    let rows = chatFeed(try golden("stopped").events, bundle: english.bundle, locale: english.locale)
    #expect(texts(rows) == ["user: Rename the config keys to snake_case.", "agent: I will start with the ke", "end: sonnet 5.5 · 4s", "stopped"])
    #expect(openOutcome(rows) == rows.last?.id)
    // the person wrote again: the mark is a record
    #expect(openOutcome(rows + [.user(id: "u", text: "go on")]) == nil)
    // the failed turn of the finished golden is the last thing there, so its banner is the one that offers Try again
    let failed = chatFeed(try golden("finished").events, bundle: english.bundle, locale: english.locale)
    #expect(openOutcome(failed) == failed.first { if case .error = $0 { true } else { false } }?.id)
    #expect(openOutcome(Array(failed.prefix(6))) == nil)
}

@Test func theBannersSayWhoCouldNotContinueAndWhatTheHostSaid() {
    #expect(failedTurnBanner(agent: "claude", error: "Usage limit reached", bundle: english.bundle, locale: english.locale) == FailureBanner(title: "Claude couldn't continue", detail: "Usage limit reached", hint: nil))
    #expect(failedTurnBanner(agent: "", error: "x", bundle: english.bundle, locale: english.locale).title == "The agent couldn't continue")
    // a label or display name the person wrote keeps its capitals
    #expect(failedTurnBanner(agent: "iOS", error: "x", bundle: english.bundle, locale: english.locale).title == "iOS couldn't continue" && failedTurnBanner(agent: "Claude Pro", error: "x", bundle: english.bundle, locale: english.locale).title == "Claude Pro couldn't continue")
    let refused = refusalBanner(agent: "codex", reason: .words("The agent is still answering"), bundle: english.bundle, locale: english.locale)
    #expect(refused == FailureBanner(title: "Codex couldn't continue", detail: "The agent is still answering", hint: nil))
    let signedOut = refusalBanner(agent: "claude", reason: Refusal(code: "agent.notLoggedIn", params: ["agent": "Claude"], text: "words of Node"), bundle: english.bundle, locale: english.locale)
    #expect(signedOut.title == "Claude isn't signed in" && signedOut.detail == "Claude is not logged in; run \"claude\" once to log in")
    #expect(signedOut.hint == "Sign in from a terminal; Carrier never asks for your password")
}

@Test func aBannerWithAHintWarnsAndOneWithoutFails() {
    #expect(failedTurnBanner(agent: "claude", error: "Usage limit reached", bundle: english.bundle, locale: english.locale).warns == false)
    #expect(refusalBanner(agent: "codex", reason: .words("The agent is still answering"), bundle: english.bundle, locale: english.locale).warns == false)
    #expect(refusalBanner(agent: "claude", reason: Refusal(code: "agent.notLoggedIn", params: ["agent": "claude"], text: "Claude is not logged in"), bundle: english.bundle, locale: english.locale).warns)
}

@Test func theSignInLineFollowsTheCodeAndNotTheWords() {
    let signIn = "Sign in from a terminal; Carrier never asks for your password"
    // the words differ from today's: only the code says the provider is signed out
    #expect(signInLine(refusal: Refusal(code: "agent.notLoggedIn", params: ["agent": "claude"], text: "Please sign in"), bundle: english.bundle, locale: english.locale) == signIn)
    // a code that is not that one is not a sign-in, whatever the words say
    #expect(signInLine(refusal: Refusal(code: "agent.notInstalled", params: ["agent": "claude"], text: "Claude is not logged in"), bundle: english.bundle, locale: english.locale) == nil)
    // a reply without a code carries words only, and the words are not read
    #expect(signInLine(refusal: .words("Claude is not logged in; run \"claude\" once to log in"), bundle: english.bundle, locale: english.locale) == nil)
}

@Test func anAskedApprovalIsACardWithTheProvidersChoicesInItsOrderForClaudeAndForCodex() throws {
    let claude = chatFeed(try golden("finished").events.prefix(6).map { $0 }, pending: ["a1"], bundle: english.bundle, locale: english.locale)
    #expect(texts(claude).last == "card: Allow Bash? | pnpm lint | Allow / Allow for this session / Decline")
    guard case .approval(_, let card)? = claude.last else {
        Issue.record("not a card")
        return
    }
    #expect(card.approvalId == "a1" && card.choices.map(\.allow) == [true, true, false])
    let codex = chatFeed(try golden("approval").events, pending: ["b1"], bundle: english.bundle, locale: english.locale)
    guard case .approval(_, let asked)? = codex.last else {
        Issue.record("not a card")
        return
    }
    #expect(asked.choices.map(\.id) == ["accept", "acceptForSession", "decline", "cancel"] && asked.choices.map(\.allow) == [true, true, false, false])
}

@Test func theHostsPendingApprovalsAreReadFromTheEventsReply() throws {
    let reply = try JSONDecoder().decode(ChatEvents.self, from: Data(#"{"events":[],"cursor":0,"streaming":{"id":0,"from":0,"text":""},"approvals":[{"approvalId":"p","tool":"Bash","choices":[]}],"options":[]}"#.utf8))
    #expect(reply.pending == ["p"])
}

@Test func anEndWithNoStartAndAnAnswerWithNoQuestionAreHandledWhereACursorCanStartMidTurn() {
    let end = ChatEvent(id: 7, at: 0, kind: "tool_end", callId: "x", tool: "Bash", arg: "ls", status: "err")
    let answer = ChatEvent(id: 8, at: 0, kind: "approval_answered", approvalId: "gone", choiceId: "y")
    #expect(texts(chatFeed([end, answer], bundle: english.bundle, locale: english.locale)) == ["tools: Worked | 1 command"])
    #expect(group(chatFeed([end], bundle: english.bundle, locale: english.locale)).failed == 1)
}

@Test func theMessageInProgressIsTheLastRowAndOptionsAreNotDrawn() throws {
    let reply = try golden("streaming")
    let rows = chatFeed(reply.events + [ChatEvent(id: 4, at: 0, kind: "option", text: nil)], streaming: reply.streaming, bundle: english.bundle, locale: english.locale)
    #expect(rows.count == 3)
    guard case .agent("streaming", let text, true) = rows.last else {
        Issue.record("the last row is not the message in progress")
        return
    }
    #expect(text.hasPrefix("The worker calls `push()`"))
    #expect(chatFeed(reply.events, streaming: "", bundle: english.bundle, locale: english.locale).count == 2)
}

@Test func theClosingLineHasWhatTheHostAndTheProviderGave() {
    func line(_ end: ChatEvent, from start: Int? = 0) -> String? {
        let user = start.map { [ChatEvent(id: 1, at: $0, kind: "user", text: "hi")] } ?? []
        return chatFeed(user + [end], bundle: english.bundle, locale: english.locale).compactMap { if case .turnEnd(_, let summary) = $0 { summary.text(bundle: english.bundle, locale: english.locale) } else { nil } }.first
    }
    func end(model: String? = nil, usage: [String: Double]? = nil, at: Int = 65_000) -> ChatEvent { ChatEvent(id: 2, at: at, kind: "turn_end", outcome: "ok", model: model, usage: usage) }
    #expect(line(end(model: "m", usage: ["input_tokens": 12, "output_tokens": 2500, "total_cost_usd": 0.5])) == "m · 1m · 12 in · 2.5K out")
    // what the calls of the turn read added up is not the context, so it is not called that: only a host that says the last call's size does
    #expect(line(end(model: "m", usage: ["input_tokens": 12, "cache_read_input_tokens": 500_000, "context_tokens": 181_200, "output_tokens": 130])) == "m · 1m · 181.2K context · 130 out")
    #expect(line(end(model: "gpt", usage: ["inputTokens": 900_000, "contextTokens": 95_000], at: 4000)) == "gpt · 4s · 95K context")
    // the cache counts toward what the model read
    #expect(line(end(model: "m", usage: ["input_tokens": 2, "cache_read_input_tokens": 22_000, "cache_creation_input_tokens": 100, "output_tokens": 130])) == "m · 1m · 22.1K in · 130 out")
    // Codex reports in camel case; a usage with only some of the counts shows only those
    #expect(line(end(model: "gpt", usage: ["inputTokens": 900], at: 4000)) == "gpt · 4s · 900 in")
    #expect(line(end(model: "m", usage: [:], at: 4000)) == "m · 4s")
    // a page that starts after the turn began has no start to measure from
    #expect(line(end(model: "m", usage: ["input_tokens": 5]), from: nil) == "m · 5 in")
    #expect(line(end(), from: nil) == nil)
    // a count of zero is no report: only the ones with something to say are written
    #expect(line(end(model: "m", usage: ["input_tokens": 12, "output_tokens": 0], at: 4000)) == "m · 4s · 12 in")
    #expect(line(end(model: "m", usage: ["input_tokens": 0, "output_tokens": 0], at: 4000)) == "m · 4s")
}

@Test func aTurnThatFailedBeforeUsingATokenLeavesTheErrorToSayItAndNoLineOfStatistics() {
    func rows(_ outcome: String, _ usage: [String: Double]) -> [FeedRow] {
        chatFeed([
            ChatEvent(id: 1, at: 0, kind: "user", text: "hi"), ChatEvent(id: 2, at: 1000, kind: "error", text: "limit reached"),
            ChatEvent(id: 3, at: 1000, kind: "turn_end", outcome: outcome, model: "claude-sonnet-5-5", usage: usage),
        ], bundle: english.bundle, locale: english.locale)
    }
    let hasLine = { (rows: [FeedRow]) in rows.contains { if case .turnEnd = $0 { true } else { false } } }
    // the limit: no tokens, so no "sonnet 5.5 · 0 in · 0 out"
    #expect(hasLine(rows("error", ["input_tokens": 0, "output_tokens": 0])) == false)
    #expect(hasLine(rows("error", [:])) == false)
    // a turn that failed after it used some keeps what it used; one that went well keeps its line
    #expect(hasLine(rows("error", ["input_tokens": 300, "output_tokens": 20])))
    #expect(hasLine(rows("ok", [:])))
}

@Test func aModelIsNamedAsAPersonSaysIt() {
    func short(_ model: String?) -> String? { TurnSummary(model: model).shortModel }
    #expect(short("claude-haiku-5-5") == "haiku 5.5")
    #expect(short("claude-opus-4-1-20250805") == "opus 4.1")
    #expect(short("claude-sonnet-5") == "sonnet 5")
    #expect(short("gpt-5-codex") == "gpt-5-codex")
    #expect(short("claude-future") == "claude-future")
    #expect(short(nil) == nil)
}

@Test func aClosingLineAfterAnAgentMessageMovesIntoIt() {
    let rows: [FeedRow] = [.user(id: "u", text: "hi"), .agent(id: "a", text: "yes", inProgress: false), .turnEnd(id: "t1", TurnSummary(model: "m", duration: "2s")),
                           .tools(id: "g", ToolGroup(calls: [])), .turnEnd(id: "t2", TurnSummary(model: "m", duration: "9s"))]
    let folded = foldingClosingLines(rows)
    #expect(folded.lines == ["a": TurnSummary(model: "m", duration: "2s")])
    #expect(folded.rows.map(\.id) == ["u", "a", "g", "t2"])
}

// MARK: tools, grouped

private func call(_ id: Int, _ tool: String, _ arg: String = "", output: [String]? = nil, status: String = "ok", at: Int = 0, took: Int = 100) -> [ChatEvent] {
    [ChatEvent(id: id * 2, at: at, kind: "tool_start", callId: "c\(id)", tool: tool, arg: arg),
     ChatEvent(id: id * 2 + 1, at: at + took, kind: "tool_end", callId: "c\(id)", tool: tool, output: output, status: status)]
}

@Test func theClassificationIsATableByTheProvidersToolName() {
    let kinds = ["Read", "Grep", "Glob", "Edit", "Write", "MultiEdit", "apply_patch", "Bash", "shell", "command", "WebFetch", "read", ""].map { ToolKind(tool: $0) }
    #expect(kinds == [.read, .search, .search, .edit, .edit, .edit, .edit, .shell, .shell, .shell, .other, .other, .other])
    #expect(ToolKind(tool: "mcp__linear__create_issue") == .mcp(server: "linear", tool: "create_issue"))
    #expect(ToolKind(tool: "mcp__claude_ai_Notion__notion-fetch") == .mcp(server: "claude_ai_Notion", tool: "notion-fetch"))
    #expect(["mcp__only", "mcp____x", "mcp__a__"].map { ToolKind(tool: $0) } == [.other, .other, .other])
}

@Test func aGoldenRunOfCallsIsOneRowWithItsSummaryTitleAndTotals() throws {
    let rows = chatFeed(try golden("tools").events, bundle: english.bundle, locale: english.locale)
    #expect(texts(rows) == [
        "user: The login test is flaky. Find out why and fix it.",
        "tools: Explored | 2 files read · 1 search",
        "agent: The test does not wait f",
        "tools: Changed | 2 files changed · 1 command",
        "agent: One test still fails. Le",
        "tools: Worked | 1 web lookup",
        "agent: The server is fine, so t",
        "end: sonnet 5.5 · 16s · 2.1K in · 310 out",
    ])
    let explored = group(rows)
    #expect(explored.calls.map { $0.result(bundle: english.bundle, locale: english.locale) } == ["3 lines", "3 lines", "2 matches"] && explored.durationMs == 1600 && explored.failed == 0)
    let changed = rows.compactMap { if case .tools(_, let group) = $0 { group } else { nil } }[1]
    // three edits of two paths; only the output shaped like a diff has lines to total
    #expect(changed.calls.count == 4 && changed.added == 3 && changed.removed == 1 && changed.durationMs == 7_000)
    #expect(changed.calls.map { $0.result(bundle: english.bundle, locale: english.locale) } == ["done", "+2 −1", "+1 −0", "failed"])
    #expect(changed.calls[1].diff.map(\.sign) == [.hunk, .hunk, .hunk, .context, .removed, .added, .added, .context])
    #expect(changed.calls[1].diff[4].text == "  await open()")
    // a call that failed turns the group's count, not its title
    #expect(changed.failed == 1 && changed.title(bundle: english.bundle, locale: english.locale) == "Changed")
}

@Test func aRowKeepsTheAgentItHappenedWithAfterTheSessionChangesAgent() {
    let rows: [FeedRow] = [
        .error(id: "first", text: "out of tokens"),
        .switched(id: "s1", .init(from: "claude", to: "codex")),
        .error(id: "second", text: "out of tokens"),
        .switched(id: "s2", .init(from: "codex", to: "work")),
        .agent(id: "last", text: "hi", inProgress: false),
    ]
    let agents = rowAgents(rows, now: "work")
    #expect(["first", "second", "last"].map { agents[$0] } == ["claude", "codex", "work"])
}

@Test func aNoticeWithACodeTheAppKnowsIsItsOwnRowAndAnyOtherCodeStaysALine() throws {
    func row(_ code: String) throws -> FeedRow? {
        let event = try JSONDecoder().decode(ChatEvent.self, from: Data(#"{"id":1,"at":0,"kind":"notice","text":"words","code":"session.notice.\#(code)"}"#.utf8))
        return chatFeed([event], bundle: english.bundle, locale: english.locale).last
    }
    let known: [(String, SessionNotice)] = [
        ("conversationLost", .conversationLost), ("mcpNotStarted", .toolsUnavailable), ("mcpNotUsed", .toolsUnavailable), ("startedFromFetched", .olderStart),
        ("startedFromLocal", .olderStart), ("projectNotAdded", .projectNotAdded), ("actionsNotRun", .actionsNotRun), ("actionWentOn", .actionWentOn),
    ]
    for (code, notice) in known {
        guard case .notice(_, let shown, _)? = try row(code) else { Issue.record("no notice for \(code)"); continue }
        #expect(shown == notice)
    }
    guard case .line? = try row("somethingNewer") else { Issue.record("an unknown code is a line"); return }
}

// MARK: the markdown the agent writes

@Test func theAgentsMessageHasParagraphsListsInlineCodeAndCodeBlocksWithTheirLanguage() throws {
    let message = try #require(try golden("finished").events.first { $0.kind == "assistant" }?.text)
    let blocks = markdownBlocks(message)
    func shape(_ block: MarkdownBlock) -> String {
        switch block {
        case .line: "line"
        case .bullet(let level, _): "bullet\(level)"
        case .code(let language, _, let code, _): "code \(language ?? "-") \(code.split(separator: "\n").count)"
        case .gap: "gap"
        case .table: "table"
        case .numbered: "numbered"
        case .quote: "quote"
        case .rule: "rule"
        default: "other"
        }
    }
    #expect(blocks.map(shape) == [
        "line", "gap", "line", "gap", "bullet0", "bullet0", "bullet1", "bullet0", "gap", "line", "gap", "code tsx 7", "gap", "line", "gap", "code - 1",
    ])
    guard case .line(let first) = blocks[0] else { return }
    #expect(first.runs.contains { $0.inlinePresentationIntent == .code && String(first.characters[$0.range]) == "Page.tsx" })
    // the code is kept as written: its indentation and the lines of a block with a blank one
    guard case .code(_, _, let code, _) = blocks[11] else { return }
    #expect(code.hasPrefix("export function Plans") && code.contains("\n    <section className="))
}

@Test func aFenceLeftOpenByAMessageStillBeingWrittenIsABlockToTheEnd() throws {
    let blocks = markdownBlocks(try golden("streaming").streaming)
    guard case .code(let language, _, let code, _) = blocks.last else {
        Issue.record("the open fence is not a code block")
        return
    }
    #expect(language == "ts" && code.hasSuffix("try { return await push() } catch"))
    #expect(markdownBlocks("```\n\n\nx\n```") == [.code(language: nil, "\n\nx")])
}

// MARK: the fixture host and the client

@Test func theClientAsksEventsByCursorFromTheFixtureHost() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let finished = "c3d4e5f6-2a1b-4c8d-9e0f-1a2b3c4d5e03"
    let first = try await host.events(finished, after: 0, limit: 5)
    #expect(first.events.map(\.id) == [1, 2, 3, 4, 5] && first.cursor == 5)
    let rest = try await host.events(finished, after: first.cursor, limit: 200)
    #expect(rest.events.count == 9 && rest.cursor == 14)
    // nothing new: the cursor stays where it was
    let nothing = try await host.events(finished, after: 14, limit: 200)
    #expect(nothing.events.isEmpty && nothing.cursor == 14 && nothing.state == .idle)
    // the golden conversation lists what the provider offers, and the fixture host changes one and refuses a value it does not list
    #expect(optionsPill(nothing.options) == "Sonnet · High · Ask first")
    try await host.setOption(finished, option: "effort", value: "medium")
    #expect(optionsPill(try await host.events(finished, after: 14, limit: 200).options) == "Sonnet · Medium · Ask first")
    await #expect(throws: ControlError.self) { try await host.setOption(finished, option: "effort", value: "max") }
    #expect(try await host.events("5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01", after: 0, limit: 200).streaming.hasPrefix("The worker calls"))
    // a listed session with no golden file has no events; one that is not listed, or not a UUID, is refused
    #expect(try await host.events("d4e5f6a7-3b2c-4d9e-8f1a-2b3c4d5e6f04", after: 0, limit: 200).events.isEmpty)
    // the Codex session is waiting: its approval is pending
    #expect(try await host.events("8a2e4b6d-1c3f-4d57-8e9a-0b1c2d3e4f02", after: 0, limit: 200).pending == ["b1"])
    await #expect(throws: ControlError.remote(Refusal(code: "session.unknown", text: "unknown session"))) { try await host.events(UUID().uuidString, after: 0, limit: 200) }
    await #expect(throws: ControlError.remote(.sessionIdInvalid)) { try await host.events("../x\",\"cmd\":\"stop", after: 0, limit: 200) }
}

@Test func theClientAsksEventsFromTheEndOrBeforeAnIdAndTheFixtureHostAnswersMoreAndTheDatabase() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let finished = "c3d4e5f6-2a1b-4c8d-9e0f-1a2b3c4d5e03" // 14 events, ids 1 to 14
    let tail = try await host.eventsBefore(finished, before: nil, limit: 5)
    #expect(tail.events.map(\.id) == [10, 11, 12, 13, 14] && tail.cursor == 14 && tail.more && !tail.dbId.isEmpty)
    let before = try await host.eventsBefore(finished, before: 10, limit: 20)
    #expect(before.events.map(\.id) == Array(1...9) && !before.more && before.dbId == tail.dbId)
    let forward = try await host.events(finished, after: 5, limit: 3)
    #expect(forward.events.map(\.id) == [6, 7, 8] && forward.more)
    #expect(try await host.events(finished, after: 0, limit: 3).more == false)
}

@Test func theFixtureHostRecordsAnAnswerAndRefusesOneThatIsNotPendingOrNotAChoice() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let waiting = "8a2e4b6d-1c3f-4d57-8e9a-0b1c2d3e4f02"
    await #expect(throws: ControlError.remote(Refusal(code: "session.approval.choiceUnknown", text: "That is not one of the choices"))) { try await host.answer(waiting, approval: "b1", choice: "maybe") }
    await #expect(throws: ControlError.remote(Refusal(code: "session.approval.notPending", text: "That approval is not pending: it is unknown or was already answered"))) { try await host.answer(waiting, approval: "zz", choice: "accept") }
    try await host.answer(waiting, approval: "b1", choice: "decline")
    let after = try await host.events(waiting, after: 4, limit: 200)
    #expect(after.pending.isEmpty && after.events.map(\.kind) == ["approval_answered"] && after.events[0].choiceId == "decline")
}

@Test func theLongConversationBehindTheFlagIsOpenedFromItsTailAndScrollingUpBringsTheRestOfTheFeed() async throws {
    let server = try FixtureServer(fixtures: fixtures, longTranscript: true)
    defer { server.stop() }
    let model = await ConversationModel(hosts: { _ in SessionsClient(socketPath: { server.sessionsSocketPath }) }, key: SessionKey(thisMac: "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"))
    await model.poll()
    #expect(await model.cursor == 3500)
    let drawn = await model.rows.count
    let older = await model.hasOlder
    #expect(drawn > 0 && drawn < 2000 && older)
    while await model.hasOlder { await model.loadOlder() }
    // a message, the two calls as one row, an answer and the turn's end: four rows a round
    #expect(await model.rows.count == 2000)
}

@Test func theConversationModelKnowsWhatTheAgentWaitsForFromTheHostsList() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    // the fixture's session whose turn ended while a build runs, and one that waits for nothing
    let building = await ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "9b8c7d6e-5f4a-4b3c-8d2e-1f0a9b8c7d07"))
    await building.poll()
    #expect(await building.background.map(\.name) == ["pnpm build", "pnpm test", "Review the diff"])
    let idle = await ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"))
    await idle.poll()
    #expect(await idle.background.isEmpty)
}

@Test func aPollOverTheSocketAsksTheHostForEventsAndForNoList() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    // the fixture's session that waits for a build, and an archived one
    for id in ["9b8c7d6e-5f4a-4b3c-8d2e-1f0a9b8c7d07", "d4e5f6a7-3b2c-4d9e-8f1a-2b3c4d5e6f04"] {
        let model = await ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: id))
        await model.poll()
        await model.poll()
    }
    #expect(server.sessionsRequests["list"] == nil && server.sessionsRequests["events"] == 4)
    let archived = await ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "d4e5f6a7-3b2c-4d9e-8f1a-2b3c4d5e6f04"))
    await archived.poll()
    #expect(await archived.archived)
    #expect(await archived.live == false)
    #expect(await archived.agent == "codex")
}

@Test func theSummaryOfEventsGivesFactsOnlyWhenTheHostSaysWhetherTheSessionRuns() throws {
    func decode(_ session: String) throws -> ChatEvents {
        try JSONDecoder().decode(ChatEvents.self, from: Data(#"{"events":[],"cursor":0,"streaming":{"id":0,"from":0,"text":""},"session":\#(session)}"#.utf8))
    }
    let new = try decode(#"{"state":"idle","agent":"claude","archived":false,"live":true,"background":[{"id":"b","kind":"local_bash","description":"pnpm build","startedAt":5}]}"#)
    #expect(new.facts?.live == true && new.facts?.agent == "claude" && new.facts?.background.map(\.id) == ["b"])
    // a host that predates the fields says what it always did: the model reads the lists
    #expect(try decode(#"{"state":"idle","agent":"claude","archived":false}"#).facts == nil)
    #expect(try decode(#"{"state":"working"}"#).facts == nil && (try decode(#"{"state":"working"}"#)).state == .working)
    // `turn` says whether a turn is open while subagents run; an older host does not say, and something that is not a boolean is not read
    #expect(try decode(#"{"state":"working","turn":false}"#).turn == false && (try decode(#"{"state":"working","turn":true}"#)).turn == true)
    #expect(try decode(#"{"state":"working"}"#).turn == nil && (try decode(#"{"state":"working","turn":"yes"}"#)).turn == nil)
}

@MainActor @Test func aTaskCanBeStoppedByItselfAndAnInterruptWithNoTurnStopsThemAll() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let session = "9b8c7d6e-5f4a-4b3c-8d2e-1f0a9b8c7d07"
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: session))
    await model.poll()
    #expect(model.background.count == 3)
    await model.stopTask("b2")
    await model.poll()
    #expect(model.background.map(\.id) == ["b1", "b3"] && model.refusal == nil)
    // one that has already ended is refused in the host's words
    await model.stopTask("b2")
    #expect(model.refusal != nil)
    // the line's Stop stops what is left: the host's interrupt, which with no turn running does that
    await model.stop()
    await model.poll()
    #expect(model.background.isEmpty)
}

// MARK: the model

private final class ScriptedHost: SessionsHost, @unchecked Sendable {
    var events: [ChatEvent] = []
    var streaming = ""
    /// What the summary of `events` lists: the provider's options and what it lets the person invoke.
    var options: [ChatOption] = []
    var commands: [ChatCommand] = []
    var failing: Error?
    var asked: [(after: Int, limit: Int)] = []
    /// The reads for the tail (`before` nil) or for events before an id, and the database the host says it is.
    var tails: [(before: Int?, limit: Int)] = []
    var dbId = ""
    var live = true
    /// Whether the session is in the archive, for `list(archived:)` and the summary of `events`.
    var archivedSession = false
    /// The `list` requests made, by whether they asked for the archive.
    var listed: [Bool] = []
    /// A host that predates `live` in the summary of `events` leaves it out, and the model reads the lists.
    var summaryHasLive = true
    var background: [BackgroundTask] = []
    var refusing: ControlError?
    var sent: [String] = []
    var resumed = 0
    var preparation: SessionRecord.Preparation?
    var progress: String?
    var retried = 0
    var cancelled = 0
    var refusePreparation: ControlError?
    var cancelPlan: SessionPlan? = SessionPlan(agent: "claude", folder: "/x", text: "hello")
    var forks: [Int] = []
    var refusingFork: ControlError?
    func fork(_ id: String, at eventId: Int) async throws -> String {
        forks.append(eventId)
        if let refusingFork { throw refusingFork }
        return "the-fork"
    }
    var stopped: [String] = []
    var refusingStopTask: ControlError?
    /// What the host keeps of the ended work; nil is a host that does not.
    var work: EndedWork?
    var clearedOnHost: [[String]] = []
    func endedWork(_ id: String) async throws -> EndedWork {
        guard let work else { throw ControlError.closed }
        return work
    }
    func clearWork(_ id: String, ids: [String]) async throws { clearedOnHost.append(ids) }
    /// The tasks `stopTask` refuses, by id, when the others stop.
    var refusingTasks: [String: ControlError] = [:]
    /// The state the host reports with its events; nil leaves the model's as it was (idle).
    var state: SessionRecord.State?
    var pending: Set<String> = []
    /// Whether the host says a turn is open with its events; nil is an older host that does not say.
    var turn: Bool?
    /// The folder the summary of `events` says the session works from.
    var baseFolder: String?
    var parentSessionId: String?
    var title: String?
    var interrupts = 0
    /// Set, the next `events` waits on it before it reads the page: a test holds a round in flight while another starts.
    var hold: (@Sendable () async -> Void)?
    /// Set, the next `events` answers the whole list from the start with a cursor of 0, as a reader that was behind would.
    var rewind = false
    /// Set, every `events` answers the first page from the start with a cursor of 0, whatever was asked; it gives up after 20 asks, so a
    /// reader that never stops fails a test instead of hanging it.
    var stale = false

    func agents() async throws -> [ChatAgent] { [] }
    func open(plan: SessionPlan) async throws -> String { "" }
    func retryPreparation(_ id: String) async throws {
        retried += 1
        if let refusePreparation { throw refusePreparation }
        preparation = .running
    }
    func cancelPreparation(_ id: String) async throws -> SessionPlan? {
        cancelled += 1
        if let refusePreparation { throw refusePreparation }
        return cancelPlan
    }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived: Bool) async throws -> [SessionRecord] {
        listed.append(archived)
        guard archived == archivedSession else { return [] }
        let json = #"{"id":"s","agent":"claude","harness":"claude","folder":"/x","state":"idle","createdAt":1,"lastActiveAt":1,"archived":\#(archived),"live":\#(live && archived == false)}"#
        return [try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))]
    }
    /// What the summary of an `events` reply says of the session, when the host does: as it is, an archived session that was resumed says `live`.
    private var facts: SessionFacts? {
        summaryHasLive ? SessionFacts(agent: "claude", archived: archivedSession, live: live, background: background, baseFolder: baseFolder, parentSessionId: parentSessionId, title: title, clearedWork: work?.cleared.count) : nil
    }
    func resume(_ id: String) async throws {
        resumed += 1
        if let refusing { throw refusing }
    }
    /// Runs before a message is taken: it can wait, or throw what the host refuses with.
    var onSend: (() async throws -> Void)?
    func send(_ id: String, _ text: String) async throws {
        try await onSend?()
        sent.append(text)
    }
    func interrupt(_ id: String) async throws { interrupts += 1 }
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    var changes: [String] = []
    func setOption(_ id: String, option: String, value: String) async throws { changes.append("\(option)=\(value)") }
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func stopTask(_ id: String, task: String) async throws {
        stopped.append("\(id) \(task)")
        if let refusingStopTask { throw refusingStopTask }
        if let refusing = refusingTasks[task] { throw refusing }
    }
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents {
        asked.append((after, limit))
        if let failing { throw failing }
        if let wait = hold {
            hold = nil
            await wait()
        }
        if stale {
            if asked.count > 20 { throw ControlError.closed }
            return ChatEvents(events: Array(events.prefix(limit)), cursor: 0, streaming: streaming, state: state, turn: turn, options: options, commands: commands, preparation: preparation, facts: facts, progress: progress, dbId: dbId)
        }
        if rewind {
            rewind = false
            return ChatEvents(events: Array(events.prefix(limit)), cursor: 0, streaming: streaming, state: state, turn: turn, options: options, commands: commands, preparation: preparation, facts: facts, progress: progress, dbId: dbId)
        }
        let page = Array(events.filter { $0.id > after }.prefix(limit))
        // as the service answers: with nothing after `after`, the newest event the session has when that is below it
        return ChatEvents(events: page, cursor: page.last?.id ?? min(after, events.last?.id ?? 0), streaming: streaming, state: state, turn: turn, pending: pending, options: options, commands: commands, preparation: preparation, facts: facts, progress: progress, dbId: dbId)
    }

    func eventsBefore(_ id: String, before: Int?, limit: Int) async throws -> ChatEvents {
        tails.append((before, limit))
        if let failing { throw failing }
        if let wait = hold {
            hold = nil
            await wait()
        }
        let older = events.filter { $0.id < (before ?? .max) }
        let page = Array(older.suffix(limit))
        return ChatEvents(events: page, cursor: page.last?.id ?? 0, streaming: streaming, state: state, turn: turn, pending: pending, options: options, commands: commands, preparation: preparation, facts: facts, progress: progress, more: older.count > page.count, dbId: dbId)
    }
}

@MainActor @Test func theAnswerBeingWrittenIsKeptByApprovalUntilTheApprovalIsGone() async {
    let host = ScriptedHost()
    host.pending = ["a", "b"]
    let suite = "carrier.tests.answers.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    let key = SessionKey(thisMac: suite)
    let memory = OptionsMemory.stored(in: defaults)
    defer {
        defaults.removePersistentDomain(forName: suite)
        memory.saveUnsent(key, Unsent())
    }
    let first = ConversationModel(hosts: { _ in host }, key: key, log: { _ in }, memory: memory)
    await first.poll()
    let a = ApprovalAnswer(step: 1, picked: [0: [2], 1: [0, 1]], own: [0: "mine"])
    let b = ApprovalAnswer(picked: [0: [0]])
    first.answerDrafts["a"] = a
    first.answerDrafts["b"] = b

    let back = ConversationModel(hosts: { _ in host }, key: key, log: { _ in }, memory: memory)
    #expect(back.answerDrafts == ["a": a, "b": b])

    host.failing = ControlError.closed
    await back.poll()
    #expect(back.answerDrafts == ["a": a, "b": b])

    host.failing = nil
    host.pending = ["b"]
    await back.poll()
    #expect(back.answerDrafts == ["b": b])
    #expect(ConversationModel(hosts: { _ in host }, key: key, log: { _ in }, memory: memory).answerDrafts == ["b": b])
}

private func say(_ id: Int) -> ChatEvent { ChatEvent(id: id, at: id, kind: "assistant", text: "m\(id)") }

@MainActor @Test func thePollAsksByCursorInPagesOfAtMost200AndStopsAtANonFullPage() async {
    let host = ScriptedHost()
    host.events = (1...450).map(say)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    // a session the model holds nothing of is opened from its tail, in one request
    #expect(host.tails.map(\.limit) == [200] && host.tails[0].before == nil && host.asked.isEmpty)
    #expect(model.cursor == 450 && model.rows.count == 200 && model.loaded)
    // the next round asks from the cursor and finds only what is new
    host.events.append(say(451))
    await model.poll()
    #expect(host.asked.map(\.after) == [450] && model.rows.count == 201)
    // a page that is exactly full is followed by one more, which is empty
    host.events += (452...651).map(say)
    await model.poll()
    #expect(model.cursor == 651 && host.asked.suffix(2).map(\.after) == [451, 651] && host.asked.allSatisfy { $0.limit == 200 })
}

// A project deleted from disk leaves its idle sessions as history: a notice says their folder is gone and a send is refused (docs/adr/0040).

@MainActor @Test func aQueuedMessageComesBackToTheBoxWhenTheFolderIsDeletedBeforeItIsSent() async {
    let host = ScriptedHost()
    host.state = .idle
    host.baseFolder = "/projects/gone"
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, folderExists: { $0 != "/projects/gone" })
    model.queued = "hello"
    model.draft = "typing"
    await model.poll()
    #expect(model.folderGone && model.refusal == .folderGone && model.queued == nil && model.draft == "hello\ntyping")
    #expect(host.sent.isEmpty)
}

@MainActor @Test func anIdleSessionWhoseFolderWasDeletedSaysSoAndRefusesASendWithoutAskingTheHost() async {
    let host = ScriptedHost()
    host.state = .idle
    host.live = false
    host.baseFolder = "/projects/gone"
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, folderExists: { $0 != "/projects/gone" })
    await model.poll()
    #expect(model.folderGone)
    model.draft = "hello"
    await model.submit()
    #expect(model.refusal == .folderGone && model.draft == "hello")
    // nothing reached the host: not a resume, not a send
    #expect(host.sent.isEmpty && host.resumed == 0)
    #expect(folderGoneNotice(bundle: english.bundle, locale: english.locale).title.contains("folder was deleted"))
}

// A provider run is a child session: the host's summary names its parent, which is how the box gives way to the read-only note and its way back.

@MainActor @Test func aProviderRunKnowsItsParentAndAnyOtherSessionHasNone() async {
    let host = ScriptedHost()
    host.parentSessionId = "parent"
    let run = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await run.poll()
    #expect(run.parentId == "parent")
    host.parentSessionId = nil
    let plain = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await plain.poll()
    #expect(plain.parentId == nil)
}

@MainActor @Test func aProviderRunTakesNothingFromThePerson() async {
    let host = ScriptedHost()
    host.parentSessionId = "parent"
    host.title = "Review the diff"
    host.state = .working
    host.turn = true
    let run = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await run.poll()
    #expect(run.takesMessages == false && run.hostTitle == "Review the diff")
    run.draft = "hello"
    await run.submit()
    await run.retry()
    await run.continueTurn()
    #expect(host.sent.isEmpty && run.queued == nil && host.interrupts == 0)
    host.parentSessionId = nil
    let plain = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await plain.poll()
    #expect(plain.takesMessages)
    await plain.continueTurn()
    #expect(host.sent == ["Continue"])
}

@MainActor @Test func aSessionOfAnotherHostIsNeverJudgedByThisMacsDisk() async {
    let host = ScriptedHost()
    host.state = .idle
    host.baseFolder = "/Users/someone-else/project"
    // the path is not on this Mac, and that says nothing about the host the session lives on
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(host: "2F4C1A9E-0000-4000-8000-000000000001", id: "s"), log: { _ in }, folderExists: { _ in false })
    await model.poll()
    #expect(model.folderGone == false)
}

@MainActor @Test func theStreamingTextIsTheMessageInProgressAndGoesWhenTheMessageIsStored() async {
    let host = ScriptedHost()
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hi")]
    host.streaming = "Hel"
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    // the row of the message being written holds no text: it is `streamed`
    #expect(texts(model.rows) == ["user: hi", "agent…: "] && model.streamed.text == "Hel")
    host.streaming = "Hello there"
    await model.poll()
    #expect(texts(model.rows) == ["user: hi", "agent…: "] && model.streamed.text == "Hello there")
    host.events.append(ChatEvent(id: 2, at: 2, kind: "assistant", text: "Hello there"))
    host.streaming = ""
    await model.poll()
    #expect(texts(model.rows) == ["user: hi", "agent: Hello there"] && model.streamed.text.isEmpty)
}

@MainActor @Test func runWaitsAsLongAsWhoIsLookingAndWhatTheAgentDoesCallFor() async {
    func record(viewing: Viewing, host: ScriptedHost, rounds: Int, between: @MainActor @escaping (Int) -> Void = { _ in }) async -> [Double] {
        var seconds: [Double] = []
        let model = ConversationModel(
            hosts: { _ in host }, key: SessionKey(thisMac: "s"), sleep: { duration in
                seconds.append(Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18)
                if seconds.count == rounds { throw CancellationError() }
                between(seconds.count)
            }, log: { _ in }, viewing: viewing
        )
        await model.run()
        return seconds
    }
    let pace = PollPace()
    func viewing(_ appActive: Bool, _ windowShown: Bool, asleep: Bool = false) -> Viewing {
        let viewing = Viewing()
        viewing.update(appActive: appActive, windowShown: windowShown, asleep: asleep, lowPower: false, pace: pace)
        return viewing
    }

    // idle: every 2 s in front, every 5 s with the window on screen behind another app
    #expect(await record(viewing: viewing(true, true), host: ScriptedHost(), rounds: 2) == [2, 2])
    #expect(await record(viewing: viewing(false, true), host: ScriptedHost(), rounds: 2) == [5, 5])
    // hidden or asleep: not asking, which is a wait of the ceiling and no more
    #expect(await record(viewing: viewing(true, false), host: ScriptedHost(), rounds: 2) == [conversationPause, conversationPause])
    #expect(await record(viewing: viewing(true, true, asleep: true), host: ScriptedHost(), rounds: 1) == [conversationPause])
    // a turn that runs: every 250 ms
    let working = ScriptedHost()
    working.state = .working
    #expect(await record(viewing: viewing(true, true), host: working, rounds: 3) == [0.25, 0.25, 0.25])
    #expect(await record(viewing: viewing(false, true), host: working, rounds: 1) == [0.25])
    // subagents that run with no turn open keep the fast pace
    let subagents = ScriptedHost()
    (subagents.state, subagents.turn) = (.working, false)
    #expect(await record(viewing: viewing(true, true), host: subagents, rounds: 2) == [0.25, 0.25])
    // the message in progress is a turn that runs too, and so is a preparation under way
    let streaming = ScriptedHost()
    streaming.streaming = "writing"
    #expect(await record(viewing: viewing(true, true), host: streaming, rounds: 1) == [0.25])
    let preparing = ScriptedHost()
    preparing.preparation = .running
    #expect(await record(viewing: viewing(true, true), host: preparing, rounds: 1) == [0.25])
}

@MainActor @Test func aHostThatDoesNotAnswerIsAskedLessAndLessOftenAndTheNormalPaceComesBackWithTheFirstAnswer() async {
    let host = ScriptedHost()
    host.failing = ControlError.closed
    let viewing = Viewing()
    viewing.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: PollPace())
    var seconds: [Double] = []
    let model = ConversationModel(
        hosts: { _ in host }, key: SessionKey(thisMac: "s"), sleep: { duration in
            seconds.append(Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18)
            if seconds.count == 3 { host.failing = nil }
            if seconds.count == 5 { throw CancellationError() }
        }, log: { _ in }, viewing: viewing
    )
    await model.run()
    #expect(seconds == [0.5, 1, 2, 2, 2])
}

@MainActor @Test func cancellingRunEndsItAtOnceEvenInTheLongWaitOfAHiddenWindow() async {
    let host = ScriptedHost()
    // not told it is on screen, it is hidden: the wait is the pause of 30 seconds, in the model's own nap
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, viewing: Viewing())
    let running = Task { await model.run() }
    while host.asked.isEmpty && host.tails.isEmpty { await Task.yield() }
    try? await Task.sleep(for: .milliseconds(50))
    let started = ContinuousClock.now
    running.cancel()
    await running.value
    // the pause it would otherwise sit through is 30 seconds; a suite that starts thousands of tests at once can stall the pool for a good part of that
    #expect(ContinuousClock.now - started < .seconds(25))
}

@MainActor @Test func aChangeOfWhoIsLookingCutsTheWaitShortOnlyWhileTheModelRuns() async {
    let host = ScriptedHost()
    let viewing = Viewing()
    let pace = PollPace()
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), sleep: { _ in try await Task.sleep(for: .seconds(3600)) }, log: { _ in }, viewing: viewing)
    // not running: nobody watches, so nobody wakes it
    viewing.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: pace)
    #expect(model.nap.wakes == 0)
    let running = Task { await model.run() }
    while host.asked.isEmpty && host.tails.isEmpty { await Task.yield() }
    viewing.update(appActive: true, windowShown: false, asleep: false, lowPower: false, pace: pace)
    // the wake comes from a task of the main actor that the change started
    for _ in 0..<3000 where model.nap.wakes == 0 { try? await Task.sleep(for: .milliseconds(10)) }
    #expect(model.nap.wakes == 1)
    // and it is armed again for the next change
    viewing.update(appActive: false, windowShown: true, asleep: false, lowPower: false, pace: pace)
    for _ in 0..<3000 where model.nap.wakes == 1 { try? await Task.sleep(for: .milliseconds(10)) }
    #expect(model.nap.wakes == 2)
    running.cancel()
    await running.value
    // and it stops watching with the task: a change after that wakes no one
    let after = model.nap.wakes
    viewing.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: pace)
    try? await Task.sleep(for: .milliseconds(100))
    #expect(model.nap.wakes == after)
}

private let build = BackgroundTask(id: "p1", kind: "local_bash", description: "pnpm build", agentWork: false)
private let watch = BackgroundTask(id: "p2", kind: "local_bash", description: "", agentWork: false)
private let review = BackgroundTask(id: "a1", kind: "local_agent", description: "Review the diff")

/// A turn of the main agent with a subagent s1 (taskId t-s1, running) that launched the subagent n1; two processes ended (one the main agent's, one s1's).
private let scopedEvents: [ChatEvent] = [
    ChatEvent(id: 1, at: 1_000, kind: "user", text: "go"),
    ChatEvent(id: 2, at: 1_100, kind: "tool_start", callId: "s1", tool: "Agent", arg: "{}"),
    ChatEvent(id: 3, at: 1_200, kind: "task", text: "First", callId: "s1", taskId: "t-s1", state: "started", agentType: "Explore"),
    ChatEvent(id: 4, at: 1_300, kind: "task", text: "Nested", callId: "n1", parentCallId: "s1", taskId: "t-n1", state: "started", agentType: "Explore"),
    ChatEvent(id: 5, at: 1_400, kind: "process", text: "swift build", taskId: "p1", state: "completed", ms: 400, taskType: "local_bash"),
    ChatEvent(id: 6, at: 1_500, kind: "process", text: "rg Radius", taskId: "p2", state: "failed", ms: 90, taskType: "local_bash", parentTaskId: "t-s1"),
]
private let mainProcess = BackgroundTask(id: "b1", kind: "local_bash", description: "pnpm dev", agentWork: false)
private let subagentProcess = BackgroundTask(id: "b2", kind: "local_bash", description: "tail -f log", agentWork: false, parentTaskId: "t-s1")
private let strayProcess = BackgroundTask(id: "b3", kind: "local_bash", description: "sleep 60", agentWork: false, parentTaskId: "t-unknown")

@MainActor @Test func clearHidesTheFinishedOfTheOpenViewOnlyAndTheProcessEventsStayOutOfTheFeed() async {
    let host = ScriptedHost()
    host.events = scopedEvents + [ChatEvent(id: 7, at: 1_600, kind: "task", callId: "s1", taskId: "t-s1", state: "completed", ms: 400)]
    host.background = [mainProcess]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    // a process event is not drawn in the conversation
    #expect(model.rows.allSatisfy { if case .tools(_, let group) = $0 { group.calls.isEmpty } else { true } })
    #expect(model.subagents.counts == BackgroundCounts(running: 0, finished: 1))
    model.clearFinishedSubagents()
    #expect(model.subagents.subagents.isEmpty && model.processesCard?.ended.map(\.id) == ["p1"])
    model.clearEndedProcesses()
    #expect(model.processesCard?.counts == BackgroundCounts(running: 1, finished: 0))
    // what was cleared stays hidden through the next poll, and no request went to the host
    await model.poll()
    #expect(model.subagents.subagents.isEmpty && model.processesCard?.ended.isEmpty == true && host.stopped.isEmpty)
    // the cleared ones of the main agent's view are not the subagent's: its own ended process is still there
    model.show(subagent: "s1")
    #expect(model.processesCard?.ended.map(\.id) == ["p2"])
    model.clearEndedProcesses()
    #expect(model.processesCard == nil || model.processesCard?.ended.isEmpty == true)
}

@MainActor @Test func theListsCountWhatEndedBeforeTheEventsHeldAndClearIsKeptByTheHost() async {
    let host = ScriptedHost()
    let all = scopedEvents + [
        ChatEvent(id: 7, at: 1_600, kind: "task", callId: "s1", taskId: "t-s1", state: "completed", ms: 400),
        ChatEvent(id: 8, at: 1_700, kind: "task", text: "Late", callId: "s3", taskId: "t-s3", state: "started", agentType: "Explore"),
        ChatEvent(id: 9, at: 1_800, kind: "turn_end", outcome: "ok"),
        ChatEvent(id: 10, at: 1_900, kind: "process", text: "old", taskId: "p0", state: "completed", ms: 1, taskType: "local_bash"),
        ChatEvent(id: 11, at: 2_000, kind: "user", text: "more"),
        ChatEvent(id: 12, at: 2_100, kind: "task", callId: "s3", taskId: "t-s3", state: "completed", ms: 300),
        ChatEvent(id: 13, at: 2_200, kind: "process", text: "new", taskId: "p3", state: "completed", ms: 1, taskType: "local_bash"),
    ]
    host.events = Array(all[10...])
    host.work = EndedWork(events: all.filter { ["task", "process"].contains($0.kind) }, cleared: ["p0"])
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.processesCard?.ended.map(\.id) == ["p3", "p1"])
    #expect(model.subagents.finished.map(\.id) == ["s3", "s1"] && model.subagents.finished.first?.title == "Late" && model.subagents.finished.first?.startedAt == 1_700)
    #expect(model.rows.contains { $0.id == "e11" } && model.rows.count == chatFeed(host.events, working: false).count)
    model.show(subagent: "s1")
    #expect(model.openSubagent?.header.title == "First" && model.processesCard?.ended.map(\.id) == ["p2"])
    model.show(subagent: nil)
    model.clearEndedProcesses()
    #expect(model.processesCard == nil)
    for _ in 0..<100 where host.clearedOnHost.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
    #expect(host.clearedOnHost == [["p3", "p1"]])
}

@MainActor @Test func stopAllOfTheSubagentsListStopsEachRunningOneOfTheViewThroughStopTask() async {
    let host = ScriptedHost()
    host.events = scopedEvents + [ChatEvent(id: 7, at: 1_600, kind: "task", text: "Second", callId: "s2", taskId: "t-s2", state: "started", agentType: "Explore")]
    host.state = .working
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    await model.stopSubagents()
    // the main agent's two, not the one s1 launched, and no interrupt
    #expect(host.stopped == ["s t-s1", "s t-s2"] && host.interrupts == 0)
}

@MainActor @Test func stopAllKeepsTheRefusalOfAProcessThatDidNotStopWhenALaterOneStopsCleanly() async {
    let host = ScriptedHost()
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hi")]
    host.background = [build, watch]
    host.refusingTasks["p1"] = ControlError.remote(Refusal(code: "session.task.notRunning", text: "That task is not running"))
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    await model.stopProcesses()
    // the first is refused and the second stops: the second's success does not take the banner of the first away
    #expect(host.stopped == ["s p1", "s p2"] && model.refusal?.code == "session.task.notRunning")
    // and with all of them stopping, a refusal from before is cleared as any stop does
    host.refusingTasks = [:]
    await model.stopProcesses()
    #expect(model.refusal == nil)
}

@MainActor @Test func aSessionThatIsNotLiveIsClosedAndASendResumesItAndContinueSendsContinue() async throws {
    let host = ScriptedHost()
    host.live = false
    host.events = try golden("stopped").events
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.live == false && model.agent == "claude")
    await model.continueTurn()
    #expect(host.resumed == 1 && host.sent == ["Continue"] && model.refusal == nil)
    host.live = true
    await model.poll()
    #expect(model.live)
}

@MainActor @Test func aRefusedSendKeepsTheMessageForTryAgainAndTryAgainSendsTheLastMessageWhenTheTurnFailed() async throws {
    let host = ScriptedHost()
    host.live = false
    host.refusing = .remote(.words("Claude is not logged in; run \"claude\" once to log in"))
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hello")]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    model.draft = "hello again"
    await model.submit()
    #expect(model.refusal?.text == "Claude is not logged in; run \"claude\" once to log in" && model.refusedText == "hello again" && model.draft == "hello again")
    // signed in now: Try again sends the refused message, not the box's
    host.refusing = nil
    await model.retry()
    #expect(host.sent == ["hello again"] && model.refusal == nil && model.refusedText == nil)
    // a failed turn has no refused message: Try again sends the person's last one
    host.events += [ChatEvent(id: 2, at: 2, kind: "error", text: "boom"), ChatEvent(id: 3, at: 3, kind: "turn_end", outcome: "error")]
    await model.poll()
    await model.retry()
    #expect(host.sent == ["hello again", "hello"])
}

@Test @MainActor func theAnswerRowsButtonSendsTheAnswerAsAMessageOfThePersonAndAHostRefusalIsSaid() async {
    let host = ScriptedHost()
    host.live = false
    host.events = [
        ChatEvent(id: 1, at: 1, kind: "handback", outcome: "failed", session: "s2", title: "Docs", run: false, answer: "It stopped: not logged in"),
        ChatEvent(id: 2, at: 2, kind: "notice", text: "ended", code: "session.notice.createdFailed", session: "s2"),
    ]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    guard case .handedBack(_, let back)? = model.rows.first else { Issue.record("no answer row"); return }
    #expect(back.reading == .unread)
    host.refusing = .remote(.words("Claude is not logged in"))
    await model.readAnswer(back)
    // the host refused: the row goes back to the button
    #expect(host.sent.isEmpty && model.refusal?.text == "Claude is not logged in" && model.answersAsked.isEmpty)
    host.refusing = nil
    await model.readAnswer(back)
    #expect(host.sent == [back.message()] && model.refusal == nil && model.answersAsked == ["s2"])
    // pressed again before the host stored it, nothing more is sent
    await model.readAnswer(back)
    #expect(host.sent.count == 1)
    // the host stores it as a message of the person and the row says it was sent
    host.events += [ChatEvent(id: 3, at: 3, kind: "user", text: back.message())]
    await model.poll()
    guard case .handedBack(_, let sent)? = model.rows.first else { Issue.record("no answer row"); return }
    #expect(sent.reading == .sent)
}

@Test @MainActor func theAnswerRowsButtonSendsNothingWhileATurnIsOpenAndAnUnrelatedRefusalDoesNotTakeItBack() async {
    let host = ScriptedHost()
    host.events = [
        ChatEvent(id: 1, at: 1, kind: "handback", outcome: "ok", session: "s2", title: "Docs", run: false, answer: "Done"),
        ChatEvent(id: 2, at: 2, kind: "notice", text: "ended", code: "session.notice.createdFinished", session: "s2"),
    ]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    guard case .handedBack(_, let back)? = model.rows.first else { Issue.record("no answer row"); return }
    model.queued = "held for later"
    model.busy = true
    await model.readAnswer(back)
    // the composer's held message is not replaced and the answer is not sent into the open turn
    #expect(host.sent.isEmpty && model.queued == "held for later" && model.answersAsked.isEmpty)
    model.busy = false
    model.queued = nil
    await model.readAnswer(back)
    #expect(host.sent == [back.message()] && model.answersAsked == ["s2"])
    // a refusal of something else, later, leaves the row as sent
    model.refusal = .hostNotAnswering
    #expect(model.answersAsked == ["s2"])
}

// MARK: the steps of a preparation

private func step(_ id: Int, _ step: String, _ status: String, _ detail: String? = nil) -> ChatEvent {
    ChatEvent(id: id, at: id, kind: "step", status: status, step: step, detail: detail)
}

private func actionStep(_ id: Int, _ name: String, _ when: String, _ status: String, _ detail: String? = nil) -> ChatEvent {
    ChatEvent(id: id, at: id, kind: "step", status: status, step: "action", detail: detail, action: name, when: when)
}

@Test func eachActionIsARowOfItsOwnNamedByItsTitleWithTheTerminalIconAndTheOtherStepsHaveNone() {
    let rows = preparationSteps(
        [step(1, "clone", "done"), actionStep(2, "Install", "afterClone", "running"), actionStep(3, "Install", "afterClone", "done"), step(4, "worktree", "done"),
         actionStep(5, "Install", "newWorktree", "running"), actionStep(6, "Copy env", "newWorktree", "failed", "Copy env failed with exit code 1: no such file")],
        progress: "resolving", bundle: english.bundle, locale: english.locale
    )
    #expect(rows.map(\.line) == ["Cloned the repository", "Ran Install", "Made the worktree", "Running Install…", "Copy env failed"])
    #expect(rows.map(\.icon) == [nil, .terminal, nil, .terminal, .terminal])
    #expect(Set(rows.map(\.id)).count == 5)
    #expect(rows[3].progress == "resolving" && rows[4].reason == "Copy env failed with exit code 1: no such file")
}

@MainActor @Test func theModelScopesTheStepsToTheRestoreWhenTheSessionIsNotPreparingButItsPreparationRuns() async {
    let host = ScriptedHost()
    host.preparation = .running
    host.events = [step(1, "agent", "done"), step(2, "message", "done"), say(3), step(4, "worktree", "running")]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.steps.map(\.line) == ["Making the worktree…"])
    host.events += [step(5, "worktree", "done"), actionStep(6, "Install", "newWorktree", "running")]
    await model.poll()
    #expect(model.steps.map(\.line) == ["Made the worktree", "Running Install…"])
    // the group is its own, after the message that brought the folder back (the last one), and not under the first message of the session
    let rows: [FeedRow] = [.user(id: "e0", text: "first"), .user(id: "e3", text: "come back")]
    #expect(model.groups.map(\.live) == [false, true] && model.groups.map { preparationGroupPlace(of: $0, in: rows) } == [.after("e0"), .after("e3")])
}

// The host stores the `user` event after the clone, worktree and agent steps and before the message one, so by id the steps sit above the message.
private let hostOrder = [step(1, "clone", "done"), step(2, "worktree", "done"), step(3, "agent", "done"), ChatEvent(id: 4, at: 4, kind: "user", text: "hello"), step(5, "message", "running")]

private func groups(_ events: [ChatEvent], _ preparation: SessionRecord.Preparation?, restoring: Bool = false, complete: Bool = true) -> [PreparationGroup] {
    preparationGroups(events, preparation: preparation, restoring: restoring, complete: complete, bundle: english.bundle, locale: english.locale)
}

@Test func theGroupOfTheFirstPreparationIsPlacedAfterTheFirstUserRowWhateverTheIdsOfItsSteps() throws {
    let group = try #require(groups(hostOrder, .running).first)
    #expect(group.kind == .start)
    // the recorded message
    let recorded = chatFeed(hostOrder, bundle: english.bundle, locale: english.locale)
    #expect(preparationGroupPlace(of: group, in: recorded) == .after("e4"))
    // the app's own first-message row, before the host records it: the same place in the list
    let shown: [FeedRow] = [.user(id: "first-message", text: "hello")]
    #expect(preparationGroupPlace(of: group, in: shown) == .after("first-message"))
    // a later message does not take the group
    let later = recorded + [.user(id: "e9", text: "again")]
    #expect(preparationGroupPlace(of: group, in: later) == .after("e4"))
}

@Test func aFailedPreparationHasItsGroupUnderTheMessageToo() throws {
    let group = try #require(groups([step(1, "clone", "done"), step(2, "worktree", "failed", "no space left")], .failed).first)
    let shown: [FeedRow] = [.user(id: "first-message", text: "hello")]
    #expect(preparationGroupPlace(of: group, in: shown) == .after("first-message"))
    // a step that failed a moment before the host says the preparation did
    #expect(try #require(groups([step(1, "clone", "done"), step(2, "worktree", "failed", "no space left")], .running).first).live)
    // no message in the feed to stand under
    #expect(preparationGroupPlace(of: group, in: []) == .top)
}

@Test func thePreparationFailedWhenTheHostSaysSoAndNotWhileItRunsTheStepsAgain() {
    let rows = { (status: String) in preparationSteps([step(1, "clone", status)], bundle: english.bundle, locale: english.locale) }
    #expect(preparationFailed(rows("failed"), preparation: .failed))
    #expect(preparationFailed(rows("done"), preparation: .failed))
    #expect(preparationFailed(rows("running"), preparation: .running) == false && preparationFailed(rows("done"), preparation: .running) == false)
    // the host runs the steps again after Try again: the step that failed stays so until the first new event, and that is not a failed preparation
    #expect(preparationFailed(rows("failed"), preparation: .running) == false)
}

@Test func thereIsNoGroupWithNoStepsAndTheLiveOneIsTheRunTheHostIsOn() {
    #expect(groups([], .running).isEmpty && groups([say(1)], nil).isEmpty)
    #expect(groups(hostOrder, .running).map(\.live) == [true])
    #expect(groups(hostOrder, nil).map(\.live) == [false])
}

@Test func aForksGroupIsAtTheTopOfItsConversationWhateverTheFeedHolds() throws {
    let events = [ChatEvent(id: 1, at: 1, kind: "notice", code: "session.notice.forked"), step(2, "restore", "running")]
    let cut: FeedRow = .forked(id: "e1", from: "The task", turn: 1, filesRewound: true)
    // running, failed and folded after the answer
    for preparation in [SessionRecord.Preparation.running, .failed, nil] {
        let group = try #require(groups(events, preparation).first)
        #expect(group.kind == .fork)
        #expect(preparationGroupPlace(of: group, in: [cut]) == .top && preparationGroupPlace(of: group, in: []) == .top)
    }
}

@Test func theGroupOfARestoreFollowsTheMessageThatBroughtTheFolderBackAndNotTheFirstOne() throws {
    let events = [step(1, "agent", "done"), step(2, "message", "done"), say(3), ChatEvent(id: 5, at: 5, kind: "user", text: "come back"), step(6, "worktree", "running")]
    let all = groups(events, .running, restoring: true)
    // the first run and the restore are two groups: the first is over, the restore is the one the host is on
    #expect(all.map(\.live) == [false, true] && all[1].kind == .restore(after: 5))
    let rows: [FeedRow] = [.user(id: "e0", text: "first"), .agent(id: "e3", text: "answer", inProgress: false), .user(id: "e5", text: "come back"), .user(id: "e9", text: "later")]
    #expect(preparationGroupPlace(of: all[1], in: rows) == .after("e5"))
    #expect(preparationGroupPlace(of: all[1], in: []) == .top)
    // the restore ended and the agent answered: it stays under its own message, and a later message does not take it
    let ended = groups(events + [step(7, "worktree", "done"), say(8)], nil)
    #expect(ended.map(\.live) == [false, false] && ended[1].kind == .restore(after: 5) && ended[1].steps.map(\.line) == ["Made the worktree"])
    #expect(preparationGroupPlace(of: ended[1], in: rows) == .after("e5"))
}

@Test func theRowsAreTheStepsThatHaveStartedInTheOrderTheyFirstAppearedAndNothingIsListedAhead() {
    let started = preparationSteps([step(1, "clone", "running")], bundle: english.bundle, locale: english.locale)
    #expect(started.map(\.step) == ["clone"])
    let later = preparationSteps([step(1, "clone", "done"), step(2, "worktree", "running"), step(3, "clone", "done")], bundle: english.bundle, locale: english.locale)
    #expect(later.map(\.step) == ["clone", "worktree"] && later.map(\.status) == [.done, .running])
}

@Test func aRowIsOpenableOnlyWhileItHasAProgressLineOrAReason() {
    let rows = preparationSteps(
        [step(1, "clone", "running"), step(2, "project", "done"), step(3, "worktree", "failed", "no space left"), actionStep(4, "Install", "afterClone", "running"), step(5, "agent", "running")],
        progress: nil, bundle: english.bundle, locale: english.locale
    )
    #expect(rows.map(\.openable) == [false, false, true, false, false])
    let going = preparationSteps([step(1, "clone", "running"), step(2, "project", "done")], progress: "Receiving objects:  63% (1234/1960)", bundle: english.bundle, locale: english.locale)
    // only the step that runs has the progress line; the finished one offers nothing
    #expect(going.map(\.openable) == [true, false])
    #expect(going.last?.progress == nil && going.last?.status == .done)
    #expect(going[0].openable && going[0].progress == "Receiving objects:  63% (1234/1960)")
    #expect(progressFraction(going[0].progress) == 0.63)
}

@Test func theTimeShowsFromFiveSecondsAndTheNoticeFromTwentyInTheStepThatWaitsForTheAgentAndNeitherForAFailedOrFinishedStep() {
    #expect(stepTimerShown(.running, elapsed: 4.9) == false && stepTimerShown(.running, elapsed: 5))
    #expect(stepTimerShown(.done, elapsed: 60) == false && stepTimerShown(.failed, elapsed: 60) == false && stepTimerShown(nil, elapsed: 60) == false)
    #expect(stepSlow("message", .running, elapsed: 19.9) == false && stepSlow("message", .running, elapsed: 20))
    #expect(stepSlow("clone", .running, elapsed: 60) == false)
    #expect(stepSlow("message", .done, elapsed: 60) == false && stepSlow("message", .failed, elapsed: 60) == false)
}

@Test func theStepsStayAfterThePreparationEndedAndAnUnknownStepOrStatusDoesNotBreakTheList() {
    let events = [step(1, "agent", "done"), step(2, "message", "done")]
    #expect(preparationSteps(events, bundle: english.bundle, locale: english.locale).map(\.line) == ["Started the agent", "The agent answered"])
    #expect(preparationSteps([], bundle: english.bundle, locale: english.locale).isEmpty)
    #expect(preparationSteps([step(1, "later", "running"), step(2, "agent", "paused")], bundle: english.bundle, locale: english.locale).map(\.line) == ["Working on later…"])
}

@Test func theGroupAfterTheAnswerIsFoldedWithTheSpanOfItsEventsTimes() throws {
    // the times are the events' own, in milliseconds: from the first step to the last
    let stored = [
        ChatEvent(id: 1, at: 1_000, kind: "step", status: "done", step: "clone"), ChatEvent(id: 2, at: 4_000, kind: "step", status: "done", step: "worktree"),
        ChatEvent(id: 3, at: 9_500, kind: "step", status: "done", step: "agent"), ChatEvent(id: 4, at: 9_600, kind: "user", text: "hello"),
        ChatEvent(id: 5, at: 12_000, kind: "step", status: "done", step: "message"), ChatEvent(id: 6, at: 15_000, kind: "assistant", text: "done"),
    ]
    let group = try #require(groups(stored, nil).first)
    #expect(group.live == false && group.ms == 11_000 && group.steps.map(\.status) == [.done, .done, .done, .done])
    #expect(formatCallDuration(try #require(group.ms)) == "11 s")
    // a run of one event has no span to say
    #expect(groups([step(1, "clone", "done")], nil).first?.ms == nil)
}

@Test func aHistoryLoadedOnlyFromTheMiddleDrawsNoGroupOfTheFirstPreparation() {
    // the events cut at the first message: only the step that follows it is held
    let cut = [ChatEvent(id: 4, at: 4, kind: "user", text: "hello"), step(5, "message", "done"), say(6)]
    #expect(groups(cut, nil, complete: false).isEmpty)
    #expect(groups(cut, nil, complete: true).map(\.steps.count) == [1])
    // a restore is held whole, and a preparation that goes on shows whatever the host is on
    let restored = cut + [ChatEvent(id: 7, at: 7, kind: "user", text: "again"), step(8, "worktree", "done")]
    #expect(groups(restored, nil, complete: false).map(\.kind) == [.restore(after: 7)])
    #expect(groups([cut[0], step(5, "clone", "running")], .running, complete: false).map(\.live) == [true])
}

// MARK: what the reviewer of the epic found

@Test func aFirstMessageThatEndsInErrorKeepsItsPreparationInOneGroupAndItsRetryToo() throws {
    // the host stores the errored `turn_end` and only then fails the `message` step
    let errored = hostOrder + [
        ChatEvent(id: 6, at: 6, kind: "error", text: "boom"), ChatEvent(id: 7, at: 7, kind: "turn_end", outcome: "error"),
        step(8, "message", "failed", "The agent ended with an error before it answered"),
    ]
    let failed = groups(errored, .failed)
    #expect(failed.count == 1 && failed[0].kind == .start && failed[0].live)
    #expect(failed[0].steps.map(\.step) == ["clone", "worktree", "agent", "message"] && failed[0].steps.last?.status == .failed && failed[0].steps.last?.reason != nil)
    #expect(preparationFailed(failed[0].steps, preparation: .failed))
    // the same with only the turn's end before the failed step
    #expect(groups(errored.filter { $0.kind != "error" }, .failed).map(\.live) == [true])
    // Try again: the new steps go on with the first preparation and are not a restore
    let retrying = errored + [step(9, "agent", "running"), step(10, "agent", "done"), step(11, "message", "running")]
    let going = groups(retrying, .running)
    #expect(going.count == 1 && going[0].kind == .start && going[0].live && going[0].steps.last?.status == .running)
    let answered = groups(retrying + [step(12, "message", "done"), say(13)], nil)
    #expect(answered.count == 1 && answered[0].kind == .start && answered[0].live == false && answered[0].steps.map(\.status) == [.done, .done, .done, .done])
    // an errored turn after the agent answered still ends the run, so a restore after it is a group of its own
    let later = groups(hostOrder + [step(6, "message", "done"), ChatEvent(id: 7, at: 7, kind: "turn_end", outcome: "error"), ChatEvent(id: 8, at: 8, kind: "user", text: "again"), step(9, "worktree", "done")], nil)
    #expect(later.map(\.kind) == [.start, .restore(after: 8)])
}

@Test func aFileLeftOutOfASnapshotInAnOrdinarySessionDoesNotMakeItsFirstPreparationAFork() throws {
    let leftOut = ChatEvent(id: 6, at: 6, kind: "notice", code: "session.notice.leftOutOfSnapshot")
    let events = hostOrder + [step(6, "message", "done"), say(7), leftOut]
    let group = try #require(groups(events, nil).first)
    #expect(group.kind == .start)
    #expect(preparationGroupPlace(of: group, in: chatFeed(events, bundle: english.bundle, locale: english.locale)) == .after("e4"))
    // a fork's own notices still do
    for code in ["session.notice.forked", "session.notice.forkedWithoutFiles", "session.notice.forkedByHandoff", "session.notice.forkLeftOut"] {
        #expect(groups([ChatEvent(id: 1, at: 1, kind: "notice", code: code), step(2, "agent", "done")], nil).first?.kind == .fork)
    }
}

@MainActor @Test func aSessionThatLeftAFileOutOfItsSnapshotIsNotAForkWhenItsWorktreeComesBack() async {
    let host = ScriptedHost()
    host.preparation = .running
    host.events = [step(1, "agent", "done"), step(2, "message", "done"), say(3), ChatEvent(id: 4, at: 4, kind: "notice", code: "session.notice.leftOutOfSnapshot"), step(5, "worktree", "running")]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.preparingFork == false)
}

private let firstAnswered = [step(1, "agent", "done"), step(2, "message", "done"), say(3), ChatEvent(id: 4, at: 4, kind: "user", text: "come back")]

@Test func aRestoreThatStoppedIsNotFoldedAsPreparedAndShowsItsStoppedStepAsFailed() throws {
    // the host dropped the restore (cancelled): the action it was running stays running, and the host says no preparation
    let cancelled = groups(firstAnswered + [step(5, "worktree", "done"), actionStep(6, "Install", "newWorktree", "running")], nil)
    #expect(cancelled.map(\.live) == [false, false] && cancelled.map(\.stopped) == [false, true])
    #expect(cancelled[1].kind == .restore(after: 4) && cancelled[1].steps.map(\.status) == [.done, .failed])
    // a failed action, or the worktree that could not come back
    let failed = groups(firstAnswered + [step(5, "worktree", "done"), actionStep(6, "Install", "newWorktree", "failed", "exit code 1")], nil)
    #expect(failed[1].stopped && failed[1].steps.last?.reason == "exit code 1")
    #expect(groups(firstAnswered + [step(5, "worktree", "failed", "no space left")], nil)[1].stopped)
    // one that finished, or the answered first preparation, is prepared
    let done = groups(firstAnswered + [step(5, "worktree", "done"), actionStep(6, "Install", "newWorktree", "done"), say(7)], nil)
    #expect(done.map(\.stopped) == [false, false])
    // a failed action the person removed from the project before trying again: the log ends done
    let healed = groups([step(1, "clone", "done"), actionStep(2, "Install", "afterClone", "failed", "x"), step(3, "agent", "done"), ChatEvent(id: 4, at: 4, kind: "user", text: "hi"), step(5, "message", "done"), say(6)], nil)
    #expect(healed.map(\.stopped) == [false])
    // the one the host is on is the live one, never stopped
    #expect(groups(firstAnswered + [step(5, "worktree", "running")], .running, restoring: true).map(\.stopped) == [false, false])
}

@Test func aRestoreThatBeginsExactlyAtTheMessageThatBroughtTheFolderBackIsDrawnWhenTheWindowStartsThere() throws {
    let events = [ChatEvent(id: 1, at: 1, kind: "user", text: "come back"), step(2, "worktree", "done"), actionStep(3, "Install", "newWorktree", "done"), say(4)]
    let cut = groups(events, nil, complete: false)
    #expect(cut.map(\.kind) == [.restore(after: 1)] && cut[0].steps.map(\.step) == ["worktree", "action"] && cut[0].live == false)
    #expect(preparationGroupPlace(of: cut[0], in: [.user(id: "e1", text: "come back"), .agent(id: "e4", text: "m4", inProgress: false)]) == .after("e1"))
    // the steps that follow the first message are not a restore, also after a retry (which starts the agent again)
    let retried = [ChatEvent(id: 4, at: 4, kind: "user", text: "hello"), step(5, "message", "failed", "x"), step(6, "agent", "running"), step(7, "agent", "done"), step(8, "message", "done"), say(9)]
    #expect(groups(retried, nil, complete: false).isEmpty)
}

@Test func theTimeOfAGroupIsThatOfTheLastAttemptAndNotOfTheWaitBeforeTryingAgain() throws {
    func at(_ id: Int, _ at: Int, _ step: String, _ status: String) -> ChatEvent { ChatEvent(id: id, at: at, kind: "step", status: status, step: step) }
    let hour = 3_600_000
    let stored = [
        at(1, 1_000, "clone", "done"), at(2, 2_000, "worktree", "failed"),
        at(3, 3 * hour, "worktree", "running"), at(4, 3 * hour + 3_000, "worktree", "done"), at(5, 3 * hour + 5_000, "agent", "done"),
    ]
    #expect(groups(stored, nil).first?.ms == 5_000)
    // a failure that is the run's last has no new attempt yet: the span of the attempt that failed
    #expect(groups(Array(stored.prefix(2)), .failed).first?.ms == 1_000)
    // failing twice: only the last attempt counts
    let twice = stored + [at(6, 6 * hour, "message", "failed"), at(7, 6 * hour + 1_000, "message", "running"), at(8, 6 * hour + 9_000, "message", "done")]
    #expect(groups(twice, nil).first?.ms == 8_000)
}

@MainActor @Test func theModelKeepsTheStepsWhileTheHostPreparesAndAfterTheAgentAnsweredAndThinksAgainOnTheNextTurn() async {
    let host = ScriptedHost()
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    host.preparation = .running
    host.state = .preparing
    host.progress = "Receiving objects: 10%"
    host.events = [step(1, "clone", "running")]
    await model.poll()
    #expect(model.steps.map(\.status) == [.running] && model.steps.first?.progress == "Receiving objects: 10%")
    host.progress = "Receiving objects: 80%"
    await model.poll()
    #expect(model.steps.first?.progress == "Receiving objects: 80%")
    #expect(model.preparing)
    // the agent answered: the host ends the preparation and the group stays, folded, with the same rows
    host.preparation = nil
    host.progress = nil
    host.events += [step(2, "clone", "done"), step(3, "message", "done"), say(4)]
    await model.poll()
    #expect(model.steps.map(\.line) == ["Cloned the repository", "The agent answered"] && model.groups.map(\.live) == [false] && model.rows.count == 1)
    // the steps are kept but the session is not being prepared: the "thinking" row of the next turn still shows (the view asks `preparing`, not whether there are steps)
    #expect(model.preparing == false)
    host.events += [ChatEvent(id: 5, at: 5, kind: "user", text: "and now")]
    await model.poll()
    #expect(model.steps.isEmpty == false && model.preparing == false && model.groups.count == 1)
}

@MainActor @Test func theFirstMessageShowsUntilTheHostRecordsItSoAFailedStepKeepsTheText() async {
    let host = ScriptedHost()
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    model.show(firstMessage: "hello")
    #expect(model.rows == [.user(id: "first-message", text: "hello")])
    host.preparation = .failed
    host.events = [step(1, "agent", "failed", "claude is not logged in")]
    await model.poll()
    #expect(model.rows == [.user(id: "first-message", text: "hello")] && model.steps.map(\.reason) == ["claude is not logged in"])
    host.events.append(ChatEvent(id: 2, at: 2, kind: "user", text: "hello"))
    await model.poll()
    #expect(model.rows == [.user(id: "e2", text: "hello")])
}

@MainActor @Test func tryAgainAsksTheHostAndTheNextPollShowsThePreparationRunningAgain() async {
    let host = ScriptedHost()
    host.preparation = .failed
    host.events = [step(1, "agent", "failed", "claude is not logged in")]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.preparation == .failed && model.steps.map(\.status) == [.failed])
    host.events.append(step(2, "agent", "running"))
    host.state = .preparing // as the host sets it when it retries
    await model.retryPreparation()
    #expect(host.retried == 1 && model.preparation == .running && model.steps.map(\.status) == [.running] && model.preparationRefusal == nil)
}

@MainActor @Test func aRefusedTryAgainOrCancelIsSaidInWordsAndChangesNothing() async {
    let host = ScriptedHost()
    host.preparation = .running
    host.refusePreparation = .remote(.words("This session is not in a failed preparation, so there is nothing to try again"))
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    await model.retryPreparation()
    #expect(model.preparationRefusal == "This session is not in a failed preparation, so there is nothing to try again" && model.preparation == .running)
    host.refusePreparation = .remote(.words("This session is not being prepared, so there is nothing to cancel"))
    #expect(await model.cancelPreparation() == nil)
    #expect(model.preparationRefusal == "This session is not being prepared, so there is nothing to cancel")
}

@MainActor @Test func aSessionTheHostDoesNotHaveIsGoneAndTheConversationStopsReadingIt() async {
    let host = ScriptedHost()
    host.events = [say(1)]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), sleep: { _ in }, log: { _ in })
    await model.poll()
    #expect(model.loaded && model.answered && model.gone == false && model.rows.count == 1)
    // deleted from another device: what was held stays, the state says it is gone, and `run` ends instead of asking again
    host.failing = ControlError.remote(Refusal(code: "session.unknown", text: "There is no such session"))
    await model.run()
    #expect(model.gone && model.rows.count == 1 && model.failure == "There is no such session")
    let asked = host.tails.count + host.asked.count
    // a host that does not answer is not a deleted session
    let quiet = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    host.failing = ControlError.closed
    await quiet.poll()
    #expect(quiet.gone == false && quiet.failure != nil && asked > 0)
}

@MainActor @Test func cancelOfARestoreHasNoPlanAndIsNotARefusal() async {
    let host = ScriptedHost()
    host.preparation = .running
    host.cancelPlan = nil
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    #expect(await model.cancelPreparation() == nil)
    #expect(host.cancelled == 1 && model.preparationRefusal == nil)
}

// MARK: what the tools show

private func toolsFeed() -> [FeedRow] {
    func event(_ id: Int, _ kind: String, _ call: String, _ tool: String, status: String? = nil) -> ChatEvent {
        ChatEvent(id: id, at: id, kind: kind, callId: call, tool: tool, arg: "x", output: status == nil ? nil : ["out"], status: status)
    }
    return chatFeed([
        ChatEvent(id: 1, at: 1, kind: "user", text: "go"),
        event(2, "tool_start", "a", "Read"), event(3, "tool_end", "a", "Read", status: "ok"),
        event(4, "tool_start", "b", "Bash"), event(5, "tool_end", "b", "Bash", status: "err"),
        ChatEvent(id: 6, at: 6, kind: "assistant", text: "done"),
        event(7, "tool_start", "c", "Read"), event(8, "tool_end", "c", "Read", status: "ok"),
    ], bundle: english.bundle, locale: english.locale)
}

private func runs(_ rows: [FeedRow]) -> [ToolGroup] { rows.compactMap { if case .tools(_, let group) = $0 { group } else { nil } } }

// MARK: the agent's reasoning

@Test func aReasoningEventIsAThoughtOfItsRunInOrderAndAnUnknownKindFromANewerHostIsNotDrawn() throws {
    let json = """
    {"events":[
      {"id":1,"at":1,"kind":"user","text":"go"},
      {"id":2,"at":2,"kind":"reasoning","text":"Look at the file first."},
      {"id":3,"at":3,"kind":"tool_start","callId":"a","tool":"Read","arg":"x"},
      {"id":4,"at":4,"kind":"tool_end","callId":"a","tool":"Read","status":"ok","output":["out"]},
      {"id":5,"at":5,"kind":"hologram","text":"from a newer host"},
      {"id":6,"at":6,"kind":"reasoning","text":"Now answer."},
      {"id":7,"at":7,"kind":"assistant","text":"done"},
      {"id":8,"at":8,"kind":"turn_end","outcome":"ok"}
    ],"cursor":8,"streaming":{"id":0,"from":0,"text":""}}
    """
    let reply = try JSONDecoder().decode(ChatEvents.self, from: Data(json.utf8))
    #expect(reply.events[1].kind == "reasoning" && reply.events[1].text == "Look at the file first.")
    let rows = chatFeed(reply.events, bundle: english.bundle, locale: english.locale)
    #expect(texts(rows) == ["user: go", "tools: Explored | 2 thoughts · 1 file read", "agent: done", "end: 0s"])
    // the steps are in the order the agent took them, and the group is named by the first thought that started it
    let group = try #require(runs(rows).first)
    #expect(group.steps.map { if case .thought(let t) = $0 { "thought: \(t.text)" } else { "call: \($0.id)" } } == ["thought: Look at the file first.", "call: a", "thought: Now answer."])
    #expect(rows[1].id == "e2")
}

@Test func thoughtsWithNoCallAfterThemAreARunOfTheirOwnAboveTheMessageOrTheEndOfTheTurn() {
    let think = ChatEvent(id: 2, at: 2, kind: "reasoning", text: "Hm.")
    let user = ChatEvent(id: 1, at: 1, kind: "user", text: "go")
    // the message is still streaming: the thought sits above it
    #expect(texts(chatFeed([user, think], streaming: "Hel", bundle: english.bundle, locale: english.locale)) == ["user: go", "tools: Thought | 1 thought", "agent…: Hel"])
    // nothing written yet: it is the last thing
    #expect(texts(chatFeed([user, think], bundle: english.bundle, locale: english.locale)) == ["user: go", "tools: Thought | 1 thought"])
    // the message came: the thought is above it, not under it
    #expect(texts(chatFeed([user, think, ChatEvent(id: 3, at: 3, kind: "assistant", text: "done")], bundle: english.bundle, locale: english.locale)) == ["user: go", "tools: Thought | 1 thought", "agent: done"])
    // the turn failed with no message: it stays inside its turn
    let failed = [user, think, ChatEvent(id: 3, at: 3, kind: "error", text: "boom"), ChatEvent(id: 4, at: 4, kind: "user", text: "again")]
    #expect(texts(chatFeed(failed, bundle: english.bundle, locale: english.locale)) == ["user: go", "tools: Thought | 1 thought", "error: boom", "user: again"])
    // an empty thinking block draws nothing
    #expect(texts(chatFeed([user, ChatEvent(id: 2, at: 2, kind: "reasoning", text: "")], bundle: english.bundle, locale: english.locale)) == ["user: go"])
    // so does one of only blank lines, and a block with blank lines around it is shown without them
    #expect(texts(chatFeed([user, ChatEvent(id: 2, at: 2, kind: "reasoning", text: " \n\n ")], bundle: english.bundle, locale: english.locale)) == ["user: go"])
    let padded = chatFeed([user, ChatEvent(id: 2, at: 2, kind: "reasoning", text: "\n\n  Hm.\n ")], bundle: english.bundle, locale: english.locale)
    let step = runs(padded).first?.steps.first
    #expect(step.map { if case .thought(let t) = $0 { t.text } else { "" } } == "Hm.")
}

@Test func theShowReasoningSwitchTakesTheThoughtsOutAndTheHiddenToolsTakeTheCallsOutAndARunWithNothingLeftGoes() {
    let rows = chatFeed([
        ChatEvent(id: 1, at: 1, kind: "user", text: "go"), ChatEvent(id: 2, at: 2, kind: "reasoning", text: "Hm."),
        ChatEvent(id: 3, at: 3, kind: "tool_start", callId: "a", tool: "Bash", arg: "ls"), ChatEvent(id: 4, at: 4, kind: "tool_end", callId: "a", tool: "Bash", status: "ok"),
        ChatEvent(id: 5, at: 5, kind: "assistant", text: "done"),
    ], bundle: english.bundle, locale: english.locale)
    #expect(texts(visibleFeed(rows, mode: .collapsed)) == ["user: go", "tools: Worked | 1 thought · 1 command", "agent: done"])
    #expect(texts(visibleFeed(rows, mode: .collapsed, showsReasoning: false)) == ["user: go", "tools: Worked | 1 command", "agent: done"])
    #expect(texts(visibleFeed(rows, mode: .hidden)) == ["user: go", "tools: Thought | 1 thought", "agent: done"])
    #expect(texts(visibleFeed(rows, mode: .hidden, showsReasoning: false)) == ["user: go", "agent: done"])
}

// MARK: /clear

private func person(_ id: Int, _ text: String) -> ChatEvent { ChatEvent(id: id, at: id * 1000, kind: "user", text: text) }
private func turnEnd(_ id: Int, _ usage: [String: Double]?, outcome: String = "ok") -> ChatEvent { ChatEvent(id: id, at: id * 1000, kind: "turn_end", outcome: outcome, model: "claude-sonnet-5-5", usage: usage) }

@Test func aClearTheAgentAnsweredWithNothingIsADividerThatSaysWhatItFreedInPlaceOfTheEmptyTurnLine() {
    let events = [
        person(1, "hi"), say(2), turnEnd(3, ["context_tokens": 38_800, "output_tokens": 27]),
        person(4, "/clear"), turnEnd(5, ["input_tokens": 0, "output_tokens": 0]),
        person(6, "and now?"), say(7), turnEnd(8, ["context_tokens": 1_900, "output_tokens": 22]),
    ]
    let rows = texts(chatFeed(events, bundle: english.bundle, locale: english.locale))
    #expect(rows == ["user: hi", "agent: m2", "end: sonnet 5.5 · 2s · 38.8K context · 27 out", "user: /clear", "cleared: 38.8K tokens freed", "user: and now?", "agent: m7", "end: sonnet 5.5 · 2s · 1.9K context · 22 out"])
}

@Test func theContextAfterAClearIsNoneUntilAnotherTurnTellsIt() {
    let after = chatFeed([person(1, "hi"), turnEnd(2, ["context_tokens": 38_800]), person(3, "/clear"), turnEnd(4, nil)], bundle: english.bundle, locale: english.locale)
    #expect(contextUse(after) == nil)
    #expect(contextUse(chatFeed([person(1, "hi"), turnEnd(2, ["context_tokens": 38_800])], bundle: english.bundle, locale: english.locale))?.tokens == 38_800)
    // a second clear frees nothing and says so by saying nothing of it
    let twice = texts(chatFeed([person(1, "a"), turnEnd(2, ["context_tokens": 5_000]), person(3, "/clear"), turnEnd(4, nil), person(5, "/clear"), turnEnd(6, nil)], bundle: english.bundle, locale: english.locale))
    #expect(twice.filter { $0.hasPrefix("cleared") } == ["cleared: 5K tokens freed", "cleared: "])
}

@Test func onlyTheWholeClearCommandAnsweredWithNothingMakesTheDivider() {
    #expect(isClearCommand(" /clear\n") && isClearCommand("/clear now") == false && isClearCommand("please /clear") == false)
    // an answer, a failed turn or a stopped one keep their lines
    #expect(texts(chatFeed([person(1, "/clear"), say(2), turnEnd(3, ["output_tokens": 4])], bundle: english.bundle, locale: english.locale)).contains { $0.hasPrefix("cleared") } == false)
    #expect(texts(chatFeed([person(1, "/clear"), turnEnd(2, nil, outcome: "error")], bundle: english.bundle, locale: english.locale)).contains { $0.hasPrefix("cleared") } == false)
    #expect(texts(chatFeed([person(1, "/clear"), turnEnd(2, nil, outcome: "interrupted")], bundle: english.bundle, locale: english.locale)).contains { $0.hasPrefix("cleared") } == false)
    #expect(clearedFreedText(nil, bundle: english.bundle, locale: english.locale) == nil && clearedFreedText(0, bundle: english.bundle, locale: english.locale) == nil)
    #expect(clearedDetail(agent: "Lu", bundle: english.bundle, locale: english.locale).hasPrefix("The messages above stay here to read, but Lu no longer sees them"))
}

// MARK: /compact

private func compact(_ id: Int, trigger: String? = "manual", before: Double? = nil, after: Double? = nil, ms: Int? = nil, error: String? = nil) -> ChatEvent {
    ChatEvent(id: id, at: id * 1000, kind: "compact", ms: ms, trigger: trigger, before: before, after: after, error: error)
}

@Test func aCompactIsACutThatSaysTheSizesBeforeAndAfterInPlaceOfTheEmptyTurnLine() {
    let events = [
        person(1, "hi"), say(2), turnEnd(3, ["context_tokens": 142_300, "context_window": 200_000]),
        person(4, "/compact"), compact(5, before: 142_300, after: 18_400, ms: 14_000), turnEnd(6, ["input_tokens": 0, "output_tokens": 0]),
        person(7, "and now?"),
    ]
    #expect(texts(chatFeed(events, bundle: english.bundle, locale: english.locale)) == ["user: hi", "agent: m2", "end: sonnet 5.5 · 2s · 142.3K context", "user: /compact", "compacted: Context compacted | 142.3K → 18.4K tokens | −87%", "user: and now?"])
}

@Test func anAutoCompactInTheMiddleOfATurnCutsWithoutTheCommandAndTheTurnKeepsItsOwnLine() {
    let events = [person(1, "go"), say(2), compact(3, trigger: "auto", before: 181_000, after: 22_000), say(4), turnEnd(5, ["context_tokens": 25_000])]
    #expect(texts(chatFeed(events, bundle: english.bundle, locale: english.locale)) == ["user: go", "agent: m2", "compacted: Context compacted | auto · 181K → 22K tokens | −88%", "agent: m4", "end: sonnet 5.5 · 4s · 25K context"])
}

@Test func whatACompactDoesNotSayIsLeftOutAndAFailureSaysWhyAndChangesNothing() {
    #expect(Compaction(auto: false).sizes(bundle: english.bundle, locale: english.locale) == nil && Compaction(auto: false).saved == nil)
    #expect(Compaction(auto: true).sizes(bundle: english.bundle, locale: english.locale) == "auto")
    #expect(Compaction(after: 18_400).sizes(bundle: english.bundle, locale: english.locale) == "18.4K tokens left" && Compaction(before: 142_300).sizes(bundle: english.bundle, locale: english.locale) == nil)
    // the phone's line under the capsule has the sizes alone
    #expect(Compaction(auto: true, before: 369_000, after: 20_900).sizes(auto: false, bundle: english.bundle, locale: english.locale) == "369K → 20.9K tokens")
    #expect(Compaction(auto: true).sizes(auto: false, bundle: english.bundle, locale: english.locale) == nil)
    // nothing was freed: no percentage
    #expect(Compaction(before: 10_000, after: 10_000).saved == nil)
    let failed = Compaction(error: "Not enough room")
    #expect(failed.title(bundle: english.bundle, locale: english.locale) == "Compaction failed" && failed.sizes(bundle: english.bundle, locale: english.locale) == nil && failed.detail(agent: "Lu", bundle: english.bundle, locale: english.locale) == "The context is unchanged. Not enough room")
    #expect(Compaction(ms: 14_000).detail(agent: "Lu", bundle: english.bundle, locale: english.locale).hasSuffix("Took \(formatDuration(14_000))."))
    #expect(Compaction(auto: true).detail(agent: "Lu", bundle: english.bundle, locale: english.locale).hasPrefix("The context filled up, so Lu summarized"))
}

@Test func theContextAfterACompactIsWhatItLeftInTheWindowOfTheTurnsBeforeAndAFailedOneChangesNothing() {
    let before = [person(1, "hi"), turnEnd(2, ["context_tokens": 142_300, "context_window": 200_000]), person(3, "/compact")]
    #expect(contextUse(chatFeed(before + [compact(4, before: 142_300, after: 18_400), turnEnd(5, nil)], bundle: english.bundle, locale: english.locale)) == ContextUse(tokens: 18_400, window: 200_000))
    #expect(contextUse(chatFeed(before + [compact(4, error: "no room"), turnEnd(5, nil)], bundle: english.bundle, locale: english.locale))?.tokens == 142_300)
    // a summary that did not say what it left leaves nothing known, as a clear does
    #expect(contextUse(chatFeed(before + [compact(4), turnEnd(5, nil)], bundle: english.bundle, locale: english.locale)) == nil)
    // a later turn tells the context again
    #expect(contextUse(chatFeed(before + [compact(4, after: 18_400), turnEnd(5, nil), person(6, "go"), turnEnd(7, ["context_tokens": 20_000])], bundle: english.bundle, locale: english.locale))?.tokens == 20_000)
}

@Test func theContextInUseIsTheLastTurnThatToldItWithTheWindowItCameWith() {
    func end(_ usage: [String: Double]?, id: Int) -> ChatEvent { ChatEvent(id: id, at: id * 1000, kind: "turn_end", outcome: "ok", model: "m", usage: usage) }
    // Claude says it in snake case and Codex in camel case; the share is of the window the same turn reported
    let claude = chatFeed([end(["context_tokens": 50_000, "context_window": 200_000], id: 1)], bundle: english.bundle, locale: english.locale)
    #expect(contextUse(claude) == ContextUse(tokens: 50_000, window: 200_000))
    #expect(contextUse(claude)?.share == 0.25)
    #expect(contextUse(chatFeed([end(["contextTokens": 95_000, "contextWindow": 190_000], id: 1)], bundle: english.bundle, locale: english.locale))?.share == 0.5)
    // a later turn that did not tell it (cut short) leaves the one before, and the newest that did wins
    #expect(contextUse(chatFeed([end(["context_tokens": 10_000, "context_window": 100_000], id: 1), end(["output_tokens": 5], id: 2)], bundle: english.bundle, locale: english.locale))?.tokens == 10_000)
    #expect(contextUse(chatFeed([end(["context_tokens": 10_000, "context_window": 100_000], id: 1), end(["context_tokens": 40_000, "context_window": 100_000], id: 2)], bundle: english.bundle, locale: english.locale))?.tokens == 40_000)
    // without the window there is a count and no share; past it the share stops at all of it; before any turn there is nothing
    #expect(contextUse(chatFeed([end(["context_tokens": 10_000], id: 1)], bundle: english.bundle, locale: english.locale)) == ContextUse(tokens: 10_000, window: nil))
    #expect(ContextUse(tokens: 10_000).share == nil)
    #expect(ContextUse(tokens: 300_000, window: 200_000).share == 1)
    #expect(ContextUse(tokens: 1, window: 0).share == nil)
    #expect(contextUse([]) == nil)
    // the words: a window of a million is `1M`, not `1000.0k`
    #expect(ContextUse(tokens: 45_700, window: 1_000_000).text(bundle: english.bundle, locale: english.locale) == "45.7K of 1M")
    #expect(ContextUse(tokens: 45_700, window: 200_000).text(bundle: english.bundle, locale: english.locale) == "45.7K of 200K")
    #expect(ContextUse(tokens: 1_250_000, window: 1_500_000).text(bundle: english.bundle, locale: english.locale) == "1.3M of 1.5M")
    #expect(ContextUse(tokens: 900).text(bundle: english.bundle, locale: english.locale) == "900")
}

private final class Asked: @unchecked Sendable {
    private let lock = NSLock()
    private var line = ""
    var value: String {
        get { lock.withLock { line } }
        set { lock.withLock { line = newValue } }
    }
}

/// The `events` request a host got.
private func eventsRequest() async throws -> String {
    let asked = Asked()
    let server = TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":3,\"pid\":0,\"startedAt\":0}\n")
        guard let line = connection.readLine() else { return }
        asked.value = line
        connection.send("{\"id\":1,\"ok\":true,\"data\":{\"events\":[],\"cursor\":0,\"streaming\":{\"id\":0,\"from\":0,\"text\":\"\"}}}\n")
    }
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.path })
    _ = try await host.events(UUID().uuidString, after: 0, limit: 50)
    return asked.value
}

@Test func aFailedCallOpensByItselfWhileTheSwitchIsOn() {
    let calls = runs(toolsFeed()).flatMap(\.calls)
    #expect(calls.map { $0.opensByDefault(.collapsed, opensFailed: true) } == [false, true, false])
    // expanded opens everything with the switch either way, and hidden opens nothing
    #expect(calls.map { $0.opensByDefault(.expanded, opensFailed: true) } == [true, true, true])
    #expect(calls.map { $0.opensByDefault(.hidden, opensFailed: true) } == [false, false, false])
}

@Test func aCallsOutputIsCutAtTheChosenLengthAndSaysHowManyAreLeft() {
    var call = ToolCall(start: ChatEvent(id: 1, at: 1, kind: "tool_start", callId: "a", tool: "Bash", arg: "ls"))
    call.finish(ChatEvent(id: 2, at: 2, kind: "tool_end", callId: "a", tool: "Bash", output: (1...60).map { "line \($0)" }, status: "ok"))
    #expect(OutputLength.short.visible(call.output, expanded: false).hidden == 40)
    #expect(OutputLength.medium.visible(call.output, expanded: false).lines.count == 50 && OutputLength.medium.visible(call.output, expanded: false).hidden == 10)
    #expect(OutputLength.long.visible(call.output, expanded: false).hidden == 0 && OutputLength.long.visible(call.output, expanded: false).lines.count == 60)
    #expect(OutputLength.medium.visible(call.output, expanded: true).hidden == 0)
}

@Test func aPendingApprovalIsOverTheBoxAndNotInTheFeed() {
    let choices: [ChatChoice] = [.init(id: "y", label: "Allow", allow: true), .init(id: "n", label: "Deny", allow: false)]
    let ask = ChatEvent(id: 2, at: 0, kind: "approval", tool: "Bash", arg: "ls", approvalId: "p", choices: choices)
    let rows = chatFeed([ChatEvent(id: 1, at: 0, kind: "user", text: "go"), ask], pending: ["p"], bundle: english.bundle, locale: english.locale)
    #expect(pendingApprovals(rows).map(\.approvalId) == ["p"])
    #expect(texts(visibleFeed(rows, mode: .expanded)) == ["user: go"])
    // answered, it is a line in the feed and nothing waits
    let answered = chatFeed([ask, ChatEvent(id: 3, at: 0, kind: "approval_answered", approvalId: "p", choiceId: "y")], bundle: english.bundle, locale: english.locale)
    #expect(pendingApprovals(answered).isEmpty && visibleFeed(answered, mode: .expanded).count == 1)
}

@Test func aWakeHasNoLineOfItsOwnBecauseTheAnswerRowSaysTheEnd() throws {
    let wake = try JSONDecoder().decode(ChatEvent.self, from: Data(#"{"id":2,"at":0,"kind":"wake","text":"words","code":"session.notice.createdFinished","params":{"title":"Docs"}}"#.utf8))
    let rows = chatFeed([ChatEvent(id: 1, at: 0, kind: "user", text: "go"), wake, ChatEvent(id: 3, at: 0, kind: "assistant", text: "Thanks")], bundle: english.bundle, locale: english.locale)
    #expect(texts(visibleFeed(rows, mode: .expanded)) == ["user: go", "agent: Thanks"])
}

@Test func theFractionOfAClonesProgressComesFromGitsPercentage() {
    #expect(progressFraction("Receiving objects:  63% (1234/1960)") == 0.63)
    #expect(progressFraction("Resolving deltas: 100% (10/10), done.") == 1)
    #expect(progressFraction("Counting objects") == nil && progressFraction(nil) == nil && progressFraction("999%") == nil)
}

// MARK: AskUserQuestion

private let askedQuestions = """
{ "id": 1, "at": 0, "kind": "approval", "approvalId": "q1", "tool": "AskUserQuestion",
  "questions": [
    { "question": "Which auth approach?", "header": "Auth", "multiSelect": false, "options": [{ "label": "JWT", "description": "Stateless", "preview": "Bearer x" }, { "label": "Cookies", "description": "Sessions" }] },
    { "question": "Which providers?", "header": "Providers", "multiSelect": true, "options": [{ "label": "GitHub", "description": "" }, { "label": "Google", "description": "" }] }
  ],
  "choices": [{ "id": "allow", "label": "Send answers", "allow": true }, { "id": "deny", "label": "Skip", "allow": false }] }
"""

private func answered(_ json: String) throws -> ChatEvent { try JSONDecoder().decode(ChatEvent.self, from: Data(json.utf8)) }

@Test func aTableOfPipesIsOneBlockWithItsAlignmentsAndItsRowsCompleted() {
    let blocks = markdownBlocks("Intro\n\n| Team | People |\n|:---|---:|\n| **Dollar** | Alex, Pipe |\n| Markets |\n\nAfter")
    guard blocks.count == 5, case .table(let table) = blocks[2] else { Issue.record("expected one table, got \(blocks)"); return }
    #expect(table.header.map { String($0.characters) } == ["Team", "People"] && table.aligns == [.leading, .trailing])
    #expect(table.rows.map { $0.map { String($0.characters) } } == [["Dollar", "Alex, Pipe"], ["Markets", ""]])
    #expect(blocks.map { if case .table = $0 { "table" } else { "other" } } == ["other", "other", "table", "other", "other"])
    // a table still being written: the header with no separator yet is a line, and one with no rows is a table without rows
    if case .line = markdownBlocks("| a | b |")[0] {} else { Issue.record("a lone header is a line") }
    guard case .table(let early) = markdownBlocks("| a | b |\n|---|---|")[0] else { Issue.record("expected a table"); return }
    #expect(early.rows.isEmpty && early.header.count == 2)
    // a pipe inside a cell, escaped, and a line that only looks like a table
    guard case .table(let escaped) = markdownBlocks("| a |\n|---|\n| x \\| y |")[0] else { Issue.record("expected a table"); return }
    #expect(String(escaped.rows[0][0].characters) == "x | y")
    if case .line = markdownBlocks("| not | a table |\nnext line")[0] {} else { Issue.record("no separator, no table") }
}

@Test func numberedItemsQuotesAndRulesAreBlocksOfTheirOwn() {
    let blocks = markdownBlocks("1. first\n  2) second\n> quoted\n> and more\n---\n***bold*** is not a rule\n10 apples")
    func shape(_ block: MarkdownBlock) -> String {
        switch block {
        case .numbered(let level, let number, _): "numbered \(level) \(number)"
        case .quote(let inside): "quote \(inside.compactMap { if case .line(let text) = $0 { String(text.characters) } else { nil } }.joined(separator: "/"))"
        case .rule: "rule"
        case .line: "line"
        default: "other"
        }
    }
    #expect(blocks.map(shape) == ["numbered 0 1", "numbered 1 2", "quote quoted/and more", "rule", "line", "line"])
}

@Test func aTableCopiesAsTabsForASpreadsheetAndAsMarkdownWithItsAlignments() {
    guard case .table(let table) = markdownBlocks("| Plan | Price |\n|:--|--:|\n| **Free** | $0 |\n| Team | a \\| b |")[0] else { Issue.record("expected a table"); return }
    #expect(table.tsv == "Plan\tPrice\nFree\t$0\nTeam\ta | b")
    #expect(table.markdown == "| Plan | Price |\n| --- | ---: |\n| Free | $0 |\n| Team | a \\| b |")
}

// MARK: live line kind chips and MCP calls

@Test func everyKindChipHasItsLabelTintAndIcon() {
    let cases: [(KindChip, String, ChipTint, AppIcon?)] = [
        (.thinking, "Thinking", .thought, nil),
        (.read, "Read", .files, .fileText),
        (.search, "Search", .files, .search),
        (.edit, "Edit", .files, .pencil),
        (.session, "Session", .files, .message),
        (.shell, "Shell", .shell, .terminal),
        (.mcp(server: "linear"), "linear", .mcp, .plug),
        (.subagents(1), "1 subagent", .subagents, .robot),
        (.subagents(3), "3 subagents", .subagents, .robot),
        (.subagent(type: "Explore"), "Explore", .subagents, .robot),
        (.needsYou, "Needs you", .attention, nil),
    ]
    for (chip, label, tint, icon) in cases {
        #expect(chip.label(bundle: english.bundle, locale: english.locale) == label && chip.tint == tint && chip.icon == icon)
    }
}

// MARK: the live line's timers and the slow call

// MARK: subagents

/// A turn in which the main agent launches a subagent (its `Agent` call c1) that thinks, calls, answers and launches another (c3),
/// while the main agent has a call of its own after it.
private let subagentTurn: [ChatEvent] = [
    ChatEvent(id: 1, at: 0, kind: "user", text: "Look into it"),
    ChatEvent(id: 2, at: 100, kind: "tool_start", callId: "c1", tool: "Agent", arg: "{\"description\":\"Explore\"}"),
    ChatEvent(id: 3, at: 110, kind: "task", text: "Explore", callId: "c1", taskId: "t1", state: "started", agentType: "Explore", background: false),
    ChatEvent(id: 4, at: 200, kind: "reasoning", text: "Where is it?", parentCallId: "c1"),
    ChatEvent(id: 5, at: 300, kind: "tool_start", callId: "s1", tool: "Read", arg: "a.ts", parentCallId: "c1"),
    ChatEvent(id: 6, at: 400, kind: "tool_end", callId: "s1", tool: "Read", output: ["x"], status: "ok", parentCallId: "c1"),
    ChatEvent(id: 7, at: 450, kind: "task", text: "Look inside", callId: "c3", parentCallId: "c1", taskId: "t2", state: "started", agentType: "general-purpose"),
    ChatEvent(id: 8, at: 500, kind: "task", text: "Reading", callId: "c1", taskId: "t1", state: "progress", lastTool: "Read", tools: 1, tokens: 900, ms: 390),
    ChatEvent(id: 9, at: 600, kind: "assistant", text: "Found it in a.ts", parentCallId: "c1"),
    ChatEvent(id: 10, at: 700, kind: "task", callId: "c1", taskId: "t1", state: "completed", tools: 1, tokens: 1200, ms: 600),
    ChatEvent(id: 11, at: 710, kind: "tool_end", callId: "c1", tool: "Agent", output: ["Found it"], status: "ok"),
    ChatEvent(id: 12, at: 800, kind: "tool_start", callId: "m1", tool: "Bash", arg: "pnpm test"),
    ChatEvent(id: 13, at: 900, kind: "tool_end", callId: "m1", tool: "Bash", output: ["ok"], status: "ok"),
    ChatEvent(id: 14, at: 1000, kind: "assistant", text: "Done"),
    ChatEvent(id: 15, at: 1100, kind: "turn_end", outcome: "ok", model: "claude-sonnet-5-5"),
]

@Test func theNewFieldsAreDecodedFromTheHostsEvents() throws {
    let json = #"""
    {"id":3,"at":1,"kind":"task","callId":"c1","taskId":"t1","state":"progress","agentType":"Explore","text":"Reading","lastTool":"Read","tools":2,"tokens":900,"ms":390,"background":true,"parentCallId":"c0"}
    """#
    let event = try JSONDecoder().decode(ChatEvent.self, from: Data(json.utf8))
    #expect(event == ChatEvent(id: 3, at: 1, kind: "task", text: "Reading", callId: "c1", parentCallId: "c0", taskId: "t1", state: "progress", agentType: "Explore", lastTool: "Read", tools: 2, tokens: 900, ms: 390, background: true))
    let call = try JSONDecoder().decode(ChatEvent.self, from: Data(#"{"id":4,"at":1,"kind":"tool_start","callId":"s1","tool":"Read","parentCallId":"c1"}"#.utf8))
    #expect(call.parentCallId == "c1")
    // an event of a host that predates it has none
    #expect(try golden("tools").events.allSatisfy { $0.parentCallId == nil && $0.taskId == nil && $0.state == nil })
}

private func subagents(_ rows: [FeedRow]) -> [Subagent] {
    rows.flatMap { row -> [Subagent] in if case .tools(_, let group) = row { group.subagents } else { [] } }
}

@Test func aPageThatStartsInsideASubagentDrawsNoOrphanForItsCallsAndTextNorItsEnds() {
    let page = Array(subagentTurn[4...])
    // what the subagent did before the page is not here; its progress and end still make its row, and the main agent's own work is drawn as it would be
    #expect(texts(chatFeed(page, bundle: english.bundle, locale: english.locale)) == ["tools: Worked | 1 command · 1 subagent", "agent: Done", "end: sonnet 5.5"])
    let only = subagents(chatFeed(page, bundle: english.bundle, locale: english.locale))
    #expect(only.map(\.status) == [.completed] && only[0].type == "Agent" && only[0].name == "Agent")
}

@Test func aFeedWithNoLinkEventsIsTheFeedItWasAndOneWithThemIsTheSameWithTheLinkedEventsRemoved() throws {
    let before = chatFeed(try golden("tools").events, bundle: english.bundle, locale: english.locale)
    #expect(before == chatFeed(try golden("tools").events.filter { $0.parentCallId == nil && $0.kind != "task" }, bundle: english.bundle, locale: english.locale))
    #expect(subagents(before).isEmpty)
    // with the link events gone the launching call is drawn as the other tool it was, with no row
    let without = chatFeed(subagentTurn.filter { $0.parentCallId == nil && $0.kind != "task" }, bundle: english.bundle, locale: english.locale)
    #expect(texts(without) == ["user: Look into it", "tools: Worked | 1 command · 1 other tool", "agent: Done", "end: sonnet 5.5 · 1s"])
}

// MARK: subagents in the run line and list

private func task(_ id: Int, _ at: Int, _ call: String, _ state: String, text: String? = nil, type: String? = nil, lastTool: String? = nil, tools: Int? = nil, ms: Int? = nil, summary: String? = nil) -> ChatEvent {
    ChatEvent(id: id, at: at, kind: "task", text: text, callId: call, taskId: "t-\(call)", state: state, agentType: type, lastTool: lastTool, tools: tools, ms: ms, summary: summary)
}

@Test func theFixtureHostServesThreeParallelSubagentsOneEndingAfterTheTurnAndOneThatNeverEnds() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let session = "a7b8c9d0-6e5f-4a21-9c4d-5e6f7a8b9c07"
    let reply = try await host.events(session, after: 0, limit: 200)
    let rows = chatFeed(reply.events, bundle: english.bundle, locale: english.locale)
    // the three launching calls are not calls of the run, and the thought before them is
    let run = group(rows)
    #expect(run.calls.isEmpty && run.thoughts.count == 1 && run.subagents.count == 3)
    #expect(run.subagents.map(\.type) == ["Explore", "general-purpose", "Explore"])
    #expect(run.subagents.map(\.id) == ["a1", "a2", "a3"])
    // one finished before the turn ended, one after it, and the third has a start and no end (so it is the only one the line waits for)
    #expect(run.subagents.map(\.status) == [.completed, .completed, .running])
    #expect(run.subagents[1].endedAt == 1_791_960_004_500 && run.subagents[0].endedAt == 1_791_960_009_000)
    #expect(run.subagents[0].steps == 1 && run.subagents[1].words(bundle: english.bundle, locale: english.locale) == "Finished" && run.subagents[2].words(bundle: english.bundle, locale: english.locale) == "Starting")
    // while the turn went on the line waited for three; the second ended before it did, and the first after it
    #expect(group(chatFeed(reply.events.filter { $0.id < 17 }, bundle: english.bundle, locale: english.locale)).chip(waiting: false) == .subagents(3))
    #expect(group(chatFeed(reply.events.filter { $0.id < 20 }, bundle: english.bundle, locale: english.locale)).chip(waiting: false) == .subagents(2))
    #expect(group(chatFeed(reply.events.filter { $0.id < 21 }, bundle: english.bundle, locale: english.locale)).runningSubagents == 2)
    #expect(run.runningSubagents == 1 && run.chip(waiting: false) == .subagents(1) && run.liveTimer(now: 1_791_960_100_000).primaryMs == 97_500)
    // what the subagents said and did is not in the main conversation
    #expect(texts(rows).filter { $0.hasPrefix("agent") } == ["agent: Three subagents are look"])
    // Story 12: chatFeed of the subagents fixture gives one run line per launch and no subagent row, live or stored
    #expect(texts(rows) == [
        "user: Look into how the chat shows tool calls, in three places at once.",
        "tools: Working | 1 thought · 3 subagents",
        "agent: Three subagents are look",
        "end: sonnet 5.5 · 6s",
    ])
    let storedRows = chatFeed(reply.events, working: false, bundle: english.bundle, locale: english.locale)
    #expect(texts(storedRows) == [
        "user: Look into how the chat shows tool calls, in three places at once.",
        "tools: Worked | 1 thought · 3 subagents",
        "agent: Three subagents are look",
        "end: sonnet 5.5 · 6s",
    ])
    let twoLaunches = reply.events + [
        ChatEvent(id: 26, at: 1_791_960_010_000, kind: "user", text: "Check one more."),
        ChatEvent(id: 27, at: 1_791_960_011_000, kind: "tool_start", callId: "b1", tool: "Agent", arg: "{}"),
        ChatEvent(id: 28, at: 1_791_960_011_100, kind: "task", text: "Extra check", callId: "b1", taskId: "tb1", state: "started", agentType: "Explore"),
    ]
    #expect(texts(chatFeed(twoLaunches, bundle: english.bundle, locale: english.locale)).filter { $0.hasPrefix("tools:") } == [
        "tools: Working | 1 thought · 3 subagents",
        "tools: Working | 1 subagent",
    ])
}

// MARK: a subagent's view

private func flow(_ work: SubagentWork?) -> [String] {
    (work?.items ?? []).map {
        switch $0 {
        case .message(_, let text): "message: \(text)"
        case .note(_, let text): "note: \(text)"
        case .error(_, let text): "error: \(text)"
        case .skill: "skill"
        case .tools(_, let group, let live): "tools\(live ? " live" : ""): \(group.title(bundle: english.bundle, locale: english.locale)) | \(group.summary(bundle: english.bundle, locale: english.locale)) | \(group.thoughts.map(\.text).joined(separator: ","))"
        case .slice: "slice"
        }
    }
}

@Test func theViewOfASubagentLaunchedByASubagentIsItsOwnAndHasNoneOfItsParents() {
    let work = subagentWork(in: subagentTurn, call: "c3", bundle: english.bundle, locale: english.locale)
    #expect(work?.header.title == "Look inside" && work?.header.type == "general-purpose" && work?.header.state == .running)
    #expect(work?.header.durationMs == nil && work?.brief == nil && work?.items.isEmpty == true)
    // opened from a parent that launched it, and a third level goes one level at a time
    var deeper = subagentTurn
    deeper.append(ChatEvent(id: 16, at: 1200, kind: "tool_start", callId: "d1", tool: "Grep", arg: "x", parentCallId: "c3"))
    deeper.append(ChatEvent(id: 17, at: 1210, kind: "task", text: "Deepest", callId: "c4", parentCallId: "c3", taskId: "t3", state: "started", agentType: "Explore"))
    deeper.append(ChatEvent(id: 18, at: 1220, kind: "assistant", text: "deep", parentCallId: "c4"))
    #expect(flow(subagentWork(in: deeper, call: "c3", bundle: english.bundle, locale: english.locale)) == ["tools live: Working | 1 search · 1 subagent | "])
    #expect(subagentWork(in: deeper, call: "c3", bundle: english.bundle, locale: english.locale).flatMap { work -> [String] in
        guard case .tools(_, let run, _)? = work.items.first else { return [] }
        return run.subagents.map(\.id) + run.calls.map(\.id)
    } == ["c4", "d1"])
    #expect(flow(subagentWork(in: deeper, call: "c4", bundle: english.bundle, locale: english.locale)) == ["message: deep"])
    #expect(flow(subagentWork(in: deeper, call: "c1", bundle: english.bundle, locale: english.locale)).contains { $0.hasPrefix("message: Found it") })
}

@Test func whileASubagentRunsItsLastRunIsLiveAndOnceItEndedACallThatNeverEndedWasStopped() {
    let begun: [ChatEvent] = [
        ChatEvent(id: 1, at: 0, kind: "tool_start", callId: "a1", tool: "Agent"), task(2, 10, "a1", "started", text: "Slow", type: "Explore"),
        ChatEvent(id: 3, at: 20, kind: "tool_start", callId: "s1", tool: "Read", arg: "a.ts", parentCallId: "a1"),
        ChatEvent(id: 4, at: 25, kind: "tool_end", callId: "s1", tool: "Read", output: ["x"], status: "ok", parentCallId: "a1"),
        ChatEvent(id: 5, at: 30, kind: "assistant", text: "Reading", parentCallId: "a1"),
        ChatEvent(id: 6, at: 40, kind: "tool_start", callId: "s2", tool: "Bash", arg: "pnpm test", parentCallId: "a1"),
    ]
    // the run the subagent is working in is the one the line shows live, as the conversation's is for the main agent; the earlier one is not
    #expect(flow(subagentWork(in: begun, call: "a1", bundle: english.bundle, locale: english.locale)) == ["tools: Explored | 1 file read | ", "message: Reading", "tools live: Working | 1 command | "])
    let ended = subagentWork(in: begun + [task(7, 50, "a1", "stopped", ms: 40)], call: "a1", bundle: english.bundle, locale: english.locale)
    #expect(ended?.header.state == .stopped && ended?.header.durationMs == 40)
    #expect(flow(ended) == ["tools: Explored | 1 file read | ", "message: Reading", "tools: Worked | 1 command | "])
    guard case .tools(_, let last, _)? = ended?.items.last else { Issue.record("no run"); return }
    #expect(last.calls.map(\.status) == [.stopped] && last.isStopped)
    // a call nobody launched has no view
    #expect(subagentWork(in: begun, call: "zz", bundle: english.bundle, locale: english.locale) == nil)
}

@Test func theBriefIsThePromptOfTheLaunchingCallsInputCutLikeAnythingTheHostStoresAndNilWithoutOne() {
    #expect(brief(of: #"{"description":"d","prompt":"Read a.ts","subagent_type":"Explore"}"#) == "Read a.ts")
    #expect(brief(of: #"{"prompt":"  Say \"hi\" \\ done\n\nbye  "}"#) == "Say \"hi\" \\ done\n\nbye")
    // cut at 1,024 characters: no closing quote, maybe an escape left half, and the ellipsis the host ends it with
    #expect(brief(of: #"{"description":"d","prompt":"Read the chat adapter and its tests, then\nlist wh…"#) == "Read the chat adapter and its tests, then\nlist wh…")
    #expect(brief(of: #"{"prompt":"half an escape \"#) == "half an escape")
    #expect(brief(of: #"{"description":"d","subagent_type":"Explore"}"#) == nil && brief(of: "Agent") == nil && brief(of: #"{"prompt":""}"#) == nil)
}

// MARK: stopping a subagent

@MainActor @Test func stopInTheSubagentsViewAsksTheHostForThatTaskAndTheViewShowsStoppedOnlyWhenTheEventArrives() async {
    let host = ScriptedHost()
    host.state = .working
    host.events = Array(subagentTurn[..<6])
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    model.show(subagent: "c1")
    #expect(model.openSubagent?.header.canStop == true)
    await model.stopOpenSubagent()
    #expect(host.stopped == ["s t1"])
    // the request is not the end: the header says Running until the host's `stopped` event
    #expect(model.openSubagent?.header.state == .running)
    await model.poll()
    #expect(model.openSubagent?.header.state == .running && model.openSubagent?.header.canStop == true)
    host.events.append(ChatEvent(id: 7, at: 500, kind: "task", callId: "c1", taskId: "t1", state: "stopped"))
    await model.poll()
    #expect(model.openSubagent?.header.state == .stopped && model.openSubagent?.header.canStop == false)
    await model.stopOpenSubagent()
    #expect(host.stopped == ["s t1"], "an ended subagent is not asked to stop again")
}

@MainActor @Test func aRefusedStopLeavesTheViewAsItWasAndTheNextPollTellsHowItStands() async {
    let host = ScriptedHost()
    host.state = .working
    host.events = Array(subagentTurn[..<6])
    host.refusingStopTask = .remote(.words("That subagent is not running"))
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    model.show(subagent: "c1")
    await model.stopOpenSubagent()
    #expect(host.stopped == ["s t1"] && model.openSubagent?.header.state == .running && model.refusal == nil)
}

@Test func theFixtureHostStopsARunningSubagentOnlyOnce() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let id = "a7b8c9d0-6e5f-4a21-9c4d-5e6f7a8b9c07"
    await #expect(throws: ControlError.remote(Refusal(code: "session.task.notRunning", text: "That task is not running"))) { try await host.stopTask(id, task: "t2") } // finished
    await #expect(throws: ControlError.remote(Refusal(code: "session.task.notRunning", text: "That task is not running"))) { try await host.stopTask(id, task: "nope") }
    try await host.stopTask(id, task: "t3")
    let after = try await host.events(id, after: 25, limit: 200).events
    #expect(after.map(\.kind) == ["task"] && after[0].state == "stopped" && after[0].callId == "a3" && after[0].taskId == "t3")
    await #expect(throws: ControlError.remote(Refusal(code: "session.task.notRunning", text: "That task is not running"))) { try await host.stopTask(id, task: "t3") }
}

@Test func theFixtureHostServesTheSubagentViewWithItsBriefItsThoughtItsMessageAndItsNestedSubagent() async throws {
    let events = try golden("subagents").events
    let work = subagentWork(in: events, call: "a1", bundle: english.bundle, locale: english.locale)
    #expect(work?.header.title == "Find subagent code in sessions service" && work?.header.state == .completed)
    #expect(work?.brief?.hasPrefix("Read the chat adapter in src/chat/claude.ts") == true && work?.brief?.contains("\nReport file paths") == true)
    #expect(flow(work) == [
        "tools: Explored | 1 search | ", "message: translate() never reads parent_tool_use_id.",
        "tools: Worked | 1 thought · 1 subagent | translate() drops sidechain info; checking the types next.",
    ])
    #expect(work?.result == SubagentResult(text: "`translate()` drops `parent_tool_use_id` and all `task_*` events in `src/chat/claude.ts:336-407`.", failed: false))
    #expect(subagentWork(in: events, call: "a2", bundle: english.bundle, locale: english.locale)?.result?.text?.contains("`ChatToolGroups.swift`") == true)
    #expect(subagentWork(in: events, call: "a3", bundle: english.bundle, locale: english.locale)?.header.state == .running)
    #expect(subagentWork(in: events, call: "a3", bundle: english.bundle, locale: english.locale)?.result == nil)
    let nested = subagentWork(in: events, call: "n1", bundle: english.bundle, locale: english.locale)
    #expect(nested?.header.title == "Check the runner types" && nested?.result == nil)
    // the view's work has no row for the nested subagent (n1's own Read call is absent from a1's items); it lives in the list under a1
    #expect(work?.items.allSatisfy { if case .tools(_, let group, _) = $0 { group.calls.allSatisfy { $0.id != "s3" } } else { true } } == true)
    // n1 is in the list of the subagent that launched it (a1, whose taskId is t1) and not in the main agent's
    let list = subagentsList(in: events, bundle: english.bundle, locale: english.locale)
    #expect(list.subagents.map(\.id) == ["a1", "a2", "a3"])
    #expect(subagentsList(in: events, scope: "t1", bundle: english.bundle, locale: english.locale).subagents.map(\.id) == ["n1"])
}

@Test func aSubagentKeepsTheSummaryOfCompletedAndFailedEndsAndDropsItWhenStopped() {
    let base = [
        ChatEvent(id: 1, at: 0, kind: "tool_start", callId: "a1", tool: "Agent", arg: "{}"),
        task(2, 10, "a1", "started", text: "Check logs", type: "Explore"),
    ]
    // completed with summary keeps it; completed without summary has nil result
    let completed = subagentWork(in: base + [task(3, 50, "a1", "completed", ms: 40, summary: "  Found 2 errors.  ")], call: "a1", bundle: english.bundle, locale: english.locale)
    #expect(completed?.result == SubagentResult(text: "Found 2 errors.", failed: false))
    let completedEmpty = subagentWork(in: base + [task(3, 50, "a1", "completed", ms: 40, summary: "   ")], call: "a1", bundle: english.bundle, locale: english.locale)
    #expect(completedEmpty?.result == nil)
    // failed keeps its summary when present and marks failed alone when absent
    let failedWithSummary = subagentWork(in: base + [task(3, 50, "a1", "failed", ms: 40, summary: "Timed out after 30s")], call: "a1", bundle: english.bundle, locale: english.locale)
    #expect(failedWithSummary?.result == SubagentResult(text: "Timed out after 30s", failed: true))
    let failedWithoutSummary = subagentWork(in: base + [task(3, 50, "a1", "failed", ms: 40)], call: "a1", bundle: english.bundle, locale: english.locale)
    #expect(failedWithoutSummary?.result == SubagentResult(text: nil, failed: true))
    // stopped never shows its summary (the provider puts the title there)
    let stopped = subagentWork(in: base + [task(3, 50, "a1", "stopped", ms: 40, summary: "Check logs")], call: "a1", bundle: english.bundle, locale: english.locale)
    #expect(stopped?.result == nil)
    // running has no result, and stopping on idle leaves no result
    #expect(subagentWork(in: base, call: "a1", working: true, bundle: english.bundle, locale: english.locale)?.result == nil)
    #expect(subagentWork(in: base, call: "a1", working: false, bundle: english.bundle, locale: english.locale)?.result == nil)
    // row model keeps report on completed/failed and drops it on stopped
    let doneRow = subagents(chatFeed(base + [task(3, 50, "a1", "completed", summary: "Done")], bundle: english.bundle, locale: english.locale))[0]
    let stoppedRow = subagents(chatFeed(base + [task(3, 50, "a1", "stopped", summary: "Check logs")], bundle: english.bundle, locale: english.locale))[0]
    #expect(doneRow.report == "Done" && stoppedRow.report == nil)
}

// MARK: a subagent that outlives its session's work

private func launched(_ call: String, at: Int, id: Int) -> [ChatEvent] {
    [ChatEvent(id: id, at: at, kind: "tool_start", callId: call, tool: "Agent", arg: "{}"), task(id + 1, at + 1, call, "started", text: "Look", type: "Explore")]
}

@MainActor @Test func stopInterruptsTheTurnThenStopsEachRunningSubagentAndNoneThatEnded() async {
    let host = ScriptedHost()
    host.state = .working
    host.events = launched("a1", at: 10, id: 1) + launched("a2", at: 20, id: 3) + launched("a3", at: 30, id: 5) + [task(7, 40, "a3", "completed")]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    await model.stop()
    #expect(host.interrupts == 1)
    #expect(host.stopped == ["s t-a1", "s t-a2"])}

@Test func theEverythingGoldenHasEveryKindOfRowAndTheQuestionGoldenAsksTwoQuestions() throws {
    let all = try golden("everything")
    let rows = chatFeed(all.events, pending: all.pending, bundle: english.bundle, locale: english.locale)
    let kinds = Set(texts(rows).map { String($0.prefix { $0 != ":" }) })
    // a user bubble, the agent's markdown, a run of work, a permission allowed and one declined, a card no longer waiting, an error, the turn lines and a stop
    #expect(kinds.isSuperset(of: ["user", "agent", "tools", "allowed", "declined", "line", "error", "end", "stopped"]))
    #expect(rows.contains { if case .tools(_, let group) = $0 { group.thoughts.isEmpty == false } else { false } })
    let asked = try golden("question")
    let cards = chatFeed(asked.events, pending: ["q1"], bundle: english.bundle, locale: english.locale).compactMap { row -> ApprovalCard? in if case .approval(_, let card) = row { card } else { nil } }
    #expect(cards.count == 1 && cards[0].questions.map(\.multiSelect) == [false, true])
}

// MARK: the work of the feed

private final class Flag: @unchecked Sendable { var raised = false }

/// A model that holds a session of 5,005 events: its first read is the newest 100, so the rest is what scrolling up would have read.
@MainActor private func modelOfALongSession(rounds: Int = 715) async -> (model: ConversationModel, host: ScriptedHost) {
    let host = ScriptedHost()
    host.events = longChatEvents(rounds: rounds)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    model.events = host.events
    model.resetSealed()
    await model.remake()
    return (model, host)
}

// MARK: the main thread's cost of a change, measured (docs/research/sessions-opening-and-use.md, "The main thread's cost of a change")

/// Prints, for 700 / 5,005 / 10,010 events held, the median and the largest of `apply` (the main thread's part of a change) over 30 changes, and of the whole feed and the passes beside it
/// that the main thread made before the feed went off it. Off unless `CARRIER_MEASURE_FEED` is set, as a time is no assertion: `CARRIER_MEASURE_FEED=1 swift test -c release -Xswiftc -enable-testing --filter theMainThreadsCostOfAChange`.
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["CARRIER_MEASURE_FEED"] != nil))
func theMainThreadsCostOfAChangeDoesNotGrowWithTheHistory() async {
    func ms(_ d: Duration) -> Double { Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15 }
    func stats(_ times: [Double]) -> String {
        let sorted = times.sorted()
        return String(format: "median %.3f ms, max %.3f ms", sorted[sorted.count / 2], sorted[sorted.count - 1])
    }
    let clock = ContinuousClock()
    for rounds in [100, 715, 1430] {
        let (model, host) = await modelOfALongSession(rounds: rounds)
        var applied: [Double] = []
        var whole: [Double] = []
        for round in 0..<30 {
            host.events.append(ChatEvent(id: host.events.count + 1, at: host.events.count + 1, kind: "assistant", text: "m\(round)"))
            model.events = host.events
            // made as the detached pass makes it, then assigned on the main thread, the only part timed
            let made = makeFeed(model.feedJob())
            applied.append(ms(clock.measure { model.apply(made) }))
            let events = model.events
            whole.append(ms(clock.measure {
                let rows = chatFeed(events, working: model.working)
                _ = (rows, forkPoints(in: events), endedProcesses(in: events), rowMentions(events), subagentsList(in: events, working: model.working))
            }))
        }
        print("FEEDCOST \(model.events.count) events: apply \(stats(applied)); the whole feed and its passes on the main thread \(stats(whole))")
    }
}

@MainActor @Test func anIdlePollDoesNoFeedWorkAndDoesNotTouchTheRows() async {
    let (model, _) = await modelOfALongSession()
    #expect(model.cursor == 5005 && model.events.count == 5005 && model.rows.isEmpty == false)
    let before = model.feedWork
    let touched = Flag()
    withObservationTracking { _ = model.rows } onChange: { touched.raised = true }
    await model.poll()
    #expect(model.feedWork == before && touched.raised == false)
}

@MainActor @Test func aNewEventCostsTheWorkOfTheNewestTurnAndNotOfTheHistory() async {
    let (model, host) = await modelOfALongSession()
    let before = model.feedWork
    host.events.append(say(5006))
    await model.poll()
    #expect(model.cursor == 5006)
    // the newest turn (seven events) and the new one are made again; the 4,998 before them are not
    #expect(model.feedWork - before == 8)
}

@MainActor @Test func aStreamingTokenCostsTheWorkOfTheNewestTurnAndNotOfTheHistory() async {
    let (model, host) = await modelOfALongSession()
    let before = model.feedWork
    host.streaming = "Module 715 has"
    await model.poll()
    #expect(model.feedWork - before == 7)
}

// MARK: the body of the conversation (docs/specs/sessions-that-open-fast.md, "The feed")

/// What the conversation view's body reads of the model for the feed: when one of these changes the view is evaluated again. A property the body starts to read is added here.
@MainActor private func readFeedAsTheConversationViewDoes(_ model: ConversationModel) {
    _ = (model.rows, model.loaded, model.steps, model.preparation, model.busy, model.working, model.times, model.mentions, model.agent, model.shownCommands, model.shownOptions)
    _ = (model.forkPoints, model.refusedText, model.sentTags, model.failure, model.archived, model.refusal, model.openSubagent, model.subagents, model.processesCard, model.folder, model.live)
}

/// Whether `change` woke whoever read `read`.
@MainActor private func wakes(_ model: ConversationModel, reading read: (ConversationModel) -> Void, when change: () async -> Void) async -> Bool {
    let woken = Flag()
    withObservationTracking { read(model) } onChange: { woken.raised = true }
    await change()
    return woken.raised
}

@MainActor private func modelWritingATurn() async -> (model: ConversationModel, host: ScriptedHost) {
    let (model, host) = await modelOfALongSession()
    host.state = .working
    host.streaming = "Module 715"
    await model.poll()
    return (model, host)
}

@MainActor @Test func aStreamedUpdateWakesTheRowThatDrawsTheMessageAndNotTheConversation() async {
    let (model, host) = await modelWritingATurn()
    #expect(model.streamed.text == "Module 715")
    #expect(model.rows.last.map { if case .agent("streaming", "", true) = $0 { true } else { false } } == true)
    let conversation = await wakes(model, reading: readFeedAsTheConversationViewDoes) { host.streaming = "Module 715 has"; await model.poll() }
    #expect(conversation == false)
    #expect(model.streamed.text == "Module 715 has")
    let row = await wakes(model, reading: { _ = $0.streamed.text }) { host.streaming = "Module 715 has ended"; await model.poll() }
    #expect(row)
}

@MainActor @Test func aRoundThatBringsNothingNewWakesNoOneAndTheMessageStoredDoes() async {
    let (model, host) = await modelWritingATurn()
    #expect(await wakes(model, reading: readFeedAsTheConversationViewDoes) { await model.poll() } == false)
    // the message is stored: its row takes another id and the feed changes
    #expect(await wakes(model, reading: readFeedAsTheConversationViewDoes) { host.events.append(say(5006)); host.streaming = ""; await model.poll() })
    #expect(model.rows.last?.id == "e5006" && model.streamed.text.isEmpty)
}

@MainActor @Test func writingTheOptionsAndTheCommandsWithTheValuesHeldDoesNotWakeTheView() async {
    let (model, host) = await modelOfALongSession()
    host.options = [ChatOption(id: "model", label: "Model", values: [ChatOption.Value(id: "sonnet", label: "Sonnet")], current: "sonnet")]
    host.commands = [ChatCommand(id: "s:review", name: "review", description: "")]
    await model.poll()
    #expect(model.options == host.options && model.commands == host.commands)
    let equal = await wakes(model, reading: { _ = ($0.options, $0.commands, $0.shownOptions, $0.shownCommands) }) { await model.poll() }
    #expect(equal == false)
    let other = await wakes(model, reading: { _ = $0.shownCommands }) { host.commands = []; host.commands.append(ChatCommand(id: "s:other", name: "other", description: "")); await model.poll() }
    #expect(other)
}

@MainActor @Test func whatARowKeepsForItselfIsTheModelsAndIsTheSameWhenTheRowComesBack() async {
    let (model, _) = await modelOfALongSession()
    model.state(ofRow: "e5").copied = true
    #expect(model.state(ofRow: "e5") === model.state(ofRow: "e5") && model.state(ofRow: "e5").copied)
    #expect(model.state(ofRow: "e6").copied == false)
    // the fold of a cut's error or a hand-over card is kept there too: it is still open after the row leaves and comes back
    model.state(ofRow: "e5").opened = true
    #expect(model.state(ofRow: "e5").opened && model.state(ofRow: "e6").opened == false)
}

@MainActor @Test func theRowsOfALongSessionAreTheFeedOfAllItsEventsAfterEveryKindOfChange() async {
    let (model, host) = await modelOfALongSession()
    func same(_ events: [ChatEvent], streaming: String = "") -> Bool {
        // the message being written is `streamed`, and its row holds no text
        var expected = chatFeed(events, streaming: streaming, working: model.working)
        if streaming.isEmpty == false, let last = expected.indices.last { expected[last] = .agent(id: "streaming", text: "", inProgress: true) }
        let parts = [
            model.rows == expected && model.streamed.text == streaming, model.forkPoints == forkPoints(in: events), model.ended == endedProcesses(in: events),
            model.mentions == rowMentions(events), model.subagents == subagentsList(in: events, working: model.working),
        ]
        return model.events.count == events.count && parts.allSatisfy { $0 }
    }
    #expect(same(host.events))
    // a new message of the person seals the turn before it, and the new turn is the newest part
    host.events += longChatEvents(rounds: 717)[5005...]
    host.streaming = "Module 717 has"
    await model.poll()
    #expect(model.cursor == 5019 && same(host.events, streaming: "Module 717 has"))
}

@MainActor @Test func aPollAskedWhileAnotherIsInFlightNeverRepeatsAnEvent() async {
    let host = ScriptedHost()
    let (gate, open) = AsyncStream<Void>.makeStream()
    host.hold = { for await _ in gate {} }
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    // the round `run()` starts, held inside its first read (the tail, as the model holds nothing of the session)
    let first = Task { await model.poll() }
    while host.tails.isEmpty { await Task.yield() }
    host.events = [say(1), say(2)]
    // an action's poll while the first waits: it does not read, the one under way goes round again when it ends
    await model.poll()
    #expect(host.asked.isEmpty && host.tails.count == 1)
    open.finish()
    await first.value
    #expect(host.tails.count == 1 && host.asked.map(\.after) == [2])
    #expect(model.rows.map(\.id) == ["e1", "e2"] && model.cursor == 2)
}

@MainActor @Test func aHostThatKeepsAnsweringAFullPageOfOldEventsDoesNotKeepTheRoundReading() async {
    let host = ScriptedHost()
    host.events = (1...200).map(say)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.cursor == 200)
    let before = host.asked.count
    // a full page with nothing new is not a reason to ask again: the cursor would not move
    host.stale = true
    await model.poll()
    #expect(host.asked.count - before == 1)
    #expect(model.cursor == 200 && model.rows.count == 200)
}

@MainActor @Test func aSessionOffersTheOtherAgentsAndChangesToThePickedOneWithTheNextMessageNotBefore() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })

    // an idle claude session: the panel lists the host's agents (the one not found is listed, off)
    let idle = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "c3d4e5f6-2a1b-4c8d-9e0f-1a2b3c4d5e03"))
    await idle.poll()
    #expect(idle.canSwitchNow)
    #expect(idle.switchTargets.map(\.name) == ["claude", "codex", "claude-beta"] && idle.switchTargets.map(\.available) == [true, true, false])
    // its own agent is no pick; another is only picked: the session keeps its agent, and the panel does not list options it cannot know yet
    idle.chooseAgent("claude")
    #expect(idle.pendingAgent == nil)
    idle.chooseAgent("codex")
    #expect(idle.pendingAgent == "codex" && idle.agent == "claude" && idle.shownOptions.isEmpty)
    // changing one's mind costs nothing
    idle.chooseAgent("claude")
    #expect(idle.pendingAgent == nil)
    // the message makes the change
    idle.chooseAgent("codex")
    idle.draft = "go on"
    await idle.submit()
    #expect(idle.agent == "codex" && idle.pendingAgent == nil && idle.refusal == nil && idle.optionRefusal == nil)

    // an agent the host refuses stops the message, says why in words, keeps the text in the box and stays picked
    let refused = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "c3d4e5f6-2a1b-4c8d-9e0f-1a2b3c4d5e03"))
    await refused.poll()
    refused.chooseAgent("claude-beta")
    refused.draft = "go on"
    await refused.submit()
    #expect(refused.refusal?.text.contains("claude-beta") == true && refused.draft == "go on" && refused.pendingAgent == "claude-beta")

    // one that works takes no pick: the panel's tabs are off while it answers
    let working = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"))
    await working.poll()
    working.chooseAgent("codex")
    #expect(working.agent == "claude" && working.pendingAgent == nil)
}

@MainActor @Test func theTagsOfAMessageGoWithItAndAWordTypedLikeOneLaterIsPlainText() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let model = ConversationModel(hosts: { _ in SessionsClient(socketPath: { server.sessionsSocketPath }) }, key: SessionKey(thisMac: "c3d4e5f6-2a1b-4c8d-9e0f-1a2b3c4d5e03"))
    await model.poll()
    model.picked = [.agent("codex", token: "@codex", model: "gpt", effort: "high")]
    model.draft = "@codex go on"
    await model.submit()
    #expect(model.refusal == nil && model.picked.isEmpty)
}

@Test func aTurnEndReadsTheProvidersIdAndTheForkableMarkAndOneWithoutThemHasNeither() throws {
    let ends = try golden("finished").events.filter { $0.kind == "turn_end" }
    #expect(ends.map(\.providerTurnId) == ["0f8b6c1e-3a52-4d9a-9b0c-7e2f4a1d5c33", nil])
    #expect(ends.map(\.forkable) == [true, nil])
}

// MARK: fork

private func ended(_ id: Int, forkable: Bool) -> ChatEvent {
    var event = ChatEvent(id: id, at: id, kind: "turn_end", outcome: "ok")
    event.forkable = forkable ? true : nil
    return event
}

private func asked(_ id: Int) -> ChatEvent { ChatEvent(id: id, at: id, kind: "user", text: "q\(id)") }

@MainActor @Test func forkCanBePressedOnlyWhileTheSessionIsIdle() async {
    let host = ScriptedHost()
    host.events = [asked(1), say(2)]
    host.state = .idle
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    // the host holds the end of a turn back while it takes its snapshot: idle with no mark yet offers nothing
    #expect(model.forkPoints.isEmpty)
    host.events.append(ended(3, forkable: true))
    await model.poll()
    #expect(model.forkPoints == ["e2": 3] && model.canFork)
    for state in [SessionRecord.State.working, .waitingApproval, .preparing] {
        host.state = state
        await model.poll()
        // the button keeps its place, and cannot be pressed
        #expect(model.forkPoints == ["e2": 3] && model.canFork == false)
    }
}

@MainActor @Test func forkingTellsTheNewSessionAndARefusalIsSaidInWords() async {
    let host = ScriptedHost()
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    var opened: [String] = []
    model.onForked = { opened.append($0) }
    host.refusingFork = .remote(.words("This session cannot be forked at that turn"))
    await model.fork(at: 3)
    #expect(opened.isEmpty && model.refusal?.text == "This session cannot be forked at that turn" && model.refusedText == nil)
    host.refusingFork = nil
    await model.fork(at: 3)
    #expect(opened == ["the-fork"] && model.refusal == nil && host.forks == [3, 3])
}

@MainActor @Test func aForkBeingPreparedSendsNoMessageAndCancellingItReadsItNoMore() async {
    let host = ScriptedHost()
    var notice = ChatEvent(id: 1, at: 1, kind: "notice", text: "Forked", code: "session.notice.forked")
    notice.params = ["title": "A", "turn": 1]
    host.events = [notice, ChatEvent(id: 2, at: 2, kind: "step", status: "running", step: "restore")]
    host.preparation = .running
    host.state = .preparing
    host.cancelPlan = nil
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.preparingFork)
    #expect(model.steps.map(\.step) == ["restore"])
    #expect(model.groups.map { preparationGroupPlace(of: $0, in: [.forked(id: "e1", from: "A", turn: 1, filesRewound: true)]) } == [.top])
    let reads = host.asked.count
    let plan = await model.cancelPreparation()
    #expect(plan == nil && model.preparationRefusal == nil && host.asked.count == reads)
}

@Test func aForkIsACutThatNamesItsSourceAndWhatItLacksIsACard() {
    var forked = ChatEvent(id: 1, at: 1, kind: "notice", text: "stored words", code: "session.notice.forkedWithoutFiles")
    forked.params = ["title": "The task", "turn": 2]
    let lacks = ChatEvent(id: 2, at: 2, kind: "notice", text: "demo.mov was left out", code: "session.notice.forkLeftOut")
    let other = ChatEvent(id: 3, at: 3, kind: "notice", text: "new conversation")
    #expect(chatFeed([forked, lacks, other], bundle: english.bundle, locale: english.locale) == [
        .forked(id: "e1", from: "The task", turn: 2, filesRewound: false),
        .notice(id: "e2", .forkLeftOut, text: "demo.mov was left out"),
        .line(id: "e3", text: "new conversation"),
    ])
}

// MARK: the message just sent

@MainActor private func sending() async -> (ScriptedHost, ConversationModel) {
    let host = ScriptedHost()
    host.events = [say(1)]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    model.draft = "/compact now"
    return (host, model)
}

@MainActor @Test func aMessageShowsBeforeTheHostTakesItAndOnceWhenItRecordsIt() async {
    let (host, model) = await sending()
    let (gate, open) = AsyncStream<Void>.makeStream()
    host.onSend = { for await _ in gate {} }
    let send = Task { await model.submit() }
    while model.rows.count < 2 { await Task.yield() }
    #expect(model.rows.last == .user(id: "outgoing", text: "/compact now") && host.sent.isEmpty && model.draft.isEmpty)
    host.events.append(ChatEvent(id: 2, at: 2, kind: "user", text: "/compact now"))
    open.finish()
    await send.value
    // the host said the agent runs with its events: its list is not asked for a message
    #expect(model.rows.map(\.id) == ["e1", "e2"] && host.sent == ["/compact now"] && host.listed.isEmpty)
}

@MainActor @Test func aMessageTheHostRefusesLeavesTheFeedAndGoesBackToTheBox() async {
    let (host, model) = await sending()
    host.onSend = { throw ControlError.closed }
    await model.submit()
    #expect(model.rows.map(\.id) == ["e1"] && model.draft == "/compact now" && model.refusal != nil)
}

@MainActor @Test func aSessionThatClosedSinceItWasReadIsOpenedAgainForTheMessage() async {
    let (host, model) = await sending()
    host.onSend = { [unowned host] in if host.resumed == 0 { throw ControlError.remote(Refusal(code: "session.closed", text: "This session is closed")) } }
    await model.submit()
    #expect(host.resumed == 1 && host.sent == ["/compact now"] && model.refusal == nil)
}

@MainActor @Test func aViewThatLeavesInTheMiddleOfARoundLeavesNoFailureForTheNextOne() async {
    let host = ScriptedHost()
    host.events = [say(1)]
    host.hold = { try? await Task.sleep(for: .milliseconds(30)) }
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    let view = Task { await model.run() }
    while host.asked.isEmpty && host.tails.isEmpty { await Task.yield() }
    view.cancel()
    await view.value
    #expect(model.failure == nil && model.rows.map(\.id) == ["e1"])
}

// MARK: the session cache (ADR 0094)

/// A transcript of `count` events: a message of the person at 1, 11, 21... and an answer in each id between.
private func turns(_ count: Int) -> [ChatEvent] {
    (1...count).map { $0 % 10 == 1 ? ChatEvent(id: $0, at: $0, kind: "user", text: "q\($0)") : say($0) }
}

private func cacheFolder() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("conversation-cache-\(UUID().uuidString)", isDirectory: true) }

@MainActor @Test func aSessionInTheCacheDrawsItsNewestEventsBeforeTheHostAnswersAndAsksOnlyForWhatCameAfter() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    try await SessionCache(root: root, dbId: "db1").append(turns(100), to: "s")
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(103)
    let (gate, open) = AsyncStream<Void>.makeStream()
    host.hold = { for await _ in gate {} }
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    let round = Task { await model.poll() }
    while host.asked.isEmpty && host.tails.isEmpty { await Task.yield() }
    // the host has not answered: the rows of the file are there, with no loading row, and the request names the cursor of the file
    #expect(model.loaded && model.answered == false && model.rows.count == 100 && model.cursor == 100)
    #expect(host.tails.isEmpty && host.asked.map(\.after) == [100])
    open.finish()
    await round.value
    #expect(model.rows.count == 103 && model.cursor == 103 && host.asked.map(\.after) == [100])
    // what the host brought is in the file
    #expect(try await SessionCache(root: root, dbId: "db1").ids(of: "s") == 1...103)
}

@MainActor @Test func aSessionNotInTheCacheAsksTheHostOnceForItsTailAndKeepsIt() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(450)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    #expect(host.tails.map(\.limit) == [200] && host.tails[0].before == nil && host.asked.isEmpty)
    // the feed starts at a message of the person: the tail is 251 to 450 and the first message in it is 251
    #expect(model.cursor == 450 && model.rows.first?.id == "e251" && model.hasOlder)
    #expect(SessionCache.database(of: "s", in: root) == "db1")
    #expect(try await SessionCache(root: root, dbId: "db1").ids(of: "s") == 251...450)
}

@MainActor @Test func scrollingUpReadsOlderEventsFromTheFileThenFromTheHostAndStopsWhenThereAreNoMore() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    try await SessionCache(root: root, dbId: "db1").append(Array(turns(1000)[100...]), to: "s")
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(1000)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    // the file's newest 400 are 601 to 1000, and the feed starts at the message of the person among them
    #expect(model.rows.first?.id == "e601" && model.hasOlder)
    await model.loadOlder()
    #expect(host.tails.isEmpty && model.rows.first?.id == "e201")
    // the file holds 101 to 1000: older than it comes from the host and goes into the file in front
    while model.rows.first?.id != "e101" { await model.loadOlder() }
    #expect(host.tails.isEmpty)
    await model.loadOlder()
    #expect(host.tails.map(\.before) == [101] && model.rows.first?.id == "e1" && model.rows.count == 1000)
    #expect(try await SessionCache(root: root, dbId: "db1").ids(of: "s") == 1...1000)
    // the host said there is nothing older: the next scroll up asks nothing more and ends
    await model.loadOlder()
    #expect(model.hasOlder == false && host.tails.count == 1)
}

@MainActor @Test func olderEventsThatFailedToReadAreNotAskedAgainUntilTheirPauseHasPassed() async throws {
    let host = ScriptedHost()
    host.events = turns(300)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.hasOlder)
    let asked = host.tails.count
    host.failing = ControlError.closed
    #expect(await model.loadOlder() == false && host.tails.count == asked + 1)
    // the feed asks again at each tick of the scroll: the host is not
    for _ in 0..<5 { #expect(await model.loadOlder() == false) }
    #expect(host.tails.count == asked + 1)
    // after the pause it is asked again, and a read that works goes through
    model.holds.olderPause = .milliseconds(20)
    try await Task.sleep(for: .milliseconds(40))
    host.failing = nil
    #expect(await model.loadOlder() && host.tails.count == asked + 2)
}

@MainActor @Test func aCacheOfAnotherDatabaseIsDroppedAndTheSessionOpensAsOneNeverSeen() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    try await SessionCache(root: root, dbId: "old").append(turns(100), to: "s")
    let host = ScriptedHost()
    host.dbId = "new"
    host.events = turns(250)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    // asked from the old file's cursor, found another database, dropped it and read the tail
    #expect(host.asked.map(\.after) == [100] && host.tails.map(\.limit) == [200])
    #expect(model.cursor == 250 && model.rows.first?.id == "e51")
    #expect(SessionCache.database(of: "s", in: root) == "new")
    #expect(try await SessionCache(root: root, dbId: "new").ids(of: "s") == 51...250)
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("v\(SessionCache.format)-old").path) == false)
}

@MainActor @Test func theNewestEventsStartAtAPlaceTheFeedCanBeCutAndNotAtAMessageDeliveredMidTurn() async throws {
    // 49..248 is the tail: a message from another session came in the middle of the turn of the call at 50, and the person's own message is 55
    func event(_ i: Int) -> ChatEvent {
        switch i {
        case 50: return ChatEvent(id: i, at: i, kind: "tool_start", callId: "c", tool: "Read", arg: "a.ts")
        case 52: return ChatEvent(id: i, at: i, kind: "tool_end", callId: "c", tool: "Read", output: ["x"], status: "ok")
        case 51, 55: return ChatEvent(id: i, at: i, kind: "user", text: "q\(i)")
        case 54: return ChatEvent(id: i, at: i, kind: "turn_end", outcome: "ok")
        case 60...: return i % 10 == 0 ? ChatEvent(id: i, at: i, kind: "turn_end", outcome: "ok") : i % 10 == 1 ? ChatEvent(id: i, at: i, kind: "user", text: "q\(i)") : say(i)
        default: return say(i)
        }
    }
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = (1...248).map(event)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    #expect(model.hasOlder && model.rows.first?.id == "e55")
}

@MainActor @Test func olderEventsAreReadPastTheEndOfALongTurnUntilThereIsAMessageToStartAt() async throws {
    // one turn of 298 events: a page of older events that ends inside it joins the feed at a place that is a cut already, and says nothing more than what is held
    func event(_ i: Int) -> ChatEvent {
        switch i {
        case 1, 301: return ChatEvent(id: i, at: i, kind: "user", text: "q\(i)")
        case 300, 303: return ChatEvent(id: i, at: i, kind: "turn_end", outcome: "ok")
        default: return say(i)
        }
    }
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = (1...303).map(event)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    #expect(model.rows.first?.id == "e301" && model.hasOlder)
    await model.loadOlder()
    #expect(model.rows.first?.id == "e1")
}

@MainActor @Test func olderMessagesAreReadForTheWalkBackThroughWhatWasSentWhileThereAreOlderEvents() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(450)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    // the tail holds the messages from 251 on, part of what the session has
    #expect(model.sentMessages.count == 20 && model.sentMessages.first == "q251")
    #expect(await model.loadOlderMessages())
    #expect(model.sentMessages.first == "q51" && model.sentMessages.last == "q441")
    while await model.loadOlderMessages() {}
    #expect(model.sentMessages.count == 45 && model.sentMessages.first == "q1" && model.hasOlder == false)
}

@MainActor @Test func theWalkBackWaitsForTheReadThatIsInProgressAndSaysNothingWasReadWhenNothingWas() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(650)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    // a scroll is reading from the host while the walk asks: the walk does not return at once with nothing read, it reads the page after
    let (gate, open) = AsyncStream<Void>.makeStream()
    host.hold = { for await _ in gate {} }
    let scroll = Task { await model.loadOlder() }
    while host.tails.count < 2 { await Task.yield() }
    let walk = Task { await model.loadOlderMessages() }
    for _ in 0..<20 { await Task.yield() }
    open.finish()
    _ = await scroll.value
    #expect(await walk.value && model.sentMessages.first == "q51")
    // a host that does not answer reads nothing, and the walk is told so
    host.failing = ControlError.closed
    #expect(await model.loadOlderMessages() == false && model.hasOlder)
}

@MainActor @Test func anUndecodableFileIsDroppedWhenScrollingUpAndTheHostIsAskedForWhatIsOlder() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try SessionCache(root: root, dbId: "db1")
    try await store.append(Array(turns(1000)[100...]), to: "s")
    // the oldest line of the file is not an event: the newest are read, and the way up is not
    let file = root.appendingPathComponent("v\(SessionCache.format)-db1/s.jsonl")
    var lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
    lines[0] = "{not json"
    try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(1000)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    #expect(model.rows.first?.id == "e601")
    await model.loadOlder()
    #expect(host.tails.isEmpty && model.rows.first?.id == "e201")
    await model.loadOlder()
    #expect(host.tails.map(\.before) == [201] && model.rows.first?.id == "e1")
    #expect(try await store.ids(of: "s") == nil)
}

@MainActor @Test func anOptionChosenBeforeTheHostHasAnsweredIsNotTakenForOneOfAClosedSession() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    try await SessionCache(root: root, dbId: "db1").append(turns(100), to: "s")
    let effort = ChatOption(id: "effort", label: "Effort", values: [.init(id: "medium", label: "Medium"), .init(id: "high", label: "High")], current: "high")
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(100)
    host.options = [effort]
    let box = [SessionKey(thisMac: "s"): [effort]]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, memory: OptionsMemory(load: { box[$0] ?? [] }, save: { _, _ in }), cacheRoot: root)
    let (gate, open) = AsyncStream<Void>.makeStream()
    host.hold = { for await _ in gate {} }
    let round = Task { await model.poll() }
    while host.asked.isEmpty { await Task.yield() }
    // drawn from the cache, no options yet: the host is the one asked, and the choice does not wait for a wake
    #expect(model.loaded && model.options.isEmpty)
    open.finish()
    await model.setOption("effort", "medium")
    await round.value
    #expect(host.changes == ["effort=medium"] && model.wakeOptions.isEmpty)
}

@MainActor @Test func aReplyWithACursorBelowTheCachedOneDropsThatSessionsFileAndOpensItAsOneNeverSeen() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    // the same database id, restored from a backup: it holds 50 events where the file holds 100
    try await SessionCache(root: root, dbId: "db1").append(turns(100), to: "s")
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(50)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    #expect(host.asked.map(\.after) == [100] && host.tails.map(\.limit) == [200])
    #expect(model.cursor == 50)
    #expect(try await SessionCache(root: root, dbId: "db1").ids(of: "s") == 1...50)
}

@MainActor @Test func olderEventsThatCameFromADatabaseTheCacheDroppedMeanwhileAreDiscarded() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    try await SessionCache(root: root, dbId: "old").append(Array(turns(300)[100...]), to: "s")
    let host = ScriptedHost()
    host.dbId = "old"
    host.events = turns(300)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    while model.rows.first?.id != "e101" { await model.loadOlder() }
    // the file has nothing older: this scroll asks the host, and while it answers a round finds another database
    let (gate, open) = AsyncStream<Void>.makeStream()
    host.hold = { for await _ in gate {} }
    let scroll = Task { await model.loadOlder() }
    while host.tails.isEmpty { await Task.yield() }
    host.dbId = "new"
    host.events = turns(250)
    await model.poll()
    #expect(model.rows.first?.id == "e51")
    open.finish()
    _ = await scroll.value
    // the page of the old database is not put in front of the events of the new one
    #expect(model.rows.first?.id == "e51" && model.rows.count == 200)
}

@Test func failureLineNamesTheErrorElseTheLastWords() {
    func line(_ output: [String]) -> String? { ToolCall.failureLine(of: output) }
    #expect(line(["Building...", "  /a/Card.swift:31:13: error: cannot find it", "error: fatalError"]) == "Card.swift:31:13: error: cannot find it")
    #expect(line(["one", "Command not found", "  "]) == "Command not found")
    #expect(line([]) == nil)
}
