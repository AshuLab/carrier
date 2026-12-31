import Foundation
import Testing

@testable import CarrierCore

// `checkServer` reads a server's `GET /info` and tells apart a server that answered, one that asks for a token, one that does not answer and one on a protocol the app does not speak (story 4 of the iPhone app),
// against the iPhone's fixture hosts (`FixtureGate` plays the gateway) and against servers that say something else.

private let phoneFixtures = testPaths().root.appendingPathComponent("ios/Carrier/Fixtures").path

private func url(_ text: String) -> URL { URL(string: text)! }

/// The phone's fixture hosts on loopback, their addresses by name; stopped by `stop`.
final class PhoneFixtureHosts {
    let hosts: FixtureHosts
    let urls: [String: URL]
    private let scratch = NSTemporaryDirectory() + "carrier-server-info-\(UUID().uuidString)"

    init() throws {
        let registry = ServerRegistry(file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
        hosts = try FixtureHosts(plan: FixtureHosts.Plan(fixtures: phoneFixtures), registry: registry, down: false, reading: false)
        urls = Dictionary(uniqueKeysWithValues: registry.choices.compactMap { choice in
            if case .remote(let record) = choice { (record.name, record.url) } else { nil }
        })
    }

    func stop() {
        hosts.stop()
        try? FileManager.default.removeItem(atPath: scratch)
    }
}

@Test func aServerThatAnswersInfoIsAnsweredWithItsIdAndVersion() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let check = await checkServer(try #require(rig.urls["Mac Studio"]), token: "")
    #expect(check == .answered(ServerInfo(protocolVersion: 3, serverId: "5e1f0000-0000-4000-8000-0000000000a1", version: "fixture")))
}

@Test func aServerThatWantsATokenIsToldAsSuchAndAcceptsTheRightOne() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let base = try #require(rig.urls["Home server"])
    #expect(await checkServer(base, token: "") == .needsToken)
    #expect(await checkServer(base, token: "wrong") == .needsToken)
    #expect(await checkServer(base, token: FixtureHosts.token) == .answered(ServerInfo(protocolVersion: 3, serverId: "5e1f0000-0000-4000-8000-0000000000a4", version: "fixture")))
}

@Test func aServerWithNobodyListeningDoesNotAnswer() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    #expect(await checkServer(try #require(rig.urls["build-box"]), token: "", timeout: 2) == .noAnswer)
}

@Test(arguments: [(1, ProtocolMatch.carrierOlder), (4, .appOlder)])
func aServerOnAProtocolTheAppDoesNotSpeakShowsTheDifferentVersionState(protocolVersion: Int, expected: ProtocolMatch) async throws {
    let gate = try FixtureGate(behind: 1, token: nil, protocolVersion: protocolVersion, serverId: "other", version: "9.9.9")
    defer { gate.stop() }
    let check = await checkServer(url("ws://127.0.0.1:\(gate.port)"), token: "")
    #expect(check == .differentVersion(expected, ServerInfo(protocolVersion: protocolVersion, serverId: "other", version: "9.9.9")))
}

@Test func theFixtureServerOnAnOlderProtocolShowsTheDifferentVersionState() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let old = try rig.hosts.serverOnProtocol(1, serverId: "old")
    #expect(await checkServer(old, token: "") == .differentVersion(.carrierOlder, ServerInfo(protocolVersion: 1, serverId: "old", version: "0.1.0")))
}

@Test func aServerOlderThanInfoAnswers404AndIsTakenAsOlder() async throws {
    let old = try RemoteHostServer(.status(404))
    defer { old.stop() }
    #expect(await checkServer(url(old.url), token: "") == .differentVersion(.carrierOlder, nil))
}

@Test func aServerThatBlockedThisDeviceIsToldAsSuchByItsInfoAndByItsSocket() async throws {
    let kept = try RemoteHostServer(.blocked)
    defer { kept.stop() }
    #expect(await checkServer(url(kept.url), token: "t", timeout: 2) == .blocked)
    let client = WebSocketTransport(url: url(kept.url).appendingPathComponent("sessions"), token: "t")
    defer { client.close() }
    var replies = client.messages.makeAsyncIterator()
    await #expect(throws: ControlError.remote(.serverBlocked)) { _ = try await replies.next() }
}

@Test func aServerWhoseTailscaleDidNotAnswerSaysSoAndNotThatItIsDown() async throws {
    let kept = try RemoteHostServer(.unanswered)
    defer { kept.stop() }
    #expect(await checkServer(url(kept.url), token: "", timeout: 2) == .noAnswer)
    let client = WebSocketTransport(url: url(kept.url).appendingPathComponent("sessions"), token: "")
    defer { client.close() }
    var replies = client.messages.makeAsyncIterator()
    await #expect(throws: ControlError.remote(.serverUnanswered)) { _ = try await replies.next() }
}

@Test(arguments: [403, 500, 503])
func aServerThatAnswersAnotherStatusIsUpAndSaysWhich(status: Int) async throws {
    let other = try RemoteHostServer(.status(status))
    defer { other.stop() }
    #expect(await checkServer(url(other.url), token: "", timeout: 2) == .unexpectedStatus(status))
}

// The range of protocols a client speaks.

@Test func aProtocolIsMatchedAgainstTheLowestAndHighestTheClientSpeaks() {
    #expect(protocolMatch(2, lowest: 2, highest: 4) == .match && protocolMatch(4, lowest: 2, highest: 4) == .match)
    #expect(protocolMatch(1, lowest: 2, highest: 4) == .carrierOlder && protocolMatch(5, lowest: 2, highest: 4) == .appOlder)
}

@Test func theMacSpeaksExactlyTheProtocolItShipsWith() {
    #expect(lowestSupportedProtocol <= supportedProtocol)
    #if os(macOS)
    #expect(lowestSupportedProtocol == supportedProtocol)
    #expect(protocolMatch(supportedProtocol - 1) == .carrierOlder && protocolMatch(supportedProtocol + 1) == .appOlder)
    #endif
    #expect(protocolMatch(supportedProtocol) == .match)
}
