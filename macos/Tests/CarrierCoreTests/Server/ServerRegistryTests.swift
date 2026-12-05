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
    #expect(throws: ServerProblem.nameEmpty) { try registry.add(name: "  ", address: "100.64.0.1", token: "t") }
    #expect(throws: ServerProblem.urlInvalid) { try registry.add(name: "x", address: "", token: "t") }
    #expect(throws: ServerProblem.urlInsecure) { try registry.add(name: "x", address: "192.168.1.5", token: "t") }
    #expect(throws: ServerProblem.tokenEmpty) { try registry.add(name: "x", address: "100.64.0.1", token: " ") }
    #expect(registry.choices == [.thisMac])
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
