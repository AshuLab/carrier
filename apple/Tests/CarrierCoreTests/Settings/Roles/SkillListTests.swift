import Foundation
import Testing

@testable import CarrierCore

// The skill list of a role's account, which the sessions service answers to `listSkills` (golden `reply-skill-lists.json`, written by src/control/replies.test.ts): the five lists decode, the request names the role and
// is sent only when the hello lists `skillList`, the line says whose list it is and never stays blank, and the store asks for what is missing. The view is looked at, not tested.

private let fixtures = testPaths().fixtures

private func lists() throws -> [String: SkillListReply] {
    try JSONDecoder().decode([String: SkillListReply].self, from: Data(contentsOf: fixtures.appendingPathComponent("reply-skill-lists.json")))
}

@Test func anOriginThisAppDoesNotKnowIsAPlugins() throws {
    let json = #"{"name":"x","description":"","origin":"a-new-kind","on":true}"#
    #expect(try JSONDecoder().decode(ListedSkill.self, from: Data(json.utf8)).origin == .plugin)
}

@Test func theRequestNamesTheRoleAndAFreshRead() async throws {
    let engine = FixtureEngine(replies: ["listSkills": #"{"harness":"codex","account":"codex","skills":[],"approximate":false,"at":1}"#])
    defer { engine.stop() }
    let client = SessionsClient(socketPath: { engine.path })
    #expect(try await client.listSkills(role: .author).harness == "codex")
    _ = try await client.listSkills(role: .lead, fresh: true)
    _ = try await client.listSkills(role: .extra(key: "seguridad-api"))
    let sent = engine.requests
    #expect(sent.map { $0["role"] as? String ?? ($0["role"] as? [String: String])?["extraReviewer"] ?? "" } == ["author", "leadReviewer", "seguridad-api"])
    #expect(sent.map { $0["fresh"] as? Bool } == [nil, true, nil])
    #expect(sent[2]["role"] is [String: String])
    // the reviewer being added is not in the file: nothing is asked
    await #expect(throws: ControlError.self) { _ = try await client.listSkills(role: .draft) }
    #expect(engine.requests.count == 3)
}

@Test func theFixtureHostAnswersEachRoleWithTheStateItShows() async throws {
    let server = try FixtureServer(fixtures: fixtures.path)
    defer { server.stop() }
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    let all = try lists()
    // read just now: the golden's own time is replaced by the clock's, the rest is the golden
    func read(_ reply: SkillListReply) throws -> SkillListReply {
        #expect(abs(Double(reply.at) - Date().timeIntervalSince1970 * 1000) < 60_000)
        return SkillListReply(harness: reply.harness, account: reply.account, skills: reply.skills, approximate: reply.approximate, at: all["long"]!.at)
    }
    func golden(_ name: String) -> SkillListReply { let list = all[name]!; return SkillListReply(harness: list.harness, account: list.account, skills: list.skills, approximate: list.approximate, at: all["long"]!.at) }
    #expect(try read(await client.listSkills(role: .author)) == golden("long"))
    #expect(try read(await client.listSkills(role: .author, fresh: true)) == golden("short"))
    #expect(try read(await client.listSkills(role: .reviewer)) == golden("off"))
    #expect(try read(await client.listSkills(role: .extra(key: "seguridad-api"))) == golden("empty"))
    #expect(try read(await client.listSkills(role: .extra(key: "usabilidad"))) == golden("approximate"))
    do { _ = try await client.listSkills(role: .lead); Issue.record("the lead's read should fail") } catch ControlError.remote(let refusal) { #expect(refusal.text == "internal error") }
    do { _ = try await client.listSkills(role: .extra(key: "ghost")); Issue.record("a key the file does not hold is refused") } catch ControlError.remote(let refusal) {
        #expect(refusal.text == "There is no extra reviewer “ghost” in engine.json." && refusal.code == "config.problem")
    }
}

@MainActor @Test func withTheEngineStoppedTheHostAnswersTheListAndTheAppsFetchReadsItThere() async throws {
    let server = try FixtureServer(fixtures: fixtures.path, engineRunning: false)
    defer { server.stop() }
    #expect(ControlClient.connect(path: server.socketPath, timeout: 1) == nil)
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    let fetch = SkillLists.hostFetch { client }
    let reply = try #require(try await fetch(.author, false))
    #expect(reply.skills.isEmpty == false && reply.approximate == false)
    #expect(try await fetch(.author, true)?.skills.count != reply.skills.count)
    #expect(server.sessionsRequests["listSkills"] == 2 && server.engineRequests.isEmpty)
}

@MainActor @Test func noHostAtAllIsAReadThatFailed() async {
    let nobody = SessionsClient(socketPath: { "/tmp/carrier-no-such-host.sock" })
    let none = SkillLists(fetch: SkillLists.hostFetch { nobody })
    await none.ensure([(.author, "claude")])
    #expect(none.state(for: .author) == .failed)
}

@MainActor @Test func aRemoteHostInUseIsAskedForItsSkillsAndThisMacsServiceIsNotAsked() async throws {
    let thisMac = try FixtureServer(fixtures: fixtures.path)
    defer { thisMac.stop() }
    // the host of the page does not answer: its list failed, and the service of This Mac that does answer was never asked in its place
    let remote = SessionsClient(address: { .webSocket(url: URL(string: "ws://127.0.0.1:1/sessions")!, token: "t") })
    let lists = SkillLists(fetch: SkillLists.hostFetch { remote })
    await lists.ensure([(.author, "claude")])
    #expect(lists.state(for: .author) == .failed)
    await #expect(throws: ControlError.closed) { _ = try await NewSkillSheet.hostCreate { remote }("x", "y", "z") }
    #expect(thisMac.sessionsRequests["listSkills"] == nil && thisMac.sessionsRequests["createSkill"] == nil)
}

// the line

private let at = 1_764_750_000_000
private let now = Date(timeIntervalSince1970: Double(at) / 1000)

private func line(_ state: SkillListState, after seconds: Double = 0, in language: (bundle: Bundle, locale: Locale) = english) -> SkillListLine {
    SkillListLine(state, now: now.addingTimeInterval(seconds), bundle: language.bundle, locale: language.locale)
}

private func reply(count: Int = 3, approximate: Bool = false, account: String = "Work", harness: String = "claude") -> SkillListReply {
    SkillListReply(harness: harness, account: account, skills: (0..<count).map { ListedSkill(name: "s\($0)", description: "", origin: .own, on: true) }, approximate: approximate, at: at)
}

@Test func theLineSaysWhoseListItIsHowManySkillsItHoldsAndWhenItWasRead() {
    #expect(line(.read(reply())).text == "Claude Code · Work: 3 skills, read just now")
    #expect(line(.read(reply(count: 1, harness: "codex")), after: 5 * 60).text == "Codex · Work: 1 skill, read 5 minutes ago")
    #expect(line(.read(reply(count: 0, harness: "agy"))).text == "Antigravity · Work: no skills, read just now")
    #expect(line(.read(reply(harness: "somethingnew"))).text.hasPrefix("somethingnew · Work"))
    #expect(line(.read(reply())).kind == .read && line(.read(reply())).canAskAgain)
}

@Test func theLineInSpanish() {
    #expect(line(.read(reply()), in: spanish).text == "Claude Code · Work: 3 skills, leída ahora mismo")
    #expect(line(.read(reply(count: 1)), in: spanish).text.contains("1 skill,"))
    #expect(line(.read(reply(count: 0)), in: spanish).text.contains("ninguna skill"))
    #expect(line(.read(reply(count: 4, approximate: true)), in: spanish).text.contains("4 skills en las carpetas, aproximada"))
    #expect(line(.failed, in: spanish).text == "No se pudo leer la lista de skills.")
    #expect(line(.reading, in: spanish).text == "Leyendo la lista de skills…")
}

// the store

private actor Asked {
    var calls: [String] = []
    func note(_ slot: RoleSlot, _ fresh: Bool) { calls.append("\(slot.name)\(fresh ? "!" : "")") }
}

@MainActor @Test func theStoreAsksOnlyForTheRolesThatHaveNoListOrChangedAccount() async {
    let asked = Asked()
    let lists = SkillLists { slot, fresh in
        await asked.note(slot, fresh)
        return reply(account: slot.name)
    }
    await lists.ensure([(.author, "claude"), (.reviewer, "codex")])
    #expect(Set(await asked.calls) == ["author", "reviewer"])
    #expect(lists.state(for: .author) == .read(reply(account: "author")))
    // nothing changed: nothing is asked
    await lists.ensure([(.author, "claude"), (.reviewer, "codex")])
    #expect(await asked.calls.count == 2)
    // the reviewer moved to another account: only it is read again
    await lists.ensure([(.author, "claude"), (.reviewer, "claude-work")])
    #expect(await asked.calls.suffix(1) == ["reviewer"])
    // opening the page reads them all again
    await lists.ensure([(.author, "claude"), (.reviewer, "claude-work")], refresh: true)
    #expect(await asked.calls.count == 5)
    // asking again is a fresh read
    await lists.askAgain(.author)
    #expect(await asked.calls.last == "author!")
}

