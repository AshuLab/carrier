import Foundation
import Testing

@testable import CarrierCore

// The iPhone's tab bar and its Servers and Projects tabs: when the Servers icon carries the amber dot, the summary line, and each project's sessions with how many need the person.

@Test func theServersIconCarriesTheDotWhenAnyServerNeedsThePerson() {
    #expect(serversNeedAttention([]) == false)
    #expect(serversNeedAttention([.connected(version: "1"), .checking]) == false)
    for problem in [ServerStanding.notAnswering(since: nil), .needsToken, .needsUpdate(.appOlder), .sessionsDown] {
        #expect(serversNeedAttention([.connected(version: nil), problem]))
    }
}

@Test func theServersSummaryCountsEachKindOfProblemAndLeavesOutWhatNobodyHas() {
    func line(_ standings: [ServerStanding]) -> String { serversSummary(standings, bundle: english.bundle, locale: english.locale) }
    #expect(line([.connected(version: nil)]) == "1 server")
    #expect(line([.connected(version: nil), .connected(version: nil), .notAnswering(since: nil), .needsToken]) == "4 servers · 1 not answering · 1 needs a token")
    #expect(line([.sessionsDown, .notAnswering(since: nil), .needsToken, .needsToken, .needsUpdate(.carrierOlder)]) == "5 servers · 2 not answering · 2 need a token · 1 needs an update")
}

private func project(_ name: String, path: String? = nil) -> ProjectRow { ProjectRow(path: path ?? "/p/\(name)", name: name, repo: nil) }

private func session(_ id: String, host: String, base: String, state: SessionState = .idle, archived: Bool = false) -> SessionRow {
    SessionRow(id: id, host: host, title: id, workspace: "w", agent: "claude", state: state, updatedAt: Date(timeIntervalSince1970: 1000), archived: archived, base: base)
}

@Test func aProjectCountsTheActiveSessionsOfItsServerInItsFolderAndHowManyNeedThePerson() {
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
    #expect(counts["a/p/carrier"] == ProjectCounts(sessions: 2, needYou: 1))
    #expect(counts["a~/api"] == ProjectCounts(sessions: 1, needYou: 0))
    #expect(counts["b/p/carrier"] == ProjectCounts(sessions: 1, needYou: 1))
}

@Test func theProjectsSubtitleCountsTheProjectsListedAndTheServers() {
    let hosts = [
        PickerHost(id: "a", name: "Studio", answers: true, rows: [project("x"), project("y")]),
        PickerHost(id: "b", name: "Box", answers: false, rows: [project("z")]),
    ]
    #expect(projectsSubtitle(pickerSections(hosts, bundle: english.bundle, locale: english.locale), bundle: english.bundle, locale: english.locale) == "2 projects · 2 servers")
}
