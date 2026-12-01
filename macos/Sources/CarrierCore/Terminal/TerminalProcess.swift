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
        let program = text?.split(whereSeparator: \.isWhitespace).first.map { String($0.split(separator: "/").last ?? $0) }
        self = Self.allCases.first { $0.programs.contains(program ?? "") } ?? .shell
    }

    /// The names of the programs that make a pane this process.
    private var programs: [String] {
        switch self {
        case .shell: []
        case .claude: ["claude"]
        case .codex: ["codex"]
        case .antigravity: ["agy", "antigravity"]
        case .ollama: ["ollama"]
        case .agent: ["gemini", "opencode", "aider", "cursor-agent", "copilot", "amp", "qwen", "goose", "crush"]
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
