import Foundation
import Testing
@testable import CarrierCore

// Who may use a linked host, and what removing it takes back (docs/adr/server/0120), against hosts on loopback.

private let miniId = "0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d"
private let holds = #"[{"serverId":"\#(miniId)","name":"Mac mini","address":"ws://127.0.0.1:1","hasToken":false}]"#

/// A linked "Mac mini" that does not answer, "Studio" which may use it, "Lab" which may not and "Old box", which takes no allowed hosts.
@MainActor private struct Linked {
    let studio: RemoteHostServer
    let lab: RemoteHostServer
    let old: RemoteHostServer
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
    let connections: HostConnections
    let mini: ServerRecord

    init() throws {
        studio = try RemoteHostServer(.serving(version: "9.9.9"))
        studio.setAllowed(holds)
        lab = try RemoteHostServer(.serving(version: "9.9.9"))
        lab.setAllowed()
        old = try RemoteHostServer(.serving(version: "9.9.9"))
        for (name, url) in [("Studio", studio.url), ("Lab", lab.url), ("Old box", old.url)] { try registry.add(name: name, address: url, token: "") }
        mini = try registry.add(name: "Mac mini", address: "ws://127.0.0.1:1", token: "", serverId: miniId)
        connections = HostConnections(registry: registry, links: { SessionsLink(address: $0, pace: { 1 }, looking: { true }, safety: { _ in 20 }, log: { _ in }) })
    }

    func stop() { [studio, lab, old].forEach { $0.stop() } }
}

@MainActor @Test(.timeLimit(.minutes(1))) func theServersThatMayUseAHostAreListedAndTheOnesThatDoNotAnswerAreNamed() async throws {
    let linked = try Linked()
    defer { linked.stop() }
    var users = await linked.connections.users(of: miniId)
    #expect(users.allowed.map(\.name) == ["Studio"] && users.unasked.isEmpty)

    linked.lab.stop()
    users = await linked.connections.users(of: miniId)
    #expect(users.allowed.map(\.name) == ["Studio"] && users.unasked.map(\.name) == ["Lab"])
    #expect(users.unaskedWords(bundle: english.bundle, locale: english.locale) == "Could not ask Lab.")
    #expect(users.unaskedWords(bundle: spanish.bundle, locale: spanish.locale) == "No se pudo preguntar a Lab.")
}

@MainActor @Test(.timeLimit(.minutes(1))) func aPermissionIsTakenOffOneServerAndAServerThatDoesNotAnswerKeepsIt() async throws {
    let linked = try Linked()
    defer { linked.stop() }
    let studio = try #require(await linked.connections.users(of: miniId).allowed.first)
    #expect(await linked.connections.disallow(studio, using: miniId))
    #expect(linked.studio.allowedIds.isEmpty)

    linked.studio.stop()
    #expect(await linked.connections.disallow(studio, using: miniId) == false)
}

@MainActor @Test(.timeLimit(.minutes(1))) func removingAHostTakesItsPermissionsBackAndNamesWhoKeepsThem() async throws {
    let linked = try Linked()
    defer { linked.stop() }
    linked.lab.stop()
    let cleaning = linked.connections.remove(linked.mini)
    // gone before any server answered
    #expect(linked.registry.choices.count == 3)
    await cleaning.value
    #expect(linked.studio.allowedIds.isEmpty)
    #expect(linked.connections.keptPermissions == KeptPermissions(host: "Mac mini", servers: ["Lab"]))
}

@MainActor @Test(.timeLimit(.minutes(1))) func aServerThatNeverTookAllowedHostsIsNotNamedWhenItStopsAnswering() async throws {
    let linked = try Linked()
    defer { linked.stop() }
    linked.connections.start()
    defer { linked.connections.stop() }
    let old = try #require(linked.connections.connections.first { $0.name == "Old box" })
    while old.offers == nil { try await Task.sleep(for: .milliseconds(5)) }
    linked.old.stop()
    await linked.connections.remove(linked.mini).value
    #expect(linked.connections.keptPermissions == nil)
}

@MainActor @Test(.timeLimit(.minutes(1))) func aHostThatIsStillLinkedUnderAnotherNameKeepsItsPermissions() async throws {
    let linked = try Linked()
    defer { linked.stop() }
    try linked.registry.add(name: "Mac mini by SSH", address: "ws://127.0.0.1:2", token: "", serverId: miniId)
    await linked.connections.remove(linked.mini).value
    #expect(linked.studio.allowedIds == [miniId])
}

@MainActor @Test(.timeLimit(.minutes(1))) func theIdAHostSaysIsKeptWithItsRecord() async throws {
    let linked = try Linked()
    defer { linked.stop() }
    linked.studio.set(serverId: "5e1f0000-0000-4000-8000-000000000009")
    linked.connections.start()
    defer { linked.connections.stop() }
    func kept() -> String? {
        linked.registry.choices.compactMap { if case .remote(let record) = $0, record.name == "Studio" { record.serverId } else { nil } }.first
    }
    while kept() == nil { try await Task.sleep(for: .milliseconds(5)) }
    #expect(kept() == "5e1f0000-0000-4000-8000-000000000009")
}

@Test func theNamesOfWhoKeptAPermissionReadInBothLanguages() {
    let one = KeptPermissions(host: "Mac mini", servers: ["Lab"]), two = KeptPermissions(host: "Mac mini", servers: ["Lab", "Studio"])
    #expect(one.title(bundle: english.bundle, locale: english.locale) == "Mac mini was removed")
    #expect(one.words(bundle: english.bundle, locale: english.locale) == "Lab did not answer, so any permission to use Mac mini stays on it.")
    #expect(two.words(bundle: english.bundle, locale: english.locale) == "Lab and Studio did not answer, so any permission to use Mac mini stays on them.")
    #expect(one.words(bundle: spanish.bundle, locale: spanish.locale) == "Lab no respondió, así que conserva cualquier permiso para usar Mac mini.")
    #expect(two.words(bundle: spanish.bundle, locale: spanish.locale) == "Lab y Studio no respondieron, así que conservan cualquier permiso para usar Mac mini.")
}

@MainActor @Test(.timeLimit(.minutes(1))) func twoHostsRemovedOneAfterTheOtherAreBothTold() async throws {
    let linked = try Linked()
    defer { linked.stop() }
    let other = try linked.registry.add(name: "Old Mini", address: "ws://127.0.0.1:2", token: "", serverId: "1b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d")
    // the connections follow the registry on their own
    while linked.connections.connection(for: other.id.uuidString) == nil { try await Task.sleep(for: .milliseconds(5)) }
    linked.lab.stop()
    await linked.connections.remove(linked.mini).value
    await linked.connections.remove(other).value
    let first = try #require(linked.connections.keptPermissions)
    #expect(first.host == "Mac mini" && first.servers.contains("Lab"))
    await linked.connections.toldKeptPermissions().value
    #expect(linked.connections.keptPermissions?.host == "Old Mini")
    await linked.connections.toldKeptPermissions().value
    #expect(linked.connections.keptPermissions == nil)
}
