import Foundation
import Testing

@testable import CarrierCore

// The iPhone's tab bar and its Remote Hosts and Projects tabs: when the Remote Hosts icon carries the amber dot, and each project's sessions.

@Test func theServersIconCarriesTheDotWhenAnyServerNeedsThePerson() {
    #expect(serversNeedAttention([]) == false)
    #expect(serversNeedAttention([.connected(version: "1"), .checking]) == false)
    #expect(serversNeedAttention([.notAnswering(since: nil), .sessionsDown]) == false)
    for problem in [ServerStanding.needsToken, .blocked, .needsUpdate(.appOlder)] {
        #expect(serversNeedAttention([.connected(version: nil), problem]))
    }
}

private func project(_ name: String, path: String? = nil) -> ProjectRow { ProjectRow(path: path ?? "/p/\(name)", name: name, repo: nil) }

private func session(_ id: String, host: String, base: String, state: SessionState = .idle, archived: Bool = false) -> SessionRow {
    SessionRow(id: id, host: host, title: id, workspace: "w", agent: "claude", state: state, updatedAt: Date(timeIntervalSince1970: 1000), archived: archived, base: base)
}

@Test func aProjectCountsTheActiveSessionsOfItsServerInItsFolder() {
    let hosts = [
        PickerHost(id: "a", name: "Studio", answers: true, rows: [project("carrier"), project("api", path: "~/api")], home: "/Users/dev"),
        PickerHost(id: "b", name: "Box", answers: true, rows: [project("carrier")]),
    ]
    let sections = pickerSections(hosts, bundle: english.bundle, locale: english.locale)
    let counts = projectCounts(sections, sessions: [
        session("1", host: "a", base: "/p/carrier"), session("2", host: "a", base: "/p/carrier/", state: .waiting), session("3", host: "a", base: "/p/carrier", archived: true),
        // the same folder on another server is another project, and `~` is the host's home
        session("4", host: "b", base: "/p/carrier", state: .waiting), session("5", host: "a", base: "/Users/dev/api"),
    ])
    #expect(counts == ["a/p/carrier": 2, "a~/api": 1, "b/p/carrier": 1])
    // the list a project opens is made of the same sessions
    let own = sections[0].projects.first { $0.row.name == "carrier" }!
    #expect(sessionsOfProject(own, in: [session("1", host: "a", base: "/p/carrier"), session("4", host: "b", base: "/p/carrier"), session("3", host: "a", base: "/p/carrier", archived: true)]).map(\.id) == ["1"])
}
