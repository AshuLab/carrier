import CarrierTerminal
import Foundation

/// Drives a real zsh with no window: prompt events, blocks, folder, full-screen detection and a PNG of the grid.
@MainActor
enum SelfTest {
    static func run() -> Bool {
        var passed = true
        func expect(_ ok: Bool, _ what: String) {
            print(ok ? "ok   " : "FAIL ", what)
            passed = passed && ok
        }

        let session: TerminalSession
        do {
            var configuration = TerminalConfiguration()
            configuration.appearance.fontName = ProcessInfo.processInfo.environment["LAB_FONT"]
            configuration.appearance.ligatures = ProcessInfo.processInfo.environment["LAB_LIGATURES"] != "0"
            configuration.shell.integrationDirectory = integrationDirectory.path
            // LAB_SHELL=/bin/bash runs the same checks in another shell.
            configuration.shell.path = ProcessInfo.processInfo.environment["LAB_SHELL"]
            // Its commands stay out of the person's own history.
            // bash takes HISTFILE from the environment; macOS's /etc/zshrc overwrites it with ~/.zsh_history, so zsh gets a ZDOTDIR whose .zshrc (read after /etc/zshrc) sets it back.
            let history = runDirectory.appendingPathComponent("selftest-history").path
            let zdotdir = runDirectory.appendingPathComponent("selftest-zdotdir", isDirectory: true)
            try FileManager.default.createDirectory(at: zdotdir, withIntermediateDirectories: true)
            try "HISTFILE='\(history)'\n".write(to: zdotdir.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
            configuration.shell.environment["HISTFILE"] = history
            configuration.shell.environment["ZDOTDIR"] = zdotdir.path
            session = try TerminalSession(configuration: configuration)
            try session.start()
        } catch {
            print("FAIL could not start: \(error)")
            return false
        }

        expect(wait(10) { session.phase == .input }, "the prompt reports input start")
        // As in the app: the shell starts at 80×24 and the window then sizes it, with the prompt already drawn.
        session.resize(cols: 100, rows: 30, cellWidth: 8, cellHeight: 17)
        _ = wait(0.5) { false }

        let commands = ["echo hola ñandú 日本 🚀", "false", #"printf '\e[1;31mrojo\e[0m \e[4msubrayado\e[0m != => -> \n'"#, "cd /tmp", "sleep 0.3"]
        for command in commands {
            let before = session.blocks.count
            session.send(command + "\r")
            let done = wait(10) { session.blocks.count > before && session.blocks.last?.finishedAt != nil && session.phase == .input }
            expect(done && session.blocks.last?.command == command, "block for `\(command)`")
        }
        let codes = session.blocks.map { $0.exitCode }
        expect(codes == [0, 1, 0, 0, 0], "exit codes \(codes.map { $0.map(String.init) ?? "nil" })")
        expect(session.workingDirectory == "/tmp" || session.workingDirectory == "/private/tmp", "folder is /tmp (\(session.workingDirectory ?? "nil"))")
        expect((session.blocks.last?.duration ?? 0) >= 0.3, "sleep 0.3 lasted \(session.blocks.last?.duration ?? 0)s")

        session.send("less /etc/hosts\r")
        expect(wait(10) { session.isAltScreen }, "less switches to the alternate screen")
        expect(session.phase == .running && session.hasForegroundJob, "while less runs: phase \(session.phase), foreground \(session.foregroundProcess ?? "nil")")
        session.send("q")
        expect(wait(10) { session.isAltScreen == false && session.phase == .input }, "back to the prompt after less")
        expect(session.hasForegroundJob == false, "the shell owns the terminal again (\(session.foregroundProcess ?? "nil"))")

        let screen = session.engine.snapshot().lines.joined(separator: "\n")
        expect(screen.contains("hola ñandú 日本 🚀"), "the grid shows the UTF-8 output")

        let spans = session.engine.visibleBlocks()
        expect(spans.count == session.blocks.count, "every block is on screen (\(spans.count) of \(session.blocks.count))")
        let echo = session.blocks.first { $0.command.hasPrefix("echo hola") }
        expect(echo.flatMap(session.engine.outputText(of:)) == "hola ñandú 日本 🚀", "a block's output copies on its own")
        let falseSpan = spans.first { $0.block.command == "false" }
        expect(falseSpan.map { $0.top == $0.bottom && $0.outputTop == nil } == true, "`false` prints nothing: a one-row block")

        try? FileManager.default.createDirectory(at: runDirectory, withIntermediateDirectories: true)
        try? session.renderPNG(to: runDirectory.appendingPathComponent("blocks.png"))
        try? session.renderPNG(to: runDirectory.appendingPathComponent("hover.png"), hovering: 1)
        let plain = session.configuration
        var card = plain
        card.blocks.hover.border = true
        card.blocks.hover.margin = 4
        session.configuration = card
        try? session.renderPNG(to: runDirectory.appendingPathComponent("hover-card.png"), hovering: 1)
        session.configuration = plain

        let beforeSeq = session.blocks.count
        session.send("seq 1 200\r")
        _ = wait(10) { session.blocks.count > beforeSeq && session.phase == .input }
        session.send("echo typed")
        _ = wait(1) { session.engine.snapshot().lines.contains { $0.contains("echo typed") } }
        session.clearScreen()
        _ = wait(1) { false }
        let cleared = session.engine.snapshot().lines
        let promptRow = cleared.firstIndex { $0.contains("echo typed") }
        expect(session.engine.scrollbackRows == 0, "⌘K empties the scrollback (\(session.engine.scrollbackRows) rows left)")
        expect(promptRow != nil && promptRow! <= 1, "⌘K leaves the prompt, with what was typed, on top (row \(promptRow.map(String.init) ?? "none"))")
        session.send("\u{15}")
        let beforeTrue = session.blocks.count
        session.send("true\r")
        _ = wait(10) { session.blocks.count > beforeTrue && session.phase == .input }
        let afterClear = session.engine.visibleBlocks().map(\.block.command)
        expect(afterClear == ["true"], "the first command after ⌘K gets its block (\(afterClear))")

        session.send("\r")
        session.send("\r")
        let beforeEmpty = session.blocks.count
        session.send("true\r")
        _ = wait(10) { session.blocks.count > beforeEmpty && session.phase == .input }
        let last = session.engine.visibleBlocks().last
        expect(last.map { $0.top == $0.bottom } == true, "empty Enters stay out of the next block (rows \(last.map { "\($0.top)–\($0.bottom)" } ?? "none"))")

        try? FileManager.default.createDirectory(at: runDirectory, withIntermediateDirectories: true)
        let png = runDirectory.appendingPathComponent("selftest.png")
        do {
            try session.renderPNG(to: png)
            print("png  ", png.path)
        } catch {
            expect(false, "PNG: \(error)")
        }

        // The carrier style sets the shell's own prompt aside; the classic one gives it back.
        func livePrompt() -> String {
            guard let row = session.engine.livePromptRow() else { return "?" }
            return session.engine.snapshot().lines[row].trimmingCharacters(in: .whitespaces)
        }
        expect(livePrompt().isEmpty, "carrier style: zsh draws no prompt (\"\(livePrompt())\")")
        let carrierConfiguration = session.configuration
        var classicConfiguration = carrierConfiguration
        classicConfiguration.style = .classic
        session.configuration = classicConfiguration
        session.send("\r")
        expect(wait(5) { livePrompt().isEmpty == false }, "classic style: the theme's prompt is back (\"\(livePrompt())\")")
        session.configuration = carrierConfiguration
        session.send("\r")
        expect(wait(5) { livePrompt().isEmpty }, "and carrier sets it aside again")

        // The context chips: the shell reports its PATH, git and node are read with it.
        expect(wait(5) { session.engine.shellVariables["PATH"]?.isEmpty == false }, "the shell reports its PATH for the chips")
        let repo = runDirectory.appendingPathComponent("selftest-repo")
        try? FileManager.default.removeItem(at: repo)
        try? FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        session.send("cd \(repo.path) && git init -q -b chips-test && touch nuevo.txt\r")
        expect(wait(10) { session.context.git?.branch == "chips-test" }, "the git chip shows the branch (\(session.context.git?.branch ?? "none"))")
        expect(session.context.git?.changes == 1, "and one untracked file (\(session.context.git?.changes ?? -1))")
        let shellPath = session.engine.shellVariables["PATH"] ?? ""
        if shellPath.split(separator: ":").contains(where: { FileManager.default.isExecutableFile(atPath: "\($0)/node") }) {
            expect(wait(10) { session.context.nodeVersion?.hasPrefix("v") == true }, "the node chip shows \(session.context.nodeVersion ?? "nothing")")
        } else {
            print("skip  no node on the shell's PATH")
        }
        session.send("cd /tmp\r")
        expect(wait(10) { session.context.git == nil }, "outside a repository the git chips hide")

        // The native editor at the bottom (the carrier style, the default).
        expect(session.showsInputPanel && session.isNativeInputActive, "at the prompt the native input is on")
        expect(session.engine.livePromptRow() != nil, "the live prompt row is known, to hide it")
        func submit(_ text: String) -> CommandBlock? {
            let before = session.blocks.count
            session.inputText = text
            session.submit()
            _ = wait(10) { session.blocks.count > before && session.blocks.last?.finishedAt != nil && session.phase == .input }
            return session.blocks.count > before ? session.blocks.last : nil
        }
        let native = submit("echo nativo ñ")
        expect(native?.command == "echo nativo ñ" && session.inputText.isEmpty, "Enter in the editor runs the command (\(native?.command ?? "none"))")
        expect(native.flatMap(session.engine.outputText(of:)) == "nativo ñ", "its output lands in its block")
        let multi = submit("echo uno\necho dos")
        expect(multi.flatMap(session.engine.outputText(of:)) == "uno\ndos", "a two-line command runs as one (\(multi.flatMap(session.engine.outputText(of:)) ?? "none"))")
        session.inputText = "sleep 0.5"
        session.submit()
        expect(wait(5) { session.isNativeInputActive == false }, "while a command runs, the editor steps aside")
        expect(wait(5) { session.isNativeInputActive }, "and comes back at the next prompt")

        // The editor's history: ↑/↓ by what was typed, Ctrl+R's list, the shell's file.
        session.inputText = "echo nat"
        expect(session.showOlderCommand() && session.inputText == "echo nativo ñ", "↑ brings back the command starting with what was typed (\(session.inputText))")
        expect(session.showNewerCommand() && session.inputText == "echo nat", "↓ goes back to what was typed (\(session.inputText))")
        session.inputText = ""
        session.openHistoryMenu()
        session.inputText = "DOS"
        expect(session.inputMenu?.items.first?.display == "echo uno\necho dos", "Ctrl+R lists the commands containing what is typed (\(session.inputMenu?.items.first?.display ?? "none"))")
        session.acceptMenu()
        expect(session.inputMenu == nil && session.inputText == "echo uno\necho dos", "and Enter puts the match in the editor")
        session.inputText = "echo nat"
        expect(session.suggestion == "ivo ñ", "the suggestion is the rest of the newest match (\(session.suggestion ?? "none"))")
        session.acceptSuggestion(wholeLine: false)
        expect(session.inputText == "echo nativo " && session.suggestion == "ñ", "⌥→ takes a word of it (\(session.inputText))")
        session.acceptSuggestion()
        expect(session.inputText == "echo nativo ñ" && session.suggestion == nil, "→ takes the rest")
        session.inputText = "cat \(repo.path)/nue"
        session.complete()
        expect(wait(5) { session.inputText == "cat \(repo.path)/nuevo.txt " }, "Tab completes a path (\(session.inputText))")
        session.inputText = "git st"
        session.complete()
        expect(wait(5) { session.inputMenu?.kind == .completion }, "several matches open the list (\(session.inputMenu?.items.map(\.display) ?? []))")
        session.moveMenuSelection(by: 1)
        session.acceptMenu()
        expect(session.inputText == "git status ", "and Enter takes the one chosen (\(session.inputText))")
        session.inputText = ""
        if let file = session.engine.shellVariables["HISTFILE"] {
            // The shell may only touch a history file of the lab's own: the person's must never be written by a test.
            expect(file.hasPrefix(runDirectory.path + "/"), "the shell's history file is inside .run/ (\(file))")
        } else {
            print("skip  the shell has no HISTFILE: only this session's commands are remembered")
        }

        if ProcessInfo.processInfo.environment["LAB_BENCH"] != nil { bench(session) }
        session.send("exit\r")
        expect(wait(5) { session.exitStatus == 0 }, "exit ends the shell with status 0 (\(session.exitStatus.map(String.init) ?? "still running"))")
        return passed
    }

    private static func bench(_ session: TerminalSession) {
        let before = session.blocks.count
        let start = Date()
        session.send("seq 1 500000\r")
        _ = wait(60) { session.blocks.count > before && session.blocks.last?.finishedAt != nil }
        print(String(format: "bench seq 1 500000: %.2fs", Date().timeIntervalSince(start)))
        let draw = Date()
        for _ in 0..<100 { _ = session.engine.snapshot() }
        print(String(format: "bench snapshot: %.2f ms", Date().timeIntervalSince(draw) * 10))
    }

    /// Spins the main run loop (where the pty is read) until `condition` holds.
    private static func wait(_ seconds: TimeInterval, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while condition() == false, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        return condition()
    }
}
