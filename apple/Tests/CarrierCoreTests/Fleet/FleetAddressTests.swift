import Foundation
import Testing

@testable import CarrierCore

// What the Mac app's own addresses can say. Any web page or app opens them, so most of this is what is refused.

private let scheme = "dev.ashulab.carrier"

@Suite struct FleetAddressTests {
    private func read(_ text: String) -> FleetAddress? { URL(string: text).flatMap { FleetAddress($0, scheme: scheme) } }

    @Test func eachAddressIsReadBackToWhatItNames() throws {
        for address in [FleetAddress.home, .epic(repo: "acme/tienda-web", issue: 128), .pullRequest(repo: "acme_corp/tienda.web_2", issue: 1)] {
            let url = try #require(address.url(scheme: scheme))
            #expect(FleetAddress(url, scheme: scheme) == address)
        }
        #expect(FleetAddress.epic(repo: "acme/web", issue: 128).url(scheme: scheme)?.absoluteString == "dev.ashulab.carrier://epic/acme/web/128")
        #expect(FleetAddress.pullRequest(repo: "acme/web", issue: 128).url(scheme: scheme)?.absoluteString == "dev.ashulab.carrier://pull/acme/web/128")
        #expect(FleetAddress.home.url(scheme: scheme)?.absoluteString == "dev.ashulab.carrier://fleet")
    }

    @Test(arguments: [
        "", "epic", "epic/", "epic/acme/web", "epic/acme/web/", "epic/acme/128", "/epic/acme/web/128", "epic//acme/web/128", "epic/acme/web/128/", "epic/acme/web/128/resume", "fleet/", "fleet/stop", "Fleet", "EPIC/acme/web/128",
        "stop", "resume/acme/web/128", "session/1", "settings", "server?url=ws://evil.example:1&id=1",
        "epic/acme/web/0", "epic/acme/web/-1", "epic/acme/web/+1", "epic/acme/web/0128", "epic/acme/web/1e3", "epic/acme/web/12.8", "epic/acme/web/1234567890", "epic/acme/web/99999999999999999999999", "epic/acme/web/%31", "epic/acme/web/١٢",
        "epic/../web/1", "epic/acme/../1", "epic/./web/1", "epic/%2e%2e/web/1", "epic/acme%2Fweb/x/1", "epic/acme/web%00/1", "epic/acme/web%0A/1", "epic/ac me/web/1", "epic/acmé/web/1", "epic/acme/w:eb/1", "epic/acme/$(ls)/1",
        "epic/acme/web/128?answer=yes", "epic/acme/web/128?", "epic/acme/web/128#resume", "epic/acme/web/128#", "user@epic/acme/web/128", "user:secret@epic/acme/web/128", "epic:80/acme/web/128",
        "pull/https://evil.example/1", "pull/evil.example/1", "pull/acme/web/128?url=https://evil.example", "https://evil.example",
    ]) func anythingElseIsNoAddress(rest: String) {
        #expect(read("\(scheme)://\(rest)") == nil)
    }

    @Test func aLongOneIsRefused() {
        let name = String(repeating: "a", count: 100)
        #expect(read("\(scheme)://epic/\(name)/\(name)/1") == .epic(repo: "\(name)/\(name)", issue: 1))
        #expect(read("\(scheme)://epic/\(name)a/web/1") == nil)
        #expect(read("\(scheme)://epic/acme/\(String(repeating: "a", count: 1_000_000))/1") == nil)
    }

    @Test(arguments: [
        "dev.ashulab.carrier.dev://epic/acme/web/128", "dev.ashulab.carrier.ios://epic/acme/web/128", "carrier://epic/acme/web/128", "https://epic/acme/web/128", "file:///epic/acme/web/128",
        "dev.ashulab.carrier:epic/acme/web/128", "dev.ashulab.carrier:///epic/acme/web/128", "epic/acme/web/128",
    ]) func anotherAppsAddressIsNotOurs(text: String) {
        #expect(read(text) == nil)
    }

    @Test func carrierAndCarrierDevDoNotReadEachOthers() throws {
        let release = FleetAddress.scheme(ofBundle: "dev.ashulab.carrier"), dev = FleetAddress.scheme(ofBundle: "dev.ashulab.carrier.dev")
        let url = try #require(FleetAddress.home.url(scheme: release)), devUrl = try #require(FleetAddress.home.url(scheme: dev))
        #expect(FleetAddress(url, scheme: dev) == nil)
        #expect(FleetAddress(devUrl, scheme: release) == nil)
        // the extension makes the ones of the app it is inside of
        #expect(FleetAddress.scheme(ofBundle: "dev.ashulab.carrier.fleet-activity") == release)
        #expect(FleetAddress.scheme(ofBundle: "dev.ashulab.carrier.dev.fleet-activity") == dev)
    }

    @Test func aProcessWithNoIdentifierHasNoAddresses() throws {
        #expect(FleetAddress.scheme(ofBundle: nil) == "")
        #expect(FleetAddress.home.url(scheme: "") == nil)
        #expect(FleetAddress(try #require(URL(string: "://fleet") ?? URL(string: "fleet")), scheme: "") == nil)
    }

    @Test func whatCannotBeSaidInAnAddressHasNone() {
        for repo in ["", "web", "acme/web/x", "../web", "acme/wéb", "acme/web?x", "acme/" + String(repeating: "a", count: 101)] {
            #expect(FleetAddress.epic(repo: repo, issue: 1).url(scheme: scheme) == nil)
        }
        #expect(FleetAddress.epic(repo: "acme/web", issue: 0).url(scheme: scheme) == nil)
    }

    // MARK: where it leads

    @Test func anEpicOpensOnlyWhenTheAppListsIt() throws {
        let snapshot = try fleetSnapshot([stoppedEpic("timeout")], queue: [["repo": "acme/web", "issue": 5]], done: [doneEpic(at: 1)])
        func lands(_ address: FleetAddress?) -> FleetDestination { fleetDestination(address, in: snapshot) }
        #expect(lands(.epic(repo: "acme/tienda-web", issue: 128)) == .epic(EpicRef(repo: "acme/tienda-web", issue: 128)))
        #expect(lands(.epic(repo: "acme/tienda-web", issue: 130)) == .epic(EpicRef(repo: "acme/tienda-web", issue: 130)))
        #expect(lands(.epic(repo: "acme/web", issue: 5)) == .epic(EpicRef(repo: "acme/web", issue: 5)))
        #expect(lands(.home) == .fleet)
        for unknown in [nil, .epic(repo: "acme/tienda-web", issue: 1), .epic(repo: "evil/tienda-web", issue: 128), .pullRequest(repo: "evil/tienda-web", issue: 130)] as [FleetAddress?] {
            #expect(lands(unknown) == .window)
        }
        #expect(fleetDestination(.epic(repo: "acme/tienda-web", issue: 128), in: nil) == .window)
    }

    /// The number in the address is the epic's: the pull request's is the engine's.
    @Test func thePullRequestIsTheOneTheEngineSaid() throws {
        let address = FleetAddress.pullRequest(repo: "acme/tienda-web", issue: 130)
        #expect(fleetDestination(address, in: try fleetSnapshot([], done: [doneEpic(at: 1)])) == .browser(try #require(URL(string: "https://github.com/acme/tienda-web/pull/131"))))
        let epic = FleetDestination.epic(EpicRef(repo: "acme/tienda-web", issue: 130))
        #expect(fleetDestination(address, in: try fleetSnapshot([], done: [doneEpic(at: 1, ["prNumber": NSNull()])])) == epic)
        // it went back to work
        #expect(fleetDestination(address, in: try fleetSnapshot([fleetEpic(["issue": 130])])) == epic)
    }
}
