import Foundation
import Testing
@testable import CarrierCore

// How the app reads a host that pushes (capability `liveUpdates`): it is subscribed after each connect, waits for a notice instead of a pace, reads in full when one comes, and reads
// on a slow safety wait when none does. A host that does not list the capability is read at the pace as before.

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

private func next(_ feed: Feed, within seconds: Double = 3) async -> SessionsUpdate? { await feed.take(within: seconds) }

private func link(_ host: LiveHost, safety: TimeInterval = 60, pace: TimeInterval = 0.02, sleep: (@Sendable (TimeInterval) async -> Void)? = nil) -> SessionsLink {
    SessionsLink(address: .unix(path: host.path), pace: { pace }, looking: { true }, safety: { _ in safety }, sleep: sleep, log: { _ in })
}

private func until(_ done: @escaping () -> Bool) async -> Bool {
    for _ in 0..<600 {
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
    #expect(host.requests.first == "subscribe" && host.subscribeSets.count == 1)
    #expect(host.subscribeSets[0].sessions && host.subscribeSets[0].ids == [] && host.connections == 1)
}

@Test func aNoticeWakesTheReaderAtOnceNotAtTheEndOfTheSafetyWait() async throws {
    let host = LiveHost()
    defer { host.stop() }
    host.set(active: ["a"])
    let link = link(host, safety: 60)
    let feed = Feed(await link.sessions())
    #expect(ids(await next(feed)) == ["a"])
    let began = ContinuousClock.now
    host.set(active: ["a", "b"])
    host.notifySessions()
    #expect(ids(await next(feed, within: 2)) == ["a", "b"])
    #expect(began.duration(to: .now) < .seconds(1))
}

@Test func aBurstOfNoticesIsOneMoreReadAfterTheOneUnderWayAndNeverAQueueOfReads() async throws {
    let host = LiveHost()
    defer { host.stop() }
    host.set(active: ["a"])
    host.hold(lists: 0.15)
    let link = link(host)
    let feed = Feed(await link.sessions())
    _ = await next(feed)
    let before = host.asks("list")
    host.set(active: ["a", "b"])
    host.notifySessions()
    // a read is under way (the host holds it): the rest of the burst comes while it does
    #expect(await until { host.asks("list") == before + 1 })
    host.set(active: ["a", "b", "c"])
    for _ in 0..<30 { host.notifySessions() }
    #expect(ids(await next(feed)) == ["a", "b"])
    #expect(ids(await next(feed)) == ["a", "b", "c"])
    // nothing else is read for the thirty
    try await Task.sleep(for: .milliseconds(400))
    #expect(host.asks("list") == before + 2)
}

@Test func anIdleHostIsReadOnlyOnTheSafetyWaitAndNothingElseIsAsked() async throws {
    let host = LiveHost()
    defer { host.stop() }
    host.set(active: ["a"])
    let link = link(host, safety: 0.25)
    let feed = Feed(await link.sessions())
    _ = await next(feed)
    let before = host.requests.count
    // six safety waits go by with nothing changing
    for _ in 0..<6 { #expect(await next(feed) != nil) }
    let asked = Array(host.requests.dropFirst(before))
    #expect(Set(asked) == ["list"] && asked.count == 6)
    #expect(host.asks("events") == 0 && host.asks("subscribe") == 1 && host.connections == 1)
}

@Test func theSafetyReadStillRunsWhenNoNoticeComesAndSeesWhatNoNoticeSaid() async throws {
    let host = LiveHost()
    defer { host.stop() }
    host.set(active: ["a"])
    let link = link(host, safety: 0.1)
    let feed = Feed(await link.sessions())
    _ = await next(feed)
    // the change is made and its notice is lost
    host.set(active: ["a", "late"])
    var seen: [String] = []
    for _ in 0..<5 where seen != ["a", "late"] { seen = ids(await next(feed)) }
    #expect(seen == ["a", "late"])
}

@Test func theSafetyWaitIsLongerWhenNobodyLooks() async throws {
    let host = LiveHost()
    defer { host.stop() }
    let waits = Waits()
    let away = SessionsLink(address: .unix(path: host.path), pace: { 2 }, looking: { false }, sleep: { await waits.park($0) }, log: { _ in })
    let feed = Feed(await away.sessions())
    _ = await next(feed)
    #expect(await until { waits.all.count == 1 })
    #expect(waits.all == [PollPace.safetyAwaySeconds] && PollPace.safetyAwaySeconds > PollPace.safetyLookingSeconds && PollPace.safetyLookingSeconds > PollPace.lowPowerSeconds)
    #expect(PollPace.safetySeconds(looking: true) == 20 && PollPace.safetySeconds(looking: false) == 60)
}

@Test func aHostWithoutTheCapabilityIsReadAtThePaceAndIsNeverSubscribed() async throws {
    let host = LiveHost(capabilities: "\"agents\",\"list\",\"events\"")
    defer { host.stop() }
    host.set(active: ["a"])
    let link = link(host, safety: 60, pace: 0.02)
    let feed = Feed(await link.sessions())
    for _ in 0..<6 { #expect(ids(await next(feed, within: 1)) == ["a"]) }
    #expect(host.asks("subscribe") == 0 && host.asks("list") >= 6)
    // and it keeps no conversation's stream: a conversation of this host reads on its timer
    #expect(await link.follow(UUID().uuidString.lowercased()) == nil)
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
    let missed = try #require(await next(feed, within: 2))
    #expect(missed.stale && missed.miss != nil && ids(missed) == ["a"])
    let back = LiveHost(path: path)
    defer { back.stop() }
    back.set(active: ["a", "b"])
    // the back-off while someone looks never passes ten seconds, and the first miss waits only twice the pace
    let answered = try #require(await next(feed, within: 3))
    #expect(answered.stale == false && ids(answered) == ["a", "b"])
    #expect(back.requests.first == "subscribe" && back.subscribeSets.count == 1 && back.subscribeSets[0].sessions)
}

@Test func aConnectionTheHostClosedAndOpenedAgainIsSubscribedWithTheSessionsAndTheSessionsOfTheConversationsAndReadInFull() async throws {
    let host = LiveHost()
    defer { host.stop() }
    host.set(active: ["a"])
    let link = link(host, safety: 60)
    let session = UUID().uuidString.lowercased()
    let feed = Feed(await link.sessions())
    _ = await next(feed)
    let stream = try #require(await link.follow(session))
    #expect(host.subscribeSets.last?.ids == [session])
    host.closeConnections()
    // the close is heard: the list is read on a new connection, which is told what to push
    #expect(ids(await next(feed, within: 3)) == ["a"])
    #expect(host.connections == 2 && host.subscribeSets.last?.sessions == true && host.subscribeSets.last?.ids == [session])
    withExtendedLifetime(stream) {}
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
    // the read that follows fails: the wait is today's back-off, twice the pace, and then four times
    let missed = await next(feed)
    #expect(missed?.stale == true)
    #expect(await until { waits.all == [20, 4] })
    waits.release()
    #expect(await until { waits.all == [20, 4, 8] })
}

// Notices on the connection

@Test func aNoticeThatComesBeforeTheReplyOfARequestDoesNotDisturbTheReplyAndAnUnknownEventIsIgnored() async throws {
    let host = LiveHost()
    defer { host.stop() }
    host.set(active: ["a"])
    host.say(beforeEachListReply: #"{"event":"somethingNew","x":1}"#)
    let link = link(host)
    #expect(try await link.list(archived: false).map(\.id) == ["a"])
    // a known event of an unknown topic is ignored too, and a line with an event and an id is a reply and not a notice
    host.say(beforeEachListReply: #"{"event":"changed","topic":"future","rev":3}"#)
    #expect(try await link.list(archived: false).map(\.id) == ["a"])
    #expect(host.connections == 1)
}

// The sessions a conversation follows

@Test func theConversationsOfTheAppAreTheSetTheHostIsToldAndItFollowsThemOpeningAndClosing() async throws {
    let host = LiveHost()
    defer { host.stop() }
    let link = link(host)
    let (one, two) = (UUID().uuidString.lowercased(), UUID().uuidString.lowercased())
    let first = try #require(await link.follow(one))
    let second = Task { () -> AsyncStream<Int>? in await link.follow(two) }
    let held = try #require(await second.value)
    // no one listens to the sessions: only the sessions of the conversations are named
    #expect(host.subscribeSets.last?.sessions == false && host.subscribeSets.last?.ids == [one, two].sorted())
    let leaving = Task { for await _ in held {} }
    #expect(await until { leaving.isCancelled == false && host.subscribeSets.count == 2 })
    leaving.cancel()
    #expect(await until { host.subscribeSets.last?.ids == [one] })
    // the one who listens to the sessions adds them to the set
    let feed = Feed(await link.sessions())
    _ = await next(feed)
    #expect(host.subscribeSets.last?.sessions == true && host.subscribeSets.last?.ids == [one])
    withExtendedLifetime(first) {}
}

@Test func aConversationIsToldTheCursorOfItsSessionAndTheCursorTheSubscriptionAnswersCoversALostNotice() async throws {
    let host = LiveHost()
    defer { host.stop() }
    let link = link(host)
    let session = UUID().uuidString.lowercased()
    // the host already has events when the conversation subscribes: its answer carries the cursor
    host.setCursor(session, 7)
    var cursors = try #require(await link.follow(session)).makeAsyncIterator()
    #expect(await cursors.next() == 7)
    host.notify(session: session, cursor: 9)
    #expect(await cursors.next() == 9)
}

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

@Test func aHostThatLosesTheCapabilityEndsTheStreamsSoTheConversationsReadOnATimerAgain() async throws {
    let old = LiveHost()
    let link = link(old)
    let session = UUID().uuidString.lowercased()
    var cursors = try #require(await link.follow(session)).makeAsyncIterator()
    let path = old.path
    old.stop()
    // an older service takes the socket over: its hello says it cannot push
    let replacement = LiveHost(path: path, capabilities: "\"agents\",\"list\",\"events\"")
    defer { replacement.stop() }
    _ = try? await link.list(archived: false)
    _ = try await link.list(archived: false)
    #expect(await cursors.next() == nil)
    #expect(replacement.asks("subscribe") == 0)
}
