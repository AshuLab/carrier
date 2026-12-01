import Foundation
import Testing
@testable import CarrierCore

// The shared Add project sheet's pure model: the projects and repositories, filtering, path recognition, duplicates, the first result, and drops.

private func makeRow(_ path: String, name: String? = nil, repo: String? = nil) -> ProjectRow {
    ProjectRow(path: path, name: name ?? projectFolderName(path), customName: name, repo: repo)
}

@Test func emptyQueryListsTheProjectsThenTheRepositoriesThatAreNotProjectsAndNoFolderUsedLately() {
    let home = "/Users/ana"
    let projects = [
        makeRow("/Users/ana/work/carrier", name: "Carrier", repo: "acme/carrier"),
        makeRow("/Users/ana/notes", name: "Notes"),
    ]
    var known = github(myRepos + [AvailableRepo(name: "acme/carrier", isPrivate: false, pushedAt: nil)])
    known.now = Date(timeIntervalSince1970: 1_800_000_000)

    for mode in [ProjectSheetMode.settings, .newSession] {
        let state = projectSheetState(mode: mode, query: "", projects: projects, github: known, home: home, bundle: english.bundle, locale: english.locale)
        #expect(state.sections.map(\.title) == ["Projects", "Your repositories"], Comment(rawValue: "\(mode)"))
        #expect(state.sections[0].items.map(\.title) == ["Carrier", "Notes"])
        #expect(state.sections[0].items.map(\.actionTitle) == ["Use", "Use"])
        // the repository that is a project is among the projects and never among the repositories
        #expect(state.sections[1].items.map(\.title) == ["ana/encaja", "acme/web", "acme/api"])
        #expect(state.items.contains { $0.title == "acme/carrier" } == false)
        #expect(state.firstResult?.path == "/Users/ana/work/carrier")
    }
}

@Test func aRepositoryThatIsAProjectIsNeverAmongTheRepositoriesWhateverTheFormOfItsAddress() {
    let known = github([
        AvailableRepo(name: "Acme/Web", isPrivate: false, pushedAt: nil), AvailableRepo(name: "acme/api", isPrivate: false, pushedAt: nil), AvailableRepo(name: "acme/old", isPrivate: false, pushedAt: nil),
    ])
    // the projects name their origin as the clone has it, in any form of the address; a hidden project is still the project of its repository
    let projects = [
        makeRow("/w/web", name: "Web", repo: "https://github.com/ACME/web.git"),
        makeRow("/w/api", name: "Api", repo: "git@github.com:acme/api"),
        ProjectRow(path: "/w/old", name: "Old", repo: "acme/old", hidden: true),
    ]
    let state = projectSheetState(mode: .settings, query: "", projects: projects, github: known, home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(state.sections.map(\.title) == ["Projects"])
    #expect(state.items.map(\.title) == ["Web", "Api"])
    // a hidden project is not shown, and its repository is not offered as another one
    #expect(state.items.contains { $0.title == "Old" || $0.title == "acme/old" } == false)
}

@Test func aProjectRowIsATileATitleAndOneLineWithTheRepositoryOrLocalAndTheFolderSoTwoWithOneNameDiffer() {
    let projects = [
        ProjectRow(path: "/Users/ana/work/web", name: "web", repo: "acme/web", iconColor: .teal),
        ProjectRow(path: "/Users/ana/old/web", name: "web", repo: nil),
    ]
    let state = projectSheetState(mode: .settings, query: "", projects: projects, home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(state.items.map(\.title) == ["web", "web"])
    #expect(state.items.map(\.detail) == ["acme/web · ~/work/web", "local · ~/old/web"])
    #expect(state.items[0].tile == projects[0].tile)
    // typing the folder tells them apart too
    #expect(projectSheetState(mode: .settings, query: "old", projects: projects, home: "/Users/ana", bundle: english.bundle, locale: english.locale).items.map(\.detail) == ["local · ~/old/web"])
}

@Test func aProjectRowSaysWhatItTakesAndWhenItWasLastUsedAndARepositoryWhenItWasPushedAndOffersClone() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var measured = makeRow("/Users/ana/web", name: "Web", repo: "acme/web")
    measured.diskBytes = 1_200_000_000
    measured.lastActive = now.addingTimeInterval(-3 * 86_400)
    var sized = makeRow("/Users/ana/api", name: "Api")
    sized.diskBytes = 75_000_000
    var used = makeRow("/Users/ana/docs", name: "Docs")
    used.lastActive = now.addingTimeInterval(-2 * 3600)
    let unknown = makeRow("/Users/ana/new", name: "New")
    var known = github([AvailableRepo(name: "ana/encaja", isPrivate: false, pushedAt: "2027-01-14T07:20:00Z")])
    known.now = now
    let time = TimeFormat(style: .relative, locale: english.locale)
    let state = projectSheetState(mode: .settings, query: "", projects: [measured, sized, used, unknown], github: known, home: "/Users/ana", now: now, time: time, bundle: english.bundle, locale: english.locale)
    #expect(state.sections[0].items.map(\.trailing) == ["1.2 GB · 3d", "75 MB", "2h", ""])
    let repo = state.sections[1].items[0]
    #expect(repo.trailing == "pushed yesterday" && repo.actionTitle == "Clone…")
}

@Test func aHiddenProjectDoesNotAppearInTheSheetInEitherMode() {
    let shown = makeRow("/Users/ana/web", name: "Web")
    let hidden = ProjectRow(path: "/Users/ana/old", name: "Old", repo: nil, hidden: true)
    for mode in [ProjectSheetMode.settings, .newSession] {
        for query in ["", "old"] {
            let state = projectSheetState(mode: mode, query: query, projects: [shown, hidden], home: "/Users/ana", bundle: english.bundle, locale: english.locale)
            #expect(state.items.contains { $0.title == "Old" } == false, Comment(rawValue: "\(mode) \(query)"))
        }
    }
}

@Test func typingFiltersTheProjectsByNameFolderOrRepositoryAndNothingMatchingLeavesNothing() {
    let projects = [makeRow("/Users/ana/work/carrier", name: "Carrier"), makeRow("/Users/ana/client/api", name: "Api", repo: "acme/api")]
    func titles(_ query: String) -> [String] { projectSheetState(mode: .settings, query: query, projects: projects, home: "/Users/ana", bundle: english.bundle, locale: english.locale).items.map(\.title) }
    #expect(titles(" API ") == ["Api"] && titles("work") == ["Carrier"] && titles("acme") == ["Api"])
    let none = projectSheetState(mode: .settings, query: "missing", projects: projects, home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(none.sections.isEmpty && none.items.isEmpty && none.firstResult == nil)
}

@Test func pathStartingWithTildeOrSlashShowsAddFolderAsFirstResult() {
    let home = "/Users/ana"

    let tilde = projectSheetState(mode: .settings, query: "~/work/new-app/", projects: [], home: home, bundle: english.bundle, locale: english.locale)
    #expect(tilde.firstResult?.kind == .addPath(path: "/Users/ana/work/new-app"))
    #expect(tilde.firstResult?.title == "new-app")
    #expect(tilde.firstResult?.detail == "~/work/new-app")
    #expect(tilde.firstResult?.actionTitle == "Add as project")

    let absolute = projectSheetState(mode: .settings, query: "/srv/code/demo", projects: [], home: home, bundle: english.bundle, locale: english.locale)
    #expect(absolute.firstResult?.kind == .addPath(path: "/srv/code/demo"))
    #expect(absolute.firstResult?.title == "demo")
    #expect(absolute.firstResult?.detail == "/srv/code/demo")
    #expect(absolute.firstResult?.actionTitle == "Add as project")
    // in a new session it is a plan, not an add
    let planned = projectSheetState(mode: .newSession, query: "/srv/code/demo", projects: [], home: home, bundle: english.bundle, locale: english.locale)
    #expect(planned.firstResult?.actionTitle == "Use this folder")

    let homeRoot = projectSheetState(mode: .settings, query: "~", projects: [], home: home, bundle: english.bundle, locale: english.locale)
    #expect(homeRoot.firstResult?.kind == .addPath(path: "/Users/ana"))
    #expect(homeRoot.firstResult?.detail == "~")
}

@Test func typedPathMatchingAnExistingProjectShowsAlreadyAProjectWithItsFolderAndUse() {
    let home = "/Users/ana"
    let existing = makeRow("~/work/carrier", name: "Carrier App")

    for typed in ["/Users/ana/work/carrier", "/Users/ana/work/carrier/", "~/work/carrier"] {
        let state = projectSheetState(mode: .settings, query: typed, projects: [existing], home: home, bundle: english.bundle, locale: english.locale)
        #expect(state.firstResult?.kind == .existingProject(existing), Comment(rawValue: typed))
        #expect(state.firstResult?.title == "Carrier App")
        #expect(state.firstResult?.detail == "Already a project · ~/work/carrier")
        #expect(state.firstResult?.actionTitle == "Use")
    }
}

@MainActor @Test func droppingFoldersAndFilesAddsValidOnesAndRefusesInvalidWithReason() async throws {
    let root = NSTemporaryDirectory() + "sheet-drop-\(UUID().uuidString)"
    let carrier = root + "/carrier"
    let folderA = root + "/a"
    let folderB = root + "/b"
    let filePath = root + "/notes.txt"
    defer { try? FileManager.default.removeItem(atPath: root) }

    let fm = FileManager.default
    try fm.createDirectory(atPath: carrier + "/engine", withIntermediateDirectories: true)
    try fm.createDirectory(atPath: folderA, withIntermediateDirectories: true)
    try fm.createDirectory(atPath: folderB, withIntermediateDirectories: true)
    try Data("hi".utf8).write(to: URL(fileURLWithPath: filePath))

    let model = ProjectsModel(host: CloneHost(writing: carrier), file: ProjectsFile(folder: carrier)) { _ in nil }
    model.reload()

    // Single dropped file is refused with its reason and writes nothing.
    let fileDrop = await applyDroppedProjectPaths([filePath]) { path in
        (await model.add(folder: path), model.failure)
    }
    #expect(fileDrop == .refused("That path is not a folder"))
    #expect(model.rows.isEmpty)

    // Single dropped folder inside Carrier's own folder is refused with its reason.
    let ownDrop = await applyDroppedProjectPaths([carrier + "/engine"]) { path in
        (await model.add(folder: path), model.failure)
    }
    if case .refused(let reason) = ownDrop {
        #expect(reason.contains("Carrier's own engine folder"))
    } else {
        Issue.record("Expected refusal for Carrier's own folder")
    }
    #expect(model.rows.isEmpty)

    // Single valid folder adds with origin added and opens it.
    let singleValid = await applyDroppedProjectPaths([folderA]) { path in
        (await model.add(folder: path), model.failure)
    }
    #expect(singleValid == .open(folderA))
    #expect(model.rows.map(\.path) == [folderA])
    #expect(try ProjectsFile(folder: carrier).read().first?.origin == "added")

    // Dropping an existing project opens it without duplicating.
    let duplicateDrop = await applyDroppedProjectPaths([folderA]) { path in
        (await model.add(folder: path), model.failure)
    }
    #expect(duplicateDrop == .open(folderA))
    #expect(model.rows.count == 1)

    // Dropping multiple folders adds all and returns addedMultiple.
    let multiValid = await applyDroppedProjectPaths([folderA, folderB]) { path in
        (await model.add(folder: path), model.failure)
    }
    #expect(multiValid == .addedMultiple)
    #expect(model.rows.map(\.path) == [folderA, folderB])

    // Dropping a mix including a file refuses with the reason naming the file.
    let mixed = await applyDroppedProjectPaths([folderA, filePath]) { path in
        (await model.add(folder: path), model.failure)
    }
    if case .refused(let message) = mixed {
        #expect(message.contains("notes.txt") && message.contains("not a folder"))
    } else {
        Issue.record("Expected refusal for mixed drop containing a file")
    }
}

// MARK: cloning from the sheet (docs/specs/projects.md, Scope 4)

private func github(
    _ repos: [AvailableRepo] = [],
    visibility: [String: RepoCheck] = [:],
    chosen: [String: String] = [:],
    canClone: Bool = true,
    problem: String? = nil
) -> ProjectSheetGithub {
    var known = ProjectSheetGithub(defaultParent: "/Users/ana/Carrier/projects")
    known.repos = repos
    known.visibility = visibility
    known.chosenParents = chosen
    known.canClone = canClone
    known.listingProblem = problem
    known.now = Date(timeIntervalSince1970: 1_800_000_000)
    return known
}

private let myRepos = [
    AvailableRepo(name: "ana/encaja", isPrivate: false, pushedAt: "2027-01-14T07:20:00Z", about: "A tiny habit tracker"),
    AvailableRepo(name: "acme/web", isPrivate: true, pushedAt: nil, about: "The marketing site"),
    AvailableRepo(name: "acme/api", isPrivate: true, pushedAt: nil),
]

@Test func aPastedOwnerSlashNameOrGitHubAddressIsACloneResultThatSaysWhereItGoes() {
    let home = "/Users/ana"
    for pasted in ["acme/new-thing", "https://github.com/acme/new-thing", "github.com/acme/new-thing.git", "  https://github.com/acme/new-thing/ "] {
        let state = projectSheetState(mode: .settings, query: pasted, projects: [], github: github(myRepos), home: home, bundle: english.bundle, locale: english.locale)
        let first = state.firstResult
        #expect(first?.kind == .cloneRepo(repo: "acme/new-thing", parent: nil), Comment(rawValue: pasted))
        #expect(first?.title == "acme/new-thing" && first?.actionTitle == "Clone and add" && first?.isEnabled == true)
        #expect(first?.destination == ProjectSheetDestination(line: "Clones into ~/Carrier/projects/acme/new-thing", parent: "/Users/ana/Carrier/projects", isChosen: false))
    }
}

@Test func choosingAFolderForOneCloneChangesItsDestinationAndNotTheDefaultOrTheOtherRepositories() {
    let known = github(myRepos, chosen: ["acme/new-thing": "/Users/ana/work"])
    let chosen = projectSheetState(mode: .settings, query: "acme/new-thing", projects: [], github: known, home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(chosen.firstResult?.kind == .cloneRepo(repo: "acme/new-thing", parent: "/Users/ana/work"))
    #expect(chosen.firstResult?.destination == ProjectSheetDestination(line: "Clones into ~/work/acme/new-thing", parent: "/Users/ana/work", isChosen: true))
    // the default stays for every other repository
    let other = projectSheetState(mode: .settings, query: "acme/other", projects: [], github: known, home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(other.firstResult?.destination?.parent == "/Users/ana/Carrier/projects" && other.firstResult?.destination?.isChosen == false)
}

@Test func theCardOfAPastedRepositoryHasItsTilePublicOrPrivateAndDescriptionWhetherListedOrLookedUp() {
    func first(_ query: String, _ known: ProjectSheetGithub) -> ProjectSheetResult? {
        projectSheetState(mode: .settings, query: query, projects: [], github: known, home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult
    }
    // in the person's listing
    #expect(first("acme/web", github(myRepos))?.chip == "Private" && first("acme/web", github(myRepos))?.detail == "The marketing site")
    #expect(first("ana/encaja", github(myRepos))?.chip == "Public")
    // not listed: what the lookup of GitHub said
    var looked = github(myRepos)
    looked.found["acme/new-thing"] = AvailableRepo(name: "acme/new-thing", isPrivate: false, about: "A new thing")
    #expect(first("acme/new-thing", looked)?.chip == "Public" && first("acme/new-thing", looked)?.detail == "A new thing")
    looked.found["acme/new-thing"] = AvailableRepo(name: "acme/new-thing", isPrivate: true)
    #expect(first("acme/new-thing", looked)?.chip == "Private" && first("acme/new-thing", looked)?.detail == "")
    // nothing known yet: no chip, the destination is still there
    #expect(first("acme/new-thing", github(myRepos))?.chip == nil && first("acme/new-thing", github(myRepos))?.destination != nil)
    // a row of the list is quiet about it: only Private
    #expect(projectSheetState(mode: .settings, query: "habit", projects: [], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale).items[0].chip == nil)
}

@Test func changeOnTheCardChoosesTheFolderOfThatCloneOnlyAndLeavesTheProjectsFolderAlone() {
    var known = github(myRepos)
    known.choose(parent: "/Users/ana/work", for: "Acme/New-Thing")
    #expect(known.defaultParent == "/Users/ana/Carrier/projects")
    #expect(known.chosenParents == ["acme/new-thing": "/Users/ana/work"])
    func destination(_ query: String) -> ProjectSheetDestination? {
        projectSheetState(mode: .settings, query: query, projects: [], github: known, home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult?.destination
    }
    #expect(destination("acme/new-thing")?.parent == "/Users/ana/work")
    #expect(destination("acme/other")?.parent == "/Users/ana/Carrier/projects")
}

@Test func onlyTheCardHasTheAccentActionAndItNamesWhatWillHappenInEachMode() {
    let project = makeRow("/Users/ana/work/web", name: "Web", repo: "acme/web")
    for (mode, clone, folder) in [(ProjectSheetMode.settings, "Clone and add", "Add as project"), (.newSession, "Clone and use", "Use this folder")] {
        func titles(_ query: String) -> [String] {
            projectSheetState(mode: mode, query: query, projects: [project], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale).sections.first { $0.id == "path" }?.items.map(\.actionTitle) ?? []
        }
        #expect(titles("acme/new-thing") == [clone] && titles("/srv/demo") == [folder] && titles("acme/web") == ["Use"] && titles("/Users/ana/work/web") == ["Use"])
        // no query, no card: the list has only quiet row actions
        #expect(titles("").isEmpty)
    }
}

@Test func typingFiltersTheListedRepositoriesByNameOrDescriptionWithTheirDescriptionLastPushAndPrivateChip() {
    let state = projectSheetState(mode: .settings, query: "habit", projects: [], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(state.sections.map(\.title) == ["Your repositories"])
    let row = state.items[0]
    #expect(row.title == "ana/encaja" && row.detail == "A tiny habit tracker" && row.chip == nil)
    #expect(row.trailing == "pushed yesterday")
    #expect(row.kind == .cloneRepo(repo: "ana/encaja", parent: nil) && row.actionTitle == "Clone…")

    let byName = projectSheetState(mode: .settings, query: "acme", projects: [], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(byName.items.map(\.title) == ["acme/web", "acme/api"])
    #expect(byName.items.map(\.chip) == ["Private", "Private"])
    // a typed word that is no address and no repository leaves nothing
    #expect(projectSheetState(mode: .settings, query: "zzz", projects: [], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale).items.isEmpty)
}

@Test func aRepositoryThatIsAlreadyAProjectShowsUseInsteadOfCloneAndIsListedOnlyAmongTheProjects() {
    let project = makeRow("/Users/ana/Carrier/projects/acme/web", name: "Web", repo: "acme/web")
    let typed = projectSheetState(mode: .settings, query: "ACME/web", projects: [project], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(typed.firstResult?.kind == .existingProject(project) && typed.firstResult?.actionTitle == "Use" && typed.firstResult?.detail == "Already a project · ~/Carrier/projects/acme/web")
    let listed = projectSheetState(mode: .settings, query: "acme", projects: [project], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(listed.items.map(\.actionTitle) == ["Use", "Clone…"] && listed.items.map(\.title) == ["Web", "acme/api"])
    // the repository that is pasted is not listed again below
    #expect(typed.items.filter { $0.title.contains("acme/web") || $0.title == "Web" }.count == 1)
}

@Test func aRepositoryTheLoginCannotSeeIsOrangeWithCloneOffAndAListedOneIsNeverChecked() {
    let missing = projectSheetState(mode: .settings, query: "acme/secret", projects: [], github: github(myRepos, visibility: ["acme/secret": .notVisible]), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(missing.firstResult?.problem == "Your GitHub login can't see this repository. Check the name, or sign in with another account.")
    #expect(missing.firstResult?.isEnabled == false)
    // still being checked, or seen: Clone is on
    #expect(projectSheetState(mode: .settings, query: "acme/secret", projects: [], github: github(visibility: ["acme/secret": .checking]), home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult?.isEnabled == true)
    #expect(projectSheetState(mode: .settings, query: "acme/secret", projects: [], github: github(visibility: ["acme/secret": .visible]), home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult?.isEnabled == true)
    // one in the person's own listing is seen by that login, whatever an old check said
    let listed = projectSheetState(mode: .settings, query: "acme/web", projects: [], github: github(myRepos, visibility: ["acme/web": .notVisible]), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(listed.firstResult?.isEnabled == true)
    // the code of the host's refusal tells this one from a failure of gh, whatever the words say
    #expect(isRepoNotVisible(Refusal(code: "github.repoNotFound", params: ["repo": "acme/secret"], text: "other words")))
    #expect(isRepoNotVisible(Refusal(code: "github.notSignedIn", text: "acme/secret was not found, or your GitHub login cannot see it")) == false)
    // no code, no decision: the words are not read
    #expect(isRepoNotVisible(.words("acme/secret was not found, or your GitHub login cannot see it")) == false)
}

@Test func aMissingOrSignedOutGhShowsTheHostsOwnWordsAndCloneIsOff() {
    let words = "gh is not signed in to GitHub; run \"gh auth login\""
    let state = projectSheetState(mode: .settings, query: "acme/secret", projects: [], github: github(visibility: ["acme/secret": .problem(words)], problem: words), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(state.firstResult?.problem == words && state.firstResult?.isEnabled == false)
    #expect(state.notice == words)
}

@Test func aHostWithoutTheProjectsCapabilitySaysItIsOlderAndToRestartIt() {
    let state = projectSheetState(mode: .settings, query: "acme/new-thing", projects: [], github: github(myRepos, canClone: false), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(state.firstResult?.problem == projectsNeedNewerHost && state.firstResult?.isEnabled == false)
    #expect(projectSheetState(mode: .settings, query: "acme", projects: [], github: github(myRepos, canClone: false), home: "/Users/ana", bundle: english.bundle, locale: english.locale).items.allSatisfy { $0.isEnabled == false })
}

@Test func aPathIsNeverTakenForARepositoryAndKeepsItsAddFolderResult() {
    let state = projectSheetState(mode: .settings, query: "~/work/acme/web", projects: [], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(state.firstResult?.kind == .addPath(path: "/Users/ana/work/acme/web"))
    #expect(state.items.contains { $0.kind.isRepository } == false)
}

// MARK: New project… (docs/specs/projects.md, Scope 5)

@Test func theNewProjectFormShowsTheDefaultFolderThenTheOneChosenForThisProject() {
    var form = NewProjectForm(defaultParent: "/Users/ana/Carrier/projects")
    #expect(form.folder == "/Users/ana/Carrier/projects/local/<name>")
    #expect(form.destinationLine(home: "/Users/ana") == "Creates ~/Carrier/projects/local/<name>")
    form.name = "my-app"
    #expect(form.folder == "/Users/ana/Carrier/projects/local/my-app")
    form.chosenParent = "/Volumes/work"
    #expect(form.folder == "/Volumes/work/local/my-app" && form.defaultParent == "/Users/ana/Carrier/projects")
    #expect(form.destinationLine(home: "/Users/ana") == "Creates /Volumes/work/local/my-app")
}

@Test func aNameThatIsNotLettersNumbersDotsAndDashesIsRefusedWithTheReason() {
    var form = NewProjectForm(defaultParent: "/p")
    let free: (String) -> Bool = { _ in false }
    // nothing typed yet: no complaint, and Create is off
    #expect(form.problem(taken: free) == nil && form.canCreate(taken: free) == false)
    let refused: [(String, String)] = [
        ("my app", "Use only letters, digits, _, . and -"),
        ("a/b", "Use only letters, digits, _, . and -"),
        ("café", "Use only letters, digits, _, . and -"),
        (".hidden", "A name starts with a letter, a digit or _"),
        ("-x", "A name starts with a letter, a digit or _"),
        (String(repeating: "a", count: 101), "A name has at most 100 characters"),
    ]
    for (name, reason) in refused {
        form.name = name
        #expect(form.problem(taken: free) == reason, "\(name)")
        #expect(form.canCreate(taken: free) == false)
    }
    for name in ["my-app", "app.2", "_x", "A1", String(repeating: "a", count: 100)] {
        form.name = name
        #expect(form.problem(taken: free) == nil && form.canCreate(taken: free), "\(name)")
    }
}

@Test func aNameWhoseFolderIsThereIsRefusedWithTheReason() {
    var form = NewProjectForm(defaultParent: "/p")
    form.name = "mine"
    let taken: (String) -> Bool = { $0 == "/p/local/mine" }
    #expect(form.problem(taken: taken) == "mine is already a project; choose another name")
    #expect(form.canCreate(taken: taken) == false)
    // the folder chosen for this project is the one looked at
    form.chosenParent = "/elsewhere"
    #expect(form.problem(taken: taken) == nil && form.canCreate(taken: taken))
}

// MARK: the sheet in New session mode (docs/specs/projects.md, Scope 10, 12 and 23)

@Test func inNewSessionTheProjectsThatAreNotHiddenComeFirstWithTheirTileNameAndFolder() {
    let home = "/Users/ana"
    let web = ProjectRow(path: "/Users/ana/work/web", name: "Site", repo: nil, iconColor: .teal)
    let hidden = ProjectRow(path: "/Users/ana/work/old", name: "Old", repo: nil, hidden: true)

    let state = projectSheetState(mode: .newSession, query: "", projects: [web, hidden], github: github(myRepos), home: home, bundle: english.bundle, locale: english.locale)

    #expect(state.sections.map(\.title) == ["Projects", "Your repositories"])
    let first = state.items[0]
    #expect(first.kind == .existingProject(web) && first.title == "Site" && first.detail == "local · ~/work/web" && first.tile == web.tile && first.actionTitle == "Use")
    // a hidden project is not listed
    #expect(state.items.contains { $0.title == "Old" } == false)
    #expect(state.firstResult == first)
    // typing filters the projects by name, folder and repository
    #expect(projectSheetState(mode: .newSession, query: "site", projects: [web, hidden], home: home, bundle: english.bundle, locale: english.locale).items.map(\.title) == ["Site"])
    #expect(projectSheetState(mode: .newSession, query: "work/web", projects: [web, hidden], home: home, bundle: english.bundle, locale: english.locale).items.map(\.title) == ["Site"])
}

@Test func inNewSessionAHiddenProjectIsNotListedWhileAShownOneIs() {
    let shown = ProjectRow(path: "/Users/ana/work/web", name: "Web", repo: nil)
    let hidden = ProjectRow(path: "/Users/ana/work/old", name: "Old", repo: nil, hidden: true)
    for query in ["", "old", "web"] {
        let state = projectSheetState(mode: .newSession, query: query, projects: [shown, hidden], home: "/Users/ana", bundle: english.bundle, locale: english.locale)
        #expect(state.items.contains { $0.title == "Old" || $0.detail.hasSuffix("~/work/old") } == false, Comment(rawValue: query))
    }
    let listed = projectSheetState(mode: .newSession, query: "", projects: [shown, hidden], home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(listed.items.map(\.title) == ["Web"])
}

@Test func aHiddenProjectIsStillTheProjectAPathOrItsRepositoryNames() {
    let hidden = ProjectRow(path: "/Users/ana/work/old", name: "Old", repo: "acme/web", hidden: true)
    let byPath = projectSheetState(mode: .newSession, query: "/Users/ana/work/old", projects: [hidden], home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(byPath.firstResult?.kind == .existingProject(hidden))
    let byRepo = projectSheetState(mode: .newSession, query: "acme/web", projects: [hidden], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(byRepo.firstResult?.kind == .existingProject(hidden))
}

@Test func inSettingsAHiddenProjectIsStillAlreadyAProjectByPathAndRepository() {
    let hidden = ProjectRow(path: "/Users/ana/work/old", name: "Old", repo: "acme/web", hidden: true)
    #expect(projectSheetState(mode: .settings, query: "", projects: [hidden], home: "/Users/ana", bundle: english.bundle, locale: english.locale).items.isEmpty)
    let byPath = projectSheetState(mode: .settings, query: "/Users/ana/work/old", projects: [hidden], home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(byPath.firstResult?.kind == .existingProject(hidden) && byPath.firstResult?.detail == "Already a project · ~/work/old" && byPath.firstResult?.actionTitle == "Use")
    let byRepo = projectSheetState(mode: .settings, query: "acme/web", projects: [hidden], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(byRepo.firstResult?.kind == .existingProject(hidden))
}

@Test func inNewSessionARepositoryToCloneSaysItIsClonedWhenTheFirstMessageIsSentOffersNoOtherFolderAndOffersToWatchIt() {
    let state = projectSheetState(mode: .newSession, query: "acme/new-thing", projects: [], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    let first = state.firstResult
    #expect(first?.kind == .cloneRepo(repo: "acme/new-thing", parent: nil) && first?.actionTitle == "Clone and use")
    #expect(first?.destination == ProjectSheetDestination(line: "Cloned into ~/Carrier/projects/acme/new-thing when you send the first message", parent: "/Users/ana/Carrier/projects", isChosen: false, canChoose: false))
    #expect(first?.watch == ProjectSheetWatch(problem: nil))
    var known = github(myRepos)
    known.watched = ["acme/new-thing"]
    #expect(projectSheetState(mode: .newSession, query: "acme/new-thing", projects: [], github: known, home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult?.watch?.problem == "acme/new-thing is already watched")
}

@Test func theModesAgreeOnWhatActsAtOnce() {
    #expect(ProjectSheetMode.settings.actsAtOnce && ProjectSheetMode.newSession.actsAtOnce == false)
    #expect(ProjectSheetMode.newSession.title(bundle: english.bundle, locale: english.locale) == "Choose where to work" && ProjectSheetMode.settings.title(bundle: english.bundle, locale: english.locale) == "Add project")
}

@Test func aRepositoryPastedInAnyFormIsAlreadyAProjectWithItsFolderAndClonesNothing() {
    let project = makeRow("/Users/ana/work/web", name: "Web", repo: "acme/web")
    for form in ["https://github.com/acme/web", "https://github.com/ACME/Web.git/", "git@github.com:acme/web.git", "acme/web"] {
        for mode in [ProjectSheetMode.settings, .newSession] {
            let state = projectSheetState(mode: mode, query: form, projects: [project], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
            #expect(state.firstResult?.kind == .existingProject(project), Comment(rawValue: form))
            #expect(state.firstResult?.detail == "Already a project · ~/work/web", Comment(rawValue: form))
            #expect(state.items.filter { $0.kind == .existingProject(project) }.count == 1 && state.items.contains { $0.kind.isRepository } == false, Comment(rawValue: form))
        }
    }
    // another owner, or another host, is not that project
    for form in ["https://github.com/other/web", "https://gitlab.com/acme/web"] {
        let state = projectSheetState(mode: .settings, query: form, projects: [project], github: github(myRepos), home: "/Users/ana", bundle: english.bundle, locale: english.locale)
        #expect(state.firstResult?.kind != .existingProject(project), Comment(rawValue: form))
    }
}

@Test func aWatchedProjectHasTheEyeAndOneNotWatchedHasNone() {
    let projects = [
        ProjectRow(path: "/w/web", name: "Web", repo: "acme/web", watched: true),
        ProjectRow(path: "/w/api", name: "Api", repo: "acme/api"),
    ]
    for mode in [ProjectSheetMode.settings, .newSession] {
        let state = projectSheetState(mode: mode, query: "", projects: projects, home: "/Users/ana", bundle: english.bundle, locale: english.locale)
        #expect(state.items.map(\.watching) == [true, false], Comment(rawValue: "\(mode)"))
    }
    // the eye says so to VoiceOver in words
    #expect(Copy.projectsSheetWatching(bundle: english.bundle, locale: english.locale) == "Carrier watches this project")
    // and it is the same project when it is found by its pasted address
    #expect(projectSheetState(mode: .settings, query: "acme/web", projects: projects, github: github([]), home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult?.watching == true)
}

@Test func aProjectWithWorkNotPushedHasTheOrangeChipAndOnlyThatOne() {
    let projects = [
        ProjectRow(path: "/w/ahead", name: "Ahead", repo: "acme/ahead"),
        ProjectRow(path: "/w/quiet", name: "Quiet", repo: "acme/quiet", watched: true),
    ]
    let rows = projectsWithUnpushed(projects, folders: ["/w/ahead"])
    #expect(rows.map(\.unpushed) == [true, false])
    let state = projectSheetState(mode: .settings, query: "", projects: rows, home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(state.items.map(\.attention) == ["Work not pushed", nil])
    // a row that asks for nothing says nothing, however watched it is, and the chip leaves the row usable
    #expect(state.items.map(\.isEnabled) == [true, true] && state.items.map(\.chip) == [nil, nil] && state.items.map(\.problem) == [nil, nil])
}

@Test func aProjectWhoseFolderIsGoneHasTheNotFoundChipAGreyTileAndLocate() {
    let gone = ProjectRow(path: "/w/gone", name: "Gone", repo: "acme/gone", status: .notFound, watched: true)
    var ahead = ProjectRow(path: "/w/ahead", name: "Ahead", repo: nil)
    ahead.unpushed = true
    var both = gone
    both.unpushed = true
    for mode in [ProjectSheetMode.settings, .newSession] {
        let state = projectSheetState(mode: mode, query: "", projects: [gone, ahead], home: "/Users/ana", bundle: english.bundle, locale: english.locale)
        #expect(state.items.map(\.attention) == ["Not found", "Work not pushed"], Comment(rawValue: "\(mode)"))
        #expect(state.items.map(\.isMissing) == [true, false])
        #expect(state.items.map(\.actionTitle) == ["Locate…", "Use"])
    }
    // a folder that is gone says that and not the other, and found by its pasted address or its path it is the same
    let state = projectSheetState(mode: .settings, query: "", projects: [both], home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    #expect(state.items.map(\.attention) == ["Not found"])
    #expect(projectSheetState(mode: .settings, query: "acme/gone", projects: [gone], github: github([]), home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult?.isMissing == true)
    #expect(projectSheetState(mode: .newSession, query: "/w/gone", projects: [gone], home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult?.actionTitle == "Locate…")
}

@Test func aProjectWithNothingThatNeedsThePersonHasNoChipAndTheRowDoesNotSayTheBranchTheWorktreesOrTheDisk() {
    let project = ProjectRow(path: "/Users/ana/work/web", name: "Web", repo: "acme/web", lastActive: Date(timeIntervalSince1970: 1_799_000_000))
    let state = projectSheetState(mode: .settings, query: "", projects: [project], home: "/Users/ana", bundle: english.bundle, locale: english.locale)
    let row = state.items[0]
    #expect(row.attention == nil && row.chip == nil && row.problem == nil && row.watching == false && row.isMissing == false)
    // what it says is the repository and the folder, and the quiet trailing text (no branch, no worktrees)
    #expect(row.detail == "acme/web · ~/work/web")
    #expect(row.trailing.contains("worktree") == false && row.detail.contains("worktree") == false)
}

@Test func aRowIsReadAloudWithItsChipItsTrailingTextAndWhatAsksForThePerson() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var web = makeRow("/Users/ana/web", name: "Web", repo: "acme/web")
    web.diskBytes = 1_200_000_000
    web.watched = true
    web.unpushed = true
    let time = TimeFormat(style: .relative, locale: english.locale)
    var known = github(myRepos)
    known.now = now
    let state = projectSheetState(mode: .settings, query: "", projects: [web], github: known, home: "/Users/ana", now: now, time: time, bundle: english.bundle, locale: english.locale)
    #expect(state.items[0].accessibilityLabel(bundle: english.bundle, locale: english.locale) == "Web, acme/web · ~/web, Work not pushed, Carrier watches this project, 1.2 GB")
    // a repository: its chip, its description and when it was pushed, and what is wrong in place of the description
    let repo = state.items.first { $0.title == "ana/encaja" }!
    #expect(repo.accessibilityLabel(bundle: english.bundle, locale: english.locale) == "ana/encaja, A tiny habit tracker, pushed yesterday")
    let private_ = projectSheetState(mode: .settings, query: "acme/web", projects: [], github: known, home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult!
    #expect(private_.accessibilityLabel(bundle: english.bundle, locale: english.locale).hasPrefix("acme/web, Private, The marketing site"))
    let missing = projectSheetState(mode: .settings, query: "acme/secret", projects: [], github: github(visibility: ["acme/secret": .notVisible]), home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult!
    #expect(missing.accessibilityLabel(bundle: english.bundle, locale: english.locale) == "acme/secret, Your GitHub login can't see this repository. Check the name, or sign in with another account.")
}

@Test func aPastedRepositoryIsMarkedCheckingOnlyWhileGitHubIsBeingAsked() {
    func card(_ check: RepoCheck?, repos: [AvailableRepo] = []) -> ProjectSheetResult {
        let visibility = check.map { ["acme/secret": $0] } ?? [:]
        return projectSheetState(mode: .settings, query: "acme/secret", projects: [], github: github(repos, visibility: visibility), home: "/Users/ana", bundle: english.bundle, locale: english.locale).firstResult!
    }
    #expect(card(.checking).checking)
    #expect(card(.visible).checking == false && card(.notVisible).checking == false && card(nil).checking == false)
    // a repository the person's own listing has is never checked, whatever an old answer said
    #expect(card(.checking, repos: [AvailableRepo(name: "acme/secret", isPrivate: true, pushedAt: nil)]).checking == false)
}
