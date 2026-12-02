@testable import CarrierTerminal
import Foundation
import Testing

/// Tab's completions: which word, what kind of thing it wants, and what goes in the editor.
struct CompleterTests {
    /// A folder with `Sources/`, `My Folder/`, `README.md`, `.hidden` and an executable `run.sh`.
    private func sandbox() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        for folder in ["Sources", "My Folder", "bin"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        for file in ["README.md", ".hidden", "Sources/main.swift", "bin/carrier-tool"] {
            try Data().write(to: root.appendingPathComponent(file))
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.appendingPathComponent("bin/carrier-tool").path)
        return root
    }

    private func complete(_ line: String, in root: URL) -> (word: Completer.Word, items: [InputMenu.Item]) {
        Completer.complete(Completer.Request(line: line, directory: root.path, path: root.appendingPathComponent("bin").path,
                                             home: root.path))
    }

    @Test func theWordIsTheLastOneAndItsCommandTheFirstOfItsPipelineStep() {
        let word = Completer.word(in: "ls -la | git checkout ma")
        #expect(word == Completer.Word(before: "ls -la | git checkout ", raw: "ma", value: "ma", command: "git", arguments: ["checkout"]))
        #expect(Completer.word(in: "cd My\\ Fo").value == "My Fo", "an escaped space stays in the word")
        #expect(Completer.word(in: "cat 'My Fo").value == "My Fo", "and so does a quoted one")
        #expect(Completer.word(in: "git ").raw.isEmpty)
        #expect(Completer.word(in: "echo x && gi").command == nil, "after && the word is a command again")
    }

    @Test func pathsCompleteInTheShellsFolderEscapedWithFoldersEndingInASlash() throws {
        let root = try sandbox()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(complete("cat my", in: root).items.map(\.replacement) == ["My\\ Folder/"], "ignoring case, escaped")
        #expect(complete("cat ", in: root).items.map(\.display) == ["bin/", "My Folder/", "README.md", "Sources/"], "no dotfiles")
        #expect(complete("cat .h", in: root).items.map(\.display) == [".hidden"], "unless asked for")
        #expect(complete("cat Sources/m", in: root).items.map(\.replacement) == ["Sources/main.swift"])
        #expect(complete("cat ~/REA", in: root).items.map(\.replacement) == ["~/README.md"], "~ is the home folder, kept as typed")
        #expect(complete("cd ", in: root).items.map(\.display) == ["bin/", "My Folder/", "Sources/"], "cd: folders only")
    }

    @Test func theCommandsPlaceGetsTheProgramsOnThePathAndTheBuiltins() throws {
        let root = try sandbox()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(complete("carrier-t", in: root).items.map(\.display) == ["carrier-tool"])
        #expect(complete("expo", in: root).items.map(\.display) == ["export"])
        #expect(complete("./bin/car", in: root).items.map(\.replacement) == ["./bin/carrier-tool"], "a path in the command's place")
    }

    @Test func gitGetsItsSubcommandsAndTheBranches() throws {
        let root = try sandbox()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(complete("git chec", in: root).items.map(\.display) == ["checkout"])
        #expect(complete("git checkout --", in: root).items.isEmpty, "no completion for an option")
        let path = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        guard GitStatusSource.git(path: path) != nil else { return }
        let git = try #require(GitStatusSource.git(path: path))
        for arguments in [["init", "-q", "-b", "main"], ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "x"],
                          ["branch", "release/2.12"]] {
            _ = ProcessRunner.output(of: git, arguments, directory: root.path, environment: ["PATH": path])
        }
        let items = Completer.complete(Completer.Request(line: "git switch rel", directory: root.path, path: path, home: root.path)).items
        #expect(items.map(\.display) == ["release/2.12"])
        #expect(items.first?.kind == .branch)
    }

    @Test func helpers() {
        #expect(Completer.escaped("My File (1).txt") == "My\\ File\\ \\(1\\).txt")
        #expect(Completer.escaped("~x") == "\\~x")
        #expect(TerminalSession.sharedPrefix(["Sources/", "Scripts/", "Sandbox"]) == "S")
        #expect(TerminalSession.firstWord(of: "checkout release/2.12") == "checkout ")
        #expect(TerminalSession.firstWord(of: " release/2.12") == " release/")
        #expect(TerminalSession.firstWord(of: "2.12") == "2.12")
    }
}

/// The cases a first pass got wrong.
struct CompleterEdgeTests {
    @Test func redirectionsAssignmentsAndGitsOwnOptionsAreNotTheCommand() {
        #expect(Completer.word(in: "echo foo 2>&1 l").command == "echo", "the & of 2>&1 starts no command")
        #expect(Completer.word(in: "ls &> out l").command == "ls")
        #expect(Completer.word(in: "FOO=1 BAR=x git checkout m").command == "git")
        #expect(Completer.word(in: "FOO=1 BAR=x git checkout m").arguments == ["checkout"])
        #expect(Completer.gitSubcommand(in: ["-C", "x", "--no-pager", "checkout"]) == "checkout")
        #expect(Completer.gitSubcommand(in: ["-C", "x"]) == nil)
    }

    @Test func aWordOpenedWithAQuoteIsWrittenBackEscaped() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("My Folder/Sub dir"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let items = Completer.complete(Completer.Request(line: "cd \"My Folder/Su", directory: root.path, path: nil, home: root.path)).items
        #expect(items.map(\.replacement) == ["My\\ Folder/Sub\\ dir/"])
        #expect(Completer.rebuilt("~/My Folder") == "~/My\\ Folder")
    }
}
