import Foundation
import Testing
@testable import CarrierCore

// What a project's page asks of its host through the model, whichever host it is: the worktrees of every project in one request, the switch of Carrier as the host's engine keeps it, the delete of a folder on a
// server, and the pictures of the icons by host.

private func temporaryFolder() throws -> String {
    let folder = NSTemporaryDirectory() + "carrier-host-model-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    return folder
}

private func gitProject(_ folder: String, _ name: String) throws -> String {
    let path = folder + "/" + name
    try FileManager.default.createDirectory(atPath: path + "/.git", withIntermediateDirectories: true)
    return path
}

private func entries(_ paths: [String]) -> Data {
    Data(("{\"projects\":[" + paths.map { "{\"path\":\"\($0)\",\"origin\":\"cloned\"}" }.joined(separator: ",") + "]}").utf8)
}

private func listed(main: ProjectWorktrees.Main.State = .clean, _ worktrees: [ProjectWorktree] = []) -> ProjectWorktrees {
    ProjectWorktrees(main: .init(path: "/p", branch: "main", state: main), worktrees: worktrees)
}

private func notPushed(_ name: String) -> ProjectWorktree {
    ProjectWorktree(path: "/w/\(name)", branch: nil, session: nil, lastActiveAt: 0, integration: .notPushed)
}

// MARK: worktrees, in one request

@MainActor @Test func theUnpushedWorkOfEveryProjectIsOneRequestAndAFolderTheHostRefusesKeepsWhatWasKnown() async throws {
    let carrier = try temporaryFolder(), work = try temporaryFolder()
    defer { for folder in [carrier, work] { try? FileManager.default.removeItem(atPath: folder) } }
    let a = try gitProject(work, "a"), b = try gitProject(work, "b"), c = try gitProject(work, "c")
    try entries([a, b, c]).write(to: ProjectsFile(folder: carrier).url)
    let host = CloneHost(writing: carrier)
    host.worktrees = [a: listed([notPushed("one")]), b: listed(), c: listed([notPushed("two")])]
    let model = projectsModel(host, repo: { _ in nil })
    await model.refresh()
    await model.refreshUnpushed()
    #expect(host.worktreesAsked == [[a, b, c]])
    #expect(model.unpushed == [a, c])

    // the next read: b now has work to lose, c is refused in its own entry and so keeps what was known, a is clean again
    host.worktrees = [a: listed(), b: listed([notPushed("three")])]
    await model.refreshUnpushed()
    #expect(host.worktreesAsked.count == 2 && model.unpushed == [b, c])

    // a host that does not answer leaves everything as it was
    host.failure = ControlError.remote(.projectsNeedNewerHost)
    await model.refreshUnpushed()
    #expect(model.unpushed == [b, c])
}

@MainActor @Test func theWorktreesOfOneProjectGoThroughTheBatchedRequestAndAFoldersRefusalIsThrownInTheHostsWords() async throws {
    let carrier = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: carrier) }
    let host = CloneHost(writing: carrier)
    host.worktrees = ["/p/app": listed([notPushed("x")])]
    let model = projectsModel(host, repo: { _ in nil })
    #expect(try await model.worktrees(of: "/p/app").worktrees.count == 1)
    #expect(host.worktreesAsked == [["/p/app"]])
    await #expect(throws: ControlError.remote(Refusal(code: "folder.missing", text: "That folder does not exist"))) { _ = try await model.worktrees(of: "/p/none") }
}

// MARK: the switch of Carrier, from the host

@MainActor @Test func theSwitchOfCarrierIsWhatTheHostsEngineWatchesAndATurnKeepsWhatTheHostAnswered() async throws {
    let host = CloneHost()
    host.watched = ["AshuLab/carrier"]
    let model = projectsModel(host, repo: { _ in nil })
    // until the host has said, the row cannot tell
    #expect(model.watchRow(repo: "acme/web").canChange == false && model.watchRow(repo: "acme/web").problem != nil)
    await model.refreshWatched()
    #expect(model.watchedRepos == ["AshuLab/carrier"] && model.engineRunning)
    #expect(model.watchRow(repo: "ashulab/Carrier").isOn && model.watchRow(repo: "acme/web").isOn == false && model.watchRow(repo: "acme/web").canChange)
    #expect(model.watchRow(repo: nil).canChange == false)

    await model.setWatching(true, repo: "acme/web")
    #expect(host.watchesAsked == ["watch acme/web"] && model.watchedRepos == ["AshuLab/carrier", "acme/web"] && model.watchRow(repo: "acme/web").isOn)
    #expect(model.watchOutcome == .applied && model.watchFailure == nil)

    // a stopped engine is the one that says nobody was there to ask, and the row says it reads the change when it starts
    host.engineOutcome = .nobody
    await model.setWatching(false, repo: "ACME/web")
    #expect(host.watchesAsked.last == "unwatch ACME/web" && model.watchedRepos == ["AshuLab/carrier"] && model.engineRunning == false)
    #expect(model.watchRow(repo: "acme/web").detail == Copy.projectsWatchOffStopped(repo: "acme/web", bundle: english.bundle, locale: english.locale))

    // a host that refuses says why, in the row's words, and the list stays
    host.failure = ControlError.remote(Refusal(code: "config.problem", text: "engine.json: repos.0.name must not be blank"))
    await model.setWatching(true, repo: "acme/web")
    #expect(model.watchFailure == "engine.json: repos.0.name must not be blank" && model.watchedRepos == ["AshuLab/carrier"])
    #expect(model.watchRow(repo: "acme/web").problem == "engine.json: repos.0.name must not be blank")
}

@MainActor @Test func aHostThatCannotSayWhatItWatchesLeavesTheRowSayingItCannotTell() async throws {
    let host = CloneHost()
    host.failure = ControlError.remote(.configNeedsNewerHost)
    let model = projectsModel(host, repo: { _ in nil })
    await model.refreshWatched()
    #expect(model.watchedRepos == nil)
    #expect(model.watchRow(repo: "acme/web").problem == Copy.projectsWatchNoEngine(bundle: english.bundle, locale: english.locale))
}

// MARK: deleting a folder on a server

@MainActor @Test func deletingAFolderOnAServerIsBlockedWithALineForEachThingThatHoldsWorkAndGoesWhenNothingDoes() async throws {
    let carrier = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: carrier) }
    try entries(["/srv/app", "/srv/other"]).write(to: ProjectsFile(folder: carrier).url)
    let host = CloneHost(writing: carrier)
    host.deletion = .blocked([.init(path: "/srv/app", kind: .main, reason: .uncommitted), .init(path: "/w/a-fix", kind: .worktree, reason: .sessionOpen), .init(path: "/w/a-spike", kind: .worktree, reason: .notPushed)])
    let model = projectsModel(host, repo: { _ in nil }, local: false)
    await model.refresh()
    #expect(try await model.deleteFolderOnHost(path: "/srv/app") == .blocked([
        Copy.projectsDeleteUncommitted(name: "app", bundle: english.bundle, locale: english.locale),
        Copy.projectsDeleteWorktreeSessionOpen(branch: "a-fix", bundle: english.bundle, locale: english.locale),
        Copy.projectsDeleteNotPushed(name: "a-spike", bundle: english.bundle, locale: english.locale),
    ]))
    // nothing was touched: the project is still listed
    #expect(model.rows.map(\.path) == ["/srv/app", "/srv/other"])

    host.deletion = .deleted(path: "/srv/app", removedWorktrees: ["/w/a-fix"], leftWorktrees: [.init(path: "/me/app-spike", kind: .own)])
    #expect(try await model.deleteFolderOnHost(path: "/srv/app") == .deleted(left: ["/me/app-spike"]))
    #expect(host.deletesAsked == ["/srv/app", "/srv/app"] && model.rows.map(\.path) == ["/srv/other"])
}

@MainActor @Test func aProjectCarrierDidNotMakeIsNeverAskedToTheHostToDeleteAndTheHostsRefusalIsThrown() async throws {
    let carrier = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: carrier) }
    try Data(#"{"projects":[{"path":"/srv/mine","origin":"added"},{"path":"/srv/made","origin":"created"}]}"#.utf8).write(to: ProjectsFile(folder: carrier).url)
    let host = CloneHost(writing: carrier)
    let model = projectsModel(host, repo: { _ in nil }, local: false)
    await model.refresh()
    await #expect(throws: ProjectTrashError(words: Copy.projectsDeleteOnlyMade(bundle: english.bundle, locale: english.locale))) { _ = try await model.deleteFolderOnHost(path: "/srv/mine") }
    #expect(host.deletesAsked.isEmpty)
    host.failure = ControlError.remote(Refusal(code: "project.folderMissing", text: "The folder of /srv/made is already gone; remove the project instead"))
    await #expect(throws: ControlError.remote(Refusal(code: "project.folderMissing", text: "The folder of /srv/made is already gone; remove the project instead"))) { _ = try await model.deleteFolderOnHost(path: "/srv/made") }
}

@Test func theQuestionBeforeDeletingOnAServerNamesTheServerAndItsSizeWhenKnown() {
    let size = ByteCountFormatter.string(fromByteCount: 3_000_000, countStyle: .file)
    #expect(deleteFromServerWords(host: "build box", bytes: nil, bundle: english.bundle, locale: english.locale) == Copy.projectsDeleteFromServer(host: "build box", bundle: english.bundle, locale: english.locale))
    #expect(deleteFromServerWords(host: "build box", bytes: 3_000_000, bundle: english.bundle, locale: english.locale) == Copy.projectsDeleteFromServerSized(size: size, host: "build box", bundle: english.bundle, locale: english.locale))
    #expect(deleteFromServerWords(host: "caja", bytes: nil, bundle: spanish.bundle, locale: spanish.locale).contains("caja"))
}

// MARK: pictures, by host

/// The picture `images` has for `ref` once the ask a read starts has been answered, nil when it has none after a while.
@MainActor private func settled(_ images: ProjectIconImages, _ ref: ProjectIconImageRef, tries: Int = 200) async -> Data? {
    for _ in 0..<tries {
        if let data = images.data(for: ref) { return data }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return nil
}

@MainActor @Test func aPictureIsAskedOfTheHostOnceAndKeptByProjectAndName() async throws {
    let png = ProjectIconImage(mime: .png, data: Data([0x89, 0x50, 0x4E, 0x47, 1]))
    let host = CloneHost()
    host.iconImage = png
    let images = ProjectIconImages(host: host)
    let ref = ProjectIconImageRef(path: "/p/app", name: "a.png")
    // the first read draws nothing and starts the ask; later reads are the kept bytes
    #expect(images.data(for: ref) == nil)
    #expect(await settled(images, ref) == png.data && images.data(for: ref) == png.data && images.data(for: ref) == png.data)
    // a new name for the same project is a new picture; the old name is still kept
    let replaced = ProjectIconImageRef(path: "/p/app", name: "b.png")
    #expect(await settled(images, replaced) == png.data && images.data(for: ref) == png.data)
    #expect(host.iconAsks == 2)

    // a host with no picture, or that cannot answer, leaves nothing and is asked again the next time a tile reads
    let empty = CloneHost()
    let none = ProjectIconImages(host: empty)
    #expect(await settled(none, ref, tries: 10) == nil)
    let asked = empty.iconAsks
    empty.failure = ControlError.closed
    #expect(await settled(none, ref, tries: 10) == nil && empty.iconAsks > asked && asked >= 1)
}
