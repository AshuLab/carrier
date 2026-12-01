import Foundation
import Testing

@testable import CarrierCore

// The git component of the terminal rows: the porcelain v2 text, the repositories found from a folder and the sampler's cache, serial reads and timeout,
// through `ProcessRunner` with a fake that runs nothing (`FakeProcessRunner`), and temporary folders for the `.git` files.

private func status(branch: String = "main", ahead: Int? = nil, files: [String] = []) -> String {
    var lines = ["# branch.oid 3f2a1b7c9d0e", "# branch.head \(branch)"]
    if let ahead { lines += ["# branch.upstream origin/\(branch)", "# branch.ab +\(ahead) -0"] }
    return (lines + files).joined(separator: "\n") + "\n"
}

private func ok(_ output: String) -> Result<ProcessResult, Error> { .success(ProcessResult(output: output, status: 0)) }

/// A folder with a repository in it (`.git/HEAD` only: the runner is a fake), removed with `end()`.
private struct Scratch {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-git-\(UUID().uuidString)").path

    func folder(_ path: String) -> String {
        let full = root + "/" + path
        try? FileManager.default.createDirectory(atPath: full, withIntermediateDirectories: true)
        return full
    }

    func write(_ text: String, to path: String) {
        try? Data(text.utf8).write(to: URL(fileURLWithPath: path))
    }

    @discardableResult func repository(_ path: String, head: String = "ref: refs/heads/main\n") -> String {
        let folder = folder(path + "/.git")
        write(head, to: folder + "/HEAD")
        return root + "/" + path
    }

    func end() { try? FileManager.default.removeItem(atPath: root) }
}

private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var time = Date(timeIntervalSince1970: 1_000_000)
    var now: Date { lock.withLock { time } }
    func advance(_ seconds: TimeInterval) { lock.withLock { time += seconds } }
}

private func sampler(_ runner: FakeProcessRunner, clock: Clock = Clock(), git: String? = "/usr/bin/true") -> GitSampler {
    GitSampler(runner: runner, git: git, limit: 2, interval: 25, environment: [:], now: { clock.now })
}

struct TerminalGitTests {
    @Test func statusSaysChangesAndCommitsAhead() {
        #expect(parseGitStatus(status()) == (false, 0) as (changed: Bool, ahead: Int))
        #expect(parseGitStatus(status(ahead: 2)) == (false, 2) as (changed: Bool, ahead: Int))
        #expect(parseGitStatus(status(ahead: 0, files: ["1 .M N... 100644 100644 100644 a b file.swift"])) == (true, 0) as (changed: Bool, ahead: Int))
        #expect(parseGitStatus(status(ahead: 3, files: ["? new.txt"])) == (true, 3) as (changed: Bool, ahead: Int))
        // behind does not count, and a branch with no upstream has no ab line
        #expect(parseGitStatus("# branch.head main\n# branch.ab +0 -4\n") == (false, 0) as (changed: Bool, ahead: Int))
    }

    @Test func headFileGivesTheBranchOrADetachedCommit() {
        #expect(GitState(headFile: "ref: refs/heads/main\n")?.head == .branch("main"))
        #expect(GitState(headFile: "ref: refs/heads/feat/terminal-sidebar\n")?.head == .branch("feat/terminal-sidebar"))
        #expect(GitState(headFile: "3f2a1b7c9d0e4a5b6c7d8e9f0a1b2c3d4e5f6a7b\n")?.head == .detached("3f2a1b7"))
        #expect(GitState(headFile: "") == nil)
        #expect(GitState(headFile: "not a head") == nil)
    }

    @Test func theStateIsSaidInEnglishForTheRowAndForVoiceOver() {
        let e = (bundle: english.bundle, locale: english.locale)
        #expect(GitState(head: .detached("3f2a1b7")).branchName(bundle: e.bundle, locale: e.locale) == "Detached at 3f2a1b7")
        #expect(GitState(head: .branch("main")).label(bundle: e.bundle, locale: e.locale) == "Git main")
        #expect(GitState(head: .branch("main"), changed: true, ahead: 1).label(bundle: e.bundle, locale: e.locale) == "Git main, uncommitted changes, 1 commit to push")
        #expect(GitState(head: .branch("main"), ahead: 2).label(bundle: e.bundle, locale: e.locale) == "Git main, 2 commits to push")
    }

    @Test func aRepositoryIsFoundFromAnyFolderInsideItAndAWorktreeFileIsFollowed() {
        let scratch = Scratch()
        defer { scratch.end() }
        let repo = scratch.repository("repo")
        let deep = scratch.folder("repo/a/b/c")
        #expect(GitSampler.repository(of: deep)?.root == repo)
        #expect(GitSampler.repository(of: deep)?.head == repo + "/.git/HEAD")
        // a linked worktree: `.git` is a file that points at a folder with its own HEAD
        let gitDirectory = scratch.folder("repo/.git/worktrees/wt")
        scratch.write("ref: refs/heads/feat/x\n", to: gitDirectory + "/HEAD")
        let worktree = scratch.folder("wt")
        scratch.write("gitdir: \(gitDirectory)\n", to: worktree + "/.git")
        #expect(GitSampler.repository(of: worktree)?.root == worktree)
        #expect(GitSampler.repository(of: worktree)?.head == gitDirectory + "/HEAD")
        // and one that points at a relative folder
        let relative = scratch.folder("rel")
        scratch.write("gitdir: ../repo/.git/worktrees/wt\n", to: relative + "/.git")
        #expect(GitSampler.repository(of: relative)?.head == gitDirectory + "/HEAD")
        // a folder in no repository
        #expect(GitSampler.repository(of: scratch.folder("plain/inside")) == nil)
    }

    @Test func aRepositoryIsReadOnceForSeveralFoldersInIt() async {
        let scratch = Scratch()
        defer { scratch.end() }
        let repo = scratch.repository("repo")
        let runner = FakeProcessRunner(runs: [ok(status(ahead: 2, files: ["1 .M N... 100644 100644 100644 a b f"]))])
        let sampler = sampler(runner)
        let first = await sampler.state(for: repo, force: true)
        let second = await sampler.state(for: scratch.folder("repo/sub"), force: false)
        #expect(first == GitState(head: .branch("main"), changed: true, ahead: 2))
        #expect(second == first)
        #expect(runner.ran.count == 1)
        // the flag is global and goes before `status`, in the repository's own folder, and the environment says it too
        #expect(runner.ran[0].arguments == ["--no-optional-locks", "-C", repo, "status", "--porcelain=v2", "--branch"])
        #expect(runner.ran[0].environment["GIT_OPTIONAL_LOCKS"] == "0")
        #expect(runner.ran[0].limit == 2)
    }

    @Test func headIsReadOnEveryCallAndAChangeOfBranchReadsTheStatusAgain() async {
        let scratch = Scratch()
        defer { scratch.end() }
        let repo = scratch.repository("repo")
        let runner = FakeProcessRunner(runs: [ok(status()), ok(status(branch: "feat/x", files: ["? a"]))])
        let sampler = sampler(runner)
        #expect(await sampler.state(for: repo, force: false)?.head == .branch("main"))
        #expect(await sampler.state(for: repo, force: false)?.head == .branch("main"))
        #expect(runner.ran.count == 1)
        scratch.write("ref: refs/heads/feat/x\n", to: repo + "/.git/HEAD")  // a checkout in another terminal
        #expect(await sampler.state(for: repo, force: false) == GitState(head: .branch("feat/x"), changed: true))
        #expect(runner.ran.count == 2)
    }

    @Test func aDetachedHeadAndAWorktreeShowAsWhatTheyAre() async {
        let scratch = Scratch()
        defer { scratch.end() }
        let detached = scratch.repository("detached", head: "3f2a1b7c9d0e4a5b6c7d8e9f0a1b2c3d4e5f6a7b\n")
        let gitDirectory = scratch.folder("detached/.git/worktrees/wt")
        scratch.write("ref: refs/heads/feat/wt\n", to: gitDirectory + "/HEAD")
        let worktree = scratch.folder("wt")
        scratch.write("gitdir: \(gitDirectory)\n", to: worktree + "/.git")
        let runner = FakeProcessRunner(runs: [ok("# branch.head (detached)\n")])
        let sampler = sampler(runner)
        #expect(await sampler.state(for: detached, force: true)?.head == .detached("3f2a1b7"))
        #expect(await sampler.state(for: worktree, force: true)?.head == .branch("feat/wt"))
        #expect(runner.ran.count == 2)  // two repositories, two statuses
    }

    @Test func anEventAsksAgainAndATickWaitsForTheInterval() async {
        let scratch = Scratch()
        defer { scratch.end() }
        let repo = scratch.repository("repo")
        let clock = Clock()
        let runner = FakeProcessRunner(runs: [ok(status()), ok(status(files: ["? a"])), ok(status())])
        let sampler = sampler(runner, clock: clock)
        _ = await sampler.state(for: repo, force: true)
        clock.advance(2)
        #expect(await sampler.state(for: repo, force: false)?.changed == false)
        #expect(runner.ran.count == 1)
        clock.advance(24)  // 26 s after the first
        #expect(await sampler.state(for: repo, force: false)?.changed == true)
        #expect(runner.ran.count == 2)
        clock.advance(1)
        #expect(await sampler.state(for: repo, force: true)?.changed == false)  // an event, a command that ended
        #expect(runner.ran.count == 3)
    }

    @Test func requestsThatArriveTogetherReadTheRepositoryOnce() async {
        let scratch = Scratch()
        defer { scratch.end() }
        let repo = scratch.repository("repo")
        let runner = FakeProcessRunner(runs: [ok(status())])
        let sampler = sampler(runner)
        let results = await withTaskGroup(of: GitState?.self) { group in
            for _ in 0..<5 { group.addTask { await sampler.state(for: repo, force: true) } }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(results.count == 5)
        #expect(results.allSatisfy { $0 == GitState(head: .branch("main")) })
        #expect(runner.ran.count == 1)
    }

    @Test func aStatusThatTimesOutOrFailsKeepsTheLastAnswer() async {
        let scratch = Scratch()
        defer { scratch.end() }
        let repo = scratch.repository("repo")
        let timedOut = Result<ProcessResult, Error>.success(ProcessResult(output: "", status: 15, timedOut: true))
        let failed = Result<ProcessResult, Error>.success(ProcessResult(output: "fatal: not a git repository", status: 128))
        let runner = FakeProcessRunner(runs: [ok(status(ahead: 1)), timedOut, failed])
        let clock = Clock()
        let sampler = sampler(runner, clock: clock)
        let known = GitState(head: .branch("main"), changed: false, ahead: 1)
        #expect(await sampler.state(for: repo, force: true) == known)
        clock.advance(1)
        #expect(await sampler.state(for: repo, force: true) == known)
        clock.advance(1)
        #expect(await sampler.state(for: repo, force: true) == known)
        #expect(runner.ran.count == 3)
    }

    @Test func noRepositoryNoGitOrADeadGitShowsNothing() async {
        let scratch = Scratch()
        defer { scratch.end() }
        let repo = scratch.repository("repo")
        let plain = scratch.folder("plain")
        let runner = FakeProcessRunner(runs: [ok(status())])
        #expect(await sampler(runner).state(for: plain, force: true) == nil)
        #expect(runner.ran.isEmpty)
        // a machine without git never starts one, even in a repository
        #expect(await sampler(runner, git: nil).state(for: repo, force: true) == nil)
        #expect(runner.ran.isEmpty)
        // a git that cannot start has no answer yet, and is not started again at every tick
        let broken = FakeProcessRunner(runs: [.failure(CocoaError(.fileNoSuchFile))])
        let brokenSampler = sampler(broken)
        #expect(await brokenSampler.state(for: repo, force: false) == nil)
        #expect(await brokenSampler.state(for: repo, force: false) == nil)
        #expect(broken.ran.count == 1)
    }

    @Test func gitIsLookedForWhereAMacKeepsOneAndNeverInTheStub() {
        #expect(GitSampler.installedGit(fileExists: { $0 == "/usr/local/bin/git" }) == "/usr/local/bin/git")
        #expect(GitSampler.installedGit(fileExists: { $0 == "/opt/homebrew/bin/git" || $0 == "/usr/local/bin/git" }) == "/opt/homebrew/bin/git")
        #expect(GitSampler.installedGit(fileExists: { $0 == "/usr/bin/git" }) == nil)
    }
}

@MainActor struct TerminalGitModelTests {
    @Test func theModelKeepsTheLastStateOfEachFolder() async {
        let scratch = Scratch()
        defer { scratch.end() }
        let repo = scratch.repository("repo")
        let plain = scratch.folder("plain")
        let model = TerminalGitModel(sampler: sampler(FakeProcessRunner(runs: [ok(status(ahead: 1))])))
        #expect(model.state(for: repo) == nil)
        await model.refresh(repo, force: true)
        await model.refresh(plain, force: true)
        #expect(model.state(for: repo) == GitState(head: .branch("main"), ahead: 1))
        #expect(model.state(for: plain) == nil)
    }

    @Test func aWatchReadsAtOnceAndStopsWhenCancelled() async {
        let scratch = Scratch()
        defer { scratch.end() }
        let repo = scratch.repository("repo")
        let model = TerminalGitModel(sampler: sampler(FakeProcessRunner(runs: [ok(status())])), tick: .milliseconds(5))
        let watching = Task { await model.watch(repo) }
        while model.state(for: repo) == nil { await Task.yield() }
        watching.cancel()
        await watching.value
        #expect(model.state(for: repo)?.head == .branch("main"))
    }
}

@MainActor struct TerminalGitFixtureTests {
    @Test func theFixtureShowsBranchesChangesCommitsAheadAndALongBranchName() async {
        let scratch = Scratch()
        defer { scratch.end() }
        let registry = fixtureTerminals(home: scratch.root).registry
        let model = fixtureTerminalGit(home: scratch.root)
        for terminal in registry.standaloneTerminals() { await model.refresh(terminal.workingDirectory, force: true) }
        let states = registry.standaloneTerminals().compactMap { model.state(for: $0.workingDirectory) }
        #expect(states.contains { $0.changed })
        #expect(states.contains { $0.ahead > 0 })
        #expect(states.contains { $0.branchName().count > 40 })
        #expect(Set(states.map { $0.branchName() }).count >= 4)
        // a folder that is no repository shows nothing
        #expect(registry.standaloneTerminals().contains { model.state(for: $0.workingDirectory) == nil })
    }
}
