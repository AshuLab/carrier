import Foundation
import Testing

@testable import CarrierCore

// What keeps the Settings stores up to date (ADR 0097): everything is read when the app opens, a notice for a revision the store does not hold reads the file again and one for the held revision reads nothing,
// and a host that does not push is asked again at a pace, so one that comes back is found.

private let hostID = "this-mac"

@MainActor private func follower(_ host: ServerReadsHost) -> (follower: ServerSettingsFollower, config: EngineConfigStore) {
    let config = EngineConfigStore()
    return (ServerSettingsFollower(hostID: hostID, host: host, config: config, forge: ForgeAgentsStore(), providers: ProvidersStore(host: host, log: { _ in })), config)
}

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<600 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

@MainActor @Test func readAllAsksTheFileTheRegistryAndTheAccountsOnceEach() async {
    let host = ServerReadsHost()
    host.engine = .success(engineRead("{}"))
    host.forge = .success(forgeRead())
    let (follower, config) = follower(host)
    await follower.readAll()
    #expect(host.asked("getEngineConfig") == 1 && host.asked("listForgeAgents") == 1 && host.asked("providers") == 1)
    #expect(config.rev(host: hostID) == "r1")
}

@MainActor @Test func aNoticeForARevisionTheStoreDoesNotHoldReadsTheFileAndOneForTheHeldRevisionReadsNothing() async {
    let host = ServerReadsHost()
    host.engine = .success(engineRead("{}", rev: "r1"))
    let (follower, config) = follower(host)
    await follower.readAll()
    await follower.read(rev: "r1")
    #expect(host.asked("getEngineConfig") == 1)
    host.engine = .success(engineRead(#"{"pollIntervalMinutes": 2}"#, rev: "r2"))
    await follower.read(rev: "r2")
    #expect(host.asked("getEngineConfig") == 2 && config.file(host: hostID)?.pollIntervalMinutes == 2 && config.rev(host: hostID) == "r2")
}

@MainActor @Test func aFailedReadHoldsNoRevisionSoAnyNoticeReadsAgain() async {
    let host = ServerReadsHost()
    let (follower, config) = follower(host)
    await follower.readAll()
    #expect(config.rev(host: hostID) == nil)
    host.engine = .success(engineRead("{}", rev: "r1"))
    await follower.read(rev: "r1")
    #expect(config.rev(host: hostID) == "r1")
}

@MainActor @Test func startReadsAtOnceAndThenOnTheHostsNotices() async {
    let host = ServerReadsHost()
    host.engine = .success(engineRead("{}", rev: "r1"))
    let (stream, notices) = AsyncStream.makeStream(of: String.self)
    host.configNotices = stream
    let (follower, config) = follower(host)
    follower.start(safety: .seconds(60), retry: .milliseconds(20))
    defer { follower.stop() }
    #expect(await until { config.rev(host: hostID) == "r1" })
    host.engine = .success(engineRead(#"{"logLevel": "debug"}"#, rev: "r2"))
    notices.yield("r2")
    #expect(await until { config.file(host: hostID)?.logLevel == "debug" })
    // the safety read is not what read it: the file was asked for twice, at the start and for the notice
    #expect(host.asked("getEngineConfig") == 2)
}

@MainActor @Test func aHostThatDoesNotPushIsAskedAgainAtAPaceAndFoundWhenItComesBack() async {
    let host = ServerReadsHost()
    let (follower, config) = follower(host)
    follower.start(safety: .seconds(60), retry: .milliseconds(10))
    defer { follower.stop() }
    #expect(await until { host.asked("getEngineConfig") >= 2 })
    #expect(config.file(host: hostID) == nil)
    host.engine = .success(engineRead(#"{"logLevel": "debug"}"#))
    #expect(await until { config.file(host: hostID)?.logLevel == "debug" })
}

@MainActor @Test func theSafetyReadReadsEverythingEvenWhenNoNoticeCame() async {
    let host = ServerReadsHost()
    host.engine = .success(engineRead("{}"))
    host.forge = .success(forgeRead())
    host.configNotices = AsyncStream { _ in }
    let (follower, _) = follower(host)
    follower.start(safety: .milliseconds(30), retry: .milliseconds(10))
    defer { follower.stop() }
    #expect(await until { host.asked("listForgeAgents") >= 3 })
}

@Test func theNoticeAndTheSubscribeReplyOfTheEngineConfigAreWhatTheServiceSays() throws {
    #expect(HostNotice(line: Data(#"{"event":"changed","topic":"engineConfig","rev":"9f3c1a07be42d815"}"#.utf8)) == .engineConfig(rev: "9f3c1a07be42d815"))
    // a notice with no revision says nothing the app can use
    #expect(HostNotice(line: Data(#"{"event":"changed","topic":"engineConfig"}"#.utf8)) == nil)
    let subscribed = try JSONDecoder().decode(SubscribeReply.self, from: Data(#"{"rev":3,"cursors":{},"engineConfigRev":"9f3c1a07be42d815"}"#.utf8))
    #expect(subscribed.engineConfigRev == "9f3c1a07be42d815")
}

@MainActor @Test func aNoticeThatJoinedAReadStartedBeforeTheWriteReadsOnceMore() async {
    let host = ServerReadsHost()
    host.engine = .success(engineRead("{}", rev: "r1"))
    host.delay = 40
    let (follower, config) = follower(host)
    // the read under way answers with the file as it was; the notice is about a newer one, which is what the host holds when it is read again
    async let first = config.refresh(host: hostID, client: host)
    try? await Task.sleep(for: .milliseconds(10))
    host.engine = .success(engineRead(#"{"logLevel": "debug"}"#, rev: "r2"))
    async let noticed: Void = follower.read(rev: "r2")
    _ = await (first, noticed)
    #expect(config.rev(host: hostID) == "r2" && config.file(host: hostID)?.logLevel == "debug")
}
