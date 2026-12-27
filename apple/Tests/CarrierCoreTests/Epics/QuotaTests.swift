import Foundation
import Testing

@testable import CarrierCore

// The piece of an epic stopped on its quota, what waiting changes elsewhere and how its time reads, over `timeline-epics.json`.

private struct State: Decodable {
    var name: String
    var active: PanelEpic?
}

private struct StatesFile: Decodable {
    var now: Int
    var epics: [State]
}

private let file = try! JSONDecoder().decode(StatesFile.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("timeline-epics.json")))
private func epic(_ name: String) -> PanelEpic { file.epics.first { $0.name == name }!.active! }

private let all = QuotaCan(wait: true, stage: true, otherReviewers: true)
// 2027-01-15 08:00 UTC is the fixture's now
private let utc = TimeFormat(style: .relative, hours: .h24, locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!)
private let names = ["claude": "Claude", "claude-work": "Claude Work", "codex": "Codex"]

private func piece(_ epic: PanelEpic, can: QuotaCan = all, running: Bool = true, now: Int = file.now, language: (bundle: Bundle, locale: Locale) = (english.bundle, english.locale)) -> QuotaPiece? {
    var time = utc
    time.locale = language.locale
    return quotaPiece(epic, can: can, running: running, now: now, name: { names[$0] ?? $0 }, time: time, bundle: language.bundle, locale: language.locale)
}

@Test func itOffersToWaitForTheTimeAndEveryOtherAccountOfTheRoleThatRanOut() {
    let shown = piece(epic("quota"))!
    #expect(shown.title == "Claude Work has no quota until 12:00")
    #expect(shown.choices.map(\.title) == ["Wait until 12:00", "Go on now with Claude", "Go on now with Codex"])
    #expect(shown.choices.map(\.action) == [.wait, .move(QuotaMove(author: "claude")), .move(QuotaMove(author: "codex"))])
    #expect(piece(epic("quota"), language: (spanish.bundle, spanish.locale))!.choices[0].title == "Esperar a las 12:00")
}

@Test func withNoTimeWaitingIsNotOffered() {
    let shown = piece(epic("quota-untimed"))!
    #expect(shown.title == "Claude Work has no quota")
    #expect(shown.choices.map(\.title) == ["Go on now with Claude", "Go on now with Codex"])
}

@Test func todaysCardStaysWhereThePieceHasNothingToSay() {
    #expect(piece(epic("quota"), can: QuotaCan()) == nil)
    #expect(piece(epic("quota"), running: false) == nil)
    #expect(piece(epic("quota-waiting")) == nil)
    #expect(piece(epic("stopped")) == nil)
    var server = epic("quota")
    server.needsHumanParams?["cause"] = "serverError"
    #expect(piece(server) == nil)
    var alone = epic("quota-untimed")
    alone.options = nil
    #expect(piece(alone) == nil)
}

@Test func theRoleThatRanOutIsTheOneMovedAndTheStageGoesOn() {
    func moves(_ role: String, _ change: (inout PanelEpic) -> Void = { _ in }, can: QuotaCan = all) -> [QuotaPiece.Choice.Action] {
        var stopped = epic("quota-untimed")
        stopped.needsHumanParams?["role"] = .string(role)
        stopped.stage = .fix
        change(&stopped)
        return piece(stopped, can: can)?.choices.map(\.action) ?? []
    }
    #expect(moves("reviewer").first == .move(QuotaMove(reviewer: "claude", from: "fix")))
    #expect(moves("lead", { $0.lead = true; $0.stage = .review }).first == .move(QuotaMove(lead: "claude", from: "review")))
    #expect(moves("security").first == .move(QuotaMove(extraReviewers: ["security": "claude"], from: "fix")))
    #expect(moves("author", { $0.preparing = "triage" }).first == .move(QuotaMove(author: "claude")))
    #expect(moves("lead", can: QuotaCan(wait: true)).isEmpty)
    // an account that already ran out in this attempt is not offered again
    #expect(moves("author", { $0.needsHumanParams?["ranOut"] = "codex gpt-6, claude-work claude-sonnet-5" }).count == 1)
}

@Test func theTimeReadsRightTodayTomorrowLaterAndOnceItPassed() {
    func words(_ hours: Int, _ language: (bundle: Bundle, locale: Locale) = (english.bundle, english.locale)) -> (String, String?) {
        var stopped = epic("quota")
        stopped.quotaBackAt = file.now + hours * 3_600_000
        var waiting = epic("quota-waiting")
        waiting.resumeAt = stopped.quotaBackAt
        var time = utc
        time.locale = language.locale
        return (piece(stopped, language: language)!.title, goesOnLine(waiting, now: file.now, time: time, bundle: language.bundle, locale: language.locale))
    }
    #expect(words(4) == ("Claude Work has no quota until 12:00", "Goes on at 12:00"))
    #expect(words(17) == ("Claude Work has no quota until tomorrow at 01:00", "Goes on tomorrow at 01:00"))
    #expect(words(90) == ("Claude Work has no quota until Jan 19 at 02:00", "Goes on Jan 19 at 02:00"))
    #expect(words(-1) == ("Claude Work has its quota back", "Goes on at the next check"))
    #expect(words(4, (spanish.bundle, spanish.locale)).1 == "Sigue a las 12:00")
    #expect(words(17, (spanish.bundle, spanish.locale)).1 == "Sigue mañana a las 01:00")
    // once back, going on with the same account is a wait: the engine wakes it at the next check
    var back = epic("quota")
    back.quotaBackAt = file.now - 1
    #expect(piece(back)!.choices[0] == .init(title: "Go on with Claude Work", detail: "At the next check, from what is done", action: .wait))
}

@Test func aDayThatLosesAnHourStillSaysTomorrow() {
    // New York, the night of 2027-03-13: the clocks go forward
    var time = utc
    time.timeZone = TimeZone(identifier: "America/New_York")!
    let now = 1_805_000_400_000
    var waiting = epic("quota-waiting")
    waiting.resumeAt = now + 23 * 3_600_000
    #expect(goesOnLine(waiting, now: now, time: time, bundle: english.bundle, locale: english.locale)?.contains("tomorrow") == true)
}

@Test func waitingTakesTheEpicOutOfNeedsYou() {
    var snapshot = try! decodeSnapshot(Data(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot.json")))
    snapshot.epics = [epic("quota-waiting")]
    snapshot.done = []
    snapshot.queue = []
    snapshot.finished = []
    snapshot.problem = nil
    snapshot.sessions = []
    snapshot.now = file.now
    (snapshot.paused, snapshot.stopping) = (false, nil)
    #expect(yourTurn(snapshot).isEmpty)
    let groups = sidebarGroups(snapshot, by: .status, bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.id) == ["working"])
    #expect(groups[0].rows[0].state == .waiting)
    #expect(groups[0].rows[0].attention == nil)
    #expect(groups[0].rows[0].detail.hasPrefix("Goes on"))
    #expect(groups[0].countLabel(bundle: english.bundle, locale: english.locale).hasPrefix("0 of"))
    #expect(epicMenu(snapshot, showEpics: true, bundle: english.bundle, locale: english.locale)?.items.map(\.state) == [.waiting])
    #expect(epicHeader(.active(epic("quota-waiting")), now: file.now, bundle: english.bundle, locale: english.locale).state == .waiting)
    #expect(ConnectionState.running(snapshot).menuStatus(bundle: english.bundle, locale: english.locale).tone == (snapshot.paused ? .attention : .running))
    var before = snapshot
    before.epics = []
    #expect(EngineNotificationSource(bundle: english.bundle, locale: english.locale).events(from: before, to: snapshot).isEmpty)
    #expect(repoEpics(epic("quota-waiting").repo, snapshot: snapshot)?.needsYou == 0)
    #expect(IconState(.running(snapshot)).attention == 0)
    let details = detailsTab(.active(epic("quota-waiting")), reply: nil, now: file.now, bundle: english.bundle, locale: english.locale)
    #expect(details.groups.flatMap(\.rows).first { $0.field == .stage }?.value.lowercased().contains("needs you") == false)

    #expect(leftHalfway(snapshot).count == 1)
}

@Test func theStepSaysNoQuotaThenWhenItGoesOnAndNothingFailed() {
    struct Full: Decodable {
        struct State: Decodable {
            var name: String
            var active: PanelEpic?
            var sessions: [SessionsReply.Session]?
            var reply: EpicReply?
        }
        var epics: [State]
    }
    let full = try! JSONDecoder().decode(Full.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("timeline-epics.json")))
    func steps(_ name: String, choosing: Bool) -> [TimelineStep] {
        let state = full.epics.first { $0.name == name }!
        return epicTimeline(
            .active(state.active!), sessions: SessionsReply(sessions: state.sessions!), reply: state.reply, choosing: choosing, now: file.now, time: utc, bundle: english.bundle,
            locale: english.locale)
    }
    let asking = steps("quota", choosing: true)
    let stopped = asking.first { $0.state == .stopped(.input) }!
    #expect(stopped.agents.first?.badge == .init(text: "no quota", tone: .warning))
    #expect(asking.first { $0.state == .toCome }?.line == "When all 4 slices are done, the reviewer looks at it." || asking.first { $0.state == .toCome }?.line == "When it is done, a reviewer looks at it.")
    let waiting = steps("quota-waiting", choosing: false).first { $0.state == .waiting }!
    #expect(waiting.title == "Build")
    #expect(steps("quota-waiting", choosing: false).first { $0.state == .toCome }?.line == asking.first { $0.state == .toCome }?.line)
    #expect(waiting.agents.first?.badge == .init(text: "goes on at 12:00", tone: .neutral))
}

@Test func theWaitAndTheMoveGoOnTheWireAndARefusalSaysWhy() throws {
    let engine = FixtureEngine(capabilities: ["waitForQuota", "resumeEpic"], replies: ["waitForQuota": "null", "resumeEpic": "null"])
    defer { engine.stop() }
    #expect(waitForQuota(socketPath: engine.path, repo: "acme/web", issue: 7) == .resumed)
    #expect(resumeEpic(socketPath: engine.path, repo: "acme/web", issue: 7, move: QuotaMove(reviewer: "codex", extraReviewers: ["security": "claude"], from: "review")) == .resumed)
    #expect(engine.commands == ["waitForQuota", "resumeEpic"])
    #expect(Set(engine.requests[0].keys) == ["id", "cmd", "repo", "issue"])
    let moved = engine.requests[1]
    #expect(moved["reviewer"] as? String == "codex" && moved["from"] as? String == "review")
    #expect(moved["extraReviewers"] as? [String: String] == ["security": "claude"])
    #expect(Set(moved.keys) == ["id", "cmd", "repo", "issue", "reviewer", "extraReviewers", "from"])

    let older = FixtureEngine(capabilities: ["resumeEpic"])
    defer { older.stop() }
    #expect(waitForQuota(socketPath: older.path, repo: "acme/web", issue: 7) == .unsupported)
    #expect(older.commands.isEmpty)

    let refused = ResumeResult.refused(.words("quota time unknown"))
    #expect(quotaFailureWords(refused, waiting: true, bundle: english.bundle, locale: english.locale) == "quota time unknown")
    #expect(quotaFailureWords(.resumed, waiting: true) == nil)
    #expect(quotaFailureWords(refused, waiting: false, bundle: english.bundle, locale: english.locale) != "quota time unknown")
}

@Test func anAnsweredWaitLeavesNothingInFlight() {
    let store = EpicStore()
    let ref = EpicRef(repo: "acme/web", issue: 2274)
    store.startResuming(ref)
    store.answeredWait(ref, refusal: "quota time unknown")
    #expect(store.resuming.isEmpty && store.resumeRefusals[ref] == "quota time unknown")
}

@Test func withSeveralOutOneChoiceMovesThemAllToAnAccountThatRanOutForNone() {
    var stopped = epic("quota-untimed")
    stopped.stage = .review
    stopped.options = .init(names: ["claude", "claude-work", "codex", "spare"])
    stopped.needsHumanParams?["role"] = "reviewer"
    stopped.needsHumanParams?["option"] = "claude-work"
    stopped.needsHumanParams?["ranOut"] = ""
    stopped.needsHumanParams?["roles"] = "reviewer,security"
    stopped.needsHumanParams?["outOptions"] = "claude-work,codex"
    let shown = piece(stopped)!
    #expect(shown.choices.map(\.title) == ["Go on now with Claude", "Go on now with spare"])
    #expect(shown.choices[0].action == .move(QuotaMove(reviewer: "claude", extraReviewers: ["security": "claude"], from: "review")))
    #expect(piece(stopped, can: QuotaCan(wait: true, stage: true)) == nil)
}

@Test func aPausedOrStoppingFleetPromisesNoTime() throws {
    for field in ["paused", "stopping"] {
        var object = try JSONSerialization.jsonObject(with: Data(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot.json"))) as! [String: Any]
        (object["paused"], object["stopping"]) = (false, false)
        object[field] = true
        var waiting = try JSONSerialization.jsonObject(with: JSONEncoder().encode(epic("quota-waiting"))) as! [String: Any]
        waiting.removeValue(forKey: "held")
        object["epics"] = [waiting]
        let snapshot = try decodeSnapshot(JSONSerialization.data(withJSONObject: object))
        #expect(goesOnLine(snapshot.epics[0], now: file.now, time: utc, bundle: english.bundle, locale: english.locale) == "Goes on when Fleet is resumed")
        #expect(goesOnLine(snapshot.epics[0], now: file.now, bundle: spanish.bundle, locale: spanish.locale) == "Sigue cuando reanudes Fleet")
    }
}

@Test func withFleetStoppedAWaitingEpicIsLeftHalfwayAndPromisesNothing() {
    let waiting = epic("quota-waiting")
    let full = try! JSONDecoder().decode(Sessions.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("timeline-epics.json")))
    let state = full.epics.first { $0.name == "quota-waiting" }!
    let steps = epicTimeline(.active(waiting), sessions: SessionsReply(sessions: state.sessions!), reply: state.reply, off: true, now: file.now, time: utc, bundle: english.bundle, locale: english.locale)
    #expect(steps.contains { $0.state == .waiting } == false)
    let left = steps.first { $0.state == .halfway }!
    #expect(left.agents.first?.badge == nil)
}

@Test func aMoveFromFixThatMovedTheHeadGoesOnAtReview() {
    let engine = FixtureEngine(capabilities: ["resumeEpic"], replies: ["resumeEpic": "null"], refuseOnce: ["resumeEpic": "resume.pullRequestHeadChanged"])
    defer { engine.stop() }
    #expect(moveQuota(socketPath: engine.path, repo: "acme/web", issue: 7, move: QuotaMove(author: "codex", from: "fix")) == .resumed)
    #expect(engine.requests.map { $0["from"] as? String } == ["fix", "review"])
    #expect(engine.requests.allSatisfy { $0["author"] as? String == "codex" })
}

@Test func theHeaderAndTheHomeRowSayNoQuotaAndKeepTheReasonOnThePage() {
    var stopped = epic("quota")
    stopped.needsHumanReason = "the agent ran out of usage on option claude-work"
    stopped.needsHumanCode = nil
    let header = epicHeader(.active(stopped), bundle: english.bundle, locale: english.locale)
    #expect(header.status.hasSuffix("no quota"))
    #expect(header.reason == stopped.needsHumanReason)
    #expect(resumeCard(stopped, canResume: true, bundle: english.bundle, locale: english.locale)?.detail == stopped.needsHumanReason)
    var snapshot = try! decodeSnapshot(Data(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot.json")))
    snapshot.problem = nil
    snapshot.done = []
    for kind in ["usage_limit", "review_limit", "lead_limit"] {
        stopped.needsHumanKind = kind
        snapshot.epics = [stopped]
        #expect(yourTurn(snapshot, bundle: spanish.bundle, locale: spanish.locale)[0].detail.contains("ran out") == false)
    }
    stopped.needsHumanKind = "usage_limit"
    snapshot.epics = [stopped]
    #expect(yourTurn(snapshot, bundle: spanish.bundle, locale: spanish.locale)[0].detail.contains("Sin cuota"))
}

@Test func everyRunThatRanOutSaysNoQuotaAndNoneFailed() {
    let full = try! JSONDecoder().decode(Sessions.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("timeline-epics.json")))
    let state = full.epics.first { $0.name == "quota-several" }!
    let steps = epicTimeline(.active(epic("quota-several")), sessions: SessionsReply(sessions: state.sessions!), reply: state.reply, now: file.now, time: utc, bundle: english.bundle, locale: english.locale)
    #expect(steps.first { $0.state == .stopped(.input) }?.agents.map(\.badge?.text) == ["no quota", "no quota"])
}

private struct Sessions: Decodable {
    struct State: Decodable {
        var name: String
        var sessions: [SessionsReply.Session]?
        var reply: EpicReply?
    }
    var epics: [State]
}
