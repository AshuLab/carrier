import Foundation
import Testing
@testable import CarrierCore

private let head = #"{"running":true,"listen":{"host":"127.0.0.1","port":47770},"tokenFile":"/t","tailscale":{"installed":false}"#
private func decoded(_ rest: String) throws -> ServerShareStatus { try #require(decodeServerShare(Data((head + rest + "}").utf8))) }

@Test func theDevicesOfTheStatusAreReadConnectedFirstAndTheBlockedApart() throws {
    let status = try decoded(#","devices":[{"id":"a","name":"phone","dnsName":"phone.t.ts.net","address":"100.1.1.1","os":"iOS","token":false,"connectedAt":1000,"lastSeenAt":2000},{"id":"b","name":"box","dnsName":null,"address":null,"os":null,"token":true,"connectedAt":null,"lastSeenAt":500},{"id":"tunnel","name":"","dnsName":null,"address":null,"os":null,"token":true,"connectedAt":1500,"lastSeenAt":2000}],"blocked":[{"id":"c","name":"old","address":null,"blockedAt":1}]"#)
    #expect(status.connectedDevices.map(\.id) == ["tunnel", "a"] && status.recentDevices.map(\.id) == ["b"])
    #expect(status.blocked == [.init(id: "c", name: "old")])
    #expect(status.devicesProblem() == nil && status.showsDevices)
    #expect(status.devices?.map(\.icon) == [.phone, .desktop, .squareTerminal])
    #expect(status.with(startup: .init(installed: true)).devices?.count == 3)
}

@Test func aCarrierThatDoesNotSayWhoConnectsAndAListThatCannotBeReadAreToldApart() throws {
    #expect(try decoded("").devicesProblem(bundle: english.bundle, locale: english.locale)?.hasPrefix("The carrier in use is older") == true)
    #expect(try decoded(#","devices":[],"blocked":null"#).devicesProblem(bundle: spanish.bundle, locale: spanish.locale)?.hasPrefix("No se puede leer la lista") == true)
}

@Test func theDevicesStayInReachWithSharingOffOnlyWhileOneIsBlocked() {
    func off(_ blocked: [ServerShareStatus.BlockedDevice]) -> ServerShareStatus { ServerShareStatus(running: false, listen: nil, tokenFile: "", tailscale: .init(installed: false), devices: [], blocked: blocked) }
    #expect(off([]).showsDevices == false && off([.init(id: "a", name: "a")]).showsDevices)
}

@Test func aDeviceSaysHowItGotInAndSinceWhen() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let phone = ServerShareStatus.Device(id: "a", name: "phone", connectedAt: (1_000_000 - 300) * 1000, lastSeenAt: 1_000_000_000)
    #expect(phone.detail(now: now, bundle: english.bundle, locale: english.locale).hasPrefix("Your Tailscale account · connected 5"))
    #expect(phone.detail(now: now, bundle: spanish.bundle, locale: spanish.locale).hasPrefix("Tu cuenta de Tailscale · conectado hace 5"))
    let tunnel = ServerShareStatus.Device(id: "tunnel", name: "", token: true, lastSeenAt: (1_000_000 - 7200) * 1000)
    #expect(tunnel.title(bundle: english.bundle, locale: english.locale) == "SSH tunnel")
    #expect(tunnel.detail(now: now, bundle: english.bundle, locale: english.locale).hasPrefix("With the token · last seen 2"))
    // the one that has the token could come back another way
    #expect(tunnel.blockMessage(bundle: english.bundle, locale: english.locale).contains("regenerate the token") && phone.blockMessage(bundle: english.bundle, locale: english.locale).contains("remove it from Tailscale"))
}
