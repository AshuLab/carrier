import Foundation
import Testing

@testable import CarrierCore

// The background work of the iPhone's fixture sessions ("Background: <state>" in `ios/Carrier/Fixtures/hosts.json`), read and stopped through the same connections the app holds.

private let bgFixtures = testPaths().root.appendingPathComponent("ios/Carrier/Fixtures").path

private final class BgReaders: @unchecked Sendable {
    private let lock = NSLock()
    private var links: [ServiceAddress: SessionsLink] = [:]
    func link(for address: ServiceAddress) -> SessionsLink {
        lock.withLock {
            if let known = links[address] { return known }
            let made = SessionsLink(address: address, pace: { 0.02 }, looking: { true }, safety: { _ in 20 }, log: { _ in })
            links[address] = made
            return made
        }
    }
}

@MainActor private final class BgRig {
    let fixtureHosts: FixtureHosts
    let hosts: HostConnections
    private let scratch = NSTemporaryDirectory() + "carrier-background-\(UUID().uuidString)"

    init() throws {
        let registry = ServerRegistry(file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
        fixtureHosts = try FixtureHosts(plan: FixtureHosts.Plan(fixtures: bgFixtures), registry: registry, down: false, reading: false)
        let readers = BgReaders()
        hosts = HostConnections(registry: registry, links: { readers.link(for: $0) })
        hosts.start()
    }

    func stop() {
        hosts.stop()
        fixtureHosts.stop()
        try? FileManager.default.removeItem(atPath: scratch)
    }

    func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
        for _ in 0..<6000 {
            if done() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    /// The conversation of the session with that title on Mac Studio, read once.
    func conversation(_ title: String) async throws -> ConversationModel {
        #expect(await until { self.hosts.shown.filter { $0.reach.answers }.count == 2 })
        let all = AllSessions(connections: hosts)
        #expect(await until { all.active.contains { $0.title == title } })
        let row = try #require(all.active.first { $0.title == title })
        let model = ConversationModel(hosts: { [hosts] in hosts.client(for: $0) }, key: row.key, log: { _ in })
        await model.poll()
        return model
    }
}

@MainActor @Test func theFixtureSessionOfSubagentsHasTwoThatRunAndThreeThatEndedAndStopAllStopsTheOnesThatRun() async throws {
    let rig = try BgRig()
    defer { rig.stop() }
    let model = try await rig.conversation("Background: subagents")
    #expect(model.subagents.counts == BackgroundCounts(running: 2, finished: 3, failed: 1))
    #expect(model.subagents.finished.map(\.status) == [.completed, .failed, .stopped])
    #expect(model.subagents.running.allSatisfy { $0.taskId != nil })
    await model.stopSubagents()
    var stopped = false
    for _ in 0..<600 where stopped == false {
        await model.poll()
        stopped = model.subagents.counts.isRunning == false
        if stopped == false { try? await Task.sleep(for: .milliseconds(10)) }
    }
    #expect(stopped && model.subagents.counts == BackgroundCounts(running: 0, finished: 5, failed: 1))
}

@MainActor @Test func theFixtureSessionOfProcessesHasOneThatRunsAndTwoThatEndedAndStoppingOneMovesItToEnded() async throws {
    let rig = try BgRig()
    defer { rig.stop() }
    let model = try await rig.conversation("Background: processes")
    let card = try #require(model.processesCard)
    #expect(card.running.map(\.name) == ["pnpm test --watch"] && card.ended.map(\.outcome) == [.completed, .failed])
    await model.stopTask(try #require(card.running.first).id)
    var moved = false
    for _ in 0..<600 where moved == false {
        await model.poll()
        moved = model.processesCard?.running.isEmpty == true
        if moved == false { try? await Task.sleep(for: .milliseconds(10)) }
    }
    #expect(moved && model.processesCard?.ended.map(\.outcome) == [.stopped, .completed, .failed])
}

@MainActor @Test func theFixtureSessionsOfRunsAndCreatedSessionsAreTheHostsListAndTheCapsuleHasAllFourKindsInTheLastOne() async throws {
    let rig = try BgRig()
    defer { rig.stop() }
    let runs = try await rig.conversation("Background: runs")
    let sessions = rig.hosts.connection(for: runs.key.host)?.sessions?.active ?? []
    let handed = HandedOverLists(of: runs.key.id, in: sessions)
    #expect(handed.runs.counts == BackgroundCounts(running: 2, finished: 1) && handed.runs.needsPerson)

    let four = try await rig.conversation("Background: four")
    let all = HandedOverLists(of: four.key.id, in: rig.hosts.connection(for: four.key.host)?.sessions?.active ?? [])
    let capsule = BackgroundCapsule(subagents: four.subagents, processes: four.processesCard, handed: all)
    #expect(capsule.segments.map(\.kind) == [.subagents, .runs, .created, .processes] && capsule.isRunning)

    let ended = try await rig.conversation("Background: ended")
    let quiet = BackgroundCapsule(subagents: ended.subagents, processes: ended.processesCard, handed: .empty)
    #expect(quiet.segments.map(\.kind) == [.subagents, .processes] && quiet.isRunning == false)
}
