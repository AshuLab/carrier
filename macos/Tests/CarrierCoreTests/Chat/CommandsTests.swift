import Foundation
import Testing
@testable import CarrierCore

private let fixtureURL = testPaths().fixtures.appendingPathComponent("snapshot.json")

/// The fixture (two running epics, one needing a person, two queued) with `change` applied.
private func snapshot(_ change: (inout PanelSnapshot) -> Void = { _ in }) throws -> PanelSnapshot {
    var snapshot = try decodeSnapshot(Data(contentsOf: fixtureURL))
    change(&snapshot)
    return snapshot
}

private let hello = "{\"event\":\"hello\",\"protocol\":2,\"pid\":42,\"startedAt\":1000}\n"

@Test func aCarrierOfAnotherProtocolGetsNoCommandAndTheSentenceSaysWhichSideToUpdate() {
    for version in [1, 3] {
        var asked = false
        let server = TestServer { connection in
            connection.send("{\"event\":\"hello\",\"protocol\":\(version),\"pid\":42,\"startedAt\":1000}\n")
            asked = connection.readRequestId() != nil
        }
        defer { server.stop() }
        #expect(throws: ControlError.remote(version == 1 ? .carrierOlder : .appOlder)) { try send(.pause, socketPath: server.path) }
        #expect(asked == false)
    }
}

@Test func aStopReachesACarrierOfAnotherProtocol() throws {
    for version in [1, 3] {
        var received: [String] = []
        let server = TestServer { connection in
            connection.send("{\"event\":\"hello\",\"protocol\":\(version),\"pid\":42,\"startedAt\":1000}\n")
            while let line = connection.readLine() {
                received.append((try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["cmd"] as? String ?? "?")
                connection.send("{\"id\":1,\"ok\":true}\n")
            }
        }
        defer { server.stop() }
        try send(.stop, socketPath: server.path)
        #expect(received == ["stop"])
    }
}

@Test func stopIsOkWhenTheConnectionClosesRightAfterTheReply() throws {
    let server = TestServer { connection in
        connection.send(hello)
        _ = connection.readRequestId()
        connection.send("{\"id\":1,\"ok\":true}\n")
    }
    defer { server.stop() }
    try send(.stop, socketPath: server.path)
}

@Test func aRefusedCommandThrowsTheRemoteError() {
    let server = TestServer { connection in
        connection.send(hello)
        _ = connection.readRequestId()
        connection.send("{\"id\":1,\"ok\":false,\"error\":\"internal error\"}\n")
    }
    defer { server.stop() }
    #expect(throws: ControlError.remote(.words("internal error"))) { try send(.pause, socketPath: server.path) }
}

@Test func noCarrierIsAClosedConnectionNotACrash() {
    #expect(throws: ControlError.closed) { try send(.pause, socketPath: "/tmp/cc-missing-\(UUID().uuidString.prefix(8)).sock") }
}

@Test func theReviewTabChecksGithubAtMostOnceEveryThirtySeconds() {
    var clock = Date(timeIntervalSince1970: 1_000)
    var throttle = CheckThrottle(now: { clock })
    let first = throttle.take()
    clock += 29
    let tooSoon = throttle.take()
    // a refused one does not start a new wait
    clock += 1
    let due = throttle.take()
    clock += 30
    let dueAgain = throttle.take()
    #expect([first, tooSoon, due, dueAgain] == [true, false, true, true])
}
