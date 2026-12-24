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
    #expect(state.sections.map(\.kind) == [.projects, .repos])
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

// MARK: the list as it is used: the chosen row, Return, what VoiceOver says and the outlines

private let two = [worked("/Users/ana/a", "a", hoursAgo: 5), worked("/Users/ana/b", "b", hoursAgo: 9)]

@Test func theChosenRowStaysWhileItIsListedAndTheDefaultComesBackWhenWhatIsTypedChanges() {
    var highlight = ProjectSheetHighlight()
    let first = list(projects: two, current: "/Users/ana/b")
    // the draft's folder, and it is scrolled to while the person has not moved
    #expect(highlight.listed(first) == "existing:/Users/ana/b" && highlight.moved == false)
    // another host answers late and its row goes above: the chosen one stays, and the list is told to follow it
    let late = list(projects: two, hostName: "This Mac", others: [studio], current: "/Users/ana/b")
    #expect(late.stops.first == "studio|existing:/home/bo/code/infra")
    #expect(highlight.listed(late) == "existing:/Users/ana/b" && highlight.id == "existing:/Users/ana/b")
    // moved: nothing scrolls under the person, and the row is still theirs
    #expect(highlight.move(-1, in: late) && highlight.id == "existing:/Users/ana/a" && highlight.moved)
    #expect(highlight.listed(late) == nil && highlight.projectsRead(first) == nil && highlight.id == "existing:/Users/ana/a")
    // gone from the list: the default
    highlight.listed(list(projects: [two[1]]))
    #expect(highlight.id == "existing:/Users/ana/b")
    highlight.typed(list("a", projects: two))
    #expect(highlight.id == "existing:/Users/ana/a" && highlight.moved == false)
}

@Test func theDraftsFolderTakesTheHighlightWhenItsProjectsAreFirstRead() {
    var highlight = ProjectSheetHighlight()
    highlight.listed(list(projects: [], repos: myRepos, current: "/Users/ana/b"))
    #expect(highlight.id == "repo:ana/encaja")
    let read = list(projects: two, repos: myRepos, current: "/Users/ana/b")
    #expect(highlight.listed(read) == "repo:ana/encaja")
    #expect(highlight.projectsRead(read) == "existing:/Users/ana/b")
}

@Test func theArrowsStopAtTheEndsReachShowAllAndDoNothingWithNoRows() {
    var highlight = ProjectSheetHighlight()
    let repos = (1...6).map { AvailableRepo(name: "ana/r\($0)") }
    let state = list(projects: [two[0]], repos: repos)
    #expect(highlight.move(-1, in: state) && highlight.id == state.stops.last && highlight.id == ProjectSheetState.showAllStop)
    #expect(highlight.move(1, in: state) && highlight.id == ProjectSheetState.showAllStop)
    var fresh = ProjectSheetHighlight()
    #expect(fresh.move(1, in: state) && fresh.id == state.stops.first)
    #expect(fresh.move(1, in: list("zzz", projects: two)) == false && fresh.id == state.stops.first)
}

@Test func returnTakesTheChosenRowElseTheDefaultElseWhatTheEmptyListOffers() {
    let repos = (1...6).map { AvailableRepo(name: "ana/r\($0)") }
    let state = list(projects: two, repos: repos)
    #expect(state.onReturn(highlighted: ProjectSheetState.showAllStop) == .showAll)
    #expect(state.onReturn(highlighted: "existing:/Users/ana/b") == .activate(state.items[1]))
    #expect(state.onReturn(highlighted: nil) == .activate(state.items[0]) && state.onReturn(highlighted: "gone") == .activate(state.items[0]))
    #expect(list(projects: []).onReturn(highlighted: nil) == .openFolder)
    #expect(list("zzz", projects: two).onReturn(highlighted: nil) == .newProject("zzz"))
    #expect(list("z z", projects: two).onReturn(highlighted: nil) == .clearSearch)
    #expect(list("zzz", projects: two, known: false).onReturn(highlighted: nil) == .nothing)
}

@Test func voiceOverIsToldTheRowTheArrowsReach() {
    let repos = (1...6).map { AvailableRepo(name: "ana/r\($0)") }
    let state = list(projects: two, repos: repos)
    func said(_ stop: String) -> String? { state.spoken(stop, bundle: english.bundle, locale: english.locale) }
    #expect(said("existing:/Users/ana/a") == state.items[0].accessibilityLabel(bundle: english.bundle, locale: english.locale))
    #expect(said(ProjectSheetState.showAllStop) == "Show all 6 repositories" && said("gone") == nil)
    #expect(state.spoken(ProjectSheetState.showAllStop, bundle: spanish.bundle, locale: spanish.locale) == "Ver los 6 repositorios")
}

@Test func aRepositoryRowSaysWhichHostClonesItWhenSeveralAreListed() {
    let several = list(projects: [], repos: myRepos, hostName: "Mac mini", others: [studio])
    let repo = several.items.first { $0.kind.isRepository }
    #expect(repo?.hostName == "Mac mini" && repo?.accessibilityLabel(bundle: english.bundle, locale: english.locale).contains("Mac mini") == true)
    #expect(list("acme/new", projects: [], hostName: "Mac mini").items.first?.hostName == "Mac mini")
    #expect(list(projects: [], repos: myRepos).items.allSatisfy { $0.hostName == nil })
}

@Test func changeIsOfferedOnlyWhereACloneCanBePutElsewhere() {
    let settings = list(mode: .settings, projects: two, repos: [AvailableRepo(name: "acme/web")])
    #expect(settings.items.compactMap(\.movableClone).map(\.repo) == ["acme/web"])
    #expect(settings.items.last?.movableClone?.parent == "/Users/ana/Carrier/projects")
    #expect(list(projects: two, repos: [AvailableRepo(name: "acme/web")]).items.allSatisfy { $0.movableClone == nil })
}

@Test func theOutlinesKeepThePlaceOfWhatIsStillBeingRead() {
    let none = list(projects: [], known: false, loading: true)
    #expect(none.outlinesProjects(pending: true) && none.outlinesProjects(pending: false) == false)
    #expect(none.showsGithub(loading: true) && none.outlinesRepositories(loading: true, read: 0))
    // projects already listed need none, and a typed path waits for nothing
    #expect(list(projects: two).outlinesProjects(pending: true) == false)
    let path = list("~/x", projects: [], known: false, loading: true)
    #expect(path.outlinesProjects(pending: true) == false && path.showsGithub(loading: true) == false && path.outlinesRepositories(loading: true, read: 0) == false)
    // repositories are kept and only a project matches what is typed: the group stays with its spinner while pages load, with no outline under it
    let projectOnly = list("a", projects: [two[0]], repos: [AvailableRepo(name: "x/y")], loading: true)
    #expect(projectOnly.showsGithub(loading: true) && projectOnly.outlinesRepositories(loading: true, read: 1) == false)
    #expect(projectOnly.showsGithub(loading: false) == false)
    // nothing at all for what is typed: rows in outline while more are on their way
    #expect(list("zzz", projects: two, repos: myRepos, loading: true).outlinesRepositories(loading: true, read: 3))
    #expect(list(projects: two, repos: myRepos).showsGithub(loading: false) && list(projects: two, repos: myRepos).outlinesRepositories(loading: true, read: 3) == false)
}
