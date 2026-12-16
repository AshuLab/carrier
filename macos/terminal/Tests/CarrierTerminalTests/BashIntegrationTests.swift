@testable import CarrierTerminal
import Foundation
import Testing

/// Our bash hooks in a real bash (macOS's 3.2, or the one on the PATH), with a home of its own so the person's
/// dotfiles stay out of it; what is in that home's startup files is what the person's would be.
@MainActor
final class BashIntegrationTests {
    let root: URL
    let home: URL
    let integration: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-bash-\(UUID().uuidString)")
        home = root.appendingPathComponent("home")
        integration = root.appendingPathComponent("integration")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    nonisolated deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func session(profile: String = "", style: TerminalStyle = .carrier, edit: (inout TerminalConfiguration) -> Void = { _ in }) throws -> TerminalSession {
        try profile.write(to: home.appendingPathComponent(".bash_profile"), atomically: true, encoding: .utf8)
        var configuration = TerminalConfiguration()
        configuration.style = style
        configuration.shell.path = "/bin/bash"
        configuration.shell.integrationDirectory = integration.path
        configuration.shell.workingDirectory = home.path
        configuration.shell.environment = ["HOME": home.path, "BASH_SILENCE_DEPRECATION_WARNING": "1", "HISTFILE": home.appendingPathComponent(".bash_history").path]
        edit(&configuration)
        let session = try TerminalSession(configuration: configuration)
        session.resize(cols: 80, rows: 24, cellWidth: 8, cellHeight: 16)
        try session.start()
        return session
    }

    /// The bound only says how long a failure waits: a pass costs what the work took, so a loaded machine can be slow without failing the test.
    private func wait(_ ok: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(60)
        while ok() == false, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
    }

    private func run(_ session: TerminalSession, _ command: String) async throws {
        let before = session.blocks.count
        session.inputText = command
        session.submit()
        try await wait { session.blocks.count > before && session.blocks.last?.finishedAt != nil && session.isAtPrompt }
    }

    @Test func blocksExitCodesAndTheFolderComeFromBash() async throws {
        let session = try session(profile: "export FROM_PROFILE=yes\n")
        defer { session.hangUp() }
        try await wait { session.isNativeInputActive }
        #expect(session.isNativeInputActive, "the editor takes the keys at bash's prompt")
        try await run(session, "echo $FROM_PROFILE")
        try await run(session, "false")
        try await run(session, "cd /tmp")
        try await run(session, "echo ñandú 日本 🚀")
        #expect(session.blocks.map(\.command) == ["echo $FROM_PROFILE", "false", "cd /tmp", "echo ñandú 日本 🚀"])
        #expect(session.blocks.map(\.exitCode) == [0, 1, 0, 0])
        #expect(session.blocks.allSatisfy { $0.isReportedByShell }, "each command reported with the token")
        #expect(session.engine.outputText(of: session.blocks[0]) == "yes", "the profile was loaded")
        #expect(["/tmp", "/private/tmp"].contains(session.workingDirectory ?? ""))
        #expect(session.engine.shellVariables["HISTFILE"]?.hasSuffix(".bash_history") == true)
    }

    /// The shell's history file is read from its end, up to `input.historyFileMaxBytes`.
    @Test func theHistoryFileIsReadUpToItsLimit() async throws {
        let file = home.appendingPathComponent(".bash_history")
        let text = (1...3000).map { "echo entry-\($0) " + String(repeating: "x", count: 80) }.joined(separator: "\n") + "\n"
        func entries(limit: Int?) async throws -> [String] {
            // bash trims the file when it exits, so each shell gets it whole
            try text.write(to: file, atomically: true, encoding: .utf8)
            let session = try session {
                $0.shell.environment["HISTFILESIZE"] = "100000"  // bash cuts its own file to 500 lines otherwise
                if let limit { $0.input.historyFileMaxBytes = limit }
            }
            defer { session.hangUp() }
            try await wait { session.history.entries.count > 100 }
            return session.history.entries
        }
        let all = try await entries(limit: nil)
        #expect(all.count == 3000, "the default (4 MB) holds the whole file")
        let tail = try await entries(limit: 100_000)
        #expect((1000...1200).contains(tail.count), "100 KB of 90-byte lines: \(tail.count)")
        #expect(tail.last == all.last, "the newest commands are the ones kept")
    }

    /// The lines go in as one edit (not run as each is typed), and are one block, as in zsh: bash runs its
    /// PROMPT_COMMAND between them but draws no prompt.
    @Test func aCommandOfSeveralLinesIsOneBlock() async throws {
        let session = try session()
        defer { session.hangUp() }
        try await wait { session.isNativeInputActive }
        try await run(session, "echo one\necho two")
        try await run(session, "echo three")
        #expect(session.blocks.map(\.command) == ["echo one\necho two", "echo three"])
        #expect(session.blocks.map { session.engine.outputText(of: $0) } == ["one\ntwo", "three"])
        #expect(session.blocks.first?.isReportedByShell == true, "every line reported with the token")
    }

    @Test func theCarrierStyleHidesBashsPromptAndTheClassicOneKeepsIt() async throws {
        let profile = "PS1='MYPROMPT$ '\nPROMPT_COMMAND='OWN_HOOK_RAN=1'\n"
        let carrier = try session(profile: profile, style: .carrier)
        defer { carrier.hangUp() }
        try await wait { carrier.isNativeInputActive }
        try await run(carrier, "echo $OWN_HOOK_RAN")
        #expect(carrier.engine.snapshot().lines.joined().contains("MYPROMPT") == false)
        #expect(carrier.blocks.last.flatMap(carrier.engine.outputText(of:)) == "1", "the person's PROMPT_COMMAND still runs")

        let classic = try session(profile: profile, style: .classic)
        defer { classic.hangUp() }
        try await wait { classic.phase == .input }
        #expect(classic.engine.snapshot().lines.joined().contains("MYPROMPT$"))
    }

    @Test func anEmptyEnterAndAFailingDebugTrapDoNotMakeBlocks() async throws {
        let session = try session(profile: "set -u\n")
        defer { session.hangUp() }
        try await wait { session.isNativeInputActive }
        session.send("\r")
        session.send("\r")
        // the shell reads its input in order: once the command after the two empty lines has finished, they were handled and made no block
        try await run(session, "true")
        #expect(session.blocks.map(\.command) == ["true"], "set -u in the profile: the hooks read nothing unset, and an empty enter is no block")
        #expect(session.exitStatus == nil)
    }

    /// PROMPT_COMMANDs people have: one ending in `; ` (history sharing), one ending in a comment, and a DEBUG trap
    /// with quotes in it, which still runs as it was.
    @Test func awkwardPromptCommandsAndTrapsKeepWorking() async throws {
        let profile = """
        export PROMPT_COMMAND="history -a; $PROMPT_COMMAND"
        PROMPT_COMMAND+='true # a comment'
        trap 'TRAPPED="it'\\''s"' DEBUG
        """
        let session = try session(profile: profile)
        defer { session.hangUp() }
        try await wait { session.isNativeInputActive }
        try await run(session, "echo $TRAPPED")
        #expect(session.blocks.map(\.command) == ["echo $TRAPPED"])
        #expect(session.blocks.last.flatMap(session.engine.outputText(of:)) == "it's")
    }

    /// A line history skips (a leading space with ignorespace) is not the shell's reported command: the block shows
    /// what ran, but it is neither remembered nor run again.
    @Test func aLineHistorySkipsIsNotTrusted() async throws {
        let session = try session(profile: "HISTCONTROL=ignoreboth\n")
        defer { session.hangUp() }
        try await wait { session.isNativeInputActive }
        try await run(session, "echo build && echo make")
        try await run(session, " echo make")
        #expect(session.blocks.map(\.isReportedByShell) == [true, false])
        #expect(session.blocks.last?.command == "echo make")
    }

    @Test func extdebugAndALaterPromptCommandMakeNoFakeBlocks() async throws {
        let session = try session(profile: "shopt -s extdebug\nset -T\n")
        defer { session.hangUp() }
        try await wait { session.isNativeInputActive }
        try await run(session, "PROMPT_COMMAND=\"late_hook; $PROMPT_COMMAND\"; late_hook() { :; }")
        session.send("\r")
        try await run(session, "echo after")
        #expect(session.blocks.map(\.command) == ["PROMPT_COMMAND=\"late_hook; $PROMPT_COMMAND\"; late_hook() { :; }", "echo after"])
        #expect(session.blocks.allSatisfy { $0.isReportedByShell })
    }

    @Test func aLineThatPrintsNothingStillJoinsTheNextOne() async throws {
        let session = try session()
        defer { session.hangUp() }
        try await wait { session.isNativeInputActive }
        try await run(session, "cd /tmp\necho two")
        #expect(session.blocks.map(\.command) == ["cd /tmp\necho two"])
        #expect(session.blocks.first.flatMap(session.engine.outputText(of:)) == "two")
    }

    @Test func aCommandPaneKeepsItsOwnArguments() async throws {
        var configuration = TerminalConfiguration()
        configuration.shell.path = "/bin/bash"
        configuration.shell.arguments = ["-c", "echo pane; sleep 5"]
        configuration.shell.integrationDirectory = integration.path
        let session = try TerminalSession(configuration: configuration)
        try session.start()
        defer { session.hangUp() }
        try await wait { session.engine.snapshot().lines.joined().contains("pane") }
        #expect(session.engine.snapshot().lines.joined().contains("pane"))
        #expect(session.showsInputPanel == false, "no hooks: a classic terminal")
    }

    /// zsh too: a command pane runs without the hooks, and what it runs gets no token.
    @Test func aZshCommandPaneInheritsNoToken() async throws {
        var configuration = TerminalConfiguration()
        configuration.shell.path = "/bin/zsh"
        configuration.shell.arguments = ["-lc", "env | grep -c CARRIER_TERM; sleep 5"]
        configuration.shell.integrationDirectory = integration.path
        // a login shell reads the startup files of its home: the person's own would make the test as slow or as chatty as they are
        configuration.shell.environment = ["HOME": home.path, "ZDOTDIR": home.path]
        let session = try TerminalSession(configuration: configuration)
        try session.start()
        defer { session.hangUp() }
        try await wait { session.engine.snapshot().lines.contains { $0.hasPrefix("0") } }
        #expect(session.engine.snapshot().lines.contains { $0.hasPrefix("0") }, "no CARRIER_TERM variable")
        #expect(session.showsInputPanel == false)
    }

    @Test func bashAndFishHistoryFilesAreRead() {
        let bash = Data("ls\n#1700000000\ngit status\n#notatime\n".utf8)
        #expect(CommandHistory.parseBash(bash) == ["ls", "git status", "#notatime"])
        let fish = Data("- cmd: ls -la\n  when: 1700000000\n- cmd: echo a\\\\b\\nsecond\n  when: 1\n  paths:\n    - /tmp\n".utf8)
        #expect(CommandHistory.parseFish(fish) == ["ls -la", "echo a\\b\nsecond"])
    }

    @Test func fishFindsOurFolderFirstAndGetsItsDefaultsBack() throws {
        let unset = try ShellIntegration.install(.fish, in: integration, environment: [:])
        let folder = integration.appendingPathComponent("fish").path
        #expect(unset["XDG_DATA_DIRS"] == "\(folder):\(ShellIntegration.fishDefaultDataDirs)")
        #expect(unset["CARRIER_TERM_FISH_XDG_UNSET"] == "1")
        #expect(FileManager.default.fileExists(atPath: folder + "/fish/vendor_conf.d/carrier.fish"))
        let own = try ShellIntegration.install(.fish, in: integration, environment: ["XDG_DATA_DIRS": "/opt/share"])
        #expect(own["XDG_DATA_DIRS"] == "\(folder):/opt/share")
        #expect(own["CARRIER_TERM_FISH_XDG_UNSET"] == nil)
        #expect(ShellKind(program: "/opt/homebrew/bin/fish") == .fish)
        #expect(ShellKind(program: "-bash") == .bash)
        #expect(ShellKind(program: "nu") == nil)
    }
}
