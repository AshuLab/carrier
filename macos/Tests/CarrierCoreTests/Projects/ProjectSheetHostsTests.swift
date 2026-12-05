import Foundation
import Testing
@testable import CarrierCore

// The sheet lists the projects of every host: each host's rows under its own id, so two hosts with a folder of the same path are two rows.

private func state(_ projects: [ProjectRow], query: String = "") -> ProjectSheetState {
    projectSheetState(mode: .newSession, query: query, projects: projects, home: "/Users/ana", bundle: english.bundle, locale: english.locale)
}

@Test func theProjectsOfAnotherHostAreItsOwnRowsEvenWhenAFolderHasTheSamePath() {
    let own = state([ProjectRow(path: "/Users/ana/work/web", name: "web", repo: "acme/web")])
    let theirs = state([ProjectRow(path: "/Users/ana/work/web", name: "web", repo: "acme/web")])
    let merged = own.appending(ProjectSheetSection.projects(of: "host-b", in: theirs))
    #expect(merged.items.count == 2)
    #expect(Set(merged.items.map(\.id)).count == 2)
    #expect(merged.items.map(\.host) == [nil, "host-b"])
    #expect(merged.items[1].path == "/Users/ana/work/web")
}

@Test func onlyTheProjectsOfAnotherHostAreListedNotATypedPathNorRepositories() {
    let github = ProjectSheetGithub(defaultParent: "/p")
    var known = github
    known.repos = [AvailableRepo(name: "acme/api", isPrivate: false, about: nil)]
    let theirs = projectSheetState(mode: .newSession, query: "", projects: [ProjectRow(path: "/w/web", name: "web", repo: nil)], github: known, home: "/", bundle: english.bundle, locale: english.locale)
    let sections = ProjectSheetSection.projects(of: "b", in: theirs)
    #expect(sections.map(\.id) == ["b|projects"])
    #expect(sections.allSatisfy { $0.host == "b" && $0.items.allSatisfy { $0.host == "b" } })
}

@Test func theRowsOfTheHostTheSheetActsOnHaveNoHost() {
    #expect(state([ProjectRow(path: "/w/web", name: "web", repo: nil)]).items.allSatisfy { $0.host == nil })
}
