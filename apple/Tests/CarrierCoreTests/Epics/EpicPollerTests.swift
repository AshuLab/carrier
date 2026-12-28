import Foundation
import Testing
@testable import CarrierCore

private let web = EpicRef(repo: "acme/web", issue: 12)
private let api = EpicRef(repo: "acme/api", issue: 3)
private let execution = "a1b2c3d4-0001-4000-8000-000000000001"

/// A poller on a clock the test moves, against the fixture engine. `tick(at:)` polls at that second and returns the commands sent by it.
private final class Rig {
    let engine: FixtureEngine
    let client: ControlClient
    let poller: EpicPoller
    var seconds: TimeInterval = 0
    var updates: [EpicRef] = []
    var arrivals = 0

    init(capabilities: [String] = ["sessions", "events", "epic"]) throws {
        engine = FixtureEngine(capabilities: capabilities, replies: ["refreshEpic": "null"])
        client = try #require(ControlClient.connect(path: engine.path))
        _ = try client.hello()
        let box = UpdateBox()
        var clock: () -> Date = { Date() }
        var arrived: () -> Int = { 0 }
        let poller = EpicPoller(now: { clock() }, arrivals: { arrived() }, onUpdate: { key, _ in box.append(key) })
        self.poller = poller
        self.box = box
        clock = { [unowned self] in Date(timeIntervalSince1970: self.seconds) }
        arrived = { [unowned self] in self.arrivals }
    }

    private let box: UpdateBox
    var changed: [EpicRef] { box.all }

    func tick(at time: TimeInterval) throws -> [String] {
        seconds = time
        let before = engine.commands.count
        try poller.poll(client)
        return Array(engine.commands.dropFirst(before))
    }

    deinit { engine.stop() }
}

private final class UpdateBox {
    private let lock = NSLock()
    private var keys: [EpicRef] = []
    func append(_ key: EpicRef) { lock.lock(); keys.append(key); lock.unlock() }
    var all: [EpicRef] { lock.lock(); defer { lock.unlock() }; return keys }
}

@Test func anEpicThatWasAskedForIsPendingUntilTheNextPollReadsIt() throws {
    let rig = try Rig()
    #expect(rig.poller.hasPendingFocus == false)
    rig.poller.show(EpicFocus(epic: web, epicRunning: true))
    #expect(rig.poller.hasPendingFocus)
    _ = try rig.tick(at: 1)
    #expect(rig.poller.hasPendingFocus == false)
}

@Test func theEventsEverySecondWithTheCursorOfTheLastReplyOnlyWhileARunningTranscriptIsVisible() throws {
    let rig = try Rig()
    rig.poller.show(EpicFocus(epic: web, epicRunning: true))
    #expect(try rig.tick(at: 0) == ["epic", "sessions"])
    #expect(try rig.tick(at: 1).isEmpty)

    rig.poller.show(EpicFocus(epic: web, epicRunning: true, transcript: execution))
    #expect(try rig.tick(at: 1.2) == ["events"])
    #expect(try rig.tick(at: 1.7).isEmpty)
    #expect(try rig.tick(at: 2.2) == ["events"])
    #expect(try rig.tick(at: 3.2) == ["epic", "events"])

    let events = rig.engine.requests.filter { $0["cmd"] as? String == "events" }
    #expect(events.map { $0["after"] as? Int } == [0, 122, 122])
    #expect(events.allSatisfy { $0["executionId"] as? String == execution && $0["limit"] as? Int == 200 })

    // the transcript is hidden: no more, and shown again it is asked at once
    rig.poller.show(EpicFocus(epic: web, epicRunning: true))
    #expect(try rig.tick(at: 3.4).isEmpty)
    rig.poller.show(EpicFocus(epic: web, epicRunning: true, transcript: execution))
    #expect(try rig.tick(at: 3.5) == ["events"])
}

@Test func closingTheWindowStopsEverythingAndOpeningAgainStartsOver() throws {
    let rig = try Rig()
    rig.poller.show(EpicFocus(epic: web, epicRunning: true, transcript: execution))
    #expect(try rig.tick(at: 0).sorted() == ["epic", "events", "sessions"])

    rig.poller.show(nil)
    #expect(try rig.tick(at: 1).isEmpty)
    #expect(try rig.tick(at: 100).isEmpty)

    rig.poller.show(EpicFocus(epic: web, epicRunning: true))
    #expect(try rig.tick(at: 101) == ["epic", "sessions"])
}

@Test func aFailingRequestIsNotAskedAgainAndTheOthersGoOn() throws {
    let engine = FixtureEngine(capabilities: ["sessions", "events", "epic"], fail: ["sessions"])
    defer { engine.stop() }
    let client = try #require(ControlClient.connect(path: engine.path))
    _ = try client.hello()
    var now = Date(timeIntervalSince1970: 0)
    let poller = EpicPoller(now: { now }, onUpdate: { _, _ in })
    poller.show(EpicFocus(epic: web, epicRunning: true))

    try poller.poll(client)
    now = Date(timeIntervalSince1970: 5)
    try poller.poll(client)
    #expect(engine.commands == ["epic", "sessions", "epic"])
    #expect(poller.data[web]?.epic != nil && poller.data[web]?.sessions == nil)
}

@Test func theEventsStopWhenTheReplySaysTheSessionEnded() throws {
    let ended = #"{"events":[{"id":1,"at":2,"kind":"say"}],"next":1,"running":false,"structured":true}"#
    let engine = FixtureEngine(capabilities: ["events"], replies: ["events": ended])
    defer { engine.stop() }
    let client = try #require(ControlClient.connect(path: engine.path))
    _ = try client.hello()
    var now = Date(timeIntervalSince1970: 0)
    let poller = EpicPoller(now: { now }, onUpdate: { _, _ in })
    poller.show(EpicFocus(epic: web, epicRunning: true, transcript: execution))

    try poller.poll(client)
    now = Date(timeIntervalSince1970: 5)
    try poller.poll(client)
    #expect(engine.commands == ["events"])
    #expect(poller.data[web]?.transcripts[execution]?.events.count == 1)
}

@Test func aPollReadsNoMoreThanItsPagesAndTheRestWaitsForTheNextOne() throws {
    let ended = #"{"events":[{"id":1,"at":2,"kind":"say"}],"next":1,"running":false,"structured":true}"#
    let engine = FixtureEngine(capabilities: ["events"], replies: ["events": ended])
    defer { engine.stop() }
    let client = try #require(ControlClient.connect(path: engine.path))
    _ = try client.hello()
    let sessions = (0..<(EpicPoller.pagesPerPoll + 2)).map { String(format: "a1b2c3d4-%04d-4000-8000-000000000001", $0) }
    let poller = EpicPoller(onUpdate: { _, _ in })
    poller.show(EpicFocus(epic: web, epicRunning: true, counting: sessions))
    try poller.poll(client)
    #expect(engine.requests.count == EpicPoller.pagesPerPoll)
    try poller.poll(client)
    #expect(Set(engine.requests.compactMap { $0["executionId"] as? String }) == Set(sessions))
}

@Test func aSessionThatCouldNotBeReadIsNotMarkedAsReadAndIsAskedAgain() throws {
    let engine = FixtureEngine(capabilities: ["events"], fail: ["events"])
    defer { engine.stop() }
    let client = try #require(ControlClient.connect(path: engine.path))
    _ = try client.hello()
    var seconds: TimeInterval = 0
    let poller = EpicPoller(now: { Date(timeIntervalSince1970: seconds) }, onUpdate: { _, _ in })
    poller.show(EpicFocus(epic: web, epicRunning: true, counting: [execution]))
    try poller.poll(client)
    #expect(engine.commands == ["events"])
    #expect(transcriptBody(poller.data[web]?.transcripts[execution]) == .loading)
    #expect(poller.data[web]?.transcripts[execution]?.unreadable == true)
    seconds = 5
    try poller.poll(client)
    #expect(engine.commands == ["events"])
    seconds = 10
    try poller.poll(client)
    #expect(engine.commands == ["events", "events"])
}

@Test func aSessionWithoutAParserHasItsTailReadWithItsEvents() throws {
    let plain = #"{"events":[],"next":0,"running":true,"structured":false}"#
    let engine = FixtureEngine(capabilities: ["events"], replies: ["events": plain, "tail": #"["ran tests","edited a.ts"]"#])
    defer { engine.stop() }
    let client = try #require(ControlClient.connect(path: engine.path))
    _ = try client.hello()
    let poller = EpicPoller(onUpdate: { _, _ in })
    poller.show(EpicFocus(epic: web, epicRunning: true, transcript: execution))
    try poller.poll(client)
    #expect(engine.commands == ["events", "tail"])
    #expect(transcriptBody(poller.data[web]?.transcripts[execution]) == .tail(["ran tests", "edited a.ts"]))
}

@Test func aTailThatCannotBeReadIsNotASessionThatWasNotKept() throws {
    let plain = #"{"events":[],"next":0,"running":false,"structured":false}"#
    let engine = FixtureEngine(capabilities: ["events"], fail: ["tail"], replies: ["events": plain])
    defer { engine.stop() }
    let client = try #require(ControlClient.connect(path: engine.path))
    _ = try client.hello()
    let poller = EpicPoller(onUpdate: { _, _ in })
    poller.show(EpicFocus(epic: web, epicRunning: true, counting: [execution]))
    try poller.poll(client)
    #expect(poller.data[web]?.transcripts[execution]?.unreadable == true)
}

@Test func anEpicIsReadFromGitHubWhenItOpensAndWhenThePersonComesBack() throws {
    let rig = try Rig(capabilities: ["epic", "refreshEpic"])
    rig.poller.show(EpicFocus(epic: web, epicRunning: true))
    #expect(try rig.tick(at: 0) == ["refreshEpic", "epic"])
    #expect(try rig.tick(at: 1).isEmpty)
    #expect(try rig.tick(at: 4) == ["epic"])
    // in sight without the keyboard the app asks every five or ten seconds: that is nobody coming back
    #expect(try rig.tick(at: 10) == ["epic"])
    #expect(try rig.tick(at: 20) == ["epic"])
    rig.arrivals += 1
    #expect(try rig.tick(at: 60) == ["refreshEpic", "epic"])
    rig.poller.show(EpicFocus(epic: api, epicRunning: true))
    #expect(try rig.tick(at: 61) == ["refreshEpic", "epic"])
    rig.poller.show(nil)
    #expect(try rig.tick(at: 62).isEmpty)
    rig.poller.show(EpicFocus(epic: api, epicRunning: true))
    #expect(try rig.tick(at: 63).contains("refreshEpic"))
}
