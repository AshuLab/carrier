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

@Test func theServerCodeOfTheStatusIsDecodedAndAbsentOnLoopback() throws {
    let link = "carrier://server?url=ws://mac-casa.tail1234.ts.net:47770&id=i"
    let json = #"{"running":true,"listen":{"host":"100.101.102.103","port":47770},"serverId":"i","tokenFile":"/t","tailscale":{"installed":false},"code":{"address":"mac-casa.tail1234.ts.net:47770","link":"\#(link)"}}"#
    let code = try #require(decodeServerShare(Data(json.utf8))?.code)
    #expect(code == .init(address: "mac-casa.tail1234.ts.net:47770", link: link))
    #expect(ServerCode(link: code.link) == ServerCode(url: "ws://" + code.address, id: "i"))
    let loopback = try #require(decodeServerShare(Data(#"{"running":true,"listen":{"host":"127.0.0.1","port":47770},"tokenFile":"/t","tailscale":{"installed":false},"code":null}"#.utf8)))
    #expect(loopback.code == nil)
}

@Test func theServerListensOnTailscaleWhenItRunsAndOnLoopbackOtherwise() {
    #expect(serverShareListen(running) == "100.101.102.103:47770")
    #expect(serverShareListen(.init(installed: true, state: "NeedsLogin", ips: ["100.1.1.1"], dnsName: nil)) == "127.0.0.1:47770")
    #expect(serverShareListen(.init(installed: false)) == "127.0.0.1:47770")
}

@Test func turningTheServerOnLeavesListenOutWhenTheLoginJobDecidesWhereItListens() {
    #expect(serverShareStartArguments(status(running: false)) == ["start", "--listen", "100.101.102.103:47770"])
    let withJob = ServerShareStatus(running: false, listen: nil, startup: .init(installed: true, loaded: true), tokenFile: "/c/server.token", tailscale: running)
    #expect(serverShareStartArguments(withJob) == ["start"])
}

@Test func theAddressIsTheTailnetNameWhenItListensThereAndTheListenAddressOtherwise() {
    #expect(serverShareAddress(status(running: true)) == "mac-casa.tail1234.ts.net:47770")
    #expect(serverShareAddress(status(running: true, host: "127.0.0.1")) == "127.0.0.1:47770")
    #expect(serverShareAddress(status(running: false)) == nil)
}

@Test func theSSHLineForwardsTheOtherDevicesPortToWhereTheServerListens() {
    #expect(serverShareSSHCommand(user: "ana", host: "mac-casa.tail1234.ts.net", listen: .init(host: "127.0.0.1", port: 47770)) == "ssh -N -L 47771:127.0.0.1:47770 ana@mac-casa.tail1234.ts.net")
    #expect(serverShareSSHCommand(user: "ana", host: "Mac.local", listen: .init(host: "100.101.102.103", port: 47770)) == "ssh -N -L 47771:100.101.102.103:47770 ana@Mac.local")
}

@Test func tailscaleIsSaidByItsState() {
    #expect(ServerShareTailscale(.init(installed: false)) == .notInstalled)
    #expect(ServerShareTailscale(.init(installed: true, state: "NeedsLogin")) == .signedOut)
    #expect(ServerShareTailscale(.init(installed: true, state: "Stopped")) == .stopped)
    #expect(ServerShareTailscale(running) == .running)
}

@Test func theCommandIsNilWhileCarrierIsMissing() {
    let settings = SetupSettings()
    #expect(serverShareCommand(settings: settings, carrier: nil, environment: [:], arguments: ["status"]) == nil)
}

private func installed(running isRunning: Bool, tailscale: ServerShareStatus.Tailscale = running) -> ServerShareStatus {
    ServerShareStatus(running: isRunning, listen: isRunning ? .init(host: "100.101.102.103", port: 47770) : nil, startup: .init(installed: true, loaded: true), tokenFile: "/c/server.token", tailscale: tailscale)
}

@Test func theStartupAnswerAndTheTimeTheServerBeganAreDecoded() throws {
    let json = #"{"running":true,"listen":{"host":"127.0.0.1","port":47770},"pid":7,"startedAt":1796496547000,"serverId":"abc","version":"0.27.0","startup":{"installed":true,"loaded":true},"tokenFile":"/c/server.token","tailscale":{"installed":false}}"#
    let decoded = try #require(decodeServerShare(Data(json.utf8)))
    #expect(decoded.startup == .init(installed: true, loaded: true) && decoded.pid == 7 && decoded.startedAt == 1_796_496_547_000 && decoded.serverId == "abc" && decoded.version == "0.27.0")
    let older = try #require(decodeServerShare(Data(#"{"running":false,"listen":null,"tokenFile":"/t","tailscale":{"installed":false}}"#.utf8)))
    #expect(older.startup == nil)
}

@Test func theStartupRowSaysOffOnWaitingForTailscaleOrNotRunning() {
    #expect(ServerStartupState(status(running: true)) == .off)
    #expect(ServerStartupState(installed(running: true)) == .on)
    #expect(ServerStartupState(installed(running: false)) == .notRunning)
    #expect(ServerStartupState(installed(running: false, tailscale: .init(installed: true, state: "Stopped"))) == .waitingForTailscale)
    #expect(ServerStartupState(installed(running: false, tailscale: .init(installed: false))) == .notRunning)
}

@Test func theLoginJobListensOnTailscaleWhateverItsAddressIsWhenTailscaleIsHereAndOnLoopbackOtherwise() {
    #expect(serverStartupListen(running) == "tailscale:47770")
    #expect(serverStartupListen(.init(installed: true, state: "Stopped")) == "tailscale:47770")
    #expect(serverStartupListen(.init(installed: false)) == "127.0.0.1:47770")
}

@Test func theUptimeSaysHowLongAndSinceWhen() {
    let locale = Locale(identifier: "en_US")
    let start = Date(timeIntervalSince1970: 1_000_000)
    let now = start.addingTimeInterval(3 * 3600 + 12 * 60 + 30)
    let text = serverUptime(since: start, now: now, locale: locale)
    #expect(text.hasPrefix("Running for 3h 12m, since ") || text.hasPrefix("Running for 3 hr, 12 min, since "))
    #expect(serverUptime(since: start, now: start.addingTimeInterval(20), locale: locale).hasPrefix("Running for less than a minute, since "))
    // on another day, "since" says which
    #expect(serverUptime(since: start, now: start.addingTimeInterval(2 * 86400), locale: locale).contains("Jan"))
    #expect(serverUptime(since: start, now: start.addingTimeInterval(20), locale: locale).contains("Jan") == false)
}

@Test func theDetailsGiveTheProcessTheAddressTheIdAndTheLogOnlyWhileItRuns() throws {
    let text = try #require(serverDetailsText(ServerShareStatus(running: true, listen: .init(host: "127.0.0.1", port: 47770), pid: 7, serverId: "abc", version: "0.27.0", tokenFile: "/c/server.token", tailscale: running)))
    #expect(text == "Process 7 · version 0.27.0\nListening on 127.0.0.1:47770\nServer id abc\nLog: /c/server/logs/server.log")
    #expect(serverDetailsText(status(running: false)) == nil)
}

@Test func theSSHHostsAreTheBonjourNameTheLocalAddressAndTheTailnetNameWithoutRepeats() {
    #expect(serverShareSSHHosts(localName: "Mac-Studio", lanAddress: "192.168.86.112", tailnetName: "mac.tail1.ts.net") == ["Mac-Studio.local", "192.168.86.112", "mac.tail1.ts.net"])
    #expect(serverShareSSHHosts(localName: "Mac-Studio.local", lanAddress: nil, tailnetName: nil) == ["Mac-Studio.local"])
    #expect(serverShareSSHHosts(localName: nil, lanAddress: "192.168.86.112", tailnetName: "192.168.86.112") == ["192.168.86.112"])
    #expect(serverShareSSHHosts(localName: "", lanAddress: nil, tailnetName: nil).isEmpty)
}

@Test func theTunnelTakesItsOwnPortAndTheTestCommandUsesIt() {
    #expect(serverSSHLocalPort != 47770 && serverShareSSHAddress == "127.0.0.1:47771")
    #expect(serverShareTestCommand(token: "abc") == "curl -i --oauth2-bearer abc http://127.0.0.1:47771/info")
}

@Test func onlyAnAddressOfTheLocalNetworkIsOneToGiveForSSH() {
    for address in ["192.168.86.112", "10.0.0.5", "172.16.3.4"] { #expect(isLANAddress(address), Comment(rawValue: address)) }
    for address in ["127.0.0.1", "169.254.1.2", "100.108.58.59", "100.64.0.1", "nope", "1.2.3"] { #expect(isLANAddress(address) == false, Comment(rawValue: address)) }
}

@Test func aLoginJobOfAnotherCarrierIsInstalledAgainUnlessItsServerIsWorkingForAPerson() throws {
    let stale = try #require(decodeServerShare(Data(#"{"running":false,"listen":null,"startup":{"installed":true,"loaded":true,"current":false},"tokenFile":"/t","tailscale":{"installed":false}}"#.utf8)))
    #expect(stale.startup == ServerShareStatus.Startup(installed: true, loaded: true, current: false))
    #expect(serverJobNeedsInstall(stale, working: true)) // its server is down, so nothing is working on it
    let up = ServerShareStatus(running: true, listen: nil, startup: .init(installed: true, loaded: true, current: false), tokenFile: "/t", tailscale: stale.tailscale)
    #expect(serverJobNeedsInstall(up, working: false))
    #expect(serverJobNeedsInstall(up, working: true) == false)
    // the app's own carrier, no job, or a carrier too old to say: nothing to do
    #expect(serverJobNeedsInstall(up.with(startup: .init(installed: true, loaded: true, current: true)), working: false) == false)
    #expect(serverJobNeedsInstall(up.with(startup: .init(installed: false)), working: false) == false)
    #expect(serverJobNeedsInstall(up.with(startup: .init(installed: true, loaded: true)), working: false) == false)
}
