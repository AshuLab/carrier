import Foundation
import Testing
@testable import CarrierCore

@Suite final class ServerRegistryTests {
private let scratchRoot = URL(fileURLWithPath: NSTemporaryDirectory() + "carrier-servers-\(UUID().uuidString)")

deinit { try? FileManager.default.removeItem(at: scratchRoot) }

private func scratchFile() -> StateFile<ServersState> {
    let folder = scratchRoot.appendingPathComponent(UUID().uuidString)
    return StateFile(fileURL: folder.appendingPathComponent("servers.json"), label: "servers")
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

@Test func withNoServerAddedTheAppTalksToThisMacOverItsSockets() {
    let registry = registry()
    #expect(registry.choices == [.thisMac])
    #expect(registry.address(of: .thisMac, for: .sessions) == .unix(path: "/tmp/cc-home/sessions/state/sessions.sock"))
    #expect(registry.address(of: .thisMac, for: .engine) == .unix(path: "/tmp/cc-home/engine/state/control.sock"))
}

@Test func aServerAddedIsReachedByItsWebSocketWithItsTokenAndThisMacKeepsItsSockets() throws {
    let tokens = MemoryTokenStore()
    let registry = registry(tokens: tokens)
    let record = try registry.add(name: " Casa ", address: "100.101.102.103", token: " abc123 \n")
    #expect(record.name == "Casa" && record.url.absoluteString == "ws://100.101.102.103:47770")
    #expect(tokens.token(for: record.id) == "abc123")
    #expect(registry.choices == [.thisMac, .remote(record)])
    #expect(registry.address(of: .remote(record), for: .sessions) == .webSocket(url: URL(string: "ws://100.101.102.103:47770/sessions")!, token: "abc123"))
    #expect(registry.address(of: .remote(record), for: .engine) == .webSocket(url: URL(string: "ws://100.101.102.103:47770/engine")!, token: "abc123"))
    // adding a server changes nothing of This Mac's
    #expect(registry.address(of: .thisMac, for: .sessions) == .unix(path: "/tmp/cc-home/sessions/state/sessions.sock"))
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

@Test func theServersSurviveARestartButTheTokenIsNotInTheFile() throws {
    let file = scratchFile()
    let tokens = MemoryTokenStore()
    let first = registry(file: file, tokens: tokens)
    let record = try first.add(name: "Casa", address: "100.64.0.9", token: "s3cret")

    let second = registry(file: file, tokens: tokens)
    #expect(second.choices == [.thisMac, .remote(record)])
    let text = try String(contentsOf: #require(file.fileURL), encoding: .utf8)
    #expect(text.contains("Casa") && text.contains("s3cret") == false)
}

@Test func aServerRemovedTakesItsToken() throws {
    let tokens = MemoryTokenStore()
    let registry = registry(tokens: tokens)
    let record = try registry.add(name: "Casa", address: "100.64.0.9", token: "t")
    registry.remove(record)
    #expect(registry.choices == [.thisMac])
    #expect(tokens.token(for: record.id) == nil)
}

/// A `servers.json` written before the server in use was deleted (docs/adr/server/0080) has an `active` key: it loads as if it were not there, and the next write drops it.
@Test func aServersFileThatStillHasTheActiveKeyLoadsAndTheKeyIsDroppedAtTheNextWrite() throws {
    let file = scratchFile()
    let url = try #require(file.fileURL)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let id = "6F1E4B3A-0C55-4B0E-9E3F-2D8E5B9A1C77"
    let old = #"{"schemaVersion":1,"active":"\#(id)","servers":[{"id":"\#(id)","name":"Casa","url":"ws://100.64.0.9:47770"}]}"#
    try Data(old.utf8).write(to: url)
    let tokens = MemoryTokenStore()
    let loaded = registry(file: file, tokens: tokens)
    #expect(loaded.choices.map(\.id) == ["this-mac", id])
    #expect(try String(contentsOf: url, encoding: .utf8).contains("active"))
    _ = try loaded.add(name: "Office", address: "100.64.0.10", token: "")
    let written = try String(contentsOf: url, encoding: .utf8)
    #expect(written.contains("active") == false && written.contains("Casa") && written.contains("Office"))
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

@Test func aServerWithAnIconThisVersionDoesNotKnowKeepsItsNameAndReadsAsTheCarrierMark() throws {
    let json = #"{"id":"6F1E4B3A-0C55-4B0E-9E3F-2D8E5B9A1C77","name":"Casa","url":"ws://100.64.0.9:47770","icon":"rocketship"}"#
    let record = try JSONDecoder().decode(ServerRecord.self, from: Data(json.utf8))
    #expect(record.icon == .carrier && record.name == "Casa")
    let known = try JSONDecoder().decode(ServerRecord.self, from: Data(json.replacingOccurrences(of: "rocketship", with: "robot").utf8))
    #expect(known.icon == .robot)
}

// The Servers view's list (story 5): rename, recolor, hide and remove, kept on the device with the token in the Keychain's store.

@Test func aServerIsRenamedAndAnEmptyNameIsItsHostAndTooLongOneChangesNothing() throws {
    let file = scratchFile()
    let tokens = MemoryTokenStore()
    let first = registry(file: file, tokens: tokens)
    let record = try first.add(name: "Casa", address: "studio.tail1234.ts.net", token: "t", icon: .home, color: .teal)
    try first.setName("  Estudio ", for: record)
    #expect(remote(first)?.name == "Estudio")
    #expect(throws: ServerProblem.nameTooLong) { try first.setName(String(repeating: "x", count: 101), for: record) }
    #expect(remote(first)?.name == "Estudio")
    try first.setName(" ", for: record)
    #expect(remote(first)?.name == "studio.tail1234.ts.net")
    try first.setName("Casa 2", for: record)
    // nothing else of the server moved, the token included, and a restart keeps it
    let second = registry(file: file, tokens: tokens)
    #expect(remote(second) == ServerRecord(id: record.id, name: "Casa 2", url: record.url, icon: .home, color: .teal))
    #expect(tokens.token(for: record.id) == "t")
    // a server that was never added is ignored
    try first.setName("ghost", for: ServerRecord(name: "ghost", url: URL(string: "ws://100.64.0.1:47770")!))
    #expect(first.choices.count == 2)
}

@Test func theColorOfAServerChangesGoesAndSurvivesARestart() throws {
    let file = scratchFile()
    let tokens = MemoryTokenStore()
    let first = registry(file: file, tokens: tokens)
    let record = try first.add(name: "Casa", address: "100.64.0.9", token: "")
    #expect(record.color == nil)
    first.setColor(.fuchsia, for: record)
    #expect(remote(registry(file: file, tokens: tokens))?.color == .fuchsia)
    first.setColor(nil, for: record)
    #expect(remote(registry(file: file, tokens: tokens))?.color == nil)
}

@Test func aServerHiddenFromSessionsStaysListedAndKeepsItsTokenAndSurvivesARestart() throws {
    let file = scratchFile()
    let tokens = MemoryTokenStore()
    let first = registry(file: file, tokens: tokens)
    let record = try first.add(name: "Casa", address: "100.64.0.9", token: "t")
    #expect(record.hidden == false)
    first.setHidden(true, for: record)
    let second = registry(file: file, tokens: tokens)
    #expect(remote(second)?.hidden == true && second.choices.count == 2)
    #expect(second.hasToken(for: record))
    second.setHidden(false, for: record)
    #expect(remote(second)?.hidden == false)
    // renaming or changing the icon does not show it again
    first.setHidden(true, for: record)
    try first.setName("Otra", for: record)
    first.setIcon(.cloud, for: record)
    #expect(remote(first)?.hidden == true)
}

@Test func aServersFileWithNoHiddenKeyReadsAsShown() throws {
    let json = #"{"id":"6F1E4B3A-0C55-4B0E-9E3F-2D8E5B9A1C77","name":"Casa","url":"ws://100.64.0.9:47770","color":"teal"}"#
    let record = try JSONDecoder().decode(ServerRecord.self, from: Data(json.utf8))
    #expect(record.hidden == false && record.color == .teal)
    let again = try JSONDecoder().decode(ServerRecord.self, from: JSONEncoder().encode(ServerRecord(name: "x", url: record.url, hidden: true)))
    #expect(again.hidden)
}

@Test func aServerRemovedFromTheListTakesItsTokenAndTheOthersKeepTheirs() throws {
    let file = scratchFile()
    let tokens = MemoryTokenStore()
    let first = registry(file: file, tokens: tokens)
    let casa = try first.add(name: "Casa", address: "100.64.0.9", token: "uno")
    let oficina = try first.add(name: "Oficina", address: "100.64.0.10", token: "dos")
    first.setHidden(true, for: casa)
    first.remove(casa)
    #expect(first.choices == [.thisMac, .remote(oficina)])
    #expect(first.hasToken(for: casa) == false && tokens.token(for: casa.id) == nil)
    #expect(first.hasToken(for: oficina) && tokens.token(for: oficina.id) == "dos")
    #expect(registry(file: file, tokens: tokens).choices == [.thisMac, .remote(oficina)])
}

@Test func theRegistryTellsItsObserversOfARenameAHideAndARemove() throws {
    let registry = registry()
    let record = try registry.add(name: "Casa", address: "100.64.0.9", token: "")
    let told = Told()
    let observation = registry.observe { told.bump() }
    try registry.setName("Estudio", for: record)
    registry.setHidden(true, for: record)
    registry.setColor(.red, for: record)
    registry.remove(record)
    #expect(told.count == 4)
    withExtendedLifetime(observation) {}
}

private final class Told: @unchecked Sendable {
    private let lock = NSLock()
    private var counted = 0
    var count: Int { lock.withLock { counted } }
    func bump() { lock.withLock { counted += 1 } }
}

private func remote(_ registry: ServerRegistry) -> ServerRecord? {
    guard case .remote(let record) = registry.choices.last else { return nil }
    return record
}
}
