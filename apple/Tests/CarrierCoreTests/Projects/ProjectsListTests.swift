import CoreGraphics
import Foundation
import Testing
@testable import CarrierCore

// The Projects page's list: the remote read from the repository, the rows, adding a folder, and the model that follows the file.

private func temporaryFolder() throws -> String {
    let folder = NSTemporaryDirectory() + "carrier-projects-list-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    return folder
}

@Test func anSshAliasOfGitHubIsAGitHubRemoteOnceSshSaysSo() {
    let resolved = ["github.com-emu": "github.com", "work": "ssh.github.com", "gitlab-me": "gitlab.com", "Mixed": "GitHub.com", "alias": "github.com"]
    let resolve: (String) -> String? = { resolved[$0] }
    for url in ["git@github.com-emu:acme/app.git", "ssh://git@github.com-emu/acme/app.git", "git@work:acme/app", "ssh://git@work:443/acme/app.git", "git@Mixed:acme/app.git/"] {
        #expect(gitHubRepo(fromRemote: url, resolvingHost: resolve) == "acme/app", Comment(rawValue: url))
    }
    // in the scp form the `:` ends the host, so a number before the `/` is an owner and not a port; only the URL form has a port
    for (url, repo) in [("git@alias:123/app.git", "123/app"), ("git@alias:2024/2024.git", "2024/2024"), ("ssh://git@alias:2222/123/app.git", "123/app"), ("ssh://git@alias/123/app", "123/app")] {
        #expect(gitHubRepo(fromRemote: url, resolvingHost: resolve) == repo, Comment(rawValue: url))
    }
    // a host ssh does not send to GitHub, one it cannot say, and a shape that is not a repository are not
    for url in ["git@gitlab-me:acme/app.git", "git@unknown:acme/app.git", "git@github.com-emu:acme", "git@github.com-emu:acme/app/extra.git", "https://github.com-emu/acme/app.git"] {
        #expect(gitHubRepo(fromRemote: url, resolvingHost: resolve) == nil, Comment(rawValue: url))
    }
    // without a resolver an alias stays unknown, and a host that cannot be one (an option) is never asked
    #expect(gitHubRepo(fromRemote: "git@github.com-emu:acme/app.git") == nil)
    var asked: [String] = []
    #expect(gitHubRepo(fromRemote: "git@-oProxyCommand=x:acme/app.git", resolvingHost: { asked.append($0); return "github.com" }) == nil)
    #expect(asked.isEmpty)
}

private struct SshAliasFixture: Decodable {
    struct Aliased: Decodable { let remote: String, host: String, path: String }
    let aliased: [Aliased]
    let notAliased: [String]
}

// The twin of `sshAliasOf` in src/sessions/folder.test.ts: both run the one table, so the engine and the app read the same remotes as aliases.
@Test func anSshRemoteIsReadAsAnAliasLikeTheEngineReadsItFromTheSharedTable() throws {
    let table = try JSONDecoder().decode(SshAliasFixture.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("ssh-alias.json")))
    #expect(table.aliased.count >= 6)
    for row in table.aliased {
        let found = sshAliasedRemote(row.remote)
        #expect(found?.host == row.host && found?.path == row.path, Comment(rawValue: row.remote))
    }
    for remote in table.notAliased { #expect(sshAliasedRemote(remote) == nil, Comment(rawValue: remote)) }
}

@MainActor @Test func aFolderThatWasNotARepositoryAndBecomesOneShowsTheRepositoryPageAndIsMatchedByItsOrigin() async throws {
    let carrier = try temporaryFolder()
    let work = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    for name in ["notes", "clone"] { try FileManager.default.createDirectory(atPath: work + "/" + name, withIntermediateDirectories: true) }
    try FileManager.default.createDirectory(atPath: work + "/clone/.git", withIntermediateDirectories: true)
    try Data("[remote \"origin\"]\n\turl = git@github.com:acme/notes.git\n".utf8).write(to: URL(fileURLWithPath: work + "/clone/.git/config"))
    // the default remote reads the folder's own `.git/config`, as it does in the app
    let model = projectsModel(CloneHost(writing: carrier))
    await model.refresh()
    #expect(await model.add(folder: work + "/notes") == .added(work + "/notes"))
    var row = try #require(model.rows.first)
    #expect(row.isGit == false && row.repo == nil)
    let plain = ProjectPage(for: row)
    #expect(plain.git == false)
    // another clone of a repository the folder is not yet one of is a project of its own...
    #expect(model.projectOfClone(at: work + "/clone", repo: "acme/notes") == nil)
    // ...and once the folder becomes a repository with that origin, the next time the list is read its page is the repository's, and it is matched like any other
    try FileManager.default.createDirectory(atPath: work + "/notes/.git", withIntermediateDirectories: true)
    try Data("[remote \"origin\"]\n\turl = https://github.com/Acme/Notes\n".utf8).write(to: URL(fileURLWithPath: work + "/notes/.git/config"))
    await model.refresh()
    row = try #require(model.rows.first)
    #expect(row.isGit && row.repo == "Acme/Notes")
    #expect(ProjectPage(for: row).git)
    #expect(model.projectOfClone(at: work + "/clone", repo: "acme/notes")?.path == work + "/notes")
    #expect(await model.add(folder: work + "/clone") == .existing(work + "/notes"))
}

@MainActor @Test func locateRefusesAFolderWhoseWorktreeDirectoryIsAnotherProjectsAndNamesIt() async throws {
    let carrier = try temporaryFolder()
    let work = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    let gone = work + "/gone", kept = work + "/kept", clash = work + "/clash", free = work + "/free"
    for folder in [kept, clash, free] { try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true) }
    let repos = [gone: "acme/app", kept: "acme/app", clash: "acme/app", free: "other/app"]
    let file = ProjectsFile(folder: carrier)
    try Data(#"{"projects":[{"path":"\#(gone)","origin":"cloned"},{"path":"\#(kept)","name":"Kept","origin":"added"}]}"#.utf8).write(to: file.url)
    let model = projectsModel(CloneHost(writing: file.folder), repo: { repos[$0] })
    await model.refresh()
    #expect(await model.locate(path: gone, to: clash) == false)
    #expect(model.failure == "The worktrees of Kept already use the folder acme/app; two projects cannot share it")
    #expect(model.rows.map(\.path) == [gone, kept])
    #expect(await model.locate(path: gone, to: free))
    #expect(model.rows.map(\.path) == [free, kept])
}

@MainActor @Test func addRefusesFoldersThatCannotBeProjectsWithTheirReasonAndWritesNothing() async throws {
    let carrier = try temporaryFolder()
    let work = try temporaryFolder()
    let unreadable = work + "/unreadable"
    defer {
        _ = chmod(unreadable, 0o755)
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    let fm = FileManager.default
    try fm.createDirectory(atPath: carrier + "/engine/repos/acme/app", withIntermediateDirectories: true)
    try fm.createDirectory(atPath: carrier + "/sessions/worktrees/acme/wt", withIntermediateDirectories: true)
    let filePath = work + "/file.txt"
    try Data().write(to: URL(fileURLWithPath: filePath))
    try fm.createDirectory(atPath: unreadable, withIntermediateDirectories: true)
    #expect(chmod(unreadable, 0o000) == 0)
    try fm.createDirectory(atPath: work + "/main/.git/worktrees/wt", withIntermediateDirectories: true)
    try Data("../..\n".utf8).write(to: URL(fileURLWithPath: work + "/main/.git/worktrees/wt/commondir"))
    try fm.createDirectory(atPath: work + "/linked-wt", withIntermediateDirectories: true)
    try Data("gitdir: ../main/.git/worktrees/wt\n".utf8).write(to: URL(fileURLWithPath: work + "/linked-wt/.git"))
    let ordinary = work + "/ordinary"
    try fm.createDirectory(atPath: ordinary, withIntermediateDirectories: true)

    let projectsFile = ProjectsFile(folder: carrier)
    let model = projectsModel(CloneHost(writing: projectsFile.folder), repo: { _ in nil })
    await model.refresh()

    for (bad, expected) in [
        (carrier + "/engine/repos/acme/app", "Carrier's own engine folder"),
        (carrier + "/sessions/worktrees/acme/wt", "Carrier's own sessions/worktrees folder"),
        (filePath, "not a folder"),
        (unreadable, "cannot be read"),
        (work + "/linked-wt", "worktree linked to another project"),
    ] {
        #expect(await model.add(folder: bad) == nil, Comment(rawValue: bad))
        #expect(model.failure?.contains(expected) == true, Comment(rawValue: "\(bad): \(String(describing: model.failure))"))
        #expect(fm.fileExists(atPath: projectsFile.url.path) == false)
    }

    #expect(await model.add(folder: ordinary) == .added(ordinary))
    #expect(model.failure == nil)
    let before = try Data(contentsOf: projectsFile.url)
    #expect(await model.add(folder: work + "/linked-wt") == nil)
    #expect(model.failure?.contains("worktree linked to another project") == true)
    #expect(try Data(contentsOf: projectsFile.url) == before)
}

@MainActor @Test func aFileThatDoesNotMatchBlocksAddAndTheModelWritesNothing() async throws {
    let folder = try temporaryFolder()
    let project = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: folder)
        try? FileManager.default.removeItem(atPath: project)
    }
    let file = ProjectsFile(folder: folder)
    let bad = Data("{".utf8)
    try bad.write(to: file.url)
    let model = projectsModel(CloneHost(writing: file.folder), repo: { _ in nil })
    await model.refresh()
    #expect(model.problems.map(\.message) == ["is not valid JSON"])
    #expect(await model.add(folder: project) == nil)
    #expect(try Data(contentsOf: file.url) == bad)
}

@Test func theTagRulesTrimLowercaseDropBlanksAndPreventRepeats() {
    #expect(normalizedProjectTag("  Swift ") == "swift")
    #expect(normalizedProjectTag("   \n") == nil)
    #expect(normalizedProjectTags(["  Swift ", "MACOS", "swift", "  ", "macos", "cli"]) == ["swift", "macos", "cli"])
    #expect(addingProjectTag("  Work ", to: ["swift"]) == ["swift", "work"])
    #expect(addingProjectTag("SWIFT", to: ["swift", "work"]) == ["swift", "work"])
    #expect(addingProjectTag("   ", to: ["swift"]) == ["swift"])
    #expect(removingProjectTag("swift", from: ["swift", "work"]) == ["work"])
}

@Test func aRowCarriesItsTilePinAndTagsFromTheEntry() throws {
    let entries = try readProjects(Data(#"""
    {"projects":[
      {"path":"/a/carrier","origin":"cloned","name":"Carrier","pinned":true,"tags":["swift"],"icon":{"color":"teal","mark":"bolt"}},
      {"path":"/a/notes","origin":"added"}
    ]}
    """#.utf8), bundle: english.bundle, locale: english.locale)
    let rows = testRows(entries, remote: { _ in nil })
    #expect(rows[0].pinned && rows[0].tags == ["swift"] && rows[0].customName == "Carrier")
    #expect(rows[0].tile == ProjectTile(name: "Carrier", color: .named(.teal), content: .mark(.bolt)))
    #expect(rows[1].pinned == false && rows[1].tags.isEmpty && rows[1].customName == nil && rows[1].folderName == "notes")
    #expect(rows[1].tile == ProjectTile(name: "notes", color: .hashed(projectColorIndex("notes", count: 24)), content: .initials("NO")))
}

@MainActor @Test func choosingAnImageSendsItSmallToTheHostAndChoosingColorOrMarkAfterwardsAsksTheHostToClearIt() async throws {
    let folder = try temporaryFolder()
    let sourceDir = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: folder)
        try? FileManager.default.removeItem(atPath: sourceDir)
    }
    let file = ProjectsFile(folder: folder)
    try Data(#"{"projects":[{"path":"/a/carrier","origin":"cloned","icon":{"color":"teal","mark":"bolt"}}]}"#.utf8).write(to: file.url)
    let host = CloneHost(writing: file.folder)
    let model = projectsModel(host, repo: { _ in nil })
    await model.refresh()

    func writePNG(_ name: String) throws -> URL {
        let url = URL(fileURLWithPath: sourceDir + "/" + name)
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let context = try #require(CGContext(
            data: nil, width: 400, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let cg = try #require(context.makeImage())
        try ProjectIconStore.pngData(from: cg, maxPixelSize: 400).write(to: url)
        return url
    }

    // the host gets a picture it can take, and the row names the one it keeps
    #expect(await model.setIconImage(from: try writePNG("one.png"), path: "/a/carrier"))
    let sent = try #require(host.images.first)
    #expect(host.images.count == 1 && sent.path == "/a/carrier" && sent.image.mime == .png && sent.image.data.count <= ProjectIconImage.maxBytes)
    let firstImage = try #require(model.rows[0].iconImage)
    #expect(model.rows[0].tile.image == ProjectIconImageRef(path: "/a/carrier", name: firstImage))

    // choosing a colour or a mark afterwards asks the host to clear the image, and a reset clears all three
    #expect(await model.setIconColor(.orange, path: "/a/carrier"))
    #expect(model.rows[0].iconImage == nil && model.rows[0].iconColor == .orange)
    #expect(host.changes.last == .updateIcon(path: "/a/carrier", color: .set("orange"), clearImage: true))
    #expect(await model.setIconImage(from: try writePNG("two.png"), path: "/a/carrier"))
    #expect(await model.setIconMark(.star, path: "/a/carrier"))
    #expect(model.rows[0].iconImage == nil && model.rows[0].iconMark == .star)
    #expect(await model.setIconImage(from: try writePNG("three.png"), path: "/a/carrier"))
    #expect(await model.resetIcon(path: "/a/carrier"))
    #expect(model.rows[0].iconColor == nil && model.rows[0].iconMark == nil && model.rows[0].iconImage == nil)
    #expect(host.changes.last == .updateIcon(path: "/a/carrier", color: .clear, mark: .clear, clearImage: true))

    // a file that is not an image records a failure and sends nothing
    let sentBefore = host.images.count
    let badFile = URL(fileURLWithPath: sourceDir + "/bad.png")
    try Data("not an image".utf8).write(to: badFile)
    #expect(await model.setIconImage(from: badFile, path: "/a/carrier") == false)
    #expect(model.failure != nil && host.images.count == sentBefore && model.rows[0].iconImage == nil)

    // a host that refuses the picture says why in its own words, and the row stays as it was
    host.failure = ControlError.remote(Refusal(code: "project.imageNotAllowed", params: ["mime": "image/png"], text: "The image is not the image/png it says it is; only PNG and JPEG icons are kept"))
    #expect(await model.setIconImage(from: try writePNG("four.png"), path: "/a/carrier") == false)
    #expect(model.failure == "The image is not the image/png it says it is; only PNG and JPEG icons are kept")
}

@MainActor @Test func changingTheDefaultCloneFolderWritesChatJsonAndRefusesCarrierFolders() async throws {
    let carrier = try temporaryFolder()
    let target = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: target)
    }
    let chatFile = URL(fileURLWithPath: CarrierPlaces(folder: carrier).sessionsConfig)
    try Data(#"{"logLevel":"debug"}"#.utf8).write(to: chatFile)
    let model = projectsModel(CloneHost(writing: carrier), repo: { _ in nil })
    // the host says where its projects folder is; until it has, the model says none
    #expect(model.projectsPath.isEmpty)
    await model.refresh()
    #expect(model.projectsPath == carrier + "/projects" && model.carrierFolder == carrier && model.home == "/Users/x")

    // Refuses Carrier's own folder and leaves the current path unchanged.
    await model.changeProjectsFolder(to: carrier + "/engine")
    #expect(model.projectsFolderProblem?.contains("Carrier's own engine folder") == true)
    #expect(model.projectsPath == carrier + "/projects")

    // Valid folder writes projectsFolder while preserving other keys.
    await model.changeProjectsFolder(to: target)
    #expect(model.projectsFolderProblem == nil)
    #expect(model.projectsPath == target)
    let saved = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: chatFile)) as? [String: Any])
    #expect(saved["projectsFolder"] as? String == target && saved["logLevel"] as? String == "debug")
}

// MARK: last active and its order

private func session(_ base: String, _ ago: TimeInterval, now: Date) -> SessionRow {
    SessionRow(id: UUID().uuidString, title: "t", workspace: "w", agent: "a", state: .idle, updatedAt: now.addingTimeInterval(-ago), folder: base + "/wt", base: base)
}

@Test func lastActiveIsTheNewestSessionOfTheProjectsBaseFolderWrittenAnyWayAndNilForNone() {
    let home = "/Users/ana"
    let now = Date()
    let rows = [ProjectRow(path: "~/real", name: "real", repo: nil), ProjectRow(path: "/Users/ana/other", name: "other", repo: nil), ProjectRow(path: "/Users/x/none", name: "none", repo: nil)]
    let sessions = [
        session(home + "/real/", 500, now: now),  // trailing slash
        session("~/real", 100, now: now),  // written with ~
        session(home + "/real", 900, now: now),
        session(home + "/other", 700, now: now),
        session(home + "/real/inside", 1, now: now),  // a folder inside is not the project's base folder
    ]
    let joined = projectsWithLastActive(rows, sessions: sessions, home: home)
    #expect(joined.map(\.lastActive) == [now.addingTimeInterval(-100), now.addingTimeInterval(-700), nil])
    #expect(projectsWithLastActive(rows, sessions: [], home: home).allSatisfy { $0.lastActive == nil })
}

@MainActor @Test func eachChangeOfTheModelIsTheRequestThatAsksForIt() async throws {
    let carrier = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: carrier) }
    let file = ProjectsFile(folder: carrier)
    try Data(#"{"projects":[{"path":"/a/app","origin":"added","tags":["x"]}]}"#.utf8).write(to: file.url)
    let host = CloneHost(writing: carrier)
    let model = projectsModel(host, repo: { _ in nil })
    await model.refresh()
    _ = await model.setName("  Mine ", path: "/a/app")
    _ = await model.setName(" ", path: "/a/app")
    _ = await model.setPinned(true, path: "/a/app")
    _ = await model.setPinned(false, path: "/a/app")
    _ = await model.setHidden(true, path: "/a/app")
    _ = await model.addTag(" Swift ", path: "/a/app")
    _ = await model.removeTag("x", path: "/a/app")
    _ = await model.setDefault(.agent, "claude", path: "/a/app")
    _ = await model.setStart(NewSessionStart(agent: "claude", model: "", effort: "high", access: ["mode": "plan"]), path: "/a/app")
    _ = await model.setIconColor(.teal, path: "/a/app")
    _ = await model.resetIcon(path: "/a/app")
    _ = await model.saveActions(path: "/a/app", actions: [ProjectAction(name: "Setup", command: "make", when: .afterClone)])
    #expect(await model.saveActions(path: "/a/app", actions: [ProjectAction(name: " ", command: "make", when: .afterClone)]) == false)
    #expect(host.changes == [
        .update(path: "/a/app", name: .set("Mine")), .update(path: "/a/app", name: .clear),
        .update(path: "/a/app", pinned: true), .update(path: "/a/app", pinned: false),
        .update(path: "/a/app", hidden: true),
        .updateTags(path: "/a/app", add: [" Swift "], remove: []), .updateTags(path: "/a/app", add: [], remove: ["x"]),
        .updateDefaults(path: "/a/app", changes: ["agent": .text("claude")]),
        .updateDefaults(path: "/a/app", changes: ["agent": .text("claude"), "model": .remove, "effort": .text("high"), "access": .map(["mode": "plan"])]),
        .updateIcon(path: "/a/app", color: .set("teal"), clearImage: true),
        .updateIcon(path: "/a/app", color: .clear, mark: .clear, clearImage: true),
        .updateActions(path: "/a/app", actions: [ProjectAction(name: "Setup", command: "make", when: .afterClone)]),
    ])
}

@MainActor @Test func locateChecksTheFolderThenPointsTheProjectAtItAndKeepsTheRest() async throws {
    let carrier = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: carrier) }
    let moved = carrier + "/moved/app", taken = carrier + "/taken"
    for folder in [moved, taken] { try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true) }
    let file = ProjectsFile(folder: carrier)
    let gone = carrier + "/gone/app"
    try Data(#"{"projects":[{"path":"\#(gone)","name":"App","origin":"cloned","tags":["x"]},{"path":"\#(taken)","origin":"added"}]}"#.utf8).write(to: file.url)
    let model = projectsModel(CloneHost(writing: file.folder), repo: { _ in nil })
    await model.refresh()
    #expect(model.rows.first?.status == .notFound)

    // a folder that does not exist, a file and another project's folder write nothing
    #expect(await model.locate(path: gone, to: carrier + "/still/gone") == false)
    #expect(model.failure == "That folder does not exist")
    #expect(await model.locate(path: gone, to: taken) == false)
    #expect(model.failure == "That folder is already a project")
    #expect(model.rows.map(\.path) == [gone, taken])

    #expect(await model.locate(path: gone, to: moved))
    #expect(model.failure == nil)
    #expect(model.rows.map(\.path) == [moved, taken])
    #expect(model.rows[0].name == "App" && model.rows[0].tags == ["x"] && model.rows[0].status == .ready)
}

@Test func newSessionHereStartsOnTheProjectsOwnHostAndWaitsOnlyForThatHostAndTheFolder() {
    let row = ProjectRow(path: "/p/web", name: "Web", repo: nil)
    let gone = ProjectRow(path: "/p/web", name: "Web", repo: nil, status: .notFound)
    #expect(ProjectNewSession(row: row, hostDown: false) == .ready && ProjectNewSession(row: row, hostDown: false).isEnabled)
    #expect(ProjectNewSession(row: row, hostDown: true) == .hostDown && ProjectNewSession(row: row, hostDown: true).isEnabled == false)
    #expect(ProjectNewSession(row: gone, hostDown: false) == .folderGone && ProjectNewSession(row: gone, hostDown: false).isEnabled == false)
    // the host not answering is the reason said first
    #expect(ProjectNewSession(row: gone, hostDown: true) == .hostDown)
}

@Test func aProjectsPlaceNamesItsHostWhenItIsNotTheOneInUseAndItsActionsScreen() {
    let inUse = SettingsPlace.project("/p/web")
    #expect(inUse == SettingsPlace(.projects, path: ["/p/web"]))
    #expect(inUse.projectFolder == "/p/web" && inUse.projectHost == nil && inUse.showsProjectActions == false)
    let there = SettingsPlace.project("/srv/web", host: "host-1", actions: true)
    #expect(there.projectFolder == "/srv/web" && there.projectHost == "host-1" && there.showsProjectActions)
    let actions = SettingsPlace.project("/p/web", actions: true)
    #expect(actions.projectHost == nil && actions.showsProjectActions)
    #expect(SettingsPlace(.projects).projectFolder == nil && SettingsPlace(.sessions, path: ["x"]).projectFolder == nil)
}

// The sidebar compares folders as it draws, and macOS takes about 30 ms to look at any path in /home. `/home` is a link on a Mac, so one that was looked for says where it leads.
@Test func aFolderOfALinuxHostIsComparedWithoutLookingForItOnThisMac() {
    #expect(normalizedFolder("/home/.") == "/home")
    #expect(normalizedFolder("/home/someone/dev/../thing/") == "/home/someone/thing")
    #expect(isSameFolder("/home/someone/dev/thing", "/home/someone/dev/other") == false)
    // one that leaves /home is a folder of this Mac
    #expect(normalizedFolder("/home/..\(NSHomeDirectory())") == normalizedFolder(NSHomeDirectory()))
}
