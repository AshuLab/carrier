import Foundation
import Testing

@testable import CarrierCore

// What the Servers view says of each server's state (story 5): the reach of its connection, and what a look at its /info found.

private let info = ServerInfo(protocolVersion: 3, serverId: "id", version: "0.36.0")

@Test func aStateIsTheReachOfTheConnectionAndAProtocolMismatchTakesOverIt() {
    let since = Date(timeIntervalSince1970: 1000)
    func status(_ reach: HostReach, _ check: ServerCheck? = nil) -> ServerStanding { ServerStanding(reach: reach, check: check, since: since) }
    #expect(status(.reading) == .checking)
    #expect(status(.connected(version: "0.36.0"), .answered(info)) == .connected(version: "0.36.0"))
    #expect(status(.unreachable) == .notAnswering(since: since))
    #expect(status(.refused, .needsToken) == .needsToken)
    #expect(status(.blocked) == .blocked)
    #expect(status(.sessionsDown) == .sessionsDown)
    // a server on another protocol answers its hello, but the app does not talk to it: the look says which side to update
    #expect(status(.connected(version: "0.29.0"), .differentVersion(.carrierOlder, nil)) == .needsUpdate(.carrierOlder))
    #expect(status(.connected(version: "9.0.0"), .differentVersion(.appOlder, info)) == .needsUpdate(.appOlder))
    // a look that failed says nothing against the connection
    #expect(status(.connected(version: nil), .noAnswer) == .connected(version: nil))
}

@Test func theTimeIsAskedForOnlyWhenTheServerDoesNotAnswer() {
    var asked = false
    func since() -> Date? { asked = true; return nil }
    _ = ServerStanding(reach: .connected(version: nil), check: nil, since: since())
    #expect(asked == false)
    _ = ServerStanding(reach: .unreachable, check: nil, since: since())
    #expect(asked)
}

@Test func onlyAStateThePersonCanActOnNeedsAttention() {
    #expect(ServerStanding.checking.needsAttention == false)
    #expect(ServerStanding.connected(version: nil).needsAttention == false)
    for status in [ServerStanding.notAnswering(since: nil), .needsToken, .blocked, .needsUpdate(.carrierOlder), .needsUpdate(.appOlder), .sessionsDown] { #expect(status.needsAttention) }
}

@Test func theWordsSayHowLongAgoTheServerStoppedAnswering() {
    let now = Date(timeIntervalSince1970: 100_000)
    let ago = ServerStanding.notAnswering(since: now.addingTimeInterval(-180)).words(now: now, locale: Locale(identifier: "en"))
    #expect(ago == "Not answering · 3 min ago")
    #expect(ServerStanding.notAnswering(since: nil).words(now: now, locale: Locale(identifier: "en")) == "Not answering")
    #expect(ServerStanding.needsUpdate(.appOlder).words(locale: Locale(identifier: "en")) == "This app needs an update")
    #expect(ServerStanding.needsUpdate(.carrierOlder).words(locale: Locale(identifier: "en")) == "Server needs an update")
    #expect(ServerStanding.needsToken.words(bundle: Copy.bundle("es"), locale: Locale(identifier: "es")) == "Necesita un token")
    #expect(ServerStanding.blocked.words(bundle: Copy.bundle("es"), locale: Locale(identifier: "es")) == "Este servidor bloqueó este dispositivo")
}
