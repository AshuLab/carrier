import Foundation
import Testing
@testable import CarrierCore

private func scratchFile() -> StateFile<ServersState> {
    let folder = NSTemporaryDirectory() + "carrier-servers-\(UUID().uuidString)"
    return StateFile(fileURL: URL(fileURLWithPath: folder + "/servers.json"), label: "servers")
}

private func registry(file: StateFile<ServersState>? = nil, tokens: MemoryTokenStore = MemoryTokenStore()) -> ServerRegistry {
    ServerRegistry(file: file ?? scratchFile(), tokens: tokens, places: { CarrierPlaces(folder: "/tmp/cc-home") })
}

@Test(arguments: [
    ("100.101.102.103", "ws://100.101.102.103:47770"),
    ("100.101.102.103:9000", "ws://100.101.102.103:9000"),
    ("Mac-Casa.tail1234.ts.net", "ws://mac-casa.tail1234.ts.net:47770"),
    ("ws://127.0.0.1:47770/", "ws://127.0.0.1:47770"),
    ("localhost", "ws://localhost:47770"),
    ("wss://server.example.com", "wss://server.example.com"),
    ("wss://server.example.com:8443", "wss://server.example.com:8443"),
    ("  [fd7a:115c:a1e0::1]:47770 ", "ws://[fd7a:115c:a1e0::1]:47770"),
])
func anAddressTheNetworkEncryptsOrWssIsAccepted(typed: String, expected: String) {
    #expect(serverURL(typed) == .success(URL(string: expected)!))
}

@Test(arguments: [
    "192.168.1.20", "ws://example.com", "10.0.0.5:47770", "100.63.255.255", "100.128.0.1", "8.8.8.8", "ws://evil.ts.net.example.com",
])
func aPlainAddressOutsideTheEncryptedNetworksIsRefused(typed: String) {
    #expect(serverURL(typed) == .failure(.urlInsecure))
}

@Test(arguments: ["", "   ", "http://host", "ws://", "ws://user:pass@100.64.0.1", "ws://100.64.0.1/chat", "ws://100.64.0.1?x=1", "ws://100.64.0.1#a", "ftp://100.64.0.1"])
func anAddressThatIsNotAServerIsInvalid(typed: String) {
    #expect(serverURL(typed) == .failure(.urlInvalid))
}

@Test func withNoServerAddedTheAppTalksToThisMacOverItsSockets() {
    let registry = registry()
    #expect(registry.choices == [.thisMac])
    #expect(registry.active == .thisMac && registry.activeIsLocal)
    #expect(registry.address(for: .sessions) == .unix(path: "/tmp/cc-home/sessions/state/sessions.sock"))
    #expect(registry.address(for: .engine) == .unix(path: "/tmp/cc-home/engine/state/control.sock"))
}

@Test func aServerAddedAndChosenIsReachedByItsWebSocketWithItsToken() throws {
    let tokens = MemoryTokenStore()
    let registry = registry(tokens: tokens)
    let record = try registry.add(name: " Casa ", address: "100.101.102.103", token: " abc123 \n")
    #expect(record.name == "Casa" && record.url.absoluteString == "ws://100.101.102.103:47770")
    #expect(tokens.token(for: record.id) == "abc123")
    // added, not chosen: still this Mac
    #expect(registry.active == .thisMac && registry.choices == [.thisMac, .remote(record)])
    registry.select(.remote(record))
    #expect(registry.active == .remote(record) && registry.activeIsLocal == false)
    #expect(registry.address(for: .sessions) == .webSocket(url: URL(string: "ws://100.101.102.103:47770/sessions")!, token: "abc123"))
    #expect(registry.address(for: .engine) == .webSocket(url: URL(string: "ws://100.101.102.103:47770/engine")!, token: "abc123"))
    registry.select(.thisMac)
    #expect(registry.activeIsLocal)
}

@Test func nothingIsKeptForWhatCannotBeAdded() {
    let tokens = MemoryTokenStore()
    let registry = registry(tokens: tokens)
    #expect(throws: ServerProblem.nameTooLong) { try registry.add(name: String(repeating: "x", count: 101), address: "100.64.0.1", token: "t") }
    #expect(throws: ServerProblem.urlInvalid) { try registry.add(name: "x", address: "", token: "t") }
    #expect(throws: ServerProblem.urlInsecure) { try registry.add(name: "x", address: "192.168.1.5", token: "t") }
    #expect(registry.choices == [.thisMac])
}

@Test func aServerIsAddedWithNoTokenAndNothingIsKeptForIt() throws {
    let tokens = MemoryTokenStore()
    let registry = registry(tokens: tokens)
    let record = try registry.add(name: "Studio", address: "100.64.0.1", token: "  ")
    #expect(registry.choices == [.thisMac, .remote(record)])
    #expect(tokens.token(for: record.id) == nil)
    guard case .webSocket(_, let token) = registry.address(of: record, for: .sessions) else { Issue.record("not a WebSocket"); return }
    #expect(token.isEmpty)
}

@Test func theServersAndTheActiveOneSurviveARestartButTheTokenIsNotInTheFile() throws {
    let file = scratchFile()
    let tokens = MemoryTokenStore()
    let first = registry(file: file, tokens: tokens)
    let record = try first.add(name: "Casa", address: "100.64.0.9", token: "s3cret")
    first.select(.remote(record))

    let second = registry(file: file, tokens: tokens)
    #expect(second.active == .remote(record))
    let text = try String(contentsOf: #require(file.fileURL), encoding: .utf8)
    #expect(text.contains("Casa") && text.contains("s3cret") == false)
}

@Test func aServerRemovedTakesItsTokenAndTheAppBackToThisMac() throws {
    let tokens = MemoryTokenStore()
    let registry = registry(tokens: tokens)
    let record = try registry.add(name: "Casa", address: "100.64.0.9", token: "t")
    registry.select(.remote(record))
    registry.remove(record)
    #expect(registry.active == .thisMac && registry.choices == [.thisMac])
    #expect(tokens.token(for: record.id) == nil)
}

@Test func choosingAServerThatWasNeverAddedIsIgnored() {
    let registry = registry()
    registry.select(.remote(ServerRecord(name: "ghost", url: URL(string: "ws://100.64.0.1:47770")!)))
    #expect(registry.active == .thisMac)
}

@Test func aServerWithNoNameIsCalledByItsHostAndTakesTheIconItWasGiven() throws {
    let registry = registry()
    let plain = try registry.add(name: "  ", address: "Mac-Casa.tail1234.ts.net", token: "t")
    #expect(plain.name == "mac-casa.tail1234.ts.net" && plain.icon == .carrier)
    let iconed = try registry.add(name: "Nube", address: "100.64.0.2", token: "t", icon: .cloud)
    #expect(iconed.name == "Nube" && iconed.icon == .cloud)
}

@Test func theIconOfAServerAddedChangesAndSurvivesARestart() throws {
    let file = scratchFile()
    let tokens = MemoryTokenStore()
    let first = registry(file: file, tokens: tokens)
    let record = try first.add(name: "Casa", address: "100.64.0.9", token: "t")
    first.setIcon(.home, for: record)
    // a server that was never added is ignored
    first.setIcon(.cloud, for: ServerRecord(name: "ghost", url: URL(string: "ws://100.64.0.1:47770")!))
    #expect(first.choices == [.thisMac, .remote(ServerRecord(id: record.id, name: "Casa", url: record.url, icon: .home))])
    let second = registry(file: file, tokens: tokens)
    guard case .remote(let kept) = second.choices.last else { Issue.record("the server was not kept"); return }
    #expect(kept.icon == .home)
}

@Test func aServerKeptBeforeIconsExistedReadsAsTheCarrierMark() throws {
    let json = #"{"id":"6F1E4B3A-0C55-4B0E-9E3F-2D8E5B9A1C77","name":"Casa","url":"ws://100.64.0.9:47770"}"#
    let record = try JSONDecoder().decode(ServerRecord.self, from: Data(json.utf8))
    #expect(record.icon == .carrier && record.name == "Casa")
}

@Test func aServerWithAnIconThisVersionDoesNotKnowKeepsItsNameAndReadsAsTheCarrierMark() throws {
    let json = #"{"id":"6F1E4B3A-0C55-4B0E-9E3F-2D8E5B9A1C77","name":"Casa","url":"ws://100.64.0.9:47770","icon":"rocketship"}"#
    let record = try JSONDecoder().decode(ServerRecord.self, from: Data(json.utf8))
    #expect(record.icon == .carrier && record.name == "Casa")
    let known = try JSONDecoder().decode(ServerRecord.self, from: Data(json.replacingOccurrences(of: "rocketship", with: "robot").utf8))
    #expect(known.icon == .robot)
}
