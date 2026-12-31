import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures.path

private func golden(_ name: String) throws -> Data {
    try Data(contentsOf: URL(fileURLWithPath: fixtures + "/" + name))
}

/// Same JSON value, whatever the key order or spacing.
private func sameJSON(_ a: Data, _ b: Data) throws -> Bool {
    let (x, y) = (try JSONSerialization.jsonObject(with: a), try JSONSerialization.jsonObject(with: b))
    return (x as AnyObject).isEqual(y)
}

@Test func answersEachRequestFromItsGoldenFileOverARealSocket() throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let client = try #require(ControlClient.connect(path: server.socketPath))
    let hello = try client.hello()
    #expect(hello.capabilities == [.sessions, .events, .epic, .files, .fileDiff, .availableRepos, .availableReposPaged, .resumeEpic, .resumeFromStage, .resumeReviewerOptions, .resumeWithAnswer, .waitForQuota, .refreshEpic, .stopWhenFinished, .recoverEpic, .dismissEpic, .reload, .subscribe, .claims])
    let repo = ",\"repo\":\"AshuLab/web\",\"issue\":5"
    let id = ",\"executionId\":\"3f2b8c1e-5a4d-4e8b-9c1a-0d2e4f6a8b1c\""
    #expect(try sameJSON(client.request("snapshot"), golden("snapshot.json")))
    #expect(try sameJSON(client.request("sessions", fields: repo), golden("reply-sessions.json")))
    let sessions = try JSONDecoder().decode(SessionsReply.self, from: client.request("sessions", fields: repo))
    #expect(sessions.sessions.compactMap(\.failure?.kind) == ["usage_limit", "killed"])
    #expect(try sameJSON(client.request("events", fields: id + ",\"limit\":50"), golden("reply-events.json")))
    #expect(try sameJSON(client.request("epic", fields: repo), golden("reply-epic.json")))
    #expect(try sameJSON(client.request("files", fields: repo), golden("reply-files.json")))
    let diff = try JSONSerialization.jsonObject(with: golden("reply-filediff.json")) as? [Any]
    let first = try JSONSerialization.data(withJSONObject: try #require(diff?.first))
    #expect(try sameJSON(client.request("fileDiff", fields: repo + ",\"section\":\"slice-121\",\"path\":\"src/a.ts\""), first))
}

// the engine answers none of what moved to the host: its hello lists none of it and it refuses the requests as unknown
@Test func theEngineFixtureRefusesWhatMovedToTheHost() throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let client = try #require(ControlClient.connect(path: server.socketPath))
    _ = try client.hello()
    for (cmd, fields) in [("editSkills", ",\"role\":\"author\",\"skills\":{\"ship\":\"x\"}"), ("setWatchedRepos", ",\"repos\":[]"), ("listSkills", ",\"role\":\"author\""), ("editRole", ",\"role\":\"author\",\"changes\":{}")] {
        #expect(throws: (any Error).self, Comment(rawValue: cmd)) { try client.request(cmd, fields: fields) }
    }
}

@Test func theFixtureSessionsHostAnswersProvidersFromItsGoldenFile() throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let client = try #require(ControlClient.connect(path: server.sessionsSocketPath))
    _ = try client.hello()
    #expect(try sameJSON(client.request("providers"), golden("chat-providers.json")))
}

@Test func anAddInTheFixtureHomeTakesTheFoundNotAddedRowAway() throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let client = try #require(ControlClient.connect(path: server.sessionsSocketPath))
    _ = try client.hello()
    _ = fixtureProvidersChange(["cmd": "setAccounts", "accounts": [["name": "agy", "harness": "agy"]]], home: server.home, uses: [:])
    let reply = try JSONDecoder().decode(HostProviders.self, from: client.request("providers"))
    #expect(reply.unadded.isEmpty && reply.accounts.map(\.name) == ["claude", "claude-work", "codex", "agy"])
    #expect(reply.accounts.last?.harness == "agy" && reply.accounts.last?.found == true)
}

@Test func theFixtureSessionsHostAnswersUsageFromItsGoldenFile() throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let client = try #require(ControlClient.connect(path: server.sessionsSocketPath))
    _ = try client.hello()
    #expect(try sameJSON(client.request("usage"), golden("chat-usage.json")))
    _ = try client.request("usageOverride", fields: ",\"model\":\"m\",\"action\":\"clear\"")
}

@Test func answersAnUnknownRequestWithAnError() throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let client = try #require(ControlClient.connect(path: server.socketPath))
    _ = try client.hello()
    #expect(throws: ControlError.remote(Refusal(code: "request.invalid", text: "unknown request"))) { try client.request("selfDestruct") }
    // the connection is still good afterwards
    #expect(try client.request("pause") == Data("null".utf8))
}

@Test func theMonitorShowsTheFixtureAsRunning() throws {
    let server = try FixtureServer(fixtures: fixtures, stopping: false)
    defer { server.stop() }
    var states: [ConnectionState] = []
    ControlMonitor(socketPath: { server.socketPath }, wait: { _ in false }, log: { _ in }, onChange: { states.append($0) }).run()
    var snapshot = try decodeSnapshot(golden("snapshot.json"))
    (snapshot.stopping, snapshot.canStopWhenFinished) = (nil, true)
    let client = try #require(ControlClient.connect(path: server.socketPath))
    _ = try client.hello()
    snapshot.capabilities = client.capabilities
    #expect(states == [.running(snapshot)])
    #expect(states[0].menuLine(bundle: english.bundle, locale: english.locale) == "Fleet running · \(snapshot.epics.count) \(snapshot.epics.count == 1 ? "epic" : "epics") · \(snapshot.slots.busy)/\(snapshot.slots.total) slots")
}

@Test func pointingCarrierHomeAtTheFixtureFindsItsSocket() throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    #expect(controlSocketPath(environment: ["CARRIER_HOME": server.home], home: "/nonexistent") == server.socketPath)
}

@Test func stopRemovesTheSocketAndTheTemporaryHome() throws {
    let server = try FixtureServer(fixtures: fixtures)
    #expect(FileManager.default.fileExists(atPath: server.socketPath))
    server.stop()
    #expect(FileManager.default.fileExists(atPath: server.home) == false)
}

@Test func missingFixturesAreAnErrorAndLeaveNothingBehind() {
    #expect(throws: FixtureError.self) { try FixtureServer(fixtures: "/nonexistent") }
}

@Test func theFixtureSessionsHostSwitchesAnIdleSessionAndRefusesTheRestInWords() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let sessions = try await host.list(archived: false)
    let idle = try #require(sessions.first { $0.state == .idle && $0.agent == "claude" })
    let working = try #require(sessions.first { $0.state == .working })

    let switched = try await host.switchAgent(idle.id, to: "codex")
    #expect(switched.session == AgentSwitch.Session(id: idle.id, agent: "codex", harness: "codex", state: .idle))
    #expect(try await host.list(archived: false).first { $0.id == idle.id }?.agent == "codex")
    let notice = try #require(try await host.events(idle.id, after: 0, limit: 200).events.last)
    #expect(notice.kind == "notice" && notice.switched == ChatEvent.Switched(from: "claude", to: "codex"))

    await #expect(throws: ControlError.remote(Refusal(code: "session.switchAgent.same", params: ["agent": "codex"], text: "This session already has the agent \"codex\""))) { try await host.switchAgent(idle.id, to: "codex") }
    await #expect(throws: ControlError.remote(Refusal(code: "agent.unknown", params: ["agent": "ghost"], text: "There is no chat agent named \"ghost\""))) { try await host.switchAgent(idle.id, to: "ghost") }
    await #expect(throws: ControlError.remote(Refusal(code: "agent.notFound", params: ["agent": "claude-beta"], text: "The agent \"claude-beta\" is not found on this machine"))) { try await host.switchAgent(idle.id, to: "claude-beta") }
    await #expect(throws: ControlError.remote(Refusal(code: "session.switchAgent.busy", params: ["state": "working"], text: "This session is working; interrupt it or wait, then switch its agent"))) { try await host.switchAgent(working.id, to: "codex") }
}

@Test func theFixtureHomeCarriesProjectsThatTheListShowsWithTheirRemotes() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let rows = projectRows(try await SessionsClient(socketPath: { server.sessionsSocketPath }).listProjects())
    #expect(rows.count == 8)
    // the host read each folder: the made ones are there with their `.git`, the others are gone, and only a GitHub origin is a repository
    #expect(rows.map(\.status) == [.ready, .ready, .ready, .notFound, .ready, .notFound, .notFound, .notFound])
    #expect(rows.map(\.isGit) == [true, true, false, false, true, false, false, false])
    #expect(rows[4].repo == "acme/web" && rows[2].repo == nil)
    #expect(rows.first?.line(bundle: english.bundle, locale: english.locale) == "AshuLab/carrier" && rows.first?.pinned == true && rows.first?.tags == ["swift", "macos"])
    #expect(rows.first?.tile == ProjectTile(name: "carrier", color: .named(.teal), content: .mark(.bolt)))
    #expect(rows[1].name.count > 60 && rows[1].repo?.hasSuffix("/" + rows[1].path.split(separator: "/").last!) == true)
    #expect(rows[1].tags.count >= 8)
    // a folder that is not a repository shows its path, and so does one that is not there (with a missing icon copy)
    #expect(rows[2].line(bundle: english.bundle, locale: english.locale) == rows[2].path && rows[2].iconColor == .orange && rows[2].tags.count >= 4 && rows[3].line(bundle: english.bundle, locale: english.locale) == "/Users/demo/gone")
    // the image a project names is the host's to give: the one that is not there is nothing, the studio's is a PNG
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let missing = try await host.getProjectIconImage(path: rows[3].path), studioImage = try await host.getProjectIconImage(path: rows[4].path)
    #expect(rows[3].iconImage == "00000000-0000-4000-8000-000000000000.png" && missing == nil)
    #expect(rows[4].name == "studio" && studioImage?.mime == .png)
    // the sessions' folders and the epic repository `acme/web` show their projects' identities
    #expect(projectIdentity(path: "/Users/dev/carrier", in: rows).tile == ProjectTile(name: "Carrier app", color: .named(.red), content: .mark(.star)))
    // each project's picture is asked of the host by its own path
    let forge = rows[4].iconImage.map { ProjectIconImageRef(path: "/Users/dev/agent-forge", name: $0) }
    let studio = rows[4].iconImage.map { ProjectIconImageRef(path: rows[4].path, name: $0) }
    #expect(projectIdentity(path: "/Users/dev/agent-forge", in: rows).tile.image == forge)
    #expect(projectIdentity(path: "/Users/dev/web", in: rows).tile.image == nil && projectIdentity(repo: "acme/web", in: rows)?.tile.image == studio)
}

@Test func theFixtureHostSaysWhereItIsAndListsTheFoldersOfAMadeUpMacAndOfItsOwnHome() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let info = try await host.hostInfo()
    #expect(info == HostInfo(home: "/Users/demo", projectsFolder: server.home + "/projects", carrierFolder: server.home, hostname: "fixture-mac", serverId: fixtureThisMacServerId))
    // `~` is the made-up home; the listing is sorted without regard to case, with the dot folders marked and the repositories flagged
    let home = try await host.listDirectory("~")
    #expect(home.path == "/Users/demo" && home.parent == "/Users" && home.truncated == false)
    #expect(home.entries.map(\.name) == [".config", "code", "Desktop", "Documents", "notes"])
    #expect(home.entries.map(\.hidden) == [true, false, false, false, false] && home.entries.map(\.git) == [false, false, false, false, true])
    #expect(home.entries[1] == DirectoryEntry(name: "code", path: "/Users/demo/code"))
    #expect(try await host.listDirectory("/").parent == nil)
    // inside the scratch home the folders are the real ones, which the projects folder holds
    #expect(try await host.listDirectory(info.projectsFolder).entries.map(\.name).contains("carrier"))
    await #expect(throws: ControlError.remote(Refusal(code: "folder.missing", text: "That folder does not exist"))) { try await host.listDirectory("/Users/nobody") }
    await #expect(throws: ControlError.remote(Refusal(code: "folder.notAbsolute", text: "The folder must be an absolute path"))) { try await host.listDirectory("projects") }
    // the tree the folder browser walks: a nested level, an empty folder, a hidden one with folders in it, and one the host cannot read
    #expect(try await host.listDirectory("~/code/carrier").entries.map(\.name) == ["docs", "macos", "src"])
    #expect(try await host.listDirectory("/Users/demo/Desktop").entries.isEmpty)
    #expect(try await host.listDirectory("/Users/demo/.config").entries.map(\.name) == ["carrier", "git"])
    #expect(try await host.listDirectory("/Users/demo/Documents").entries.map(\.name) == ["locked", "taxes"])
    await #expect(throws: ControlError.remote(Refusal(code: "folder.unreadable", text: "That folder cannot be read"))) { try await host.listDirectory("/Users/demo/Documents/locked") }
    // a change of the projects folder is what the next `hostInfo` says
    _ = try await host.changeProjects(.setFolder(server.home + "/elsewhere"))
    #expect(try await host.hostInfo().projectsFolder == server.home + "/elsewhere")
}

private func listed(_ host: SessionsClient, _ folder: String) async throws -> ProjectWorktrees {
    let answers = try await host.listProjectWorktrees([folder])
    guard case .listed(let worktrees)? = answers.first?.outcome else { throw ControlError.remote(.folderUnusable) }
    return worktrees
}

@Test func theFixtureSessionsHostAnswersTheWorktreesOfSeveralProjectsByTheirFolderNamesAndRefusesAFolderInItsOwnEntry() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let carrier = server.home + "/projects/carrier", notes = server.home + "/projects/notes", gone = server.home + "/projects/none"
    let answers = try await host.listProjectWorktrees([carrier, notes, gone])
    #expect(answers.map(\.folder) == [carrier, notes, gone])
    guard case .listed(let listed) = answers[0].outcome else { Issue.record("carrier was listed"); return }
    #expect(listed.main == .init(path: carrier, branch: "main", state: .notPushed))
    #expect(listed.worktrees.count == 9 && listed.worktrees.contains { $0.session == nil })
    // every kind: the sessions', an epic's and a reviewer's under the engine's folders, and one the person made
    #expect(listed.worktrees.map(\.kind) == Array(repeating: .session, count: 6) + [.epic, .reviewer, .own])
    // the golden file draws every activity and every integration, with a pull request on three of them
    #expect(listed.worktrees.compactMap(\.activity) == [.sessionOpen, .uncommitted, .uncommitted])
    #expect(Set(listed.worktrees.map(\.integration)) == [.merged, .inMain, .notPushed, .prOpen, .prClosed, .pushed])
    #expect(listed.worktrees.compactMap(\.pullRequest?.number) == [1496, 1495, 1480])
    // a project the golden file does not list has its main clone and nothing else, and the folder that is not there is refused in its own entry
    #expect(answers[1].outcome == .listed(.init(main: .init(path: notes, branch: "main", state: .clean), worktrees: [])))
    #expect(answers[2].outcome == .refused(Refusal(code: "folder.missing", text: "That folder does not exist")))
}

@Test func theFixtureSessionsHostAnswersTheDiskOfAProjectByItsFolderNameAndNeverMeasuredForTheRest() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let carrier = server.home + "/projects/carrier"
    let reply = try await host.listProjectDisk([carrier, server.home + "/projects/studio"], refresh: .stale)
    #expect(reply.measuring.isEmpty)
    // the golden's "main" is the folder asked for, and the parts add up to the total
    #expect(reply.projects[0].bytes == 8_130_000_000 && reply.projects[0].parts[carrier] == 1_830_000_000 && reply.projects[0].parts.count == 9)
    #expect(reply.projects[0].parts.values.reduce(0, +) == reply.projects[0].bytes)
    #expect(reply.projects[1] == .init(folder: server.home + "/projects/studio", bytes: nil))
}

@Test func theFixtureSessionsHostListsChecksAndRemovesRefsAsTheHostDoes() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let project = server.home + "/projects/carrier"
    let worktree = { (name: String) in "w:/Users/dev/.carrier/sessions/worktrees/AshuLab/carrier/" + name }

    let first = try await host.listProjectRefs(project, scope: .other, query: "", limit: 20)
    // a listing says nothing of what each holds, pages, and names the main clone by the folder asked
    #expect(first.main.path == project && first.refs.count == 20 && first.total > 20 && first.refs.allSatisfy { $0.check == nil })
    #expect(try await host.listProjectRefs(project, scope: .other, query: "fix/old-4", limit: 20).refs.map(\.id).allSatisfy { $0.hasPrefix("b:fix/old-4") })
    let finished = try await host.findFinishedRefs(project, scope: .sessions)
    #expect(finished.map(\.id) == [worktree("raynor")])

    let asked = [worktree("kerrigan"), "w:/Users/dev/.carrier/engine/worktrees/epic-1655/carrier", "w:/Users/dev/work/carrier-spike", "b:none", worktree("tassadar")]
    let results = try await host.removeProjectRefs(project, items: asked.map { RefRemoval(id: $0, sha: "a") })
    #expect(results.map { $0.error?.shown(bundle: english.bundle, locale: english.locale) == nil } == [false, false, false, false, true])
    // a worktree removed without its branch is that branch now
    let left = try await host.listProjectRefs(project, scope: .sessions, query: "", limit: 20).refs.map(\.id)
    #expect(left.contains(worktree("tassadar")) == false && left.contains("b:carrier/tassadar") && left.contains(worktree("kerrigan")))
}

@Test func theFixtureSessionsHostWritesANewTitleAndRefusesInWordsWhereTheListSaysSo() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let sessions = try await host.list(archived: false)
    let fixable = try #require(sessions.first { $0.title == "Fix the flaky login test" })
    #expect(try await host.regenerateTitle(fixable.id) == "Regenerated title")
    #expect(try await host.list(archived: false).first { $0.id == fixable.id }?.title == "Regenerated title")

    let refused = try #require(sessions.first { $0.title == "Explore the pricing page layout" })
    await #expect(throws: ControlError.remote(Refusal(code: "title.noGenerator", text: "Could not write a title: no text generator is chosen; choose one in Providers"))) { try await host.regenerateTitle(refused.id) }
    #expect(try await host.list(archived: false).first { $0.id == refused.id }?.title == "Explore the pricing page layout")
}

@Test func theFixtureSessionsHostRegeneratesEarlierTitlesWhenAGeneratorIsChosen() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    await #expect(throws: ControlError.remote(Refusal(code: "title.noGenerator", text: "Could not write titles: no text generator is chosen; choose one in Providers"))) { _ = try await host.regenerateTitles() }

    _ = fixtureProvidersChange(["cmd": "setTextGenerator", "choice": ["server": "ollama", "model": "qwen3:8b"]], home: server.home, uses: [:])
    let started = try await host.regenerateTitles()
    #expect(started > 0)
    #expect(try await host.regenerateTitles() == 0)
    let fixable = try #require(try await host.list(archived: false).first { $0.id == "f6a7b8c9-5d4e-4f10-8b3c-4d5e6f7a8b06" })
    #expect(fixable.title == "Regenerated title")
}

@Test func theFixtureSessionsHostWritesItsChatJSONForEditSessionsSettingsAndRefusesWhatNodeRefuses() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let file = CarrierPlaces(folder: server.home).sessionsConfig
    func written() throws -> NSDictionary { try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: file))) as? NSDictionary) }

    // the golden request: the other keys stay, a null removes a key
    try Data(#"{"agents":{"a":{"account":"claude"}},"idleCloseMinutes":30,"worktreeStart":"remote"}"#.utf8).write(to: URL(fileURLWithPath: file))
    let changes = SessionsSettingChanges(["archiveAfterDays": .days(7), "deleteAfterDays": .text("never"), "worktreeStart": .text("local"), "idleCloseMinutes": .remove])
    let saved = try await host.editSessionsSettings(changes)
    #expect(saved.saved == ["archiveAfterDays": 7, "deleteAfterDays": "never", "worktreeStart": "local"])
    #expect(try written() == ["agents": ["a": ["account": "claude"]], "archiveAfterDays": 7, "deleteAfterDays": "never", "worktreeStart": "local"])

    // a value the schema refuses is refused with the key path and kind, and the file is left as it was
    let before = try Data(contentsOf: URL(fileURLWithPath: file))
    for (changes, path, problem) in [
        (SessionsSettingChanges(["idleCloseMinutes": .days(15)]), "idleCloseMinutes", "invalid_union"),
        (SessionsSettingChanges(["deleteAfterDays": .days(5)]), "deleteAfterDays", "custom"),
        (SessionsSettingChanges(["archiveAfterDays": .days(0)]), "archiveAfterDays", "too_small"),
        (SessionsSettingChanges(["worktreeStart": .text("origin")]), "worktreeStart", "invalid_value"),
    ] {
        do {
            _ = try await host.editSessionsSettings(changes)
            Issue.record("\(path) was saved")
        } catch ControlError.remote(let refusal) {
            #expect(refusal.code == "config.problem" && refusal.params == ["path": .string(path), "problem": .string(problem)], Comment(rawValue: path))
        }
    }
    #expect(try Data(contentsOf: URL(fileURLWithPath: file)) == before)

    // a file that does not exist is made, and one that is not a JSON object is refused and left alone
    try FileManager.default.removeItem(atPath: file)
    _ = try await host.editSessionsSettings(.idleClose(.oneHour))
    #expect(try written() == ["idleCloseMinutes": 60])
    try Data("[1]".utf8).write(to: URL(fileURLWithPath: file))
    do {
        _ = try await host.editSessionsSettings(.idleClose(.oneHour))
        Issue.record("a file that is not an object was written")
    } catch ControlError.remote(let refusal) {
        #expect(refusal.code == "config.problem" && refusal.params["problem"] == .string("notAnObject"))
    }
    #expect(try Data(contentsOf: URL(fileURLWithPath: file)) == Data("[1]".utf8))
}

@MainActor @Test func theFixtureSessionsHostReadsItsSettingsBackLikeTheRealOneAndTheStoreKeepsWhatItReads() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let file = CarrierPlaces(folder: server.home).sessionsConfig
    // nothing set: the defaults are in, and the Sessions page and a draft start from them
    let first = try await host.sessionsSettings()
    #expect(first.defaults == SessionsDefaults() && first.ages == SessionAges() && first.idleClose == .tenMinutes && first.scratchAges == .scratchDefaults && first.callAge == .days(30))
    _ = try await host.editSessionsSettings(.callAge(.never))
    #expect(try await host.sessionsSettings().callAge == .never)
    _ = try await host.editSessionsSettings(.callAge(.days(30)))
    // the scratch pair is its own: saved and read back, refused with the host's words when delete is not greater, and the other pair does not judge it
    _ = try await host.editSessionsSettings(.scratchAges(SessionAges(archive: .days(20), delete: .days(25))))
    #expect(try await host.sessionsSettings().scratchAges == SessionAges(archive: .days(20), delete: .days(25)))
    let scratchBefore = try Data(contentsOf: URL(fileURLWithPath: file))
    do {
        _ = try await host.editSessionsSettings(.scratchAges(SessionAges(archive: .days(9), delete: .days(9))))
        Issue.record("a scratch delete age that is not greater was saved")
    } catch ControlError.remote(let refusal) {
        #expect(refusal.code == "config.problem" && refusal.params["path"] == .string("scratchDeleteAfterDays") && refusal.text == "scratchDeleteAfterDays: must be greater than scratchArchiveAfterDays")
    }
    #expect(try Data(contentsOf: URL(fileURLWithPath: file)) == scratchBefore)
    _ = try await host.editSessionsSettings(.scratchAges(.scratchDefaults))
    // what the app writes is what it reads back, and the file's other keys stay
    let start = NewSessionStart(agent: "claude", model: "opus", effort: "high", access: ["permissionMode": "plan"])
    _ = try await host.editSessionsSettings(.newSession(start, workIn: .newWorktree))
    _ = try await host.editSessionsSettings(.worktreeStart(.local))
    let store = SessionsDefaultsStore()
    #expect(await store.refresh(host: "mac", client: host) != nil)
    #expect(store.defaults(host: "mac") == SessionsDefaults(start: start, workIn: .newWorktree, worktreeStart: .local))
    #expect(store.defaults(host: "another") == SessionsDefaults())
    let kept = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: file))) as? [String: Any])
    #expect(kept["agents"] != nil && kept["worktreeStart"] as? String == "local")
    // all of it back to the built-in defaults takes the key out
    _ = try await host.editSessionsSettings(.newSession(NewSessionStart(), workIn: .baseFolder))
    #expect(try await host.sessionsSettings().defaults == SessionsDefaults(worktreeStart: .local))
    #expect((try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: file))) as? [String: Any]))["newSession"] == nil)
    // a wrong field of the file is its default on a read and is not written back; a write of a wrong one is refused naming it
    try Data(#"{"newSession":{"agent":"codex","workIn":"somewhere"},"deleteAfterDays":60}"#.utf8).write(to: URL(fileURLWithPath: file))
    let wrong = try await host.sessionsSettings()
    #expect(wrong.defaults.start.agent == "codex" && wrong.defaults.workIn == .baseFolder && wrong.ages.delete == .days(60))
    let before = try Data(contentsOf: URL(fileURLWithPath: file))
    do {
        _ = try await host.editSessionsSettings(SessionsSettingChanges(["newSession": .record(["workIn": .text("elsewhere")])]))
        Issue.record("a wrong workIn was saved")
    } catch ControlError.remote(let refusal) {
        #expect(refusal.code == "config.problem" && refusal.params["path"] == .string("newSession.workIn"))
    }
    #expect(try Data(contentsOf: URL(fileURLWithPath: file)) == before)
    // a file that is not an object is refused on a read, and the store keeps what it knew
    try Data("[1]".utf8).write(to: URL(fileURLWithPath: file))
    do {
        _ = try await host.sessionsSettings()
        Issue.record("a file that is not an object was read")
    } catch ControlError.remote(let refusal) {
        #expect(refusal.code == "config.problem")
    }
    #expect(await store.refresh(host: "mac", client: host) == nil)
    #expect(store.defaults(host: "mac").start.agent == "claude")
}

@Test func theFixtureHostAnswersSetWatchedReposAndEditBehaviorLikeTheRealHostAgainstItsScratchFolder() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let file = CarrierPlaces(folder: server.home).engineConfig
    func written() throws -> [String: Any] { try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: file))) as? [String: Any]) }
    let sender = EngineConfigSender(hostAddress: { .unix(path: server.sessionsSocketPath) })

    // the golden request of the Watching page: a repo that stays keeps its fields, a new one is only its name, every other key stays
    let kept = try written()["repos"] as? [[String: Any]]
    let acmeApi = try #require(kept?.first { $0["name"] as? String == "acme/api" })
    let answer = try await sender.send(.watchedRepos(["acme/api", "new/one"]))
    #expect(answer.outcome == .applied)
    let repos = try #require(written()["repos"] as? [[String: Any]])
    #expect(repos.count == 2 && (repos[0] as NSDictionary) == (acmeApi as NSDictionary) && (repos[1] as NSDictionary) == ["name": "new/one"] as NSDictionary)
    #expect(try written()["agents"] != nil && written()["profiles"] != nil && written()["failover"] != nil)

    // the Behavior page: a value off the default is written, one on it is taken out, and an emptied limits goes
    var config = EngineConfig()
    config.logLevel = "debug"
    config.maxReviews = 8
    config.maxLeadRounds = 2
    config.maxExecutionHours = nil
    #expect(try await sender.send(.behavior(config)).outcome == .applied)
    #expect(try EngineConfig(file: settings(contentsOf: URL(fileURLWithPath: file))) == config)
    #expect(try (written()["limits"] as? [String: Any])?.keys.sorted() == ["maxExecutionHours", "maxLeadRounds", "maxReviews"] && written()["pollIntervalMinutes"] == nil)
    #expect(try await sender.send(.behavior(EngineConfig())).outcome == .applied)
    #expect(try written()["limits"] == nil && written()["logLevel"] == nil)

    // what Node refuses is refused with its words, a code and the key path and kind, and the file is left as it was
    let before = try Data(contentsOf: URL(fileURLWithPath: file))
    for (change, path, problem) in [
        (EngineConfigChange.watchedRepos(["a/b", "nope"]), "repos[1]", "notARepo"),
        (.watchedRepos(["a/b", "A/B"]), "repos[1]", "alreadyWatched"),
        (.watchedRepos(["a/web", "b/web"]), "repos[1]", "sameFolderName"),
    ] {
        do {
            _ = try await sender.send(change)
            Issue.record("\(path) was saved")
        } catch ControlError.remote(let refusal) {
            #expect(refusal.code == "config.problem" && refusal.params == ["path": .string(path), "problem": .string(problem)], Comment(rawValue: path))
        }
    }
    for (key, path) in [("maxReviews", "limits.maxReviews"), ("maxLeadRounds", "limits.maxLeadRounds")] {
        var bad = EngineConfig()
        if key == "maxReviews" { bad.maxReviews = 0 } else { bad.maxLeadRounds = 0 }
        do {
            _ = try await sender.send(.behavior(bad))
            Issue.record("a value the engine refuses was saved")
        } catch ControlError.remote(let refusal) {
            #expect(refusal.code == "config.problem" && refusal.params["path"] == .string(path) && refusal.text == "Must be 1 or more")
        }
    }
    #expect(try Data(contentsOf: URL(fileURLWithPath: file)) == before)
}

@Test func withTheFixtureEngineOffTheHostStillWritesWatchingAndBehaviorAndSaysNobodyWasAskedWhileNothingListensOnTheEnginesSocket() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path, engineRunning: false)
    defer { server.stop() }
    #expect(ControlClient.connect(path: server.socketPath, timeout: 1) == nil)
    let file = CarrierPlaces(folder: server.home).engineConfig
    let sender = EngineConfigSender(hostAddress: { .unix(path: server.sessionsSocketPath) })
    #expect(try await sender.send(.watchedRepos(["acme/api", "new/one"])).outcome == .nobody)
    var config = EngineConfig()
    config.logLevel = "debug"
    #expect(try await sender.send(.behavior(config)).outcome == .nobody)
    #expect(try EngineConfig(file: settings(contentsOf: URL(fileURLWithPath: file))) == config)
    let names = try #require((JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: file))) as? [String: Any])?["repos"] as? [[String: Any]]).compactMap { $0["name"] as? String }
    #expect(names == ["acme/api", "new/one"])
    #expect(server.sessionsRequests["setWatchedRepos"] == 1 && server.sessionsRequests["editBehavior"] == 1 && server.engineRequests.isEmpty)
}

@Test func withTheFixtureEngineOffTheHostStillWritesTheRolesRequestsAndSaysNobodyWasAsked() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path, engineRunning: false)
    defer { server.stop() }
    let file = CarrierPlaces(folder: server.home).engineConfig
    func written() throws -> [String: Any] { try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: file))) as? [String: Any]) }
    let sender = EngineConfigSender(hostAddress: { .unix(path: server.sessionsSocketPath) })
    #expect(try await sender.send(.role(.author, [.model(" gpt-5 ")])).outcome == .nobody)
    #expect(try ((written()["agents"] as? [String: Any])?["author"] as? [String: Any])?["model"] as? String == "gpt-5")
    #expect(try await sender.send(.persona(role: .reviewer, name: "Ada", prompt: nil)).outcome == .nobody)
    #expect(try await sender.send(.failover(role: .reviewer, first: FailoverStep(provider: "codex"), second: nil)).outcome == .nobody)
    #expect(try await sender.send(.orchestratorProfile("gh")).outcome == .nobody)
    #expect(try written()["orchestratorProfile"] as? String == "gh")
    #expect(try await sender.send(.repoRole(repo: "acme/web", role: .reviewer, fields: nil)).outcome == .nobody)
    #expect(try await sender.send(.leadReviewer(nil)).outcome == .nobody)
    // a refusal is the engine's words, the file as it was
    let before = try Data(contentsOf: URL(fileURLWithPath: file))
    await #expect(throws: ControlError.self) { _ = try await sender.send(.role(.author, [.provider("nope")])) }
    #expect(try Data(contentsOf: URL(fileURLWithPath: file)) == before)
    #expect(server.engineRequests.isEmpty && server.sessionsRequests["editRole"] == 2 && server.sessionsRequests["setOrchestratorProfile"] == 1)
}

@Test func withTheFixtureEngineOffTheHostStillAddsEditsAndRemovesAnExtraReviewerAndSavesARepoListAndSaysNobodyWasAsked() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path, engineRunning: false)
    defer { server.stop() }
    #expect(ControlClient.connect(path: server.socketPath, timeout: 1) == nil)
    let file = CarrierPlaces(folder: server.home).engineConfig
    let sender = EngineConfigSender(hostAddress: { .unix(path: server.sessionsSocketPath) })
    func extras() throws -> [String: Any] {
        let json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: file))) as? [String: Any])
        return try #require((json["agents"] as? [String: Any])?["extraReviewers"] as? [String: Any])
    }
    #expect(try await sender.send(.addExtraReviewer(ExtraReviewerDraft(name: "Docs", type: "ux", identity: .gh, provider: "codex", model: "gpt-5"))).outcome == .nobody)
    #expect(try extras()["docs"] != nil)
    #expect(try await sender.send(.extraReviewerRole(key: "docs", name: "Documentos", type: nil, [.model("gpt-5-mini")])).outcome == .nobody)
    #expect(try await sender.send(.extraReviewerPersona(key: "docs", name: "Ada", prompt: nil)).outcome == .nobody)
    #expect(try await sender.send(.extraReviewerFailover(key: "docs", first: FailoverStep(provider: "claude-work"), second: nil)).outcome == .nobody)
    #expect(try await sender.send(.extraReviewerSkills(key: "docs", [.review: "my-review"])).outcome == .nobody)
    let docs = try #require(extras()["docs"] as? [String: Any])
    #expect(docs["name"] as? String == "Documentos" && docs["model"] as? String == "gpt-5-mini" && docs["skills"] != nil)
    #expect(try await sender.send(.repoExtraReviewers(repo: "acme/web", [RepoExtraReviewer(key: "ux", type: "ux", name: "UX", profile: "gh", provider: "codex", model: "gpt-5")])).outcome == .nobody)
    #expect(try await sender.send(.removeExtraReviewer(key: "docs")).outcome == .nobody)
    #expect(try extras()["docs"] == nil)
    // what only the real file refuses is refused with its words, off the host and not the engine
    do { _ = try await sender.send(.removeExtraReviewer(key: "docs")); Issue.record("a reviewer that is gone should be refused") } catch ControlError.remote(let refusal) {
        #expect(refusal.text == "There is no extra reviewer “docs” in engine.json.")
    }
    #expect(server.sessionsRequests["addExtraReviewer"] == 1 && server.sessionsRequests["removeExtraReviewer"] == 2 && server.sessionsRequests["setRepoExtraReviewers"] == 1 && server.sessionsRequests["editSkills"] == 1)
    #expect(server.engineRequests.isEmpty)
}

/// The fixture's `engine.json`, read again after each request, and a sender to its host's socket.
private struct ScratchEngine {
    let server: FixtureServer
    let file: String
    let sender: EngineConfigSender

    init() throws {
        server = try FixtureServer(fixtures: testPaths().fixtures.path)
        file = CarrierPlaces(folder: server.home).engineConfig
        let hostPath = server.sessionsSocketPath
        sender = EngineConfigSender(hostAddress: { .unix(path: hostPath) })
    }

    func written() throws -> [String: Any] { try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: file))) as? [String: Any]) }
    func role(_ name: String) throws -> [String: Any] { try #require((written()["agents"] as? [String: Any])?[name] as? [String: Any]) }

    func steps(_ role: String) throws -> [NSDictionary]? {
        try (((written()["failover"] as? [String: Any])?["roles"]) as? [String: Any])?[role].flatMap { $0 as? [[String: Any]] }?.map { $0 as NSDictionary }
    }

    func refusal(_ change: EngineConfigChange) async throws -> Refusal {
        do { _ = try await sender.send(change) } catch ControlError.remote(let refusal) { return refusal }
        throw FixtureError.socket("\(change) was not refused")
    }
}

@Test func theFixtureEngineChangesARoleItsPersonaAndItsFailoverLikeTheRealEngineAgainstItsScratchFolder() async throws {
    let engine = try ScratchEngine()
    defer { engine.server.stop() }
    // identity, provider, model and effort of a role in one request; a bot of the registry gets the profile that means it, and the failover step the role now runs on goes
    #expect(try await engine.sender.send(.role(.author, [.bot("acme-spare"), .provider("codex"), .model(" gpt-5 "), .effort(nil)])).outcome == .applied)
    #expect(try engine.role("author") as NSDictionary == ["profile": "acme-spare", "provider": "codex", "model": "gpt-5"] as NSDictionary)
    #expect(try engine.steps("author") == [["provider": "claude-work"]])
    #expect(try (engine.written()["profiles"] as? [String: Any])?["acme-spare"] != nil && engine.written()["repos"] != nil)
    #expect(try await engine.sender.send(.role(.author, [.gh])).outcome == .applied)
    #expect(try engine.role("author")["profile"] as? String == "gh")
    #expect(try await engine.sender.send(.persona(role: .reviewer, name: "Ada", prompt: "Be brief.")).outcome == .applied)
    #expect(try (engine.role("reviewer")["persona"] as? [String: Any]) as NSDictionary? == ["name": "Ada", "prompt": "Be brief."] as NSDictionary)
    #expect(try await engine.sender.send(.persona(role: .reviewer, name: nil, prompt: nil)).outcome == .applied)
    #expect(try engine.role("reviewer")["persona"] == nil)
    #expect(try await engine.sender.send(.failover(role: .reviewer, first: FailoverStep(provider: "codex", model: "gpt-5-mini", effort: "low"), second: nil)).outcome == .applied)
    #expect(try engine.steps("reviewer") == [["provider": "codex", "model": "gpt-5-mini", "effort": "low"]])
    #expect(try await engine.sender.send(.failover(role: .reviewer, first: nil, second: nil)).outcome == .applied)
    #expect(try engine.steps("reviewer") == nil)

    // what the real engine refuses is refused with its words and a code, and the file is left as it was
    let before = try Data(contentsOf: URL(fileURLWithPath: engine.file))
    for (change, words) in [
        (EngineConfigChange.role(.author, [.bot("ghost")]), "“ghost” is not in Agent Forge’s list. Pick another one."),
        (.role(.author, [.provider("nope")]), "Provider “nope” is not an account in Providers. Pick another."),
        (.role(.author, [.model("  ")]), "The model cannot be empty."),
        (.persona(role: .author, name: String(repeating: "x", count: 41), prompt: nil), "The persona’s name is one line of up to 40 characters."),
        (.failover(role: .author, first: nil, second: FailoverStep(provider: "codex")), "Then needs a First step."),
        (.failover(role: .author, first: FailoverStep(provider: "codex", model: "gpt-5"), second: nil), "First is the role’s own provider and model, so it would move nowhere."),
    ] {
        let refusal = try await engine.refusal(change)
        #expect(refusal.code == "config.problem" && refusal.text == words, Comment(rawValue: words))
    }
    #expect(try Data(contentsOf: URL(fileURLWithPath: engine.file)) == before)
}

@Test func theFixtureEngineAddsAnExtraReviewerWholeUnderTheKeyItsNameGivesAndRefusesWhatTheEngineRefuses() async throws {
    let engine = try ScratchEngine()
    defer { engine.server.stop() }
    func extras() throws -> [String: Any] { try #require((engine.written()["agents"] as? [String: Any])?["extraReviewers"] as? [String: Any]) }
    func draft(_ name: String, type: String = "ux", model: String = "gpt-5") -> ExtraReviewerDraft { ExtraReviewerDraft(name: name, type: type, identity: .gh, provider: "codex", model: model) }
    // refused with the engine's words and the file left as it was: a field left out, a type that is no slug, a bot or an account the engine does not know, a name another has whatever its case
    let before = try Data(contentsOf: URL(fileURLWithPath: engine.file))
    for (request, words) in [
        (draft("  "), "An extra reviewer needs name."),
        (draft("Docs", model: "  "), "An extra reviewer needs model."),
        (draft("Docs", type: "Not a slug"), "The type is a slug of up to 40 characters: it starts with a letter and holds lowercase letters, digits and hyphens."),
        (ExtraReviewerDraft(name: "Docs", type: "ux", identity: .bot("ghost"), provider: "codex", model: "m"), "“ghost” is not in Agent Forge’s list. Pick another one."),
        (ExtraReviewerDraft(name: "Docs", type: "ux", identity: .gh, provider: "nope", model: "m"), "Provider “nope” is not an account in Providers. Pick another."),
        (draft(" seguridad API "), "“seguridad API” is already another reviewer’s name. Pick another one."),
    ] {
        let refusal = try await engine.refusal(.addExtraReviewer(request))
        #expect(refusal.code == "config.problem" && refusal.text == words, Comment(rawValue: words))
    }
    #expect(try Data(contentsOf: URL(fileURLWithPath: engine.file)) == before)
    // the key comes from the name, and the entry is whole
    #expect(try await engine.sender.send(.addExtraReviewer(ExtraReviewerDraft(name: " Accesibilidad móvil ", type: "ux", identity: .bot("acme-spare"), provider: "codex", model: " gpt-5 ", effort: "low"))).outcome == .applied)
    #expect(try extras().keys.sorted() == ["accesibilidad-movil", "seguridad-api", "usabilidad"])
    #expect(try extras()["accesibilidad-movil"] as? NSDictionary == ["type": "ux", "name": "Accesibilidad móvil", "profile": "acme-spare", "provider": "codex", "model": "gpt-5", "effort": "low"] as NSDictionary)
    #expect(try (engine.written()["profiles"] as? [String: Any])?["acme-spare"] != nil)
    #expect(try await engine.refusal(.addExtraReviewer(draft("Docs"))).text == "At most 3 extra reviewers: remove one first.")
}

@Test func theFixtureEngineEditsAnExtraReviewerByItsKeyAndTheKeyStaysWhenTheNameChanges() async throws {
    let engine = try ScratchEngine()
    defer { engine.server.stop() }
    func extra(_ key: String) throws -> [String: Any] { try #require(((engine.written()["agents"] as? [String: Any])?["extraReviewers"] as? [String: Any])?[key] as? [String: Any]) }
    let key = "seguridad-api"
    #expect(try await engine.sender.send(.extraReviewerRole(key: key, name: "Seguridad del front", type: "security-web", [.provider("codex"), .model(" gpt-5 "), .effort(nil)])).outcome == .applied)
    // it now runs on the provider and model its own step names: the step goes, and the list with it; the key is the one it had
    #expect(try extra(key) as NSDictionary == ["type": "security-web", "name": "Seguridad del front", "profile": "acme-seguridad-api", "provider": "codex", "model": "gpt-5"] as NSDictionary)
    #expect(try extra("usabilidad")["name"] as? String == "Usabilidad")
    #expect(try await engine.sender.send(.extraReviewerPersona(key: key, name: "Ada", prompt: "Be brief.")).outcome == .applied)
    #expect(try extra(key)["persona"] as? NSDictionary == ["name": "Ada", "prompt": "Be brief."] as NSDictionary)
    #expect(try await engine.sender.send(.extraReviewerPersona(key: key, name: nil, prompt: nil)).outcome == .applied)
    #expect(try extra(key)["persona"] == nil)
    #expect(try await engine.sender.send(.extraReviewerFailover(key: key, first: FailoverStep(provider: "claude-work", model: "claude-sonnet-5-5"), second: FailoverStep(provider: "codex"))).outcome == .applied)
    #expect(try extra(key)["failover"] as? [NSDictionary] == [["provider": "claude-work", "model": "claude-sonnet-5-5"], ["provider": "codex"]])
    // Same as Reviewer again: the reviewer's own list goes
    #expect(try await engine.sender.send(.extraReviewerFailover(key: key, first: nil, second: nil)).outcome == .applied)
    #expect(try extra(key)["failover"] == nil)

    let before = try Data(contentsOf: URL(fileURLWithPath: engine.file))
    for (change, words) in [
        (EngineConfigChange.extraReviewerRole(key: key, name: " usabilidad ", type: nil, []), "“usabilidad” is already another reviewer’s name. Pick another one."),
        (.extraReviewerRole(key: key, name: " ", type: nil, []), "The name cannot be empty."),
        (.extraReviewerRole(key: key, name: String(repeating: "x", count: 41), type: nil, []), "The name is one line of up to 40 characters."),
        (.extraReviewerRole(key: key, name: nil, type: "Security", []), "The type is a slug of up to 40 characters: it starts with a letter and holds lowercase letters, digits and hyphens."),
        (.extraReviewerRole(key: key, name: nil, type: nil, [.model("  ")]), "The model cannot be empty."),
        (.extraReviewerRole(key: key, name: nil, type: nil, [.provider("nope")]), "Provider “nope” is not an account in Providers. Pick another."),
        (.extraReviewerRole(key: "ghost", name: nil, type: nil, []), "There is no extra reviewer “ghost” in engine.json."),
        (.extraReviewerPersona(key: key, name: String(repeating: "x", count: 41), prompt: nil), "The persona’s name is one line of up to 40 characters."),
        (.extraReviewerPersona(key: "ghost", name: "Ada", prompt: nil), "There is no extra reviewer “ghost” in engine.json."),
        (.extraReviewerFailover(key: key, first: nil, second: FailoverStep(provider: "codex")), "Then needs a First step."),
        (.extraReviewerFailover(key: key, first: FailoverStep(provider: "codex", model: "gpt-5"), second: nil), "First is the reviewer’s own provider and model, so it would move nowhere."),
        (.extraReviewerFailover(key: "ghost", first: FailoverStep(provider: "codex"), second: nil), "There is no extra reviewer “ghost” in engine.json."),
    ] {
        let refusal = try await engine.refusal(change)
        #expect(refusal.code == "config.problem" && refusal.text == words, Comment(rawValue: words))
    }
    #expect(try Data(contentsOf: URL(fileURLWithPath: engine.file)) == before)
}

@Test func theFixtureEngineRemovesAnExtraReviewerAndNothingElse() async throws {
    let engine = try ScratchEngine()
    defer { engine.server.stop() }
    func agents() throws -> [String: Any] { try #require(engine.written()["agents"] as? [String: Any]) }
    func extras() throws -> [String: Any]? { try agents()["extraReviewers"] as? [String: Any] }
    let others = try (extras()?["usabilidad"] as? NSDictionary, agents()["author"] as? NSDictionary, agents()["leadReviewer"] as? NSDictionary, engine.written()["profiles"] as? NSDictionary, engine.written()["failover"] as? NSDictionary)
    #expect(try await engine.sender.send(.removeExtraReviewer(key: "seguridad-api")).outcome == .applied)
    #expect(try extras()?.keys.sorted() == ["usabilidad"])
    #expect(try (extras()?["usabilidad"] as? NSDictionary) == others.0 && agents()["author"] as? NSDictionary == others.1 && agents()["leadReviewer"] as? NSDictionary == others.2)
    // the profile it used stays, and the map goes with the last reviewer
    #expect(try engine.written()["profiles"] as? NSDictionary == others.3 && engine.written()["failover"] as? NSDictionary == others.4)
    #expect(try await engine.sender.send(.removeExtraReviewer(key: "usabilidad")).outcome == .applied)
    #expect(try agents()["extraReviewers"] == nil && agents()["reviewer"] != nil)
    #expect(try await engine.refusal(.removeExtraReviewer(key: "usabilidad")).text == "There is no extra reviewer “usabilidad” in engine.json.")
}

@Test func theFixtureEngineTurnsTheLeadReviewerOffAndOnOnlyWithAWholeDraft() async throws {
    let engine = try ScratchEngine()
    defer { engine.server.stop() }
    #expect(try await engine.sender.send(.leadReviewer(nil)).outcome == .applied)
    #expect(try engine.written()["agents"] != nil && (engine.written()["agents"] as? [String: Any])?["leadReviewer"] == nil)
    var draft = LeadReviewerDraft()
    [RoleChange.bot("acme-lead"), .provider("claude"), .model("claude-opus-5")].forEach { draft.apply($0) }
    var incomplete = LeadReviewerDraft()
    incomplete.apply(.provider("claude"))
    #expect(try await engine.refusal(.leadReviewer(incomplete)).text.hasPrefix("The lead reviewer needs "))
    #expect(try await engine.sender.send(.leadReviewer(draft)).outcome == .applied)
    #expect(try engine.role("leadReviewer") as NSDictionary == ["profile": "acme-lead", "provider": "claude", "model": "claude-opus-5"] as NSDictionary)
}

@Test func theFixtureEngineSetsAndTakesOutTheOrchestratorProfile() async throws {
    let engine = try ScratchEngine()
    defer { engine.server.stop() }
    #expect(try await engine.sender.send(.orchestratorProfile("acme-lead")).outcome == .applied)
    #expect(try engine.written()["orchestratorProfile"] as? String == "acme-lead")
    #expect(try await engine.sender.send(.orchestratorProfile(nil)).outcome == .applied)
    #expect(try engine.written()["orchestratorProfile"] == nil && engine.written()["repos"] != nil)
}

@Test func theFixtureEngineSetsARepoRoleFromTheFieldsThatAreSetAndResetTakesItOut() async throws {
    let engine = try ScratchEngine()
    defer { engine.server.stop() }
    // the fields that are set, and Reset takes the entry out (the repo's own list of reviewers stays: it is not a role's field)
    func repoAgents() throws -> [String: Any]? { try (engine.written()["repos"] as? [[String: Any]])?.first { $0["name"] as? String == "acme/web" }?["agents"] as? [String: Any] }
    #expect(try await engine.sender.send(.repoRole(repo: "acme/web", role: .reviewer, fields: RoleFields(model: "qwen", persona: RolePersona(name: "Rex")))).outcome == .applied)
    #expect(try repoAgents()?["reviewer"] as? NSDictionary == ["model": "qwen", "persona": ["name": "Rex"]] as NSDictionary)
    #expect(try await engine.sender.send(.repoRole(repo: "acme/web", role: .reviewer, fields: nil)).outcome == .applied)
    #expect(try repoAgents()?["reviewer"] == nil && repoAgents()?["extraReviewers"] != nil)
    #expect(try await engine.refusal(.repoRole(repo: "x/y", role: .author, fields: nil)).text == "x/y is no longer in the config file.")
    #expect(try await engine.refusal(.repoRole(repo: "acme/web", role: .author, fields: RoleFields(profile: "ghost"))).text == "Identity “ghost” is not one of your identities. Pick another.")
}

@Test func theFixtureEngineSetsARepoOwnListOfExtraReviewersWholeAndSwitchesItBetweenTheThreeChoices() async throws {
    let engine = try ScratchEngine()
    defer { engine.server.stop() }
    func repo(_ name: String = "acme/web") throws -> [String: Any] { try #require((engine.written()["repos"] as? [[String: Any]])?.first { $0["name"] as? String == name }) }
    func own(_ name: String = "acme/web") throws -> [String: Any]? { try (repo(name)["agents"] as? [String: Any])?["extraReviewers"] as? [String: Any] }
    func entry(_ key: String, _ name: String, profile: String = "gh", provider: String = "codex", effort: String? = nil) -> RepoExtraReviewer {
        RepoExtraReviewer(key: key, type: "general", name: name, profile: profile, provider: provider, model: "gpt-5", effort: effort)
    }
    let others = try (repo("acme/api") as NSDictionary, engine.written()["agents"] as? NSDictionary, engine.written()["profiles"] as? NSDictionary)

    // Same as everywhere: the key goes, and `agents` with it when it was the only one
    #expect(try await engine.sender.send(.repoExtraReviewers(repo: "acme/web", nil)).outcome == .applied)
    #expect(try own() == nil && repo()["agents"] == nil)
    // Own list: the map is what was sent, trimmed, with the keys it has and nothing of the global one
    #expect(try await engine.sender.send(.repoExtraReviewers(repo: "acme/web", [entry("seguridad-api", " Seguridad API "), entry("ux", "UX", profile: "acme-reviewer", provider: "claude", effort: "low")])).outcome == .applied)
    #expect(try own()?.keys.sorted() == ["seguridad-api", "ux"])
    #expect(try own()?["seguridad-api"] as? NSDictionary == ["type": "general", "name": "Seguridad API", "profile": "gh", "provider": "codex", "model": "gpt-5"] as NSDictionary)
    #expect(try own()?["ux"] as? NSDictionary == ["type": "general", "name": "UX", "profile": "acme-reviewer", "provider": "claude", "model": "gpt-5", "effort": "low"] as NSDictionary)
    // a whole map again replaces the earlier one: what is not in it is gone, and the repo's other keys stay
    #expect(try await engine.sender.send(.repoRole(repo: "acme/web", role: .reviewer, fields: RoleFields(model: "qwen"))).outcome == .applied)
    #expect(try await engine.sender.send(.repoExtraReviewers(repo: "acme/web", [entry("ux", "UX")])).outcome == .applied)
    #expect(try own()?.keys.sorted() == ["ux"] && (repo()["agents"] as? [String: Any])?["reviewer"] != nil)
    // None: `{}` stays in the file as an empty map
    #expect(try await engine.sender.send(.repoExtraReviewers(repo: "acme/web", [])).outcome == .applied)
    #expect(try own()?.isEmpty == true)
    #expect(try await engine.sender.send(.repoExtraReviewers(repo: "acme/web", nil)).outcome == .applied)
    #expect(try own() == nil && (repo()["agents"] as? [String: Any])?["reviewer"] != nil)
    // nothing else of the file moved
    #expect(try repo("acme/api") as NSDictionary == others.0 && engine.written()["agents"] as? NSDictionary == others.1 && engine.written()["profiles"] as? NSDictionary == others.2)

    // what the engine refuses is refused with its words and the file stays as it was
    let before = try Data(contentsOf: URL(fileURLWithPath: engine.file))
    func blank(_ field: WritableKeyPath<RepoExtraReviewer, String>) -> RepoExtraReviewer { var one = entry("ux", "UX"); one[keyPath: field] = " "; return one }
    for (change, words) in [
        (EngineConfigChange.repoExtraReviewers(repo: "x/y", []), "x/y is no longer in the config file."),
        (.repoExtraReviewers(repo: "acme/web", [entry("a", "A"), entry("b", "B"), entry("c", "C"), entry("d", "D")]), "At most 3 extra reviewers."),
        (.repoExtraReviewers(repo: "acme/web", [entry("Sec API", "A")]), "The key “Sec API” is a slug of up to 40 characters that starts with a letter, and it is not author, reviewer, lead, lead-reviewer."),
        (.repoExtraReviewers(repo: "acme/web", [entry("lead", "A")]), "The key “lead” is a slug of up to 40 characters that starts with a letter, and it is not author, reviewer, lead, lead-reviewer."),
        (.repoExtraReviewers(repo: "acme/web", [blank(\.profile)]), "An extra reviewer needs profile."),
        (.repoExtraReviewers(repo: "acme/web", [blank(\.name)]), "An extra reviewer needs name."),
        (.repoExtraReviewers(repo: "acme/web", [entry("a", String(repeating: "x", count: 41))]), "The name is one line of up to 40 characters."),
        (.repoExtraReviewers(repo: "acme/web", [entry("a", "Same"), entry("b", " sAME ")]), "“sAME” is already another reviewer’s name. Pick another one."),
        (.repoExtraReviewers(repo: "acme/web", [RepoExtraReviewer(key: "a", type: "Not a slug", name: "A", profile: "gh", provider: "codex", model: "m")]), "The type is a slug of up to 40 characters: it starts with a letter and holds lowercase letters, digits and hyphens."),
        (.repoExtraReviewers(repo: "acme/web", [entry("a", "A", profile: "ghost")]), "Identity “ghost” is not one of your identities. Pick another."),
        (.repoExtraReviewers(repo: "acme/web", [entry("a", "A", provider: "nope")]), "Provider “nope” is not an account in Providers. Pick another."),
        (.repoExtraReviewers(repo: "acme/web", [entry("a", "A", effort: "extreme")]), "Effort must be one of low, medium, high, xhigh, max."),
    ] {
        let refusal = try await engine.refusal(change)
        #expect(refusal.code == "config.problem" && refusal.text == words, Comment(rawValue: words))
    }
    #expect(try Data(contentsOf: URL(fileURLWithPath: engine.file)) == before)
}

@Test func theFixtureSessionsHostAnswersTheFiveProvidersRequestsLikeTheRealOneWithTheEnginesAnswer() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let file = ProvidersFile(folder: server.home)
    func accounts() throws -> [String] {
        let data = try #require(try file.read())
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return (json["providers"] as? [String: Any] ?? [:]).keys.sorted()
    }
    func refusal(_ request: ProvidersRequest) async throws -> Refusal {
        do { _ = try await host.changeProviders(request) } catch ControlError.remote(let refusal) { return refusal }
        throw FixtureError.socket("\(request) was not refused")
    }

    // set the detected accounts, add, edit: written to the scratch folder, with the engine's answer
    #expect(try await host.changeProviders(.setAccounts([DetectedAccount(name: "agy", harness: "agy")])).outcome == .applied)
    #expect(try await host.changeProviders(.addAccount(name: "spare", harness: "codex", configDir: "")).outcome == .applied)
    var draft = AccountDraft()
    draft.displayName = "Spare"
    #expect(try await host.changeProviders(.editAccount(name: "spare", draft: draft)).outcome == .applied)
    #expect(try accounts() == ["agy", "claude", "claude-work", "codex", "spare"])
    #expect(try accountDraft(named: "spare", in: file.read())?.displayName == "Spare")
    // and the page sees them
    #expect(try await host.providers().accounts.first { $0.name == "spare" }?.displayName == "Spare")

    // the refusals of the real host, with their codes
    #expect(try await refusal(.addAccount(name: "spare", harness: "codex", configDir: "")).has("account.taken"))
    #expect(try await refusal(.editAccount(name: "ghost", draft: draft)).has("account.missing"))
    #expect(try await refusal(.removeAccount(name: "ghost")).has("account.missing"))
    let inUse = try await refusal(.removeAccount(name: "claude-work"))
    #expect(inUse.has("account.inUse") && inUse.text.hasPrefix("claude-work is used by ") && inUse.text.contains("Chat agent work") && inUse.text.hasSuffix(", so it stays. Point those at another account first."))
    #expect(try await host.changeProviders(.removeAccount(name: "spare")).outcome == .applied)
    #expect(try accounts() == ["agy", "claude", "claude-work", "codex"])

    // the text generator: chosen, then cleared, and a server that is not one is refused
    #expect(try await host.changeProviders(.setTextGenerator(TextGeneratorChoice(server: "ollama", model: "qwen3:8b"))).outcome == .applied)
    #expect(try await host.providers().textGenerator == HostProviders.TextGenerator(name: "ollama", kind: "ollama", model: "qwen3:8b"))
    #expect(try await host.changeProviders(.setTextGenerator(nil)).outcome == .applied)
    #expect(try await host.providers().textGenerator == nil)
    #expect(try await refusal(.setTextGenerator(TextGeneratorChoice(server: "openai", model: "m"))).has("config.problem"))
}

@MainActor @Test func theProvidersStoreChangesTheFixtureFolderThroughTheHostAndShowsWhyItWasRefused() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let file = ProvidersFile(folder: server.home)
    let store = ProvidersStore(host: SessionsClient(socketPath: { server.sessionsSocketPath }), log: { _ in }, status: ReloadStatus(), bundle: english.bundle, locale: english.locale)
    await store.load()
    #expect(await store.addAccount(name: "claude-two", harness: "claude", configDir: "~/.claude-two"))
    await store.settled()
    #expect(store.editProblem == nil && store.editNote == nil)
    #expect(try accountDraft(named: "claude-two", in: file.read())?.configDir == "~/.claude-two")
    #expect(await store.remove(name: "claude") == false)
    #expect(store.editProblem?.hasPrefix("claude is used by ") == true && store.editProblem?.contains("Chat agent claude") == true)
    #expect(await store.remove(name: "claude-two"))
    #expect(try accountDraft(named: "claude-two", in: file.read()) == nil)
}

@Test func theFixtureSessionsHostAnswersTheNineProjectRequestsLikeTheRealOneAndWritesItsScratchFolder() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let file = ProjectsFile(folder: server.home)
    let first = try #require(try file.read().first)
    let folder = server.home + "/elsewhere"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    func entry(_ path: String) throws -> ProjectEntry { try #require(try file.read().first { $0.path == path }) }

    // added, then already one however the folder is written
    let added = try await host.changeProjects(.add(folder: folder))
    let made = try entry(folder)
    #expect(added.added == true && added.saved?.path == folder && made.origin == "added" && made.name == "elsewhere")
    let again = try await host.changeProjects(.add(folder: folder))
    #expect(again.added == false)

    // the keys of the entry the person wrote stay, a null takes one out
    _ = try await host.changeProjects(.update(path: folder, name: .set("Else")))
    _ = try await host.changeProjects(.update(path: folder, pinned: true))
    _ = try await host.changeProjects(.updateTags(path: folder, add: ["B", " a "], remove: []))
    _ = try await host.changeProjects(.updateIcon(path: folder, color: .set("teal"), mark: .set("bolt")))
    _ = try await host.changeProjects(.updateDefaults(path: folder, changes: ["agent": .text("claude"), "access": .map(["mode": "plan"])]))
    _ = try await host.changeProjects(.updateActions(path: folder, actions: [ProjectAction(name: "Setup", command: "make", when: .afterClone)]))
    var written = try entry(folder)
    #expect(written.name == "Else" && written.pinned && written.tags == ["b", "a"] && written.iconColor == "teal" && written.iconMark == "bolt")
    #expect(written.defaults.agent == "claude" && written.defaults.access == ["mode": "plan"] && written.actions.map(\.name) == ["Setup"])
    _ = try await host.changeProjects(.update(path: folder, pinned: false))
    _ = try await host.changeProjects(.updateTags(path: folder, add: [], remove: ["a", "B"]))
    _ = try await host.changeProjects(.updateIcon(path: folder, color: .clear, mark: .clear))
    _ = try await host.changeProjects(.updateActions(path: folder, actions: []))
    written = try entry(folder)
    #expect(written.pinned == false && written.tags.isEmpty && written.json["icon"] == nil && written.json["actions"] == nil && written.defaults.agent == "claude")

    // moved, then removed
    let moved = folder + "-moved"
    let movedTo = try await host.changeProjects(.move(path: folder, folder: moved))
    #expect(movedTo.saved?.path == moved)
    let removed = try await host.changeProjects(.remove(path: moved))
    #expect(removed.removed == moved)
    let left = try file.read().map(\.path)
    #expect(left.first == first.path && left.contains(moved) == false && left.contains(folder) == false)

    // refused with a code and the file left as it was
    let before = try Data(contentsOf: file.url)
    for (change, code) in [(ProjectsChange.remove(path: "/nowhere"), "project.missing"), (.update(path: "/nowhere", name: .set("x")), "project.missing"), (.move(path: first.path, folder: "relative"), "config.problem")] {
        do {
            _ = try await host.changeProjects(change)
            Issue.record("\(change.cmd) was saved")
        } catch ControlError.remote(let refusal) {
            #expect(refusal.code == code, Comment(rawValue: change.cmd))
        }
    }
    #expect(try Data(contentsOf: file.url) == before)

    // the projects folder goes to sessions.json, and Carrier's own folders are refused with the old one left
    let chat = URL(fileURLWithPath: CarrierPlaces(folder: server.home).sessionsConfig)
    let chatBefore = try Data(contentsOf: chat)
    let set = try await host.changeProjects(.setFolder("/Users/demo/code"))
    #expect(set.saved?.projectsFolder == "/Users/demo/code")
    let after = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: chat)) as? [String: Any])
    let kept = try #require(JSONSerialization.jsonObject(with: chatBefore) as? [String: Any])
    #expect(after["projectsFolder"] as? String == "/Users/demo/code" && after.count == kept.count + (kept["projectsFolder"] == nil ? 1 : 0))
    do {
        _ = try await host.changeProjects(.setFolder(server.home + "/engine/x"))
        Issue.record("a folder inside engine was saved")
    } catch ControlError.remote(let refusal) {
        #expect(refusal.code == "folder.insideCarrier")
    }
}

// `harnessModels` (docs/adr/server/0079 and 0084): the fixture host lists the golden models for an Antigravity account in its home and refuses with the code the service throws when it has none.
@Test func theFixtureHostListsTheGoldenAgyModelsOnlyWithAnAgyAccount() throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let client = try #require(ControlClient.connect(path: server.sessionsSocketPath))
    _ = try client.hello()
    // the fixture home has no Antigravity account: refused with a code, nothing listed
    #expect(throws: ControlError.self) { _ = try client.request("harnessModels", fields: ",\"harness\":\"agy\"") }
    server.changeProviders(["claude": ["harness": "claude"], "antigravity": ["harness": "agy"]])
    let reply = try JSONDecoder().decode(HarnessModelsReply.self, from: client.request("harnessModels", fields: ",\"harness\":\"agy\""))
    #expect(reply.options.map(\.id) == ["gemini-4-argon-low", "gemini-4-argon-high", "gpt-oss-120b-medium"])
    // the offers say that account found, which is what asks for the models
    let offers = try JSONDecoder().decode(OffersReply.self, from: client.request("offers")).offers
    #expect(offers.hasFoundAccount(ofHarness: "agy"))
}

// docs/adr/sessions/0105: the fixture host says it has scratch sessions and a plan of that kind opens one, in a folder of its own, flagged and listed, so `--fixture` shows the flow
@Test func theFixtureHostOffersScratchAndOpensAScratchPlanInAFolderOfItsOwn() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    #expect(try await host.offers().scratch)
    let first = try await host.open(plan: SessionPlan(agent: "claude", workspace: .scratch, text: "look into this"))
    let second = try await host.open(plan: SessionPlan(agent: "claude", workspace: .scratch, text: "and this"))
    let rows = try await host.list(archived: false)
    let made = try #require(rows.first { $0.id == first })
    #expect(made.scratch && made.folder.hasPrefix("/Users/dev/.carrier/sessions/scratch/"))
    // a second one has another folder, and a plan of a folder is no scratch session
    #expect(try #require(rows.first { $0.id == second }).folder != made.folder)
    let project = try await host.open(plan: SessionPlan(agent: "claude", folder: "/w/api", text: "hi"))
    #expect(try await host.list(archived: false).first { $0.id == project }?.scratch == false)
    // its conversation shows the message that was sent
    #expect(try await host.events(first, after: 0, limit: 50).events.contains { $0.kind == "user" && $0.text == "look into this" })
}

@Test func theFixtureHostSaysWhetherATurnIsOpenAndOneSessionRunsASubagentWithNoTurn() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let sessions = try await host.list(archived: false)
    let working = try #require(sessions.first { $0.state == .working })
    let idle = try #require(sessions.first { $0.state == .idle })
    let subagents = try #require(sessions.first { $0.title == "Two launches with nested subagents" })
    #expect(try await host.events(working.id, after: 0, limit: 200).turn == true)
    #expect(try await host.events(idle.id, after: 0, limit: 200).turn == false)
    // working, with the turn closed: the one to try a message while a subagent runs
    let reply = try await host.events(subagents.id, after: 0, limit: 200)
    #expect(reply.state == .working && reply.turn == false)
}

@Test func theFixtureChatHostForksAMarkedTurnIntoAPreparingSessionRefusesTheRestAndCancellingItDeletesIt() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let source = "a2000000-0000-4000-8000-000000000001"
    // the first turn is from before forks: no mark
    await #expect(throws: ControlError.self) { _ = try await host.fork(source, at: 3) }
    await #expect(throws: ControlError.self) { _ = try await host.fork(source, at: 2) }
    await #expect(throws: ControlError.self) { _ = try await host.fork("5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01", at: 1) }
    let before = try await host.events(source, after: 0, limit: 200).events

    let id = try await host.fork(source, at: 9)
    let listed = try #require(try await host.list(archived: false).first { $0.id == id })
    #expect(listed.title == "Fork: Rename the sync worker flags" && listed.state == .preparing && listed.forkedFrom?.id == source)
    let reply = try await host.events(id, after: 0, limit: 200)
    #expect(reply.preparation == .running && reply.events.map(\.code).first == "session.notice.forked")
    #expect(preparationSteps(reply.events).map(\.step) == ["worktree", "restore"])
    #expect(try await host.events(source, after: 0, limit: 200).events == before)

    #expect(try await host.cancelPreparation(id) == nil)
    #expect(try await host.list(archived: false).contains { $0.id == id } == false)
}

@Test func theAnsweredPreparingFixturesMakeTheirFoldedGroupsWhereTheyHappened() async throws {
    // the golden files the server needs, with the app's own list and the Preparing sessions over them
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("preparing-fixtures-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.copyItem(at: testPaths().fixtures, to: folder)
    let app = testPaths().root.appendingPathComponent("macos/AppFixture")
    for name in try FileManager.default.contentsOfDirectory(atPath: app.path) where name == "chat-list.json" || name.hasPrefix("chat-events-preparing-") {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        try FileManager.default.copyItem(at: app.appendingPathComponent(name), to: folder.appendingPathComponent(name))
    }
    let server = try FixtureServer(fixtures: folder.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let groups = { (n: String) async throws -> [PreparationGroup] in
        let reply = try await host.events("b5000000-0000-4000-8000-0000000000\(n)", after: 0, limit: 200)
        return preparationGroups(reply.events, preparation: reply.preparation, progress: reply.progress, restoring: reply.preparation == .running && reply.state != .preparing)
    }
    // answered: one folded group, under the first message, with how long it took
    let answered = try await groups("04")
    #expect(answered.map(\.live) == [false] && answered.first?.kind == .start && answered.first?.steps.count == 4 && answered.first?.ms != nil)
    // a fork the agent answered: folded, at the top
    let fork = try await groups("12")
    #expect(fork.map(\.live) == [false] && fork.first?.kind == .fork && fork.first?.steps.map(\.step) == ["worktree", "restore", "action", "agent"])
    // a restore the agent answered: the first preparation and the restore, both folded, the restore under its own message (the second one) and not the last
    let restored = try await groups("13")
    #expect(restored.map(\.live) == [false, false] && restored.map(\.kind) == [.start, .restore(after: 7)] && restored[1].steps.map(\.step) == ["worktree", "action"])
    // the restore that goes on: the first preparation folded above it, the restore open
    #expect(try await groups("11").map(\.live) == [false, true])
    // a first message that ended in error: its failed `message` step is the first preparation's, open with the reason, and not a restore
    let errored = try await groups("14")
    #expect(errored.map(\.kind) == [.start] && errored.map(\.live) == [true] && errored.first?.steps.last?.status == .failed)
    // a restore that stopped: open as one that could not be prepared, under its own message, with the first preparation folded above it
    let stopped = try await groups("15")
    #expect(stopped.map(\.kind) == [.start, .restore(after: 7)] && stopped.map(\.stopped) == [false, true] && stopped[1].steps.last?.reason != nil)
}

@Test func aProviderRunOfTheHandOversFixtureOpensWithItsParentAndItsApproval() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("run-fixtures-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.copyItem(at: testPaths().fixtures, to: folder)
    let app = testPaths().root.appendingPathComponent("macos/AppFixture")
    for name in try FileManager.default.contentsOfDirectory(atPath: app.path) where name == "chat-list.json" || name.hasPrefix("chat-events-run-") {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        try FileManager.default.copyItem(at: app.appendingPathComponent(name), to: folder.appendingPathComponent(name))
    }
    let server = try FixtureServer(fixtures: folder.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let parent = "b4000000-0000-4000-8000-00000000000d"
    let waiting = try await host.events("b4000000-0000-4000-8000-0000000000d2", after: 0, limit: 200)
    // the list leaves the run out, and `events` still answers for it, naming its parent and what it waits for
    #expect(try await host.list(archived: false).contains { $0.id == "b4000000-0000-4000-8000-0000000000d2" } == false)
    #expect(waiting.facts?.parentSessionId == parent)
    #expect(waiting.state == .waitingApproval)
    #expect(waiting.pending == ["r2a"])
    try await host.answer("b4000000-0000-4000-8000-0000000000d2", approval: "r2a", choice: "accept", answers: nil)
    #expect(try await host.events("b4000000-0000-4000-8000-0000000000d2", after: 0, limit: 200).pending.isEmpty)
    // a created session is a session of the list, with no parent
    #expect(try await host.events("b4000000-0000-4000-8000-00000000000a", after: 0, limit: 200).facts?.parentSessionId == nil)
}
