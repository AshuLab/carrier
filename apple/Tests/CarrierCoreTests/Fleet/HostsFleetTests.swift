import Foundation
import Testing

@testable import CarrierCore

// The Fleet of several hosts read through their connections, against the iPhone's fixture hosts, whose engines answer as `carrier server` serves them.

private let phoneFixtures = testPaths().root.appendingPathComponent("ios/Carrier/Fixtures").path

@MainActor private final class Phone {
    let folder = URL(fileURLWithPath: NSTemporaryDirectory() + "hosts-fleet-\(UUID().uuidString)")
    let suite = "hosts-fleet-\(UUID().uuidString)"
    let defaults: UserDefaults
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
    let hosts: FixtureHosts
    let connections: HostConnections

    init(_ state: FixtureFleet = .working) throws {
        defaults = UserDefaults(suiteName: suite)!
        hosts = try FixtureHosts(plan: FixtureHosts.Plan(fixtures: phoneFixtures, fleet: state), registry: registry, down: false, reading: false)
        connections = HostConnections(registry: registry)
    }

    func fleet() -> HostsFleet {
        let fleet = HostsFleet(connections: connections, folder: folder, defaults: defaults, configs: EngineConfigStore())
        fleet.sync()
        return fleet
    }

    func end(_ fleet: HostsFleet...) {
        fleet.forEach { $0.foreground(false) }
        connections.foreground(false)
        hosts.stop()
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    var files: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted() }
}

@MainActor private func until(_ done: () -> Bool) async -> Bool {
    for _ in 0..<1000 {
        if done() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return false
}

@MainActor @Test func theHostsEpicsAreOneListAndAPauseIsOfOneHost() async throws {
    let phone = try Phone(), fleet = phone.fleet()
    defer { phone.end(fleet) }
    fleet.foreground(true)
    #expect(await until { fleet.hosts.count { $0.value.mode == .running } == 2 })
    let list = fleet.list()
    #expect(list.groups.map(\.section) == [.yourTurn, .ready, .running, .queued, .finished])
    #expect(list.rows(.queued).map(\.id) == ["acme/carrier#418", "acme/web#112"], "the one both queue once")
    #expect(list.rows(.running).contains { $0.id == "acme/carrier#398" } && list.rows(.finished).contains { $0.id == "acme/carrier#398" } == false)
    #expect(list.waiting == 4 && fleet.waiting == 4)

    let studio = try #require(fleet.hosts.first { $0.connection.name == "Mac Studio" })
    #expect(await studio.send(.pause) == nil)
    #expect(await until { fleet.list().notices.map(\.title) == [Copy.phoneFleetPausedTitle(name: "Mac Studio")] })
    #expect(await studio.send(.resume) == nil)
    #expect(await until { fleet.list().notices.isEmpty })
    #expect(await fleet.checkNow() == [])
}

@MainActor @Test func whatEachHostSaidIsKeptForTheNextLaunchAndGoesWithTheHost() async throws {
    let phone = try Phone(), first = phone.fleet()
    first.foreground(true)
    #expect(await until { first.hosts.count { $0.value.mode == .running } == 2 })
    let ids = first.hosts.filter { $0.value.mode == .running }.map(\.id).sorted()
    #expect(phone.files == ids.map { "\($0).json" })
    for name in phone.files {
        let words = try String(contentsOf: phone.folder.appendingPathComponent(name), encoding: .utf8)
        #expect(words.contains("needsHumanOptions") == false && words.contains("lastError") == false, "no agent's text")
    }
    first.foreground(false)
    phone.hosts.stopAll()

    let next = phone.fleet()
    defer { phone.end(next) }
    #expect(next.hosts.filter { $0.value.kept != nil }.map(\.id).sorted() == ids)
    next.foreground(true)
    #expect(await until { next.hosts.filter { ids.contains($0.id) }.allSatisfy { $0.value.mode == .away } })
    let list = next.list()
    #expect(list.rows(.running).isEmpty == false && list.rows(.running).allSatisfy(\.dimmed) && list.waiting == 0)

    let gone = try #require(phone.registry.choices.compactMap { if case .remote(let record) = $0, record.name == "Mac Studio" { record } else { nil } }.first)
    phone.registry.remove(gone)
    #expect(await until { phone.connections.connections.contains { $0.id == gone.id.uuidString } == false })
    next.sync()
    #expect(phone.files == ids.filter { $0 != gone.id.uuidString }.map { "\($0).json" })
}

@MainActor @Test func whatAHostSaidBeforeAPauseIsNotOfferedWhenItSaysNothingAfter() async throws {
    // takes the connection and never ends its hello, and what comes keeps the app's limit for an answer from passing
    let mute = TestServer { connection in
        for _ in 0..<60 {
            connection.send(" ")
            Thread.sleep(forTimeInterval: 0.5)
        }
    }
    defer { mute.stop() }
    let connection = HostConnection(
        choice: .thisMac, address: HostAddress(remote: nil, local: { [path = mute.path] in .unix(path: path) }), links: { SessionsLink(address: $0, log: { _ in }) }, offerStore: .shared,
        offersSafety: { _ in 20 })
    let suite = "hosts-fleet-\(UUID().uuidString)", defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let answers = EpicAnswers(defaults: defaults, carrierFolder: "/tmp/no-carrier", host: { _ in nil })
    let host = HostFleet(connection: connection, file: nil, configs: EngineConfigStore(), answers: answers)
    var snapshot = try decodeSnapshot(Data(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot.json")))
    snapshot.now = Date().epochMilliseconds + 3_600_000
    host.hear(.running(snapshot))
    #expect(abs(host.now - snapshot.now) < 5000, "its clock is an hour ahead")
    host.patience = .milliseconds(50)
    host.start()
    defer { host.stop() }
    #expect(host.value.mode == .running)
    #expect(await until { host.value.mode == .away })
    #expect(host.value.snapshot == snapshot, "what it said still shows")
}

@MainActor @Test func aHostThatAnswersAfterAPauseGoesOnAndOneNobodyCouldAskIsNotOneWithNoFleet() async throws {
    let phone = try Phone(), fleet = phone.fleet()
    defer { phone.end(fleet) }
    fleet.foreground(true)
    #expect(await until { fleet.hosts.count { $0.value.mode == .running } == 2 })
    let studio = try #require(fleet.hosts.first { $0.connection.name == "Mac Studio" })
    studio.patience = .milliseconds(400)
    fleet.foreground(false)
    fleet.foreground(true)
    try await Task.sleep(for: .milliseconds(600))
    #expect(studio.value.mode == .running)

    let store = EngineConfigStore()
    #expect(store.configKnown(host: studio.id) == nil)
    phone.hosts.stopAll()
    _ = await store.refresh(host: studio.id, client: studio.connection.client)
    #expect(store.configKnown(host: studio.id) == nil, "not told")
}

@MainActor @Test func hostsWithNoFleetHaveNone() async throws {
    let phone = try Phone(.none), fleet = phone.fleet()
    defer { phone.end(fleet) }
    phone.connections.foreground(true)
    fleet.foreground(true)
    #expect(await until { fleet.hosts.first?.value.setUp == false && fleet.hosts.first?.state == .stopped })
    #expect(fleet.list().groups.isEmpty)
}

// MARK: what is asked of the host that has a stopped epic

@MainActor private func waiting(_ issue: Int, in fleet: HostsFleet) -> PanelEpic? {
    fleet.hosts.lazy.compactMap { host -> PanelEpic? in if case .running(let snapshot)? = host.state { snapshot.epics.first { $0.issue == issue && $0.status == .needsHuman } } else { nil } }.first
}

@MainActor @Test func anAnswerWithAFileReachesTheHostOfTheEpicAndTheEpicGoesOn() async throws {
    let phone = try Phone(), fleet = phone.fleet()
    defer { phone.end(fleet) }
    fleet.foreground(true)
    #expect(await until { waiting(412, in: fleet) != nil })
    let host = try #require(fleet.hosts.first { $0.connection.name == "Mac Studio" }), epic = try #require(waiting(412, in: fleet))
    let ref = EpicRef(host: host.id, repo: epic.repo, issue: epic.issue)
    let piece = try #require(answerPiece(epic, sessions: nil, canAnswer: true, running: true))
    let box = fleet.answers.box(ref, stop: piece.stop)
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("answer-\(UUID().uuidString).txt")
    try Data("abc".utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    box.option = piece.options.first?.title
    box.uploads.attach([file])
    #expect(await until { box.files.count == 1 && box.files.first?.uploading == nil })
    #expect(box.files.first?.problem == nil && box.files.first?.copy != nil, "it went up through the sessions service of that host")
    await host.answer(ref, box, to: piece, of: fleet.answers)
    #expect(fleet.answers.answered(ref, stop: piece.stop) && box.problem == nil)
    #expect(await until { waiting(412, in: fleet) == nil }, "the epic goes on")
    #expect(waiting(388, in: fleet) != nil, "no other does")
}

@MainActor @Test func anAnswerThatDoesNotArriveKeepsWhatWasWrittenAndNamesTheHost() async throws {
    let phone = try Phone(), fleet = phone.fleet()
    defer { phone.end(fleet) }
    fleet.foreground(true)
    #expect(await until { waiting(412, in: fleet) != nil })
    let host = try #require(fleet.hosts.first { $0.connection.name == "Mac Studio" }), epic = try #require(waiting(412, in: fleet))
    let ref = EpicRef(host: host.id, repo: epic.repo, issue: epic.issue), piece = try #require(answerPiece(epic, sessions: nil, canAnswer: true, running: true))
    let box = fleet.answers.box(ref, stop: piece.stop)
    box.text = "At the top"
    phone.hosts.stopAll()
    await host.answer(ref, box, to: piece, of: fleet.answers)
    #expect(box.text == "At the top" && box.phase == .idle && box.canSend)
    #expect(box.problem == Copy.phoneFleetNoReply(name: "Mac Studio"))
}

@MainActor @Test func aFailedEpicAndOneWithNoQuotaGoOnInTheirHost() async throws {
    let phone = try Phone(), fleet = phone.fleet()
    defer { phone.end(fleet) }
    fleet.foreground(true)
    #expect(await until { waiting(89, in: fleet) != nil && waiting(407, in: fleet) != nil })
    let (work, studio) = (try #require(fleet.hosts.first { $0.connection.name == "Work Mac" }), try #require(fleet.hosts.first { $0.connection.name == "Mac Studio" }))
    let failed = EpicRef(host: work.id, repo: "acme/web", issue: 89), quota = EpicRef(host: studio.id, repo: "acme/docs", issue: 407)
    // asked of the host that does not have it
    await studio.resume(EpicRef(host: studio.id, repo: "acme/web", issue: 89))
    #expect(studio.epics.resumeRefusals.values.first == Copy.epicsResumeRefusedUnknown())
    await work.resume(failed, move: QuotaMove(author: "codex"))
    #expect(work.epics.resumeRefusals.isEmpty)
    #expect(await until { waiting(89, in: fleet) == nil })
    await studio.goOn(quota, .wait)
    #expect(await until { waiting(407, in: fleet)?.isWaiting == true }, "it waits for its quota")
}

@MainActor @Test func eachHostSaysHowItsFleetGoesAndARequestThatFailsSaysWhy() async throws {
    let phone = try Phone(), fleet = phone.fleet()
    defer { phone.end(fleet) }
    fleet.foreground(true)
    #expect(await until { fleet.rows.count == 2 })
    let studio = try #require(fleet.hosts.first { $0.connection.name == "Mac Studio" })
    #expect(fleet.rows.map(\.command) == [.pause, .pause])
    #expect(await studio.send(.pause) == nil)
    #expect(await until { fleet.rows.first { $0.id == studio.id }?.command == .resume })
    #expect(fleet.rows.filter { $0.id != studio.id }.map(\.command) == [.pause], "of one host")
    phone.hosts.stopAll()
    #expect(await studio.send(.resume) == Copy.phoneFleetFailed(name: "Mac Studio"))
    // the other one is not on screen, so it is read again in 20 seconds unless something is asked of it
    await fleet.checkNow()
    #expect(await until { fleet.rows.allSatisfy { $0.command == nil } }, "nothing is offered on a host that does not answer")
}
