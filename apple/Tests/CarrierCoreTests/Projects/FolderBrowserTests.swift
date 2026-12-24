import Foundation
import Testing

@testable import CarrierCore

// The folder browser of the shared sheet: its tree, what is chosen, the keys, the filter, the shortcuts, the words of each failure and how the host's folders are read.

/// The listing of `path` with these folders in it; a name starting with a dot is hidden, `git` ones are repositories.
private func listing(_ path: String, _ names: [String], git: Set<String> = [], truncated: Bool = false) -> DirectoryListing {
    let entries = names.map { DirectoryEntry(name: $0, path: (path == "/" ? "" : path) + "/" + $0, git: git.contains($0), hidden: $0.hasPrefix(".")) }
    return DirectoryListing(path: path, parent: folderParent(of: path), truncated: truncated, entries: entries)
}

private let ana = "/Users/ana"

/// A host with a home: `code` holds two projects, `.carrier` is hidden and `Library` cannot be read.
private func disk() -> BrowseHost {
    let host = BrowseHost()
    for listed in [
        listing("/", ["Users"]), listing("/Users", ["ana", "Shared"]), listing("/Users/Shared", []),
        listing(ana, [".carrier", "code", "Desktop", "Library"], git: ["code"]),
        listing(ana + "/code", ["carrier", "notes", "web"], git: ["carrier", "web"]),
        listing(ana + "/code/web", ["src"]), listing(ana + "/code/notes", ["carrier-ideas"]), listing(ana + "/Desktop", []),
        listing(ana + "/.carrier", ["projects"]), listing(ana + "/.carrier/projects", []),
    ] { host.answers[listed.path] = .success(listed) }
    host.answers[ana + "/Library"] = .failure(.remote(Refusal(code: "folder.unreadable", text: "x")))
    return host
}

@MainActor private func model(
    _ host: BrowseHost, start: String? = nil, projects: [String] = [ana + "/code/carrier", ana + "/code/web"], language: (bundle: Bundle, locale: Locale) = english
) -> FolderBrowserModel {
    FolderBrowserModel(host: host, start: start, home: ana, projectsPath: ana + "/.carrier/projects", projects: projects, bundle: language.bundle, locale: language.locale)
}

@MainActor private func opened(
    _ host: BrowseHost = disk(), start: String? = nil, projects: [String] = [ana + "/code/carrier", ana + "/code/web"], language: (bundle: Bundle, locale: Locale) = english
) async -> FolderBrowserModel {
    let browsing = model(host, start: start, projects: projects, language: language)
    await browsing.start()
    return browsing
}

/// Each row as its depth in dashes and its name, with `>` closed, `v` open and `…` on its way.
@MainActor private func drawn(_ browsing: FolderBrowserModel) -> [String] {
    browsing.rows.map { row in
        let mark = switch row.kind {
        case .folder(let open): open ? "v " : "> "
        case .loading: "… "
        default: "cut "
        }
        return String(repeating: "-", count: row.depth) + mark + row.name
    }
}

@MainActor private func row(_ browsing: FolderBrowserModel, _ path: String) throws -> FileTreeRow {
    try #require(browsing.rows.first { $0.selectable && $0.path == path })
}

@Test func theFolderHoldingMostProjectsIsTheOneWithMostInItAndATieGoesToTheOneNearestTheRoot() {
    #expect(folderHoldingMost(["/a/b/one", "/a/b/two", "/a/three"]) == "/a/b")
    #expect(folderHoldingMost(["/a/AshuLab/one", "/a/AshuLab/two", "/a/three", "/a/four"]) == "/a")
    #expect(folderHoldingMost([]) == nil)
}

@MainActor @Test func itOpensOnTheFolderWithMostProjectsExpandedAndChosenAndTheRowsSayWhichAreProjectsAndRepositories() async throws {
    let browsing = model(disk())
    // nothing can be chosen until it is read
    #expect(drawn(browsing) == ["… ana"] && browsing.chosen == nil && browsing.canGoUp == false)
    await browsing.start()
    #expect(browsing.selected == ana + "/code" && browsing.chosen == ana + "/code" && browsing.chosenName == "code")
    #expect(drawn(browsing) == ["v code", "-> carrier", "-> notes", "-> web", "> Desktop", "> Library"])
    #expect(try row(browsing, ana + "/code/web").detail == "Project")
    #expect(try row(browsing, ana + "/code").detail == "git")
    #expect(try row(browsing, ana + "/Desktop").detail == nil)
}

@MainActor @Test func withNoProjectsItOpensOnTheHomeWhichHasNoRowAndItsShortcutIsTheOneMarked() async {
    let browsing = await opened(projects: [])
    #expect(browsing.chosen == ana && browsing.chosenName == "Home")
    #expect(browsing.rows.contains { $0.path == ana } == false)
    #expect(browsing.shortcuts.map(\.title) == ["Home", "Projects"] && browsing.shortcuts.map(\.isCurrent) == [true, false])
}

@MainActor @Test func aClickChoosesAndOpensOrClosesAndTheKeysMoveAsInTheFilesTree() async throws {
    let browsing = await opened()
    await browsing.click(try row(browsing, ana + "/code/web"))
    #expect(browsing.chosen == ana + "/code/web" && drawn(browsing).contains("--> src"))
    await browsing.click(try row(browsing, ana + "/code/web"))
    #expect(drawn(browsing).contains("--> src") == false)
    await browsing.press(.up)
    #expect(browsing.chosen == ana + "/code/notes")
    await browsing.press(.right)
    #expect(drawn(browsing).contains("--> carrier-ideas"))
    await browsing.press(.right)
    #expect(browsing.chosen == ana + "/code/notes/carrier-ideas")
    await browsing.press(.left)
    #expect(browsing.chosen == ana + "/code/notes")
    await browsing.press(.left)
    #expect(drawn(browsing).contains("--> carrier-ideas") == false && browsing.chosen == ana + "/code/notes")
}

@MainActor @Test func aFolderThatCannotBeReadSaysSoCannotBeChosenAndTryAgainReadsIt() async throws {
    let host = disk()
    let browsing = await opened(host)
    await browsing.click(try row(browsing, ana + "/Library"))
    #expect(browsing.problem == "That folder cannot be read" && browsing.chosen == nil && browsing.selected == ana + "/Library")
    #expect(drawn(browsing).last == "v Library")
    host.answers[ana + "/Library"] = .success(listing(ana + "/Library", ["Caches"]))
    await browsing.retry()
    #expect(browsing.problem == nil && browsing.chosen == ana + "/Library" && drawn(browsing).last == "-> Caches")
}

@MainActor @Test func aFolderShowsItsLoadingRowUntilItAnswersAndALateAnswerDoesNotMoveTheChoice() async throws {
    let host = disk()
    let browsing = await opened(host)
    host.delays[ana + "/Desktop"] = 100
    let desktop = try row(browsing, ana + "/Desktop")
    let slow = Task { await browsing.click(desktop) }
    try? await Task.sleep(for: .milliseconds(20))
    #expect(drawn(browsing).contains("-… Desktop"))
    await browsing.press(.up)
    await slow.value
    #expect(browsing.selected == ana + "/code/web")
    // a shortcut that answers late does not move what the person chose meanwhile
    host.delays[ana + "/.carrier"] = 100
    let shortcut = Task { await browsing.go(to: ana + "/.carrier/projects") }
    try? await Task.sleep(for: .milliseconds(20))
    await browsing.press(.up)
    await shortcut.value
    #expect(browsing.selected == ana + "/code/notes" && drawn(browsing).contains("> .carrier") == false)
}

@MainActor @Test func whileAShortcutOrTheEnclosingFolderIsReadNothingIsChosenAndARowSaysItIsBeingRead() async {
    let host = disk()
    let browsing = await opened(host)
    host.delays[ana + "/.carrier"] = 100
    let jump = Task { await browsing.go(to: ana + "/.carrier/projects") }
    try? await Task.sleep(for: .milliseconds(20))
    // the tree stays under the row that says it is reading
    #expect(drawn(browsing).prefix(2) == ["… ", "v code"] && browsing.chosen == nil && browsing.shortcuts.allSatisfy { $0.isCurrent == false })
    // hiding folders meanwhile leaves the choice where it was
    browsing.toggleHidden()
    browsing.toggleHidden()
    #expect(browsing.selected == ana + "/code")
    await jump.value
    #expect(browsing.chosen == ana + "/.carrier/projects")
    host.delays["/Users"] = 100
    await browsing.go(to: ana)
    let up = Task { await browsing.up() }
    try? await Task.sleep(for: .milliseconds(20))
    #expect(drawn(browsing).first == "… " && browsing.chosen == nil)
    await up.value
    #expect(browsing.chosen == ana && drawn(browsing).contains("> Shared"))
    // what is typed meanwhile takes its place, and the late answer moves nothing
    host.delays["/"] = 100
    let again = Task { await browsing.up() }
    try? await Task.sleep(for: .milliseconds(20))
    browsing.filter = "desk"
    await again.value
    #expect(browsing.filtering && browsing.chosen == ana + "/Desktop")
}

@MainActor @Test func aTypedPathTheHostCannotReadSaysWhyAndTryAgainReadsThatPath() async {
    let host = disk()
    let browsing = await opened(host)
    host.answers[ana + "/Desktop"] = .failure(.timeout)
    browsing.filter = "~/Desktop/inner"
    await browsing.settled()
    #expect(browsing.problem == "The sessions service is not answering" && browsing.chosen == nil && browsing.selected == ana + "/code")
    host.answers[ana + "/Desktop"] = .success(listing(ana + "/Desktop", ["inner"]))
    host.answers[ana + "/Desktop/inner"] = .success(listing(ana + "/Desktop/inner", []))
    await browsing.retry()
    #expect(browsing.problem == nil && browsing.chosen == ana + "/Desktop/inner")
    // a path that is not there says nothing: it may still be being typed
    browsing.filter = "~/nowhere/deeper"
    await browsing.settled()
    #expect(browsing.problem == nil && browsing.chosen == nil)
    // what was said of a path goes with the path
    host.answers[ana + "/Library/x"] = .failure(.timeout)
    browsing.filter = "~/Library/x/y"
    await browsing.settled()
    #expect(browsing.problem == "That folder cannot be read")
    browsing.filter = ""
    #expect(browsing.problem == nil)
}

@MainActor @Test func aRepositoryRowSaysGitAndVoiceOverSaysGitRepository() async throws {
    let browsing = await opened()
    let code = try row(browsing, ana + "/code")
    #expect(code.detail == "git" && code.spokenDetail == "Git repository")
    #expect(try row(browsing, ana + "/code/web").spokenDetail == nil)
    let es = await opened(language: spanish)
    #expect(try row(es, ana + "/code").spokenDetail == "Repositorio git")
}

@MainActor @Test func theShortcutsRevealTheirFolderAndAHiddenOneOnTheWayShowsUntilHiddenIsTurnedOnAndOff() async {
    let browsing = await opened()
    #expect(browsing.shortcuts.map(\.title) == ["Home", "code", "Projects"] && browsing.shortcuts.map(\.isCurrent) == [false, true, false])
    await browsing.go(to: ana + "/.carrier/projects")
    #expect(browsing.chosen == ana + "/.carrier/projects" && drawn(browsing).prefix(2) == ["v .carrier", "-v projects"])
    browsing.toggleHidden()
    #expect(browsing.showHidden && browsing.chosen == ana + "/.carrier/projects")
    // hiding them takes the choice back to what still shows
    browsing.toggleHidden()
    #expect(browsing.chosen == ana && drawn(browsing).first == "v code")
    await browsing.go(to: ana)
    #expect(browsing.chosen == ana && browsing.shortcuts[0].isCurrent)
}

@MainActor @Test func theEnclosingFolderMovesTheRootUpAndKeepsTheChoice() async {
    let browsing = await opened(projects: [])
    await browsing.up()
    #expect(browsing.chosen == ana && browsing.chosenName == "Home" && drawn(browsing).first == "v ana" && drawn(browsing).last == "> Shared")
    await browsing.up()
    #expect(drawn(browsing).first == "v Users" && browsing.chosen == ana && browsing.canGoUp == false)
}

@MainActor @Test func aStartFolderThatIsNotThereChoosesTheNearestOneAboveIt() async {
    let below = await opened(start: ana + "/code/gone/deeper")
    #expect(below.chosen == ana + "/code")
    // outside the home the root is the folder above, or the nearest one that is there
    let outside = await opened(start: "/Users/Shared")
    #expect(outside.chosen == "/Users/Shared" && drawn(outside) == ["> ana", "v Shared"])
    let lost = await opened(start: "/gone/deeper")
    #expect(lost.chosen == "/" && drawn(lost) == ["> Users"])
    let tilde = await opened(start: "~/Desktop")
    #expect(tilde.chosen == ana + "/Desktop")
}

@MainActor @Test func aRootThatCannotBeReadSaysSoAndTryAgainReadsIt() async {
    let host = disk()
    let listed = host.answers[ana]
    host.answers[ana] = .failure(.timeout)
    let browsing = await opened(host, projects: [])
    #expect(browsing.problem == "The sessions service is not answering" && browsing.chosen == nil && browsing.rows.isEmpty && browsing.emptyLine == nil)
    host.answers[ana] = listed
    await browsing.retry()
    #expect(browsing.chosen == ana && browsing.problem == nil && browsing.rows.isEmpty == false)
}

@MainActor @Test func theFilterListsTheFoldersAlreadyReadBestFirstAndChoosesTheFirstWithoutAskingTheHost() async throws {
    let host = disk()
    let browsing = await opened(host)
    await browsing.click(try row(browsing, ana + "/code/notes"))
    await browsing.click(try row(browsing, ana + "/code/notes"))
    let asked = host.asked.count
    browsing.filter = "carrier"
    #expect(browsing.filtering && browsing.rows.map(\.name) == ["carrier", "carrier-ideas"])
    #expect(browsing.rows.map(\.detail) == ["~/code", "~/code/notes"] && browsing.rows.allSatisfy { $0.depth == 0 })
    #expect(browsing.chosen == ana + "/code/carrier" && host.asked.count == asked)
    await browsing.press(.down)
    #expect(browsing.chosen == ana + "/code/notes/carrier-ideas")
    // clearing it opens the folders above the choice
    browsing.filter = ""
    #expect(browsing.chosen == ana + "/code/notes/carrier-ideas" && drawn(browsing).contains("--> carrier-ideas"))
    // nothing matches: nothing to choose
    browsing.filter = "zzz"
    #expect(browsing.rows.isEmpty && browsing.chosen == nil && browsing.emptyLine == nil)
    // a click on a match shows it in the tree
    browsing.filter = "desk"
    await browsing.click(try #require(browsing.rows.first))
    #expect(browsing.filter.isEmpty && browsing.chosen == ana + "/Desktop" && drawn(browsing).contains("v Desktop"))
}

@MainActor @Test func aPathTypedInTheFilterRevealsItOnlyWhenItExists() async {
    let browsing = await opened()
    browsing.filter = "~/code/we"
    await browsing.settled()
    // the selection stays where it was, and is not what Return takes
    #expect(browsing.filtering == false && browsing.selected == ana + "/code" && browsing.chosen == nil)
    // a path that passes through one that exists does not leave that one chosen
    browsing.filter = "~"
    await browsing.settled()
    #expect(browsing.chosen == ana)
    browsing.filter = "~/Projcts"
    #expect(browsing.chosen == nil)
    await browsing.settled()
    #expect(browsing.selected == ana && browsing.chosen == nil)
    // a row the person picks is chosen, whatever the field still says
    await browsing.press(.down)
    #expect(browsing.chosen == browsing.selected && browsing.chosen != ana)
    browsing.filter = "~/Code/web"
    await browsing.settled()
    #expect(browsing.chosen == ana + "/code/web" && drawn(browsing).contains("--> src"))
    browsing.filter = "/Users/Shared"
    await browsing.settled()
    #expect(browsing.chosen == "/Users/Shared" && drawn(browsing) == ["> ana", "v Shared"])
}

@MainActor @Test func aTruncatedListingEndsInACutRowAndAFolderWithNoneSaysSo() async {
    let host = BrowseHost()
    host.answers[ana] = .success(listing(ana, ["a", "b"], truncated: true))
    let cut = await opened(host, projects: [])
    #expect(cut.rows.last?.kind == .cut(shown: 2))
    host.answers[ana] = .success(listing(ana, [".one", ".two"]))
    let hidden = await opened(host, projects: [])
    #expect(hidden.rows.isEmpty && hidden.emptyLine == "Only 2 hidden folders in here. Show hidden folders to see them.")
    #expect(await opened(host, projects: [], language: spanish).emptyLine == "Solo hay 2 carpetas ocultas aquí dentro. Muestra las carpetas ocultas para verlas.")
    host.answers[ana] = .success(listing(ana, [".one"]))
    #expect(await opened(host, projects: [], language: spanish).emptyLine == "Solo hay 1 carpeta oculta aquí dentro. Muestra las carpetas ocultas para verla.")
    host.answers[ana] = .success(listing(ana, []))
    let none = await opened(host, projects: [])
    #expect(none.emptyLine == "There are no folders in here")
    #expect(await opened(host, projects: [], language: spanish).emptyLine == "No hay carpetas aquí dentro")
}

@Test func eachRefusalOfListDirectoryHasItsWordsInBothLanguagesAndAHostThatDoesNotAnswerOrIsOlderSaysSo() {
    func words(_ error: Error, _ language: (bundle: Bundle, locale: Locale)) -> String { folderBrowserFailure(error, bundle: language.bundle, locale: language.locale) }
    func refused(_ code: String) -> Error { ControlError.remote(Refusal(code: code, text: "english fallback")) }
    #expect(words(refused("folder.missing"), english) == "That folder does not exist")
    #expect(words(refused("folder.notDirectory"), english) == "That path is not a folder")
    #expect(words(refused("folder.unreadable"), english) == "That folder cannot be read")
    #expect(words(refused("folder.notAbsolute"), english) == "The folder must be an absolute path")
    #expect(words(refused("folder.missing"), spanish) == "Esa carpeta no existe")
    #expect(words(refused("folder.notDirectory"), spanish) == "Esa ruta no es una carpeta")
    #expect(words(refused("folder.unreadable"), spanish) == "Esa carpeta no se puede leer")
    #expect(words(refused("folder.notAbsolute"), spanish) == "La carpeta debe ser una ruta absoluta")
    // a host that did not answer, in time or at all
    #expect(words(ControlError.timeout, english) == "The sessions service is not answering")
    #expect(words(ControlError.closed, spanish) == "El servicio de sesiones no responde")
}

@Test func theTitleOfTheBrowserIsOpenFolderOrWhatIsBeingChosenAndAServerHasItsName() {
    #expect(FolderBrowserPurpose.openFolder(.settings).title(bundle: english.bundle, locale: english.locale) == "Open folder")
    #expect(FolderBrowserPurpose.openFolder(.newSession).title(bundle: spanish.bundle, locale: spanish.locale) == "Abrir carpeta")
    let parent = FolderBrowserPurpose.newProjectParent
    #expect(parent.title(bundle: english.bundle, locale: english.locale) == parent.message(bundle: english.bundle, locale: english.locale))
    #expect(ServerChoice.thisMac.displayName(bundle: english.bundle, locale: english.locale) == "This Mac")
    let record = ServerRecord(name: "Home Mac", url: URL(string: "ws://casa.local:47770")!)
    #expect(ServerChoice.remote(record).displayName() == "Home Mac")
}

@Test func theFilterSaysWhatIsBeingChosenSinceTheScreenHasNoTitle() {
    #expect(FolderBrowserPurpose.openFolder(.settings).placeholder(bundle: english.bundle, locale: english.locale) == "Open folder: filter or type a path…")
    #expect(FolderBrowserPurpose.openFolder(.newSession).placeholder(bundle: spanish.bundle, locale: spanish.locale) == "Abrir carpeta: filtra o escribe una ruta…")
    let clone = FolderBrowserPurpose.cloneParent(repo: "acme/web")
    #expect(clone.placeholder(bundle: english.bundle, locale: english.locale) == clone.message(bundle: english.bundle, locale: english.locale))
}

@MainActor @Test func theScreensOfTheSheetAreDeeperTheFurtherTheyAreFromTheListAndBackGoesToTheOneAbove() {
    func folders(_ purpose: FolderBrowserPurpose) -> ProjectSheetScreen { .folders(FolderBrowsing(purpose: purpose, model: model(BrowseHost()))) }
    let open = folders(.openFolder(.newSession)), clone = folders(.cloneParent(repo: "acme/web")), parent = folders(.newProjectParent)
    #expect([.list, .newProject, open, clone, parent].map(\.depth) == [0, 1, 1, 1, 2])
    #expect(ProjectSheetScreen.list.parent == nil && ProjectSheetScreen.newProject.parent == .list && open.parent == .list && clone.parent == .list && parent.parent == .newProject)
    // two browses are two screens, so one going out is not taken for the next
    #expect(folders(.openFolder(.newSession)) != open && open == open)
}

@Test func theWordsOfEachPurposeAndTheFoldersAParentCannotBe() {
    let open = FolderBrowserPurpose.openFolder(.settings)
    #expect(open.message(bundle: english.bundle, locale: english.locale) == "Choose the folder of a project")
    #expect(open.primaryTitle(folder: "web", bundle: english.bundle, locale: english.locale) == "Add “web”")
    #expect(FolderBrowserPurpose.openFolder(.newSession).primaryTitle(folder: "web", bundle: english.bundle, locale: english.locale) == "Use “web”")
    #expect(FolderBrowserPurpose.openFolder(.newSession).message(bundle: spanish.bundle, locale: spanish.locale) == "Elige la carpeta donde trabajar")
    #expect(FolderBrowserPurpose.cloneParent(repo: "acme/web").message(bundle: english.bundle, locale: english.locale) == "Choose the folder acme/web is cloned into")
    #expect(FolderBrowserPurpose.newProjectParent.primaryTitle(folder: "web", bundle: spanish.bundle, locale: spanish.locale) == "Usar «web»")
    // a folder to open is any; a parent is refused inside the host's Carrier folder
    #expect(open.refusal(of: "/Users/ana/Carrier/engine/x", carrierFolder: "/Users/ana/Carrier") == nil)
    for purpose in [FolderBrowserPurpose.cloneParent(repo: "acme/web"), .newProjectParent] {
        #expect(purpose.refusal(of: "/Users/ana/Carrier/engine/x", carrierFolder: "/Users/ana/Carrier", bundle: english.bundle, locale: english.locale)?.hasPrefix("That folder is inside Carrier's own") == true)
        #expect(purpose.refusal(of: "/Users/ana/code", carrierFolder: "/Users/ana/Carrier") == nil)
    }
}

@MainActor @Test func oneFolderAtATimeItHasTheSameFoldersRulesAndWordsAsTheTree() async throws {
    let host = disk()
    let browsing = await opened(host)
    guard case .folders(let entries, let cut) = browsing.level(ana) else { return #expect(Bool(false), "the home is read on the way") }
    #expect(entries.map(\.name) == ["code", "Desktop", "Library"] && cut == nil && entries.first?.note == "git" && entries.first?.spokenNote == "Git repository")
    browsing.toggleHidden()
    guard case .folders(let all, _) = browsing.level(ana) else { return #expect(Bool(false)) }
    #expect(all.first?.name == ".carrier" && all.first?.hidden == true)
    // a folder not read yet, then read: the projects of the server say so
    #expect(browsing.level(ana + "/code/web") == .reading)
    await browsing.open(ana + "/code/web")
    #expect(browsing.level(ana + "/code/web") == .folders([FolderEntry(path: ana + "/code/web/src", name: "src", git: false, hidden: false, note: nil, spokenNote: nil)], cut: nil))
    #expect(browsing.level(ana + "/Desktop") == .reading)
    await browsing.open(ana + "/Desktop")
    #expect(browsing.level(ana + "/Desktop") == .folders([], cut: nil) && browsing.emptyLine(of: ana + "/Desktop") == "There are no folders in here")
    guard case .folders(let code, _) = browsing.level(ana + "/code") else { return #expect(Bool(false)) }
    #expect(code.map(\.note) == ["Project", nil, "Project"])
    // one the server cannot list says why, and asking again reads it
    await browsing.open(ana + "/Library")
    #expect(browsing.level(ana + "/Library") == .failed("That folder cannot be read"))
    host.answers[ana + "/Library"] = .success(listing(ana + "/Library", ["Caches"], truncated: true))
    await browsing.open(ana + "/Library")
    guard case .folders(let library, let cutAt) = browsing.level(ana + "/Library") else { return #expect(Bool(false)) }
    #expect(library.map(\.name) == ["Caches"] && cutAt == 1)
}

@MainActor @Test func thePathOfALevelStartsAtTheHomeWhenTheFolderIsInItAndAtTheRootElsewhere() {
    let browsing = model(disk())
    #expect(browsing.crumbs(to: ana + "/code/web").map(\.title) == ["Home", "code", "web"])
    #expect(browsing.crumbs(to: ana + "/code/web").map(\.path) == [ana, ana + "/code", ana + "/code/web"])
    #expect(browsing.crumbs(to: ana).map(\.title) == ["Home"])
    #expect(browsing.crumbs(to: "/Users/Shared").map(\.title) == ["/", "Users", "Shared"])
    #expect(browsing.crumbs(to: "/Users/Shared").map(\.path) == ["/", "/Users", "/Users/Shared"])
    #expect(browsing.name(of: ana) == "Home" && browsing.name(of: "/") == "/")
}

// MARK: The host

private final class BrowseHost: SessionsHost, @unchecked Sendable {
    private let lock = NSLock()
    /// What each folder answers: a listing, or an error.
    var answers: [String: Result<DirectoryListing, ControlError>] = [:]
    /// How long a folder takes to answer, in milliseconds.
    var delays: [String: Int] = [:]
    private(set) var asked: [String] = []

    func agents() async throws -> [ChatAgent] { [] }
    func open(plan: SessionPlan) async throws -> String { "" }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived: Bool) async throws -> [SessionRecord] { [] }
    func resume(_ id: String) async throws {}
    func send(_ id: String, _ text: String) async throws {}
    func send(_ id: String, _ text: String, command: String?) async throws {}
    func interrupt(_ id: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: [], cursor: after, options: [], commands: []) }
    func setOption(_ id: String, option: String, value: String) async throws {}

    func listDirectory(_ path: String) async throws -> DirectoryListing {
        lock.withLock { asked.append(path) }
        if let delay = delays[path] { try? await Task.sleep(for: .milliseconds(delay)) }
        switch answers[path] {
        case .success(let listing): return listing
        case .failure(let error): throw error
        case nil: throw ControlError.remote(Refusal(code: "folder.missing", text: "That folder does not exist"))
        }
    }
}
