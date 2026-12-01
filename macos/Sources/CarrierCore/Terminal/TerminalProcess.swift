import Foundation

/// How a process is drawn: a symbol of the app, the bundled mark of an AI provider (`ProviderIcons`) or the bundled icon of a language or tool (`FileIcons`,
/// named by a file that wears it, so `fileIcon` finds it).
public enum TerminalProcessMark: Equatable, Sendable {
    case symbol(AppIcon)
    case provider(String)
    case file(String)
}

/// What a pane is running, for the icon of its row. Read from the program on its tty (`TerminalProcessModel.kind`), and until the tty has been read from the
/// command the pane was started with.
public enum TerminalProcess: CaseIterable, Sendable {
    case shell
    // AI agents: the three with a mark of their own, Ollama, and the rest of the command-line agents with one robot
    case claude, codex, antigravity, ollama, agent
    // what a project is built and run with
    case packages, node, python, swift, go, rust, docker, make
    case git, database, editor, ssh, tail

    public init(running text: String?) {
        let program = text?.split(whereSeparator: \.isWhitespace).first.map { String($0.split(separator: "/").last ?? $0).lowercased() } ?? ""
        // `python3.12` and `Python` are Python as much as `python3` is
        self = Self.allCases.first { $0.programs.contains(program) || ($0 == .python && program.hasPrefix("python")) } ?? .shell
    }

    /// The names of the programs that make a pane this process.
    private var programs: [String] {
        switch self {
        case .shell: []
        case .claude: ["claude", "claude-code"]
        case .codex: ["codex"]
        case .antigravity: ["agy", "antigravity"]
        case .ollama: ["ollama"]
        case .agent: ["gemini", "gemini-cli", "opencode", "aider", "cursor-agent", "copilot", "amp", "qwen", "goose", "crush"]
        case .packages: ["pnpm", "npm", "npx", "yarn", "bun", "bunx"]
        case .node: ["node", "deno", "tsx", "ts-node"]
        case .python: ["python", "python3", "uv", "pip", "pip3", "pytest"]
        case .swift: ["swift", "swiftc", "xcodebuild"]
        case .go: ["go"]
        case .rust: ["cargo", "rustc"]
        case .docker: ["docker", "docker-compose", "podman"]
        case .make: ["make", "cmake"]
        case .git: ["git"]
        case .database: ["psql", "sqlite3", "mysql", "redis-cli"]
        case .editor: ["vim", "nvim", "nano", "emacs", "hx"]
        case .ssh: ["ssh"]
        case .tail: ["tail", "less", "watch"]
        }
    }

    public var mark: TerminalProcessMark {
        switch self {
        case .shell: .symbol(.terminal)
        case .claude: .provider("claude")
        case .codex: .provider("codex")
        case .antigravity: .provider("antigravity")
        case .ollama: .provider("ollama")
        case .agent: .symbol(.robot)
        case .packages: .symbol(.package)
        case .node: .file("x.js")
        case .python: .file("x.py")
        case .swift: .file("x.swift")
        case .go: .file("x.go")
        case .rust: .file("x.rs")
        case .docker: .file("Dockerfile")
        case .make: .symbol(.tool)
        case .git: .symbol(.gitBranch)
        case .database: .file("x.sql")
        case .editor: .symbol(.pencil)
        case .ssh: .symbol(.lock)
        case .tail: .symbol(.list)
        }
    }
}

extension TerminalPane {
    /// What the command the pane was started with runs; a shell's title says nothing of it (it is often the folder).
    public var process: TerminalProcess { TerminalProcess(running: command) }
}

extension StandaloneTerminalSummary {
    /// Every split of the terminal, tab after tab: what the list opens under a terminal that has more than one.
    public var panes: [TerminalPane] { tabs.flatMap(\.orderedPanes) }
}

extension SampledProcess {
    /// The name the person knows the program by, which is not always the executable's: a versioned install is a file called `2.1.333` that `claude` is a link to, the
    /// system's Python is `Python.app`, and `npm` is a script that `node` runs. So it is the name the program was started as (`argv[0]`), and for an interpreter
    /// the script it runs when that is a program the app knows (by its file name or the folders it is in: `.../claude-code/cli.js`), else the interpreter.
    public var program: String {
        let started = arguments.first.map { String($0.split(separator: "/").last ?? "") }.flatMap { $0.isEmpty || $0.hasPrefix("-") ? nil : $0 } ?? name
        let interpreter = started.lowercased()
        guard ["node", "ruby", "perl"].contains(interpreter) || interpreter.hasPrefix("python") else { return started }
        if let script = arguments.dropFirst().first(where: { $0.hasPrefix("-") == false }) {
            let parts = script.split(separator: "/").map(String.init)
            if let file = parts.last, TerminalProcess(running: file) != .shell { return file }
            // the folders it sits in say which tool it is only for the ones that are installed as a package (`.../claude-code/cli.js`, `.../npm/bin/npm-cli.js`);
            // a folder called `go` or `docker` in the person's own tree is not that tool
            let installed: Set<TerminalProcess> = [.claude, .codex, .antigravity, .agent, .packages]
            for part in parts.dropLast().suffix(3).reversed() where installed.contains(TerminalProcess(running: part)) { return part }
        }
        return started
    }
}
