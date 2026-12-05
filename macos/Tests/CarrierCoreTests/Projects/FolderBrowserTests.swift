import Foundation
import Testing

@testable import CarrierCore

// The folder browser of the shared sheet: the crumbs, the folders it draws, the keys, the words of each failure and the model that loads the host's folders.

private func entry(_ path: String, git: Bool = false, hidden: Bool = false) -> DirectoryEntry {
    DirectoryEntry(name: (path as NSString).lastPathComponent, path: path, git: git, hidden: hidden)
}

private let homeListing = DirectoryListing(
    path: "/Users/ana", parent: "/Users", entries: [entry("/Users/ana/.config", hidden: true), entry("/Users/ana/code", git: true), entry("/Users/ana/Desktop"), entry("/Users/ana/Documents")])

private func browser(_ listing: DirectoryListing = homeListing, showHidden: Bool = false, selecting: String? = nil) -> FolderBrowserState {
    FolderBrowserState(listing: listing, home: "/Users/ana", projectsPath: "/Users/ana/Carrier/projects", showHidden: showHidden, selecting: selecting)
}

@Test func theCrumbsOfAFolderInsideTheHomeStartAtTildeAndEachGoesToItsOwnPath() {
    let crumbs = folderCrumbs(of: "/Users/ana/code/carrier", home: "/Users/ana")
    #expect(crumbs.map(\.title) == ["~", "code", "carrier"])
    #expect(crumbs.map(\.path) == ["/Users/ana", "/Users/ana/code", "/Users/ana/code/carrier"])
    #expect(crumbs.map(\.kind) == [.home, .folder, .folder])
    #expect(crumbs.map(\.isCurrent) == [false, false, true])
    #expect(folderCrumbs(of: "/Users/ana", home: "/Users/ana").map(\.title) == ["~"])
    #expect(folderCrumbs(of: "/Users/ana", home: "/Users/ana").first?.isCurrent == true)
}

@Test func theCrumbsOfAFolderOutsideTheHomeStartAtTheRootAndAHomeThatIsOnlyAPrefixOfTheNameDoesNotCollapse() {
    let outside = folderCrumbs(of: "/usr/local/bin", home: "/Users/ana")
    #expect(outside.map(\.title) == ["/", "usr", "local", "bin"])
    #expect(outside.map(\.path) == ["/", "/usr", "/usr/local", "/usr/local/bin"])
    #expect(outside.map(\.kind) == [.root, .folder, .folder, .folder])
    #expect(folderCrumbs(of: "/", home: "/Users/ana").map(\.title) == ["/"])
    // /Users/anabel is not inside /Users/ana
    #expect(folderCrumbs(of: "/Users/anabel/code", home: "/Users/ana").map(\.title) == ["/", "Users", "anabel", "code"])
    // a host that has not said where its home is, or a path that is not absolute
    #expect(folderCrumbs(of: "/Users/ana", home: "").map(\.title) == ["/", "Users", "ana"])
    #expect(folderCrumbs(of: "code", home: "/Users/ana").isEmpty)
    #expect(folderCrumbs(of: "/Users/ana/code/", home: "/Users/ana").map(\.title) == ["~", "code"])
}

@Test func theFolderAboveIsTheParentAndTheRootHasNone() {
    #expect(folderParent(of: "/Users/ana/code") == "/Users/ana")
    #expect(folderParent(of: "/Users") == "/")
    #expect(folderParent(of: "/") == nil)
    #expect(folderParent(of: "relative") == nil)
}

@Test func hiddenFoldersAreOffUntilTheToggleAndTheNoteCountsThemWhenTheyAreAllThatIsLeft() {
    var state = browser()
    #expect(state.entries.map(\.name) == ["code", "Desktop", "Documents"])
    #expect(state.hiddenCount == 1)
    state.setShowHidden(true)
    #expect(state.entries.map(\.name) == [".config", "code", "Desktop", "Documents"])

    let onlyHidden = DirectoryListing(path: "/Users/ana/x", parent: "/Users/ana", entries: [entry("/Users/ana/x/.git", hidden: true), entry("/Users/ana/x/.cache", hidden: true)])
    #expect(browser(onlyHidden).entries.isEmpty)
    #expect(browser(onlyHidden).emptyLine(bundle: english.bundle, locale: english.locale) == "Only 2 hidden folders in here. Show hidden folders to see them.")
    #expect(browser(onlyHidden).emptyLine(bundle: spanish.bundle, locale: spanish.locale) == "Solo hay 2 carpetas ocultas aquí dentro. Muestra las carpetas ocultas para verlas.")
    let none = DirectoryListing(path: "/Users/ana/x", parent: "/Users/ana", entries: [])
    #expect(browser(none).emptyLine(bundle: english.bundle, locale: english.locale) == "There are no folders in here")
    #expect(browser(none).emptyLine(bundle: spanish.bundle, locale: spanish.locale) == "No hay carpetas aquí dentro")
    #expect(browser().emptyLine() == nil)
}

@Test func useThisFolderChoosesTheFolderBeingShownUntilAChildIsSelectedAndHidingTheChildTakesTheChoiceBack() {
    var state = browser(showHidden: true)
    #expect(state.chosenPath == "/Users/ana")
    state.select("/Users/ana/.config")
    #expect(state.chosenPath == "/Users/ana/.config" && state.highlighted == "/Users/ana/.config")
    state.setShowHidden(false)
    #expect(state.chosenPath == "/Users/ana" && state.selected == nil)
    // a path that is not listed, or is hidden and off, is not selected
    state.select("/Users/ana/.config")
    state.select("/Users/ana/elsewhere")
    #expect(state.selected == nil)
    #expect(browser(selecting: "/Users/ana/Desktop").chosenPath == "/Users/ana/Desktop")
    #expect(browser(selecting: "/nowhere").chosenPath == "/Users/ana")
}

@Test func theFirstFolderIsHighlightedWithoutBeingChosen() {
    let state = browser()
    #expect(state.highlighted == "/Users/ana/code" && state.selected == nil && state.chosenPath == "/Users/ana")
    #expect(browser(DirectoryListing(path: "/x", parent: "/", entries: [])).highlighted == nil)
}

@Test func theKeysMoveOpenGoUpAndCancel() {
    var state = browser()
    // down from the highlighted first row is the second; up never leaves the list
    #expect(state.press(.down) == .stay && state.selected == "/Users/ana/Desktop")
    #expect(state.press(.down) == .stay && state.selected == "/Users/ana/Documents")
    #expect(state.press(.down) == .stay && state.selected == "/Users/ana/Documents")
    #expect(state.press(.up) == .stay && state.selected == "/Users/ana/Desktop")
    // Return and → open the highlighted one; ← and ⌘↑ go up; Escape cancels
    #expect(state.press(.enter) == .open("/Users/ana/Desktop"))
    var fresh = browser()
    #expect(fresh.press(.enter) == .open("/Users/ana/code"))
    #expect(fresh.press(.left) == .open("/Users"))
    #expect(fresh.press(.parent) == .open("/Users"))
    #expect(fresh.press(.escape) == .cancel)
    // nothing to open in an empty folder, nothing above the root
    var empty = browser(DirectoryListing(path: "/", parent: nil, entries: []))
    #expect(empty.press(.enter) == .stay && empty.press(.down) == .stay && empty.press(.up) == .stay && empty.press(.left) == .stay)
}

@Test func theMovesSkipTheHiddenFoldersUntilTheyAreShown() {
    var state = browser()
    #expect(state.press(.up) == .stay && state.selected == "/Users/ana/code")
    state.setShowHidden(true)
    #expect(state.press(.up) == .stay && state.selected == "/Users/ana/.config")
}

@Test func theShortcutsAreHomeAndTheProjectsFolderAndTheOneBeingShownIsMarked() {
    let shortcuts = browser().shortcuts(bundle: english.bundle, locale: english.locale)
    #expect(shortcuts.map(\.title) == ["Home", "Projects"] && shortcuts.map(\.path) == ["/Users/ana", "/Users/ana/Carrier/projects"])
    #expect(shortcuts.map(\.isCurrent) == [true, false])
    #expect(browser().shortcuts(bundle: spanish.bundle, locale: spanish.locale).map(\.title) == ["Inicio", "Proyectos"])
    // a host that has not said where it is, or whose projects folder is its home
    #expect(FolderBrowserState(listing: homeListing, home: "", projectsPath: "").shortcuts().isEmpty)
    #expect(FolderBrowserState(listing: homeListing, home: "/Users/ana", projectsPath: "/Users/ana").shortcuts(bundle: english.bundle, locale: english.locale).map(\.title) == ["Home"])
}

@Test func aListingTheHostCutShortSaysSoWithHowManyFoldersItHas() {
    let cut = DirectoryListing(path: "/big", parent: "/", truncated: true, entries: (0..<2000).map { entry("/big/f\($0)") })
    #expect(browser(cut).truncatedNote(bundle: english.bundle, locale: english.locale) == "Only the first 2,000 folders are listed")
    #expect(browser(cut).truncatedNote(bundle: spanish.bundle, locale: spanish.locale) == "Solo se listan las primeras 2.000 carpetas")
    #expect(browser().truncatedNote() == nil)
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
    // an older host is told to restart, with the words the projects use for it
    let older = ControlError.remote(.hostLacks("listDirectory"))
    #expect(words(older, english) == Refusal.projectsNeedNewerHost.shown(bundle: english.bundle, locale: english.locale))
    #expect(words(older, english).contains("Restart the sessions service"))
    #expect(words(older, spanish).contains("Reinicia el servicio de sesiones"))
}

@Test func theSecondLineSaysWhoseDiskItIsOnlyForAServerThatIsNotThisMac() {
    #expect(Copy.projectsBrowseTitle(host: "Home Mac", bundle: english.bundle, locale: english.locale) == "Choose a folder on Home Mac")
    #expect(Copy.projectsBrowseTitle(host: "Mac de casa", bundle: spanish.bundle, locale: spanish.locale) == "Elige una carpeta en Mac de casa")
    #expect(ServerChoice.thisMac.displayName(bundle: english.bundle, locale: english.locale) == "This Mac")
    let record = ServerRecord(name: "Home Mac", url: URL(string: "ws://casa.local:47770")!)
    #expect(ServerChoice.remote(record).displayName() == "Home Mac")
}

@Test func theWordsOfEachPurposeAndTheFoldersAParentCannotBe() {
    let open = FolderBrowserPurpose.openFolder(.settings)
    #expect(open.message(bundle: english.bundle, locale: english.locale) == "Choose the folder of a project")
    #expect(open.primaryTitle(bundle: english.bundle, locale: english.locale) == "Add as project")
    #expect(FolderBrowserPurpose.openFolder(.newSession).primaryTitle(bundle: english.bundle, locale: english.locale) == "Use this folder")
    #expect(FolderBrowserPurpose.openFolder(.newSession).message(bundle: spanish.bundle, locale: spanish.locale) == "Elige la carpeta donde trabajar")
    #expect(FolderBrowserPurpose.cloneParent(repo: "acme/web").message(bundle: english.bundle, locale: english.locale) == "Choose the folder acme/web is cloned into")
    #expect(FolderBrowserPurpose.newProjectParent.primaryTitle(bundle: spanish.bundle, locale: spanish.locale) == "Usar esta carpeta")
    // a folder to open is any; a parent is refused inside the host's Carrier folder
    #expect(open.refusal(of: "/Users/ana/Carrier/engine/x", carrierFolder: "/Users/ana/Carrier") == nil)
    for purpose in [FolderBrowserPurpose.cloneParent(repo: "acme/web"), .newProjectParent] {
        #expect(purpose.refusal(of: "/Users/ana/Carrier/engine/x", carrierFolder: "/Users/ana/Carrier", bundle: english.bundle, locale: english.locale)?.hasPrefix("That folder is inside Carrier's own") == true)
        #expect(purpose.refusal(of: "/Users/ana/code", carrierFolder: "/Users/ana/Carrier") == nil)
    }
}

// MARK: The model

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
    func capabilities() async throws -> Set<Capability> { [.listDirectory] }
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

private func listing(_ path: String, _ names: [String]) -> DirectoryListing {
    DirectoryListing(path: path, parent: folderParent(of: path), entries: names.map { entry(path + "/" + $0, hidden: $0.hasPrefix(".")) })
}

@MainActor private func model(_ host: BrowseHost, start: String = "/Users/ana") -> FolderBrowserModel {
    FolderBrowserModel(host: host, start: start, home: "/Users/ana", projectsPath: "/Users/ana/Carrier/projects", bundle: english.bundle, locale: english.locale)
}

@MainActor @Test func theModelIsLoadingThenReadyWithTheListingOfTheStartFolder() async {
    let host = BrowseHost()
    host.answers["/Users/ana"] = .success(listing("/Users/ana", ["code", "Desktop"]))
    let browsing = model(host)
    #expect(browsing.phase == .loading(path: "/Users/ana") && browsing.state == nil)
    await browsing.load("/Users/ana")
    #expect(browsing.phase == .ready && browsing.state?.entries.map(\.name) == ["code", "Desktop"])
}

@MainActor @Test func aFailureHasItsWordsAndTryAgainAsksTheSameFolderAgain() async {
    let host = BrowseHost()
    host.answers["/Users/ana/locked"] = .failure(.remote(Refusal(code: "folder.unreadable", text: "x")))
    let browsing = model(host, start: "/Users/ana/locked")
    await browsing.load("/Users/ana/locked")
    #expect(browsing.phase == .failed(path: "/Users/ana/locked", words: "That folder cannot be read") && browsing.path == "/Users/ana/locked")
    // the folder is readable now
    host.answers["/Users/ana/locked"] = .success(listing("/Users/ana/locked", ["a"]))
    browsing.retry()
    await browsing.settled()
    #expect(browsing.phase == .ready && browsing.state?.entries.map(\.name) == ["a"] && host.asked == ["/Users/ana/locked", "/Users/ana/locked"])
}

@MainActor @Test func aHostThatDoesNotAnswerAndAnOlderHostFailWithTheirOwnWords() async {
    let host = BrowseHost()
    host.answers["/a"] = .failure(.timeout)
    host.answers["/b"] = .failure(.remote(.hostLacks("listDirectory")))
    let browsing = model(host)
    await browsing.load("/a")
    #expect(browsing.phase == .failed(path: "/a", words: "The sessions service is not answering"))
    await browsing.load("/b")
    guard case .failed(_, let words) = browsing.phase else {
        Issue.record("expected a failure")
        return
    }
    #expect(words.contains("Restart the sessions service"))
}

@MainActor @Test func anAnswerForAFolderThePersonAlreadyLeftIsDropped() async {
    let host = BrowseHost()
    host.answers["/slow"] = .success(listing("/slow", ["late"]))
    host.answers["/fast"] = .success(listing("/fast", ["quick"]))
    host.delays["/slow"] = 150
    let browsing = model(host)
    let slow = Task { await browsing.load("/slow") }
    try? await Task.sleep(for: .milliseconds(20))
    await browsing.load("/fast")
    await slow.value
    #expect(browsing.phase == .ready && browsing.state?.path == "/fast")
    // a failure that comes late is dropped too
    host.answers["/gone"] = .failure(.timeout)
    host.delays["/gone"] = 100
    let gone = Task { await browsing.load("/gone") }
    try? await Task.sleep(for: .milliseconds(20))
    await browsing.load("/slow")
    await gone.value
    #expect(browsing.phase == .ready && browsing.state?.path == "/slow")
}

@MainActor @Test func aStartFolderThatIsNotThereOpensTheNearestOneAboveIt() async {
    let host = BrowseHost()
    host.answers["/Users/ana"] = .success(listing("/Users/ana", ["code"]))
    let browsing = model(host, start: "/Users/ana/Carrier/projects")
    browsing.start()
    await browsing.settled()
    #expect(host.asked == ["/Users/ana/Carrier/projects", "/Users/ana/Carrier", "/Users/ana"])
    #expect(browsing.phase == .ready && browsing.state?.path == "/Users/ana")
    // nothing above exists: the failure is the first folder's... the root's
    let none = BrowseHost()
    let lost = model(none, start: "/gone/deeper")
    lost.start()
    await lost.settled()
    #expect(lost.phase == .failed(path: "/", words: "That folder does not exist"))
}

@MainActor @Test func enteringAFolderAndGoingUpKeepsHiddenOnAndChoosesTheFolderThatWasLeft() async {
    let host = BrowseHost()
    host.answers["/Users/ana"] = .success(listing("/Users/ana", [".config", "code"]))
    host.answers["/Users/ana/code"] = .success(listing("/Users/ana/code", ["carrier", ".cache"]))
    let browsing = model(host)
    await browsing.load("/Users/ana")
    browsing.toggleHidden()
    #expect(browsing.state?.entries.map(\.name) == [".config", "code"])
    browsing.select("/Users/ana/code")
    #expect(browsing.press(.enter) == .open("/Users/ana/code"))
    await browsing.settled()
    #expect(browsing.state?.path == "/Users/ana/code" && browsing.state?.entries.map(\.name) == ["carrier", ".cache"] && browsing.state?.selected == nil)
    #expect(browsing.press(.left) == .open("/Users/ana"))
    await browsing.settled()
    #expect(browsing.state?.path == "/Users/ana" && browsing.state?.selected == "/Users/ana/code" && browsing.state?.chosenPath == "/Users/ana/code")
    browsing.go(to: "/Users/ana/code")
    await browsing.settled()
    browsing.goUp()
    await browsing.settled()
    #expect(browsing.state?.selected == "/Users/ana/code")
}

@MainActor @Test func keysAreIgnoredWhileLoadingAndEscapeCancelsAlways() async {
    let host = BrowseHost()
    let browsing = model(host)
    #expect(browsing.press(.down) == .stay && browsing.press(.enter) == .stay && browsing.press(.escape) == .cancel)
    // a folder that failed can still go up
    host.answers["/Users/ana/locked"] = .failure(.remote(Refusal(code: "folder.unreadable", text: "x")))
    host.answers["/Users/ana"] = .success(listing("/Users/ana", ["locked"]))
    await browsing.load("/Users/ana/locked")
    #expect(browsing.press(.left) == .open("/Users/ana"))
    await browsing.settled()
    #expect(browsing.phase == .ready && browsing.state?.path == "/Users/ana")
}
