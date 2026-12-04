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

@Test func aGitHubRemoteIsReadInEveryFormGitUses() {
    for url in ["git@github.com:AshuLab/carrier.git", "https://github.com/AshuLab/carrier", "https://github.com/AshuLab/carrier.git/", "ssh://git@github.com/AshuLab/carrier.git", "https://me@github.com/AshuLab/carrier.git"] {
        #expect(gitHubRepo(fromRemote: url) == "AshuLab/carrier", Comment(rawValue: url))
    }
    for url in ["git@gitlab.com:a/b.git", "https://github.com/AshuLab", "https://github.com/a/b/c", "/Users/me/other", "", "https://example.com/github.com/a/b"] {
        #expect(gitHubRepo(fromRemote: url) == nil, Comment(rawValue: url))
    }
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

@Test func theOriginOfARepositoryThatIsAnSshAliasOfGitHubIsItsRepository() throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    try FileManager.default.createDirectory(atPath: folder + "/.git", withIntermediateDirectories: true)
    try Data("[remote \"origin\"]\n\turl = git@github.com-emu:acme/app.git\n".utf8).write(to: URL(fileURLWithPath: folder + "/.git/config"))
    #expect(originRepo(ofFolder: folder) == nil)
    #expect(originRepo(ofFolder: folder, resolvingHost: { $0 == "github.com-emu" ? "github.com" : nil }) == "acme/app")
}

/// An `ssh` that answers once it is let: the first question waits at the gate, so a test can do something while `ssh` is being asked.
private final class GatedRunner: ProcessRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var gate: CheckedContinuation<Void, Never>?
    private var opened = false
    private var questions: [String] = []

    var asked: [String] { lock.withLock { questions } }

    func run(_ command: ProcessCommand) async throws -> ProcessResult {
        let first = lock.withLock { () -> Bool in
            questions.append(command.arguments.last ?? "")
            return questions.count == 1
        }
        if first {
            await withCheckedContinuation { continuation in
                lock.withLock { if opened { continuation.resume() } else { gate = continuation } }
            }
        }
        return ProcessResult(output: "hostname github.com\n", status: 0)
    }

    func open() {
        lock.withLock {
            opened = true
            gate?.resume()
            gate = nil
        }
    }

    func spawnDetached(_ command: ProcessCommand, log: String) throws -> any SpawnedProcess { fatalError("not used") }
    func detectShell() async -> Detection? { nil }
}

@MainActor @Test func aCloneThroughAnAliasNoRowHasUsedIsTheProjectOfItsRepositoryAndNotAnotherOne() async throws {
    let carrier = try temporaryFolder()
    let work = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    // the same repository cloned twice, once through each of two aliases (two accounts) that ssh has not been asked about yet
    for (name, host) in [("first", "alias-one"), ("second", "alias-two")] {
        try FileManager.default.createDirectory(atPath: work + "/\(name)/.git", withIntermediateDirectories: true)
        try Data("[remote \"origin\"]\n\turl = git@\(host):acme/app.git\n".utf8).write(to: URL(fileURLWithPath: work + "/\(name)/.git/config"))
    }
    let runner = FakeProcessRunner(runs: [.success(ProcessResult(output: "hostname github.com\n", status: 0))])
    let model = ProjectsModel(host: CloneHost(writing: carrier), file: ProjectsFile(folder: carrier), bundle: english.bundle, locale: english.locale, aliases: SSHHostAliases(runner: runner))
    #expect(await model.add(folder: work + "/first") == .added(work + "/first"))
    // Add waits for ssh to say where the new folder's host goes before it decides, so the second clone is the first project and not a second one
    #expect(await model.add(folder: work + "/second") == .existing(work + "/first"))
    #expect(model.rows.count == 1)
    #expect(Set(runner.ran.compactMap(\.arguments.last)) == ["alias-one", "alias-two"])
}

@MainActor @Test func addDecidesWithWhatItKnowsWhenSshDoesNotAnswerInTime() async throws {
    let carrier = try temporaryFolder()
    let work = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    try FileManager.default.createDirectory(atPath: work + "/app/.git", withIntermediateDirectories: true)
    try Data("[remote \"origin\"]\n\turl = git@stuck-alias:acme/app.git\n".utf8).write(to: URL(fileURLWithPath: work + "/app/.git/config"))
    let runner = GatedRunner() // ssh never answers until the test lets it
    let model = ProjectsModel(host: CloneHost(writing: carrier), file: ProjectsFile(folder: carrier), bundle: english.bundle, locale: english.locale, aliases: SSHHostAliases(runner: runner, patience: .milliseconds(100)))
    let started = ContinuousClock.now
    #expect(await model.add(folder: work + "/app") == .added(work + "/app"))
    // it waited for ssh as long as its patience; that it came back at all, with the gate still shut, is that it does not wait for ever (no upper bound on the time: a loaded machine delays it)
    #expect(ContinuousClock.now - started >= .milliseconds(100))
    runner.open()
    await model.settleAliases()
    #expect(model.rows.first?.repo == "acme/app") // the row catches up when ssh answers
}

@MainActor @Test func anAliasMetWhileSshIsBeingAskedForAnotherIsAskedForToo() async throws {
    let carrier = try temporaryFolder()
    let work = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    for (name, host) in [("app", "alias-one"), ("tool", "alias-two")] {
        try FileManager.default.createDirectory(atPath: work + "/\(name)/.git", withIntermediateDirectories: true)
        try Data("[remote \"origin\"]\n\turl = git@\(host):acme/\(name).git\n".utf8).write(to: URL(fileURLWithPath: work + "/\(name)/.git/config"))
    }
    let runner = GatedRunner()
    let model = ProjectsModel(host: CloneHost(writing: carrier), file: ProjectsFile(folder: carrier), bundle: english.bundle, locale: english.locale, aliases: SSHHostAliases(runner: runner))
    try Data(#"{"projects":[{"path":"\#(work)/app","origin":"added"}]}"#.utf8).write(to: ProjectsFile(folder: carrier).url)
    model.reload()
    for _ in 0..<5000 where runner.asked.isEmpty { await Task.yield() }
    #expect(runner.asked.isEmpty == false)
    // a second project, written by someone else, is read while ssh is still being asked about the first host (Add would wait for ssh)
    let both = #"{"projects":[{"path":"\#(work)/app","origin":"added"},{"path":"\#(work)/tool","origin":"added"}]}"#
    try Data(both.utf8).write(to: ProjectsFile(folder: carrier).url)
    model.reload()
    runner.open()
    await model.settleAliases()
    #expect(model.rows.map(\.repo) == ["acme/app", "acme/tool"])
    #expect(Set(runner.asked) == ["alias-one", "alias-two"])
}

@MainActor @Test func aProjectWhoseOriginIsAnSshAliasGetsItsRepositoryWhenSshHasAnswered() async throws {
    let carrier = try temporaryFolder()
    let work = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    try FileManager.default.createDirectory(atPath: work + "/app/.git", withIntermediateDirectories: true)
    try Data("[remote \"origin\"]\n\turl = git@github.com-emu:acme/app.git\n".utf8).write(to: URL(fileURLWithPath: work + "/app/.git/config"))
    let runner = FakeProcessRunner(runs: [.success(ProcessResult(output: "user git\nhostname github.com\nport 22\n", status: 0))])
    let model = ProjectsModel(host: CloneHost(writing: carrier), file: ProjectsFile(folder: carrier), bundle: english.bundle, locale: english.locale, aliases: SSHHostAliases(runner: runner))
    try Data(#"{"projects":[{"path":"\#(work)/app","origin":"added"}]}"#.utf8).write(to: ProjectsFile(folder: carrier).url)
    model.reload()
    // the first reading cannot wait for ssh: the row has no repository yet...
    #expect(model.rows.first?.repo == nil)
    // ...and takes it when ssh has answered, with no other reload
    await model.settleAliases()
    #expect(model.rows.first?.repo == "acme/app")
    // ssh is asked once for the host, not at each reading
    model.reload()
    await model.settleAliases()
    #expect(runner.ran.count == 1)
    #expect(runner.ran.first?.arguments == ["-G", "--", "github.com-emu"])
}

@Test func theRemoteIsReadFromTheOriginOfTheRepositoryAndFromNoOtherRemote() throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    #expect(originRepo(ofFolder: folder) == nil)
    try FileManager.default.createDirectory(atPath: folder + "/.git", withIntermediateDirectories: true)
    try Data("[remote \"upstream\"]\n\turl = git@github.com:other/thing.git\n[remote \"origin\"]\n\turl = git@github.com:AshuLab/carrier.git\n\tfetch = x\n".utf8).write(to: URL(fileURLWithPath: folder + "/.git/config"))
    #expect(originRepo(ofFolder: folder) == "AshuLab/carrier")
    try Data("[remote \"upstream\"]\n\turl = git@github.com:other/thing.git\n".utf8).write(to: URL(fileURLWithPath: folder + "/.git/config"))
    #expect(originRepo(ofFolder: folder) == nil)
    try Data("[remote \"origin\"]\n\turl = git@gitlab.com:a/b.git\n".utf8).write(to: URL(fileURLWithPath: folder + "/.git/config"))
    #expect(originRepo(ofFolder: folder) == nil)
}

@Test func aRowIsNamedAfterItsFolderAndSaysItsRepositoryOrElseItsPath() throws {
    let entries = try readProjects(Data(#"{"projects":[{"path":"/a/web","origin":"added"},{"path":"~/b","name":"Bee","origin":"cloned"}]}"#.utf8), bundle: english.bundle, locale: english.locale)
    let rows = projectRows(entries) { $0 == "~/b" ? "ana/bee" : nil }
    #expect(rows.map(\.name) == ["web", "Bee"])
    #expect(rows.map { $0.line(bundle: english.bundle, locale: english.locale) } == ["/a/web", "ana/bee"])
    #expect(rows.map(\.colorKey) == ["web", "b"])
    #expect(projectRows([]).isEmpty)
}

@Test func theProblemsOfTheFileAreSaidWithTheFieldNamed() {
    #expect(ProjectsProblem(path: "projects.1.name", message: "must not be blank").text(bundle: english.bundle, locale: english.locale) == "projects.json: projects.1.name must not be blank")
    #expect(ProjectsProblem(path: "(file)", message: "is not valid JSON").text(bundle: english.bundle, locale: english.locale) == "projects.json is not valid JSON")
}

@MainActor @Test func theModelListsTheFileAndAddsWithoutReopening() async throws {
    let folder = try temporaryFolder()
    let project = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: folder)
        try? FileManager.default.removeItem(atPath: project)
    }
    let model = ProjectsModel(host: CloneHost(writing: folder), file: ProjectsFile(folder: folder), bundle: english.bundle, locale: english.locale) { _ in nil }
    model.reload()
    #expect(model.rows.isEmpty && model.problems.isEmpty)
    #expect(await model.add(folder: project) == .added(project))
    #expect(model.rows.map(\.name) == [(project as NSString).lastPathComponent])
    let written = try Data(contentsOf: ProjectsFile(folder: folder).url)
    #expect(await model.add(folder: project) == .existing(project))
    #expect(try Data(contentsOf: ProjectsFile(folder: folder).url) == written)
}

@MainActor @Test func aProjectAddedWhileThePickerOfRepositoriesIsOpenIsOfferedWithoutReopeningThePage() async throws {
    let carrier = try temporaryFolder()
    let work = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    for name in ["web", "notes"] { try FileManager.default.createDirectory(atPath: work + "/" + name, withIntermediateDirectories: true) }
    let model = ProjectsModel(host: CloneHost(writing: carrier), file: ProjectsFile(folder: carrier), bundle: english.bundle, locale: english.locale) { $0.hasSuffix("/web") ? "acme/web" : nil }
    model.reload()
    #expect(watchChoices(projects: model.rows, watched: [], bundle: english.bundle, locale: english.locale).isEmpty)
    // the sheet's Use of a folder: the project with a GitHub origin is offered, the one with none is not
    #expect(await model.add(folder: work + "/notes") == .added(work + "/notes"))
    #expect(await model.add(folder: work + "/web") == .added(work + "/web"))
    #expect(watchChoices(projects: model.rows, watched: [], bundle: english.bundle, locale: english.locale).map(\.project.name) == ["web"])
    #expect(watchChoices(projects: model.rows, watched: ["acme/web"], bundle: english.bundle, locale: english.locale).isEmpty)
}

@MainActor @Test func addRefusesAFolderWhoseWorktreeDirectoryIsAnotherProjectsAndNamesIt() async throws {
    let carrier = try temporaryFolder()
    let work = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    // two folders with no GitHub origin and the same name share `local/app`; a repository is never a clash, it is the same project
    for name in ["x/app", "y/app", "third"] { try FileManager.default.createDirectory(atPath: work + "/" + name, withIntermediateDirectories: true) }
    let repos = [work + "/third": "other/app"]
    let model = ProjectsModel(host: CloneHost(writing: carrier), file: ProjectsFile(folder: carrier), bundle: english.bundle, locale: english.locale) { repos[$0] }
    model.reload()
    #expect(await model.add(folder: work + "/x/app") == .added(work + "/x/app"))
    #expect(await model.add(folder: work + "/y/app") == nil)
    #expect(model.failure == "The worktrees of app already use the folder local/app; two projects cannot share it")
    #expect(model.rows.map(\.path) == [work + "/x/app"])
    #expect(await model.add(folder: work + "/third") == .added(work + "/third"))
    // Locate…: the project being moved does not clash with itself
    #expect(model.addRefusal(folder: work + "/y/app", replacing: work + "/x/app") == nil)
    #expect(model.addRefusal(folder: work + "/y/app", replacing: nil) != nil)
}

@MainActor @Test func addChoosesTheProjectOfTheRepositoryForAFolderThatIsAnotherCloneOfItAndWritesNothing() async throws {
    let carrier = try temporaryFolder()
    let work = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: carrier)
        try? FileManager.default.removeItem(atPath: work)
    }
    for name in ["first", "second", "fork"] { try FileManager.default.createDirectory(atPath: work + "/" + name, withIntermediateDirectories: true) }
    let repos = [work + "/first": "acme/app", work + "/second": "Acme/App", work + "/fork": "diego/app"]
    let file = ProjectsFile(folder: carrier)
    let model = ProjectsModel(host: CloneHost(writing: carrier), file: file, bundle: english.bundle, locale: english.locale) { repos[$0] }
    model.reload()
    #expect(await model.add(folder: work + "/first") == .added(work + "/first"))
    let written = try Data(contentsOf: file.url)
    // another clone of it, whatever the case of its address, is that project and nothing is written or refused
    #expect(await model.add(folder: work + "/second") == .existing(work + "/first"))
    #expect(model.failure == nil && model.rows.map(\.path) == [work + "/first"])
    #expect(try Data(contentsOf: file.url) == written)
    // a fork whose origin is the person's own copy is another repository
    #expect(await model.add(folder: work + "/fork") == .added(work + "/fork"))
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
    let model = ProjectsModel(host: CloneHost(writing: carrier), file: ProjectsFile(folder: carrier), bundle: english.bundle, locale: english.locale)
    model.reload()
    #expect(await model.add(folder: work + "/notes") == .added(work + "/notes"))
    var row = try #require(model.rows.first)
    #expect(row.isGit == false && row.repo == nil)
    let plain = ProjectPage(for: row, bundle: english.bundle, locale: english.locale)
    #expect(plain.worktrees == false && plain.carrier == false && plain.notice != nil)
    // another clone of a repository the folder is not yet one of is a project of its own...
    #expect(model.projectOfClone(at: work + "/clone") == nil)
    // ...and once the folder becomes a repository with that origin, the next time the list is read its page is the repository's, and it is matched like any other
    try FileManager.default.createDirectory(atPath: work + "/notes/.git", withIntermediateDirectories: true)
    try Data("[remote \"origin\"]\n\turl = https://github.com/Acme/Notes\n".utf8).write(to: URL(fileURLWithPath: work + "/notes/.git/config"))
    model.reload()
    row = try #require(model.rows.first)
    #expect(row.isGit && row.repo == "Acme/Notes")
    let page = ProjectPage(for: row, bundle: english.bundle, locale: english.locale)
    #expect(page.worktrees && page.baseBranch && page.carrier && page.remote && page.notice == nil)
    #expect(model.projectOfClone(at: work + "/clone")?.path == work + "/notes")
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
    let model = ProjectsModel(host: CloneHost(writing: file.folder), file: file, bundle: english.bundle, locale: english.locale) { repos[$0] }
    model.reload()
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
    let model = ProjectsModel(host: CloneHost(writing: projectsFile.folder), file: projectsFile, bundle: english.bundle, locale: english.locale) { _ in nil }
    model.reload()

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

@MainActor @Test func theModelFollowsAnotherProcessWritingTheFile() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let file = ProjectsFile(folder: folder)
    let model = ProjectsModel(host: CloneHost(), file: file, bundle: english.bundle, locale: english.locale) { _ in nil } // a host of its own: `follow` asks it, and a test never asks the machine's
    let following = Task { await model.follow(every: .milliseconds(10)) }
    defer { following.cancel() }
    func wait(_ done: () -> Bool) async { for _ in 0..<300 where done() == false { try? await Task.sleep(for: .milliseconds(10)) } }
    try Data(#"{"projects":[{"path":"/a/one","origin":"added"}]}"#.utf8).write(to: file.url, options: .atomic)
    await wait { model.rows.count == 1 }
    #expect(model.rows.map(\.name) == ["one"])
    try Data(#"{"projects":[{"path":"/a/one","origin":"added"},{"path":"/a/two","origin":"added"}]}"#.utf8).write(to: file.url, options: .atomic)
    await wait { model.rows.count == 2 }
    #expect(model.rows.map(\.name) == ["one", "two"])
    // a file that stops matching shows its problem and no rows; mended, the rows come back
    try Data(#"{"projects":[{"path":"/a/one","origin":"nope"}]}"#.utf8).write(to: file.url, options: .atomic)
    await wait { model.problems.isEmpty == false }
    #expect(model.rows.isEmpty && model.problems.map(\.path) == ["projects.0.origin"])
    try Data(#"{"projects":[]}"#.utf8).write(to: file.url, options: .atomic)
    await wait { model.problems.isEmpty }
    #expect(model.rows.isEmpty && model.problems.isEmpty)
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
    let model = ProjectsModel(host: CloneHost(writing: file.folder), file: file, bundle: english.bundle, locale: english.locale) { _ in nil }
    model.reload()
    #expect(model.problems.map(\.message) == ["is not valid JSON"])
    #expect(await model.add(folder: project) == nil)
    #expect(try Data(contentsOf: file.url) == bad)
}

@Test func theNameRuleTrimsAndTurnsBlankIntoNil() {
    #expect(normalizedProjectName("") == nil)
    #expect(normalizedProjectName("   \t\n ") == nil)
    #expect(normalizedProjectName("  Carrier App  ") == "Carrier App")
    #expect(normalizedProjectName("notes") == "notes")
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
    let rows = projectRows(entries) { _ in nil }
    #expect(rows[0].pinned && rows[0].tags == ["swift"] && rows[0].customName == "Carrier")
    #expect(rows[0].tile == ProjectTile(name: "Carrier", color: .named(.teal), content: .mark(.bolt)))
    #expect(rows[1].pinned == false && rows[1].tags.isEmpty && rows[1].customName == nil && rows[1].folderName == "notes")
    #expect(rows[1].tile == ProjectTile(name: "notes", color: .hashed(projectColorIndex("notes", count: 24)), content: .initials("NO")))
}

@MainActor @Test func editingIdentityWritesAtOnceKeepsUnknownKeysAndReflectsExternalChanges() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let file = ProjectsFile(folder: folder)
    let initial = #"""
    {"projects":[
      {"path":"/a/carrier","origin":"cloned","name":"Old Name","icon":{"image":"keep.png"},"defaults":{"workIn":"worktree"},"actions":[{"name":"Install","command":"pnpm i","when":"newWorktree"}]}
    ]}
    """#
    try Data(initial.utf8).write(to: file.url)
    let model = ProjectsModel(host: CloneHost(writing: file.folder), file: file, bundle: english.bundle, locale: english.locale) { _ in nil }
    model.reload()

    // blank name is not written and emptying goes back to the folder's name
    #expect(await model.setName("   ", path: "/a/carrier"))
    #expect(model.rows[0].customName == nil && model.rows[0].name == "carrier")
    #expect(try file.read()[0].name == nil)

    #expect(await model.setName("  My Carrier  ", path: "/a/carrier"))
    #expect(model.rows[0].name == "My Carrier" && model.rows[0].customName == "My Carrier")

    // pin, tags, and icon colour/mark (setting colour or mark clears any image)
    #expect(await model.setPinned(true, path: "/a/carrier"))
    // hiding writes `hidden` and only that; showing again takes the key out
    #expect(await model.setHidden(true, path: "/a/carrier") && model.rows[0].hidden)
    #expect(try file.read()[0].json["hidden"] as? Bool == true && file.read()[0].pinned)
    #expect(await model.setHidden(false, path: "/a/carrier") && model.rows[0].hidden == false)
    #expect(try file.read()[0].json["hidden"] == nil)
    #expect(await model.addTag("  Swift ", path: "/a/carrier"))
    #expect(await model.addTag("SWIFT", path: "/a/carrier"))
    #expect(await model.addTag("macOS", path: "/a/carrier"))
    #expect(await model.setIconColor(.teal, path: "/a/carrier"))
    #expect(await model.setIconMark(.terminal, path: "/a/carrier"))
    #expect(model.rows[0].pinned && model.rows[0].tags == ["swift", "macos"])
    #expect(model.rows[0].tile == ProjectTile(name: "My Carrier", color: .named(.teal), content: .mark(.terminal), image: nil))

    // other keys on the entry are preserved
    let entry = try #require(try file.read().first)
    #expect(entry.iconImage == nil)
    #expect(entry.json["defaults"] != nil && entry.json["actions"] != nil)

    // removing a tag and resetting icon
    #expect(await model.removeTag("swift", path: "/a/carrier"))
    #expect(await model.resetIcon(path: "/a/carrier"))
    #expect(model.rows[0].tags == ["macos"])
    #expect(model.rows[0].iconColor == nil && model.rows[0].iconMark == nil && model.rows[0].iconImage == nil)

    // external edit while following shows on the model
    let following = Task { await model.follow(every: .milliseconds(10)) }
    defer { following.cancel() }
    let external = #"{"projects":[{"path":"/a/carrier","origin":"cloned","name":"From Disk","pinned":false,"tags":["external"],"icon":{"color":"purple","mark":"star"}}]}"#
    try Data(external.utf8).write(to: file.url, options: .atomic)
    for _ in 0..<300 where model.rows.first?.name != "From Disk" { try? await Task.sleep(for: .milliseconds(10)) }
    #expect(model.rows[0].name == "From Disk")
    #expect(model.rows[0].pinned == false && model.rows[0].tags == ["external"])
    #expect(model.rows[0].tile == ProjectTile(name: "From Disk", color: .named(.purple), content: .mark(.star)))
}

@MainActor @Test func choosingAnImageCopiesItAndChoosingColorOrMarkAfterwardsClearsAndDeletesIt() async throws {
    let folder = try temporaryFolder()
    let sourceDir = try temporaryFolder()
    defer {
        try? FileManager.default.removeItem(atPath: folder)
        try? FileManager.default.removeItem(atPath: sourceDir)
    }
    let file = ProjectsFile(folder: folder)
    let store = ProjectIconStore(folder: folder)
    try Data(#"{"projects":[{"path":"/a/carrier","origin":"cloned","icon":{"color":"teal","mark":"bolt"}}]}"#.utf8).write(to: file.url)
    let model = ProjectsModel(host: CloneHost(writing: file.folder), file: file, bundle: english.bundle, locale: english.locale) { _ in nil }
    model.reload()

    func writePNG(_ name: String) throws -> URL {
        let url = URL(fileURLWithPath: sourceDir + "/" + name)
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let context = try #require(CGContext(
            data: nil, width: 400, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let cg = try #require(context.makeImage())
        let data = try ProjectIconStore.pngData(from: cg, maxPixelSize: 400)
        try data.write(to: url)
        return url
    }

    let firstSource = try writePNG("one.png")
    #expect(await model.setIconImage(from: firstSource, path: "/a/carrier"))
    let firstImage = try #require(model.rows[0].iconImage)
    #expect(store.existingURL(for: firstImage) != nil)
    // color and mark remain on the entry so a missing file falls back to them
    #expect(model.rows[0].tile == ProjectTile(name: "carrier", color: .named(.teal), content: .mark(.bolt), image: firstImage))

    // deleting the original keeps the copy
    try FileManager.default.removeItem(at: firstSource)
    #expect(store.existingURL(for: firstImage) != nil)

    // choosing a colour afterwards clears the image and deletes its copy
    #expect(await model.setIconColor(.orange, path: "/a/carrier"))
    #expect(model.rows[0].iconImage == nil)
    #expect(model.rows[0].iconColor == .orange)
    #expect(store.existingURL(for: firstImage) == nil)

    // choosing an image then a mark afterwards clears the image and deletes its copy
    let secondSource = try writePNG("two.png")
    #expect(await model.setIconImage(from: secondSource, path: "/a/carrier"))
    let secondImage = try #require(model.rows[0].iconImage)
    #expect(store.existingURL(for: secondImage) != nil)
    #expect(await model.setIconMark(.star, path: "/a/carrier"))
    #expect(model.rows[0].iconImage == nil && model.rows[0].iconMark == .star)
    #expect(store.existingURL(for: secondImage) == nil)

    // choosing an image then resetting clears color, mark and image and deletes the copy
    #expect(await model.setIconImage(from: secondSource, path: "/a/carrier"))
    let thirdImage = try #require(model.rows[0].iconImage)
    #expect(await model.resetIcon(path: "/a/carrier"))
    #expect(model.rows[0].iconColor == nil && model.rows[0].iconMark == nil && model.rows[0].iconImage == nil)
    #expect(store.existingURL(for: thirdImage) == nil)

    // an invalid image file records a failure and does not write
    let badFile = URL(fileURLWithPath: sourceDir + "/bad.png")
    try Data("not an image".utf8).write(to: badFile)
    #expect(await model.setIconImage(from: badFile, path: "/a/carrier") == false)
    #expect(model.failure != nil)
    #expect(model.rows[0].iconImage == nil)
}

@Test func theListFiltersBySearchTagAndLocalOnlyGroupsByTagAndOrdersPinnedFirstThenByName() {
    let table = [
        ProjectRow(path: "/p/zeta", name: "Zeta", repo: "acme/zeta", pinned: false, tags: ["swift", "cli"]),
        ProjectRow(path: "/p/alpha", name: "Alpha", repo: "acme/alpha", pinned: false, tags: ["web", "swift"]),
        ProjectRow(path: "/p/beta", name: "Beta", repo: nil, pinned: true, tags: ["swift"]),
        ProjectRow(path: "/p/notes", name: "Notes", repo: nil, pinned: false, tags: []),
        ProjectRow(path: "/p/docs", name: "Docs", repo: "org/handbook", pinned: true, tags: []),
    ]

    #expect(projectTagsInUse(table) == ["cli", "swift", "web"])
    #expect(projectTagsInUse([]) == [])

    // default: one group, pinned first (Beta, Docs), then by name (Alpha, Notes, Zeta)
    #expect(projectList(table) == [
        ProjectGroup(id: "all", title: nil, rows: [table[2], table[4], table[1], table[3], table[0]]),
    ])

    // search matches name, remote and tag (case-insensitive, trimmed)
    #expect(projectList(table, query: "  handbook  ").flatMap(\.rows).map(\.name) == ["Docs"])
    #expect(projectList(table, query: "CLI").flatMap(\.rows).map(\.name) == ["Zeta"])
    #expect(projectList(table, query: "alp").flatMap(\.rows).map(\.name) == ["Alpha"])
    #expect(projectList(table, query: "does-not-exist").isEmpty)

    // filter by tag and by local only (no GitHub remote)
    #expect(projectList(table, filter: .tag("swift")).flatMap(\.rows).map(\.name) == ["Beta", "Alpha", "Zeta"])
    #expect(projectList(table, filter: .tag("web")).flatMap(\.rows).map(\.name) == ["Alpha"])
    #expect(projectList(table, filter: .localOnly).flatMap(\.rows).map(\.name) == ["Beta", "Notes"])
    #expect(projectList(table, query: "beta", filter: .localOnly).flatMap(\.rows).map(\.name) == ["Beta"])
    #expect(projectList(table, query: "handbook", filter: .localOnly).isEmpty)

    // the Hidden chip shows only the hidden ones, and hiding leaves the project in every other view of the list
    let withHidden = table + [ProjectRow(path: "/p/old", name: "Old", repo: nil, hidden: true)]
    #expect(projectList(withHidden, filter: .hidden).flatMap(\.rows).map(\.name) == ["Old"])
    #expect(projectList(table, filter: .hidden).isEmpty)
    #expect(projectList(withHidden).flatMap(\.rows).map(\.name).contains("Old"))
    #expect(projectList(withHidden, filter: .localOnly).flatMap(\.rows).map(\.name) == ["Beta", "Notes", "Old"])

    // grouped by tag: each appears under its first tag only, untagged last, pinned first inside each group
    #expect(projectList(table, groupBy: .tag, bundle: english.bundle, locale: english.locale) == [
        ProjectGroup(id: "tag:swift", title: "swift", rows: [table[2], table[0]]),
        ProjectGroup(id: "tag:web", title: "web", rows: [table[1]]),
        ProjectGroup(id: "untagged", title: "untagged", rows: [table[4], table[3]]),
    ])

    // grouped by tag + filter: empty groups are omitted
    #expect(projectList(table, filter: .localOnly, groupBy: .tag, bundle: english.bundle, locale: english.locale) == [
        ProjectGroup(id: "tag:swift", title: "swift", rows: [table[2]]),
        ProjectGroup(id: "untagged", title: "untagged", rows: [table[3]]),
    ])
}

@Test func theListGroupsByWhetherCarrierWatchesEachProjectWithEmptyGroupsOmitted() {
    let table = projectsWithWatched([
        ProjectRow(path: "/p/zeta", name: "Zeta", repo: "acme/zeta"),
        ProjectRow(path: "/p/alpha", name: "Alpha", repo: "acme/alpha"),
        ProjectRow(path: "/p/beta", name: "Beta", repo: "acme/beta", pinned: true),
        ProjectRow(path: "/p/notes", name: "Notes", repo: nil),
    ], repos: ["Acme/Zeta", "acme/beta"])

    // Watching first, then Not watched, pinned first and then by name inside each
    #expect(projectList(table, groupBy: .carrier, bundle: english.bundle, locale: english.locale) == [
        ProjectGroup(id: "carrier:true", title: "Watching", rows: [table[2], table[0]]),
        ProjectGroup(id: "carrier:false", title: "Not watched", rows: [table[1], table[3]]),
    ])
    // the filters apply first, and a group with no rows is not there
    #expect(projectList(table, filter: .watched, groupBy: .carrier, bundle: english.bundle, locale: english.locale).map(\.title) == ["Watching"])
    #expect(projectList(table, filter: .localOnly, groupBy: .carrier, bundle: english.bundle, locale: english.locale).map(\.title) == ["Not watched"])
    #expect(projectList(table, query: "nothing", groupBy: .carrier).isEmpty)
    #expect(ProjectGrouping.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["None", "Tag", "Carrier"])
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
    let model = ProjectsModel(
        host: CloneHost(writing: carrier),
        file: ProjectsFile(folder: carrier),
        bundle: english.bundle,
        locale: english.locale,
        remote: { _ in nil },
        readSessionsConfig: { try? Data(contentsOf: chatFile) },
        home: "/Users/ana"
    )
    #expect(model.projectsPath == carrier + "/projects")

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

@Test func lastActiveIsTheNewestSessionOfTheProjectsBaseFolderWrittenAnyWayAndNilForNone() throws {
    let root = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: root) }
    try FileManager.default.createDirectory(atPath: root + "/real", withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(atPath: root + "/link", withDestinationPath: root + "/real")
    let now = Date()
    let rows = [ProjectRow(path: root + "/real", name: "real", repo: nil), ProjectRow(path: root + "/other", name: "other", repo: nil), ProjectRow(path: "/Users/x/none", name: "none", repo: nil)]
    let sessions = [
        session(root + "/real/", 500, now: now),  // trailing slash
        session(root + "/link", 100, now: now),  // through a symlink
        session(root + "/real", 900, now: now),
        session(root + "/other", 700, now: now),
        session(root + "/real/inside", 1, now: now),  // a folder inside is not the project's base folder
    ]
    let joined = projectsWithLastActive(rows, sessions: sessions)
    #expect(joined.map(\.lastActive) == [now.addingTimeInterval(-100), now.addingTimeInterval(-700), nil])
    #expect(projectsWithLastActive(rows, sessions: []).allSatisfy { $0.lastActive == nil })
}

@Test func theFileHoldsNoActivityTime() throws {
    let before = Data(#"{"projects":[{"path":"/a","origin":"added","pinned":true}]}"#.utf8)
    let entries = try readProjects(before, bundle: english.bundle, locale: english.locale)
    let joined = projectsWithLastActive(projectRows(entries) { _ in nil }, sessions: [session("/a", 5, now: Date())])
    #expect(joined[0].lastActive != nil)
    // the entry and the file are what they were: activity is on the row and nowhere else
    #expect(try readProjects(before, bundle: english.bundle, locale: english.locale) == entries && Set(entries[0].json.keys) == ["path", "origin", "pinned"])
}

@Test func theListSortsByNameOrLastActivePinnedFirstAndNeverActiveLast() {
    let now = Date()
    func row(_ name: String, _ ago: TimeInterval?, pinned: Bool = false) -> ProjectRow {
        ProjectRow(path: "/p/\(name)", name: name, repo: nil, pinned: pinned, lastActive: ago.map { now.addingTimeInterval(-$0) })
    }
    let table = [row("beta", 50), row("alpha", nil), row("gamma", 10), row("delta", 900, pinned: true), row("eps", nil, pinned: true)]
    func names(_ order: ProjectOrder) -> [String] { projectList(table, order: order).flatMap(\.rows).map(\.name) }
    #expect(names(ProjectOrder()) == ["delta", "eps", "alpha", "beta", "gamma"])
    #expect(names(ProjectOrder(key: .name, ascending: false)) == ["eps", "delta", "gamma", "beta", "alpha"])
    #expect(names(ProjectOrder(key: .lastActive, ascending: false)) == ["delta", "eps", "gamma", "beta", "alpha"])
    #expect(names(ProjectOrder(key: .lastActive, ascending: true)) == ["delta", "eps", "beta", "gamma", "alpha"])
}

@Test func clickingATitleSortsByItAndASecondClickReverses() {
    var order = ProjectOrder()
    #expect(order == ProjectOrder(key: .name, ascending: true))
    order = order.clicked(.lastActive)
    #expect(order == ProjectOrder(key: .lastActive, ascending: false))
    order = order.clicked(.lastActive)
    #expect(order == ProjectOrder(key: .lastActive, ascending: true))
    order = order.clicked(.name)
    #expect(order == ProjectOrder(key: .name, ascending: true))
    #expect(order.clicked(.name) == ProjectOrder(key: .name, ascending: false))
}

@MainActor @Test func removingAProjectTakesOnlyItsEntryAndItsImageAndLeavesTheEngineConfigFolderAndWorktreesAlone() async throws {
    let carrier = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: carrier) }
    let project = carrier + "/work/app", worktree = carrier + "/sessions/worktrees/acme/app/one"
    for folder in [project, worktree] { try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true) }
    try Data("keep".utf8).write(to: URL(fileURLWithPath: worktree + "/file.txt"))
    // a watched project: the engine's file names its repository
    let engine = Data(#"{"repos":["acme/app"]}"#.utf8)
    let places = CarrierPlaces(folder: carrier)
    try engine.write(to: URL(fileURLWithPath: places.engineConfig))
    let file = ProjectsFile(folder: carrier)
    let store = ProjectIconStore(folder: carrier)
    try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
    for name in ["gone.png", "shared.png"] { try Data("x".utf8).write(to: store.directory.appendingPathComponent(name)) }
    let initial = #"""
    {"projects":[
      {"path":"\#(project)","origin":"cloned","icon":{"image":"gone.png"},"actions":[{"name":"i","command":"pnpm i","when":"newWorktree"}]},
      {"path":"/b/other","origin":"added","tags":["x"],"icon":{"image":"shared.png"}}
    ]}
    """#
    try Data(initial.utf8).write(to: file.url)
    let model = ProjectsModel(host: CloneHost(writing: file.folder), file: file, bundle: english.bundle, locale: english.locale) { _ in "acme/app" }
    model.reload()

    #expect(await model.remove(path: project))
    #expect(model.rows.map(\.path) == ["/b/other"])
    #expect(try file.read()[0].tags == ["x"])
    #expect(store.existingURL(for: "gone.png") == nil && store.existingURL(for: "shared.png") != nil)
    #expect(try Data(contentsOf: URL(fileURLWithPath: places.engineConfig)) == engine)
    #expect(FileManager.default.fileExists(atPath: project) && FileManager.default.fileExists(atPath: worktree + "/file.txt"))
    // gone already: nothing to remove, nothing written
    #expect(await model.remove(path: project) == false)
    #expect(try file.read().count == 1)
}

@MainActor @Test func aRemovalTheHostRefusesLeavesTheEntryAndTheIconCopyAndSaysWhy() async throws {
    let carrier = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: carrier) }
    let file = ProjectsFile(folder: carrier)
    let store = ProjectIconStore(folder: carrier)
    try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
    try Data("x".utf8).write(to: store.directory.appendingPathComponent("kept.png"))
    try Data(#"{"projects":[{"path":"/a/app","origin":"added","icon":{"image":"kept.png"}}]}"#.utf8).write(to: file.url)
    let host = CloneHost(writing: carrier)
    host.failure = ControlError.remote(Refusal(code: "project.missing", params: ["path": "/a/app"], text: "No project has the path /a/app"))
    let model = ProjectsModel(host: host, file: file, bundle: english.bundle, locale: english.locale) { _ in nil }
    model.reload()

    #expect(await model.remove(path: "/a/app") == false)
    #expect(host.changes == [.remove(path: "/a/app")])
    #expect(model.failure == "No project has the path /a/app" && model.rows.map(\.path) == ["/a/app"])
    #expect(store.existingURL(for: "kept.png") != nil)
    // the same removal once the host takes it: the entry and the copy go
    host.failure = nil
    #expect(await model.remove(path: "/a/app") && model.rows.isEmpty && store.existingURL(for: "kept.png") == nil)
}

@MainActor @Test func eachChangeOfTheModelIsTheRequestThatAsksForIt() async throws {
    let carrier = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: carrier) }
    let file = ProjectsFile(folder: carrier)
    try Data(#"{"projects":[{"path":"/a/app","origin":"added","tags":["x"]}]}"#.utf8).write(to: file.url)
    let host = CloneHost(writing: carrier)
    let model = ProjectsModel(host: host, file: file, bundle: english.bundle, locale: english.locale) { _ in nil }
    model.reload()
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
        .edit(path: "/a/app", key: "name", value: .text("Mine")), .edit(path: "/a/app", key: "name", value: .remove),
        .edit(path: "/a/app", key: "pinned", value: .flag(true)), .edit(path: "/a/app", key: "pinned", value: .remove),
        .edit(path: "/a/app", key: "hidden", value: .flag(true)),
        .editTags(path: "/a/app", add: [" Swift "], remove: []), .editTags(path: "/a/app", add: [], remove: ["x"]),
        .editDefaults(path: "/a/app", changes: ["agent": .text("claude")]),
        .editDefaults(path: "/a/app", changes: ["agent": .text("claude"), "model": .remove, "effort": .text("high"), "access": .map(["mode": "plan"])]),
        .editIcon(path: "/a/app", changes: ["color": .text("teal"), "image": .remove]),
        .editIcon(path: "/a/app", changes: ["color": .remove, "mark": .remove, "image": .remove]),
        .setActions(path: "/a/app", actions: [ProjectAction(name: "Setup", command: "make", when: .afterClone)]),
    ])
}

@Test func aProjectWhoseFolderIsGoneIsNotFoundAndOneThatIsThereIsReady() throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let entries = try readProjects(Data(#"{"projects":[{"path":"\#(folder)","origin":"added"},{"path":"\#(folder)/gone","origin":"added"},{"path":"~/nowhere-carrier-test","origin":"added"}]}"#.utf8), bundle: english.bundle, locale: english.locale)
    let rows = projectRows(entries) { _ in nil }
    #expect(rows.map(\.status) == [.ready, .notFound, .notFound])
    #expect(rows.map { $0.status.text(bundle: english.bundle, locale: english.locale) } == [nil, "Folder not found", "Folder not found"])
    // a file is not a folder to open
    try Data("x".utf8).write(to: URL(fileURLWithPath: folder + "/file"))
    #expect(projectRows(try readProjects(Data(#"{"projects":[{"path":"\#(folder)/file","origin":"added"}]}"#.utf8), bundle: english.bundle, locale: english.locale)) { _ in nil }.map(\.status) == [.notFound])
}

@MainActor @Test func locateChecksTheFolderThenPointsTheProjectAtItAndKeepsTheRest() async throws {
    let carrier = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: carrier) }
    let moved = carrier + "/moved/app", taken = carrier + "/taken"
    for folder in [moved, taken] { try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true) }
    let file = ProjectsFile(folder: carrier)
    let gone = carrier + "/gone/app"
    try Data(#"{"projects":[{"path":"\#(gone)","name":"App","origin":"cloned","tags":["x"]},{"path":"\#(taken)","origin":"added"}]}"#.utf8).write(to: file.url)
    let model = ProjectsModel(host: CloneHost(writing: file.folder), file: file, bundle: english.bundle, locale: english.locale) { _ in nil }
    model.reload()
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

@Test func theListSaysWhichProjectsCarrierWatchesAndAChipShowsOnlyThose() {
    let rows = [
        ProjectRow(path: "/p/web", name: "Web", repo: "Acme/Web"),
        ProjectRow(path: "/p/api", name: "Api", repo: "acme/api"),
        ProjectRow(path: "/p/notes", name: "Notes", repo: nil),
    ]
    let marked = projectsWithWatched(rows, repos: ["acme/web", "other/thing"])
    #expect(marked.map { $0.carrierText(bundle: english.bundle, locale: english.locale) } == ["Watching", "Not watched", "Not watched"])
    #expect(projectList(marked, filter: .watched).flatMap(\.rows).map(\.name) == ["Web"])
    #expect(projectList(marked, query: "api", filter: .watched).isEmpty)
    #expect(projectList(marked).flatMap(\.rows).count == 3)
    // an unreadable engine config watches nothing
    #expect(projectsWithWatched(rows, repos: nil).allSatisfy { $0.watched == false })
}

@Test func aFolderIsAGitRepositoryWhenItHasADotGit() throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    #expect(isGitRepository(folder) == false)
    try FileManager.default.createDirectory(atPath: folder + "/.git", withIntermediateDirectories: true)
    #expect(isGitRepository(folder))
    let entries = try readProjects(Data(#"{"projects":[{"path":"\#(folder)","origin":"added"}]}"#.utf8), bundle: english.bundle, locale: english.locale)
    #expect(projectRows(entries) { _ in nil }.map(\.isGit) == [true])
}

@Test func theGroupsOfAProjectThatIsNotAGitRepositorySayWhyAndOfferOnlyTheBaseFolder() {
    let repo = ProjectPage(for: ProjectRow(path: "/p/repo", name: "Repo", repo: "acme/repo"))
    #expect(repo == ProjectPage(for: ProjectRow(path: "/p/repo", name: "Repo", repo: nil, isGit: true)))
    #expect(repo.worktrees && repo.baseBranch && repo.carrier)
    #expect(repo.workIn == [.baseFolder, .newWorktree])
    #expect(repo.notice == nil)

    let plain = ProjectPage(for: ProjectRow(path: "/p/notes", name: "Notes", repo: nil, isGit: false), bundle: english.bundle, locale: english.locale)
    #expect(plain.worktrees == false && plain.baseBranch == false && plain.carrier == false && plain.remote == false)
    #expect(repo.remote)
    #expect(plain.workIn == [.baseFolder])
    #expect(plain.notice == "Not a git repository, so it has no worktrees, base branch or Carrier switch.")

    // a folder that is gone is not said to be plain: its own notice is the page's, and the disk is hidden as before
    let gone = ProjectPage(for: ProjectRow(path: "/p/gone", name: "Gone", repo: nil, status: .notFound, isGit: false))
    #expect(gone.notice == nil && gone.worktrees == false && gone.carrier && gone.remote)
}

@Test func aProjectThatIsNotAGitRepositoryListsSearchesAndSortsLikeAnyOther() {
    let table = [
        ProjectRow(path: "/p/zeta", name: "Zeta", repo: "acme/zeta"),
        ProjectRow(path: "/p/notes", name: "Notes", repo: nil, tags: ["docs"], isGit: false),
        ProjectRow(path: "/p/alpha", name: "Alpha", repo: nil, isGit: false),
    ]
    #expect(projectList(table).flatMap(\.rows).map(\.name) == ["Alpha", "Notes", "Zeta"])
    #expect(projectList(table, query: "docs").flatMap(\.rows).map(\.name) == ["Notes"])
    #expect(projectList(table, filter: .localOnly).flatMap(\.rows).map(\.name) == ["Alpha", "Notes"])
    #expect(projectList(table, order: ProjectOrder(key: .name, ascending: false)).flatMap(\.rows).map(\.name) == ["Zeta", "Notes", "Alpha"])
}

// Settings' detail is the window minus a sidebar of 200 to 300, the page's 2 x 24 and the card's 2 x 14; the window is 950 wide at least and 1000 at first.
@Test func theProjectsColumnsGiveWayBeforeTheProjectColumnDoes() {
    let card = { (window: CGFloat, sidebar: CGFloat) in window - sidebar - 48 - 28 }
    #expect(ProjectColumns(contentWidth: card(950, 200)).showsCarrier && ProjectColumns(contentWidth: card(950, 200)).showsTags)
    #expect(ProjectColumns(contentWidth: card(950, 300)).showsCarrier && ProjectColumns(contentWidth: card(950, 300)).showsTags == false)
    #expect(ProjectColumns(contentWidth: card(1000, 240)).showsTags)
    #expect(ProjectColumns(contentWidth: 300).showsCarrier == false && ProjectColumns(contentWidth: 300).showsTags == false)
    #expect(ProjectColumns(contentWidth: 0).showsCarrier == false)
}
