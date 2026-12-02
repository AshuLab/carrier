import Foundation

/// What Tab completes: the word before the cursor, from what the line says it is.
/// The command's place gets the programs on the shell's PATH; `cd` gets folders; `git` gets its subcommands and, after
/// the ones that take a branch, the branches; anything else gets files and folders.
/// Ours, not zsh's: zsh's completion lives in its line editor, which the native editor stands in for.
/// `complete` may run git: call it from a background queue.
enum Completer {
    struct Request: Sendable {
        /// The editor's text up to the cursor.
        var line: String
        /// The shell's folder, for relative paths.
        var directory: String?
        /// The shell's PATH.
        var path: String?
        var home = NSHomeDirectory()
        /// The most items returned (`input.completionLimit`).
        var limit = TerminalConfiguration.Input().completionLimit
    }

    /// The word being completed and what comes before it.
    struct Word: Equatable {
        /// The line before the word, kept as it is.
        var before: String
        /// The word as typed (escapes and all).
        var raw: String
        /// The word as the shell reads it.
        var value: String
        /// The command the word belongs to, nil when the word is the command.
        var command: String?
        /// The command's words between it and this one, as the shell reads them.
        var arguments: [String] = []
    }

    static func complete(_ request: Request) -> (word: Word, items: [InputMenu.Item]) {
        let word = self.word(in: request.line)
        let items: [InputMenu.Item]
        switch word.command {
        case nil:
            items = word.value.contains("/") ? paths(word, request, keep: { $0 || $1 }) : commands(word.value, path: request.path)
        case "cd", "pushd", "rmdir":
            items = paths(word, request, keep: { isFolder, _ in isFolder })
        case "git" where word.value.hasPrefix("-") == false:
            let sub = gitSubcommand(in: word.arguments)
            if sub == nil, word.arguments.last != "-C", word.arguments.last != "-c" {
                items = gitSubcommands.filter { $0.hasPrefix(word.value) }
                    .map { InputMenu.Item(display: $0, kind: .subcommand, replacement: $0) }
            } else if let sub, gitBranchSubcommands.contains(sub) {
                let branches = self.branches(word, request)
                items = branches.isEmpty ? paths(word, request) : branches
            } else {
                items = paths(word, request)
            }
        default:
            items = word.value.hasPrefix("-") ? [] : paths(word, request)
        }
        return (word, Array(items.prefix(request.limit)))
    }

    /// git's subcommand: its first argument that is not one of git's own options (`-C <dir>`, `-c <key=value>`, `--…`).
    static func gitSubcommand(in arguments: [String]) -> String? {
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            if argument == "-C" || argument == "-c" {
                index += 2
            } else if argument.hasPrefix("-") {
                index += 1
            } else {
                return argument
            }
        }
        return nil
    }

    /// Splits the line as the shell would, enough to know the last word and its command: spaces separate words
    /// unless escaped or quoted, and `|`, `;`, `&` and `(` start a new command (not the `&` of a redirection such as
    /// `2>&1` or `&>`). Leading assignments (`FOO=1 git …`) are not the command.
    static func word(in line: String) -> Word {
        var words: [(raw: String, value: String)] = []
        var raw = "", value = ""
        var quote: Character?
        var escaped = false
        var wordStart = line.startIndex
        var previous: Character?
        for index in line.indices {
            let char = line[index]
            defer { previous = char }
            let next = line.index(after: index) < line.endIndex ? line[line.index(after: index)] : nil
            let isRedirection = char == "&" && (previous == ">" || previous == "<" || next == ">")
            if raw.isEmpty, value.isEmpty, quote == nil, escaped == false { wordStart = index }
            if escaped {
                raw.append(char); value.append(char); escaped = false
            } else if char == "\\", quote != "'" {
                raw.append(char); escaped = true
            } else if let open = quote {
                raw.append(char)
                if char == open { quote = nil } else { value.append(char) }
            } else if char == "'" || char == "\"" {
                raw.append(char); quote = char
            } else if char == " " || char == "\t" {
                if raw.isEmpty == false { words.append((raw, value)) }
                raw = ""; value = ""
                wordStart = line.index(after: index)
            } else if "|;&(".contains(char), isRedirection == false {
                words = []
                raw = ""; value = ""
                wordStart = line.index(after: index)
            } else {
                raw.append(char); value.append(char)
            }
        }
        if raw.isEmpty { wordStart = line.endIndex }
        let commandWords = words.drop { isAssignment($0.value) }
        return Word(before: String(line[..<wordStart]), raw: raw, value: value, command: commandWords.first?.value,
                    arguments: commandWords.dropFirst().map(\.value))
    }

    /// `NAME=value`, as the shell reads a word before the command.
    static func isAssignment(_ word: String) -> Bool {
        guard let equals = word.firstIndex(of: "="), equals != word.startIndex, let first = word.first,
              first.isLetter || first == "_" else { return false }
        return word[..<equals].allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    /// The folders and files that start with the word's last part, in the folder its first part names.
    /// `keep(isFolder, isExecutable)` picks which.
    static func paths(_ word: Word, _ request: Request, keep: (Bool, Bool) -> Bool = { _, _ in true }) -> [InputMenu.Item] {
        let slash = word.value.lastIndex(of: "/")
        let folderPart = slash.map { String(word.value[...$0]) } ?? ""
        let namePart = slash.map { String(word.value[word.value.index(after: $0)...]) } ?? word.value
        // The word is rebuilt from what the shell reads, escaped: what was typed may have opened a quote that the
        // completion would leave unclosed, and inside double quotes a backslash would stay in the path.
        let typedFolder = rebuilt(folderPart)
        let folder: String
        if folderPart == "~/" || folderPart.hasPrefix("~/") {
            folder = request.home + folderPart.dropFirst()
        } else if folderPart.hasPrefix("/") {
            folder = folderPart
        } else {
            folder = (request.directory ?? request.home) + "/" + folderPart
        }
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else { return [] }
        let wanted = namePart.lowercased()
        return names
            .filter { $0.lowercased().hasPrefix(wanted) && ($0.hasPrefix(".") == false || namePart.hasPrefix(".")) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .compactMap { name in
                let full = (folder as NSString).appendingPathComponent(name)
                var isFolder: ObjCBool = false
                FileManager.default.fileExists(atPath: full, isDirectory: &isFolder)
                guard keep(isFolder.boolValue, FileManager.default.isExecutableFile(atPath: full)) else { return nil }
                let suffix = isFolder.boolValue ? "/" : ""
                return InputMenu.Item(display: name + suffix, kind: isFolder.boolValue ? .folder : .file,
                                      replacement: typedFolder + escaped(name) + suffix)
            }
    }

    /// The programs on the PATH and the shell's builtins that start with `prefix`.
    static func commands(_ prefix: String, path: String?) -> [InputMenu.Item] {
        guard prefix.isEmpty == false else { return [] }
        var names = Set(builtins.filter { $0.hasPrefix(prefix) })
        for folder in (path ?? "").split(separator: ":") where folder.hasPrefix("/") {
            guard let entries = try? FileManager.default.contentsOfDirectory(atPath: String(folder)) else { continue }
            for name in entries where name.hasPrefix(prefix) && names.contains(name) == false {
                if FileManager.default.isExecutableFile(atPath: "\(folder)/\(name)") { names.insert(name) }
            }
        }
        return names.sorted().map { InputMenu.Item(display: $0, kind: .command, replacement: escaped($0)) }
    }

    /// The local and remote branches starting with the word, from one `git for-each-ref` in the shell's folder.
    static func branches(_ word: Word, _ request: Request) -> [InputMenu.Item] {
        guard let directory = request.directory, let git = GitStatusSource.git(path: request.path) else { return [] }
        let output = ProcessRunner.output(
            of: git, ["--no-optional-locks", "-c", "core.fsmonitor=false", "for-each-ref", "--format=%(refname)", "refs/heads", "refs/remotes"],
            directory: directory, environment: ["PATH": request.path ?? "/usr/bin:/bin", "GIT_OPTIONAL_LOCKS": "0", "LC_ALL": "C"]
        )
        // Full names, since the short form of a remote's HEAD is the remote's bare name, which is no branch.
        let names = (output ?? "").split(separator: "\n").compactMap { ref -> String? in
            guard ref.hasSuffix("/HEAD") == false else { return nil }
            for prefix in ["refs/heads/", "refs/remotes/"] where ref.hasPrefix(prefix) { return String(ref.dropFirst(prefix.count)) }
            return nil
        }.filter { $0.hasPrefix(word.value) }
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
            .map { InputMenu.Item(display: $0, kind: .branch, replacement: escaped($0)) }
    }

    /// A word as the shell read it, written back escaped, keeping a leading `~/` (the home folder) as it is.
    /// Completions are written this way, so it is also what a completion list is filtered against.
    static func rebuilt(_ value: String) -> String {
        value.hasPrefix("~/") ? "~/" + escaped(String(value.dropFirst(2))) : escaped(value)
    }

    /// A backslash before what the shell would read as something else.
    static func escaped(_ name: String) -> String {
        var out = ""
        for char in name {
            if " \t'\"\\$`&|;<>()*?[]#!{}".contains(char) || (out.isEmpty && char == "~") { out.append("\\") }
            out.append(char)
        }
        return out
    }

    static let builtins = ["alias", "bg", "bindkey", "builtin", "cd", "command", "echo", "eval", "exec", "exit", "export",
                           "fg", "history", "jobs", "kill", "popd", "print", "printf", "pushd", "pwd", "read", "set",
                           "setopt", "source", "type", "typeset", "ulimit", "unalias", "unset", "unsetopt", "wait", "which"]

    static let gitSubcommands = ["add", "bisect", "blame", "branch", "checkout", "cherry-pick", "clean", "clone", "commit",
                                 "config", "diff", "fetch", "grep", "init", "log", "merge", "mv", "pull", "push", "rebase",
                                 "reflog", "remote", "reset", "restore", "revert", "rm", "show", "stash", "status", "switch",
                                 "tag", "worktree"]

    /// The subcommands whose next word is usually a branch.
    static let gitBranchSubcommands: Set<String> = ["checkout", "switch", "merge", "rebase", "branch", "diff", "log",
                                                    "push", "pull", "cherry-pick", "reset", "show", "worktree"]
}

extension String {
    /// After the last slash: the part of a path a completion list shows.
    var lastPathPart: String { lastIndex(of: "/").map { String(self[index(after: $0)...]) } ?? self }
}
