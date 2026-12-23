import Foundation
import Testing
@testable import CarrierCore

// MARK: the list: every host together, the current folder, the first repositories and the empty states

private let listNow = Date(timeIntervalSince1970: 1_800_000_000)

private func github(_ repos: [AvailableRepo]) -> ProjectSheetGithub {
    var known = ProjectSheetGithub(defaultParent: "/Users/ana/Carrier/projects")
    known.repos = repos
    known.now = listNow
    return known
}

private let myRepos = [AvailableRepo(name: "ana/encaja"), AvailableRepo(name: "acme/web"), AvailableRepo(name: "acme/api")]

private func worked(_ path: String, _ name: String, hoursAgo: Double?, pinned: Bool = false) -> ProjectRow {
    var row = ProjectRow(path: path, name: name, repo: nil, pinned: pinned)
    row.lastActive = hoursAgo.map { listNow.addingTimeInterval(-$0 * 3600) }
    return row
}

private func list(
    _ query: String = "", mode: ProjectSheetMode = .newSession, projects: [ProjectRow], repos: [AvailableRepo] = [], hostName: String? = nil, others: [ProjectSheetHost] = [],
    current: String? = nil, all: Bool = false, known: Bool = true, loading: Bool = false, offersScratch: Bool = false
) -> ProjectSheetState {
    var listing = github(repos)
    listing.loading = loading
    return projectSheetState(
        mode: mode, query: query, projects: projects, github: listing, home: "/Users/ana", hostName: hostName, others: others, current: current, allRepositories: all, projectsKnown: known,
        offersScratch: offersScratch, now: listNow, time: TimeFormat(style: .relative, locale: english.locale), bundle: english.bundle, locale: english.locale)
}

private let studio = ProjectSheetHost(id: "studio", name: "Studio", home: "/home/bo", projects: [worked("/home/bo/code/infra", "infra", hoursAgo: 2)])

@Test func theProjectsOfEveryHostAreOneSectionPinnedFirstThenLastActiveThenNameAboveTheRepositories() {
    let mine = [worked("/Users/ana/skills", "skills", hoursAgo: 72), worked("/Users/ana/b", "b", hoursAgo: nil), worked("/Users/ana/a", "a", hoursAgo: nil), worked("/Users/ana/old", "old", hoursAgo: 900, pinned: true), worked("/Users/ana/carrier", "carrier", hoursAgo: 1)]
    let state = list(projects: mine, repos: myRepos, hostName: "This Mac", others: [studio])
    #expect(state.sections.map(\.id) == ["projects", "repos"])
    let rows = state.sections[0].items
    #expect(rows.map(\.title) == ["old", "carrier", "infra", "skills", "a", "b"])
    #expect(rows.map(\.hostName) == ["This Mac", "This Mac", "Studio", "This Mac", "This Mac", "This Mac"])
    #expect(rows[2].host == "studio" && rows[1].host == nil && rows[2].id == "studio|existing:/home/bo/code/infra")
    #expect(rows[2].detail == "local · ~/code/infra" && rows[2].trailing == "2h")
    #expect(rows[1].status == "Works in ~/carrier on This Mac" && rows[2].status == "Works in ~/code/infra on Studio")
    // one host: no row says one
    let alone = list(projects: mine)
    #expect(alone.items.allSatisfy { $0.hostName == nil } && alone.items[1].status == "Works in ~/carrier")
    // the query reaches the other hosts too
    #expect(list("infra", projects: mine, hostName: "This Mac", others: [studio]).items.map(\.title) == ["infra"])
}

@Test func theDraftsFolderIsMarkedCurrentAndIsTheDefaultRowUntilSomethingIsTyped() {
    let mine = [worked("/Users/ana/new", "new", hoursAgo: 1), worked("/Users/ana/carrier", "carrier", hoursAgo: 5)]
    let state = list(projects: mine, current: "~/carrier/")
    #expect(state.items.map(\.isCurrent) == [false, true])
    #expect(state.defaultResult?.title == "carrier" && state.firstResult?.title == "new")
    #expect(state.defaultResult?.accessibilityLabel(bundle: english.bundle, locale: english.locale).hasPrefix("carrier, Current, ") == true)
    #expect(list("new", projects: mine, current: "/Users/ana/carrier").defaultResult?.title == "new")
    #expect(list(mode: .settings, projects: mine, current: "/Users/ana/carrier").items.allSatisfy { $0.isCurrent == false })
    // the same folder on another host is not the draft's
    let same = ProjectSheetHost(id: "s", name: "S", home: "/Users/ana", projects: [mine[1]])
    #expect(list(projects: [], others: [same], current: "/Users/ana/carrier").items.first?.isCurrent == false)
}

@Test func withNothingTypedTheFirstFourRepositoriesAreListedAndShowAllFollowsThem() {
    let repos = (1...6).map { AvailableRepo(name: "ana/r\($0)") }
    let mine = [worked("/Users/ana/a", "a", hoursAgo: 1)]
    let few = list(projects: mine, repos: repos)
    #expect(few.sections[1].items.map(\.title) == ["ana/r1", "ana/r2", "ana/r3", "ana/r4"] && few.allRepositoriesCount == 6)
    #expect(few.stops == few.items.map(\.id) + [ProjectSheetState.showAllStop])
    for state in [list(projects: mine, repos: repos, all: true), list("ana", projects: mine, repos: repos), list(projects: [], repos: repos)] {
        #expect(state.items.filter { $0.kind.isRepository }.count == 6 && state.allRepositoriesCount == nil && state.stops == state.items.map(\.id))
    }
    // while the projects are not all known, the list is not opened for lack of them
    #expect(list(projects: [], repos: repos, known: false).allRepositoriesCount == 6)
}

@Test func theStatusLineSaysWhatChoosingARowWillDo() {
    let gone = ProjectRow(path: "/Users/ana/gone", name: "gone", repo: nil, status: .notFound)
    let mine = [gone, worked("/Users/ana/a", "a", hoursAgo: 1)]
    let new = list(projects: mine, repos: [AvailableRepo(name: "acme/web")])
    #expect(new.items.map(\.status) == ["Works in ~/a", "The folder is no longer at ~/gone", "Cloned into ~/Carrier/projects/acme/web when you send the first message"])
    let settings = list(mode: .settings, projects: mine, repos: [AvailableRepo(name: "acme/web")])
    #expect(settings.items.map(\.status) == ["Already a project", "The folder is no longer at ~/gone", "Clones into ~/Carrier/projects/acme/web"])
    #expect(list("~/x", projects: []).items[0].status == "Works in ~/x")
    #expect(list("~/x", mode: .settings, projects: []).items[0].status == "Adds ~/x as a project")
}

@Test func theScratchButtonIsOfferedOnlyInNewSessionAndIsNoRow() {
    let state = list(projects: [], offersScratch: true)
    #expect(state.offersScratch && state.items.isEmpty)
    #expect(list(mode: .settings, projects: [], offersScratch: true).offersScratch == false)
    #expect(list(projects: []).offersScratch == false)
}

@Test func typingTheStartOfScratchsNameListsItFirstAndOffersNoProjectOfThatName() {
    let mine = [worked("/Users/ana/scripts", "scripts", hoursAgo: 1)]
    for query in ["s", "Scra", "scratch"] {
        let state = list(query, projects: mine, offersScratch: true)
        #expect(state.defaultResult?.kind == .scratch && state.stops.first == "scratch" && state.empty == nil, Comment(rawValue: query))
    }
    let alone = list("scratch", projects: mine, offersScratch: true)
    #expect(alone.items.map(\.title) == ["Scratch"] && alone.items[0].actionTitle == "Use" && alone.items[0].status == alone.items[0].detail && alone.items[0].kind.detailIsPath == false)
    // a letter inside the name, a path, a host without it and Add project list no Scratch
    for state in [
        list("cr", projects: mine, offersScratch: true), list("~/scratch", projects: mine, offersScratch: true), list("scratch", projects: mine),
        list("scratch", mode: .settings, projects: mine, offersScratch: true),
    ] { #expect(state.items.contains { $0.kind == .scratch } == false) }
}

@Test func aHostThatCannotBeReadDoesNotHideWhatTheOthersSayIsNotThere() {
    #expect(projectSheetKnowsProjects([true]))
    #expect(projectSheetKnowsProjects([true, false]) && projectSheetKnowsProjects([false, true]))
    // one still to answer, or none that did
    #expect(projectSheetKnowsProjects([true, nil]) == false && projectSheetKnowsProjects([nil]) == false)
    #expect(projectSheetKnowsProjects([false]) == false && projectSheetKnowsProjects([false, false]) == false)
}

@Test func theEmptyStatesAreNoProjectsNothingAtAllAndNothingMatches() {
    let mine = [worked("/Users/ana/a", "a", hoursAgo: 1)]
    #expect(list(projects: mine).empty == nil)
    #expect(list(projects: [], repos: myRepos).empty == .noProjects)
    #expect(list(projects: []).empty == .nothing)
    // repositories still being read, or a host still being asked: nothing is said to be missing
    #expect(list(projects: [], loading: true).empty == .noProjects)
    #expect(list(projects: [], known: false).empty == nil)
    #expect(list("zzz", projects: mine, loading: true).empty == nil)
    // a page of repositories is in and more are on the way: a later one may match
    #expect(list("zzz", projects: mine, repos: myRepos, loading: true).empty == nil)
    #expect(list("zzz", projects: mine, known: false).empty == nil)
    #expect(list("zzz", projects: mine).empty == .noMatch(newProjectName: "zzz"))
    #expect(list("z z", projects: mine).empty == .noMatch(newProjectName: nil))
    // a typed path, a pasted repository and another host's project are answers
    #expect(list("~/zzz", projects: []).empty == nil && list("acme/zzz", projects: []).empty == nil)
    #expect(list(projects: [], others: [studio]).empty == nil && list("infra", projects: [], others: [studio]).empty == nil)
    #expect(ProjectSheetEmpty.nothing.title(bundle: english.bundle, locale: english.locale) == "No projects yet")
    #expect(ProjectSheetEmpty.noProjects.line(mode: .settings, bundle: english.bundle, locale: english.locale) == "Open a folder, start a new one or clone a repository below.")
}

@MainActor @Test func theRowsOfAModelSayWhenASessionLastWorkedInThem() {
    let model = ProjectsModel(host: CloneHost(), isLocal: { true }, name: { "Mac" })
    model.rows = [ProjectRow(path: "/w/a", name: "a", repo: nil)]
    let session = SessionRow(id: "s", host: "h", title: "t", workspace: "a", agent: "Claude", state: .idle, updatedAt: listNow, archived: false, base: "/w/a/")
    #expect(model.sheetRows(sessions: [session]).map(\.lastActive) == [listNow])
}
