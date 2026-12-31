import Foundation
import Testing

@testable import CarrierCore

// What the iPhone's status capsule says (docs/specs/iphone-connection-notices.md, story 2).

private let now = Date(timeIntervalSince1970: 100_000)

private func up(_ id: String) -> ServerTrouble { ServerTrouble(id: id, name: id, standing: .connected(version: nil), downSince: nil) }

private func down(_ id: String, _ seconds: TimeInterval, _ standing: ServerStanding = .notAnswering(since: nil)) -> ServerTrouble {
    ServerTrouble(id: id, name: id, standing: standing, downSince: now.addingTimeInterval(-seconds))
}

private func kind(_ servers: [ServerTrouble], only: String? = nil, tailscaleOn: Bool = true) -> ConnectionNotice.Kind? {
    connectionNotice(servers, only: only, tailscaleOn: tailscaleOn, now: now)?.kind
}

@Test func nothingIsSaidAtFirstThenReconnectingThenOffline() {
    #expect(kind([up("a"), down("b", 3)]) == nil)
    #expect(kind([up("a"), down("b", 4)]) == .reconnecting)
    #expect(kind([up("a"), down("b", 14)]) == .reconnecting)
    #expect(kind([up("a"), down("b", 15)]) == .offline(since: now.addingTimeInterval(-15), name: "b"))
}

@Test func theNameIsSaidOnlyWhileAnotherServerAnswers() {
    #expect(kind([down("a", 20), down("b", 30)]) == .offline(since: now.addingTimeInterval(-20), name: nil))
    #expect(kind([up("a"), down("b", 30)], only: "b") == .offline(since: now.addingTimeInterval(-30), name: nil))
}

@Test func whatNeedsThePersonIsSaidAtOnceAndAsAWarning() {
    let token = down("t", 0, .needsToken)
    let notice = connectionNotice([up("a"), token], tailscaleOn: true, now: now)
    #expect(notice?.kind == .needsPerson)
    #expect(notice?.isWarning == true)
    #expect(connectionNotice([up("a"), down("b", 20)], tailscaleOn: true, now: now)?.isWarning == false)
}

@Test func severalProblemsAreOneNoticeAndWhatNeedsThePersonWinsTheColour() {
    let notice = connectionNotice([up("a"), down("b", 20), down("t", 0, .needsToken)], tailscaleOn: true, now: now)
    #expect(notice?.kind == .several)
    #expect(notice?.servers.map(\.id) == ["b", "t"])
    #expect(notice?.isWarning == true)
}

@Test func aScreenOfOneServerSaysOnlyItsOwn() {
    let servers = [down("t", 0, .needsToken), up("a")]
    #expect(kind(servers, only: "a") == nil)
    #expect(kind(servers, only: "t") == .needsPerson)
}

@Test func tailscaleOffIsSaidOnlyWhenNothingGetsThrough() {
    #expect(kind([down("a", 5), down("b", 40)], tailscaleOn: false) == .tailscaleOff)
    #expect(kind([down("a", 40)], tailscaleOn: false) == .tailscaleOff)
    #expect(kind([down("a", 3)], tailscaleOn: false) == nil)
    #expect(kind([up("x"), down("a", 40)], tailscaleOn: false) == .offline(since: now.addingTimeInterval(-40), name: "a"))
    #expect(kind([down("a", 40), down("t", 0, .needsToken)], tailscaleOn: false) == .several)
    #expect(kind([up("x"), down("a", 40)], only: "a", tailscaleOn: false) == .offline(since: now.addingTimeInterval(-40), name: nil))
}

@Test func theOfflineWordsSayHowLongAgoFromAMinute() {
    let english = Locale(identifier: "en_US")
    func words(_ seconds: TimeInterval) -> String? {
        connectionNotice([down("a", seconds)], tailscaleOn: true, now: now)?.words(now: now, locale: english)
    }
    #expect(words(20) == "Offline")
    #expect(words(120)?.hasPrefix("Offline · ") == true)
    #expect(connectionNotice([up("a"), down("b", 20), down("c", 20)], tailscaleOn: true, now: now)?.words(now: now, locale: english) == "2 hosts need attention")
}

@Test func theTimeAServerStoppedAnsweringOutlivesALookAndEndsWhenItAnswers() {
    let held = now.addingTimeInterval(-30)
    #expect(downSince(nil, reach: .unreachable, now: now) == now)
    #expect(downSince(held, reach: .unreachable, now: now) == held)
    #expect(downSince(held, reach: .reading, now: now) == held)
    #expect(downSince(nil, reach: .reading, now: now) == nil)
    #expect(downSince(held, reach: .connected(version: nil), now: now) == nil)
}

@Test func aRefusalIsNoConnectionFailureUnlessItShutsTheDoor() {
    #expect(isConnectionFailure(ControlError.closed))
    #expect(isConnectionFailure(ControlError.timeout))
    #expect(isConnectionFailure(ControlError.remote(.serverUnauthorized)))
    #expect(isConnectionFailure(ControlError.remote(.serverUnanswered)))
    #expect(isConnectionFailure(ControlError.badLine) == false)
    #expect(isConnectionFailure(ControlError.remote(.folderUnusable)) == false)
}

@Test func aServerThatJustDroppedDoesNotTurnOfflineBackIntoReconnecting() {
    let now = Date()
    let long = ServerTrouble(id: "a", name: "a", standing: .notAnswering(since: nil), downSince: now.addingTimeInterval(-3600))
    let just = ServerTrouble(id: "b", name: "b", standing: .notAnswering(since: nil), downSince: now.addingTimeInterval(-5))
    let notice = connectionNotice([long, just], tailscaleOn: true, now: now)
    #expect(notice?.kind == .offline(since: long.downSince, name: "a") && notice?.servers == [long])
}

@MainActor @Test func comingBackFromTheBackgroundStartsTheTimeOfADownServerOver() async throws {
    let rig = try PhoneRig()
    defer { rig.stop() }
    let box = try #require(rig.hosts.shown.first { $0.name == "build-box" })
    for _ in 0..<6000 where box.downSince == nil { try await Task.sleep(for: .milliseconds(5)) }
    #expect(box.downSince != nil)
    rig.hosts.foreground(false)
    rig.hosts.foreground(true)
    #expect(box.downSince == nil)
}
