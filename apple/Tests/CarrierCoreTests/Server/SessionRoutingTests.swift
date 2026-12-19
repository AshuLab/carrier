import Foundation
import Testing
@testable import CarrierCore

// What a session is sent to is the host that owns it, found by its key (docs/adr/server/0077): two live hosts that hold a session with the same id, and a call for
// `SessionKey(host: A, id: x)` reaches A and never B, whatever server is "in use".

/// The id both hosts give their session: a UUID, as it is the only form that goes on the wire.
private let shared = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<6000 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

private final class Readers: @unchecked Sendable {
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

/// Two live remote hosts that each list a session with the same id, as the app connects to them.
@MainActor private final class Pair {
    let one: RemoteHostServer
    let two: RemoteHostServer
    let registry: ServerRegistry
    let hosts: HostConnections
    let first: ServerRecord
    let second: ServerRecord
    private let scratch = NSTemporaryDirectory() + "carrier-routing-\(UUID().uuidString)"

    init() throws {
        one = try RemoteHostServer(.serving(version: "0.27.0"), sessions: [shared])
        two = try RemoteHostServer(.serving(version: "0.27.0"), sessions: [shared])
        registry = ServerRegistry(
            file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(),
            places: { CarrierPlaces(folder: "/tmp/cc-routing") })
        let readers = Readers()
        hosts = HostConnections(registry: registry, links: { readers.link(for: $0) })
        first = try registry.add(name: "One", address: one.url, token: "")
        second = try registry.add(name: "Two", address: two.url, token: "")
        hosts.start()
    }

    var a: SessionKey { SessionKey(host: first.id.uuidString, id: shared) }
    var b: SessionKey { SessionKey(host: second.id.uuidString, id: shared) }

    /// What the app gives its models: the client of the host that owns the key.
    var resolver: SessionHosts { { [hosts] in hosts.client(for: $0) } }

    func stop() {
        hosts.stop()
        one.stop()
        two.stop()
        try? FileManager.default.removeItem(atPath: scratch)
    }

    nonisolated deinit { try? FileManager.default.removeItem(atPath: scratch) }
}

@MainActor private func actions(_ pair: Pair, told: Told? = nil) -> SessionActions {
    let actions = SessionActions(hosts: pair.resolver, log: { _ in })
    if let told { actions.changed = { told.keys.append($0) } }
    return actions
}

@MainActor private final class Told { var keys: [SessionKey] = [] }

// Actions

@MainActor @Test func anActionOnASessionReachesItsHostAndNeverTheOtherThatHoldsTheSameId() async throws {
    let pair = try Pair()
    defer { pair.stop() }
    let told = Told()
    let actions = actions(pair, told: told)
    #expect(await actions.archive(pair.a) == nil)
    #expect(pair.one.ids(of: "archive") == [shared] && pair.two.ids(of: "archive").isEmpty)
    #expect(await actions.restore(pair.b) == nil)
    #expect(pair.two.ids(of: "archive") == [shared] && pair.one.ids(of: "archive") == [shared], "one archive each, each from its own session")
    #expect(await actions.stop(pair.b) == nil)
    #expect(await actions.sleep(pair.a) == nil)
    #expect(await actions.rename(pair.b, "Name") == nil)
    #expect(pair.one.ids(of: "interrupt").isEmpty && pair.two.ids(of: "interrupt") == [shared])
    #expect(pair.one.ids(of: "close") == [shared] && pair.two.ids(of: "close").isEmpty)
    #expect(pair.one.ids(of: "rename").isEmpty && pair.two.ids(of: "rename") == [shared])
    #expect(await actions.delete(pair.a) == nil)
    #expect(pair.one.ids(of: "delete") == [shared] && pair.two.ids(of: "delete").isEmpty)
    // the refresh after each success goes to the host the call went to: the key says which
    #expect(told.keys == [pair.a, pair.b, pair.b, pair.a, pair.b, pair.a])
}

@MainActor @Test func anActionOnASessionOfAHostThatWasRemovedIsRefusedInWordsAndSentNowhereElse() async throws {
    let pair = try Pair()
    defer { pair.stop() }
    pair.registry.remove(pair.first)
    #expect(pair.hosts.client(for: pair.a) == nil)
    let told = Told()
    let actions = actions(pair, told: told)
    let words = Refusal.sessionHostGone.shown()
    #expect(await actions.archive(pair.a) == words)
    #expect(await actions.restore(pair.a) == words)
    #expect(await actions.stop(pair.a) == words)
    #expect(await actions.sleep(pair.a) == words)
    #expect(await actions.rename(pair.a, "t") == words)
    #expect(await actions.delete(pair.a) == words)
    #expect(await actions.regenerateTitle(pair.a) == words)
    #expect(await actions.regeneratedTitle(pair.a).refusal == words)
    let question = await actions.confirmClear([SessionRow(id: pair.a.id, host: pair.a.host, title: "t", workspace: "w", agent: "claude", state: .idle, updatedAt: Date())])
    #expect(question == .refused(words))
    let cleared = await actions.clear([pair.a], bundle: english.bundle, locale: english.locale)
    #expect(cleared?.hasSuffix(words) == true)
    #expect(pair.one.requests.isEmpty && pair.two.requests.isEmpty, "not to the server in use either")
    #expect(told.keys.isEmpty, "no refresh of a host the action did not go to")
    // the other host's session is still reachable
    #expect(await actions.archive(pair.b) == nil)
    #expect(pair.two.ids(of: "archive") == [shared] && told.keys == [pair.b])
}

// Conversations

@MainActor private func conversation(_ pair: Pair, _ key: SessionKey) -> ConversationModel {
    ConversationModel(hosts: pair.resolver, key: key, sleep: { _ in throw CancellationError() }, log: { _ in })
}

@MainActor @Test func aConversationWhoseHostWasRemovedSeesAHostThatDoesNotAnswerAndAsksNoOtherHost() async throws {
    let pair = try Pair()
    defer { pair.stop() }
    pair.registry.remove(pair.first)
    let model = conversation(pair, pair.a)
    await model.poll()
    #expect(model.loaded == false && model.failure == Refusal.hostNotAnswering.shown())
    model.draft = "hello"
    await model.submit()
    await model.stop()
    #expect(model.refusal == .hostNotAnswering)
    #expect(pair.one.requests.isEmpty && pair.two.requests.isEmpty)
}

