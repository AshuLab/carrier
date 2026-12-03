import Foundation

/// The fake content of each scene: what a shell and a test runner would have written, fed to a real engine with the marks our hooks send, so the blocks,
/// the colours and the cursor come out of the same code as a pane's. It is program output, so it stays English whatever the app's language is.
enum PreviewTranscript {
    /// A command the fake shell ran. `exit` nil is a command still running.
    struct Command {
        var text: String
        var output: [String]
        var exit: Int32?
        var seconds: TimeInterval
    }

    /// The clock of the fake shell: a block's duration is what the transcript says, whatever the time it takes to draw.
    final class Clock {
        var date = DateComponents(calendar: .current, year: 2026, month: 1, day: 1, hour: 14, minute: 32).date ?? Date(timeIntervalSince1970: 0)
        func advance(_ seconds: TimeInterval) { date.addTimeInterval(seconds) }
    }

    /// The folder and git state every block starts in, as its header and the chips say them.
    static var context: CommandContext {
        CommandContext(
            directory: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("carrier").path,
            prompt: PromptContext(nodeVersion: "v22.11.0", git: GitStatus(branch: "feat/terminal-ui", changes: 3)))
    }

    static let promptMark = "❯"

    // MARK: Colours, by ANSI index

    private static func sgr(_ code: String, _ text: String) -> String { "\u{1b}[\(code)m\(text)\u{1b}[0m" }
    private static func red(_ text: String) -> String { sgr("31", text) }
    private static func green(_ text: String) -> String { sgr("32", text) }
    private static func yellow(_ text: String) -> String { sgr("33", text) }
    private static func magenta(_ text: String) -> String { sgr("35", text) }
    private static func cyan(_ text: String) -> String { sgr("36", text) }
    private static let hideCursor = "\u{1b}[?25l"
    private static func grey(_ text: String) -> String { sgr("90", text) }

    // MARK: Blocks

    private static let build = Command(text: "pnpm build", output: [green("✓") + " built in 1.2 s"], exit: 0, seconds: 1.2)
    private static let failedTests = Command(text: "pnpm test", output: [red("✗ 2 tests failed")], exit: 1, seconds: 3.4)

    /// The commands a scene with blocks ran, oldest first, and whether the shell waits at a prompt after them.
    static func commands(_ scene: PreviewScene) -> (commands: [Command], livePrompt: Bool)? {
        switch scene {
        case .carrierStyle:
            return ([build, failedTests], true)
        case .blocks:
            // The newest ones are short so that the long block's header has scrolled away and its command is pinned: the pane has room for only so much.
            let long = Command(
                text: "pnpm test:integration --workspace all",
                output: (1...24).map { green("PASS") + " packages/package-\($0)" } + [grey("… 214 more lines")], exit: 0, seconds: 12)
            let quick = Command(text: "git add .", output: [], exit: 0, seconds: 0.2)
            let failed = Command(text: "git pull --ff-only", output: [], exit: 1, seconds: 3.4)
            let running = Command(text: "pnpm dev", output: [yellow("●") + " listening on :3000"], exit: nil, seconds: 0)
            return ([long, quick, failed, running], false)
        default:
            return nil
        }
    }

    // MARK: Plain grids

    private static let location = cyan("~/carrier") + " " + magenta("feat/terminal-ui")

    /// The lines of a scene that is a plain grid, as one stream with its colours; the cursor is where the last line ends (the cursor scene moves it back one).
    static func lines(_ scene: PreviewScene, fallback: String?) -> [String]? {
        switch scene {
        case .classicStyle:
            return [location, green("❯") + " pnpm test && git status", sgr("1;32", "✓ PASS") + " 1609 tests", yellow("WARN") + " deprecated API  " + red("ERR") + " failed",
                    grey("dist/index.js  12 kB"), location, green("❯") + " "]
        case .commandLine:
            return [green("✓") + " built in 1.2 s", grey("dist/index.js  12 kB")] + [hideCursor]
        case .colors:
            let strip = (0..<2).map { row in (0..<8).map { "\u{1b}[48;5;\(row * 8 + $0)m    \u{1b}[0m " }.joined() }
            return [location, green("❯") + " pnpm test",
                    sgr("1;32", "✓ PASS") + " 1609 tests   " + sgr("1", "bold text") + "   " + sgr("1;31", "error:") + " bold red",
                    "selected text  and the rest", "3 matches: error … error … error"] + strip + ["\u{1b}[2;11H"]
        case .text:
            return [cyan("\u{F07B} ~/carrier") + " " + magenta("\u{E0A0} feat/terminal-ui"), green("❯") + " pnpm test && git status",
                    sgr("1", "bold") + "  " + sgr("2", "faint") + "  " + sgr("4", "underline") + "  " + sgr("9", "strikethrough") + "  " + sgr("3", "italic"),
                    "a != b  => c  >= d  -> e  <= f  fi fl", "\u{E718} \u{E725} \u{F09B}  " + grey(fallback.map { "↳ " + $0 } ?? ""),
                    "日本語のテキスト ＡＢＣ │ ──────── ▒▒▒", "The quick brown fox 0O 1lI|", hideCursor]
        case .cursor:
            // the cursor goes back onto the x
            return [location, green("❯") + " echo x\u{1b}[D"]
        case .search:
            return [green("❯") + " pnpm test", "  FAIL packages/terminal › cursor error at line 42, column 9",
                    "  FAIL packages/core › shell error opening the history file", "  WARN packages/ui › error handled, retrying in 2 s",
                    grey("  … 9 more matches above"), green("❯") + " "]
        default:
            return nil
        }
    }

    // MARK: Feeding

    private static let markA = "\u{1b}]133;A\u{07}", markB = "\u{1b}]133;B\u{07}"

    static func feed(_ commands: [Command], livePrompt: Bool, into engine: TerminalEngine, clock: Clock) {
        engine.currentContext = context
        for command in commands {
            clock.advance(1)
            let named = command.text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            engine.feed(markA + promptMark + " " + markB + command.text + "\r\n" + "\u{1b}]133;C;cmdline_url=\(named)\u{07}")
            // a command that is running has not ended its last line: the cursor stays on it
            engine.feed(command.output.joined(separator: "\r\n") + (command.exit == nil || command.output.isEmpty ? "" : "\r\n"))
            if let code = command.exit {
                clock.advance(command.seconds)
                engine.feed("\u{1b}]133;D;\(code)\u{07}")
            }
        }
        if livePrompt { engine.feed(markA + promptMark + " " + markB) }
    }

    static func feed(_ lines: [String], into engine: TerminalEngine) { engine.feed(lines.joined(separator: "\r\n")) }

    // MARK: The lists

    static let history = [
        "pnpm test --watch", "pnpm build", "git status", "git commit -m \"fix: cursor\"", "docker compose up -d", "cargo test --lib", "node scripts/seed.ts",
        "ls -la ~/carrier", "pnpm design:check", "git rebase -i HEAD~3", "curl -s localhost:3000", "pnpm typecheck", "git log --oneline", "tail -f dev.log",
        "pnpm install", "git stash pop", "make clean", "open .", "echo $PATH", "pnpm lint",
    ]

    static let completions: [(display: String, kind: InputMenu.Item.Kind)] = [
        ("pnpm", .command), ("pnpm-lock.yaml", .file), ("packages/", .folder), ("node_modules/", .folder), ("package.json", .file), ("README.md", .file),
        ("src/", .folder), ("tsconfig.json", .file), (".gitignore", .file), ("dist/", .folder), ("CHANGELOG.md", .file), ("docs/", .folder), ("AGENTS.md", .file),
        ("design/", .folder), ("LICENSE", .file), ("scripts/", .folder), ("drizzle.config.ts", .file), ("macos/", .folder), ("vitest.config.ts", .file),
        (".github/", .folder),
    ]

    /// The editor of the command line: its text in the line mode, one line in the lists mode, and what follows the cursor.
    static let editorLines = ["docker run --rm -it \\", "  -v \"$PWD\":/app \\", "  -p 3000:3000 \\", "  node:22 pnpm test"]
    static let suggestion = " --watch"
    static let historyQuery = "git", completionQuery = "pn"
}
