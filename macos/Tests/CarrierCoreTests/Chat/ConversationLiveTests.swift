import Foundation
import Testing
@testable import CarrierCore

// An open conversation of a host that pushes: it subscribes its session, reads `events` when the host says the session changed (at once, whatever the cursor) and on a slow safety wait,
// and keeps its timer for a host that does not push.

@MainActor private func viewing(_ state: ViewingState = .focused) -> Viewing {
    let viewing = Viewing()
    viewing.update(appActive: state == .focused, windowShown: state != .hidden, asleep: false, lowPower: false, pace: PollPace())
    return viewing
}

private func client(_ host: LiveHost) -> SessionsClient {
    let link = SessionsLink(address: .unix(path: host.path), log: { _ in })
    return SessionsClient(address: { .unix(path: host.path) }, links: { _ in link })
}

@MainActor private func model(_ host: LiveHost, _ session: String, safety: TimeInterval = 60, viewing: Viewing, sleep: ((Duration) async throws -> Void)? = nil) -> ConversationModel {
    // one client: its link is the one reader of the host, as `HostConnections` keeps one
    let owner = client(host)
    return ConversationModel(hosts: { _ in owner }, key: SessionKey(thisMac: session), sleep: sleep, safety: { _ in safety }, log: { _ in }, viewing: viewing)
}

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<600 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

@MainActor @Test func aConversationSubscribesItsSessionAndReadsAtOnceWhenTheHostSaysItChangedEvenWithTheSameCursor() async throws {
    let host = LiveHost()
    defer { host.stop() }
    let session = UUID().uuidString.lowercased()
    let conversation = model(host, session, viewing: viewing())
    let running = Task { await conversation.run() }
    #expect(await until { conversation.loaded && host.subscribeSets.last?.ids == [session] })
    #expect(host.asks("events") == 1 && host.subscribeSets.last?.sessions == false)
    let began = ContinuousClock.now
    host.notify(session: session, cursor: 3)
    #expect(await until { conversation.cursor == 3 })
    #expect(began.duration(to: .now) < .seconds(1) && host.asks("events") == 2)
    // the streaming text and the state change with no new event: the cursor is the same and the read is made all the same
    host.notify(session: session, cursor: 3)
    #expect(await until { host.asks("events") == 3 })
    // idle: nothing is read on a timer, and nothing keeps the session awake but the subscription
    try await Task.sleep(for: .milliseconds(300))
    #expect(host.asks("events") == 3)
    running.cancel()
    await running.value
    #expect(await until { host.subscribeSets.last?.ids == [] })
}

@MainActor @Test func theSafetyReadOfAConversationRunsWhenNoNoticeComes() async throws {
    let host = LiveHost()
    defer { host.stop() }
    let session = UUID().uuidString.lowercased()
    let conversation = model(host, session, safety: 0.1, viewing: viewing())
    let running = Task { await conversation.run() }
    // the host has events and its notice was lost
    #expect(await until { conversation.loaded })
    host.setCursor(session, 4)
    #expect(await until { conversation.cursor == 4 && host.asks("events") >= 3 })
    running.cancel()
    await running.value
}

@MainActor @Test func aConversationNobodySeesDoesNotReadOnANoticeAndReadsWhenTheWindowShows() async throws {
    let host = LiveHost()
    defer { host.stop() }
    let session = UUID().uuidString.lowercased()
    let seen = viewing(.hidden)
    let conversation = model(host, session, viewing: seen)
    let running = Task { await conversation.run() }
    #expect(await until { conversation.loaded && host.subscribeSets.last?.ids == [session] })
    host.notify(session: session, cursor: 2)
    try await Task.sleep(for: .milliseconds(200))
    #expect(host.asks("events") == 1 && conversation.cursor == 0)
    seen.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: PollPace())
    #expect(await until { conversation.cursor == 2 })
    running.cancel()
    await running.value
}

@MainActor @Test func aConversationOfAHostWithoutTheCapabilityKeepsItsTimedLoopAndSubscribesToNothing() async throws {
    let host = LiveHost(capabilities: "\"agents\",\"list\",\"events\"")
    defer { host.stop() }
    let session = UUID().uuidString.lowercased()
    // the wait between two rounds is the model's own (here a short one): the rounds go on with no notice
    let conversation = model(host, session, viewing: viewing(), sleep: { _ in try await Task.sleep(for: .milliseconds(10)) })
    let running = Task { await conversation.run() }
    #expect(await until { host.asks("events") >= 5 })
    #expect(host.asks("subscribe") == 0)
    running.cancel()
    await running.value
}
