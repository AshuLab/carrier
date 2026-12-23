import Foundation
import Synchronization
import Testing
@testable import CarrierCore

// How the app reads a host that pushes: it is subscribed after each connect, waits for a notice instead of a pace, reads in full when one comes, and reads
// on a slow safety wait when none does.

/// The updates of a link's `sessions()` as they come, taken one at a time with a limit on the wait.
private actor Feed {
    private var items: [SessionsUpdate] = []
    private var taken = 0

    init(_ stream: AsyncStream<SessionsUpdate>) {
        Task { [weak self] in
            for await update in stream { await self?.add(update) }
        }
    }

    private func add(_ update: SessionsUpdate) { items.append(update) }

    fileprivate func take(within seconds: Double) async -> SessionsUpdate? {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if taken < items.count {
                taken += 1
                return items[taken - 1]
            }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return nil
    }
}

/// `seconds` is a ceiling and not a pace: the step returns the moment it happens, and the waits these tests tell a step apart from are the safety wait (60 s) or none, so a full run in which every test shares the machine does not fail a step that is only late.
private func next(_ feed: Feed, within seconds: Double = 20) async -> SessionsUpdate? { await feed.take(within: seconds) }

private func link(_ host: LiveHost, safety: TimeInterval = 60, pace: TimeInterval = 0.02, sleep: (@Sendable (TimeInterval) async -> Void)? = nil) -> SessionsLink {
    SessionsLink(address: .unix(path: host.path), pace: { pace }, looking: { true }, safety: { _ in safety }, sleep: sleep, log: { _ in })
}

private func until(_ done: @escaping () -> Bool) async -> Bool {
    for _ in 0..<6000 {
        if done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

private func ids(_ update: SessionsUpdate?) -> [String] { (update?.active ?? []).map(\.id) }

private final class Waits: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [TimeInterval] = []
    private var permits = 0
    private var parked: CheckedContinuation<Void, Never>?

    var all: [TimeInterval] { lock.withLock { recorded } }

    /// Records the wait and parks until `release`.
    func park(_ seconds: TimeInterval) async {
        let skip = lock.withLock { () -> Bool in
            recorded.append(seconds)
            if permits > 0 { permits -= 1; return true }
            return false
        }
        if skip { return }
        await withCheckedContinuation { continuation in
            let resumed = lock.withLock { () -> Bool in
                if permits > 0 { permits -= 1; return true }
                parked = continuation
                return false
            }
            if resumed { continuation.resume() }
        }
    }

    func release() {
        let waiting = lock.withLock { () -> CheckedContinuation<Void, Never>? in
            defer { parked = nil }
            if parked == nil { permits += 1 }
            return parked
        }
        waiting?.resume()
    }
}

// What is asked of a host that pushes

@Test func aHostThatPushesIsSubscribedToTheSessionsOnEachConnectBeforeItIsRead() async throws {
    let host = LiveHost()
    defer { host.stop() }
    host.set(active: ["a"])
    let link = link(host)
    let feed = Feed(await link.sessions())
    #expect(ids(await next(feed)) == ["a"])
    #expect(host.requests.first == "subscribe")
    // `require`: a subscribe that is missing ends the test here and does not crash the whole run on the index
    let subscribes = host.subscribeSets
    try #require(subscribes.count == 1)
    #expect(subscribes[0].sessions && subscribes[0].ids == [] && host.connections == 1)
}

// A host that goes away, or comes back

@Test func aHostThatClosesTheConnectionIsToldAtOnceNotAtTheEndOfTheSafetyWaitAndIsSubscribedAgainWhenItComesBack() async throws {
    let host = LiveHost()
    host.set(active: ["a"])
    let link = link(host, safety: 60)
    let feed = Feed(await link.sessions())
    _ = await next(feed)
    let path = host.path
    host.stop()
    let missed = try #require(await next(feed))
    #expect(missed.stale && missed.miss != nil && ids(missed) == ["a"])
    let back = LiveHost(path: path)
    defer { back.stop() }
    back.set(active: ["a", "b"])
    // the back-off while someone looks never passes ten seconds, and the first miss waits only twice the pace
    let answered = try #require(await next(feed))
    #expect(answered.stale == false && ids(answered) == ["a", "b"])
    #expect(back.requests.first == "subscribe" && back.subscribeSets.count == 1 && back.subscribeSets[0].sessions)
}

@Test func theStreamOfTheEngineConfigEndsWhenTheHostClosesTheConnectionSoItsFollowerAsksAgainAtAPace() async throws {
    let host = LiveHost()
    let link = link(host, safety: 60)
    let notices = try #require(await link.engineConfigNotices())
    let ended = Mutex(false)
    let reading = Task {
        for await _ in notices {}
        ended.withLock { $0 = true }
    }
    defer { reading.cancel() }
    #expect(ended.withLock { $0 } == false)
    host.stop()
    #expect(await until { ended.withLock { $0 } })
}

@Test func theFailedReadsKeepTheBackoffAndTheWaitOfAHostThatPushesIsTheSafetyOne() async throws {
    let host = LiveHost()
    host.set(active: ["a"])
    let waits = Waits()
    let link = SessionsLink(address: .unix(path: host.path), pace: { 2 }, looking: { true }, safety: { _ in 20 }, sleep: { await waits.park($0) }, log: { _ in })
    let feed = Feed(await link.sessions())
    _ = await next(feed)
    #expect(await until { waits.all == [20] })
    host.stop()
    waits.release()
    // the read that follows fails: it is made again at once, and when that fails too the wait is the back-off, twice the pace, and then four times
    #expect(await until { waits.all == [20, 0.25] })
    waits.release()
    let missed = await next(feed)
    #expect(missed?.stale == true)
    #expect(await until { waits.all == [20, 0.25, 4] })
    waits.release()
    #expect(await until { waits.all == [20, 0.25, 4, 8] })
}

// Notices on the connection

// The sessions a conversation follows

@Test func aConnectionSubscribesToNoMoreThanFiftySessions() async throws {
    let host = LiveHost()
    defer { host.stop() }
    let link = link(host)
    var streams: [AsyncStream<Int>] = []
    for _ in 0..<50 { streams.append(try #require(await link.follow(UUID().uuidString.lowercased()))) }
    #expect(await link.follow(UUID().uuidString.lowercased()) == nil)
    #expect(host.subscribeSets.last?.ids.count == 50)
    // a second conversation of a session that is already followed shares its place
    #expect(host.subscribeSets.count == 50)
    withExtendedLifetime(streams) {}
}
