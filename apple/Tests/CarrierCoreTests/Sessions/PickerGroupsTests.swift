import Foundation
import Testing

@testable import CarrierCore

// The rows of the phone's project picker: the same repository on several servers is one.

private func project(_ path: String, repo: String? = nil, ago: TimeInterval? = nil, pinned: Bool = false) -> ProjectRow {
    ProjectRow(path: path, name: projectFolderName(path), repo: repo, pinned: pinned, lastActive: ago.map { Date(timeIntervalSince1970: 10_000 - $0) })
}

private func sections(_ hosts: [PickerHost], query: String = "") -> [PickerSection] { pickerSections(hosts, query: query, bundle: english.bundle, locale: english.locale) }

private func server(_ id: String, _ rows: [ProjectRow], answers: Bool = true) -> PickerHost { PickerHost(id: id, name: id.uppercased(), answers: answers, rows: rows) }

/// Each row as `server:path` of its places.
private func drawn(_ groups: [ProjectGroup]) -> [[String]] { groups.map { $0.places.map { "\($0.host):\($0.row.path)" } } }

@Test func theSameRepositoryOnSeveralServersIsOneRowWhereTheLatestUsedComesFirstAndItsCaseDoesNotMatter() throws {
    let groups = pickerGroups(sections([
        server("a", [project("/a/web", repo: "Acme/Web", ago: 500), project("/a/api", repo: "acme/api", ago: 100)]),
        server("b", [project("/b/site", repo: "acme/web", ago: 5)]),
        server("c", [project("/c/web", repo: "ACME/WEB")]),
    ]))
    #expect(drawn(groups) == [["b:/b/site", "a:/a/web", "c:/c/web"], ["a:/a/api"]])
    let web = try #require(groups.first)
    #expect(web.latest.host == "b" && web.place(on: "a")?.row.path == "/a/web" && web.place(on: "d") == nil)
}

@Test func aSecondCloneOnAServerAndAFolderWithNoRepositoryAreRowsOfTheirOwn() {
    let groups = pickerGroups(sections([
        server("a", [project("/a/web", repo: "acme/web", ago: 10), project("/a/web-2", repo: "acme/web", ago: 20), project("/a/notes", ago: 30)]),
        server("b", [project("/b/web", repo: "acme/web", ago: 40), project("/b/notes", ago: 50)]),
    ]))
    #expect(drawn(groups) == [["a:/a/web", "b:/b/web"], ["a:/a/web-2"], ["a:/a/notes"], ["b:/b/notes"]])
    #expect(Set(groups.map(\.id)).count == 4)
}

@Test func theRowsKeepTheListsOrderNarrowingLeavesOneFolderEachAndAServerThatDoesNotAnswerHasNoPlace() {
    let all = sections([
        server("a", [project("/a/old", repo: "acme/old", ago: 900), project("/a/kept", repo: "acme/kept", ago: 800, pinned: true)]),
        server("b", [project("/b/kept", repo: "acme/kept", ago: 1), project("/b/new", repo: "acme/new", ago: 50)]),
        server("down", [project("/d/new", repo: "acme/new", ago: 2)], answers: false),
    ])
    // the pinned row is first and still says where it was used last
    #expect(drawn(pickerGroups(all)) == [["b:/b/kept", "a:/a/kept"], ["b:/b/new"], ["a:/a/old"]])
    #expect(drawn(pickerGroups(all, server: "a")) == [["a:/a/kept"], ["a:/a/old"]])
}
