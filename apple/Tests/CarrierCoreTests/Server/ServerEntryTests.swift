import Foundation
import Testing

@testable import CarrierCore

// The server entry of the iPhone's onboarding (story 4): a typed address or a scanned link is looked at through `/info` and decides to add, update (the same server id, or the same address), ask for a token,
// say nobody answers, or say the version differs. Against the phone's fixture hosts (`PhoneFixtureHosts`: Mac Studio open, Home server asking for `fixture-token`, build-box nobody) and gates that say something else.

private func emptyRegistry(tokens: any TokenStore = MemoryTokenStore()) -> ServerRegistry {
    ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: tokens, thisMac: false)
}

private func records(_ registry: ServerRegistry) -> [ServerRecord] {
    registry.choices.compactMap { if case .remote(let record) = $0 { record } else { nil } }
}

private func link(_ url: URL, id: String, token: String? = nil) -> String { ServerCode(url: url.absoluteString, id: id, token: token).link }

private let studioId = "5e1f0000-0000-4000-8000-0000000000a1"
private let homeId = "5e1f0000-0000-4000-8000-0000000000a4"

@Test func aTypedAddressThatAnswersIsAddedWithItsIdAndTheHostForName() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let registry = emptyRegistry()
    let studio = try #require(rig.urls["Mac Studio"])
    guard case .added(let record) = await ServerEntry(registry: registry).enter("127.0.0.1:\(studio.port ?? 0)") else { Issue.record("not added"); return }
    #expect(record.serverId == studioId && record.name == "127.0.0.1" && record.url == studio && record.icon == .carrier)
    #expect(records(registry) == [record] && registry.hasToken(for: record) == false)
}

@Test func theNameAndTheIconThePersonGaveAreKept() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let registry = emptyRegistry()
    guard case .added(let record) = await ServerEntry(registry: registry).enter(try #require(rig.urls["Mac Studio"]).absoluteString, name: "studio", icon: .desktop) else { Issue.record("not added"); return }
    #expect(record.name == "studio" && record.icon == .desktop)
}

@Test func aScannedLinkAddsTheServerItNames() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let registry = emptyRegistry()
    let studio = try #require(rig.urls["Mac Studio"])
    let result = await ServerEntry(registry: registry).enter(link(studio, id: studioId))
    guard case .added(let record) = result else { Issue.record("not added: \(result)"); return }
    #expect(record.url == studio && record.serverId == studioId)
}

@Test func aServerThatWantsATokenAsksForItAndKeepsTheOneGivenInTheKeychain() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let registry = emptyRegistry()
    let entry = ServerEntry(registry: registry)
    let home = try #require(rig.urls["Home server"])
    #expect(await entry.enter(home.absoluteString) == .needsToken)
    #expect(await entry.enter(home.absoluteString, token: "wrong") == .needsToken)
    #expect(await entry.enter(link(home, id: homeId)) == .needsToken)
    #expect(records(registry).isEmpty)
    guard case .added(let record) = await entry.enter(home.absoluteString, token: FixtureHosts.token) else { Issue.record("not added"); return }
    #expect(registry.hasToken(for: record) && record.serverId == homeId)
}

@Test func aLinkThatCarriesTheTokenAddsTheServerAndATypedTokenWinsOverIt() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let home = try #require(rig.urls["Home server"])
    let withToken = emptyRegistry()
    guard case .added(let record) = await ServerEntry(registry: withToken).enter(link(home, id: homeId, token: FixtureHosts.token)) else { Issue.record("not added"); return }
    #expect(withToken.hasToken(for: record))
    // the typed token is the one used: a wrong one over a good link is refused
    #expect(await ServerEntry(registry: emptyRegistry()).enter(link(home, id: homeId, token: FixtureHosts.token), token: "wrong") == .needsToken)
}

@Test func aServerTheAppAlreadyHasIsAskedWithItsKeptTokenAndUpdatedNotAddedAgain() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let registry = emptyRegistry()
    let entry = ServerEntry(registry: registry)
    let home = try #require(rig.urls["Home server"])
    guard case .added(let first) = await entry.enter(home.absoluteString, token: FixtureHosts.token) else { Issue.record("not added"); return }
    // scanning its code again (with no token) does not ask: the kept one is sent
    guard case .updated(let second) = await entry.enter(link(home, id: homeId), name: "home") else { Issue.record("not updated"); return }
    #expect(second.id == first.id && second.name == "home" && registry.hasToken(for: second))
    #expect(records(registry).count == 1)
}

@Test func theSameServerAtAnotherAddressIsUpdatedWithTheNewAddressAndToken() async throws {
    let one = try FixtureGate(behind: 1, token: nil, serverId: "same-server")
    let other = try FixtureGate(behind: 1, token: "second-token", serverId: "same-server")
    defer { one.stop(); other.stop() }
    let registry = emptyRegistry()
    let entry = ServerEntry(registry: registry)
    guard case .added(let first) = await entry.enter("ws://127.0.0.1:\(one.port)", name: "lab", icon: .server) else { Issue.record("not added"); return }
    guard case .updated(let second) = await entry.enter(link(try #require(URL(string: "ws://127.0.0.1:\(other.port)")), id: "same-server"), token: "second-token") else { Issue.record("not updated"); return }
    #expect(second.id == first.id && second.url.port == Int(other.port) && second.serverId == "same-server")
    #expect(second.name == "lab" && second.icon == .server)
    #expect(registry.hasToken(for: second) && records(registry) == [second])
}

/// The id is what the server that answers says of itself: one that says another's id must not be handed the token kept for that one.
@Test func aTokenKeptForAnAddressDoesNotGoToAnotherThatSaysTheSameId() async throws {
    let mine = try FixtureGate(behind: 1, token: "my-token", serverId: "same-server")
    let other = try FixtureGate(behind: 1, token: nil, serverId: "same-server")
    defer { mine.stop(); other.stop() }
    let registry = emptyRegistry()
    let entry = ServerEntry(registry: registry)
    guard case .added(let first) = await entry.enter("ws://127.0.0.1:\(mine.port)", token: "my-token") else { Issue.record("not added"); return }
    #expect(registry.hasToken(for: first))
    guard case .updated(let second) = await entry.enter(link(try #require(URL(string: "ws://127.0.0.1:\(other.port)")), id: "same-server")) else { Issue.record("not updated"); return }
    #expect(second.url.port == Int(other.port) && registry.hasToken(for: second) == false)
}

@Test func aServerKeptBeforeItHadAnIdIsTheOneAtTheSameAddressAndGetsItsId() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let registry = emptyRegistry()
    let studio = try #require(rig.urls["Mac Studio"])
    let old = try registry.add(name: "old", address: studio.absoluteString, token: "", serverId: nil)
    guard case .updated(let record) = await ServerEntry(registry: registry).enter(studio.absoluteString) else { Issue.record("not updated"); return }
    #expect(record.id == old.id && record.serverId == studioId && records(registry).count == 1)
}

@Test func aServerWithNobodyListeningSaysNoAnswerAndIsNotKept() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let registry = emptyRegistry()
    let entry = ServerEntry(registry: registry, check: { await checkServer($0, token: $1, timeout: 2) })
    #expect(await entry.enter(try #require(rig.urls["build-box"]).absoluteString) == .noAnswer)
    #expect(records(registry).isEmpty)
}

@Test(arguments: [(1, ProtocolMatch.carrierOlder), (4, .appOlder)])
func aServerOnAnotherProtocolIsToldAsSuchAndIsNotKept(protocolVersion: Int, expected: ProtocolMatch) async throws {
    let gate = try FixtureGate(behind: 1, token: nil, protocolVersion: protocolVersion, serverId: "other", version: "9.9.9")
    defer { gate.stop() }
    let registry = emptyRegistry()
    let result = await ServerEntry(registry: registry).enter("ws://127.0.0.1:\(gate.port)")
    #expect(result == .differentVersion(expected, ServerInfo(protocolVersion: protocolVersion, serverId: "other", version: "9.9.9")))
    #expect(records(registry).isEmpty)
}

@Test func aServerThatIsUpButAnswersAnErrorIsNotToldAsNoAnswer() async throws {
    let broken = try RemoteHostServer(.status(503))
    defer { broken.stop() }
    let entry = ServerEntry(registry: emptyRegistry(), check: { await checkServer($0, token: $1, timeout: 2) })
    #expect(await entry.enter(broken.url) == .unexpectedStatus(503))
}

@Test(arguments: [("", ServerProblem.urlInvalid), ("carrier://other?url=ws://x&id=a", .urlInvalid), ("ws://example.com", .urlInsecure), ("ws://100.64.0.1/path", .urlInvalid)])
func anAddressTheAppDoesNotOpenIsRefusedBeforeAnythingIsAsked(text: String, problem: ServerProblem) async {
    let entry = ServerEntry(registry: emptyRegistry(), check: { _, _ in Issue.record("asked"); return .noAnswer })
    #expect(await entry.enter(text) == .invalid(problem))
}

private struct KeychainRefuses: TokenStore {
    struct Refused: Error {}
    func token(for id: UUID) -> String? { nil }
    func set(_ token: String, for id: UUID) throws { throw Refused() }
    func remove(_ id: UUID) {}
}

@Test func aTokenTheKeychainWillNotKeepLeavesTheServerNotAdded() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let registry = emptyRegistry(tokens: KeychainRefuses())
    let result = await ServerEntry(registry: registry).enter(try #require(rig.urls["Home server"]).absoluteString, token: FixtureHosts.token)
    #expect(result == .notKept && records(registry).isEmpty)
}

@Test func aTokenGivenToAKeptServerIsKeptOnlyWhenTheServerAcceptsItAndNothingIsAddedTwice() async throws {
    let rig = try PhoneFixtureHosts()
    defer { rig.stop() }
    let registry = emptyRegistry()
    let entry = ServerEntry(registry: registry)
    let home = try #require(rig.urls["Home server"])
    // the server was kept with a token that is no longer the right one (it was rotated)
    let kept = try registry.add(name: "home", address: home.absoluteString, token: "old", icon: .cloud, serverId: homeId)
    #expect(await entry.give(token: "wrong", to: kept) == .needsToken)
    #expect(await entry.give(token: "   ", to: kept) == .needsToken)
    guard case .updated(let record) = await entry.give(token: " \(FixtureHosts.token) ", to: kept) else { Issue.record("not updated"); return }
    #expect(record.id == kept.id && record.name == "home" && record.icon == .cloud && records(registry) == [record])
    guard case .remote(let choice)? = registry.choices.first, case .webSocket(_, let token) = registry.address(of: choice, for: .sessions) else { Issue.record("no address"); return }
    #expect(token == FixtureHosts.token)
    // a server nobody answers for keeps what it had
    let down = try registry.add(name: "box", address: "ws://127.0.0.1:1", token: "kept")
    #expect(await entry.give(token: "new", to: down) == .noAnswer)
    guard case .webSocket(_, let still) = registry.address(of: down, for: .sessions) else { Issue.record("no address"); return }
    #expect(still == "kept")
}
