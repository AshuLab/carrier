import Foundation
import Testing
@testable import CarrierCore

private let fixtureURL = testPaths().fixtures.appendingPathComponent("snapshot.json")

private func fixture() throws -> Data {
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL))
    return try JSONSerialization.data(withJSONObject: json)
}

private func hello(protocol version: Int = 2) -> String { "{\"event\":\"hello\",\"protocol\":\(version),\"pid\":42,\"startedAt\":1000}\n" }

/// Runs a monitor to its end and returns what it reported and the intervals it waited. `wait` never sleeps: it records
/// the interval and says stop once `waits` of them have gone by.
private func observe(path: String, waits: Int) -> (states: [ConnectionState], intervals: [TimeInterval]) {
    var states: [ConnectionState] = []
    var intervals: [TimeInterval] = []
    ControlMonitor(
        socketPath: { path }, pollInterval: 1, retryInterval: 3,
        wait: { intervals.append($0); return intervals.count < waits },
        log: { _ in },
        onChange: { states.append($0) }
    ).run()
    return (states, intervals)
}

@Test func aMissingSocketIsStoppedAndRetriedEveryThreeSeconds() {
    let seen = observe(path: "/tmp/cc-missing-\(UUID().uuidString.prefix(8)).sock", waits: 3)
    #expect(seen.states == [.stopped, .stopped, .stopped])
    #expect(seen.intervals == [3, 3, 3])
}

@Test func aPathThatDoesNotFitIsStoppedNotACrash() {
    let seen = observe(path: "/tmp/" + String(repeating: "a", count: 200), waits: 1)
    #expect(seen.states == [.stopped])
}

@Test func aHigherProtocolSaysTheAppIsOlderAndSendsNothing() {
    var asked = false
    let server = TestServer { connection in
        connection.send(hello(protocol: 3))
        asked = connection.readRequestId() != nil
    }
    defer { server.stop() }
    let seen = observe(path: server.path, waits: 1)
    #expect(seen.states == [.incompatible(update: "This app is older than carrier. It updates itself; if it has not, run brew upgrade --cask carrier in Terminal, then open the app again.")])
    #expect(seen.intervals == [3])
    #expect(asked == false)
}

@Test func aLowerProtocolSaysCarrierIsOlderAndSendsNothing() {
    var asked = false
    let server = TestServer { connection in
        connection.send(hello(protocol: 1))
        asked = connection.readRequestId() != nil
    }
    defer { server.stop() }
    #expect(observe(path: server.path, waits: 1).states == [.incompatible(update: "The carrier that is running is older than this app. Run brew upgrade carrier in Terminal, then carrier stop and carrier chat --stop, and restart Carrier.")])
    #expect(asked == false)
}

@Test func theProtocolRuleHasThreeCases() {
    #expect(protocolMatch(supportedProtocol) == .match)
    #expect(protocolMatch(supportedProtocol - 1) == .carrierOlder)
    #expect(protocolMatch(supportedProtocol + 1) == .appOlder)
    #expect(ProtocolMatch.match.update == nil)
}

@Test func aSnapshotThatDoesNotDecodeIsIncompatible() {
    let server = TestServer { connection in
        connection.send(hello())
        guard let id = connection.readRequestId() else { return }
        connection.send("{\"id\":\(id),\"ok\":true,\"data\":{\"now\":1}}\n")
    }
    defer { server.stop() }
    #expect(observe(path: server.path, waits: 1).states == [.incompatible(update: nil)])
}

@Test func connectedItAsksEverySecondAndWhenTheConnectionClosesItIsStoppedAndRetriesEveryThree() throws {
    let snapshot = String(decoding: try fixture(), as: UTF8.self)
    let server = TestServer { connection in
        connection.send(hello())
        for _ in 1...2 {
            guard let id = connection.readRequestId() else { return }
            connection.send("{\"id\":\(id),\"ok\":true,\"data\":\(snapshot)}\n")
        }
        // the third request finds the connection closed
    }
    defer { server.stop() }

    // waits: 1 after the first snapshot, 1 after the second, then the closed connection: 3
    let seen = observe(path: server.path, waits: 3)
    let expected = try decodeSnapshot(fixture())
    #expect(seen.states == [.running(expected), .running(expected), .stopped])
    #expect(seen.intervals == [1, 1, 3])
}

@Test func theMenuLineSaysWhatCarrierIsDoing() throws {
    let snapshot = try decodeSnapshot(fixture())
    #expect(ConnectionState.stopped.menuLine(bundle: english.bundle, locale: english.locale) == "Fleet is stopped")
    #expect(ConnectionState.incompatible(update: nil).menuLine(bundle: english.bundle, locale: english.locale) == "Carrier is an incompatible version")
    #expect(ConnectionState.running(snapshot).menuLine(bundle: english.bundle, locale: english.locale) == "Fleet running · \(snapshot.epics.count) epics · 2/3 slots")
}

@Test func theMenuLineAndHeadingReadInSpanish() throws {
    var snapshot = try decodeSnapshot(fixture())
    snapshot.paused = false
    #expect(ConnectionState.stopped.menuLine(bundle: spanish.bundle, locale: spanish.locale) == "Fleet está detenido")
    #expect(ConnectionState.incompatible(update: nil).menuLine(bundle: spanish.bundle, locale: spanish.locale) == "Carrier es de una versión incompatible")
    #expect(ConnectionState.running(snapshot).menuLine(bundle: spanish.bundle, locale: spanish.locale) == "Fleet en marcha · \(snapshot.epics.count) epics · 2/3 slots")
    #expect(ConnectionState.running(snapshot).menuStatus(bundle: spanish.bundle, locale: spanish.locale).title == "Fleet en marcha")
    #expect(ConnectionState.running(snapshot).menuStatus(bundle: spanish.bundle, locale: spanish.locale).detail == "\(snapshot.epics.count) epics · 2/3 slots")
    snapshot.paused = true
    #expect(ConnectionState.running(snapshot).menuStatus(bundle: spanish.bundle, locale: spanish.locale).title == "Admisión en pausa")
}

@Test func theMenuHeadingTellsWhenToLookAtIt() throws {
    var snapshot = try decodeSnapshot(fixture())
    snapshot.paused = false
    snapshot.problem = nil
    snapshot.epics = snapshot.epics.map { var epic = $0; epic.status = .running; return epic }
    #expect(ConnectionState.stopped.menuStatus(bundle: english.bundle, locale: english.locale).tone == .stopped)
    #expect(ConnectionState.incompatible(update: nil).menuStatus(bundle: english.bundle, locale: english.locale).tone == .attention)
    #expect(ConnectionState.running(snapshot).menuStatus(bundle: english.bundle, locale: english.locale).title == "Fleet running")
    #expect(ConnectionState.running(snapshot).menuStatus(bundle: english.bundle, locale: english.locale).tone == .running)
    snapshot.paused = true
    #expect(ConnectionState.running(snapshot).menuStatus(bundle: english.bundle, locale: english.locale).title == "Intake paused")
    #expect(ConnectionState.running(snapshot).menuStatus(bundle: english.bundle, locale: english.locale).tone == .attention)
}

@Test func theTickRunsAfterEachSnapshotOnTheSameConnection() throws {
    let snapshot = String(decoding: try fixture(), as: UTF8.self)
    let server = TestServer { connection in
        connection.send(hello())
        for _ in 1...2 {
            guard let id = connection.readRequestId() else { return }
            connection.send("{\"id\":\(id),\"ok\":true,\"data\":\(snapshot)}\n")
        }
    }
    defer { server.stop() }
    var log: [String] = []
    var waits = 0
    ControlMonitor(
        socketPath: { server.path }, wait: { _ in waits += 1; return waits < 2 }, log: { _ in },
        tick: { _ in log.append("tick") }, onChange: { _ in log.append("snapshot") }
    ).run()
    #expect(log == ["snapshot", "tick", "snapshot", "tick"])
}

@Test func aMonitorThatDoesNotReadSnapshotsOnlyTicksAndReportsNothing() throws {
    var asked: [String] = []
    let server = TestServer { connection in
        connection.send(hello())
        while let line = connection.readLine() {
            guard let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], let id = json["id"] as? Int else { return }
            asked.append(json["cmd"] as? String ?? "")
            connection.send("{\"id\":\(id),\"ok\":true,\"data\":null}\n")
        }
    }
    defer { server.stop() }
    var ticks = 0, told = 0
    var waits = 0
    ControlMonitor(
        socketPath: { server.path }, wait: { _ in waits += 1; return waits < 2 }, log: { _ in }, readsSnapshot: false,
        tick: { client in ticks += 1; _ = try client.request("pause") }, onChange: { _ in told += 1 }
    ).run()
    #expect(ticks == 2 && told == 0 && asked == ["pause", "pause"])
}

@Test func aPollReadsTheSnapshotFromTheReplyOnceNotThreeTimes() throws {
    let snapshot = String(decoding: try fixture(), as: UTF8.self)
    let server = TestServer { connection in
        connection.send(hello())
        guard let id = connection.readRequestId() else { return }
        connection.send("{\"id\":\(id),\"ok\":true,\"data\":\(snapshot)}\n")
    }
    defer { server.stop() }
    var parsedOnce = -1
    ControlMonitor(socketPath: { server.path }, wait: { _ in false }, log: { _ in }, tick: { parsedOnce = $0.repliesParsedOnce }, onChange: { _ in }).run()
    #expect(parsedOnce == 1)
}

@Test func theMenuAndTheCardShowTheSentenceOfTheSideToUpdate() {
    let state = ConnectionState.incompatible(update: "The carrier that is running is older than this app. Run brew upgrade carrier in Terminal, then carrier stop and carrier chat --stop, and restart Carrier.")
    #expect(state.menuStatus(bundle: english.bundle, locale: english.locale).detail == "The carrier that is running is older than this app. Run brew upgrade carrier in Terminal, then carrier stop and carrier chat --stop, and restart Carrier.")
    #expect(ConnectionState.incompatible(update: nil).menuStatus(bundle: english.bundle, locale: english.locale).detail == nil)
}

@Test func whatAPollAutoreleasesIsFreedBeforeTheNextWaitNotWhenTheThreadEnds() throws {
    let snapshot = String(decoding: try fixture(), as: UTF8.self)
    let server = TestServer { connection in
        connection.send(hello())
        for _ in 1...3 {
            guard let id = connection.readRequestId() else { return }
            connection.send("{\"id\":\(id),\"ok\":true,\"data\":\(snapshot)}\n")
        }
    }
    defer { server.stop() }
    let box = FreedBox()
    var freedAtEachWait: [Int] = []
    // The monitor's thread lives as long as the app, so nothing may wait for the thread's own pool: each pass cleans up after itself.
    ControlMonitor(
        socketPath: { server.path }, pollInterval: 1, retryInterval: 3,
        wait: { _ in freedAtEachWait.append(box.freed); return freedAtEachWait.count < 3 },
        log: { _ in },
        tick: { _ in Freeable.autoreleaseOne(into: box) },
        onChange: { _ in }
    ).run()
    #expect(freedAtEachWait == [1, 2, 3])
}

@Test func whatAnAttemptToReconnectAutoreleasesIsFreedBeforeTheNextWaitToo() {
    let box = FreedBox()
    var freedAtEachWait: [Int] = []
    // The engine is down: the monitor tries again every few seconds for as long as the app lives, and so does what each try autoreleases.
    ControlMonitor(
        socketPath: { "/tmp/cc-missing-\(UUID().uuidString.prefix(8)).sock" }, pollInterval: 1, retryInterval: 3,
        wait: { _ in freedAtEachWait.append(box.freed); return freedAtEachWait.count < 3 },
        log: { _ in },
        onChange: { _ in Freeable.autoreleaseOne(into: box) }
    ).run()
    #expect(freedAtEachWait == [1, 2, 3])
}

@Test func whatAnIncompatibleEngineMakesTheMonitorAutoreleaseIsFreedBeforeTheNextRetry() {
    let box = FreedBox()
    var freedAtEachWait: [Int] = []
    let server = TestServer { connection in connection.send(hello(protocol: 3)) }
    defer { server.stop() }
    ControlMonitor(
        socketPath: { server.path }, pollInterval: 1, retryInterval: 3,
        wait: { _ in freedAtEachWait.append(box.freed); return freedAtEachWait.count < 2 },
        log: { _ in },
        onChange: { _ in Freeable.autoreleaseOne(into: box) }
    ).run()
    #expect(freedAtEachWait == [1, 2])
}
