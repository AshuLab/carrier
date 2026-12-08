import Foundation
import Testing
@testable import CarrierCore

// Settings configure the server of This Mac and the app has no server in use there (docs/adr/server/0080). With a REMOTE host chosen as the server in use, what the Settings pages write and read (Providers,
// Roles, Watching, Behavior, the Engine page's GitHub identity, the Sessions ages, Health) goes to This Mac's sessions service and to nothing else; with This Mac not answering it is refused in words, and
// still nothing is sent to the remote host. The objects here are built the way the app builds them (`AppHealth`, `EngineConfigSender.app`, `SessionsTab`): from `HostConnections`' This Mac.

private final class Readers: @unchecked Sendable {
    private let lock = NSLock()
    private var links: [ServiceAddress: SessionsLink] = [:]

    func link(for address: ServiceAddress) -> SessionsLink {
        lock.withLock {
            if let known = links[address] { return known }
            let made = SessionsLink(address: address, pace: { 0.05 }, looking: { true }, safety: { _ in 20 }, log: { _ in })
            links[address] = made
            return made
        }
    }
}

/// What This Mac's sessions service was asked, and what it answers to each request: a Unix socket that lists the capabilities of a current host.
private final class ThisMacService: @unchecked Sendable {
    private let lock = NSLock()
    private var asked: [String] = []
    private let server: TestServer

    private static let replies = [
        "setAccounts": #"{"engine":"notRunning"}"#,
        "providers": #"{"accounts":[],"unadded":[],"servers":[]}"#,
        "editSessionsSettings": #"{"saved":{"archiveAfterDays":7}}"#,
        "health": #"{"git":"ready","gh":"signedOut","agents":[]}"#,
    ]

    init(path: String) {
        let log = Log()
        server = TestServer(path: path) { connection in
            connection.send(#"{"event":"hello","protocol":1,"version":"x","capabilities":["list","config","engineConfig","skills","providers","health"]}"# + "\n")
            while let line = connection.readLine() {
                guard let request = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], let id = request["id"] as? Int, let command = request["cmd"] as? String else { continue }
                log.add(command)
                let data = Self.replies[command] ?? #"{"saved":{},"engine":"notRunning"}"#
                connection.send(#"{"id":\#(id),"ok":true,"data":\#(data)}"# + "\n")
            }
        }
        self.log = log
    }

    private let log: Log
    var commands: [String] { log.all }
    func stop() { server.stop() }

    final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var lines: [String] = []
        func add(_ line: String) { lock.withLock { lines.append(line) } }
        var all: [String] { lock.withLock { lines } }
    }
}

private final class FakeRunner: ProcessRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var commands: [ProcessCommand] = []
    var ran: [ProcessCommand] { lock.withLock { commands } }
    func run(_ command: ProcessCommand) async throws -> ProcessResult {
        lock.withLock { commands.append(command) }
        return ProcessResult(output: "{\"ok\":true,\"data\":{\"saved\":{},\"engine\":\"notRunning\"}}\n", status: 0)
    }
    func spawnDetached(_ command: ProcessCommand, log: String) throws -> any SpawnedProcess { throw ControlError.closed }
    func detectShell() async -> Detection? { nil }
}

/// A Carrier folder of its own, a remote host that is the one in use and, when `thisMacAnswers`, This Mac's sessions service on the socket of that folder.
@MainActor private final class Rig {
    let folder: String
    let registry: ServerRegistry
    let connections: HostConnections
    let remote: RemoteHostServer
    let record: ServerRecord
    let thisMac: ThisMacService?

    init(thisMacAnswers: Bool) throws {
        // a socket path holds 103 bytes: the folder is short
        folder = "/tmp/cc-\(UUID().uuidString.prefix(8))"
        let places = CarrierPlaces(folder: folder)
        try FileManager.default.createDirectory(atPath: places.sessionsState, withIntermediateDirectories: true)
        registry = ServerRegistry(file: StateFile(fileURL: URL(fileURLWithPath: folder + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), places: { places })
        let readers = Readers()
        connections = HostConnections(registry: registry, links: { readers.link(for: $0) })
        // the remote host lists every capability a write here needs, so a request that went to it would be answered and counted
        remote = try RemoteHostServer(.serving(version: "0.27.0"), can: ["config", "engineConfig", "skills", "providers", "health"])
        record = try registry.add(name: "Studio", address: remote.url, token: "")
        registry.select(.remote(record))
        thisMac = thisMacAnswers ? ThisMacService(path: places.sessionsSocket) : nil
    }

    /// The default for what has no host of its own is the remote host: the scenario the Settings pages must not follow.
    var remoteIsInUse: Bool { connections.inUse.id == record.id.uuidString && connections.inUse.isLocal == false }
    /// Nothing was asked of the remote host: not even a connection that sent a request.
    var remoteWasLeftAlone: Bool { remote.connectionsAsking == 0 }

    var thisMacClient: SessionsClient { connections.thisMac.client }

    func stop() {
        thisMac?.stop()
        remote.stop()
        try? FileManager.default.removeItem(atPath: folder)
    }
}

@MainActor private func providersStore(_ client: SessionsClient, folder: String) -> ProvidersStore {
    ProvidersStore(host: client, file: { ProvidersFile(folder: folder) }, log: { _ in }, status: ReloadStatus(), bundle: english.bundle, locale: english.locale)
}

@MainActor @Test func withARemoteHostInUseAProvidersWriteGoesToThisMacAndToNothingElse() async throws {
    let rig = try Rig(thisMacAnswers: true)
    defer { rig.stop() }
    #expect(rig.remoteIsInUse)
    let store = providersStore(rig.thisMacClient.launching(config: nil), folder: rig.folder)
    await store.add(harness: "claude")
    #expect(store.addProblem == nil)
    #expect(try #require(rig.thisMac).commands.contains("setAccounts"))
    #expect(rig.remoteWasLeftAlone)
}

@MainActor @Test func withARemoteHostInUseARolesWatchingBehaviorAndIdentityWriteGoesToThisMacAndToNothingElse() async throws {
    let rig = try Rig(thisMacAnswers: true)
    defer { rig.stop() }
    #expect(rig.remoteIsInUse)
    // the sender every Roles, Watching, Behavior and Engine page change goes through (`EngineConfigSender.app`)
    let sender = rig.connections.thisMacConfigSender()
    for change in [EngineConfigChange.role(.author, [.model("m")]), .watchedRepos(["acme/web"]), .behavior(EngineConfig()), .orchestratorProfile("author-bot")] {
        #expect(try await sender.send(change).outcome == .nobody, Comment(rawValue: change.command))
    }
    #expect(try #require(rig.thisMac).commands == ["editRole", "setWatchedRepos", "editBehavior", "setOrchestratorProfile"])
    #expect(rig.remoteWasLeftAlone)
}

@MainActor @Test func withARemoteHostInUseTheSessionsAgesAreWrittenToThisMacAndToNothingElse() async throws {
    let rig = try Rig(thisMacAnswers: true)
    defer { rig.stop() }
    #expect(rig.remoteIsInUse)
    let saved = try await rig.thisMacClient.launching(config: nil).editSessionsSettings(.ages(SessionAges(archive: .days(3), delete: .never)))
    #expect(saved.saved["archiveAfterDays"] == 7)
    #expect(try #require(rig.thisMac).commands == ["editSessionsSettings"])
    #expect(rig.remoteWasLeftAlone)
}

@MainActor @Test func withARemoteHostInUseTheHealthPageReadsThisMacsHealth() async throws {
    let rig = try Rig(thisMacAnswers: true)
    defer { rig.stop() }
    #expect(rig.remoteIsInUse)
    let health = HealthStore(host: rig.thisMacClient, log: { _ in })
    await health.check(.refresh)
    #expect(health.latest?.git == .ready && health.latest?.gh == .signedOut)
    #expect(try #require(rig.thisMac).commands == ["health"])
    #expect(rig.remoteWasLeftAlone)
}

@MainActor @Test func withThisMacNotAnsweringAWriteIsRefusedInWordsAndNothingIsSentToTheRemoteHost() async throws {
    let rig = try Rig(thisMacAnswers: false)
    defer { rig.stop() }
    #expect(rig.remoteIsInUse)

    let store = providersStore(rig.thisMacClient.launching(config: nil), folder: rig.folder)
    await store.add(harness: "claude")
    #expect(store.addProblem?.isEmpty == false, "the page says why")

    // a sender with no `carrier` to run: Roles, Watching, Behavior and the Engine page's identity
    let sender = rig.connections.thisMacConfigSender()
    for change in [EngineConfigChange.role(.author, [.model("m")]), .watchedRepos(["acme/web"]), .behavior(EngineConfig()), .orchestratorProfile(nil)] {
        await #expect(throws: ControlError.remote(.configNotRun), Comment(rawValue: change.command)) { _ = try await sender.send(change) }
    }
    await #expect(throws: ControlError.remote(.hostLacks("editSessionsSettings"))) { _ = try await rig.thisMacClient.launching(config: nil).editSessionsSettings(.ages(SessionAges())) }

    let health = HealthStore(host: rig.thisMacClient, log: { _ in })
    await health.check(.refresh)
    #expect(health.latest == nil)
    #expect(rig.remoteWasLeftAlone)
}

@MainActor @Test func withThisMacNotAnsweringTheAppsOwnLauncherRunsCarrierConfigOnThisMacNeverForTheRemoteHost() async throws {
    let rig = try Rig(thisMacAnswers: false)
    defer { rig.stop() }
    let runner = FakeRunner()
    let launcher = CarrierConfigLauncher(runner: runner) { ProcessCommand(program: "/usr/local/bin/carrier", arguments: ["config"], environment: ["CARRIER_HOME": rig.folder], limit: 30) }
    _ = try await rig.connections.thisMacConfigSender(launcher: launcher).send(.watchedRepos(["acme/web"]))
    _ = try await rig.thisMacClient.launching(config: launcher).editSessionsSettings(.ages(SessionAges()))
    #expect(runner.ran.count == 2 && runner.ran.allSatisfy { $0.environment["CARRIER_HOME"] == rig.folder })
    #expect(rig.remoteWasLeftAlone)
}

@MainActor @Test func theClientOfThisMacKeepsThisMacsAddressWhenAnotherHostIsChosenAndChosenAgain() throws {
    let rig = try Rig(thisMacAnswers: false)
    defer { rig.stop() }
    let places = CarrierPlaces(folder: rig.folder)
    #expect(rig.thisMacClient.launching(config: nil).address() == .unix(path: places.sessionsSocket))
    rig.registry.select(.thisMac)
    #expect(rig.connections.inUse.isLocal)
    rig.registry.select(.remote(rig.record))
    #expect(rig.connections.inUse.isLocal == false)
    #expect(rig.connections.thisMacConfigSender().hostAddress() == .unix(path: places.sessionsSocket))
}

/// The check the tests above rest on: a write through the server in use's client does reach the remote host and is counted, so "left alone" is not true of everything.
@MainActor @Test func aWriteThroughTheServerInUsesClientReachesTheRemoteHostAndTheRigSeesIt() async throws {
    let rig = try Rig(thisMacAnswers: true)
    defer { rig.stop() }
    #expect(rig.remoteIsInUse && rig.remoteWasLeftAlone)
    // the test host answers a request it knows nothing about with an empty reply, which does not decode: the request is what counts
    _ = try? await rig.connections.inUse.client.editSessionsSettings(.ages(SessionAges()))
    #expect(rig.remote.asks("editSessionsSettings") == 1 && rig.remoteWasLeftAlone == false)
    #expect(try #require(rig.thisMac).commands.isEmpty)
}
