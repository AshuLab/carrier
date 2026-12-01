import Foundation

/// What a terminal row says about the git repository of its folder: where `HEAD` is, whether the tree has changes and how many commits are ahead of the upstream.
public struct GitState: Equatable, Sendable {
    public enum Head: Equatable, Sendable {
        case branch(String)
        /// The short id of the commit `HEAD` points at.
        case detached(String)
    }

    public var head: Head
    public var changed: Bool
    public var ahead: Int

    public init(head: Head, changed: Bool = false, ahead: Int = 0) {
        (self.head, self.changed, self.ahead) = (head, changed, ahead)
    }

    /// The branch, or for a detached head the commit it stands at, as the row says it.
    public func branchName(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch head {
        case .branch(let name): name
        case .detached(let commit): Copy.terminalGitDetached(commit: commit, bundle: bundle, locale: locale)
        }
    }

    /// The whole state in one sentence, for VoiceOver.
    public func label(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.terminalGitLabel(head: branchName(bundle: bundle, locale: locale), changes: changed ? 1 : 0, ahead: ahead, bundle: bundle, locale: locale)
    }

    /// The content of a `HEAD` file: `ref: refs/heads/<branch>` or, detached, the commit id. Nil when it is neither.
    init?(headFile text: String) {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.hasPrefix("ref:") {
            let ref = line.dropFirst(4).trimmingCharacters(in: .whitespaces)
            self.init(head: .branch(ref.hasPrefix("refs/heads/") ? String(ref.dropFirst(11)) : ref))
        } else if line.isEmpty == false, line.allSatisfy(\.isHexDigit) {
            self.init(head: .detached(String(line.prefix(7))))
        } else {
            return nil
        }
    }
}

/// The part of `git status --porcelain=v2 --branch` that `HEAD` does not hold: any line that is not a `#` header is a change, and `# branch.ab +<ahead> -<behind>`
/// is there only when the branch has an upstream.
func parseGitStatus(_ output: String) -> (changed: Bool, ahead: Int) {
    var changed = false, ahead = 0
    for line in output.split(separator: "\n") {
        if line.hasPrefix("# branch.ab ") {
            ahead = line.split(separator: " ").dropFirst(2).first.flatMap { Int($0.dropFirst()) } ?? 0
        } else if line.hasPrefix("#") == false {
            changed = true
        }
    }
    return (changed, ahead)
}

/// Reads the git state of the folders of the terminals, never blocking the person's own git: `HEAD` is read in the process on every call, and `git status` runs
/// only when it is asked for (`force`, an event), when `HEAD` changed, or when the last one is older than `interval`.
/// A repository is read once however many folders are in it, one at a time, and a status that fails or takes longer than `limit` leaves the last answer.
/// No file watcher and no fsmonitor: they change the person's repository settings and cost more than a timer
/// ([research](../../../../docs/research/terminal-git-ports-and-remote-detection.md)).
public actor GitSampler {
    private struct Entry {
        var headFile = ""
        var attempted: Date?
        var status: (changed: Bool, ahead: Int)?
    }

    private let runner: any ProcessRunner
    private let git: String?
    private let limit: TimeInterval
    private let interval: TimeInterval
    private let environment: [String: String]
    private let now: @Sendable () -> Date
    private var entries: [String: Entry] = [:]
    private var queue: Task<Void, Never> = Task {}

    /// `git` is the program to run, nil on a machine that has none: no folder then has a state.
    public init(
        runner: any ProcessRunner, git: String? = GitSampler.installedGit(), limit: TimeInterval = 2, interval: TimeInterval = 25,
        environment: [String: String] = ProcessInfo.processInfo.environment, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.runner = runner
        self.git = git
        self.limit = limit
        self.interval = interval
        // the variable is a second line of defence: the flag already keeps a status of ours from taking `index.lock` from the person's `git add`
        self.environment = environment.merging(["GIT_OPTIONAL_LOCKS": "0"]) { $1 }
        self.now = now
    }

    /// The git state of the repository that holds `folder`, nil when there is none or git is not usable.
    public func state(for folder: String, force: Bool) async -> GitState? {
        let requested = now()
        let previous = queue
        let job = Task { await previous.value; return await read(folder, force: force, requested: requested) }
        queue = Task { _ = await job.value }
        return await job.value
    }

    private func read(_ folder: String, force: Bool, requested: Date) async -> GitState? {
        guard let git, let repository = Self.repository(of: folder),
              let text = try? String(contentsOfFile: repository.head, encoding: .utf8), let head = GitState(headFile: text)?.head
        else { return nil }
        var entry = entries[repository.root] ?? Entry()
        let headMoved = entry.headFile != text
        entry.headFile = text
        let due = entry.attempted.map { force ? $0 < requested : now().timeIntervalSince($0) >= interval } ?? true
        if headMoved || due {
            entry.attempted = now()
            // ponytail: `git` is looked for in the usual places and not in the shell's PATH, so one in nix or mise shows no branch
            let result = try? await runner.run(ProcessCommand(
                program: git, arguments: ["--no-optional-locks", "-C", repository.root, "status", "--porcelain=v2", "--branch"], environment: environment, limit: limit
            ))
            if let result, result.timedOut == false, result.status == 0 { entry.status = parseGitStatus(result.output) }
        }
        entries[repository.root] = entry
        return entry.status.map { GitState(head: head, changed: $0.changed, ahead: $0.ahead) }
    }

    /// The folder that holds `.git` above `folder` and the `HEAD` file of its repository: `.git` is a folder, or a file `gitdir: <path>` in a worktree.
    static func repository(of folder: String) -> (root: String, head: String)? {
        var directory = URL(fileURLWithPath: folder, isDirectory: true).standardized
        while true {
            let dotGit = directory.appendingPathComponent(".git")
            var isFolder: ObjCBool = false
            if FileManager.default.fileExists(atPath: dotGit.path, isDirectory: &isFolder) {
                if isFolder.boolValue { return (directory.path, dotGit.path + "/HEAD") }
                guard let line = try? String(contentsOf: dotGit, encoding: .utf8), line.hasPrefix("gitdir:") else { return nil }
                let path = line.dropFirst(7).trimmingCharacters(in: .whitespacesAndNewlines)
                let gitDirectory = path.hasPrefix("/") ? path : directory.path + "/" + path
                return (directory.path, URL(fileURLWithPath: gitDirectory).standardized.path + "/HEAD")
            }
            let parent = directory.deletingLastPathComponent()
            guard parent.path != directory.path else { return nil }
            directory = parent
        }
    }

    /// The first git of the places a Mac keeps one, never `/usr/bin/git`: on a Mac with no developer tools that is a stub that opens an install dialog.
    public static func installedGit(fileExists: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }) -> String? {
        [
            "/opt/homebrew/bin/git", "/usr/local/bin/git", "/Library/Developer/CommandLineTools/usr/bin/git",
            "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
        ].first(where: fileExists)
    }
}

/// What the rows read: the state of each folder as the sampler last answered, and the loop that keeps a row's folder fresh while the row is on screen.
@MainActor @Observable
public final class TerminalGitModel {
    public private(set) var states: [String: GitState] = [:]
    @ObservationIgnored private let sampler: GitSampler
    @ObservationIgnored private let tick: Duration

    public init(sampler: GitSampler, tick: Duration = .seconds(2)) {
        self.sampler = sampler
        self.tick = tick
    }

    public func state(for folder: String) -> GitState? { states[folder] }

    /// Asks for the folder's state; `force` is for an event (the folder changed, a command ended, the row was shown or focused).
    public func refresh(_ folder: String, force: Bool) async {
        let state = await sampler.state(for: folder, force: force)
        if states[folder] != state { states[folder] = state }
    }

    /// Reads the folder now and then on every tick until cancelled, which is when its row goes off screen or its folder changes.
    public func watch(_ folder: String) async {
        await refresh(folder, force: true)
        while Task.isCancelled == false {
            try? await Task.sleep(for: tick)
            guard Task.isCancelled == false else { return }
            await refresh(folder, force: false)
        }
    }
}
