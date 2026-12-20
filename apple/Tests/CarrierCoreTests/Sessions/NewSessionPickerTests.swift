import Foundation
import Testing
@testable import CarrierCore

// The project picker of the phone's new session: which projects of which servers it offers, in what order, and what a server that cannot be picked says.

private func project(_ name: String, hidden: Bool = false, status: ProjectStatus = .ready, ago: TimeInterval? = nil, repo: String? = nil, tags: [String] = []) -> ProjectRow {
    ProjectRow(path: "/p/\(name)", name: name, repo: repo, hidden: hidden, status: status, tags: tags, lastActive: ago.map { Date(timeIntervalSince1970: 10_000 - $0) })
}

private func sections(_ hosts: [PickerHost], query: String = "") -> [PickerSection] { pickerSections(hosts, query: query, bundle: english.bundle, locale: english.locale) }

@Test func aServerThatAnswersListsItsProjectsTheMostRecentFirstAndLeavesOutWhatCannotBeOpened() {
    let rows = [
        project("alpha"), project("beta", ago: 100), project("gamma", ago: 10), project("hidden", hidden: true), project("gone", status: .notFound),
        ProjectRow(clone: ProjectClone(repo: "acme/cloning", folder: "/p/cloning", state: .cloning, progress: "10%")),
    ]
    let section = sections([PickerHost(id: "a", name: "Studio", icon: .desktop, answers: true, rows: rows)])[0]
    #expect(section.projects.map(\.row.name) == ["gamma", "beta", "alpha"])
    #expect(section.status == "3 projects" && section.note == nil && section.loading == false && section.answers)
    #expect(section.projects.allSatisfy { $0.host == "a" && $0.hostName == "Studio" })
}

@Test func aServerThatDoesNotAnswerIsListedWithItsStateAndNoProjectsToPick() {
    let section = sections([PickerHost(id: "a", name: "Box", answers: false, rows: [project("alpha")])])[0]
    #expect(section.projects.isEmpty && section.answers == false && section.status == "Not answering")
}

@Test func aServerReadForTheFirstTimeIsLoadingAndOneThatCouldNotGiveItsProjectsSaysWhy() {
    let loading = sections([PickerHost(id: "a", name: "Studio", answers: true, loaded: false)])[0]
    #expect(loading.loading && loading.status == "Reading projects…" && loading.projects.isEmpty)
    let failed = sections([PickerHost(id: "a", name: "Studio", answers: true, rows: [project("alpha")], problem: "projects.json is not valid")])[0]
    #expect(failed.projects.isEmpty && failed.note == "projects.json is not valid" && failed.status == "Could not read its projects")
    let none = sections([PickerHost(id: "a", name: "Studio", answers: true)])[0]
    #expect(none.note == "No projects on this server yet." && none.status == "0 projects")
}

@Test func theSearchMatchesNameRepositoryAndTagAcrossServersAndSaysWhenNothingMatches() {
    let hosts = [
        PickerHost(id: "a", name: "Studio", answers: true, rows: [project("alpha", repo: "acme/api"), project("beta", tags: ["swift"])]),
        PickerHost(id: "b", name: "Work", answers: true, rows: [project("gamma")]),
    ]
    #expect(sections(hosts, query: "acme").map { $0.projects.map(\.row.name) } == [["alpha"], []])
    #expect(sections(hosts, query: "SWIFT").map { $0.projects.map(\.row.name) } == [["beta"], []])
    let none = sections(hosts, query: "zzz")
    #expect(none.allSatisfy { $0.projects.isEmpty && $0.note == "No project matches your search." })
}

@Test func theRecentProjectsAreTheLatestWorkedInAcrossTheServersThatAnswerAndAtMostThree() {
    let all = sections([
        PickerHost(id: "a", name: "Studio", answers: true, rows: [project("a1", ago: 500), project("a2", ago: 50), project("never")]),
        PickerHost(id: "b", name: "Work", answers: true, rows: [project("b1", ago: 300), project("b2", ago: 5)]),
        PickerHost(id: "c", name: "Box", answers: false, rows: [project("c1", ago: 1)]),
    ])
    #expect(recentProjects(all).map(\.row.name) == ["b2", "a2", "b1"])
    #expect(recentProjects(all, limit: 1).map(\.row.name) == ["b2"])
    // none worked in yet (or no server answers): nothing is offered
    let none = sections([PickerHost(id: "a", name: "Studio", answers: true, rows: [project("never")]), PickerHost(id: "c", name: "Box", answers: false, rows: [project("c1", ago: 1)])])
    #expect(recentProjects(none).isEmpty)
}

@Test func theSameFolderOnTwoServersAreTwoProjectsEachOnItsOwnServer() {
    let hosts = [PickerHost(id: "a", name: "Studio", answers: true, rows: [project("web")]), PickerHost(id: "b", name: "Work", answers: true, rows: [project("web")])]
    let ids = sections(hosts).flatMap(\.projects).map(\.id)
    #expect(Set(ids).count == 2)
}

@Test func thePickerTextIsInSpanishToo() {
    let spanishSections = pickerSections([PickerHost(id: "a", name: "Box", answers: false), PickerHost(id: "b", name: "Studio", answers: true)], bundle: spanish.bundle, locale: spanish.locale)
    #expect(spanishSections[0].status == "Sin respuesta" && spanishSections[1].note == "Aún no hay proyectos en este servidor.")
}
