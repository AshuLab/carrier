import Foundation
import Testing
@testable import CarrierCore

private let running = ServerShareStatus.Tailscale(installed: true, state: "Running", ips: ["100.101.102.103"], dnsName: "mac-casa.tail1234.ts.net")

private func status(running isRunning: Bool, host: String = "100.101.102.103", tailscale: ServerShareStatus.Tailscale = running) -> ServerShareStatus {
    ServerShareStatus(running: isRunning, listen: isRunning ? .init(host: host, port: 47770) : nil, tokenFile: "/c/server.token", tailscale: tailscale)
}

@Test func theAnswerOfServerStatusIsDecodedWithTailscale() throws {
    let json = #"{"running":true,"listen":{"host":"100.101.102.103","port":47770},"pid":7,"startedAt":1,"serverId":"i","version":"0.27.0","tokenFile":"/c/server.token","idFile":"/c/server.id","tailscale":{"installed":true,"state":"Running","ips":["100.101.102.103"],"dnsName":"mac-casa.tail1234.ts.net"}}"#
    let decoded = try #require(decodeServerShare(Data(json.utf8)))
    #expect(decoded.running && decoded.listen == .init(host: "100.101.102.103", port: 47770) && decoded.tailscale == running)
    let off = try #require(decodeServerShare(Data(#"{"running":false,"listen":null,"tokenFile":"/t","tailscale":{"installed":false}}"#.utf8)))
    #expect(off.running == false && off.tailscale.installed == false && off.tailscale.address == nil)
    #expect(decodeServerShare(Data("nope".utf8)) == nil)
}

@Test func theServerListensOnTailscaleWhenItRunsAndOnLoopbackOtherwise() {
    #expect(serverShareListen(running) == "100.101.102.103:47770")
    #expect(serverShareListen(.init(installed: true, state: "NeedsLogin", ips: ["100.1.1.1"], dnsName: nil)) == "127.0.0.1:47770")
    #expect(serverShareListen(.init(installed: false)) == "127.0.0.1:47770")
}

@Test func theAddressIsTheTailnetNameWhenItListensThereAndTheListenAddressOtherwise() {
    #expect(serverShareAddress(status(running: true)) == "mac-casa.tail1234.ts.net:47770")
    #expect(serverShareAddress(status(running: true, host: "127.0.0.1")) == "127.0.0.1:47770")
    #expect(serverShareAddress(status(running: false)) == nil)
}

@Test func theSSHLineForwardsTheOtherDevicesPortToWhereTheServerListens() {
    #expect(serverShareSSHCommand(user: "ana", host: "mac-casa.tail1234.ts.net", listen: .init(host: "127.0.0.1", port: 47770)) == "ssh -N -L 47770:127.0.0.1:47770 ana@mac-casa.tail1234.ts.net")
    #expect(serverShareSSHCommand(user: "ana", host: "Mac.local", listen: .init(host: "100.101.102.103", port: 47770)) == "ssh -N -L 47770:100.101.102.103:47770 ana@Mac.local")
}

@Test func tailscaleIsSaidByItsState() {
    #expect(ServerShareTailscale(.init(installed: false)) == .notInstalled)
    #expect(ServerShareTailscale(.init(installed: true, state: "NeedsLogin")) == .signedOut)
    #expect(ServerShareTailscale(.init(installed: true, state: "Stopped")) == .stopped)
    #expect(ServerShareTailscale(running) == .running(name: "mac-casa.tail1234.ts.net"))
}

@Test func theCommandIsNilWhileCarrierIsMissing() {
    let settings = SetupSettings()
    #expect(serverShareCommand(settings: settings, carrier: nil, environment: [:], arguments: ["status"]) == nil)
}
