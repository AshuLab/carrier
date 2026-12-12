import Foundation
import Testing
@testable import CarrierCore

// Which hosts the shared Add project / New session sheet talks to (docs/adr/server/0080), and the host a sidebar group's + starts on.

private let mac = ServerChoice.thisMacID

@Test func addProjectIsThisMacsAndNeverOffersListsOrActsOnAnotherHostWhateverHostsTheAppHolds() {
    for draft in [nil, "b", mac] {
        let hosts = projectSheetHosts(mode: .settings, draftHost: draft, hosts: [mac, "b", "c"], showAll: true)
        #expect(hosts.acts == mac && hosts.offered.isEmpty && hosts.listed.isEmpty && hosts.showsHostSelect == false)
    }
}

@Test func newSessionActsOnTheDraftsHostOffersEveryHostAndListsTheOthersWhenAsked() {
    let hosts = projectSheetHosts(mode: .newSession, draftHost: "b", hosts: [mac, "b", "c"], showAll: false)
    #expect(hosts.acts == "b" && hosts.offered == [mac, "b", "c"] && hosts.listed.isEmpty && hosts.showsHostSelect)
    #expect(projectSheetHosts(mode: .newSession, draftHost: "b", hosts: [mac, "b", "c"], showAll: true).listed == [mac, "c"])
    // no draft yet: This Mac
    #expect(projectSheetHosts(mode: .newSession, draftHost: nil, hosts: [mac], showAll: false).acts == mac)
}

private func labels(_ statuses: [String: HostStatus]) -> [HostLabel] {
    [mac, "b", "c"].map { HostLabel(id: $0, name: $0, status: statuses[$0] ?? .connected) }
}

private func group(_ host: String) -> [SessionRow] {
    [SessionRow(id: "s", host: host, title: "t", workspace: "w", agent: "Claude", state: .idle, updatedAt: Date(timeIntervalSince1970: 0), archived: false)]
}

@Test func theSidebarPlusOfAGroupStartsOnItsHostForEveryHostThatAnswers() {
    let hosts = labels([:])
    for host in [mac, "b", "c"] { #expect(hostForNewSession(in: group(host), hosts: hosts) == host) }
}

@Test func theSidebarPlusIsOffForAHostThatDoesNotAnswerAndOnForTheOthers() {
    let hosts = labels(["b": .notAnswering])
    #expect(hostForNewSession(in: group("b"), hosts: hosts) == nil)
    #expect(hostForNewSession(in: group("c"), hosts: hosts) == "c" && hostForNewSession(in: group(mac), hosts: hosts) == mac)
    // an empty group, or a host the list does not know, has none
    #expect(hostForNewSession(in: [], hosts: hosts) == nil && hostForNewSession(in: group("ghost"), hosts: hosts) == nil)
}
