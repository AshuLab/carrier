import Foundation

/// Reads part of the prompt context. Each source answers for some chips and runs only when one of them is shown.
/// `read` runs on a background queue and may block (it runs programs); it fills its fields of `context`.
protocol ContextSource: AnyObject {
    var chips: Set<ContextChip> { get }
    func read(_ input: ContextInput, into context: inout PromptContext)
}

/// `node --version` with the shell's PATH, so nvm's choice for the folder is the one shown.
/// Cached per binary and its modification date: a new prompt in the same folder runs nothing.
final class NodeVersionSource: ContextSource {
    let chips: Set<ContextChip> = [.nodeVersion]
    private var cache: [String: (modified: Date?, version: String?)] = [:]

    func read(_ input: ContextInput, into context: inout PromptContext) {
        guard let node = ProcessRunner.find("node", in: input.shellVariables["PATH"]) else { return }
        let modified = (try? FileManager.default.attributesOfItem(atPath: node))?[.modificationDate] as? Date
        if let hit = cache[node], hit.modified == modified {
            context.nodeVersion = hit.version
            return
        }
        let version = ProcessRunner.output(of: node, ["--version"], directory: input.directory,
                                           environment: ["PATH": input.shellVariables["PATH"] ?? ""])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .flatMap { $0.isEmpty ? nil : $0 }
        cache[node] = (modified, version)
        context.nodeVersion = version
    }
}

/// One `git status --porcelain=v2 --branch` in the shell's folder, without taking git's optional locks and without
/// the repository's fsmonitor, which is a program its config names: a folder the app reads should never run one.
final class GitStatusSource: ContextSource {
    let chips: Set<ContextChip> = [.gitBranch, .gitChanges]

    func read(_ input: ContextInput, into context: inout PromptContext) {
        guard let directory = input.directory, let git = Self.git(path: input.shellVariables["PATH"]) else { return }
        let output = ProcessRunner.output(
            of: git, ["--no-optional-locks", "-c", "core.fsmonitor=false", "status", "--porcelain=v2", "--branch"], directory: directory,
            environment: ["PATH": input.shellVariables["PATH"] ?? "/usr/bin:/bin", "GIT_OPTIONAL_LOCKS": "0", "LC_ALL": "C"]
        )
        context.git = output.flatMap(GitStatus.parse)
    }

    /// git from the shell's PATH. macOS's /usr/bin/git is a stub that opens an "install the developer tools" dialog
    /// when they are missing, so it is used only when they are installed.
    static func git(path: String?) -> String? {
        guard let git = ProcessRunner.find("git", in: path) ?? Optional("/usr/bin/git") else { return nil }
        guard git == "/usr/bin/git" else { return git }
        return developerToolsInstalled ? git : nil
    }

    private static let developerToolsInstalled: Bool = {
        if FileManager.default.isExecutableFile(atPath: "/Library/Developer/CommandLineTools/usr/bin/git") { return true }
        // xcode-select only prints the folder; unlike the git stub it never opens a dialog.
        guard let folder = ProcessRunner.output(of: "/usr/bin/xcode-select", ["-p"], directory: nil, environment: [:]) else { return false }
        return FileManager.default.isExecutableFile(atPath: folder.trimmingCharacters(in: .whitespacesAndNewlines) + "/usr/bin/git")
    }()
}
