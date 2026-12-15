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
        case .reach(_, let reach): "reach: \(reach.action) \(reach.sessionId ?? "")"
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
        "end: sonnet 5.5 · 12s · 46.8k context · 436 out",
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

@Test func anApprovalIsOneRowAtItsPlaceCompletedByItsAnswerAndEndsTheRunBeforeIt() {
    let start = ChatEvent(id: 1, at: 0, kind: "tool_start", callId: "c", tool: "Read", arg: "a.ts")
    let ask = ChatEvent(id: 2, at: 0, kind: "approval", tool: "Bash", arg: "ls", approvalId: "p", choices: [.init(id: "y", label: "Yes", allow: true)])
    #expect(texts(chatFeed([start, ask], pending: ["p"], bundle: english.bundle, locale: english.locale)) == ["tools: Working | 1 file read", "card: Allow Bash? | ls | Yes"])
    let end = ChatEvent(id: 3, at: 0, kind: "tool_end", callId: "c", tool: "Read", output: ["", "  one", "two"], status: "ok")
    let answer = ChatEvent(id: 4, at: 0, kind: "approval_answered", approvalId: "p", choiceId: "y")
    let rows = chatFeed([start, ask, end, answer], bundle: english.bundle, locale: english.locale)
    #expect(texts(rows) == ["tools: Explored | 1 file read", "allowed: Allowed Bash ls · Yes · by you"])
    // the rows keep the id of the event that opened them
    #expect(rows.map { $0.id } == ["e1", "e2"])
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

@Test func anAnsweredApprovalIsOneLineWithTheChosenLabelAndWhetherItAllowedAndADeclinedOneSaysSo() {
    let choices: [ChatChoice] = [.init(id: "y", label: "Allow for this session", allow: true), .init(id: "n", label: "Decline", allow: false)]
    let ask = ChatEvent(id: 1, at: 0, kind: "approval", tool: "Bash", arg: "pnpm test webhook", approvalId: "p", choices: choices)
    func line(_ choice: String) -> String { texts(chatFeed([ask, ChatEvent(id: 2, at: 0, kind: "approval_answered", approvalId: "p", choiceId: choice)], bundle: english.bundle, locale: english.locale))[0] }
    #expect(line("y") == "allowed: Allowed Bash pnpm test webhook · Allow for this session · by you")
    #expect(line("n") == "declined: Declined Bash pnpm test webhook · Decline · by you")
    // an answer naming a choice the question never had still closes the card
    #expect(line("?") == "declined: Answered Bash pnpm test webhook · by you")
}

@Test func anApprovalThatIsNeitherPendingNorAnsweredIsAPlainLineNotACard() {
    let ask = ChatEvent(id: 1, at: 0, kind: "approval", tool: "Bash", arg: "ls", approvalId: "p", choices: [.init(id: "y", label: "Yes", allow: true)])
    #expect(texts(chatFeed([ask, ChatEvent(id: 2, at: 0, kind: "turn_end", outcome: "interrupted")], bundle: english.bundle, locale: english.locale)) == ["line: Bash ls · no longer waiting for an answer", "stopped"])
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
    #expect(line(end(model: "m", usage: ["input_tokens": 12, "output_tokens": 2500, "total_cost_usd": 0.5])) == "m · 1m · 12 in · 2.5k out")
    // what the calls of the turn read added up is not the context, so it is not called that: only a host that says the last call's size does
    #expect(line(end(model: "m", usage: ["input_tokens": 12, "cache_read_input_tokens": 500_000, "context_tokens": 181_200, "output_tokens": 130])) == "m · 1m · 181.2k context · 130 out")
    #expect(line(end(model: "gpt", usage: ["inputTokens": 900_000, "contextTokens": 95_000], at: 4000)) == "gpt · 4s · 95.0k context")
    // the cache counts toward what the model read
    #expect(line(end(model: "m", usage: ["input_tokens": 2, "cache_read_input_tokens": 22_000, "cache_creation_input_tokens": 100, "output_tokens": 130])) == "m · 1m · 22.1k in · 130 out")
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
        "tools: Worked | 1 other tool",
        "agent: The server is fine, so t",
        "end: sonnet 5.5 · 16s · 2.1k in · 310 out",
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

@Test func theSummaryIsTheNonZeroCountsInOrderSingularWhenOneAndFilesChangedCountDistinctPaths() {
    func summary(_ calls: [[ChatEvent]]) -> String { group(chatFeed(calls.flatMap { $0 }, bundle: english.bundle, locale: english.locale)).summary(bundle: english.bundle, locale: english.locale) }
    #expect(summary([call(1, "Read", "a"), call(2, "Read", "b")]) == "2 files read")
    #expect(summary([call(1, "Read", "a")]) == "1 file read")
    #expect(summary([call(1, "Grep", "x"), call(2, "Glob", "*.ts")]) == "2 searches")
    #expect(summary([call(1, "Grep", "x")]) == "1 search")
    #expect(summary([call(1, "Bash", "a"), call(2, "shell", "b")]) == "2 commands")
    #expect(summary([call(1, "WebFetch", "u")]) == "1 other tool")
    #expect(summary([call(1, "Mystery"), call(2, "Another")]) == "2 other tools")
    // distinct paths: the same file edited, written and patched is one file changed
    #expect(summary([call(1, "Edit", "a.ts"), call(2, "Write", "a.ts"), call(3, "apply_patch", "a.ts")]) == "1 file changed")
    #expect(summary([call(1, "Edit", "a.ts"), call(2, "MultiEdit", "b.ts")]) == "2 files changed")
    // all six, in the order reads, searches, changes, commands, MCP calls, other
    #expect(summary([call(1, "Bash", "x"), call(2, "WebFetch", "u"), call(3, "Edit", "a"), call(4, "Edit", "b"), call(5, "Grep", "q"), call(6, "Read", "a"), call(7, "Read", "b"), call(8, "mcp__linear__create_issue")])
        == "2 files read · 1 search · 2 files changed · 1 command · 1 MCP call · 1 other tool")
    #expect(summary([call(1, "mcp__linear__create_issue"), call(2, "mcp__notion__fetch")]) == "2 MCP calls")
}

@Test func theTitleIsExploredForReadsAndSearchesChangedForAChangeAndWorkedOtherwise() {
    func title(_ calls: [[ChatEvent]]) -> String { group(chatFeed(calls.flatMap { $0 }, bundle: english.bundle, locale: english.locale)).title(bundle: english.bundle, locale: english.locale) }
    #expect(title([call(1, "Read", "a"), call(2, "Grep", "b")]) == "Explored")
    #expect(title([call(1, "Read", "a"), call(2, "Edit", "a")]) == "Changed")
    #expect(title([call(1, "Bash", "ls")]) == "Worked")
    #expect(title([call(1, "Read", "a"), call(2, "Bash", "ls")]) == "Worked")
    #expect(title([call(1, "Mystery")]) == "Worked")
    #expect(title([call(1, "Mystery"), call(2, "Write", "a")]) == "Changed")
}

@Test func theCallsOfAFailedGroupAreMarkedAndTheRowCountsThem() {
    let events = call(1, "Read", "a") + call(2, "Bash", "pnpm test", output: ["boom"], status: "err") + call(3, "Bash", "pnpm lint", status: "err")
    let tools = group(chatFeed(events, bundle: english.bundle, locale: english.locale))
    #expect(tools.failed == 2 && tools.calls.map(\.status) == [.ok, .failed, .failed])
    #expect(tools.calls[1].result(bundle: english.bundle, locale: english.locale) == "failed" && tools.calls[1].output == ["boom"])
}

@Test func aRunStillGoingIsWorkingAndSaysWhatTheAgentIsDoingUntilItsCallEnds() {
    let done = call(1, "Read", "src/a.ts", output: ["x"], at: 1000)
    let running = ChatEvent(id: 10, at: 3000, kind: "tool_start", callId: "c9", tool: "Bash", arg: "pnpm test webhook")
    var tools = group(chatFeed(done + [running], bundle: english.bundle, locale: english.locale))
    #expect(tools.isWorking && tools.title(bundle: english.bundle, locale: english.locale) == "Working" && tools.doing(bundle: english.bundle, locale: english.locale) == "Running pnpm test webhook" && tools.durationMs == nil)
    #expect(tools.summary(bundle: english.bundle, locale: english.locale) == "1 file read · 1 command")
    // the next event that arrives completes it in place
    let end = ChatEvent(id: 11, at: 9000, kind: "tool_end", callId: "c9", tool: "Bash", output: ["ok"], status: "ok")
    tools = group(chatFeed(done + [running, end], bundle: english.bundle, locale: english.locale))
    #expect(tools.isWorking == false && tools.doing(bundle: english.bundle, locale: english.locale) == nil && tools.title(bundle: english.bundle, locale: english.locale) == "Worked" && tools.durationMs == 8000)
    // a turn that ends with a call still going (stopped, or failed) does not leave the row working
    let stopped = group(chatFeed(done + [running, ChatEvent(id: 12, at: 4000, kind: "turn_end", outcome: "aborted")], bundle: english.bundle, locale: english.locale))
    #expect(stopped.isWorking == false && stopped.calls.map(\.status) == [.ok, .stopped])
    #expect(["Reading a", "Searching b", "Editing c", "Using Mystery d"] == [("Read", "a"), ("Grep", "b"), ("Edit", "c"), ("Mystery", "d")].map {
        group(chatFeed([ChatEvent(id: 1, at: 0, kind: "tool_start", callId: "x", tool: $0.0, arg: $0.1)], bundle: english.bundle, locale: english.locale)).doing(bundle: english.bundle, locale: english.locale)!
    })
}

@Test func aNoticeFromTheHostIsAPlainLineAndNeverTheBannerThatOffersTryAgain() {
    let rows = chatFeed([
        ChatEvent(id: 1, at: 0, kind: "user", text: "go"),
        ChatEvent(id: 2, at: 1, kind: "notice", text: "The agent could not find this conversation"),
    ], bundle: english.bundle, locale: english.locale)
    #expect(rows.last == .line(id: "e2", text: "The agent could not find this conversation"))
    #expect(openOutcome(rows) == nil)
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

@Test func aChangeOfAgentIsItsOwnRowWithBothAgentsAndWordsOfWhatCarriedOver() {
    let rows = chatFeed([
        ChatEvent(id: 1, at: 0, kind: "user", text: "Hola"),
        ChatEvent(id: 2, at: 1, kind: "notice", text: "The agent changed from claude-teams-lu to codex. ...", switched: .init(from: "claude-teams-lu", to: "codex", fromModel: "claude-sonnet-5-5", toModel: "gpt-5")),
    ], bundle: english.bundle, locale: english.locale)
    #expect(rows.last == .switched(id: "e2", .init(from: "claude-teams-lu", to: "codex", fromModel: "claude-sonnet-5-5", toModel: "gpt-5")) && rows.last?.id == "e2")
    #expect(handoffDetail(to: "codex", bundle: english.bundle, locale: english.locale) == "codex goes on from a selection of the messages above and can read the rest. Reasoning and tool results did not carry over.")
    #expect(openOutcome(rows) == nil)
}

@Test func aTurnThatEndsInAnErrorMarksItsLastRunFailedAndAnAnswerAfterTheRunKeepsItClean() {
    let ended = chatFeed([
        ChatEvent(id: 1, at: 0, kind: "user", text: "go"),
        ChatEvent(id: 2, at: 1, kind: "tool_start", callId: "a", tool: "Bash", arg: "pnpm test"),
        ChatEvent(id: 3, at: 2, kind: "error", text: "boom"),
        ChatEvent(id: 4, at: 3, kind: "turn_end", outcome: "error"),
    ], bundle: english.bundle, locale: english.locale)
    #expect(group(ended).erred && group(ended).title(bundle: english.bundle, locale: english.locale) == "Failed" && group(ended).isWorking == false)
    let answered = chatFeed([
        ChatEvent(id: 1, at: 0, kind: "user", text: "go"),
        ChatEvent(id: 2, at: 1, kind: "tool_start", callId: "a", tool: "Bash", arg: "ls"),
        ChatEvent(id: 3, at: 2, kind: "tool_end", callId: "a", tool: "Bash", status: "ok"),
        ChatEvent(id: 4, at: 3, kind: "assistant", text: "done"),
        ChatEvent(id: 5, at: 4, kind: "turn_end", outcome: "error"),
    ], bundle: english.bundle, locale: english.locale)
    #expect(group(answered).erred == false)
}

@Test func aTurnStoppedToSendAMessageReadsAsStoppedAndThenTheNewMessageAndItsCallsAreNotEnded() {
    let events = [
        ChatEvent(id: 1, at: 0, kind: "user", text: "first"),
        ChatEvent(id: 2, at: 1, kind: "tool_start", callId: "a", tool: "Bash", arg: "sleep 60"),
        ChatEvent(id: 3, at: 2, kind: "turn_end", outcome: "interrupted"),
        ChatEvent(id: 4, at: 3, kind: "user", text: "instead"),
        ChatEvent(id: 5, at: 4, kind: "tool_start", callId: "b", tool: "Bash", arg: "pnpm test"),
    ]
    let rows = chatFeed(events, bundle: english.bundle, locale: english.locale)
    #expect(texts(rows).filter { $0.hasPrefix("tools") == false } == ["user: first", "end: 0s", "stopped", "user: instead"])
    let calls = rows.compactMap { if case .tools(_, let group) = $0 { group } else { nil } }
    #expect(calls.count == 2 && calls[0].isWorking == false && calls[0].calls.map(\.status) == [.stopped])
    #expect(calls[1].isWorking && openOutcome(rows) == nil)
}

@Test func textBetweenCallsOpensANewRowAndTheCallsOfOneRunStayTogetherWhateverOrderTheyEnd() {
    let a = call(1, "Read", "a"), b = call(2, "Read", "b")
    // the second call starts before the first ends: still one run, the results land on their own call
    let events = [a[0], b[0], b[1], a[1], ChatEvent(id: 20, at: 0, kind: "assistant", text: "ok")] + call(3, "Read", "c")
    let rows = chatFeed(events, bundle: english.bundle, locale: english.locale)
    #expect(texts(rows) == ["tools: Explored | 2 files read", "agent: ok", "tools: Explored | 1 file read"])
    #expect(group(rows).calls.map(\.arg) == ["a", "b"] && group(rows).calls.allSatisfy { $0.status == .ok })
}

@Test func theTimeOfAGroupIsFromItsFirstStartToItsLastEnd() {
    let rows = chatFeed(call(1, "Read", "a", at: 1000, took: 500) + call(2, "Bash", "b", at: 2000, took: 4000), bundle: english.bundle, locale: english.locale)
    #expect(group(rows).durationMs == 5000)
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

@Test func aBackgroundTaskKnowsWhenItBeganAndWhatNamesIt() throws {
    let task = try JSONDecoder().decode(BackgroundTask.self, from: Data(#"{"id":"b","kind":"local_bash","description":"pnpm build","startedAt":1792000000000}"#.utf8))
    #expect(task.startedAt == Date(timeIntervalSince1970: 1_792_000_000) && task.name == "pnpm build")
    // a host that does not say when, and a task the agent did not describe
    let bare = try JSONDecoder().decode(BackgroundTask.self, from: Data(#"{"id":"c","kind":"monitor","description":""}"#.utf8))
    #expect(bare.startedAt == nil && bare.name == "monitor")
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
    /// The tasks `stopTask` refuses, by id, when the others stop.
    var refusingTasks: [String: ControlError] = [:]
    /// The state the host reports with its events; nil leaves the model's as it was (idle).
    var state: SessionRecord.State?
    /// Whether the host says a turn is open with its events; nil is an older host that does not say.
    var turn: Bool?
    /// The folder the summary of `events` says the session works from.
    var baseFolder: String?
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
        summaryHasLive ? SessionFacts(agent: "claude", archived: archivedSession, live: live, background: background, baseFolder: baseFolder) : nil
    }
    func resume(_ id: String) async throws {
        resumed += 1
        if let refusing { throw refusing }
    }
    func send(_ id: String, _ text: String) async throws { sent.append(text) }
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
        return ChatEvents(events: page, cursor: page.last?.id ?? min(after, events.last?.id ?? 0), streaming: streaming, state: state, turn: turn, options: options, commands: commands, preparation: preparation, facts: facts, progress: progress, dbId: dbId)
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
        return ChatEvents(events: page, cursor: page.last?.id ?? 0, streaming: streaming, state: state, turn: turn, options: options, commands: commands, preparation: preparation, facts: facts, progress: progress, more: older.count > page.count, dbId: dbId)
    }
}

private func say(_ id: Int) -> ChatEvent { ChatEvent(id: id, at: id, kind: "assistant", text: "m\(id)") }

@MainActor @Test func thePollAsksByCursorInPagesOfAtMost200AndStopsAtANonFullPage() async {
    let host = ScriptedHost()
    host.events = (1...450).map(say)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    // a session the model holds nothing of is opened from its tail, in one request
    #expect(host.tails.map(\.limit) == [100] && host.tails[0].before == nil && host.asked.isEmpty)
    #expect(model.cursor == 450 && model.rows.count == 100 && model.loaded)
    // the next round asks from the cursor and finds only what is new
    host.events.append(say(451))
    await model.poll()
    #expect(host.asked.map(\.after) == [450] && model.rows.count == 101)
    // a page that is exactly full is followed by one more, which is empty
    host.events += (452...651).map(say)
    await model.poll()
    #expect(model.cursor == 651 && host.asked.suffix(2).map(\.after) == [451, 651] && host.asked.allSatisfy { $0.limit == 200 })
}

// A project deleted from disk leaves its idle sessions as history: a notice says their folder is gone and a send is refused (docs/adr/0040).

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

@MainActor @Test func aSessionOfAnotherHostIsNeverJudgedByThisMacsDisk() async {
    let host = ScriptedHost()
    host.state = .idle
    host.baseFolder = "/Users/someone-else/project"
    // the path is not on this Mac, and that says nothing about the host the session lives on
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(host: "2F4C1A9E-0000-4000-8000-000000000001", id: "s"), log: { _ in }, folderExists: { _ in false })
    await model.poll()
    #expect(model.folderGone == false)
}

@MainActor @Test func theFolderNoticeIsOnlyForAnIdleSessionWhoseFolderIsReallyGone() async {
    func read(_ prepare: (ScriptedHost) -> Void, exists: Bool = false) async -> Bool {
        let host = ScriptedHost()
        host.baseFolder = "/projects/gone"
        prepare(host)
        let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, folderExists: { _ in exists })
        await model.poll()
        return model.folderGone
    }
    #expect(await read { $0.state = .idle })
    // the folder is there, or the session works, or waits, or is being prepared (a clone has not made its folder yet), or failed preparing, or is archived, or the host does not say
    #expect(await read({ $0.state = .idle }, exists: true) == false)
    #expect(await read { $0.state = .working } == false)
    #expect(await read { $0.state = .waitingApproval } == false)
    #expect(await read { $0.state = .preparing } == false)
    #expect(await read { $0.state = .idle; $0.preparation = .failed } == false)
    #expect(await read { $0.state = .idle; $0.archivedSession = true } == false)
    #expect(await read { $0.state = .idle; $0.baseFolder = nil } == false)
    // an idle session in a folder that is there is sent to as ever
}

@MainActor @Test func aSessionWhoseFolderIsThereIsSentToAsEver() async {
    let host = ScriptedHost()
    host.state = .idle
    host.baseFolder = "/projects/app"
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, folderExists: { _ in true })
    await model.poll()
    model.draft = "hello"
    await model.submit()
    #expect(model.folderGone == false && model.refusal == nil && host.sent == ["hello"])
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

@MainActor @Test func aFailedPollIsSaidOnceAndTheNextOneThatWorksClearsIt() async {
    let host = ScriptedHost()
    host.events = [say(1)]
    var logged: [String] = []
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { logged.append($0) })
    await model.poll()
    host.failing = ControlError.closed
    await model.poll()
    await model.poll()
    #expect(model.failure == "The sessions service is not answering" && model.rows.count == 1 && logged.count == 1)
    host.failing = nil
    host.events.append(say(2))
    await model.poll()
    #expect(model.failure == nil && model.rows.count == 2)
    host.failing = ControlError.remote(.words("unknown session"))
    await model.poll()
    #expect(model.failure == "unknown session" && logged.count == 2)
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

@MainActor @Test func theLongestWaitIsUnderAMinuteSoTheHostKeepsHearingFromTheApp() {
    #expect(conversationPause < 60)
    for failures in 1...40 {
        for state in [ViewingState.focused, .visible] {
            #expect((conversationWait(state: state, turnRunning: true, failures: failures) ?? 0) <= 30)
        }
    }
    for state in [ViewingState.hidden, .asleep] { #expect(conversationWait(state: state, turnRunning: true, failures: 0) == nil) }
    // a person who looks does not wait long for a host that came back: 0.5, 1, 2, 4 and then 5
    #expect((1...7).map { conversationWait(state: .focused, turnRunning: false, failures: $0) } == [0.5, 1, 2, 4, 5, 5, 5])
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

@MainActor @Test func aSendCutsTheWaitOfAnIdleSessionShortSoTheTurnIsReadAtOnce() async {
    let host = ScriptedHost()
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, viewing: Viewing())
    #expect(model.nap.wakes == 0)
    model.draft = "hello"
    await model.submit()
    #expect(model.nap.wakes == 1 && host.sent == ["hello"])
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
    for _ in 0..<1000 where model.nap.wakes == 0 { try? await Task.sleep(for: .milliseconds(10)) }
    #expect(model.nap.wakes == 1)
    // and it is armed again for the next change
    viewing.update(appActive: false, windowShown: true, asleep: false, lowPower: false, pace: pace)
    for _ in 0..<1000 where model.nap.wakes == 1 { try? await Task.sleep(for: .milliseconds(10)) }
    #expect(model.nap.wakes == 2)
    running.cancel()
    await running.value
    // and it stops watching with the task: a change after that wakes no one
    let after = model.nap.wakes
    viewing.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: pace)
    try? await Task.sleep(for: .milliseconds(100))
    #expect(model.nap.wakes == after)
}

@MainActor @Test func aHostThatSaysWhetherTheSessionRunsInItsEventsIsAskedForNoList() async {
    let host = ScriptedHost()
    host.background = [BackgroundTask(id: "b", kind: "local_bash", description: "pnpm build")]
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hi")]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    await model.poll()
    #expect(host.listed.isEmpty)
    #expect(model.live && model.archived == false && model.agent == "claude" && model.background.map(\.id) == ["b"])
    // what the summary says now is what the model shows now
    host.live = false
    host.background = []
    await model.poll()
    #expect(host.listed.isEmpty && model.live == false && model.background.isEmpty)
}

@MainActor @Test func anArchivedSessionIsKnownFromItsEventsAndAsksForNoList() async {
    let host = ScriptedHost()
    host.archivedSession = true
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hi")]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(host.listed.isEmpty && model.archived && model.live == false && model.agent == "claude" && model.background.isEmpty)
}

@MainActor @Test func anArchivedSessionTheHostSaysIsLiveStaysArchivedWithNoBackgroundAndNotAsleep() async {
    // close, archive, then resume: the host's summary says archived and live, with what the agent waits for
    let host = ScriptedHost()
    host.archivedSession = true
    host.live = true
    host.background = [BackgroundTask(id: "b", kind: "local_bash", description: "pnpm build")]
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hi")]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(host.listed.isEmpty && model.archived && model.live == false && model.background.isEmpty && model.asleep == false)
}

@MainActor @Test func aSessionBeingPreparedIsNotShownAsClosedWhenTheSummaryOfItsEventsSaysSo() async {
    let host = ScriptedHost()
    host.live = false
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hi")]
    let closed = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await closed.poll()
    #expect(closed.asleep)
    host.state = .preparing
    let preparing = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await preparing.poll()
    #expect(preparing.asleep == false && host.listed.isEmpty)
}

private let build = BackgroundTask(id: "p1", kind: "local_bash", description: "pnpm build", agentWork: false)
private let watch = BackgroundTask(id: "p2", kind: "local_bash", description: "", agentWork: false)
private let review = BackgroundTask(id: "a1", kind: "local_agent", description: "Review the diff")

@MainActor @Test func theProcessesCardSaysWhatRunsWhetherStopIsOfferedAndGoesWithTheLastProcess() async {
    let host = ScriptedHost()
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hi")]
    host.background = [build]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    // one process: it runs, and each row has its Stop
    let one = model.processesCard
    #expect(one?.running.map(\.id) == ["p1"] && one?.counts == BackgroundCounts(running: 1, finished: 0))
    #expect(one?.spoken(bundle: english.bundle, locale: english.locale) == "Processes, 1 running, 0 ended")
    // several: the line has Stop all
    host.background = [build, watch]
    await model.poll()
    #expect(model.processesCard?.running.count == 2 && model.processesCard?.stopAllHelp(bundle: english.bundle, locale: english.locale) == "Stop all the processes")
    // a subagent is no process: with one too the grey card lists only the process, and with only a subagent there is no grey card
    host.background = [build, review]
    await model.poll()
    #expect(model.processesCard?.running.map(\.id) == ["p1"])
    host.background = [review]
    await model.poll()
    #expect(model.processesCard == nil)
    // gone with the last process
    host.background = []
    await model.poll()
    #expect(model.processesCard == nil)
}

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

@MainActor @Test func theConversationListsWhatTheMainAgentLaunchedAndTheSubagentViewWhatThatSubagentLaunched() async {
    let host = ScriptedHost()
    host.events = scopedEvents
    host.state = .working
    host.background = [mainProcess, subagentProcess, strayProcess]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    // the conversation: the main agent's subagent and processes (a process whose launcher is no subagent the events show is its own), none of the nested ones
    #expect(model.subagents.subagents.map(\.id) == ["s1"])
    #expect(model.processesCard?.running.map(\.id) == ["b1", "b3"])
    #expect(model.processesCard?.ended.map(\.id) == ["p1"])
    // the view of s1: what s1 launched, and what the main agent did is not there
    model.show(subagent: "s1")
    #expect(model.subagents.subagents.map(\.id) == ["n1"])
    #expect(model.processesCard?.running.map(\.id) == ["b2"])
    #expect(model.processesCard?.ended.map(\.id) == ["p2"])
    // the view of its own nested subagent launched nothing: no list and no button
    model.show(subagent: "n1")
    #expect(model.subagents.subagents.isEmpty && model.processesCard == nil)
    // and Back is the conversation's again
    model.show(subagent: nil)
    #expect(model.subagents.subagents.map(\.id) == ["s1"] && model.processesCard?.ended.map(\.id) == ["p1"])
}

@MainActor @Test func processesNeverHoldTheSessionWorkingAndAnEndedOneStaysAfterTheLastRunningLeaves() async {
    let host = ScriptedHost()
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hi"), ChatEvent(id: 2, at: 2, kind: "process", text: "swift build", taskId: "p1", state: "stopped", ms: 5, taskType: "local_bash")]
    host.background = [mainProcess]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.busy == false && model.working == false)
    #expect(model.processesCard?.counts == BackgroundCounts(running: 1, finished: 1))
    host.background = []
    await model.poll()
    // nothing runs and one ended: the segment stays, quiet
    #expect(model.processesCard?.counts == BackgroundCounts(running: 0, finished: 1))
    // a process that is both running and told ended counts once, as running
    host.background = [BackgroundTask(id: "p1", kind: "local_bash", description: "swift build", agentWork: false)]
    await model.poll()
    #expect(model.processesCard?.counts == BackgroundCounts(running: 1, finished: 0))
}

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

@MainActor @Test func stopOnARowStopsThatProcessAndStopAllStopsEachOfThemWithoutAnInterrupt() async {
    let host = ScriptedHost()
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hi")]
    host.background = [build, watch, review]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    await model.stopTask("p2")
    #expect(host.stopped == ["s p2"])
    await model.stopProcesses()
    // each process, one at a time, and never the agent work or an interrupt (with no turn running it would stop the subagent as well)
    #expect(host.stopped == ["s p2", "s p1", "s p2"] && host.interrupts == 0)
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

@MainActor @Test func aHostWhoseEventsLeaveOutLiveIsStillReadFromItsLists() async {
    let host = ScriptedHost()
    host.summaryHasLive = false
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "hi")]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(host.listed == [false] && model.live && model.agent == "claude")
    host.archivedSession = true
    await model.poll()
    #expect(host.listed == [false, false, true] && model.archived && model.live == false)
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

// MARK: the steps of a preparation

private func step(_ id: Int, _ step: String, _ status: String, _ detail: String? = nil) -> ChatEvent {
    ChatEvent(id: id, at: id, kind: "step", status: status, step: step, detail: detail)
}

@Test func theStepsMakeOneRowEachInTheOrderTheyStartedWithTheLastStatusAndALineInWords() {
    let rows = preparationSteps(
        [step(1, "clone", "running"), step(2, "clone", "done"), step(3, "agent", "running"), say(4), step(5, "agent", "done"), step(6, "message", "running")],
        preparation: .running, bundle: english.bundle, locale: english.locale
    )
    #expect(rows.map(\.step) == ["clone", "agent", "message"] && rows.map(\.status) == [.done, .done, .running])
    #expect(rows.map(\.line) == ["Cloned the repository", "Started the agent", "Waiting for the agent to answer…"])
    #expect(rows.allSatisfy { $0.reason == nil && $0.progress == nil })
}

@Test func aFailedStepShowsItsReasonAndOnlyTheRunningOneTakesTheProgress() {
    let failed = preparationSteps([step(1, "clone", "done"), step(2, "worktree", "failed", "A branch called carrier/x already exists")], preparation: .failed, progress: "Receiving objects: 45%", bundle: english.bundle, locale: english.locale)
    #expect(failed.map(\.status) == [.done, .failed] && failed[1].reason == "A branch called carrier/x already exists" && failed[1].line == "Could not make the worktree")
    #expect(failed.allSatisfy { $0.progress == nil })
    let cloning = preparationSteps([step(1, "clone", "running")], preparation: .running, progress: "Receiving objects: 45%", bundle: english.bundle, locale: english.locale)
    #expect(cloning.first?.progress == "Receiving objects: 45%" && cloning.first?.line == "Cloning the repository…")
}

@Test func aStepThatRunsAgainAfterFailingTakesItsPlaceInTheSameRowWithoutTheOldReason() {
    let rows = preparationSteps([step(1, "agent", "failed", "claude is not logged in"), step(2, "agent", "running")], preparation: .running, bundle: english.bundle, locale: english.locale)
    #expect(rows.count == 1 && rows[0].status == .running && rows[0].reason == nil)
}

private func actionStep(_ id: Int, _ name: String, _ when: String, _ status: String, _ detail: String? = nil) -> ChatEvent {
    ChatEvent(id: id, at: id, kind: "step", status: status, step: "action", detail: detail, action: name, when: when)
}

@Test func eachActionIsARowOfItsOwnNamedByItsTitleWithTheTerminalIconAndTheOtherStepsHaveNone() {
    let rows = preparationSteps(
        [step(1, "clone", "done"), actionStep(2, "Install", "afterClone", "running"), actionStep(3, "Install", "afterClone", "done"), step(4, "worktree", "done"),
         actionStep(5, "Install", "newWorktree", "running"), actionStep(6, "Copy env", "newWorktree", "failed", "Copy env failed with exit code 1: no such file")],
        preparation: .failed, progress: "resolving", bundle: english.bundle, locale: english.locale
    )
    #expect(rows.map(\.line) == ["Cloned the repository", "Ran Install", "Made the worktree", "Running Install…", "Copy env failed"])
    #expect(rows.map(\.icon) == [nil, .terminal, nil, .terminal, .terminal])
    #expect(Set(rows.map(\.id)).count == 5)
    #expect(rows[3].progress == "resolving" && rows[4].reason == "Copy env failed with exit code 1: no such file")
    // the outline keeps each row's icon and its own id
    #expect(preparationOutline(rows, bundle: english.bundle, locale: english.locale).prefix(5).map(\.icon) == [nil, .terminal, nil, .terminal, .terminal])
    #expect(Set(preparationOutline(rows, bundle: english.bundle, locale: english.locale).map(\.id)).count == preparationOutline(rows, bundle: english.bundle, locale: english.locale).count)
}

@Test func aRestoreListsOnlyTheStepsFromItsWorktreeMarkerThatEndTheLogAndNotTheStepsOfEarlierTurns() {
    let log = [
        step(1, "worktree", "running"), step(2, "worktree", "done"), actionStep(3, "Install", "newWorktree", "done"), step(4, "agent", "done"), step(5, "message", "done"), say(6),
        step(7, "worktree", "running"), step(8, "worktree", "done"), actionStep(9, "Install", "newWorktree", "done"), ChatEvent(id: 10, at: 10, kind: "notice", text: "x"),
        actionStep(11, "Copy env", "newWorktree", "running"),
    ]
    let restore = preparationSteps(log, preparation: .running, progress: "copying", restoring: true, bundle: english.bundle, locale: english.locale)
    #expect(restore.map(\.line) == ["Made the worktree", "Ran Install", "Running Copy env…"] && restore.map(\.progress) == [nil, nil, "copying"])
    // the same log read as a preparation lists every step, as before
    #expect(preparationSteps(log, preparation: .running, bundle: english.bundle, locale: english.locale).map(\.step) == ["worktree", "action", "agent", "message", "action"])
    // a restore whose first action has not started lists the worktree row, and the steps of the turns before it are not its own
    #expect(preparationSteps(Array(log.prefix(7)), preparation: .running, restoring: true, bundle: english.bundle, locale: english.locale).map(\.line) == ["Making the worktree…"])
    #expect(preparationSteps(Array(log.prefix(8)), preparation: .running, restoring: true, bundle: english.bundle, locale: english.locale).map(\.line) == ["Made the worktree"])
    // a restore whose worktree could not come back says why
    let failed = preparationSteps(Array(log.prefix(6)) + [step(7, "worktree", "running"), step(8, "worktree", "failed", "gone")], preparation: .running, restoring: true, bundle: english.bundle, locale: english.locale)
    #expect(failed.map(\.status) == [.failed] && failed.first?.reason == "gone")
}

@Test func restoresOneAfterTheOtherListOnlyTheLastAndOneThatGoesOnKeepsTheFirstTrysFinishedActions() {
    // two restores with no other step between them: only the last one's rows
    let back = [
        step(1, "worktree", "running"), step(2, "worktree", "done"), actionStep(3, "Install", "newWorktree", "done"), actionStep(4, "Old only", "newWorktree", "done"),
        step(5, "worktree", "running"), step(6, "worktree", "done"), actionStep(7, "Install", "newWorktree", "running"),
    ]
    #expect(preparationSteps(back, preparation: .running, restoring: true, bundle: english.bundle, locale: english.locale).map(\.line) == ["Made the worktree", "Running Install…"])
    // a restore that stopped and goes on has the one marker of its first try, and the actions it finished still show
    let resumed = [step(1, "message", "done"), step(2, "worktree", "running"), step(3, "worktree", "done"), actionStep(4, "Install", "newWorktree", "done"), actionStep(5, "Copy env", "newWorktree", "failed"), actionStep(6, "Copy env", "newWorktree", "running")]
    #expect(preparationSteps(resumed, preparation: .running, restoring: true, bundle: english.bundle, locale: english.locale).map(\.line) == ["Made the worktree", "Ran Install", "Running Copy env…"])
    // a log from before the marker: the trailing actions, as they were
    let old = [step(1, "message", "done"), actionStep(2, "Install", "newWorktree", "done"), actionStep(3, "Copy env", "newWorktree", "running")]
    #expect(preparationSteps(old, preparation: .running, restoring: true, bundle: english.bundle, locale: english.locale).map(\.line) == ["Ran Install", "Running Copy env…"])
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
}

@Test func theListEndsWhenTheSessionIsNotBeingPreparedAnyMoreOrTheHostSaysNothing() {
    let events = [step(1, "agent", "done"), step(2, "message", "done")]
    #expect(preparationSteps(events, preparation: nil, bundle: english.bundle, locale: english.locale).isEmpty)
    #expect(preparationSteps([], preparation: .running, bundle: english.bundle, locale: english.locale).isEmpty)
    // a step or a status this app does not know does not break the list
    #expect(preparationSteps([step(1, "later", "running"), step(2, "agent", "paused")], preparation: .running, bundle: english.bundle, locale: english.locale).map(\.line) == ["Working on later…"])
}

@MainActor @Test func theModelKeepsTheStepsWhileTheHostPreparesAndDropsThemWhenTheAgentAnswers() async {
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
    // the agent answered: the host ends the preparation and the list goes
    host.preparation = nil
    host.progress = nil
    host.events += [step(2, "clone", "done"), step(3, "message", "done"), say(4)]
    await model.poll()
    #expect(model.steps.isEmpty && model.rows.count == 1)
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

@MainActor @Test func cancelOfARestoreHasNoPlanAndIsNotARefusal() async {
    let host = ScriptedHost()
    host.preparation = .running
    host.cancelPlan = nil
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    #expect(await model.cancelPreparation() == nil)
    #expect(host.cancelled == 1 && model.preparationRefusal == nil)
}

@MainActor @Test func cancelGivesBackThePlanTheHostStoredWithTheText() async {
    let host = ScriptedHost()
    host.preparation = .running
    host.cancelPlan = SessionPlan(agent: "claude", folder: "/w/api", branch: "feat/x", text: "build it")
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    let plan = await model.cancelPreparation()
    #expect(host.cancelled == 1 && plan == host.cancelPlan && model.preparationRefusal == nil)
}

// MARK: following new output

/// A model that has read what the host has and is told whether it follows and whether the view is at the end, then reads one more message.
@MainActor private func scrolls(follows: Bool, atEnd: Bool) async -> Int {
    let host = ScriptedHost()
    host.events = [say(1)]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    (model.followsOutput, model.atEnd) = (follows, atEnd)
    let before = model.scrolls
    host.events.append(say(2))
    await model.poll()
    return model.scrolls - before
}

@MainActor @Test func withFollowOnNewOutputScrollsToTheEndWhileThePersonIsAtTheEnd() async {
    #expect(await scrolls(follows: true, atEnd: true) == 1)
}

@MainActor @Test func withFollowOnNewOutputLeavesAPersonWhoScrolledUpWhereTheyAre() async {
    #expect(await scrolls(follows: true, atEnd: false) == 0)
}

@MainActor @Test func withFollowOffTheViewNeverScrollsByItself() async {
    #expect(await scrolls(follows: false, atEnd: true) == 0)
    #expect(await scrolls(follows: false, atEnd: false) == 0)
}

@MainActor @Test func aPollThatBringsNothingNewDoesNotScroll() async {
    let host = ScriptedHost()
    host.events = [say(1)]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    let before = model.scrolls
    await model.poll()
    #expect(model.scrolls == before)
}

@MainActor @Test func theTextBeingWrittenCountsAsNewOutput() async {
    let host = ScriptedHost()
    host.events = [say(1)]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    let before = model.scrolls
    host.streaming = "Hel"
    await model.poll()
    #expect(model.scrolls == before + 1)
}

@MainActor @Test func aMessageKnowsWhenItWasWrittenAndTheOneInProgressDoesNot() async {
    let host = ScriptedHost()
    host.events = [ChatEvent(id: 1, at: 1_000, kind: "user", text: "hi"), ChatEvent(id: 2, at: 2_000, kind: "assistant", text: "hello"), ChatEvent(id: 3, at: 3_000, kind: "turn_end")]
    host.streaming = "more"
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.times == ["e1": 1_000, "e2": 2_000, "e3": 3_000])  // a turn that ended has its time too: a `/clear`'s cut is its row
    #expect(model.times["streaming"] == nil)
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

@Test func aThoughtThatCameFirstGivesItsRunItsIdAndASoloThoughtCountsItsTimeFromTheStartOfTheTurn() throws {
    let user = ChatEvent(id: 1, at: 1000, kind: "user", text: "go")
    let think = ChatEvent(id: 2, at: 4000, kind: "reasoning", text: "Hm.")
    let alone = try #require(runs(chatFeed([user, think], bundle: english.bundle, locale: english.locale)).first)
    #expect(alone.durationMs == 3000 && alone.startedAt == 1000 && alone.isWorking == false)
    // with a call the run counts from its first step
    let withCall = chatFeed([user, think] + call(2, "Bash", "ls", at: 4100, took: 400), bundle: english.bundle, locale: english.locale)
    let group = try #require(runs(withCall).first)
    #expect(group.startedAt == 4000 && group.durationMs == 500)
    #expect(withCall[1].id == "e2" && group.title(bundle: english.bundle, locale: english.locale) == "Worked")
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

@Test func theClosingLineOfATurnWithReasoningFoldsIntoItsMessage() {
    let rows = chatFeed([
        ChatEvent(id: 1, at: 0, kind: "user", text: "go"), ChatEvent(id: 2, at: 1, kind: "reasoning", text: "Hm."),
        ChatEvent(id: 3, at: 2, kind: "assistant", text: "done"), ChatEvent(id: 4, at: 9000, kind: "turn_end", outcome: "ok", model: "claude-sonnet-5-5"),
    ], bundle: english.bundle, locale: english.locale)
    let folded = foldingClosingLines(rows)
    #expect(folded.rows.map(\.id) == ["e1", "e2", "e3"])
    #expect(folded.lines["e3"]?.text(bundle: english.bundle, locale: english.locale) == "sonnet 5.5 · 9s")
}

@Test func theRunTheAgentWorksInIsTheLastOneUntilAMessageComesAfterIt() {
    let user = ChatEvent(id: 1, at: 1, kind: "user", text: "go")
    let think = ChatEvent(id: 2, at: 2, kind: "reasoning", text: "Hm.")
    #expect(workInProgress(in: chatFeed([user], bundle: english.bundle, locale: english.locale)) == nil)
    #expect(workInProgress(in: chatFeed([user, think], bundle: english.bundle, locale: english.locale)) == "e2")
    #expect(workInProgress(in: chatFeed([user, think] + call(2, "Bash", "ls"), bundle: english.bundle, locale: english.locale)) == "e2")
    // the answer began, or the turn ended: the work is over
    #expect(workInProgress(in: chatFeed([user, think], streaming: "Hel", bundle: english.bundle, locale: english.locale)) == nil)
    #expect(workInProgress(in: chatFeed([user, think, ChatEvent(id: 9, at: 9, kind: "turn_end", outcome: "ok")], bundle: english.bundle, locale: english.locale)) == nil)
    // an answered approval is a line between, and the run is still the one
    let ask = ChatEvent(id: 3, at: 3, kind: "approval", tool: "Bash", arg: "ls", approvalId: "p", choices: [])
    let answered = chatFeed([user, think, ask, ChatEvent(id: 4, at: 4, kind: "approval_answered", approvalId: "p", choiceId: "y")], bundle: english.bundle, locale: english.locale)
    #expect(workInProgress(in: answered) == "e2")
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
    #expect(rows == ["user: hi", "agent: m2", "end: sonnet 5.5 · 2s · 38.8k context · 27 out", "user: /clear", "cleared: 38.8k tokens freed", "user: and now?", "agent: m7", "end: sonnet 5.5 · 2s · 1.9k context · 22 out"])
}

@Test func theContextAfterAClearIsNoneUntilAnotherTurnTellsIt() {
    let after = chatFeed([person(1, "hi"), turnEnd(2, ["context_tokens": 38_800]), person(3, "/clear"), turnEnd(4, nil)], bundle: english.bundle, locale: english.locale)
    #expect(contextUse(after) == nil)
    #expect(contextUse(chatFeed([person(1, "hi"), turnEnd(2, ["context_tokens": 38_800])], bundle: english.bundle, locale: english.locale))?.tokens == 38_800)
    // a second clear frees nothing and says so by saying nothing of it
    let twice = texts(chatFeed([person(1, "a"), turnEnd(2, ["context_tokens": 5_000]), person(3, "/clear"), turnEnd(4, nil), person(5, "/clear"), turnEnd(6, nil)], bundle: english.bundle, locale: english.locale))
    #expect(twice.filter { $0.hasPrefix("cleared") } == ["cleared: 5.0k tokens freed", "cleared: "])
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
    #expect(texts(chatFeed(events, bundle: english.bundle, locale: english.locale)) == ["user: hi", "agent: m2", "end: sonnet 5.5 · 2s · 142.3k context", "user: /compact", "compacted: Context compacted | 142.3k → 18.4k tokens | −87%", "user: and now?"])
}

@Test func anAutoCompactInTheMiddleOfATurnCutsWithoutTheCommandAndTheTurnKeepsItsOwnLine() {
    let events = [person(1, "go"), say(2), compact(3, trigger: "auto", before: 181_000, after: 22_000), say(4), turnEnd(5, ["context_tokens": 25_000])]
    #expect(texts(chatFeed(events, bundle: english.bundle, locale: english.locale)) == ["user: go", "agent: m2", "compacted: Context compacted | auto · 181.0k → 22.0k tokens | −88%", "agent: m4", "end: sonnet 5.5 · 4s · 25.0k context"])
}

@Test func whatACompactDoesNotSayIsLeftOutAndAFailureSaysWhyAndChangesNothing() {
    #expect(Compaction(auto: false).sizes(bundle: english.bundle, locale: english.locale) == nil && Compaction(auto: false).saved == nil)
    #expect(Compaction(auto: true).sizes(bundle: english.bundle, locale: english.locale) == "auto")
    #expect(Compaction(after: 18_400).sizes(bundle: english.bundle, locale: english.locale) == "18.4k tokens left" && Compaction(before: 142_300).sizes(bundle: english.bundle, locale: english.locale) == nil)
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
    #expect(ContextUse(tokens: 45_700, window: 1_000_000).text(bundle: english.bundle, locale: english.locale) == "45.7k of 1M")
    #expect(ContextUse(tokens: 45_700, window: 200_000).text(bundle: english.bundle, locale: english.locale) == "45.7k of 200.0k")
    #expect(ContextUse(tokens: 1_250_000, window: 1_500_000).text(bundle: english.bundle, locale: english.locale) == "1.3M of 1.5M")
    #expect(ContextUse(tokens: 900).text(bundle: english.bundle, locale: english.locale) == "900")
}

@Test func aClosingLineThatStaysARowSaysTheModelAsAPersonDoes() {
    #expect(TurnSummary(model: "claude-sonnet-5-5", duration: "9s").text(bundle: english.bundle, locale: english.locale) == "sonnet 5.5 · 9s")
    #expect(TurnSummary(model: "gpt-5-codex", duration: "9s").text(bundle: english.bundle, locale: english.locale) == "gpt-5-codex · 9s")
}

@MainActor @Test func aHostThatSendsNoReasoningLeavesTheConversationAsItWas() async {
    let host = ScriptedHost()
    host.events = [ChatEvent(id: 1, at: 1, kind: "user", text: "go"), ChatEvent(id: 2, at: 2, kind: "assistant", text: "done")]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(texts(model.rows) == ["user: go", "agent: done"] && model.failure == nil)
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
        connection.send("{\"event\":\"hello\",\"protocol\":2,\"pid\":0,\"startedAt\":0}\n")
        guard let line = connection.readLine() else { return }
        asked.value = line
        connection.send("{\"id\":1,\"ok\":true,\"data\":{\"events\":[],\"cursor\":0,\"streaming\":{\"id\":0,\"from\":0,\"text\":\"\"}}}\n")
    }
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.path })
    _ = try await host.events(UUID().uuidString, after: 0, limit: 50)
    return asked.value
}

@Test func theAppAsksForReasoning() async throws {
    #expect(try await eventsRequest().contains("\"reasoning\":true"))
}

@Test func hiddenShowsNoToolRowsAndTheOthersStay() {
    let rows = toolsFeed()
    #expect(texts(visibleFeed(rows, mode: .hidden)) == ["user: go", "agent: done"])
    #expect(visibleFeed(rows, mode: .collapsed) == rows && visibleFeed(rows, mode: .expanded) == rows)
}

@Test func expandedOpensEveryCallAndCollapsedFoldsThem() {
    let calls = runs(toolsFeed()).flatMap(\.calls)
    #expect(calls.map { $0.opensByDefault(.expanded, opensFailed: false) } == [true, true, true])
    #expect(calls.map { $0.opensByDefault(.collapsed, opensFailed: false) } == [false, false, false])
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

@Test func theOutlineAddsTheStepsThatEveryPreparationEndsWithUntilTheyStart() {
    func row(_ step: String, _ status: StepRow.Status) -> StepRow { StepRow(step: step, status: status, line: step, reason: nil, progress: nil) }
    let cloning = preparationOutline([row("clone", .running)], bundle: english.bundle, locale: english.locale)
    #expect(cloning.map(\.step) == ["clone", "agent", "message"] && cloning.map(\.status) == [.running, nil, nil])
    let waiting = preparationOutline([row("worktree", .done), row("agent", .done), row("message", .running)], bundle: english.bundle, locale: english.locale)
    #expect(waiting.map(\.step) == ["worktree", "agent", "message"] && waiting.allSatisfy { $0.status != nil })
    #expect(preparationOutline([row("worktree", .done), row("message", .running)], bundle: english.bundle, locale: english.locale).map(\.step) == ["worktree", "message"])
    #expect(preparationOutline([], bundle: english.bundle, locale: english.locale).map(\.line) == ["Start the agent", "Send your message"])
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

@Test func anApprovalWithQuestionsIsACardThatCarriesThemAndAnyOtherCardHasNone() throws {
    let ask = try answered(askedQuestions)
    guard case .approval(_, let card)? = chatFeed([ask], pending: ["q1"], bundle: english.bundle, locale: english.locale).first else {
        Issue.record("not a card")
        return
    }
    #expect(card.questions.map(\.header) == ["Auth", "Providers"] && card.questions.map(\.multiSelect) == [false, true])
    #expect(card.questions[0].options.map(\.label) == ["JWT", "Cookies"] && card.questions[0].options[0].preview == "Bearer x")
    #expect(card.questions[0].options[1].preview == nil && card.choices.map(\.id) == ["allow", "deny"])
    let plain = ChatEvent(id: 2, at: 0, kind: "approval", tool: "Bash", arg: "ls", approvalId: "p", choices: [.init(id: "y", label: "Yes", allow: true)])
    guard case .approval(_, let generic)? = chatFeed([plain], pending: ["p"], bundle: english.bundle, locale: english.locale).first else {
        Issue.record("not a card")
        return
    }
    #expect(generic.questions.isEmpty)
}

@Test func anAnsweredQuestionIsOneLineWithEachAnswerAndASkippedOneSaysSo() throws {
    let ask = try answered(askedQuestions)
    func line(_ choice: String, _ answers: [String: String]?) -> String {
        texts(chatFeed([ask, ChatEvent(id: 2, at: 0, kind: "approval_answered", approvalId: "q1", choiceId: choice, answers: answers)], bundle: english.bundle, locale: english.locale))[0]
    }
    #expect(line("allow", ["Which auth approach?": "JWT", "Which providers?": "GitHub, Google"]) == "allowed: Answered · by you\nAuth: JWT\nProviders: GitHub, Google")
    #expect(line("deny", nil) == "declined: Skipped the questions · by you")
    // answers that did not come with an allowing choice are not shown as given
    #expect(line("deny", ["Which auth approach?": "JWT"]) == "declined: Skipped the questions · by you")
}

@Test func aRequestThatTimedOutIsNotSaidToBeSomethingTheHostSentThatWasNotUnderstood() {
    #expect(ConversationModel.words(ControlError.timeout) == "The sessions service took too long to answer")
    #expect(ConversationModel.words(ControlError.badLine) == "The sessions service sent something that was not understood")
    #expect(ConversationModel.words(ControlError.closed) == "The sessions service is not answering")
}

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

@Test func theLiveLinesChipFollowsWhatTheAgentWaitsOn() {
    func runningChip(_ tool: String, arg: String = "x", waiting: Bool = false) -> KindChip? {
        group(chatFeed([ChatEvent(id: 1, at: 0, kind: "tool_start", callId: "c", tool: tool, arg: arg)], bundle: english.bundle, locale: english.locale)).chip(waiting: waiting)
    }
    let thinking = group(chatFeed([ChatEvent(id: 1, at: 0, kind: "user", text: "go"), ChatEvent(id: 2, at: 1, kind: "reasoning", text: "Hm.")], bundle: english.bundle, locale: english.locale))
    #expect(thinking.chip(waiting: false) == .thinking)
    #expect(thinking.chip(waiting: true) == .needsYou)
    #expect(runningChip("Read", arg: "a.ts") == .read)
    #expect(runningChip("Grep", arg: "q") == .search)
    #expect(runningChip("Glob", arg: "*.swift") == .search)
    #expect(runningChip("Edit", arg: "a.ts") == .edit)
    #expect(runningChip("Bash", arg: "pnpm test") == .shell)
    #expect(runningChip("mcp__linear__create_issue", arg: #"{"title":"x"}"#) == .mcp(server: "linear"))
    #expect(runningChip("Bash", arg: "git push", waiting: true) == .needsYou)
    #expect(runningChip("WebFetch", arg: "https://example.test") == nil)
}

@Test func anMcpCallReadsAsItsServerAndToolWithoutTheInternalNameOrArgumentsJson() {
    let args = #"{"title":"Subagent UI in chat","team":"ENG"}"#
    let start = ChatEvent(id: 1, at: 0, kind: "tool_start", callId: "m1", tool: "mcp__linear__create_issue", arg: args)
    let live = group(chatFeed([start], bundle: english.bundle, locale: english.locale))
    #expect(live.chip(waiting: false) == .mcp(server: "linear"))
    #expect(live.doing(bundle: english.bundle, locale: english.locale) == "create_issue")
    #expect(live.doing(bundle: english.bundle, locale: english.locale)?.contains("mcp__") == false && live.doing(bundle: english.bundle, locale: english.locale)?.contains("{") == false)
    let step = live.calls[0]
    #expect(step.label == "create_issue" && step.subject == "linear" && step.arg == args)
}

@Test func everyKindChipHasItsLabelTintAndIcon() {
    let cases: [(KindChip, String, ChipTint, AppIcon?)] = [
        (.thinking, "Thinking", .thought, nil),
        (.read, "Read", .files, .fileText),
        (.search, "Search", .files, .search),
        (.edit, "Edit", .files, .pencil),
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

@Test func theLiveTimerIsTheRunningCallsOwnAndAShellOrMcpCallPastThirtySecondsIsSlow() {
    func timer(_ tool: String, ageMs: Int, turnMs: Int = 0) -> LiveTimer {
        // the turn began `turnMs` ago, the call `ageMs` ago, both read at 1_000_000
        let started = ChatEvent(id: 2, at: 1_000_000 - ageMs, kind: "tool_start", callId: "c", tool: tool, arg: "x")
        return group(chatFeed([ChatEvent(id: 1, at: 1_000_000 - max(turnMs, ageMs), kind: "user", text: "go"), started], bundle: english.bundle, locale: english.locale))
            .liveTimer(now: 1_000_000, turnStart: 1_000_000 - max(turnMs, ageMs))
    }
    #expect(timer("Bash", ageMs: 31_000).slow)
    #expect(timer("Bash", ageMs: 30_000).slow == false)
    #expect(timer("Bash", ageMs: 30_001).slow)
    #expect(timer("mcp__linear__create_issue", ageMs: 31_000).slow)
    #expect(timer("mcp__linear__create_issue", ageMs: 30_000).slow == false)
    #expect(timer("Read", ageMs: 300_000).slow == false)
    #expect(timer("Grep", ageMs: 300_000).slow == false)
    #expect(timer("Edit", ageMs: 300_000).slow == false)
    // the call's own time is the first, the turn's is beside it only while longer
    let both = timer("Bash", ageMs: 5_000, turnMs: 65_000)
    #expect(both.primaryMs == 5_000 && both.turnMs == 65_000 && both.slow == false)
    let same = timer("Bash", ageMs: 5_000)
    #expect(same.primaryMs == 5_000 && same.turnMs == nil)
}

@Test func aSlowCallEndsItsAmberAndAThinkingRunUsesTheTurnsTime() {
    var ended = ChatEvent(id: 3, at: 1_060_000, kind: "tool_end", callId: "c", tool: "Bash")
    ended.status = "ok"
    let done = group(chatFeed([ChatEvent(id: 1, at: 1_000_000, kind: "tool_start", callId: "c", tool: "Bash", arg: "pnpm test"), ended], bundle: english.bundle, locale: english.locale))
    #expect(done.liveTimer(now: 1_090_000).slow == false)
    // no call goes: the timer is the turn's, as before
    let thinking = group(chatFeed([ChatEvent(id: 1, at: 1_000_000, kind: "user", text: "go"), ChatEvent(id: 2, at: 1_001_000, kind: "reasoning", text: "Hm.")], bundle: english.bundle, locale: english.locale))
    let timer = thinking.liveTimer(now: 1_045_000, turnStart: 1_000_000)
    #expect(timer == LiveTimer(primaryMs: 45_000, turnMs: nil, slow: false))
}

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

@Test func whatASubagentDidIsNotDrawnInTheMainConversationButItsLaunchingCallIsNotACallOfTheRunEither() {
    let rows = chatFeed(subagentTurn, bundle: english.bundle, locale: english.locale)
    // the subagent is a row of the run, the main agent's own call is its call, and the launching `Agent` call is neither an "other tool" nor drawn
    #expect(texts(rows) == ["user: Look into it", "tools: Worked | 1 command · 1 subagent", "agent: Done", "end: sonnet 5.5 · 1s"])
    let run = group(rows)
    #expect(run.calls.map(\.id) == ["m1"] && run.thoughts.isEmpty && run.subagents.map(\.id) == ["c1"])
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

@Test func aSubagentRowHasItsTypeTitleStepStepsTimerAndStateFromEvents() {
    // running: from its start, its step is its last event, its count is its calls
    var events = [
        ChatEvent(id: 1, at: 1_000, kind: "tool_start", callId: "a1", tool: "Agent", arg: "{}"),
        task(2, 1_100, "a1", "started", text: "Find the adapter", type: "Explore"),
    ]
    var row = subagents(chatFeed(events, bundle: english.bundle, locale: english.locale))[0]
    #expect(row.type == "Explore" && row.name == "Find the adapter" && row.status == .running)
    #expect(row.step == nil && row.words(bundle: english.bundle, locale: english.locale) == "Starting" && row.steps == 0)
    #expect(row.elapsedMs(now: 6_100) == 5_000)
    events.append(ChatEvent(id: 3, at: 1_200, kind: "tool_start", callId: "s1", tool: "Read", arg: "src/a.ts", parentCallId: "a1"))
    events.append(ChatEvent(id: 4, at: 1_300, kind: "tool_end", callId: "s1", tool: "Read", output: ["x"], status: "ok", parentCallId: "a1"))
    events.append(ChatEvent(id: 5, at: 1_400, kind: "tool_start", callId: "s2", tool: "Grep", arg: "KindChip", parentCallId: "a1"))
    row = subagents(chatFeed(events, bundle: english.bundle, locale: english.locale))[0]
    #expect(row.words(bundle: english.bundle, locale: english.locale) == "Searching KindChip" && row.steps == 2)
    // a thought and its text are its last event too
    events.append(ChatEvent(id: 6, at: 1_500, kind: "reasoning", text: "Hm", parentCallId: "a1"))
    #expect(subagents(chatFeed(events, bundle: english.bundle, locale: english.locale))[0].words(bundle: english.bundle, locale: english.locale) == "Thinking")
    // with no event of its own the step is the last tool of its latest progress, and the count is the provider's
    let progress = [task(1, 1_000, "a1", "started", text: "T", type: "Explore"), task(2, 2_000, "a1", "progress", lastTool: "Read", tools: 3), task(3, 3_000, "a1", "progress", lastTool: "Grep", tools: 4)]
    row = subagents(chatFeed(progress, bundle: english.bundle, locale: english.locale))[0]
    #expect(row.words(bundle: english.bundle, locale: english.locale) == "Using Grep" && row.steps == 4)
    // the end states, each with its mark and its own duration
    let ends: [(String, SubagentStatus, String)] = [("completed", .completed, "Finished"), ("failed", .failed, "Failed"), ("stopped", .stopped, "Stopped")]
    for (state, status, words) in ends {
        row = subagents(chatFeed(progress + [task(4, 9_000, "a1", state, tools: 4, ms: 7_500)], bundle: english.bundle, locale: english.locale))[0]
        #expect(row.status == status && row.words(bundle: english.bundle, locale: english.locale) == words && row.steps == 4)
        // an ended subagent's timer stops: the provider's duration, whatever the time is now
        #expect(row.elapsedMs(now: 99_000) == 7_500)
        row = subagents(chatFeed(progress + [task(4, 9_000, "a1", state)], bundle: english.bundle, locale: english.locale))[0]
        #expect(row.elapsedMs(now: 99_000) == 8_000)
    }
}

@Test func severalSubagentsLaunchedTogetherEachHaveARowInTheOrderTheyStarted() {
    let events = [
        ChatEvent(id: 1, at: 0, kind: "user", text: "go"),
        ChatEvent(id: 2, at: 10, kind: "tool_start", callId: "a1", tool: "Agent"), task(3, 11, "a1", "started", text: "One", type: "Explore"),
        ChatEvent(id: 4, at: 12, kind: "tool_start", callId: "a2", tool: "Agent"), task(5, 13, "a2", "started", text: "Two", type: "general-purpose"),
        ChatEvent(id: 6, at: 14, kind: "tool_start", callId: "a3", tool: "Agent"), task(7, 15, "a3", "started", text: "Three", type: "Explore"),
        task(8, 20, "a2", "completed"),
    ]
    let rows = chatFeed(events, bundle: english.bundle, locale: english.locale)
    #expect(texts(rows) == ["user: go", "tools: Working | 3 subagents"])
    let run = group(rows)
    #expect(run.subagents.map(\.name) == ["One", "Two", "Three"] && run.calls.isEmpty)
    #expect(run.subagents.map(\.status) == [.running, .completed, .running])
    // the line waits for the two that run; the chip counts them, and when none runs the line is the run's own
    #expect(run.runningSubagents == 2 && run.chip(waiting: false) == .subagents(2) && run.doing(bundle: english.bundle, locale: english.locale) == "Waiting for them")
    #expect(run.chip(waiting: false)?.label(bundle: english.bundle, locale: english.locale) == "2 subagents" && run.chip(waiting: true) == .needsYou)
    #expect(run.liveTimer(now: 100, turnStart: 0) == LiveTimer(primaryMs: 89, turnMs: 100, slow: false))
    let done = group(chatFeed(events + [task(9, 30, "a1", "failed"), task(10, 31, "a3", "stopped")], bundle: english.bundle, locale: english.locale))
    #expect(done.runningSubagents == 0 && done.isWorking == false && done.doing(bundle: english.bundle, locale: english.locale) == nil && done.chip(waiting: false) == .thinking)
    #expect(done.title(bundle: english.bundle, locale: english.locale) == "Worked" && done.summary(bundle: english.bundle, locale: english.locale) == "3 subagents")
}

@Test func theSummaryCountsSubagentsApartFromOtherToolsAndCallsAnAloneRunIsStillWorked() {
    var events = subagentTurn
    events.insert(ChatEvent(id: 16, at: 850, kind: "tool_start", callId: "w1", tool: "WebFetch", arg: "https://example.test"), at: 11)
    let run = group(chatFeed(events, bundle: english.bundle, locale: english.locale))
    #expect(run.summary(bundle: english.bundle, locale: english.locale) == "1 command · 1 subagent · 1 other tool")
    #expect(ToolGroup(calls: []).title(bundle: english.bundle, locale: english.locale) == "Thought")
}

@Test func aSubagentGoesOnFromEventsThatArriveAfterTheTurnThatLaunchedItEnded() {
    let launch: [ChatEvent] = [
        ChatEvent(id: 1, at: 0, kind: "user", text: "go"),
        ChatEvent(id: 2, at: 10, kind: "tool_start", callId: "a1", tool: "Agent"), task(3, 11, "a1", "started", text: "Slow", type: "Explore"),
        ChatEvent(id: 4, at: 12, kind: "tool_end", callId: "a1", tool: "Agent", output: ["Async agent launched"], status: "ok"),
        ChatEvent(id: 5, at: 20, kind: "assistant", text: "I will wait."),
        ChatEvent(id: 6, at: 30, kind: "turn_end", outcome: "ok"),
    ]
    // the turn ended and the subagent still runs: the end of the turn does not stop it, as it stops a call
    let ended = subagents(chatFeed(launch, bundle: english.bundle, locale: english.locale))
    #expect(ended.map(\.status) == [.running])
    // what comes after the turn's end updates the row it had, and the run that launched it is not another
    let after = chatFeed(launch + [
        ChatEvent(id: 7, at: 40, kind: "tool_start", callId: "s1", tool: "Read", arg: "late.ts", parentCallId: "a1"),
        task(8, 50, "a1", "progress", lastTool: "Read", tools: 1),
        task(9, 60, "a1", "completed", tools: 1, ms: 50),
    ], bundle: english.bundle, locale: english.locale)
    #expect(texts(after) == ["user: go", "tools: Worked | 1 subagent", "agent: I will wait.", "end: 0s"])
    let row = subagents(after)[0]
    #expect(row.status == .completed && row.steps == 1 && row.words(bundle: english.bundle, locale: english.locale) == "Finished" && row.endedAt == 60)
}

@Test func aSubagentWithAStartAndNoEndKeepsRunningAndOneThatIsNotLaunchedHereIsNoRow() {
    let events = [
        ChatEvent(id: 1, at: 0, kind: "user", text: "go"),
        ChatEvent(id: 2, at: 10, kind: "tool_start", callId: "a1", tool: "Agent"), task(3, 11, "a1", "started", text: "Never ends", type: "Explore"),
        ChatEvent(id: 4, at: 30, kind: "turn_end", outcome: "ok"),
        // a nested subagent is its parent's, not the conversation's
        ChatEvent(id: 5, at: 40, kind: "task", text: "Nested", callId: "n1", parentCallId: "a1", taskId: "t-n1", state: "started", agentType: "Explore"),
    ]
    let found = subagents(chatFeed(events, bundle: english.bundle, locale: english.locale))
    #expect(found.map(\.status) == [.running] && found[0].name == "Never ends")
    #expect(group(chatFeed(events, bundle: english.bundle, locale: english.locale)).isWorking)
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

@Test func aSubagentsViewIsItsOwnCallsThoughtsAndMessagesWithTheRowOfTheSubagentItLaunched() {
    var events = subagentTurn
    events[1].arg = #"{"description":"Explore","prompt":"Find \"it\".\nReport paths.","subagent_type":"Explore"}"#
    let work = subagentWork(in: events, call: "c1", bundle: english.bundle, locale: english.locale)
    // the header says what the row said: its title and type, finished and how long it took
    #expect(work?.header == SubagentHeader(title: "Explore", type: "Explore", state: .completed, startedAt: 110, durationMs: 600, taskId: "t1"))
    // the brief is the prompt it was launched with; then its thought and call as one run with the row of the subagent it launched (still going,
    // so the run is live: the line waits for it), and its message
    #expect(work?.brief == "Find \"it\".\nReport paths.")
    #expect(flow(work) == ["tools live: Working | 1 thought · 1 file read · 1 subagent | Where is it?", "message: Found it in a.ts"])
    guard case .tools(_, let run, _)? = work?.items.first else { Issue.record("no run"); return }
    #expect(run.subagents.map(\.id) == ["c3"] && run.subagents[0].name == "Look inside" && run.subagents[0].status == .running)
    // what the main agent did and said is not in it, and the launching call of the nested subagent is not a call of the run
    #expect(flow(work).allSatisfy { $0.contains("pnpm test") == false && $0.contains("Done") == false })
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

@Test func theStateOfASubagentReadsAsRunningWithItsTimerOrHowItEnded() {
    func header(_ state: SubagentStatus, ms: Int? = nil) -> SubagentHeader { SubagentHeader(title: "T", type: "Explore", state: state, startedAt: 1_000, durationMs: ms) }
    #expect(header(.running).stateWords(now: 72_000) == "Running 1m 11s")
    #expect(header(.running).stateWords(now: 500, bundle: english.bundle, locale: english.locale) == "Running 0 ms")
    #expect(header(.completed, ms: 42_000).stateWords(now: 99_000) == "Finished · 42 s")
    #expect(header(.failed, ms: 5).stateWords(now: 0, bundle: english.bundle, locale: english.locale) == "Failed" && header(.stopped).stateWords(now: 0, bundle: english.bundle, locale: english.locale) == "Stopped")
    #expect(header(.running).subtitle(of: "Fix the login", bundle: english.bundle, locale: english.locale) == "Explore · Subagent of Fix the login")
}

@MainActor @Test func theModelRebuildsTheOpenSubagentsViewAsEventsArriveAndLeavesItWhenAskedTo() async {
    let host = ScriptedHost()
    host.state = .working
    host.events = Array(subagentTurn[..<6])
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.openSubagent == nil)
    model.show(subagent: "c1")
    #expect(model.openSubagent?.header.state == .running && flow(model.openSubagent) == ["tools live: Explored | 1 thought · 1 file read | Where is it?"])
    // the conversation's own feed is as it was
    let before = model.rows
    host.events = subagentTurn
    await model.poll()
    #expect(model.openSubagent?.header.state == .completed && flow(model.openSubagent).last == "message: Found it in a.ts")
    model.show(subagent: nil)
    #expect(model.openSubagent == nil && model.rows != before && texts(model.rows).first == "user: Look into it")
}

// MARK: stopping a subagent

@Test func aRunningSubagentsHeaderOffersStopOnlyWhileItRunsAndATaskToStopIt() {
    func header(_ state: SubagentStatus, task: String? = "t1", epic: String? = nil) -> SubagentHeader {
        SubagentHeader(title: "T", type: "Explore", state: state, startedAt: 0, durationMs: nil, epic: epic, taskId: task)
    }
    #expect(header(.running).canStop)
    #expect(header(.running, epic: "Epic").canStop == false)
    for ended in [SubagentStatus.completed, .failed, .stopped] { #expect(header(ended).canStop == false) }
    #expect(header(.running, task: nil).canStop == false)
    #expect(subagentWork(in: subagentTurn, call: "c1", bundle: english.bundle, locale: english.locale)?.header.taskId == "t1")
}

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

@Test func aSubagentWithAStartAndNoEndShowsStoppedInItsRowTheParentsLineAndItsViewWhenTheSessionIsNotWorking() {
    var events = launched("a1", at: 10, id: 2) + [
        ChatEvent(id: 4, at: 50, kind: "tool_start", callId: "s1", tool: "Read", arg: "a.ts", parentCallId: "a1"),
        ChatEvent(id: 5, at: 60, kind: "turn_end", outcome: "ok"),
    ]
    events.insert(ChatEvent(id: 1, at: 0, kind: "user", text: "go"), at: 0)
    // working: it runs, the parent's line waits for it
    var run = group(chatFeed(events, working: true, bundle: english.bundle, locale: english.locale))
    #expect(run.subagents.map(\.status) == [.running] && run.doing(bundle: english.bundle, locale: english.locale) == "Waiting for them" && run.chip(waiting: false) == .subagents(1))
    #expect(subagentWork(in: events, call: "a1", working: true, bundle: english.bundle, locale: english.locale)?.header.state == .running)
    // idle: the row, the parent's line (no more "Waiting for them") and the view all say stopped
    run = group(chatFeed(events, working: false, bundle: english.bundle, locale: english.locale))
    #expect(run.subagents.map(\.status) == [.stopped] && run.subagents[0].words(bundle: english.bundle, locale: english.locale) == "Stopped" && run.subagents[0].endedAt == 60)
    #expect(run.runningSubagents == 0 && run.isWorking == false && run.doing(bundle: english.bundle, locale: english.locale) == nil && run.chip(waiting: false) == .thinking)
    let work = subagentWork(in: events, call: "a1", working: false, bundle: english.bundle, locale: english.locale)
    #expect(work?.header.state == .stopped && work?.header.durationMs == 49 && work?.header.stateWords(now: 0, bundle: english.bundle, locale: english.locale) == "Stopped")
    // one that ended keeps how it ended
    let done = events + [task(9, 55, "a1", "completed")]
    #expect(group(chatFeed(done, working: false, bundle: english.bundle, locale: english.locale)).subagents.map(\.status) == [.completed])
}

@MainActor @Test func theConversationDrawsAnUnfinishedSubagentStoppedWhileTheHostSaysIdleAndRunningWhileItSaysWorking() async {
    let host = ScriptedHost()
    host.events = launched("a1", at: 10, id: 1) + [ChatEvent(id: 3, at: 60, kind: "turn_end", outcome: "ok")]
    host.state = .working
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(group(model.rows).subagents.map(\.status) == [.running])
    // no new event, only the state: the feed is drawn again
    host.state = .idle
    await model.poll()
    #expect(group(model.rows).subagents.map(\.status) == [.stopped])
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
    _ = (model.offeredForks, model.refusedText, model.sentTags, model.failure, model.archived, model.refusal, model.openSubagent, model.subagents, model.processesCard, model.folder, model.live)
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
    // the fold of a cut's error or a reach row is kept there too: it is still open after the row leaves and comes back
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

@MainActor @Test func aReplyBehindTheCursorNeitherMovesItBackNorAddsOldEvents() async {
    let host = ScriptedHost()
    host.events = (1...3).map(say)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    #expect(model.cursor == 3 && model.rows.count == 3)
    host.rewind = true
    await model.poll()
    #expect(model.cursor == 3 && model.rows.count == 3)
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
    #expect(model.cursor == 200 && model.rows.count == 100)
}

@MainActor @Test func aQueuedMessageIsStillDeliveredAndReadAgainWhenTheRoundThatSeesTheAgentIdleEnds() async {
    let host = ScriptedHost()
    host.state = .working
    host.events = [say(1)]
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    model.draft = "next"
    await model.submit()
    #expect(model.queued == "next" && host.sent.isEmpty)
    host.state = .idle
    host.events.append(say(2))
    let before = host.asked.count
    await model.poll()
    // the round delivers it, and the poll `deliver` asks from inside the round is not lost: one more pass reads what the send caused
    #expect(host.sent == ["next"])
    #expect(host.asked.count - before == 2)
    #expect(model.rows.map(\.id).contains("e2"))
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

@Test func onlyTheLastAnswerOfAMarkedTurnOffersAForkAtItsEnd() {
    let events = [
        asked(1), say(2), ended(3, forkable: false),
        asked(4), say(5), ChatEvent(id: 6, at: 6, kind: "tool_start", callId: "c", tool: "Read"), say(7), ChatEvent(id: 8, at: 8, kind: "tool_end", callId: "c", status: "ok"),
        ChatEvent(id: 9, at: 9, kind: "assistant", text: "inside a subagent", parentCallId: "c"), ended(10, forkable: true),
        // a marked turn with no answer of its own has nowhere to offer it, and must not take the one before
        asked(11), ended(12, forkable: true),
        // a turn still open
        asked(13), say(14),
    ]
    #expect(forkPoints(in: events) == ["e7": 10])
}

@MainActor @Test func forkIsOfferedOnlyWhileTheSessionIsIdle() async {
    let host = ScriptedHost()
    host.events = [asked(1), say(2)]
    host.state = .idle
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in })
    await model.poll()
    // the host holds the end of a turn back while it takes its snapshot: idle with no mark yet offers nothing
    #expect(model.offeredForks.isEmpty)
    host.events.append(ended(3, forkable: true))
    await model.poll()
    #expect(model.offeredForks == ["e2": 3])
    for state in [SessionRecord.State.working, .waitingApproval, .preparing] {
        host.state = state
        await model.poll()
        #expect(model.offeredForks.isEmpty)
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
    #expect(preparationOutline(model.steps, sendsMessage: false).map(\.step) == ["restore", "agent"])
    #expect(preparationOutline(model.steps).map(\.step) == ["restore", "agent", "message"])
    let reads = host.asked.count
    let plan = await model.cancelPreparation()
    #expect(plan == nil && model.preparationRefusal == nil && host.asked.count == reads)
}

@Test func theRestoreStepOfAForkHasWordsOfItsOwn() {
    let step = { ChatEvent(id: $0, at: $0, kind: "step", status: $1, step: "restore") }
    for (status, words) in [("running", "Restoring the files…"), ("done", "Restored the files"), ("failed", "Could not restore the files")] {
        #expect(preparationSteps([step(1, status)], preparation: .running, bundle: english.bundle, locale: english.locale).map(\.line) == [words])
    }
    #expect(preparationSteps([step(1, "running")], preparation: .running, bundle: spanish.bundle, locale: spanish.locale).map(\.line) == ["Restaurando los archivos…"])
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
    // the host has not answered: the rows of the newest 60 events are there, with no loading row, and the request names the cursor of the file
    #expect(model.loaded && model.answered == false && model.rows.count == 60 && model.cursor == 100)
    #expect(host.tails.isEmpty && host.asked.map(\.after) == [100])
    open.finish()
    await round.value
    #expect(model.rows.count == 63 && model.cursor == 103 && host.asked.map(\.after) == [100])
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
    #expect(host.tails.map(\.limit) == [100] && host.tails[0].before == nil && host.asked.isEmpty)
    // the feed starts at a message of the person: the tail is 351 to 450 and the first message in it is 351
    #expect(model.cursor == 450 && model.rows.first?.id == "e351" && model.hasOlder)
    #expect(SessionCache.database(of: "s", in: root) == "db1")
    #expect(try await SessionCache(root: root, dbId: "db1").ids(of: "s") == 351...450)
}

@MainActor @Test func scrollingUpReadsOlderEventsFromTheFileThenFromTheHostAndStopsWhenThereAreNoMore() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    try await SessionCache(root: root, dbId: "db1").append(Array(turns(300)[100...]), to: "s")
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(300)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    // the file's newest 60 are 241 to 300, and the feed starts at the message of the person among them
    #expect(model.rows.first?.id == "e241" && model.hasOlder)
    await model.loadOlder()
    #expect(host.tails.isEmpty && model.rows.first?.id == "e141")
    // the file holds 101 to 300: older than it comes from the host and goes into the file in front
    while model.rows.first?.id != "e101" { await model.loadOlder() }
    #expect(host.tails.isEmpty)
    await model.loadOlder()
    #expect(host.tails.map(\.before) == [101] && model.rows.first?.id == "e1" && model.rows.count == 300)
    #expect(try await SessionCache(root: root, dbId: "db1").ids(of: "s") == 1...300)
    // the host said there is nothing older: the next scroll up asks nothing more and ends
    await model.loadOlder()
    #expect(model.hasOlder == false && host.tails.count == 1)
}

@MainActor @Test func aCacheOfAnotherDatabaseIsDroppedAndTheSessionOpensAsOneNeverSeen() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    try await SessionCache(root: root, dbId: "old").append(turns(100), to: "s")
    let host = ScriptedHost()
    host.dbId = "new"
    host.events = turns(150)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    // asked from the old file's cursor, found another database, dropped it and read the tail
    #expect(host.asked.map(\.after) == [100] && host.tails.map(\.limit) == [100])
    #expect(model.cursor == 150 && model.rows.first?.id == "e51")
    #expect(SessionCache.database(of: "s", in: root) == "new")
    #expect(try await SessionCache(root: root, dbId: "new").ids(of: "s") == 51...150)
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("v\(SessionCache.format)-old").path) == false)
}

@MainActor @Test func theNewestEventsStartAtAPlaceTheFeedCanBeCutAndNotAtAMessageDeliveredMidTurn() async throws {
    // 49..148 is the tail: a message from another session came in the middle of the turn of the call at 50, and the person's own message is 55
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
    host.events = (1...148).map(event)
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
    // the tail holds the messages from 351 on, a tenth of what the session has
    #expect(model.sentMessages.count == 10 && model.sentMessages.first == "q351")
    #expect(await model.loadOlderMessages())
    #expect(model.sentMessages.first == "q251" && model.sentMessages.last == "q441")
    while await model.loadOlderMessages() {}
    #expect(model.sentMessages.count == 45 && model.sentMessages.first == "q1" && model.hasOlder == false)
}

@MainActor @Test func theWalkBackWaitsForTheReadThatIsInProgressAndSaysNothingWasReadWhenNothingWas() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(450)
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
    await scroll.value
    #expect(await walk.value && model.sentMessages.first == "q151")
    // a host that does not answer reads nothing, and the walk is told so
    host.failing = ControlError.closed
    #expect(await model.loadOlderMessages() == false && model.hasOlder)
}

@MainActor @Test func anUndecodableFileIsDroppedWhenScrollingUpAndTheHostIsAskedForWhatIsOlder() async throws {
    let root = cacheFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try SessionCache(root: root, dbId: "db1")
    try await store.append(Array(turns(300)[100...]), to: "s")
    // the oldest line of the file is not an event: the newest are read, and the way up is not
    let file = root.appendingPathComponent("v\(SessionCache.format)-db1/s.jsonl")
    var lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
    lines[0] = "{not json"
    try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
    let host = ScriptedHost()
    host.dbId = "db1"
    host.events = turns(300)
    let model = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "s"), log: { _ in }, cacheRoot: root)
    await model.poll()
    #expect(model.rows.first?.id == "e241")
    await model.loadOlder()
    #expect(host.tails.map(\.before) == [241] && model.rows.first?.id == "e141" && model.hasOlder)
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

@Test func theViewReadsOlderEventsOnlyWhenItIsInPlaceAndAtTheTopSoOneAtTheEndIsNeverTakenToTheTop() {
    #expect(readsOlder(positioned: true, atTop: true, hasOlder: true, reading: false))
    #expect(readsOlder(positioned: true, atTop: false, hasOlder: true, reading: false) == false)
    #expect(readsOlder(positioned: false, atTop: true, hasOlder: true, reading: false) == false)
    #expect(readsOlder(positioned: true, atTop: true, hasOlder: false, reading: false) == false)
    #expect(readsOlder(positioned: true, atTop: true, hasOlder: true, reading: true) == false)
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
    #expect(host.asked.map(\.after) == [100] && host.tails.map(\.limit) == [100])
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
    host.events = turns(150)
    await model.poll()
    #expect(model.rows.first?.id == "e51")
    open.finish()
    await scroll.value
    // the page of the old database is not put in front of the events of the new one
    #expect(model.rows.first?.id == "e51" && model.rows.count == 100)
}
